import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// 一条本地浏览记录。
///
/// 只存展示所需的少量字段，不依赖服务端 —— 浏览历史因此成为纯本地功能，
/// 未登录也能用，也不会上传。
class HistoryEntry {
  const HistoryEntry({
    required this.id,
    required this.name,
    required this.author,
    required this.viewedAt,
    this.tags = const <String>[],
  });

  /// 作品 ID（`aid`）。
  final String id;

  /// 作品标题（记录时的快照）。
  final String name;

  /// 作者（记录时的快照，列表接口通常有）。
  final String author;

  /// 最近一次阅读的时间戳（毫秒）。
  final int viewedAt;

  /// 标签快照（进入阅读器后异步补拉详情得到，用于本地搜索）。
  final List<String> tags;

  HistoryEntry withTags(List<String> value) => HistoryEntry(
    id: id,
    name: name,
    author: author,
    viewedAt: viewedAt,
    tags: value,
  );

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'name': name,
    'author': author,
    'viewedAt': viewedAt,
    'tags': tags,
  };

  factory HistoryEntry.fromJson(Map<String, dynamic> json) => HistoryEntry(
    id: '${json['id'] ?? ''}',
    name: '${json['name'] ?? ''}',
    author: '${json['author'] ?? ''}',
    viewedAt: json['viewedAt'] is int
        ? json['viewedAt'] as int
        : int.tryParse('${json['viewedAt'] ?? ''}') ?? 0,
    tags: (json['tags'] as List?)?.whereType<String>().toList(growable: false) ??
        const <String>[],
  );
}

/// 本地浏览历史：写入 `<appSupportDir>/history.json`。
///
/// 和 `SettingsStore` 一样先写临时文件再改名，避免进程被杀留下半个 JSON；
/// 失败静默，不因为记录历史打断阅读。
class HistoryStore {
  HistoryStore({this.directory});

  static const String fileName = 'history.json';

  /// 最多保留多少条（按最近阅读排序，超出丢最旧的）。
  static const int maxEntries = 300;

  /// 存储目录（测试注入用）；为 null 时用应用的 support 目录。
  final Directory? directory;

  Future<List<HistoryEntry>> read() async {
    final file = await _file();
    if (file == null) return const <HistoryEntry>[];
    try {
      if (!await file.exists()) return const <HistoryEntry>[];
      final raw = await file.readAsString();
      if (raw.trim().isEmpty) return const <HistoryEntry>[];
      final decoded = jsonDecode(raw);
      final list = decoded is Map ? decoded['entries'] : decoded;
      if (list is! List) return const <HistoryEntry>[];
      return list
          .whereType<Map>()
          .map((e) => HistoryEntry.fromJson(e.cast<String, dynamic>()))
          .where((e) => e.id.isNotEmpty)
          .toList(growable: false);
    } catch (_) {
      return const <HistoryEntry>[];
    }
  }

  Future<void> write(List<HistoryEntry> entries) async {
    final file = await _file();
    if (file == null) return;
    final trimmed = entries.length > maxEntries
        ? entries.take(maxEntries).toList(growable: false)
        : entries;
    final payload = jsonEncode(<String, dynamic>{
      'entries': <Map<String, dynamic>>[
        for (final entry in trimmed) entry.toJson(),
      ],
    });
    try {
      final tmp = File('${file.path}.tmp');
      await tmp.writeAsString(payload, flush: true);
      await tmp.rename(file.path);
    } catch (_) {
      // 忽略
    }
  }

  Future<File?> _file() async {
    try {
      final dir = directory ?? await getApplicationSupportDirectory();
      if (!await dir.exists()) await dir.create(recursive: true);
      return File('${dir.path}${Platform.pathSeparator}$fileName');
    } catch (_) {
      return null;
    }
  }
}
