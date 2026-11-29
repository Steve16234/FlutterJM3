import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../data/models.dart';

/// 一条本地收藏。
///
/// 收藏本身是纯本地的（不依赖账户、不上传）；登录后可以手动「同步」把本地
/// 收藏逐个上报到云端，[synced] 用来标记哪些已经上报过，避免重复请求。
class LocalFavorite {
  const LocalFavorite({
    required this.id,
    required this.name,
    required this.author,
    required this.image,
    required this.categoryTitle,
    required this.categorySubTitle,
    required this.tags,
    required this.addedAt,
    this.synced = false,
  });

  final String id;
  final String name;
  final String author;
  final String image;
  final String categoryTitle;
  final String categorySubTitle;
  final List<String> tags;

  /// 收藏时间戳（毫秒）。
  final int addedAt;

  /// 是否已经上报到云端。
  final bool synced;

  /// 转回列表项（收藏页展示、分组、搜索都用这套字段）。
  AlbumSummary toSummary() => AlbumSummary(
    id: id,
    name: name,
    author: author,
    description: '',
    image: image,
    categoryTitle: categoryTitle,
    categorySubTitle: categorySubTitle,
    updateAt: addedAt ~/ 1000,
    addDate: '',
    tags: tags,
  );

  factory LocalFavorite.fromSummary(AlbumSummary album, {int? addedAt}) =>
      LocalFavorite(
        id: album.id,
        name: album.name,
        author: album.author,
        image: album.image,
        categoryTitle: album.categoryTitle,
        categorySubTitle: album.categorySubTitle,
        tags: List<String>.of(album.tags),
        addedAt: addedAt ?? DateTime.now().millisecondsSinceEpoch,
      );

  LocalFavorite copyWith({bool? synced}) => LocalFavorite(
    id: id,
    name: name,
    author: author,
    image: image,
    categoryTitle: categoryTitle,
    categorySubTitle: categorySubTitle,
    tags: tags,
    addedAt: addedAt,
    synced: synced ?? this.synced,
  );

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'name': name,
    'author': author,
    'image': image,
    'categoryTitle': categoryTitle,
    'categorySubTitle': categorySubTitle,
    'tags': tags,
    'addedAt': addedAt,
    'synced': synced,
  };

  factory LocalFavorite.fromJson(Map<String, dynamic> json) => LocalFavorite(
    id: '${json['id'] ?? ''}',
    name: '${json['name'] ?? ''}',
    author: '${json['author'] ?? ''}',
    image: '${json['image'] ?? ''}',
    categoryTitle: '${json['categoryTitle'] ?? ''}',
    categorySubTitle: '${json['categorySubTitle'] ?? ''}',
    tags: (json['tags'] as List?)?.whereType<String>().toList(growable: false) ??
        const <String>[],
    addedAt: json['addedAt'] is int
        ? json['addedAt'] as int
        : int.tryParse('${json['addedAt'] ?? ''}') ?? 0,
    synced: json['synced'] == true,
  );
}

/// 本地收藏的持久化：写入 `<appSupportDir>/local_favorites.json`。
///
/// 与历史 / 分组同一套做法：临时文件 + rename，失败静默。
class LocalFavoriteStore {
  LocalFavoriteStore({this.directory});

  static const String fileName = 'local_favorites.json';

  final Directory? directory;

  Future<List<LocalFavorite>> read() async {
    final file = await _file();
    if (file == null) return const <LocalFavorite>[];
    try {
      if (!await file.exists()) return const <LocalFavorite>[];
      final raw = await file.readAsString();
      if (raw.trim().isEmpty) return const <LocalFavorite>[];
      final decoded = jsonDecode(raw);
      final list = decoded is Map ? decoded['items'] : decoded;
      if (list is! List) return const <LocalFavorite>[];
      return list
          .whereType<Map>()
          .map((e) => LocalFavorite.fromJson(e.cast<String, dynamic>()))
          .where((e) => e.id.isNotEmpty)
          .toList(growable: false);
    } catch (_) {
      return const <LocalFavorite>[];
    }
  }

  Future<void> write(List<LocalFavorite> items) async {
    final file = await _file();
    if (file == null) return;
    final payload = jsonEncode(<String, dynamic>{
      'items': <Map<String, dynamic>>[for (final item in items) item.toJson()],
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
