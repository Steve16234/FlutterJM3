import 'dart:io';

import 'offline_storage.dart';
import 'pixiv_store.dart';

/// 外部内容源（Pixiv / E-Hentai）的已完成下载条目。
///
/// 这些下载与 JM 的 [DownloadService] 索引完全隔离：Pixiv 记录在
/// [PixivStore.downloads]，E-Hentai 以 zip 文件形式落在 EHentaiDownloads 目录。
/// 本模型把两者统一成可在「离线」页展示、可分享打开的条目。
class ExternalOfflineItem {
  const ExternalOfflineItem({
    required this.key,
    required this.title,
    required this.source,
    required this.pageCount,
    required this.paths,
    this.bytes = 0,
  });

  final String key;
  final String title;
  final String source; // 'pixiv' | 'ehentai'
  final int pageCount;
  final List<String> paths;
  final int bytes;

  bool get isZip => paths.length == 1 && paths.first.toLowerCase().endsWith('.zip');
}

/// 扫描 Pixiv / E-Hentai 已下载内容，供离线页统一展示。
class ExternalOfflineScanner {
  ExternalOfflineScanner({this.pixivStore, this.rootOverride});

  final PixivStore? pixivStore;
  final String? rootOverride;

  /// 聚合三站之外的两个外部源下载。永不抛异常（离线页不可因磁盘问题崩溃）。
  Future<List<ExternalOfflineItem>> scan() async {
    final result = <ExternalOfflineItem>[];
    try {
      result.addAll(await _scanPixiv());
    } catch (_) {}
    try {
      result.addAll(await _scanEhentai());
    } catch (_) {}
    return result;
  }

  /// Pixiv：按下载索引里的作品 id 分组（key 形如 `12345_1`）。
  Future<List<ExternalOfflineItem>> _scanPixiv() async {
    final store = pixivStore;
    if (store == null) return const <ExternalOfflineItem>[];
    final downloads = store.downloads;
    if (downloads.isEmpty) return const <ExternalOfflineItem>[];

    final byId = <int, List<String>>{};
    for (final entry in downloads.entries) {
      final id = int.tryParse(entry.key.split('_').first);
      if (id == null) continue;
      final path = entry.value;
      final file = File(path);
      if (!await file.exists()) continue;
      byId.putIfAbsent(id, () => <String>[]).add(path);
    }
    // 标题优先用本地收藏里的作品名；否则用 `Pixiv #id`。
    final favTitles = <int, String>{
      for (final f in store.favorites) f.id: f.title,
    };
    final items = <ExternalOfflineItem>[];
    for (final entry in byId.entries) {
      final paths = entry.value..sort();
      var bytes = 0;
      for (final p in paths) {
        try {
          bytes += await File(p).length();
        } catch (_) {}
      }
      items.add(ExternalOfflineItem(
        key: 'pixiv_${entry.key}',
        title: favTitles[entry.key]?.isNotEmpty == true
            ? favTitles[entry.key]!
            : 'Pixiv #${entry.key}',
        source: 'pixiv',
        pageCount: paths.length,
        paths: List<String>.unmodifiable(paths),
        bytes: bytes,
      ));
    }
    items.sort((a, b) => b.key.compareTo(a.key));
    return items;
  }

  /// E-Hentai：扫描 EHentaiDownloads 目录下所有非空 zip。
  Future<List<ExternalOfflineItem>> _scanEhentai() async {
    final dir = await OfflineStorage.subDirectory(
      'EHentaiDownloads',
      rootOverride: rootOverride,
    );
    if (dir == null || !await dir.exists()) return const <ExternalOfflineItem>[];
    final zips = await dir
        .list()
        .where((e) => e is File && e.path.toLowerCase().endsWith('.zip'))
        .cast<File>()
        .toList();
    final items = <ExternalOfflineItem>[];
    for (final zip in zips) {
      try {
        final size = await zip.length();
        if (size <= 0) continue;
        var title = zip.uri.pathSegments.isNotEmpty
            ? zip.uri.pathSegments.last
            : zip.path.split(RegExp(r'[\\/]')).last;
        if (title.toLowerCase().endsWith('.zip')) {
          title = title.substring(0, title.length - 4);
        }
        items.add(ExternalOfflineItem(
          key: 'ehentai_${zip.path}',
          title: title,
          source: 'ehentai',
          pageCount: 0, // zip 内页数需解压才知，下载时已知但此处不重复解析。
          paths: <String>[zip.path],
          bytes: size,
        ));
      } catch (_) {}
    }
    items.sort((a, b) => b.key.compareTo(a.key));
    return items;
  }
}
