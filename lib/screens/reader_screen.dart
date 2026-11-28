import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';

import '../core/image_loader.dart';
import '../core/reader_cache_idle.dart';
import '../core/reading_progress_store.dart';
import '../data/models.dart';
import '../state/app_state.dart';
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
/// 阅读页淡入动画基准时长；实际时长会按设置页「动画速度」缩放。
const Duration _imageFadeDuration = Duration(milliseconds: 220);

Duration _scaledFadeDuration(BuildContext context) {
  double factor = 1.0;
  try {
    factor = context.read<AppState>().animationDurationFactor;
  } catch (_) {}
  return Duration(
    microseconds: (_imageFadeDuration.inMicroseconds * factor).round(),
  );
}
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

  /// 进度条拖动预览用的缩略图。
  ///
  /// 只留最近 [_thumbCacheLimit] 张（一页 RGBA 很大），超出的立刻把引用还给
  /// `PageImageLoader`，不然拖一遍进度条就把整本都钉在内存里。
  final Map<int, ui.Image> _thumbs = <int, ui.Image>{};
  final Map<int, String> _thumbUrls = <int, String>{};
  final List<int> _thumbOrder = <int>[];
  static const int _thumbCacheLimit = 6;

  /// 同一页的并发缩略图请求合并成同一个 Future。
  ///
  /// 拖动来回经过同一页时，`thumbnailOf` 会被反复调用；若不合并，每次
  /// `loader.load` 都会 `obtain` 一次引用（+1），但 [_thumbs] 只保留一张、
  /// 淘汰时只 `release` 一次，引用计数就此失衡 —— 图片永远淘汰不掉，内存
  /// 持续暴涨，最终表现为「拖动跳页概率性完全卡死」。
  final Map<int, Future<ui.Image?>> _thumbInflight =
      <int, Future<ui.Image?>>{};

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
    // 缩略图是本页借的引用，退出时逐张归还；共享的 loader / 缓存池不在这里释放。
    for (final url in _thumbUrls.values) {
      _loader.release(url);
    }
    _thumbUrls.clear();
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

  /// 提前把当前页及后 N 页塞进缓存，滚动更顺。
  /// N 由设置页「预加载页数」控制（0–8），默认 3。
  void _prefetchAround(int page) {
    final data = _data;
    if (data == null || data.pages.isEmpty) return;
    final aid = int.tryParse(data.id) ?? 0;
    int ahead = 3;
    try {
      ahead = context.read<AppState>().readerPrefetch;
    } catch (_) {}
    if (ahead < 0 || ahead > 8) ahead = 3;
    for (var i = page; i <= page + ahead; i++) {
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
      _prefetchAround(_currentPage);
      _tryRestorePosition();

      // 登录后把这一章记进“浏览历史”（`watch_list`），失败不影响阅读。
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
                    Positioned.fill(child: _buildContent()),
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
  /// 看过的页几乎零成本；只保留最近几张，超出的立刻把引用还回去。
  Future<ui.Image?> _thumbnailOf(int page) {
    final data = _data;
    if (data == null || page < 1 || page > data.pages.length) {
      return Future<ui.Image?>.value(null);
    }
    final cached = _thumbs[page];
    if (cached != null) return Future<ui.Image?>.value(cached);

    // 合并同页的并发请求：来回拖动时同一页只会真正 load 一次、只 obtain 一次。
    final running = _thumbInflight[page];
    if (running != null) return running;

    final url = data.pages[page - 1].url;
    final future = _loadThumb(page, url, data);
    _thumbInflight[page] = future;
    future.whenComplete(() {
      // 只移除自己，避免覆盖后来重新发起的请求。
      if (identical(_thumbInflight[page], future)) _thumbInflight.remove(page);
    });
    return future;
  }

  Future<ui.Image?> _loadThumb(int page, String url, ComicRead data) async {
    try {
      final image = await _loader.load(
        url: url,
        aid: int.tryParse(data.id) ?? 0,
        scrambleId: data.scrambleId,
      );
      // 页面在 await 期间可能已销毁：立刻归还引用，绝不能写进缓存，
      // 否则这批引用再也没人释放，是卡死的关键来源之一。
      if (!mounted) {
        _loader.release(url);
        return null;
      }
      _thumbs[page] = image;
      _thumbUrls[page] = url;
      // 先去掉旧位置再去重，防止同一页重复进 _thumbOrder 导致 release 漏配。
      _thumbOrder.remove(page);
      _thumbOrder.add(page);
      while (_thumbOrder.length > _thumbCacheLimit) {
        final old = _thumbOrder.removeAt(0);
        _thumbs.remove(old);
        final oldUrl = _thumbUrls.remove(old);
        if (oldUrl != null) _loader.release(oldUrl);
      }
      return image;
    } catch (_) {
      return null;
    }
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

  Widget _buildContent() {
    if (_loading && _data == null) {
      return JmLoading(label: context.l10n.readerLoadingChapter);
    }
    if (_error != null) {
      return JmError(message: _error!, onRetry: () => _load(force: true));
    }
    final data = _data!;
    if (data.pages.isEmpty) {
      return JmEmpty(message: context.l10n.readerNoPages);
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

  @override
  State<_ReaderPage> createState() => _ReaderPageState();
}

class _ReaderPageState extends State<_ReaderPage> {
  ui.Image? _image;

  /// 动图自动播放：命中原始字节且是动图时，改用它让 Flutter 原生逐帧播放。
  Uint8List? _animatedBytes;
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

      // GIF / APNG / 动画 WebP 自动播放：字节已在 load 时写入缓存，直接取。
      // 开关从 AppState 读一次即可（阅读器内不会中途改这个设置）。
      bool autoPlay = true;
      try {
        autoPlay = context.read<AppState>().gifAutoPlay;
      } catch (_) {}
      if (autoPlay) {
        final bytes = await widget.loader.bytesOf(widget.url);
        if (!mounted) return;
        if (bytes != null && PageImageLoader.isAnimated(bytes)) {
          setState(() => _animatedBytes = bytes);
        }
      }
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
    final animated = _animatedBytes;
    return Center(
      child: AnimatedSwitcher(
        duration: _scaledFadeDuration(context),
        child: animated != null
            ? Image.memory(
                animated,
                key: ValueKey<String>('${widget.url}_anim'),
                fit: BoxFit.contain,
                filterQuality: FilterQuality.medium,
                gaplessPlayback: true,
                errorBuilder: (_, _, _) => RawImage(
                  image: image,
                  fit: BoxFit.contain,
                ),
              )
            : RawImage(
                key: ValueKey<String>(widget.url),
                image: image,
                fit: BoxFit.contain,
                filterQuality: FilterQuality.medium,
              ),
      ),
    );
  }
}
