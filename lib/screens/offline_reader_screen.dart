import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

import '../core/download_service.dart';
import '../core/offline_read_source.dart';
import '../core/reader_cache_idle.dart';
import '../core/reading_progress_store.dart';
import '../theme/prism_theme.dart';
import '../ui/glass_capsule.dart';
import '../ui/icons/icons.dart';
import '../ui/reader_progress_sheet.dart';
import '../ui/states.dart';
import '../l10n/l10n.dart';

/// 离线阅读页：与在线阅读器一致的沉浸体验，但只从已下载的本地图片读取，
/// 完全没有网络请求（连章节元数据都不再访问网关）。
class OfflineReaderScreen extends StatefulWidget {
  const OfflineReaderScreen({super.key, required this.item});

  final DownloadItem item;

  @override
  State<OfflineReaderScreen> createState() => _OfflineReaderScreenState();
}

const double _topBarSlideOut = 140;
const double _bottomBarSlideOut = 120;
const double _barHeight = 56;
const Duration _barsDuration = Duration(milliseconds: 240);
const Curve _barsCurve = Curves.easeOutCubic;
const Duration _imageFadeDuration = Duration(milliseconds: 220);
const Duration _progressDuration = Duration(milliseconds: 220);

class _OfflineReaderScreenState extends State<OfflineReaderScreen>
    with WidgetsBindingObserver {
  final ScrollController _controller = ScrollController();
  late final OfflineReadSource _source = OfflineReadSource(widget.item);

  List<String> _pages = const <String>[];
  bool _loading = true;
  String? _error;
  bool _showBars = true;
  int _currentPage = 1;

  int? _restoredPage;
  bool _restoredProgress = false;

  /// 进度条拖动预览用的缩略图（自持小图，不占用原图的 PageCache 引用）。
  final Map<int, ui.Image> _thumbs = <int, ui.Image>{};
  final List<int> _thumbOrder = <int>[];
  static const int _thumbCacheLimit = 6;
  static const int _thumbMaxSide = 320;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    ReaderCacheIdle.enter();
    _controller.addListener(_onScroll);
    unawaited(_restoreProgress());
    unawaited(_load());
  }

  Future<void> _restoreProgress() async {
    final saved = await ReadingProgressStore.get(
      ReadingProgressStore.offlineKey(widget.item.key),
    );
    if (!mounted || saved == null) return;
    _restoredPage = saved;
    _tryRestorePosition();
  }

  void _tryRestorePosition() {
    if (_restoredProgress || _restoredPage == null || !_controller.hasClients) {
      return;
    }
    if (_pages.isEmpty) return;
    final pageExtent = _controller.position.viewportDimension;
    if (pageExtent <= 0) return;
    final target = _restoredPage!.clamp(1, _pages.length);
    _currentPage = target;
    _controller.jumpTo(
      ((target - 1) * pageExtent).clamp(0.0, _controller.position.maxScrollExtent),
    );
    _restoredProgress = true;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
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
        ReadingProgressStore.offlineKey(widget.item.key),
        _currentPage,
      ),
    );
    _controller.removeListener(_onScroll);
    _controller.dispose();
    for (final thumb in _thumbs.values) {
      thumb.dispose();
    }
    _thumbs.clear();
    _thumbOrder.clear();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final pages = await _source.pages();
      if (!mounted) return;
      setState(() {
        _pages = pages;
        _loading = false;
        _error = pages.isEmpty ? context.l10n.offlineReaderMissing : null;
      });
      _tryRestorePosition();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '$e';
      });
    }
  }

  void _onScroll() {
    if (!_controller.hasClients || _pages.isEmpty) return;
    final pageExtent = _controller.position.viewportDimension;
    if (pageExtent <= 0) return;
    final page = (_controller.offset / pageExtent).round() + 1;
    final clamped = page.clamp(1, _pages.length);
    if (clamped != _currentPage) {
      setState(() => _currentPage = clamped);
      _prefetch(clamped);
      unawaited(
        ReadingProgressStore.set(
          ReadingProgressStore.offlineKey(widget.item.key),
          clamped,
        ),
      );
    }
  }

  void _prefetch(int page) {
    for (var i = page; i <= page + 2 && i <= _pages.length; i++) {
      if (i < 1) continue;
      unawaited(_source.prefetch(_pages[i - 1]));
    }
  }

  void _jumpToPage(int page) {
    if (!_controller.hasClients || _pages.isEmpty) return;
    final target = page.clamp(1, _pages.length);
    final offset = (target - 1) * _controller.position.viewportDimension;
    _controller.animateTo(
      offset.clamp(0.0, _controller.position.maxScrollExtent),
      duration: _progressDuration,
      curve: Curves.easeOut,
    );
  }

  /// 进度条拖动气泡的缩略图：从本地已下载页解码，再缩小成小图。
  ///
  /// 和在线阅读器一致：借来的整页原图在缩小时就归还 PageCache，只保留最近
  /// 几张小图，避免快速拖动时把整章原图都钉在内存里。
  Future<ui.Image?> _thumbnailOf(int page) async {
    if (page < 1 || page > _pages.length) return null;
    final cached = _thumbs[page];
    if (cached != null) return cached;
    final path = _pages[page - 1];
    ui.Image? thumb;
    try {
      final full = await _source.loadPage(path);
      try {
        thumb = _shrinkForPreview(full);
      } finally {
        _source.release(path);
      }
    } catch (_) {
      return null;
    }
    if (!mounted) {
      thumb?.dispose();
      return null;
    }
    if (thumb == null) return null;
    _thumbs[page] = thumb;
    _thumbOrder.add(page);
    while (_thumbOrder.length > _thumbCacheLimit) {
      final old = _thumbOrder.removeAt(0);
      _thumbs.remove(old)?.dispose();
    }
    return thumb;
  }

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

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: PrismTheme.of(Brightness.dark),
      child: Builder(
        builder: (context) {
          final scheme = context.colorScheme;
          return SurfaceScope(
            level: SurfaceLevel.page,
            child: ColoredBox(
              color: SurfaceLevel.page.colorOf(scheme),
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: () => setState(() => _showBars = !_showBars),
                child: Stack(
                  children: <Widget>[
                    Positioned.fill(child: _buildContent()),
                    AnimatedPositioned(
                      duration: _barsDuration,
                      curve: _barsCurve,
                      top: _showBars ? 0 : -_topBarSlideOut,
                      left: 0,
                      right: 0,
                      child: _ReaderTopBar(
                        title: widget.item.chapterTitle,
                        subtitle: context.l10n.offlineReaderTitle(widget.item.albumTitle),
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
                        total: _pages.length,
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

  Widget _buildContent() {
    if (_loading) return JmLoading(label: context.l10n.offlineReaderLoading);
    if (_error != null) {
      return JmError(message: _error!, onRetry: _load);
    }
    if (_pages.isEmpty) {
      return JmEmpty(message: context.l10n.offlineReaderNoPages);
    }
    return LayoutBuilder(
      builder: (context, constraints) => ListView.builder(
        controller: _controller,
        itemExtent: constraints.maxHeight,
        itemCount: _pages.length,
        itemBuilder: (context, index) =>
            _OfflinePage(source: _source, path: _pages[index]),
      ),
    );
  }
}

/// 顶部：返回圆钮 + 标题胶囊（与在线阅读器同一布局语言），下面带一行离线提示。
class _ReaderTopBar extends StatelessWidget {
  const _ReaderTopBar({
    required this.title,
    required this.subtitle,
    required this.onBack,
  });

  final String title;
  final String subtitle;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.paddingOf(context).top;
    final scheme = context.colorScheme;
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
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: math.min(
                      240,
                      MediaQuery.sizeOf(context).width - (16 + _barHeight + 20 + 16 + 40),
                    ),
                  ),
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyle.headline.of(context),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyle.caption2.of(context),
                ),
              ],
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

class _OfflinePage extends StatefulWidget {
  const _OfflinePage({required this.source, required this.path});

  final OfflineReadSource source;
  final String path;

  @override
  State<_OfflinePage> createState() => _OfflinePageState();
}

class _OfflinePageState extends State<_OfflinePage> {
  ui.Image? _image;
  bool _failed = false;
  bool _busy = false;
  bool _holding = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    if (_holding) widget.source.release(widget.path);
    super.dispose();
  }

  Future<void> _load() async {
    if (_busy) return;
    _busy = true;
    if (_failed) setState(() => _failed = false);
    try {
      final image = await widget.source.loadPage(widget.path);
      if (!mounted) {
        widget.source.release(widget.path);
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
                  context.l10n.offlineReaderFailed,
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
    return Center(
      child: AnimatedSwitcher(
        duration: _imageFadeDuration,
        child: RawImage(
          key: ValueKey<String>(widget.path),
          image: image,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.medium,
        ),
      ),
    );
  }
}
