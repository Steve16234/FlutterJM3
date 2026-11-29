import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// 一个本地自定义收藏分组。
///
/// 纯本地：不依赖账户、不上传，只用来把收藏列表按自己的方式归类。
class LocalFavoriteFolder {
  const LocalFavoriteFolder({
    required this.id,
    required this.name,
    required this.createdAt,
  });

  /// 本地生成的分组 ID（时间戳 + 序号，够用且稳定）。
  final String id;

  /// 用户自定义的名称。
  final String name;

  /// 创建时间戳（毫秒），用于排序。
  final int createdAt;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'name': name,
    'createdAt': createdAt,
  };

  factory LocalFavoriteFolder.fromJson(Map<String, dynamic> json) =>
      LocalFavoriteFolder(
        id: '${json['id'] ?? ''}',
        name: '${json['name'] ?? ''}',
        createdAt: json['createdAt'] is int
            ? json['createdAt'] as int
            : int.tryParse('${json['createdAt'] ?? ''}') ?? 0,
      );
}

/// 本地分组数据：分组定义 + 「作品 → 分组」的归属关系。
class FavoriteFolderData {
  const FavoriteFolderData({
    this.folders = const <LocalFavoriteFolder>[],
    this.assignments = const <String, String>{},
  });

  final List<LocalFavoriteFolder> folders;

  /// `albumId -> folderId`；没有条目表示未分组。
  final Map<String, String> assignments;

  static const FavoriteFolderData empty = FavoriteFolderData();
}

/// 本地收藏分组的持久化：写入 `<appSupportDir>/favorite_folders.json`。
///
/// 与 `SettingsStore` / `HistoryStore` 同一套做法：先写临时文件再 rename，
/// 失败静默，不因为分组存档失败影响收藏浏览。
class FavoriteFolderStore {
  FavoriteFolderStore({this.directory});

  static const String fileName = 'favorite_folders.json';

  final Directory? directory;

  Future<FavoriteFolderData> read() async {
    final file = await _file();
    if (file == null) return FavoriteFolderData.empty;
    try {
      if (!await file.exists()) return FavoriteFolderData.empty;
      final raw = await file.readAsString();
      if (raw.trim().isEmpty) return FavoriteFolderData.empty;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return FavoriteFolderData.empty;
      final folders = (decoded['folders'] as List?)
              ?.whereType<Map>()
              .map((e) => LocalFavoriteFolder.fromJson(e.cast<String, dynamic>()))
              .where((e) => e.id.isNotEmpty)
              .toList(growable: false) ??
          const <LocalFavoriteFolder>[];
      final rawAssignments = decoded['assignments'];
      final assignments = <String, String>{};
      if (rawAssignments is Map) {
        rawAssignments.forEach((key, value) {
          if (key is String && value is String && value.isNotEmpty) {
            assignments[key] = value;
          }
        });
      }
      return FavoriteFolderData(folders: folders, assignments: assignments);
    } catch (_) {
      return FavoriteFolderData.empty;
    }
  }

  Future<void> write(FavoriteFolderData data) async {
    final file = await _file();
    if (file == null) return;
    final payload = jsonEncode(<String, dynamic>{
      'folders': <Map<String, dynamic>>[
        for (final folder in data.folders) folder.toJson(),
      ],
      'assignments': data.assignments,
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
