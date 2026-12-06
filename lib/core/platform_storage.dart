import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive_io.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/services.dart' show MethodChannel;
import 'package:path_provider/path_provider.dart';

import 'window_platform.dart';

/// 离线下载与分享的存储层。
///
/// **Android** 走原生 `flutterjm/storage` 通道：文件落在应用外部私有目录
/// `Android/data/<包名>/files/JMComic`，可选的相册入库走 MediaStore，分享走
/// 系统分享面板。**Windows / Linux / macOS** 没有这些系统服务，于是直接在
/// Dart 里读写用户可见的 `<文档>/JMComic`：分享退化为「在资源管理器中定位」，
/// 相册开关是空操作。
///
/// 两条实现对上层保持同一套语义（[DownloadService] 与离线阅读器只认这些）：
/// * 传入的相对路径都是 POSIX 风格、相对存储根，`JMComic/` 前缀会被剥掉；
/// * 返回值都是绝对路径（Windows 上是 `\` 分隔的原生路径）。
class PlatformStorage {
  const PlatformStorage._();

  static const MethodChannel _channel = MethodChannel('flutterjm/storage');

  /// 有原生实现的平台。iOS 没有实现这套通道（本项目只发 Android 包），
  /// 因此在 iOS 上同样走 Dart 落盘，不会抛 MissingPluginException。
  static bool get _native => Platform.isAndroid;

  static String? _root;

  /// 用户在设置里选的下载目录（持久化在 `download_dir.json`）。
  static String? _customRoot;
  static bool _customLoaded = false;

  /// 仅供测试：把根目录换成临时目录（传 null 恢复默认的 `<文档>/JMComic`）。
  @visibleForTesting
  static void debugOverrideRoot(String? path) {
    _root = path;
  }

  /// 存储根目录的绝对路径；拿不到（无权限 / 无文档目录）时返回 null。
  static Future<String?> rootPath() async {
    if (_native) {
      try {
        return await _channel.invokeMethod<String>('rootPath');
      } catch (_) {
        return null;
      }
    }
    return _desktopRoot();
  }

  /// 桌面端的根目录：优先 `<文档>/JMComic`，建不出来时逐级兜底。
  ///
  /// 放「文档」而不是 AppData，是为了让用户在资源管理器里能直接看到下载的
  /// 章节。但文档目录并不总是可写（被安全软件保护、被重定向、进程以受限
  /// 令牌运行等），所以按下面的顺序挑第一个**真的能建出来**的：
  /// 文档 → 应用支持目录 → exe 所在目录（便携版） → 系统临时目录。
  /// 全都失败才返回 null。
  static Future<String?> _desktopRoot() async {
    final cached = _root;
    if (cached != null) return cached;

    // 用户自定义的目录优先；它失效（被删、被移走、不可写）时静默回落到默认链。
    final custom = await customRootPath();
    if (custom != null) {
      final dir = Directory(custom);
      try {
        if (!await dir.exists()) await dir.create(recursive: true);
        _root = dir.path;
        return _root;
      } catch (_) {
        // 自定义目录不可用：继续走默认链。
      }
    }

    for (final base in await _desktopCandidates()) {
      final dir = Directory('${base.path}${Platform.pathSeparator}JMComic');
      try {
        if (!await dir.exists()) await dir.create(recursive: true);
        _root = dir.path;
        return _root;
      } catch (_) {
        // 换下一个候选目录。
      }
    }
    return null;
  }

  static Future<List<Directory>> _desktopCandidates() async {
    final out = <Directory>[];
    try {
      out.add(await getApplicationDocumentsDirectory());
    } catch (_) {}
    try {
      out.add(await getApplicationSupportDirectory());
    } catch (_) {}
    try {
      // 便携版：exe 旁边。装在 Program Files 下会失败，失败就继续往下兜。
      out.add(File(Platform.resolvedExecutable).parent);
    } catch (_) {}
    out.add(Directory.systemTemp);
    return out;
  }

  /// 用户在设置里选的自定义下载目录；没设过返回 null。
  static Future<String?> customRootPath() async {
    if (_native) return null;
    if (_customLoaded) return _customRoot;
    _customLoaded = true;
    try {
      final support = await getApplicationSupportDirectory();
      final file = File(
        '${support.path}${Platform.pathSeparator}download_dir.json',
      );
      if (await file.exists()) {
        final decoded = jsonDecode(await file.readAsString());
        if (decoded is Map && decoded['path'] is String) {
          final path = (decoded['path'] as String).trim();
          if (path.isNotEmpty) _customRoot = path;
        }
      }
    } catch (_) {
      // 读不到就当没设置过。
    }
    return _customRoot;
  }

  /// 设置自定义下载目录；传 null 表示恢复默认位置。
  ///
  /// 会先试着把目录建出来（建不出来直接返回 false，避免把一个不可写的路径
  /// 存进去、之后下载全部失败）。成功后清掉 [rootPath] 的缓存并落盘。
  static Future<bool> setCustomRoot(String? path) async {
    if (_native) return false;
    final value = (path == null || path.trim().isEmpty) ? null : path.trim();
    if (value != null) {
      try {
        final dir = Directory(value);
        if (!await dir.exists()) await dir.create(recursive: true);
      } catch (_) {
        return false;
      }
    }
    _customRoot = value;
    _customLoaded = true;
    _root = null;
    try {
      final support = await getApplicationSupportDirectory();
      final file = File(
        '${support.path}${Platform.pathSeparator}download_dir.json',
      );
      await file.writeAsString(jsonEncode(<String, dynamic>{'path': value ?? ''}));
    } catch (_) {
      // 落盘失败不影响本次使用（下次启动会回到默认位置）。
    }
    return true;
  }

  /// 把相对路径解析成根目录下的绝对路径，越界（`..`）返回 null。
  static Future<String?> _resolve(String relative) async {
    final root = await _desktopRoot();
    if (root == null) return null;
    var rel = relative.replaceAll('\\', '/');
    while (rel.startsWith('/')) {
      rel = rel.substring(1);
    }
    final parts = <String>[];
    for (final part in rel.split('/')) {
      if (part.isEmpty || part == '.') continue;
      if (part == '..') return null; // 阻断目录穿越
      parts.add(part);
    }
    if (parts.isEmpty) return root;
    return '$root${Platform.pathSeparator}${parts.join(Platform.pathSeparator)}';
  }

  static Future<File?> _fileFor(String relative) async {
    final path = await _resolve(relative);
    return path == null ? null : File(path);
  }

  static Future<Directory?> _dirFor(String relative) async {
    final path = await _resolve(relative);
    return path == null ? null : Directory(path);
  }

  /// 落一张页面图，返回绝对路径。`showInGallery` 只有 Android 有意义。
  static Future<String?> savePage(
    Uint8List bytes,
    String relative, {
    bool showInGallery = false,
  }) async {
    if (_native) {
      try {
        return await _channel.invokeMethod<String>('savePage', <String, dynamic>{
          'bytes': bytes,
          'relative': relative,
          'showInGallery': showInGallery,
        });
      } catch (_) {
        return null;
      }
    }
    final file = await _fileFor(relative);
    if (file == null) return null;
    try {
      await file.parent.create(recursive: true);
      await file.writeAsBytes(bytes, flush: true);
      return file.path;
    } catch (_) {
      return null;
    }
  }

  /// 目录下的页文件名（已排序，隐藏文件除外）。
  static Future<List<String>> listPages(String relative) async {
    if (_native) {
      try {
        final list = await _channel.invokeMethod<List<dynamic>>(
          'listPages',
          <String, dynamic>{'relative': relative},
        );
        return list?.map((e) => e.toString()).toList() ?? const <String>[];
      } catch (_) {
        return const <String>[];
      }
    }
    final dir = await _dirFor(relative);
    if (dir == null) return const <String>[];
    try {
      if (!await dir.exists()) return const <String>[];
      final names = <String>[];
      await for (final entity in dir.list(followLinks: false)) {
        if (entity is! File) continue;
        final name = _basename(entity.path);
        if (name.startsWith('.')) continue;
        names.add(name);
      }
      names.sort();
      return names;
    } catch (_) {
      return const <String>[];
    }
  }

  /// 文件字节数；不存在返回 0。断点续传用它判断已下多少。
  static Future<int> fileSize(String relative) async {
    if (_native) {
      try {
        return await _channel.invokeMethod<int>('fileSize', <String, dynamic>{
              'relative': relative,
            }) ??
            0;
      } catch (_) {
        return 0;
      }
    }
    final file = await _fileFor(relative);
    if (file == null) return 0;
    try {
      return await file.exists() ? await file.length() : 0;
    } catch (_) {
      return 0;
    }
  }

  static Future<bool> deleteFile(String relative) async {
    if (_native) {
      try {
        return await _channel.invokeMethod<bool>('deleteFile', <String, dynamic>{
              'relative': relative,
            }) ??
            false;
      } catch (_) {
        return false;
      }
    }
    final file = await _fileFor(relative);
    if (file == null) return false;
    try {
      if (await file.exists()) await file.delete();
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> moveFile(String from, String to) async {
    if (_native) {
      try {
        return await _channel.invokeMethod<bool>('moveFile', <String, dynamic>{
              'from': from,
              'to': to,
            }) ??
            false;
      } catch (_) {
        return false;
      }
    }
    final src = await _fileFor(from);
    final dst = await _fileFor(to);
    if (src == null || dst == null) return false;
    try {
      if (!await src.exists()) return false;
      await dst.parent.create(recursive: true);
      if (await dst.exists()) await dst.delete();
      await src.rename(dst.path);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// 把目录里指定的页（`names` 为空表示全部）打成 zip，返回绝对路径。
  ///
  /// 桌面端用 `package:archive` 的 [ZipFileEncoder] 生成，包内条目只保留
  /// 文件名（与 Android 侧的原生实现一致），解压后不会再套一层目录。
  static Future<String?> makeZip(
    String relativeDir,
    List<String>? names,
    String zipName,
  ) async {
    if (_native) {
      try {
        return await _channel.invokeMethod<String>('makeZip', <String, dynamic>{
          'relativeDir': relativeDir,
          'names': names,
          'zipName': zipName,
        });
      } catch (_) {
        return null;
      }
    }
    final dir = await _dirFor(relativeDir);
    if (dir == null) return null;
    final files = <File>[];
    try {
      if (!await dir.exists()) return null;
      if (names == null || names.isEmpty) {
        await for (final entity in dir.list(followLinks: false)) {
          if (entity is File && !_basename(entity.path).startsWith('.')) {
            files.add(entity);
          }
        }
        files.sort((a, b) => _basename(a.path).compareTo(_basename(b.path)));
      } else {
        for (final name in names) {
          final file = File('${dir.path}${Platform.pathSeparator}$name');
          if (await file.exists()) files.add(file);
        }
      }
    } catch (_) {
      return null;
    }
    if (files.isEmpty) return null;

    final shareDir = await _shareDir();
    if (shareDir == null) return null;
    final zip = File(
      '${shareDir.path}${Platform.pathSeparator}${_cleanFileName(zipName, fallback: 'comic.zip')}',
    );
    try {
      if (await zip.exists()) await zip.delete();
      final encoder = ZipFileEncoder()..create(zip.path);
      try {
        for (final file in files) {
          encoder.addFileSync(file, _basename(file.path));
        }
      } finally {
        encoder.closeSync();
      }
      return zip.path;
    } catch (_) {
      return null;
    }
  }

  /// 分享（或桌面端的「在文件管理器中显示」）。`paths` 是绝对路径。
  static Future<bool> shareFiles(
    List<String> paths, {
    String mime = '*/*',
    String title = '',
  }) async {
    if (_native) {
      try {
        return await _channel.invokeMethod<bool>('shareFiles', <String, dynamic>{
              'paths': paths,
              'mime': mime,
              'title': title,
            }) ??
            false;
      } catch (_) {
        return false;
      }
    }
    final existing = <String>[];
    for (final path in paths) {
      try {
        if (await File(path).exists()) existing.add(path);
      } catch (_) {}
    }
    if (existing.isEmpty) return false;
    try {
      if (Platform.isWindows) {
        // 资源管理器：只有一个文件时选中它，多文件时打开所在目录。
        if (existing.length == 1) {
          await Process.start('explorer.exe', <String>['/select,${existing.first}']);
        } else {
          await Process.start('explorer.exe', <String>[_dirname(existing.first)]);
        }
        return true;
      }
      if (Platform.isMacOS) {
        await Process.start('open', <String>['-R', existing.first]);
        return true;
      }
      await Process.start('xdg-open', <String>[_dirname(existing.first)]);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// 在系统文件管理器中打开一个目录（桌面端）。Android 没有对应语义。
  static Future<bool> openDirectory(String path) async {
    if (_native) return false;
    try {
      final dir = Directory(path);
      if (!await dir.exists()) return false;
      if (Platform.isWindows) {
        // 先试原生 SHOpenFolderAndSelectItems（正规做法）。提权（管理员）运行时
        // Windows 的 UIPI 会拦住提权进程驱动非提权的资源管理器，返回
        // E_ACCESSDENIED；此时再兜一层 explorer.exe（受限环境里可能起得来）。
        if (await WindowPlatform.openPath(path)) return true;
        try {
          await Process.start('explorer.exe', <String>[path]);
        } catch (_) {}
        // 返回 false 让调用方给出"路径已复制"的兜底提示，而不是假装成功。
        return false;
      }
      if (Platform.isMacOS) {
        await Process.start('open', <String>[path]);
        return true;
      }
      await Process.start('xdg-open', <String>[path]);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// 相册可见性（Android MediaStore）。桌面端没有相册，恒为空操作。
  static Future<void> setGalleryVisible(bool visible) async {
    if (!_native) return;
    try {
      await _channel.invokeMethod<void>('setGalleryVisible', <String, dynamic>{
        'visible': visible,
      });
    } catch (_) {}
  }

  /// 删除整个下载根目录（设置页「清空下载」用，当前界面未接入）。
  static Future<bool> deleteAll() async {
    if (_native) {
      try {
        return await _channel.invokeMethod<bool>('deleteAll') ?? false;
      } catch (_) {
        return false;
      }
    }
    final root = await _desktopRoot();
    if (root == null) return false;
    try {
      final dir = Directory(root);
      if (await dir.exists()) await dir.delete(recursive: true);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// 分享 / 打包用的临时目录：`<缓存目录>/share`；缓存目录不可用时退到系统临时目录。
  static Future<Directory?> _shareDir() async {
    Directory? base;
    try {
      base = await getApplicationCacheDirectory();
    } catch (_) {
      base = null;
    }
    base ??= Directory.systemTemp;
    try {
      final dir = Directory('${base.path}${Platform.pathSeparator}share');
      if (!await dir.exists()) await dir.create(recursive: true);
      return dir;
    } catch (_) {
      return null;
    }
  }

  /// Windows 文件名清洗：非法字符、结尾的点与空格、以及 `CON`/`NUL`/`COM1`
  /// 这类保留名都会被系统拒绝，统一换成下划线。
  static String _cleanFileName(String name, {String fallback = 'file'}) {
    var value = name.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
    value = value.replaceAll(RegExp(r'[\x00-\x1f]'), '').trim();
    while (value.endsWith('.') || value.endsWith(' ')) {
      value = value.substring(0, value.length - 1);
    }
    if (value.isEmpty) return fallback;
    final stem = value.split('.').first.toUpperCase();
    const reserved = <String>{
      'CON', 'PRN', 'AUX', 'NUL', //
      'COM1', 'COM2', 'COM3', 'COM4', 'COM5', 'COM6', 'COM7', 'COM8', 'COM9',
      'LPT1', 'LPT2', 'LPT3', 'LPT4', 'LPT5', 'LPT6', 'LPT7', 'LPT8', 'LPT9',
    };
    if (reserved.contains(stem)) return '_$value';
    return value;
  }

  static String _basename(String path) {
    final parts = path.split(RegExp(r'[\\/]')).where((e) => e.isNotEmpty);
    return parts.isEmpty ? path : parts.last;
  }

  static String _dirname(String path) {
    final index = path.lastIndexOf(RegExp(r'[\\/]'));
    return index <= 0 ? path : path.substring(0, index);
  }
}
