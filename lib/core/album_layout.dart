/// 漫画列表的展示布局偏好。
///
/// 搜索结果 / 每周必看 / 收藏历史关注等页面共用这一个全局偏好，
/// 由 AppState 持久化。默认列表（一行一个），可切成格子。
enum AlbumLayout {
  list,
  grid;

  String get storageName => switch (this) {
    AlbumLayout.list => 'list',
    AlbumLayout.grid => 'grid',
  };

  static AlbumLayout fromStorage(Object? value) => switch (value) {
    'grid' => AlbumLayout.grid,
    _ => AlbumLayout.list,
  };

  AlbumLayout get other =>
      this == AlbumLayout.list ? AlbumLayout.grid : AlbumLayout.list;
}
