import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import 'external_offline.dart';

/// 外部离线条目（Pixiv 多图 / E-Hentai zip）的图片数据源。
///
/// 完全走本地磁盘，不发任何网络请求：
/// - Pixiv：[ExternalOfflineItem.paths] 是每张图片的文件路径；
/// - E-Hentai：[ExternalOfflineItem.paths] 只有一个 zip，用 [ZipDecoder] 解出图片。
///
/// 抽成独立类便于在测试里用临时目录验证，而不依赖真实下载目录。
class ExternalPreviewSource {
  ExternalPreviewSource(this.item);

  final ExternalOfflineItem item;

  /// 按页序返回图片原始字节；非图片条目会被过滤，解压/读档失败返回空列表。
  Future<List<Uint8List>> pages() async {
    try {
      if (item.isZip) return await _fromZip();
      return await _fromFiles();
    } catch (_) {
      return const <Uint8List>[];
    }
  }

  Future<List<Uint8List>> _fromFiles() async {
    final paths = List<String>.from(item.paths)..sort(_comparePageName);
    final result = <Uint8List>[];
    for (final path in paths) {
      if (!_isImage(path)) continue;
      try {
        final file = File(path);
        if (!await file.exists()) continue;
        final bytes = await file.readAsBytes();
        if (bytes.isNotEmpty) result.add(bytes);
      } catch (_) {}
    }
    return result;
  }

  Future<List<Uint8List>> _fromZip() async {
    if (item.paths.isEmpty) return const <Uint8List>[];
    final zip = File(item.paths.first);
    if (!await zip.exists()) return const <Uint8List>[];
    final archive = ZipDecoder().decodeBytes(await zip.readAsBytes());
    final files = archive.files
        .where((f) => f.isFile && _isImage(f.name))
        .toList()
      ..sort((a, b) => _comparePageName(a.name, b.name));
    final result = <Uint8List>[];
    for (final file in files) {
      final content = file.content;
      if (content.isNotEmpty) result.add(Uint8List.fromList(content));
    }
    return result;
  }

  static bool _isImage(String path) {
    final lower = path.toLowerCase();
    return lower.endsWith('.png') ||
        lower.endsWith('.webp') ||
        lower.endsWith('.gif') ||
        lower.endsWith('.jpg') ||
        lower.endsWith('.jpeg') ||
        lower.endsWith('.bmp') ||
        lower.endsWith('.avif');
  }

  /// 00001.png 按数字排，避免 10 排到 2 前面；zip 内文件名同理。
  static int _comparePageName(String a, String b) {
    final an = _leadingNumber(_basename(a));
    final bn = _leadingNumber(_basename(b));
    if (an != null && bn != null && an != bn) return an.compareTo(bn);
    return _basename(a).compareTo(_basename(b));
  }

  static String _basename(String path) =>
      path.split(RegExp(r'[\\/]')).where((e) => e.isNotEmpty).last;

  static int? _leadingNumber(String name) =>
      int.tryParse(RegExp(r'^(\d+)').firstMatch(name)?.group(1) ?? '');
}
