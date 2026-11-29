import '../data/models.dart';

/// 本地列表的搜索匹配：标题 / 作者 / 分类 / 标签，忽略大小写，子串命中。
///
/// 收藏页和历史页共用这一套（条目本身是本地数据，不联网）。
bool albumMatchesQuery(AlbumSummary album, String query) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return true;
  final fields = <String>[
    album.name,
    album.author,
    album.categoryTitle,
    album.categorySubTitle,
    ...album.tags,
  ];
  for (final field in fields) {
    final value = field.trim().toLowerCase();
    if (value.isEmpty) continue;
    if (value.contains(q)) return true;
  }
  return false;
}

/// 过滤一组作品（保留顺序）。
List<AlbumSummary> filterAlbumsByQuery(
  List<AlbumSummary> items,
  String query,
) {
  if (query.trim().isEmpty) return items;
  return items
      .where((a) => albumMatchesQuery(a, query))
      .toList(growable: false);
}
