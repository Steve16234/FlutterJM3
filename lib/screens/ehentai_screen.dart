import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

import '../core/ehentai_models.dart';
import '../l10n/l10n.dart';
import '../state/app_state.dart';
import '../ui/icons/icons.dart';
import '../ui/page.dart';
import '../ui/states.dart';
import 'ehentai_detail_screen.dart';
import 'ehentai_image.dart';

/// E-Hentai 内容源主页面（免登录）。
///
/// 首页最新 / 多档榜单 / 关键字搜索 + 网格；详情见 [EhDetailScreen]。
class EhScreen extends StatefulWidget {
  const EhScreen({super.key});

  @override
  State<EhScreen> createState() => _EhScreenState();
}

class _EhScreenState extends State<EhScreen>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  final ValueNotifier<bool> _refreshing = ValueNotifier<bool>(false);
  final TextEditingController _searchCtrl = TextEditingController();

  List<EhGallery> _items = const <EhGallery>[];
  int? _next;
  bool _loading = false;
  bool _loadingMore = false;
  String? _error;
  String _mode = 'latest';
  String? _query;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_items.isEmpty && _error == null && !_loading) _load();
  }

  @override
  void dispose() {
    _refreshing.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load({bool reset = true}) async {
    if (_loading || _loadingMore) return;
    final client = context.app.ehentai;
    final page = reset ? 0 : _next;
    if (!reset && page == null) return;
    setState(() {
      if (reset) {
        _loading = true;
        _error = null;
        _items = const <EhGallery>[];
        _next = null;
      } else {
        _loadingMore = true;
      }
    });
    try {
      final EhPage<EhGallery> result;
      final q = _query;
      if (q != null && q.isNotEmpty) {
        result = await client.search(q, page: page ?? 0);
      } else {
        switch (_mode) {
          case 'yesterday':
            result = await client.ranking(tl: '15', page: page ?? 0);
            break;
          case 'month':
            result = await client.ranking(tl: '13', page: page ?? 0);
            break;
          case 'year':
            result = await client.ranking(tl: '12', page: page ?? 0);
            break;
          case 'all':
            result = await client.ranking(tl: '11', page: page ?? 0);
            break;
          default:
            result = await client.latest(page: page ?? 0);
        }
      }
      if (!mounted) return;
      setState(() {
        _items = reset ? result.items : <EhGallery>[..._items, ...result.items];
        _next = result.nextOffset;
        _loading = false;
        _loadingMore = false;
      });
    } on EhException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadingMore = false;
        _error = e.message;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadingMore = false;
        _error = '$e';
      });
    }
  }

  void _switchMode(String mode) {
    if (_mode == mode && _query == null) return;
    setState(() {
      _mode = mode;
      _query = null;
      _items = const <EhGallery>[];
      _next = null;
    });
    _load();
  }

  Future<void> _search() async {
    final word = _searchCtrl.text.trim();
    if (word.isEmpty) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _query = word;
      _items = const <EhGallery>[];
      _next = null;
    });
    _load();
  }

  void _clearSearch() {
    _searchCtrl.clear();
    setState(() {
      _query = null;
      _items = const <EhGallery>[];
      _next = null;
    });
    _load();
  }

  Future<void> _openDetail(EhGallery gallery) async {
    await Navigator.of(context).push(
      CardPageRoute<void>(builder: (_) => EhDetailScreen(gallery: gallery)),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return JmPage(
      title: context.l10n.ehTitle,
      showBack: false,
      loading: _refreshing,
      actions: <JmBarAction>[
        JmBarAction(
          glyph: AppGlyphs.refresh,
          tooltip: context.l10n.ehRefresh,
          onPressed: () => _load(),
        ),
      ],
      body: _body(context),
    );
  }

  Widget _body(BuildContext context) {
    return CustomScrollView(
      slivers: <Widget>[
        SliverToBoxAdapter(child: _controls(context)),
        if (_loading)
          const JmLoading.sliver()
        else if (_error != null)
          JmError.sliver(message: _error!, onRetry: () => _load())
        else if (_items.isEmpty)
          JmEmpty.sliver(message: context.l10n.ehNoResults, hint: _emptyHint(context))
        else
          _grid(context),
      ],
    );
  }

  String _emptyHint(BuildContext context) {
    final base = context.l10n.ehNoResultsHint;
    final diag = context.app.ehentai.lastWebDiagnostic;
    if (diag == null || diag.isEmpty) return base;
    final short = diag.length > 160 ? '${diag.substring(0, 160)}…' : diag;
    return '$base\n$short';
  }

  Widget _controls(BuildContext context) {
    final s = context.l10n;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, context.appBarInset + 4, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: TextField(
                  controller: _searchCtrl,
                  decoration: InputDecoration(hintText: s.ehSearchHint),
                  onSubmitted: (_) => _search(),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 48,
                height: 48,
                child: FilledButton(
                  onPressed: _search,
                  child: GlyphIcon(AppGlyphs.search, size: 20),
                ),
              ),
            ],
          ),
          if (_query != null) ...<Widget>[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                '${s.ehSearchResultPrefix}$_query',
                style: context.listCaptionStyle,
              ),
            ),
            TextButton(onPressed: _clearSearch, child: Text(s.ehClearSearch)),
          ],
          const SizedBox(height: 12),
          SizedBox(
            height: 40,
            child: SegmentedControl<String>(
              onGlass: true,
              segments: <(String, String)>[
                ('latest', s.ehTabLatest),
                ('yesterday', s.ehTabYesterday),
                ('month', s.ehTabMonth),
                ('year', s.ehTabYear),
                ('all', s.ehTabAll),
              ],
              value: _mode,
              onChanged: _switchMode,
            ),
          ),
        ],
      ),
    );
  }

  Widget _grid(BuildContext context) {
    return SliverGrid(
      gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: context.app.gridMaxExtent,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 0.68,
      ),
      delegate: SliverChildBuilderDelegate(
        (context, index) {
          if (index == _items.length) {
            if (_loadingMore) return const Center(child: Spinner());
            if (_next == null) return const SizedBox.shrink();
            return Center(
              child: TextButton(
                onPressed: () => _load(reset: false),
                child: Text(context.l10n.ehLoadMore),
              ),
            );
          }
          final g = _items[index];
          return _EhTile(gallery: g, onTap: () => _openDetail(g));
        },
        childCount: _items.length + (_next == null ? 0 : 1),
      ),
    );
  }
}

/// 網格卡片：封面 + 標題 + 分類/頁數角標。
class _EhTile extends StatelessWidget {
  const _EhTile({required this.gallery, required this.onTap});

  final EhGallery gallery;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final client = context.app.ehentai;
    return Card(
      onPressed: onTap,
      radius: AppCorner.lg,
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: <Widget>[
                ClipRRect(
                  borderRadius: BorderRadius.vertical(
                    top: Radius.elliptical(AppCorner.lg, AppCorner.lg),
                  ),
                  child: EhImageWidget(
                    url: gallery.cover,
                    client: client,
                  ),
                ),
                if (gallery.pages > 1)
                  Positioned(
                    top: 6,
                    right: 6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: const Color(0x99000000),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '${gallery.pages}P',
                        style: const TextStyle(color: Color(0xFFFFFFFF), fontSize: 11),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: Text(
              gallery.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.listCaptionStyle,
            ),
          ),
        ],
      ),
    );
  }
}
