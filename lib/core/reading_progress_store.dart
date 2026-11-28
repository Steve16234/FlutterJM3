import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:path_provider/path_provider.dart';

/// 记住每个章节（在线 / 离线）上次读到的页，重进时直接续读。
///
/// 存在 support 目录的 reading_progress.json，key 用
/// `online:<albumId>` / `offline:<chapterKey>`，与缓存/账号体系解耦。
class ReadingProgressStore {
  ReadingProgressStore._();

  static const String _fileName = 'reading_progress.json';
  static Map<String, int>? _cache;

  static Future<Map<String, int>> _load() async {
    final cached = _cache;
    if (cached != null) return cached;
    final map = <String, int>{};
    final file = await _file();
    if (file != null && await file.exists()) {
      try {
        final decoded = jsonDecode(await file.readAsString());
        if (decoded is Map) {
          decoded.forEach((key, value) {
            final page = value is int ? value : int.tryParse('$value');
            if (page != null && page > 0) map['$key'] = page;
          });
        }
      } catch (_) {}
    }
    _cache = map;
    return map;
  }

  static Future<int?> get(String key) async {
    final map = await _load();
    return map[key];
  }

  /// 记录进度；写盘合并短时间内的多次调用（滚动时页码会频繁变化）。
  static Future<void> set(String key, int page) async {
    if (page < 1) return;
    final map = await _load();
    if (map[key] == page) return;
    map[key] = page;
    unawaited(_persist());
  }

  // 串行化写盘：滚动时 set() 会被高频调用，若每次都 unawaited(_persist())，
  // 多个 _persist 会并发写同一个 .tmp 再各自 rename，触发 FileSystemException
  // 或让旧内容覆盖新内容。用一条 Future 链把它们排队，且合并为「最后一次为准」。
  static Future<void> _writeChain = Future<void>.value();

  static Future<void> _persist() {
    final task = _writeChain.catchError((_) {}).then((_) async {
      final file = await _file();
      if (file == null || _cache == null) return;
      try {
        final snapshot = jsonEncode(_cache);
        final tmp = File('${file.path}.tmp');
        await tmp.writeAsString(snapshot, flush: true);
        await tmp.rename(file.path);
      } catch (_) {}
    });
    _writeChain = task;
    return task;
  }

  static String onlineKey(String albumId) => 'online:$albumId';
  static String offlineKey(String chapterKey) => 'offline:$chapterKey';

  static Future<File?> _file() async {
    try {
      final dir = await getApplicationSupportDirectory();
      if (!await dir.exists()) await dir.create(recursive: true);
      return File('${dir.path}${Platform.pathSeparator}$_fileName');
    } catch (_) {
      return null;
    }
  }
}
