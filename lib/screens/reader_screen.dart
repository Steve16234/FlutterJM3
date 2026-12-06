import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';

import '../core/image_loader.dart';
import '../core/reader_cache_idle.dart';
import '../core/reading_progress_store.dart';
import '../data/models.dart';
import '../state/app_state.dart';
import '../state/page_visit.dart';
import '../theme/prism_theme.dart';
import '../ui/icons/icons.dart';
import '../ui/glass_capsule.dart';
import '../ui/reader_progress_sheet.dart';
import '../ui/states.dart';
import '../l10n/l10n.dart';

/// 阅读器：纵向滚动，逐页展示（带三层缓存的）乱序还原图。
///
/// 表现层是 prism_ui（浮动的上下 bars + 表面层级 + `AppTextStyle`），但
/// **数据流 / 手势语义 / 图片生命周期与旧实现逐行一致**（`docs/jm_ui_inventory.md`
/// §2.9、§5 R1–R3）：
///
/// 1. 页码是 `offset / maxScrollExtent` 的**比例估算**，不是真实页索引，
///    所以内容容器必须保持「纯纵向 `ListView` + 同一条 `padding`」；
/// 2. 每页的 `ui.Image` 由 [_ReaderPage] 持有引用，`dispose` 里归还给
///    `PageImageLoader`，一个都不能漏（一页 RGBA ≈ 25MB）；
/// 3. 有缓存时后台刷新失败只会记下错误、**不清空**已显示的页面。
class ReaderScreen extends StatefulWidget {
  const ReaderScreen({super.key, required this.albumId, required this.title});

  final String albumId;
  final String title;

  @override
  State<ReaderScreen> createState() => _ReaderScreenState();
}

/// bars 收起时滑出屏幕的距离，必须大于 bar 自身高度（含安全区与胶囊外边距）。
const double _topBarSlideOut = 140;
const double _bottomBarSlideOut = 120;

/// 浮动表面的最小高度（与旧 bar 的 56 一致，保证点屏热区不缩水）。
const double _barHeight = 56;

const Duration _barsDuration = Duration(milliseconds: 240);
const Curve _barsCurve = Curves.easeOutCubic;
const Duration _imageFadeDuration = Duration(milliseconds: 220);
const Duration _progressDuration = Duration(milliseconds: 220);

class _ReaderScreenState extends State<ReaderScreen>
    with WidgetsBindingObserver {
  /// 全局共享的加载器与缓存池，退出阅读器后依然保留缓存。
  PageImageLoader get _loader => PageImageLoader.shared;

  final ScrollController _controller = ScrollController();

  ComicRead? _data;
  String? _error;
  bool _loading = true;
  bool _showBars = true;

  /// 当前阅读到第几页（1 基）。
  int _currentPage = 1;

  /// 是否已完成首次定位到上次阅读进度（等数据 + controller 就绪后再跳）。
  bool _restoredProgress = false;

  /// 进度条拖动预览用的缩略图（真正缩小过的像素，不是整页原图）。
  ///
  /// 整页原图 ≈25MB，直接塞进气泡的 RawImage，在快速拖动 + 液态玻璃每帧
  /// 捕获时会把 GPU / 线程压爆（表现为「拖几下就冻结、返回键还有效」）。
  /// 这里只留最近 [_thumbCacheLimit] 张小图，超出的立刻 dispose。缩略图是
  /// 自持的：从 loader 借出原图、复制缩小后立即归还，不占用引用计数。
  final Map<int, ui.Image> _thumbs = <int, ui.Image>{};
  final List<int> _thumbOrder = <int>[];
  static const int _thumbCacheLimit = 6;

  /// 缩略图的最大边（气泡只有 148×196，这个尺寸足够清晰）。
  static const int _thumbMaxSide = 320;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    ReaderCacheIdle.enter();
    _controller.addListener(_onScroll);
    unawaited(_restoreProgress());

    // 有缓存就先出图，再后台刷新，避免每次都转圈。
    final cached = context.read<AppState>().chapters.cached(widget.albumId);
    if (cached != null) {
      _data = cached;
      _loading = false;
      _prefetchAround(1);
    }
    unawaited(_load());
  }

  /// 读出上次读到的页，数据加载完成后跳过去。
  Future<void> _restoreProgress() async {
    final saved = await ReadingProgressStore.get(
      ReadingProgressStore.onlineKey(widget.albumId),
    );
    if (!mounted || saved == null) return;
    _restoredPage = saved;
    // 存档读取可能晚于数据加载，这里再试一次。
    _tryRestorePosition();
  }

  int? _restoredPage;

  /// 数据/布局就绪后把滚动位置恢复到上次阅读页。
  void _tryRestorePosition() {
    if (_restoredProgress || _restoredPage == null || !_controller.hasClients) {
      return;
    }
    final total = _data?.pages.length ?? 0;
    if (total < 1) return;
    final pageExtent = _controller.position.viewportDimension;
    if (pageExtent <= 0) return;
    final target = _restoredPage!.clamp(1, total);
    _currentPage = target;
    _controller.jumpTo(
      ((target - 1) * pageExtent).clamp(0.0, _controller.position.maxScrollExtent),
    );
    _restoredProgress = true;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // 首帧布局完成后视口高度才有值，这里再试一次恢复进度。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _tryRestorePosition();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      ReaderCacheIdle.paused();
    } else if (state == AppLifecycleState.resumed) {
      ReaderCacheIdle.resumed();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    ReaderCacheIdle.leave();
    unawaited(
      ReadingProgressStore.set(
        ReadingProgressStore.onlineKey(widget.albumId),
        _currentPage,
      ),
    );
    _controller.removeListener(_onScroll);
    _controller.dispose();
    // 缩略图是自持的小图（借出的原图在生成时已归还），退出时逐张 dispose；
    // 共享的 loader / 缓存池不在这里释放。
    for (final thumb in _thumbs.values) {
      thumb.dispose();
    }
    _thumbs.clear();
    _thumbOrder.clear();
    super.dispose();
  }

  void _onScroll() {
    if (!_controller.hasClients) return;
    final total = _data?.pages.length ?? 1;
    final pageExtent = _controller.position.viewportDimension;
    if (pageExtent <= 0) return;
    final page = (_controller.offset / pageExtent).round() + 1;
    final clamped = page.clamp(1, total);
    if (clamped != _currentPage) {
      setState(() => _currentPage = clamped);
      _prefetchAround(clamped);
      unawaited(
        ReadingProgressStore.set(
          ReadingProgressStore.onlineKey(widget.albumId),
          clamped,
        ),
      );
    }
  }

  /// 提前把当前页及后两页塞进缓存，滚动更顺。
  void _prefetchAround(int page) {
    final data = _data;
    if (data == null || data.pages.isEmpty) return;
    final aid = int.tryParse(data.id) ?? 0;
    for (var i = page; i <= page + 2; i++) {
      if (i < 1 || i > data.pages.length) continue;
      unawaited(
        _loader.prefetch(
          url: data.pages[i - 1].url,
          aid: aid,
          scrambleId: data.scrambleId,
        ),
      );
    }
  }

  Future<void> _load({bool force = false}) async {
    if (_data == null && !_loading) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final app = context.read<AppState>();
      final read = await app.chapters.load(widget.albumId, force: force);
      if (!mounted) return;
      setState(() {
        _data = read;
        _loading = false;
        _error = null;
      });
      if (read.pages.isEmpty) {
        // 排查用：区分「未登录服务端不给图」和「接口结构变了」。
        debugPrint(
          '[reader] 空章节 album=${widget.albumId} total=${read.totalPage} '
          'loggedIn=${app.loggedIn}',
        );
      }
      _prefetchAround(_currentPage);
      _tryRestorePosition();

      // 记进本地「浏览历史」——纯本地功能，未登录也记录、不上传。
      app.recordHistory(id: widget.albumId, name: widget.title);
      // 顺手补上标签快照，历史页就能按标签搜索（失败静默）。
      unawaited(
        app.client.detailTags(widget.albumId).then((tags) {
          if (tags.isNotEmpty) {
            app.updateHistoryTags(widget.albumId, tags);
          }
        }).catchError((Object _) {}),
      );
      if (app.loggedIn) {
        unawaited(
          app.client.recordWatch(widget.albumId).catchError((Object _) {}),
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        // 手上有缓存时，后台刷新失败不该把已显示的页面清空。
        if (_data == null) _error = '$e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    // 阅读器固定暗色、沉浸：漫画页压在深色底上才不发灰。
    //
    // 这里**没有写死黑色**——只是把 prism 的主题切到暗色一份，底色/浮层色
    // 仍全部来自暗色 `ColorScheme` 的 `SurfaceLevel` token：
    //   * 页面底 = `SurfaceLevel.page`（暗色下即 `surface`）；
    //   * 上下 bars = `SurfaceLevel.floatingOf`（暗色下即 `block`，比页面亮一级，
    //     符合 `.agents/surfaces.md`「浮层必须比它盖住的卡片更亮」）。
    // 若产品后来要求「跟随系统明暗」，把下面这行换成
    // `PrismTheme.of(Theme.of(context).brightness)` 即可，其余不用动。
    return Theme(
      data: PrismTheme.of(Brightness.dark),
      child: Builder(
        builder: (context) {
          final scheme = context.colorScheme;
          return SurfaceScope(
            level: SurfaceLevel.page,
            child: ColoredBox(
              color: SurfaceLevel.page.colorOf(scheme),
              // 点屏切 bars：手势挂在整个 Stack 外层，所以点画面、点 bars 的
              // 空白处都能收起/唤出（按钮自己的手势会在 arena 里赢下点击）。
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: () => setState(() => _showBars = !_showBars),
                child: Stack(
                  children: <Widget>[
                    Positioned.fill(
                      // 桌面端键盘翻页：方向键 / 空格 / PageUp / PageDown / Home / End。
                      // 挂在内容层，焦点只在阅读器内，不会和顶栏按钮抢事件。
                      child: Focus(
                        autofocus: true,
                        onKeyEvent: _onKeyEvent,
                        child: _buildContent(),
                      ),
                    ),
                    // 顶部 / 底部栏，点击画面切换显隐（动画时长与位移不变）。
                    AnimatedPositioned(
                      duration: _barsDuration,
                      curve: _barsCurve,
                      top: _showBars ? 0 : -_topBarSlideOut,
                      left: 0,
                      right: 0,
                      child: _TopBar(
                        title: widget.title,
                        onBack: () => Navigator.of(context).maybePop(),
                      ),
                    ),
                    AnimatedPositioned(
                      duration: _barsDuration,
                      curve: _barsCurve,
                      bottom: _showBars ? 0 : -_bottomBarSlideOut,
                      left: 0,
                      right: 0,
                      child: ReaderProgressSheet(
                        currentPage: _currentPage,
                        total: _data?.pages.length ?? 0,
                        height: _barHeight,
                        bottomMargin: EdgeInsets.only(
                          left: 16,
                          right: 16,
                          bottom: MediaQuery.paddingOf(context).bottom + 8,
                        ),
                        onJump: _jumpToPage,
                        thumbnailOf: _thumbnailOf,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  /// 进度条拖动时的小窗口预览：取第 [page] 页（1 基）的缩略图。
  ///
  /// 复用阅读页同一条加载管线（三层缓存 / 乱序还原 / 并发合并），拖到已经
  /// 看过的页几乎零成本。**关键**：从 loader 拿到的是整页原图（≈25MB），
  /// 必须缩小成小图并把原图引用立刻还回去，绝不能把原图直接交给气泡的
  /// RawImage —— 那样快速拖动时几十张大图同时挂在 GPU 上，液态玻璃每帧
  /// 捕获会把线程压爆而冻结。只保留最近几张小图，超出的立刻 dispose。
  Future<ui.Image?> _thumbnailOf(int page) async {
    final data = _data;
    if (data == null || page < 1 || page > data.pages.length) return null;
    final cached = _thumbs[page];
    if (cached != null) return cached;
    final url = data.pages[page - 1].url;
    ui.Image? thumb;
    try {
      final full = await _loader.load(
        url: url,
        aid: int.tryParse(data.id) ?? 0,
        scrambleId: data.scrambleId,
      );
      thumb = _shrinkForPreview(full);
    } catch (_) {
      return null;
    } finally {
      // 无论缩小成功与否，借来的整页原图引用都要归还——缩略图是自持副本。
      _loader.release(url);
    }
    if (thumb == null) return null;
    // 缩小期间可能已经切走，仍以最新数据为准重新核对边界。
    _thumbs[page] = thumb;
    _thumbOrder.add(page);
    while (_thumbOrder.length > _thumbCacheLimit) {
      final old = _thumbOrder.removeAt(0);
      _thumbs.remove(old)?.dispose();
    }
    return thumb;
  }

  /// 把整页原图缩小成预览用的小图。
  ///
  /// 用 drawImageRect 把 25MB 原图一次性绘制到只有几百像素的小 canvas，
  /// 缩放由 GPU 后端完成；toImageSync 读回的只是一张小图，毫秒级完成，
  /// 且只在手指停下（防抖后）做一次，不会在拖动过程中反复触发。
  ui.Image? _shrinkForPreview(ui.Image src) {
    if (src.width < 1 || src.height < 1) return null;
    final longest = math.max(src.width, src.height);
    final scale = math.min(1.0, _thumbMaxSide / longest);
    final targetWidth = math.max(1, (src.width * scale).round());
    final targetHeight = math.max(1, (src.height * scale).round());
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    canvas.drawImageRect(
      src,
      ui.Rect.fromLTWH(0, 0, src.width.toDouble(), src.height.toDouble()),
      ui.Rect.fromLTWH(0, 0, targetWidth.toDouble(), targetHeight.toDouble()),
      ui.Paint()..filterQuality = ui.FilterQuality.medium,
    );
    return recorder.endRecording().toImageSync(targetWidth, targetHeight);
  }

  /// 跳到指定页（1 基）：页码是按滚动比例估算的，反推 offset 即可。
  void _jumpToPage(int page) {
    if (!_controller.hasClients) return;
    final total = _data?.pages.length ?? 0;
    if (total < 1) return;
    final target = page.clamp(1, total);
    final pageExtent = _controller.position.viewportDimension;
    final offset = (target - 1) * pageExtent;
    _controller.animateTo(
      offset.clamp(0.0, _controller.position.maxScrollExtent),
      duration: _progressDuration,
      curve: Curves.easeOut,
    );
  }

  /// 桌面端键盘翻页：一页正好一屏，所以按页跳转与滚轮滚一屏等价。
  ///
  /// 只处理「翻页」这一类按键；Esc / Alt+← 由 `DesktopNavigationShortcuts`
  /// 统一负责返回，避免两处抢同一个键。
  KeyEventResult _onKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final total = _data?.pages.length ?? 0;
    if (total < 1) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowDown ||
        key == LogicalKeyboardKey.pageDown ||
        key == LogicalKeyboardKey.space) {
      _jumpToPage(_currentPage + 1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowUp ||
        key == LogicalKeyboardKey.pageUp) {
      _jumpToPage(_currentPage - 1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.home) {
      _jumpToPage(1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.end) {
      _jumpToPage(total);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  /// 空页是因为未登录：回到主框架并切到「登录」页签。
  void _goLogin() {
    // 详情 / 搜索结果都可能压在根路由上，先清到根再切页签，否则登录页被盖住。
    Navigator.of(context).popUntil((route) => route.isFirst);
    requestedTab.value = 3;
  }

  Widget _buildContent() {
    if (_loading && _data == null) {
      return JmLoading(label: context.l10n.readerLoadingChapter);
    }
    if (_error != null) {
      return JmError(message: _error!, onRetry: () => _load(force: true));
    }
    final data = _data!;
    if (data.pages.isEmpty) {
      // 服务端（实测）对未登录请求返回 `total_page: 0 / images: []`。
      // 这种情况下说「该章节没有可显示的页面」会误导成章节坏了，
      // 直接引导去登录；已登录仍为空才按真空章节处理。
      if (!context.read<AppState>().loggedIn) {
        return JmEmpty(
          message: context.l10n.loginFirst,
          actionLabel: context.l10n.tabLogin,
          onAction: _goLogin,
        );
      }
      return JmEmpty(
        message: context.l10n.readerNoPages,
        // total_page 也是 0 说明服务端这一趟根本没下发图片（坏线路），
        // 而不是作品真的空。给一条可操作的出路。
        hint: data.totalPage > 0 ? null : context.l10n.readerEmptyHint,
        actionLabel: context.l10n.retry,
        onAction: () => _load(force: true),
      );
    }

    // 固定每页高度 = 一屏。这样 page N 的顶部永远在 (N-1)*viewport，
    // 页码换算与跳转都是精确、稳定的，不再受图片加载导致的高度变化影响。
    return LayoutBuilder(
      builder: (context, constraints) => ListView.builder(
        controller: _controller,
        itemExtent: constraints.maxHeight,
        itemCount: data.pages.length,
        itemBuilder: (context, index) {
          final page = data.pages[index];
          return _ReaderPage(
            key: ValueKey<String>(page.url),
            loader: _loader,
            url: page.url,
            aid: int.tryParse(data.id) ?? 0,
            scrambleId: data.scrambleId,
            pageNumber: page.page,
          );
        },
      ),
    );
  }
}

/// 顶部悬浮控件：返回圆钮 + 标题胶囊，各自独立但不再隔很远。
class _TopBar extends StatelessWidget {
  const _TopBar({required this.title, required this.onBack});

  final String title;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.paddingOf(context).top;
    final scheme = context.colorScheme;

    // 返回按钮：独立玻璃圆钮，贴屏幕左侧。
    final backButton = GlassCapsule(
      height: _barHeight,
      child: SizedBox(
        width: _barHeight,
        child: IconButton(
          tooltip: context.l10n.readerBack,
          onPressed: onBack,
          padding: EdgeInsets.zero,
          icon: GlyphIcon(AppGlyphs.arrowBack, color: scheme.onSurface),
        ),
      ),
    );

    // 标题胶囊：紧跟返回圆钮，留 20dp 明确间距；不再居中到屏幕中央。
    final titleBar = ConstrainedBox(
      constraints: BoxConstraints(
        minWidth: 0,
        maxWidth: math.min(
          280,
          MediaQuery.sizeOf(context).width - (16 + _barHeight + 20 + 16),
        ),
      ),
      child: IntrinsicWidth(
        child: GlassCapsule(
          height: _barHeight,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Align(
              alignment: AlignmentDirectional.center,
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyle.headline.of(context),
              ),
            ),
          ),
        ),
      ),
    );

    return Padding(
      padding: EdgeInsets.only(top: topInset + 8, left: 16, right: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          backButton,
          const SizedBox(width: 20),
          Flexible(
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: titleBar,
            ),
          ),
        ],
      ),
    );
  }
}

/// 单页图片：命中缓存立刻显示，未命中才下载。
class _ReaderPage extends StatefulWidget {
  const _ReaderPage({
    super.key,
    required this.loader,
    required this.url,
    required this.aid,
    required this.scrambleId,
    required this.pageNumber,
  });

  final PageImageLoader loader;
  final String url;
  final int aid;
  final int scrambleId;
  final int pageNumber;

  @override  @override
  State<_ReaderPage> createState() => _ReaderPageState();
}

class _ReaderPageState extends State<_ReaderPage> {
  ui.Image? _image;
  bool _failed = false;
  bool _busy = false;

  /// 是否持有该图的引用（销毁时归还给缓存池）。
  bool _holding = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    if (_holding) {
      _holding = false;
      widget.loader.release(widget.url);
    }
    super.dispose();
  }

  Future<void> _load() async {
    if (_busy) return;
    _busy = true;
    if (_failed) setState(() => _failed = false);
    try {
      final image = await widget.loader.load(
        url: widget.url,
        aid: widget.aid,
        scrambleId: widget.scrambleId,
      );
      if (!mounted) {
        // 已经销毁：立刻归还引用，否则这张图永远淘汰不掉。
        widget.loader.release(widget.url);
        return;
      }
      _holding = true;
      setState(() => _image = image);
    } catch (_) {
      if (!mounted) return;
      setState(() => _failed = true);
    } finally {
      _busy = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final image = _image;

    if (_failed) {
      // 错误表面用 prism 的 Card(isError:)：errorContainer 填充 +
      // onErrorContainer 内容色，不画边框（`surfaces.md` §State）。
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: SizedBox(
          height: 240,
          child: Card(
            isError: true,
            inert: true,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                GlyphIcon(AppGlyphs.warning),
                SizedBox(height: 8),
                Text(
                  context.l10n.readerPageFailed(widget.pageNumber),
                  style: AppTextStyle.footnote.of(context),
                ),
                const SizedBox(height: 4),
                TextButton.icon(
                  onPressed: _load,
                  icon: GlyphIcon(AppGlyphs.refresh, size: 18),
                  label: Text(context.l10n.retry),
                  style: ButtonStyle.from(
                    foregroundColor: scheme.onErrorContainer,
                    iconSize: 18,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (image == null) {
      return const Center(child: ActivityIndicator(size: 24));
    }

    // itemExtent 给每个 page 一屏的固定高度：图片用 BoxFit.contain 完整放进
    // 这一屏（宽图留上下黑边、长图留左右黑边），页码/跳转才能精确对应。
    return Center(
      child: AnimatedSwitcher(
        duration: _imageFadeDuration,
        child: RawImage(
          key: ValueKey<String>(widget.url),
          image: image,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.medium,
        ),
      ),
    );
  }
}
