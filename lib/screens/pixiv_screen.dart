import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';

import '../core/pixiv_client.dart';
import '../core/pixiv_models.dart';
import '../l10n/l10n.dart';
import '../state/app_state.dart';
import '../ui/icons/icons.dart';
import '../ui/page.dart';
import '../ui/states.dart';
import 'pixiv_collection_screen.dart';
import 'pixiv_image.dart';
import 'pixiv_login.dart';
import 'pixiv_work_screen.dart';

/// Pixiv 模块主页面（借鉴 venera-miuix 的双域聚合思路，独立状态、不污染 JM）。
///
/// 未登录 → 登录表单（填 refresh_token）；登录 → 推荐 / 多档榜单 + 搜索 + 网格。
/// 作品详情见 [PixivWorkScreen]；本地收藏与下载见 [PixivCollectionScreen]。
class PixivScreen extends StatefulWidget {
  const PixivScreen({super.key});

  @override
  State<PixivScreen> createState() => _PixivScreenState();
}

class _PixivScreenState extends State<PixivScreen>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  final ValueNotifier<bool> _refreshing = ValueNotifier<bool>(false);
  final TextEditingController _searchCtrl = TextEditingController();

  List<PixivIllust> _items = const <PixivIllust>[];
  int? _offset;
  bool _loading = false;
  bool _loadingMore = false;
  String? _error;
  String _mode = 'recommended';
  String? _query;

  /// 上一次 build 观测到的可浏览状态。用于捕捉「未就绪 → 就绪」的跃迁：
  /// App 启动时 restoreSettings() 异步读盘，PixivScreen 可能先以
  /// pixivCanBrowse=false 挂载，此时 didChangeDependencies 不会加载；
  /// 之后登录态恢复只触发 build（notifyListeners），不会再调
  /// didChangeDependencies。故必须在 build 里检测这个跃迁并补触发加载。
  bool? _lastCanBrowse;

  /// 是否已排定 post-frame 自动加载，避免同一帧内 build 多次时重复排程。
  bool _autoLoadScheduled = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _maybeAutoLoad(context.app.pixivCanBrowse);
  }

  /// 若处于可浏览态、且列表尚未加载（空 / 无错误 / 未在加载），则触发加载。
  void _maybeAutoLoad(bool canBrowse) {
    if (canBrowse && _items.isEmpty && _error == null && !_loading) {
      _load();
    }
  }

  @override
  void dispose() {
    _refreshing.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (!context.app.pixivCanBrowse) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    await _fetch(reset: true);
  }

  Future<void> _fetch({bool reset = false}) async {
    final app = context.app;
    if (!app.pixivCanBrowse) return;
    if (reset) {
      _offset = null;
    } else {
      if (_loadingMore || _offset == null) return;
    }
    setState(() {
      if (reset) _loading = true;
      _loadingMore = !reset;
      if (reset) _error = null;
    });

    try {
      final PixivPage<PixivIllust> page;
      final q = _query;
      if (app.pixivIsGuest) {
        // 访客模式（免登录）：走 www.pixiv.net 公开 AJAX 端点。
        if (q != null && q.isNotEmpty) {
          page = await app.pixiv.guestSearch(q, offset: _offset);
        } else {
          switch (_mode) {
            case 'weekly':
            case 'monthly':
            case 'rookie':
            case 'original':
              page = await app.pixiv.guestRanking(mode: _mode, offset: _offset);
              break;
            default:
              page = await app.pixiv.guestRecommended(offset: _offset);
          }
        }
      } else {
        if (q != null && q.isNotEmpty) {
          page = await app.pixiv.search(q, offset: _offset);
        } else {
          switch (_mode) {
            case 'daily':
            case 'weekly':
            case 'monthly':
            case 'rookie':
            case 'original':
              page = await app.pixiv.ranking(mode: _mode, offset: _offset);
              break;
            default:
              page = await app.pixiv.recommended(offset: _offset);
          }
        }
      }
      if (!mounted) return;
      setState(() {
        _items = reset ? page.items : <PixivIllust>[..._items, ...page.items];
        _offset = page.nextOffset;
        _loading = false;
        _loadingMore = false;
      });
    } on PixivException catch (e) {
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
      _items = const <PixivIllust>[];
      _offset = null;
    });
    _load();
  }

  Future<void> _search() async {
    final word = _searchCtrl.text.trim();
    if (word.isEmpty) return;
    FocusScope.of(context).unfocus();
    await context.app.addPixivHistory(word);
    setState(() {
      _query = word;
      _items = const <PixivIllust>[];
      _offset = null;
    });
    _load();
  }

  void _clearSearch() {
    _searchCtrl.clear();
    setState(() {
      _query = null;
      _items = const <PixivIllust>[];
      _offset = null;
    });
    _load();
  }

  Future<void> _openWork(PixivIllust illust) async {
    await Navigator.of(context).push(
      CardPageRoute<void>(builder: (_) => PixivWorkScreen(illust: illust)),
    );
    // 详情页可能改了收藏状态，回来刷新列表（保留位置，简单起见整页重拉）。
    if (mounted && context.app.pixivCanBrowse) _load();
  }

  void _openCollections() {
    Navigator.of(context).push(
      CardPageRoute<void>(builder: (_) => const PixivCollectionScreen()),
    );
  }

  Future<void> _logout() async {
    final confirm = await showFloatingDialog<bool>(
      context: context,
      child: AlertDialog(
        title: context.l10n.pixivLogoutTitle,
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(context.l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(context.l10n.confirm),
          ),
        ],
      ),
    );
    if (confirm == true && mounted) {
      await context.app.pixivLogout();
      if (mounted) {
        setState(() {
          _items = const <PixivIllust>[];
          _error = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final canBrowse =
        context.select<AppState, bool>((app) => app.pixivCanBrowse);
    // 登录态延后恢复（restoreSettings 异步读盘）时，didChangeDependencies
    // 已经错过，只能靠这里捕捉 false→true 跃迁补一次加载。
    //
    // 关键：绝不能在 build() 内直接调 _maybeAutoLoad()/_load()——它们会
    // 同步 setState()，Flutter 会抛 "setState() or markNeedsBuild() called
    // during build"，_fetch() 根本没机会发出，页面永远停在空状态
    // （这正是「Pixiv 找不到作品」的根因）。用 post-frame 回调把加载
    // 推迟到本帧 build 结束之后，setState 才合法。
    if (canBrowse && _lastCanBrowse != true && !_autoLoadScheduled) {
      _autoLoadScheduled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _autoLoadScheduled = false;
        if (!mounted) return;
        _maybeAutoLoad(canBrowse);
      });
    }
    _lastCanBrowse = canBrowse;
    return JmPage(
      title: context.l10n.pixivTitle,
      showBack: false,
      loading: _refreshing,
      actions: <JmBarAction>[
        if (canBrowse)
          JmBarAction(
            glyph: AppGlyphs.bookmarks,
            tooltip: context.l10n.pixivCollections,
            onPressed: _openCollections,
          ),
        if (canBrowse)
          JmBarAction(
            glyph: AppGlyphs.logout,
            tooltip: context.l10n.pixivLogout,
            onPressed: _logout,
          ),
      ],
      body: canBrowse ? _body(context) : const PixivLoginView(),
    );
  }

  Widget _body(BuildContext context) {
    return CustomScrollView(
      slivers: <Widget>[
        SliverToBoxAdapter(child: _controls(context)),
        if (_loading)
          const JmLoading.sliver()
        else if (_error != null)
          JmError.sliver(message: _error!, onRetry: _load)
        else if (_items.isEmpty)
          JmEmpty.sliver(
            message: context.l10n.pixivNoResults,
            hint: _emptyHint(context),
          )
        else
          _grid(context),
      ],
    );
  }

  /// 空状态提示：附上最近一次请求的诊断，避免所有失败都显示成同一句
  /// 「找不到作品」而无法定位（网络 / Cloudflare / 字段结构）。
  String _emptyHint(BuildContext context) {
    final base = context.l10n.pixivNoResultsHint;
    final diag = context.app.pixiv.lastWebDiagnostic;
    if (diag == null || diag.isEmpty) return base;
    // 截短，避免过长撑破空状态布局。
    final short = diag.length > 160 ? '${diag.substring(0, 160)}…' : diag;
    return '$base\n$short';
  }

  Widget _controls(BuildContext context) {
    final s = context.l10n;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        context.appBarInset + 4,
        16,
        8,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          // 搜索框
          Row(
            children: <Widget>[
              Expanded(
                child: TextField(
                  controller: _searchCtrl,
                  decoration: InputDecoration(hintText: s.pixivSearchHint),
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
                '${s.pixivSearchResultPrefix}$_query',
                style: context.listCaptionStyle,
              ),
            ),
            TextButton(
              onPressed: _clearSearch,
              child: Text(s.pixivClearSearch),
            ),
          ],
          const SizedBox(height: 12),
          // 榜单/推荐切换
          SizedBox(
            height: 40,
            child: SegmentedControl<String>(
              onGlass: true,
              segments: <(String, String)>[
                ('recommended', s.pixivTabRecommended),
                ('daily', s.pixivTabDaily),
                ('weekly', s.pixivTabWeekly),
                ('monthly', s.pixivTabMonthly),
                ('rookie', s.pixivTabRookie),
                ('original', s.pixivTabOriginal),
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
        childAspectRatio: 0.72,
      ),
      delegate: SliverChildBuilderDelegate(
        (context, index) {
          if (index == _items.length) {
            if (_loadingMore) {
              return const Center(child: Spinner());
            }
            if (_offset == null) {
              return const SizedBox.shrink();
            }
            return Center(
              child: TextButton(
                onPressed: () => _fetch(),
                child: Text(context.l10n.pixivLoadMore),
              ),
            );
          }
          final illust = _items[index];
          return _IllustTile(illust: illust, onTap: () => _openWork(illust));
        },
        childCount: _items.length + (_offset == null ? 0 : 1),
      ),
    );
  }
}

/// 网格里的一张作品卡：封面 + 标题 + 页数角标。
class _IllustTile extends StatelessWidget {
  const _IllustTile({required this.illust, required this.onTap});

  final PixivIllust illust;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final url = pixivImageUrl(
      illust.cover,
      imageHost: app.pixivImageHost,
      quality: app.pixivQuality,
    );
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
                  child: PixivImage(url: url, client: app.pixiv),
                ),
                if (illust.pageCount > 1)
                  Positioned(
                    top: 6,
                    right: 6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0x99000000),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '${illust.pageCount}P',
                        style: const TextStyle(
                          color: Color(0xFFFFFFFF),
                          fontSize: 11,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: Text(
              illust.title,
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
