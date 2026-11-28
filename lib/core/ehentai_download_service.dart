import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import 'download_service.dart';
import 'ehentai_client.dart';
import 'offline_storage.dart';
import 'ehentai_models.dart';
import 'image_format.dart';

/// 單個 E 站畫廊的下載任務進度。
class EhDownloadTask {
  EhDownloadTask({
    required this.detail,
    required this.total,
    this.startPage = 1,
    this.endPage = 1,
    this.format = ImageFormat.keep,
  });

  final EhDetail detail;
  final int total;
  /// 下載範圍（1-based，含端點）。
  final int startPage;
  final int endPage;
  final ImageFormat format;
  int done = 0;
  int failed = 0;
  bool running = true;
  String? error;
  String? zipPath;

  double get progress => total <= 0 ? 0 : done / total;
}

/// E 站畫廊「直接爬蟲」下載服務。
///
/// 與 JM / Pixiv 下載完全隔離，寫到獨立的 `ehentai_downloads/` 目錄。
/// 逐頁走 [EhClient.imageUrl]（/s/ 頁解析原圖直鏈）→ [EhClient.fetchBytes] 抓字節，
/// 並發抓取後封裝成 zip（副檔名 .zip），全部完成一次性落盤，避免半成品。
class EhDownloadService {
  EhDownloadService({required this.client, this.directory});

  final EhClient client;
  final Directory? directory;

  /// 同時抓取的頁數，1–16。
  int concurrency = 4;

  /// 下載目標格式（與 Pixiv 共用 [ImageFormat]）。
  ImageFormat format = ImageFormat.keep;

  /// 由设置页/AppState 注入偏好，立即生效。
  void configure({int? concurrency, ImageFormat? format}) {
    if (concurrency != null) this.concurrency = concurrency.clamp(1, 16);
    if (format != null) this.format = format;
  }

  final Map<String, EhDownloadTask> _tasks = <String, EhDownloadTask>{};
  final StreamController<List<EhDownloadTask>> _controller =
      StreamController<List<EhDownloadTask>>.broadcast();

  List<EhDownloadTask> get tasks =>
      List<EhDownloadTask>.unmodifiable(_tasks.values);
  Stream<List<EhDownloadTask>> get stream => _controller.stream;

  /// 取該畫廊最近的任務（可能有多個不同範圍，返回最後加入者）。
  EhDownloadTask? taskOf(EhDetail detail) {
    final prefix = _key(detail);
    for (final entry in _tasks.entries.toList().reversed) {
      if (entry.key.startsWith(prefix)) return entry.value;
    }
    return null;
  }

  void _emit() => _controller.add(List<EhDownloadTask>.from(_tasks.values));

  static String _key(EhDetail d) => '${d.gallery.gid}_${d.gallery.token}';

  static String _taskKey(
    EhDetail d,
    int start,
    int end,
    ImageFormat format,
  ) =>
      '${_key(d)}_$start-${end}_${format.storageName}';

  Future<Directory?> _downloadDir() async {
    // 测试可注入临时目录；正式走 JM 离线根目录下的 EHentaiDownloads。
    Directory? dir;
    if (directory != null) {
      dir = Directory(
          '${directory!.path}${Platform.pathSeparator}ehentai_downloads');
      if (!await dir.exists()) await dir.create(recursive: true);
    } else {
      dir = await OfflineStorage.subDirectory('EHentaiDownloads');
    }
    if (dir == null) return null;
    // 相册可见性与 JM 共用同一开关。
    try {
      await OfflineStorage.applyGalleryVisibility(
        dir,
        visible: await DownloadService.instance.showInGallery,
      );
    } catch (_) {}
    return dir;
  }

  /// 下載畫廊的指定頁範圍（1-based，含端點），返回是否至少成功一頁。
  ///
  /// [start]/[end] 為 null 時下載全部。範圍會被 clamp 到合法頁碼。
  /// 同一畫廊「相同範圍」已有任務在跑則忽略（防連按卡死）；
  /// 不同範圍可並存（各自獨立 task / zip，避免互相命中快取）。
  Future<bool> downloadAll(
    EhDetail detail, {
    int? start,
    int? end,
    ImageFormat? format,
  }) async {
    final totalPages = detail.gallery.pages > 0
        ? detail.gallery.pages
        : (detail.pageUrls.isNotEmpty ? detail.pageUrls.length : 1);
    if (totalPages <= 0) return false;

    final startPage = (start ?? 1).clamp(1, totalPages);
    final endPage = (end ?? totalPages).clamp(startPage, totalPages);
    final rangeCount = endPage - startPage + 1;
    final effectiveFormat = format ?? this.format;

    final key = _taskKey(detail, startPage, endPage, effectiveFormat);
    if (_tasks[key]?.running == true) return false;

    final task = EhDownloadTask(
      detail: detail,
      total: rangeCount,
      startPage: startPage,
      endPage: endPage,
      format: effectiveFormat,
    );
    _tasks[key] = task;
    _emit();

    final dir = await _downloadDir();
    if (dir == null) {
      task
        ..running = false
        ..error = '無法取得下載目錄';
      _emit();
      return false;
    }

    // 已下载过（同范围同格式的 zip 存在且非空）直接复用，避免重复爬。
    final zipFile = File(
      '${dir.path}${Platform.pathSeparator}${_zipName(detail, startPage, endPage, effectiveFormat)}',
    );
    if (await zipFile.exists() && await zipFile.length() > 0) {
      task
        ..done = rangeCount
        ..running = false
        ..zipPath = zipFile.path;
      _emit();
      return true;
    }

    // 並發爬取指定範圍：relative i → 絕對頁 index = startPage - 1 + i。
    final results = List<Uint8List?>.filled(rangeCount, null);
    await _runPool(rangeCount, concurrency, (i) async {
      try {
        final absoluteIndex = startPage - 1 + i;
        final img = await client.imageUrl(detail, absoluteIndex);
        var bytes = await client.fetchBytes(img.url, referer: img.referer);
        if (effectiveFormat != ImageFormat.keep) {
          bytes = await ImageConverter.convert(bytes, effectiveFormat);
        }
        results[i] = bytes;
        task.done++;
      } catch (_) {
        task.failed++;
      }
      _emit();
    });

    final archive = Archive();
    var saved = 0;
    for (var i = 0; i < rangeCount; i++) {
      final bytes = results[i];
      if (bytes == null || bytes.isEmpty) continue;
      final absoluteIndex = startPage - 1 + i;
      final ext = effectiveFormat == ImageFormat.keep
          ? _extFromIndex(detail, absoluteIndex)
          : effectiveFormat.ext;
      final seq = (absoluteIndex + 1).toString().padLeft(_digits(totalPages), '0');
      final name = '$seq.$ext';
      archive.addFile(ArchiveFile(name, bytes.length, bytes));
      saved++;
    }

    task.running = false;
    if (saved == 0) {
      task.error = '所有頁面下載失敗（請檢查網路或稍後重試）';
      _emit();
      return false;
    }

    try {
      final encoded = ZipEncoder().encode(archive);
      if (encoded.isEmpty) {
        throw const EhDownloadException('ZIP 編碼失敗');
      }
      await zipFile.writeAsBytes(encoded, flush: true);
      task.zipPath = zipFile.path;
    } catch (e) {
      task.error = '保存 ZIP 失敗：$e';
      _emit();
      return false;
    }
    _emit();
    return true;
  }

  /// 简易并发池：最多 [limit] 个任务同时跑，全部完成后返回。
  Future<void> _runPool(
    int count,
    int limit,
    Future<void> Function(int index) action,
  ) async {
    final limitClamped = limit.clamp(1, 16);
    var next = 0;
    Future<void> worker() async {
      while (true) {
        final i = next++;
        if (i >= count) return;
        try {
          await action(i);
        } catch (_) {}
      }
    }

    final workers = <Future<void>>[
      for (var k = 0; k < (limitClamped < count ? limitClamped : count); k++)
        worker(),
    ];
    await Future.wait(workers);
  }

  static String _safeFileName(EhDetail d) {
    final raw = d.gallery.title.replaceAll(RegExp(r'[\\/:*?"<>|\r\n]'), '_').trim();
    final title = raw.length > 60 ? raw.substring(0, 60) : raw;
    return '${d.gallery.gid}_${title.isEmpty ? d.gallery.token : title}';
  }

  /// zip 檔名帶上範圍與格式，避免不同範圍/格式互相命中快取或覆蓋。
  static String _zipName(
    EhDetail d,
    int start,
    int end,
    ImageFormat format,
  ) {
    final base = _safeFileName(d);
    final range = start == 1 && end >= d.gallery.pages
        ? 'all'
        : 'p$start-$end';
    return '${base}_$range${format == ImageFormat.keep ? '' : '_${format.storageName}'}.zip';
  }

  static int _digits(int total) => '$total'.length;

  static String _extFromIndex(EhDetail d, int i) {
    // 優先用 /s/ 頁解析出的原圖 URL 後綴，其次用封面後綴，最後 jpg。
    String url = '';
    if (i < d.pageUrls.length) url = d.pageUrls[i];
    if (url.isEmpty) url = d.gallery.cover;
    final path = Uri.tryParse(url)?.path ?? url;
    final dot = path.lastIndexOf('.');
    if (dot > 0 && path.length - dot <= 6) {
      final ext = path.substring(dot + 1).toLowerCase();
      if (ext == 'jpg' || ext == 'jpeg' || ext == 'png' || ext == 'webp' || ext == 'gif') {
        return ext;
      }
    }
    return 'jpg';
  }

  void dispose() => _controller.close();
}

class EhDownloadException implements Exception {
  const EhDownloadException(this.message);
  final String message;

  @override
  String toString() => message;
}
