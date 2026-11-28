import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

import 'download_service.dart';
import 'image_format.dart';
import 'offline_storage.dart';
import 'pixiv_client.dart';
import 'pixiv_models.dart' show PixivIllust, pixivImageUrl;
import 'pixiv_store.dart';

/// Pixiv 下载目标格式。
///
/// 与 E-Hentai 共用 [ImageFormat]；此处保留 typedef 别名以维持既有 API
/// （`PixivImageFormat.values` / `.fromStorage` / `.ext`）与测试完全兼容。
typedef PixivImageFormat = ImageFormat;

/// 单个作品的多图下载任务进度。
class PixivDownloadTask {
  PixivDownloadTask({
    required this.illust,
    required this.format,
    required this.total,
  });

  final PixivIllust illust;
  final PixivImageFormat format;
  final int total;
  int done = 0;
  int failed = 0;
  bool running = true;
  String? error;

  double get progress => total <= 0 ? 0 : done / total;
}

/// Pixiv 多图下载服务（借鉴 venera-miuix 的「批量、画质、格式、相册隔离」思路）。
///
/// 职责：
/// * 一次下载作品的全部页（不是只下当前页）；支持可配置并发（同时进程数）。
/// * 可选目标格式：keep/png/jpeg/webp/ico，自动转换。
/// * 相册可见性：关闭时写入 `.nomedia` 并通知原生不去扫描；开启时通知原生加入相册。
/// * 与 JM 下载索引完全隔离，进度存 [PixivStore]。
class PixivDownloadService {
  PixivDownloadService({
    required this._client,
    required this._store,
  });

  final PixivClient _client;
  final PixivStore _store;

  /// 同时下载的图片数（并发进程数），由设置页注入，1–16。
  int concurrency = 4;

  /// 目标格式，由设置页注入。
  PixivImageFormat format = PixivImageFormat.keep;

  /// 是否显示在系统相册，由设置页注入。
  bool showInGallery = false;

  final Map<int, PixivDownloadTask> _tasks = <int, PixivDownloadTask>{};
  final StreamController<List<PixivDownloadTask>> _controller =
      StreamController<List<PixivDownloadTask>>.broadcast();

  List<PixivDownloadTask> get tasks => List<PixivDownloadTask>.unmodifiable(_tasks.values);
  Stream<List<PixivDownloadTask>> get stream => _controller.stream;

  PixivDownloadTask? taskOf(int id) => _tasks[id];

  void _emit() => _controller.add(List<PixivDownloadTask>.from(_tasks.values));

  /// 配置文件变化时由 AppState 调用，立即生效到进行中的任务。
  ///
  /// 相册可见性（showInGallery）参数保留以兼容旧调用，但已统一由 JM 的
  /// `DownloadService.showInGallery` 开关控制，此处忽略，避免两套开关冲突。
  void configure({
    int? concurrency,
    PixivImageFormat? format,
    bool? showInGallery,
  }) {
    if (concurrency != null) {
      this.concurrency = concurrency.clamp(1, 16);
    }
    if (format != null) this.format = format;
  }

  /// 统一相册可见性：与 JM 共用「在系统相册显示」开关
  /// （设置页 `settingsShowInGallery` → `DownloadService.showInGallery`）。
  /// [visible] 参数保留兼容，但实际以 JM 开关为准。
  Future<void> _applyGalleryVisibility([bool? visible]) async {
    try {
      final effective = visible ?? await DownloadService.instance.showInGallery;
      final dir = await _store.downloadDir();
      if (dir == null) return;
      await OfflineStorage.applyGalleryVisibility(dir, visible: effective);
    } catch (_) {}
  }

  /// 确保相册可见性设置已应用到磁盘（进入 Pixiv 页面时调用一次）。
  Future<void> ensureGalleryConfigured() => _applyGalleryVisibility();

  /// 下载单页（当前页），走与批量一致的格式转换与相册隔离逻辑。
  /// 返回保存的文件路径，失败返回 null。
  /// 下載用的 URL：與詳情預覽一致地套用使用者設定的圖片源 host + 畫質。
  ///
  /// 關鍵：過去下載直接打 `_illust.pages[i]`（官方 img-original），
  /// 產生的問題是——用反代 host 才能連 Pixiv 的用戶下載全數失敗；
  /// 訪客模式原圖 403 又只換 master 後綴沒換 host。「下載只成功一張」
  /// 與此直接相關。統一走與預覽相同的轉換後，下載路徑與可瀏覽的路徑一致。
  String _imageUrl(String pageUrl) => pixivImageUrl(
        pageUrl,
        imageHost: _client.imageHost,
        quality: _client.quality,
      );

  Future<String?> downloadSingle(PixivIllust illust, int page, String pageUrl) async {
    final dir = await _store.downloadDir();
    if (dir == null) return null;
    await _applyGalleryVisibility();
    final ext = format == PixivImageFormat.keep ? _extFromUrl(pageUrl) : format.ext;
    final file = File(
      '${dir.path}${Platform.pathSeparator}${illust.id}_p$page.$ext',
    );
    if (await file.exists() && await file.length() > 0) {
      await _store.recordDownload(illust.id, page, file.path);
      return file.path;
    }
    try {
      final raw = await _client.fetchBytes(_imageUrl(pageUrl));
      final output = format == PixivImageFormat.keep
          ? raw
          : await convertBytes(raw, format);
      await file.writeAsBytes(output, flush: true);
      await _store.recordDownload(illust.id, page, file.path);
      return file.path;
    } catch (_) {
      return null;
    }
  }

  /// 下载作品的全部页。返回是否至少成功一页。
  ///
  /// 同一作品若已有任务在跑则忽略（防连按）。并发通过 [_runPool] 控制。
  Future<bool> downloadAll(PixivIllust illust) async {
    if (_tasks[illust.id]?.running == true) return false;
    final pages = illust.pages;
    if (pages.isEmpty) return false;

    final task = PixivDownloadTask(
      illust: illust,
      format: format,
      total: pages.length,
    );
    _tasks[illust.id] = task;
    _emit();
    await _applyGalleryVisibility();

    final dir = await _store.downloadDir();
    if (dir == null) {
      task.running = false;
      task.error = '无法获取下载目录';
      _emit();
      return false;
    }

    final effectiveFormat = format;
    await _runPool(
      pages.length,
      concurrency,
      (i) => _downloadOne(
        illust: illust,
        pageUrl: pages[i],
        page: i + 1,
        dir: dir,
        format: effectiveFormat,
        task: task,
      ),
    );

    task.running = false;
    _emit();
    _store.unawaitedPersist(); // void：内部 fire-and-forget 落盘，无需等待
    return task.done > 0;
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
      for (var k = 0; k < (limitClamped < count ? limitClamped : count); k++) worker(),
    ];
    await Future.wait(workers);
  }

  Future<void> _downloadOne({
    required PixivIllust illust,
    required String pageUrl,
    required int page,
    required Directory dir,
    required PixivImageFormat format,
    required PixivDownloadTask task,
  }) async {
    try {
      // 断点续传：目标文件已存在且非空则跳过。
      final ext = format == PixivImageFormat.keep ? _extFromUrl(pageUrl) : format.ext;
      final file = File(
        '${dir.path}${Platform.pathSeparator}${illust.id}_p$page.$ext',
      );
      if (await file.exists() && await file.length() > 0) {
        task.done++;
        await _store.recordDownload(illust.id, page, file.path);
        _emit();
        return;
      }

      final raw = await _client.fetchBytes(_imageUrl(pageUrl));
      final output = format == PixivImageFormat.keep
          ? raw
          : await convertBytes(raw, format);
      await file.writeAsBytes(output, flush: true);
      await _store.recordDownload(illust.id, page, file.path);
      task.done++;
    } catch (_) {
      task.failed++;
    }
    _emit();
  }

  static String _extFromUrl(String url) {
    final uri = Uri.tryParse(url);
    final path = uri?.path ?? url;
    final dot = path.lastIndexOf('.');
    if (dot > 0 && path.length - dot <= 6) return path.substring(dot + 1);
    return 'jpg';
  }

  /// 把图片字节转换为目标格式。
  ///
  /// * png：Flutter 内建编码。
  /// * jpeg/webp：走 Android 原生 Bitmap.compress；失败时降级（jpeg→png 字节但用 jpg 名，
  ///   webp→原始字节由系统按扩展名猜测，至少不崩）。
  /// * ico：内嵌 PNG 的 ICO 容器，跨平台可靠。
  /// 委派到与 E-Hentai 共用的转换逻辑。
  Future<Uint8List> convertBytes(Uint8List source, PixivImageFormat format) =>
      ImageConverter.convert(source, format);

  /// 保留静态入口供测试与旧代码调用（实际实现在共用工具）。
  static Future<Uint8List?> encodePngAsync(Uint8List bytes) =>
      ImageConverter.encodePngAsync(bytes);

  /// 保留静态入口供测试与旧代码调用（实际实现在共用工具）。
  static Uint8List wrapPngAsIco(Uint8List png) =>
      ImageConverter.wrapPngAsIco(png);
}
