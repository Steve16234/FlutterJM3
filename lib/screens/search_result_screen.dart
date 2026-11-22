import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';

import '../data/models.dart';
import '../state/app_state.dart';
import '../ui/icons/icons.dart';
import '../ui/page.dart';
import '../ui/search_field.dart';
import '../ui/states.dart';
import '../widgets/openable_album.dart';
import '../l10n/l10n.dart';

/// 独立的搜索结果页：顶部搜索框预填关键词，可改词回车重搜；下面是分页结果。
///
/// 详情页标签点击后进这一页，用户不必退回首页搜索面板就能换词。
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
  final ValueNotifier<bool> _refreshing = ValueNotifier<bool>(false);

  late String _keyword = widget.keyword.trim();
  int _page = 0;
  bool _loading = false;
  bool _hasMore = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _input.text = _keyword;
    _controller.addListener(_onScroll);
    _load(reset: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    _input.dispose();
    _refreshing.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_controller.hasClients) return;
    if (_controller.position.pixels >=
        _controller.position.maxScrollExtent - 480) {
      _load();
    }
  }

  /// 拉一页。[reset] 表示换词后从头搜（清空旧结果）。
  Future<void> _load({bool reset = false}) async {
    if (_loading || (!reset && !_hasMore)) return;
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
    try {
      final json = await context.read<AppState>().client.search(keyword, page: next);
      if (!mounted || keyword != _keyword) return;
      final result = PagedAlbums.fromJson(json, page: next);
      setState(() {
        _items.addAll(result.items);
        _page = next;
        _hasMore = result.items.isNotEmpty &&
            (result.total <= 0 || _items.length < result.total);
        _loading = false;
      });
    } catch (e) {
      if (!mounted || keyword != _keyword) return;
      setState(() {
        _error = '$e';
        _loading = false;
        if (reset) _hasMore = false;
      });
    } finally {
      if (mounted) _refreshing.value = false;
    }
  }

  /// 搜索框回车：改词重搜。
  void _submit(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty || trimmed == _keyword) return;
    context.read<AppState>().addSearchHistory(trimmed);
    setState(() => _keyword = trimmed);
    _load(reset: true);
  }

  void _refresh() => _load(reset: true);

  @override
  Widget build(BuildContext context) {
    final imgHost = context.watch<AppState>().imgHost;
    return JmPage(
      title: context.l10n.searchTitle,
      loading: _refreshing,
      showBack: true,
      bottom: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: JmSearchField(
          controller: _input,
          hint: context.l10n.searchHint,
          onSubmitted: _submit,
          onClear: () => _input.clear(),
        ),
      ),
      body: _body(imgHost),
    );
  }

  Widget _body(String imgHost) {
    if (_items.isEmpty) {
      if (_loading) return JmLoading(label: context.l10n.searching);
      if (_error != null) return JmError(message: _error!, onRetry: _refresh);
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
}
