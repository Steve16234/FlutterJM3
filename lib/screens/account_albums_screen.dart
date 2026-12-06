import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';

import '../data/account_models.dart';
import '../l10n/l10n.dart';
import '../core/album_layout.dart';
import '../core/album_search.dart';
import '../data/models.dart';
import '../state/app_state.dart';
import '../ui/album_layout_toggle.dart';
import '../ui/icons/icons.dart';
import '../ui/page.dart';
import '../ui/search_field.dart';
import '../ui/states.dart';
import '../widgets/openable_album.dart';

/// 账号相关列表：我的收藏 / 浏览历史 / 我的关注。
///
/// 分页滚动加载（[loader] 由调用方给出，对应 `favorite` / `watch_list` /
/// `album_tracking` 三个接口）。
///
/// 表现层：prism_ui。**没有下拉刷新**（prism 里不存在 `RefreshIndicator`），
/// 刷新改到 bar 的刷新按钮；上拉加载更多与原来的阈值 / 页码逻辑保持不变。
class AccountAlbumsScreen extends StatefulWidget {
  const AccountAlbumsScreen({
    super.key,
    required this.title,
    required this.loader,
    this.emptyMessage,
    this.searchable = false,
  });

  final String title;
  final Future<AccountAlbumPage> Function(int page) loader;

  /// 空列表时的提示；`null` 时用 [JmStrings.emptyHere]。
  final String? emptyMessage;

  /// 是否在顶部提供本地搜索（标题 / 标签）。浏览历史用它。
  final bool searchable;

  @override
  State<AccountAlbumsScreen> createState() => _AccountAlbumsScreenState();
}

class _AccountAlbumsScreenState extends State<AccountAlbumsScreen> {
  final ScrollController _controller = ScrollController();
  final List<AlbumSummary> _items = <AlbumSummary>[];
  final TextEditingController _query = TextEditingController();

  /// 已有数据时的「刷新中」：只点亮 bar 底部的进度条，不把列表换成加载态。
  final ValueNotifier<bool> _refreshing = ValueNotifier<bool>(false);

  int _page = 1;
  bool _loading = true;
  bool _more = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onScroll);
    _query.addListener(_onQueryChanged);
    _load(refresh: true);
  }

  void _onQueryChanged() => setState(() {});

  @override
  void dispose() {
    _controller.removeListener(_onScroll);
    _controller.dispose();
    _query.removeListener(_onQueryChanged);
    _query.dispose();
    _refreshing.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_controller.hasClients) return;
    final position = _controller.position;
    if (position.pixels >= position.maxScrollExtent - 400) {
      _load();
    }
  }

  Future<void> _load({bool refresh = false}) async {
    if (_busy) return;
    if (!refresh && !_more) return;

    _busy = true;
    if (refresh) {
      if (_items.isEmpty) {
        setState(() {
          _loading = true;
          _error = null;
        });
      } else {
        // 已有数据：不闪屏，只在 bar 上显示进度。
        _refreshing.value = true;
        setState(() => _error = null);
      }
    }

    final page = refresh ? 1 : _page;
    try {
      final result = await widget.loader(page);
      if (!mounted) return;
      setState(() {
        if (refresh) _items.clear();
        _items.addAll(result.items);
        _page = page + 1;
        _more = result.hasMore;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '$e';
      });
      // 已有数据时保留旧列表，只用提示条报告失败（整页错误只留给空列表）。
      if (_items.isNotEmpty) {
        BannerHost.maybeOf(context)?.show(
          context.l10n.loadFailed('$e'),
          level: BannerLevel.error,
        );
      }
    } finally {
      _busy = false;
      if (mounted) _refreshing.value = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final imgHost = context.watch<AppState>().imgHost;

    return JmPage(
      title: widget.title,
      loading: _refreshing,
      actions: <JmBarAction>[
        albumLayoutToggleAction(context),
        JmBarAction(
          glyph: AppGlyphs.refresh,
          tooltip: context.l10n.refresh,
          onPressed: () => _load(refresh: true),
        ),
      ],
      bottom: widget.searchable
          ? Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: JmSearchField(
                controller: _query,
                hint: context.l10n.searchInList,
                onClear: () => _query.clear(),
              ),
            )
          : null,
      body: _buildBody(imgHost),
    );
  }

  Widget _buildBody(String imgHost) {
    // 收藏 / 历史 / 关注是用户主动保存的内容，不受内容屏蔽规则影响；
    // 但本地搜索（标题 / 标签）要在这里生效。
    final visible = filterAlbumsByQuery(_items, _query.text);
    if (visible.isEmpty) {
      if (_loading) return const JmLoading();
      if (_error != null) {
        return JmError(
          message: _error!,
          onRetry: () => _load(refresh: true),
        );
      }
      return JmEmpty(message: widget.emptyMessage ?? context.l10n.emptyHere);
    }

    if (currentAlbumLayout(context) == AlbumLayout.list) {
      return PrismListView(
        controller: _controller,
        padding: EdgeInsets.fromLTRB(
          16,
          context.appBarInset + 4,
          16,
          24 + context.bottomInset,
        ),
        gap: 8,
        itemCount: visible.length + (_more ? 1 : 0),
        itemBuilder: (context, index) {
          if (index >= visible.length) {
            return const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Center(child: ActivityIndicator(size: 22)),
            );
          }
          return OpenableAlbumListTile(
            album: visible[index],
            imgHost: imgHost,
          );
        },
      );
    }

    return CustomScrollView(
      controller: _controller,
      slivers: <Widget>[
        SliverPadding(
          // 底部让开系统栏 / 悬浮底栏（`context.bottomInset`，不写死数字）。
          padding: EdgeInsets.fromLTRB(
            16,
            context.appBarInset + 4,
            16,
            24 + context.bottomInset,
          ),
          sliver: SliverGrid(
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 190,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              // 和其它网格保持一致：0.58 会把 AlbumCard 的标题区压到溢出 1px。
              childAspectRatio: 0.52,
            ),
            delegate: SliverChildBuilderDelegate(
              (context, index) {
                // 尾项 = 「还在加载下一页」的转圈格子（原来也是这么做的）。
                if (index >= visible.length) {
                  return const Center(child: ActivityIndicator(size: 22));
                }
                return OpenableAlbumCard(
                  album: visible[index],
                  imgHost: imgHost,
                  index: index,
                );
              },
              childCount: visible.length + (_more ? 1 : 0),
            ),
          ),
        ),
      ],
    );
  }
}
