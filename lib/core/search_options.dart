// 搜索排序 / 时间范围 / 搜索范围的取值集合。
//
// 这些值直接对应 JM 网关 `search` 接口的 `o`（order）、`t`（time）、`t2`（范围）
// 参数，见 `GatewayClient.search`。集中成枚举是为了：
// * 设置页、结果页共用同一份取值，避免字符串到处硬编码写错；
// * 给每个值一份稳定的存储名（写 settings.json）与四语标签。

/// 搜索排序方式（`o` 参数）。
enum SearchOrder {
  /// 默认 / 最新（网关用空串表示默认，等价于最新）。
  latest('', 'latest'),

  /// 最多浏览（`mv`）。
  views('mv', 'views'),

  /// 最多喜欢（`tf`）。
  likes('tf', 'likes'),

  /// 最多图片（`mp`）。
  pictures('mp', 'pictures'),

  /// 最多评论（`md`）。
  comments('md', 'comments');

  const SearchOrder(this.apiValue, this.storageName);

  /// 传给网关 `o` 参数的值。
  final String apiValue;

  /// 写入设置的稳定键名（不随显示文案变化）。
  final String storageName;

  static SearchOrder fromStorage(Object? value) {
    if (value is String) {
      for (final order in SearchOrder.values) {
        if (order.storageName == value || order.apiValue == value) {
          return order;
        }
      }
    }
    return SearchOrder.latest;
  }

  /// 四语标签键（`jm_strings.dart` 里的 key）。
  String get labelKey => 'searchOrder${_capitalize(storageName)}';

  static String _capitalize(String s) =>
      s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
}

/// 搜索时间范围（`t` 参数）。
enum SearchTime {
  all('a', 'all'),
  today('t', 'today'),
  week('w', 'week'),
  month('m', 'month');

  const SearchTime(this.apiValue, this.storageName);

  final String apiValue;
  final String storageName;

  static SearchTime fromStorage(Object? value) {
    if (value is String) {
      for (final time in SearchTime.values) {
        if (time.storageName == value || time.apiValue == value) return time;
      }
    }
    return SearchTime.all;
  }

  String get labelKey => 'searchTime${_capitalize(storageName)}';

  static String _capitalize(String s) =>
      s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
}

/// 搜索范围（`t2` 参数 / main_tag）。
enum SearchScope {
  all('', 'all'),
  work('1', 'work'),
  author('2', 'author'),
  tag('3', 'tag'),
  actor('4', 'actor');

  const SearchScope(this.apiValue, this.storageName);

  final String apiValue;
  final String storageName;

  static SearchScope fromStorage(Object? value) {
    if (value is String) {
      for (final scope in SearchScope.values) {
        if (scope.storageName == value || scope.apiValue == value) {
          return scope;
        }
      }
    }
    return SearchScope.all;
  }

  String get labelKey => 'searchScope${_capitalize(storageName)}';

  static String _capitalize(String s) =>
      s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
}
