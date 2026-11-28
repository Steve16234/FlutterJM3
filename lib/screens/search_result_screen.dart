import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';

import '../core/comic_query.dart';
import '../core/search_options.dart';
import '../data/models.dart';
import '../state/app_state.dart';
import '../ui/icons/icons.dart';
import '../ui/page.dart';
import '../ui/search_field.dart';
import '../ui/section.dart';
import '../ui/states.dart';
import '../widgets/album_open_transition.dart';
import '../widgets/openable_album.dart';
import '../l10n/l10n.dart';

/// 独立的搜索结果页：顶部搜索框预填关键词，可改词回车重搜；下面是分页结果。
///
/// 详情页标签点击后进这一页，用户不必退回首页搜索面板就能换词。
///
/// 增强点（v2）：
/// * 顶部一条「筛选」栏：排序 / 时间 / 范围，取值来自 [SearchOrder] /
///   [SearchTime] / [SearchScope]，直接映射网关 `o` / `t` / `t2` 参数；
/// * 输入纯 JM 号时按设置直达作品页（[AppState.searchDirectWhenId]）；
/// * 输入时按搜索历史给出补全建议（[AppState.autoCompleteQuery]）；
/// * 修复换词竞态：新搜索不再被上一次未完成的加载吞掉。
class SearchResultScreen extends StatefulWidget {
  const SearchResultScreen({super.key, required this.keyword});

  final String keyword;

  @override
  State<SearchResultScreen> createState() => _SearchResultScreenState();
}

class _SearchResultScreenState extends State<SearchResultScreen> {
  final List<AlbumSummary> _items = <AlbumSummary>[];
  final ScrollController _controller = ScrollController();
  final TextEditingController _input = TextEditingController();
  final FocusNode _focus = FocusNode();
  final ValueNotifier<bool> _refreshing = ValueNotifier<bool>(false);

  late String _keyword = widget.keyword.trim();
  int _page = 0;
  bool _loading = false;
  bool _hasMore = true;
  String? _error;

  /// 每次换词 / 改筛选自增，用来丢弃「上一次搜索」迟到的响应。
  int _generation = 0;

  // 当前筛选条件；初值取 AppState 里保存的默认偏好。
  late SearchOrder _order;
  late SearchTime _time;
  late SearchScope _scope;

  /// 筛选栏是否展开。
  bool _showFilters = false;

  @override
  void initState() {
    super.initState();
    final app = context.read<AppState>();
    _order = app.searchOrder;
    _time = app.searchTime;
    _scope = app.searchScope;
    _input.text = _keyword;
    _controller.addListener(_onScroll);
    _load(reset: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    _input.dispose();
    _focus.dispose();
    _refreshing.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_controller.hasClients || _loading || !_hasMore) return;
    if (_controller.position.pixels >=
        _controller.position.maxScrollExtent - 480) {
      _load();
    }
  }

  /// 拉一页。[reset] 表示换词 / 改筛选后从头搜（清空旧结果）。
  ///
  /// 修复：旧实现在 `reset` 时仍被开头的 `if (_loading) return` 拦掉，
  /// 用户在上一页还在加载时换词，新词永远搜不出来。现在 `reset` 会强制
  /// 放行，并用 [_generation] 隔离迟到的旧响应。
  Future<void> _load({bool reset = false}) async {
    if (!reset && (_loading || !_hasMore)) return;
    final generation = ++_generation;
    if (reset) {
      setState(() {
        _items.clear();
        _page = 0;
        _hasMore = true;
        _error = null;
        _loading = true;
      });
      _refreshing.value = true;
    } else {
      setState(() {
        _loading = true;
        _error = null;
      });
    }

    final keyword = _keyword;
    final next = _page + 1;
    final app = context.read<AppState>();
    try {
      final json = await app.client.search(
        keyword,
        page: next,
        order: _order.apiValue.isEmpty ? null : _order.apiValue,
        time: _time.apiValue,
        scope: _scope.apiValue.isEmpty ? null : _scope.apiValue,
      );
      // 换词 / 改筛选 / 页面销毁后，迟到的响应一律丢弃。
      if (!mounted || generation != _generation || keyword != _keyword) return;
      final result = PagedAlbums.fromJson(json, page: next);
      setState(() {
        _items.addAll(result.items);
        _page = next;
        _hasMore = result.items.isNotEmpty &&
            (result.total <= 0 || _items.length < result.total);
        _loading = false;
      });
    } catch (e) {
      if (!mounted || generation != _generation || keyword != _keyword) return;
      setState(() {
        _error = '$e';
        _loading = false;
        if (reset) _hasMore = false;
      });
    } finally {
      if (mounted && generation == _generation) _refreshing.value = false;
    }
  }

  /// 搜索框回车：JM 号直达 / 改词重搜。
  void _submit(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return;
    final app = context.read<AppState>();
    // 纯 JM 号：按设置直达作品页，不走关键词搜索。
    final albumId = app.searchDirectWhenId ? albumIdFromQuery(trimmed) : null;
    if (albumId != null) {
      _focus.unfocus();
      openAlbumPreviewFromCenter(context, albumId: albumId);
      return;
    }
    if (trimmed == _keyword && _items.isNotEmpty) return;
    app.addSearchHistory(trimmed);
    setState(() => _keyword = trimmed);
    _load(reset: true);
  }

  void _refresh() => _load(reset: true);

  /// 改筛选：更新条件后立即重搜，不写回全局默认（仅本次会话生效）。
  void _applyFilters({
    SearchOrder? order,
    SearchTime? time,
    SearchScope? scope,
  }) {
    setState(() {
      if (order != null) _order = order;
      if (time != null) _time = time;
      if (scope != null) _scope = scope;
    });
    _load(reset: true);
  }

  /// 输入时给出的历史补全建议（最多 6 条、前缀匹配）。
  List<String> get _suggestions {
    final app = context.read<AppState>();
    if (!app.autoCompleteQuery) return const <String>[];
    final typed = _input.text.trim().toLowerCase();
    if (typed.isEmpty) return const <String>[];
    return app.searchHistory
        .where((h) => h.toLowerCase().contains(typed) && h != _input.text.trim())
        .take(6)
        .toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final imgHost = context.watch<AppState>().imgHost;
    return JmPage(
      title: context.l10n.searchTitle,
      loading: _refreshing,
      showBack: true,
      actions: <JmBarAction>[
        JmBarAction(
          glyph: AppGlyphs.filter,
          tooltip: context.l10n.searchFilter,
          onPressed: () => setState(() => _showFilters = !_showFilters),
        ),
      ],
      bottom: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (_showFilters) _buildFilterBar(),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: JmSearchField(
              controller: _input,
              hint: context.l10n.searchHint,
              onSubmitted: _submit,
              onClear: () => _input.clear(),
            ),
          ),
        ],
      ),
      body: _body(imgHost),
    );
  }

  /// 筛选栏：三行 segmented，改动即重搜。
  Widget _buildFilterBar() {
    final strings = context.l10n;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
      color: context.colorScheme.surfaceContainerLowest,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          _filterRow<SearchOrder>(
            label: strings.searchOrder,
            values: SearchOrder.values,
            value: _order,
            labelOf: (v) => strings.t(v.labelKey),
            onChanged: (v) => _applyFilters(order: v),
          ),
          _filterRow<SearchTime>(
            label: strings.searchTime,
            values: SearchTime.values,
            value: _time,
            labelOf: (v) => strings.t(v.labelKey),
            onChanged: (v) => _applyFilters(time: v),
          ),
          _filterRow<SearchScope>(
            label: strings.searchScope,
            values: SearchScope.values,
            value: _scope,
            labelOf: (v) => strings.t(v.labelKey),
            onChanged: (v) => _applyFilters(scope: v),
          ),
        ],
      ),
    );
  }

  Widget _filterRow<T>({
    required String label,
    required List<T> values,
    required T value,
    required String Function(T) labelOf,
    required ValueChanged<T> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: <Widget>[
          SizedBox(
            width: 48,
            child: Text(
              label,
              style: context.listCaptionStyle,
            ),
          ),
          Expanded(
            child: Wrap(
              spacing: 6,
              children: <Widget>[
                for (final v in values)
                  Chip(
                    label: labelOf(v),
                    selected: v == value,
                    onPressed: () => onChanged(v),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _body(String imgHost) {
    final suggestions = _suggestions;
    if (_items.isEmpty) {
      if (suggestions.isNotEmpty) {
        return _buildSuggestions(suggestions);
      }
      if (_loading) return JmLoading(label: context.l10n.searching);
      if (_error != null) return JmError(message: _error!, onRetry: _refresh);
      // 纯 JM 号时给出「直达」提示，而不是误导性的「无结果」。
      final albumId = albumIdFromQuery(_keyword);
      if (albumId != null && context.read<AppState>().searchDirectWhenId) {
        return NullStatus(
          label: context.l10n.searchDirectIdTip,
          description: albumId,
          illustration: Illustration.search,
        );
      }
      return NullStatus(
        label: context.l10n.searchNoResult(_keyword),
        description: context.l10n.searchTryOther,
        illustration: Illustration.search,
      );
    }
    return PrismListView(
      controller: _controller,
      padding: EdgeInsets.fromLTRB(
        16,
        context.appBarInset + 4,
        16,
        24 + context.bottomInset,
      ),
      gap: 8,
      itemCount: _items.length + (_hasMore || _loading ? 1 : 0),
      itemBuilder: (context, index) {
        if (index == _items.length) {
          if (_loading) {
            return const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Center(child: ActivityIndicator(size: 22)),
            );
          }
          if (_error != null) {
            return Padding(
              padding: const EdgeInsets.all(16),
              child: Center(
                child: TextButton.icon(
                  onPressed: _refresh,
                  icon: GlyphIcon(AppGlyphs.refresh, size: 18),
                  label: Text(context.l10n.loadFailedRetry),
                ),
              ),
            );
          }
          return const SizedBox.shrink();
        }
        return OpenableAlbumListTile(album: _items[index], imgHost: imgHost);
      },
    );
  }

  Widget _buildSuggestions(List<String> suggestions) {
    return ListView(
      padding: EdgeInsets.fromLTRB(
        16,
        context.appBarInset + 4,
        16,
        24 + context.bottomInset,
      ),
      children: <Widget>[
        SectionHeader(title: context.l10n.searchHistory),
        for (final keyword in suggestions)
          PressRegion(
            onTap: () => _submit(keyword),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
              child: Row(
                children: <Widget>[
                  GlyphIcon(
                    AppGlyphs.search,
                    size: 18,
                    color: context.colorScheme.onSurfaceVariant,
                  ),
                  SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      keyword,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyle.body.of(context),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
