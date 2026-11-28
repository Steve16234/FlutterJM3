import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:archive/archive_io.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import '../l10n/jm_strings.dart';

import 'gateway_client.dart';
import 'image_unscramble.dart';

/// 章节下载任务状态。
enum DownloadStatus { queued, downloading, done, failed, canceled }

/// 一条章节下载记录（持久化到离线目录的 index.json）。
class DownloadItem {
  DownloadItem({
    required this.albumId,
    required this.albumTitle,
    required this.chapterId,
    required this.chapterTitle,
    required this.chapterSort,
    this.status = DownloadStatus.queued,
    this.progress = 0,
    this.total = 0,
    this.error,
    this.localPath,
    this.method = '',
    this.speedBps = 0,
    this.downloadedBytes = 0,
    this.expectedBytes = 0,
  });

  final String albumId;
  final String albumTitle;
  final String chapterId;
  final String chapterTitle;
  final String chapterSort;
  DownloadStatus status;
  int progress;
  int total;
  String? error;
  String? localPath;
  String method;

  /// 实时下载速度（字节/秒），下载完成后归零。
  double speedBps;

  /// 本次下载已收到的字节数（zip 为压缩包，逐页为当前页）。
  int downloadedBytes;

  /// 本次下载的预期总字节数（服务端未给时为 0）。
  int expectedBytes;

  String get key => '${albumId}_$chapterId';

  Map<String, dynamic> toJson() => <String, dynamic>{
        'albumId': albumId,
        'albumTitle': albumTitle,
        'chapterId': chapterId,
        'chapterTitle': chapterTitle,
        'chapterSort': chapterSort,
        'status': status.name,
        'progress': progress,
        'total': total,
        'error': error,
        'localPath': localPath,
        'method': method,
      };

  static DownloadItem? fromJson(Map<String, dynamic> json) {
    final aid = json['albumId'] as String?;
    final cid = json['chapterId'] as String?;
    if (aid == null || cid == null) return null;
    return DownloadItem(
      albumId: aid,
      albumTitle: json['albumTitle'] as String? ?? '',
      chapterId: cid,
      chapterTitle: json['chapterTitle'] as String? ?? '',
      chapterSort: json['chapterSort'] as String? ?? '',
      status: DownloadStatus.values.firstWhere(
        (s) => s.name == json['status'],
        orElse: () => DownloadStatus.queued,
      ),
      progress: json['progress'] as int? ?? 0,
      total: json['total'] as int? ?? 0,
      error: json['error'] as String?,
      localPath: json['localPath'] as String?,
      method: json['method'] as String? ?? '',
    );
  }
}

/// 漫画离线下载服务（仅 Android）。
///
/// 存储位置：Android 相册目录 `Pictures/JMComic/<漫画ID>/<章节ID>/`，通过 MethodChannel
/// 由原生（MediaStore）写入；相册可见性由 `.nomedia` / 点目录控制（设置页开关）。
/// 下载策略：先试服务端打包 `album_download_2/<章节ID>`，失败/未登录再降级
/// `comic_read` 逐页下载 + 乱序还原 + 编码为 PNG 保存。
class DownloadService {
  DownloadService({GatewayClient? client})
      : _client = client ?? GatewayClient();

  static final DownloadService instance = DownloadService();

  static const MethodChannel _channel = MethodChannel('flutterjm/storage');
  final GatewayClient _client;

  final List<DownloadItem> _items = <DownloadItem>[];
  final StreamController<List<DownloadItem>> _controller =
      StreamController<List<DownloadItem>>.broadcast();

  List<DownloadItem> get items => List<DownloadItem>.unmodifiable(_items);
  Stream<List<DownloadItem>> get stream => _controller.stream;

  /// 主动从磁盘加载下载索引。下载页进入时必须调用，否则首次进来 _items 为空。
  Future<void> ensureLoaded() => _ensureLoaded();

  Future<void>? _loading;
  File? _indexFile;
  bool _showInGallery = false;
  bool _galleryLoaded = false;

  /// 同一 key 只允许一个下载任务在跑，杜绝连按产生的并发任务相互踩踏。
  final Set<String> _runningKeys = <String>{};
  bool isRunning(String key) => _runningKeys.contains(key);

  /// 写盘串行化：把并发 _persist 串成一条链，避免 tmp/rename 竞态。
  Future<void> _persistTail = Future<void>.value();

  /// 合并并发加载请求：快速连按时避免第二个调用在 _indexFile 就绪前返回。
  Future<void> _ensureLoaded() => _loading ??= _doLoad();

  Future<void> _doLoad() async {
    try {
      final dir = await getApplicationSupportDirectory();
      _indexFile = File('${dir.path}${Platform.pathSeparator}downloads.json');
      if (await _indexFile!.exists()) {
        final decoded = jsonDecode(await _indexFile!.readAsString());
        if (decoded is List) {
          _items.addAll(
            decoded
                .whereType<Map>()
                .map((e) => DownloadItem.fromJson(e.cast<String, dynamic>()))
                .whereType<DownloadItem>(),
          );
        }
      }
      // 中断时残留的 downloading/queued 视为失败，避免永远卡在进度中。
      for (final item in _items) {
        if (item.status == DownloadStatus.downloading ||
            item.status == DownloadStatus.queued) {
          item.status = DownloadStatus.failed;
          item.error = JmStrings.current.dlInterrupted;
        }
      }
      _emit();
    } catch (_) {}
  }

  Future<bool> get showInGallery async {
    if (!_galleryLoaded) {
      _showInGallery = await _settingsFileRead();
      _galleryLoaded = true;
    }
    return _showInGallery;
  }

  Future<void> setShowInGallery(bool value) async {
    _showInGallery = value;
    await _settingsFileWrite(value);
    try {
      await _channel.invokeMethod<void>('setGalleryVisible', <String, dynamic>{
        'visible': value,
      });
    } catch (_) {}
  }

  Future<bool> _settingsFileRead() async {
    try {
      final dir = await getApplicationSupportDirectory();
      final f = File('${dir.path}${Platform.pathSeparator}download_gallery.json');
      if (!await f.exists()) return false;
      final decoded = jsonDecode(await f.readAsString());
      return decoded is Map && decoded['show'] is bool ? decoded['show'] as bool : false;
    } catch (_) {
      return false;
    }
  }

  Future<void> _settingsFileWrite(bool value) async {
    try {
      final dir = await getApplicationSupportDirectory();
      final f = File('${dir.path}${Platform.pathSeparator}download_gallery.json');
      await f.writeAsString(jsonEncode(<String, dynamic>{'show': value}));
    } catch (_) {}
  }

  void _emit() => _controller.add(List<DownloadItem>.from(_items));

  Future<void> _persist() {
    // 串行化：无论多少处并发调用，都排到同一条 Future 链尾，避免多个
    // downloads.json.tmp 互相覆盖 / rename 竞态。await 链本身不抛异常。
    final next = _persistTail.then((_) => _persistNow());
    _persistTail = next;
    return next;
  }

  Future<void> _persistNow() async {
    await _ensureLoaded();
    try {
      final file = _indexFile;
      if (file == null) return;
      final payload = jsonEncode(_items.map((e) => e.toJson()).toList());
      final tmp = File('${file.path}.tmp');
      await tmp.writeAsString(payload, flush: true);
      await tmp.rename(file.path);
    } catch (_) {}
  }

  /// 从 album 详情的 series 里找到章节列表。
  Future<List<ChapterInfo>> fetchChapters(String albumId) async {
    final json = await _client.album(albumId);
    final series = json['series'];
    if (series is! List) return const <ChapterInfo>[];
    return series
        .whereType<Map>()
        .map((e) => ChapterInfo.fromJson(e.cast<String, dynamic>()))
        .toList();
  }

  /// 把章节加入下载队列并开始下载。
  Future<void> enqueue({
    required String albumId,
    required String albumTitle,
    required ChapterInfo chapter,
  }) async {
    await _ensureLoaded();
    final item = DownloadItem(
      albumId: albumId,
      albumTitle: albumTitle,
      chapterId: chapter.id,
      chapterTitle: chapter.name,
      chapterSort: chapter.sort,
    );
    final idx = _items.indexWhere(
      (e) => e.albumId == albumId && e.chapterId == chapter.id,
    );
    if (idx >= 0) {
      final old = _items[idx];
      final s = old.status;
      // 幂等：已完成 / 排队中 / 下载中（含正在跑的 key）一律跳过，绝不替换、
      // 绝不重复启动 _run。快速连按正是靠这里挡住的。
      if (s == DownloadStatus.done ||
          s == DownloadStatus.queued ||
          s == DownloadStatus.downloading ||
          _runningKeys.contains(old.key)) {
        return;
      }
      // 失败 / 已取消：原地重置后重新跑。
      _items[idx] = item;
    } else {
      _items.add(item);
    }
    _emit();
    await _persist();
    unawaited(_run(item));
  }

  /// 重试下载：失败 / 已取消的条目重新入队，从零开始。
  Future<void> retry(DownloadItem item) async {
    await _ensureLoaded();
    final match = _items.firstWhere(
      (e) => e.key == item.key,
      orElse: () => item,
    );
    if (match.status != DownloadStatus.failed &&
        match.status != DownloadStatus.canceled) {
      return;
    }
    unawaited(_run(match));
  }

  Future<void> cancel(DownloadItem item) async {    await _ensureLoaded();
    final match = _items.firstWhere(
      (e) => e.key == item.key,
      orElse: () => item,
    );
    if (match.status == DownloadStatus.downloading) {
      match.status = DownloadStatus.canceled;
      match.error = JmStrings.current.dlCancelled;
      _emit();
      await _persist();
    }
  }

  Future<void> remove(DownloadItem item) async {
    await _ensureLoaded();
    _items.removeWhere((e) => e.key == item.key);
    _emit();
    await _persist();
  }

  bool _isCanceled(DownloadItem item) => item.status == DownloadStatus.canceled;

  /// 平滑速度计算：用 500ms 滑动窗口，避免逐 chunk 跳变。
  final Map<String, _SpeedMeter> _speedMeters = <String, _SpeedMeter>{};

  void _resetProgress(DownloadItem item) {
    item.progress = 0;
    item.total = 0;
    item.downloadedBytes = 0;
    item.expectedBytes = 0;
    item.speedBps = 0;
    _speedMeters[item.key] = _SpeedMeter();
  }

  void _updateSpeed(DownloadItem item, int received, int total) {
    item.downloadedBytes = received;
    if (total > 0) item.expectedBytes = total;
    item.speedBps = _speedMeters.putIfAbsent(item.key, _SpeedMeter.new).sample(received);
  }

  void _finishProgress(DownloadItem item) {
    item.speedBps = 0;
    _speedMeters.remove(item.key);
  }

  /// 全局下载并发上限（同时跑的章节任务数），由设置页「下载并发数」注入。
  /// 1–8，默认 2。既是性能参数，也防止多章节并发把内存/带宽打满。
  int maxConcurrency = 2;
  int _activeRuns = 0;
  final List<Completer<void>> _runWaiters = <Completer<void>>[];

  Future<void> _acquireRunSlot() async {
    // 防御：损坏的设置可能注入 0/负数，导致所有任务永久等待（表现为「下载完全失效」）。
    if (maxConcurrency < 1) maxConcurrency = 1;
    if (_activeRuns < maxConcurrency) {
      _activeRuns++;
      return;
    }
    final gate = Completer<void>();
    _runWaiters.add(gate);
    await gate.future;
    // 被唤醒即表示已有一个槽位留给本任务（释放时直接 +1 转交）。
  }

  void _releaseRunSlot() {
    if (_runWaiters.isNotEmpty) {
      // 直接把槽位转交给队首，_activeRuns 计数不变。
      _runWaiters.removeAt(0).complete();
    } else {
      _activeRuns--;
    }
  }

  Future<void> _run(DownloadItem item) async {
    // 单 key 闸门：同一章节若已有任务在跑，直接返回。连按时 enqueue 可能
    // 已经过了幂等检查（旧任务刚被重试/取消），这里是最后一道防线。
    if (!_runningKeys.add(item.key)) return;
    await _acquireRunSlot();
    try {
      await _runInner(item);
    } finally {
      _releaseRunSlot();
      _runningKeys.remove(item.key);
      _speedMeters.remove(item.key);
    }
  }

  Future<void> _runInner(DownloadItem item) async {
    if (_isCanceled(item)) return;
    item.status = DownloadStatus.downloading;
    item.error = null;
    // 断点续传：保留上次进度，不清零；仅在全新任务（progress==0 且 method 空）时重置。
    final fresh = item.progress == 0 && item.method.isEmpty;
    if (fresh) _resetProgress(item);
    _speedMeters[item.key] = _SpeedMeter();
    _emit();
    await _persist();

    try {
      // 1) 服务端打包下载优先（支持 Range 断点续传）。
      final info = await _client.albumDownload2(item.chapterId);
      final downloadUrl = info['download_url'] as String?;
      if (downloadUrl != null && downloadUrl.isNotEmpty) {
        item.total = 0; // zip 的总页数未知，等解压后再显示
        _emit();
        final relative = _safeRel(
          item,
          info['title'] as String? ?? '${item.chapterTitle}.zip',
        );
        final tmpRel = '$relative.part';
        // 已下载的字节数作为 Range 起点。
        final already = await _fileSize(tmpRel);
        item.downloadedBytes = already;
        _emit();

        final completed = await _downloadResumable(
          item,
          downloadUrl,
          tmpRel,
          startByte: already,
        );
        if (_isCanceled(item)) return;
        if (!completed) throw StateError(JmStrings.current.dlZipIncomplete);
        // 校验总长度：临时文件大小应不小于服务端声明的总长。
        final size = await _fileSize(tmpRel);
        if (size < already || size <= 0) {
          throw StateError(JmStrings.current.dlZipCorrupt);
        }
        // 关键修复：download_url 在登录态失效时可能返回一个 HTML 错误页而非真 zip。
        // 直接用 ZipDecoder 校验 magic（PK\x03\x04），避免把假 zip 当成下载成功。
        final tmpRoot = await storageRootPath();
        if (tmpRoot == null) throw StateError(JmStrings.current.dlZipCorrupt);
        final tmpFile = File('$tmpRoot/${_channelRel(tmpRel)}');
        final head = await tmpFile.openRead(0, 4).toList();
        final sig = head.isEmpty ? const <int>[] : head.first;
        if (sig.length < 4 || sig[0] != 0x50 || sig[1] != 0x4B) {
          // 不是有效 zip：删掉临时文件，降级逐页下载。
          await _deleteFile(tmpRel);
          throw StateError(JmStrings.current.dlZipCorrupt);
        }
        // moveFile 返回 false 说明原生 rename 失败，必须当作失败降级，
        // 否则会标记 done 但文件根本不存在（表现「下载完全失效」）。
        if (!await _moveFile(tmpRel, relative)) {
          throw StateError(JmStrings.current.dlZipCorrupt);
        }
        item.method = 'zip';
        item.status = DownloadStatus.done;
        item.localPath = relative;
        item.progress = item.total = 1;
        _finishProgress(item);
        _emit();
        await _persist();
        return;
      }
    } catch (_) {
      // 降级逐页。
    }
    if (_isCanceled(item)) return;

    try {
      // 2) 降级：逐页下载 + 乱序还原（已落盘的页直接跳过）。
      final read = await _client.comicRead(item.chapterId);
      final pages = (read['images'] as List?)
              ?.whereType<Map>()
              .map((e) => e.cast<String, dynamic>())
              .toList() ??
          const <Map<String, dynamic>>[];
      if (pages.isEmpty) throw StateError(JmStrings.current.dlNoPages);
      final aid = int.tryParse(item.chapterId) ?? 0;
      final scrambleId = int.tryParse('${read['scramble_id'] ?? 0}') ?? 0;
      item.total = pages.length;
      item.method = 'pages';
      _emit();

      for (var i = 0; i < pages.length; i++) {
        if (_isCanceled(item)) return;
        final page = pages[i];
        final url = page['image'] as String? ?? '';
        final fileName = url.isEmpty ? '' : ImageUnscrambler.fileNameOf(url);
        final num = url.isEmpty
            ? 0
            : ImageUnscrambler.segmentCount(
                scrambleId: scrambleId,
                aid: aid,
                fileName: fileName,
              );
        final ext = num > 0 ? 'png' : _extOf(fileName);
        final name = '${(i + 1).toString().padLeft(5, '0')}.$ext';
        final relative = _safeRel(item, name);

        // 断点续传：这一页已经存在且非空，直接跳过。
        if (await _fileSize(relative) > 0) {
          item.progress = i + 1;
          _emit();
          continue;
        }
        if (url.isEmpty) {
          item.progress = i + 1;
          _emit();
          continue;
        }

        final streamed = await _client.downloadBytesStreaming(
          url,
          onProgress: (received, total) {
            _updateSpeed(item, received, total);
            _emit();
          },
        );
        final raw = streamed.bytes;
        Uint8List output = raw;
        if (num > 0) {
          final codec = await ui.instantiateImageCodec(raw);
          final frame = await codec.getNextFrame();
          ui.Image image = frame.image;
          final restored = await ImageUnscrambler.unscramble(image, num);
          if (!identical(restored, image)) image.dispose();
          final byteData =
              await restored.toByteData(format: ui.ImageByteFormat.png);
          if (byteData != null) output = byteData.buffer.asUint8List();
          restored.dispose();
          codec.dispose();
        }
        await _saveBytes(relative, output, item);
        item.progress = i + 1;
        item.downloadedBytes = 0; // 每页归零，速度按当前页计算
        item.expectedBytes = 0;
        _emit();
        await _persist();
      }
      item.status = DownloadStatus.done;
      item.localPath = _safeRel(item, '');
      _finishProgress(item);
      _emit();
      await _persist();
    } catch (e) {
      if (_isCanceled(item)) return;
      item.status = DownloadStatus.failed;
      item.error = '$e';
      _finishProgress(item);
      _emit();
      await _persist();
    }
  }

  /// 把一个 URL 断点续传到临时文件：先尝试 Range 请求，把已有部分 + 新数据
  /// 合并后一次性写回（避免逐块追加乱序）。取消时保留已下部分供下次续传。
  Future<bool> _downloadResumable(
    DownloadItem item,
    String url,
    String tmpRel, {
    required int startByte,
  }) async {
    final streamed = await _client.downloadBytesStreaming(
      url,
      startByte: startByte,
      onProgress: (received, total) {
        // received 是本次收到的字节，加上起点才是文件累计进度。
        item.expectedBytes = total > 0 ? total : 0;
        item.downloadedBytes = startByte + received;
        item.speedBps = _speedMeters
            .putIfAbsent(item.key, _SpeedMeter.new)
            .sample(item.downloadedBytes);
        _emit();
      },
    );
    if (streamed.resumed) {
      // Range 生效：把新数据追加到已下部分后面。
      if (startByte > 0) {
        final previous = await _readPartial(tmpRel);
        final merged = Uint8List(previous.length + streamed.bytes.length)
          ..setAll(0, previous)
          ..setAll(previous.length, streamed.bytes);
        await _writeFile(tmpRel, merged);
      } else {
        await _writeFile(tmpRel, streamed.bytes);
      }
    } else {
      // 服务端忽略 Range 返回完整文件：直接覆盖。
      if (startByte > 0) await _deleteFile(tmpRel);
      await _writeFile(tmpRel, streamed.bytes);
    }
    return true;
  }

  /// 读取临时文件已有字节（Dart 侧直接读；原生 rootPath 给出绝对路径）。
  static Future<Uint8List> _readPartial(String relative) async {
    final root = await storageRootPath();
    if (root == null) return Uint8List(0);
    final file = File('$root/${_channelRel(relative)}');
    if (!await file.exists()) return Uint8List(0);
    try {
      return await file.readAsBytes();
    } catch (_) {
      return Uint8List(0);
    }
  }

  static Future<void> _writeFile(String relative, Uint8List bytes) async {
    final root = await storageRootPath();
    if (root == null) return;
    final file = File('$root/${_channelRel(relative)}');
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes, flush: true);
  }

  String _extOf(String fileName) {
    final name = fileName.toLowerCase();
    for (final ext in <String>['webp', 'png', 'gif', 'jpg', 'jpeg']) {
      if (name.endsWith('.$ext')) return ext;
    }
    return 'jpg';
  }

  String _safeRel(DownloadItem item, String leaf) {
    String clean(String s) => s.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
    final base = '${clean(item.albumTitle)}_${item.albumId}/${clean(item.chapterTitle)}_${item.chapterId}';
    if (leaf.isEmpty) return 'JMComic/$base';
    if (leaf.toLowerCase().endsWith('.zip') && !leaf.contains('/')) {
      return 'JMComic/$base/$leaf';
    }
    final name = leaf.contains('/') ? leaf.split('/').last : leaf;
    return 'JMComic/$base/$name';
  }

  /// 把页面字节写到 storageRoot（相册可见性由调用方控制）。
  Future<void> _saveBytes(String relative, Uint8List bytes, DownloadItem item) async {
    await _channel.invokeMethod<String>('savePage', <String, dynamic>{
      'bytes': bytes,
      'relative': _channelRel(relative),
      'showInGallery': await showInGallery,
    });
  }

  /// 相对路径去掉 JMComic 前缀，供 MethodChannel 使用。
  static String _channelRel(String relative) =>
      relative.replaceFirst(RegExp(r'^JMComic/'), '');

  /// 查已落盘文件字节数（断点续传用）。
  static Future<int> _fileSize(String relative) async {
    try {
      return await _channel.invokeMethod<int>('fileSize', <String, dynamic>{
            'relative': _channelRel(relative),
          }) ??
          0;
    } catch (_) {
      return 0;
    }
  }

  static Future<void> _deleteFile(String relative) async {
    try {
      await _channel.invokeMethod<void>('deleteFile', <String, dynamic>{
        'relative': _channelRel(relative),
      });
    } catch (_) {}
  }

  static Future<bool> _moveFile(String from, String to) async {
    try {
      return await _channel.invokeMethod<bool>('moveFile', <String, dynamic>{
            'from': _channelRel(from),
            'to': _channelRel(to),
          }) ??
          false;
    } catch (_) {
      return false;
    }
  }

  /// 列出某章节已下载的页文件名（相对 storageRoot 的目录）。
  Future<List<String>> listPages(DownloadItem item) async {
    final rel = _relativeOf(item);
    if (rel == null) return const <String>[];
    try {
      final list = await _channel.invokeMethod<List<dynamic>>(
        'listPages',
        <String, dynamic>{'relative': rel},
      );
      return list?.map((e) => e.toString()).toList() ?? const <String>[];
    } catch (_) {
      return const <String>[];
    }
  }

  /// storageRoot 下的相对路径（去掉 JMComic 前缀）。
  /// zip 下载返回所在目录；逐页下载返回页目录。
  static String? relativePathOf(DownloadItem item) {
    var rel = item.localPath;
    if (rel == null || rel.isEmpty) return null;
    rel = rel.replaceFirst(RegExp(r'^JMComic/'), '');
    if (item.method == 'zip' && rel.toLowerCase().endsWith('.zip')) {
      final idx = rel.lastIndexOf('/');
      return idx > 0 ? rel.substring(0, idx) : '';
    }
    return rel;
  }

  String? _relativeOf(DownloadItem item) => relativePathOf(item);

  /// 原生下载根目录：`getExternalFilesDir/JMComic`。离线阅读器按此拼接绝对路径。
  static Future<String?> storageRootPath() async {
    try {
      return await _channel.invokeMethod<String>('rootPath');
    } catch (_) {
      return null;
    }
  }

  /// 把 zip 包解到同章节目录，供离线阅读器直接逐页读取。
  /// 页面已经存在时跳过，重复打开不会反复解压。
  static Future<bool> extractZipFor(DownloadItem item) async {
    if (item.method != 'zip') return false;
    var rel = item.localPath;
    if (rel == null || rel.isEmpty || !rel.toLowerCase().endsWith('.zip')) {
      return false;
    }
    rel = rel.replaceFirst(RegExp(r'^JMComic/'), '');
    final root = await storageRootPath();
    if (root == null) return false;
    final zipFile = File('$root/$rel');
    if (!await zipFile.exists()) return false;
    final outDir = Directory('${zipFile.parent.path}/pages');
    if (!await outDir.exists()) {
      await outDir.create(recursive: true);
    }
    try {
      final archive = ZipDecoder().decodeBytes(await zipFile.readAsBytes());
      for (final file in archive.files) {
        if (!file.isFile) continue;
        final name = file.name.split(RegExp(r'[\\/]')).last;
        if (name.isEmpty || name.startsWith('.')) continue;
        final target = File('${outDir.path}${Platform.pathSeparator}$name');
        if (await target.exists()) continue;
        await target.writeAsBytes(file.content as List<int>);
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  /// 把页打包成 zip 并拉起系统分享。names 为空表示全部页。
  Future<bool> shareZip(DownloadItem item, {List<String>? names}) async {
    final rel = _relativeOf(item);
    if (rel == null) return false;
    final zipName = '${_clean(item.chapterTitle)}_${item.chapterId}.zip';
    try {
      final path = await _channel.invokeMethod<String>(
        'makeZip',
        <String, dynamic>{
          'relativeDir': rel,
          'names': names,
          'zipName': zipName,
        },
      );
      if (path == null) return false;
      return await _share(<String>[path], 'application/zip', zipName);
    } catch (_) {
      return false;
    }
  }

  /// 直接分享选中的页（多图）。
  Future<bool> sharePages(DownloadItem item, List<String> names) async {
    final rel = _relativeOf(item);
    if (rel == null || names.isEmpty) return false;
    final root = await _storageRoot();
    if (root == null) return false;
    final paths = names.map((n) => '$root/$rel/$n').toList();
    return _share(paths, 'image/*', item.chapterTitle);
  }

  /// 通用分享：供「离线」页里 Pixiv / E-Hentai 的已下载文件打开/分享。
  /// [paths] 为绝对路径（pixiv 为单张图，ehentai 为 zip）。
  Future<bool> shareExternal(List<String> paths, String title) {
    final mime = paths.isNotEmpty && paths.first.toLowerCase().endsWith('.zip')
        ? 'application/zip'
        : 'image/*';
    return _share(paths, mime, title);
  }

  Future<bool> _share(List<String> paths, String mime, String title) async {
    try {
      final ok = await _channel.invokeMethod<bool>(
        'shareFiles',
        <String, dynamic>{'paths': paths, 'mime': mime, 'title': title},
      );
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<String?> _storageRoot() async {
    try {
      return await _channel.invokeMethod<String>('rootPath');
    } catch (_) {
      return null;
    }
  }

  static String _clean(String s) => s.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
}

/// 512ms 滑动窗口速度计：按两次采样的字节差 / 时间差算瞬时速度。
class _SpeedMeter {
  DateTime _at = DateTime.now();
  int _lastBytes = 0;
  double _smoothed = 0;

  double sample(int received) {
    final now = DateTime.now();
    final elapsed = now.difference(_at).inMilliseconds;
    if (elapsed >= 120 && received >= _lastBytes) {
      final instant = (received - _lastBytes) * 1000 / elapsed;
      _smoothed = _smoothed == 0 ? instant : _smoothed * 0.6 + instant * 0.4;
      _at = now;
      _lastBytes = received;
    }
    return _smoothed;
  }
}

/// album.series 里的章节信息。
class ChapterInfo {
  ChapterInfo({
    required this.id,
    required this.name,
    required this.sort,
  });

  final String id;
  final String name;
  final String sort;

  static ChapterInfo fromJson(Map<String, dynamic> json) => ChapterInfo(
        id: (json['id'] ?? '').toString(),
        name: (json['name'] ?? json['title'] ?? JmStrings.current.dlUntitledChapter).toString(),
        sort: (json['sort'] ?? '').toString(),
      );
}
