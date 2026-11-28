import '../l10n/jm_strings.dart';
import 'dart:io';
import 'dart:ui' as ui;

import 'download_service.dart';
import 'page_cache.dart';

String _basename(String path) =>
    path.split(RegExp(r'[\\/]')).where((e) => e.isNotEmpty).last;

/// 离线章节阅读数据源：从已下载到本地的图片直接加载，完全不走网络。
///
/// 逐页下载的章节把每张图还原成 png/webp/... 存在章节目录里；服务端 zip
/// 包先解压到章节目录再读。原生 `storageRoot()` 即 `getExternalFilesDir/JMComic`，
/// 与 MethodChannel 里 `savePage` 的落盘根保持一致。
class OfflineReadSource {
  OfflineReadSource(this.download);

  final DownloadItem download;

  String? _dirPath;
  List<String> _pages = const <String>[];

  Future<String?> get directory async {
    final cached = _dirPath;
    if (cached != null) return cached;
    final root = await DownloadService.storageRootPath();
    if (root == null) return null;
    final rel = DownloadService.relativePathOf(download);
    if (rel == null || rel.isEmpty) return null;
    var base = '$root/$rel';
    if (download.method == 'zip') {
      await DownloadService.extractZipFor(download);
      base = '$base/pages';
    }
    _dirPath = base;
    return _dirPath;
  }

  /// 按文件名自然顺序排列的已下载页面。
  Future<List<String>> pages() async {
    if (_pages.isNotEmpty) return _pages;
    final dirPath = await directory;
    if (dirPath == null) return const <String>[];
    final dir = Directory(dirPath);
    if (!await dir.exists()) return const <String>[];
    final files = await dir
        .list()
        .where((e) => e is File && _isImage(e.path))
        .map((e) => e.path)
        .toList();
    files.sort(_comparePageName);
    _pages = List<String>.unmodifiable(files);
    return _pages;
  }

  /// 读取并解码一页。图片直接塞进 [PageCache]，复用阅读器的 L1 缓存与引用计数。
  ///
  /// 返回的 `ui.Image` 已 obtain，调用方销毁时必须 `PageCache.instance.releaseImage(url)`。
  Future<ui.Image> loadPage(String path) async {
    final url = 'offline://${download.key}/${_basename(path)}';
    final cached = PageCache.instance.obtainImage(url);
    if (cached != null) return cached;

    final file = File(path);
    if (!await file.exists()) throw StateError(JmStrings.current.errOfflineLost);
    final bytes = await file.readAsBytes();
    await PageCache.instance.writeBytes(url, bytes);

    final codec = await ui.instantiateImageCodec(bytes);
    ui.Image image;
    try {
      image = (await codec.getNextFrame()).image;
    } finally {
      codec.dispose();
    }
    PageCache.instance.putImage(url, image);
    final obtain = PageCache.instance.obtainImage(url);
    if (obtain == null) {
      image.dispose();
      throw StateError(JmStrings.current.errOfflineCache);
    }
    return obtain;
  }

  void release(String path) {
    PageCache.instance.releaseImage(
      'offline://${download.key}/${_basename(path)}',
    );
  }

  Future<void> prefetch(String path) async {
    final url = 'offline://${download.key}/${_basename(path)}';
    if (PageCache.instance.hasImage(url)) return;
    try {
      await loadPage(path);
      PageCache.instance.releaseImage(url);
    } catch (_) {}
  }

  static bool _isImage(String path) {
    final lower = path.toLowerCase();
    return lower.endsWith('.png') ||
        lower.endsWith('.webp') ||
        lower.endsWith('.gif') ||
        lower.endsWith('.jpg') ||
        lower.endsWith('.jpeg');
  }

  /// 00001.png 这类文件名按数字排，避免 10 排到 2 前面。
  static int _comparePageName(String a, String b) {
    final an = _leadingNumber(_basename(a));
    final bn = _leadingNumber(_basename(b));
    if (an != null && bn != null && an != bn) return an.compareTo(bn);
    return _basename(a).compareTo(_basename(b));
  }

  static int? _leadingNumber(String name) {
    final match = RegExp(r'^(\d+)').firstMatch(name);
    if (match == null) return null;
    return int.tryParse(match.group(1)!);
  }
}
