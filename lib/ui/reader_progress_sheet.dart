import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

import '../core/reader_tip_store.dart';
import '../l10n/l10n.dart';
import 'glass_capsule.dart';
import 'icons/icons.dart';

/// 阅读器底部进度胶囊：可拖动滑杆跳页，也可点页码直接输入页数。
///
/// 拖动状态放在 [_ProgressControls] 这个很小的子树里：每帧 setState 只重建
/// 页码文字 + 滑杆，不会重建外面的 [GlassCapsule]（液态玻璃 shader 很贵，
/// 每帧重建就是卡顿 + 滑块追不上手指的根因）。
class ReaderProgressSheet extends StatefulWidget {
  const ReaderProgressSheet({
    super.key,
    required this.currentPage,
    required this.total,
    required this.onJump,
    required this.height,
    required this.bottomMargin,
    this.thumbnailOf,
  });

  final int currentPage;
  final int total;
  final ValueChanged<int> onJump;

  /// 与阅读器其它悬浮控件一致的胶囊高度。
  final double height;
  final EdgeInsetsGeometry bottomMargin;

  /// 拖动时小窗口里的缩略图：第 N 页（1 基）→ 图。
  ///
  /// 由阅读器注入（它自己管加载管线与引用计数），`null` 时只显示页码气泡。
  final Future<ui.Image?> Function(int page)? thumbnailOf;

  @override
  State<ReaderProgressSheet> createState() => _ReaderProgressSheetState();
}

const Duration _hintExpandDuration = Duration(milliseconds: 420);
const Duration _hintVisibleDuration = Duration(seconds: 5);
const double _hintWidth = 240;

/// 拖动预览窗：缩略图 + 页码。
const double _bubbleWidth = 148;
const double _bubbleHeight = 196;
const double _bubbleGap = 22;

/// 拖动停下来多久才去取缩略图。足够长以吞掉「一口气划几十页」的连续回调，
/// 又短到手指一停就能看到预览，不会觉得迟钝。
const Duration _thumbSettle = Duration(milliseconds: 90);

class _ReaderProgressSheetState extends State<ReaderProgressSheet> {
  Timer? _hintTimer;
  bool _hintVisible = false;
  bool _hintChecked = false;

  @override
  void initState() {
    super.initState();
    unawaited(_maybeShowHint());
  }

  @override
  void dispose() {
    _hintTimer?.cancel();
    super.dispose();
  }

  Future<void> _maybeShowHint() async {
    final show = await ReaderTipStore.shouldShowPageJumpHint();
    if (!mounted || !show) return;
    await ReaderTipStore.markPageJumpHintShown();
    if (!mounted) return;
    await Future<void>.delayed(Duration.zero);
    if (!mounted) return;
    setState(() {
      _hintChecked = true;
      _hintVisible = true;
    });
    _hintTimer = Timer(_hintVisibleDuration, () {
      if (!mounted) return;
      setState(() => _hintVisible = false);
    });
  }

  /// 首次提示：容器宽度 0 → _hintWidth 平滑展开，文字保持完整宽度并被裁剪，
  /// 随容器展开从左到右逐字显现（卷轴式揭示）；5 秒后回缩，文字收起。
  Widget _buildHint(bool showHint) {
    return AnimatedContainer(
      duration: _hintExpandDuration,
      curve: Curves.easeOutCubic,
      width: showHint ? _hintWidth : 0,
      // container.dart 断言：clipBehavior 非 none 时必须给非空 decoration。
      decoration: BoxDecoration(),
      clipBehavior: Clip.hardEdge,
      alignment: Alignment.centerLeft,
      child: SizedBox(
        width: _hintWidth,
        child: Text(
          context.l10n.readerPageJumpHint,
          maxLines: 1,
          overflow: TextOverflow.clip,
          style: AppTextStyle.footnote.of(context).copyWith(
                color: context.colorScheme.onSurfaceVariant,
              ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final showHint = _hintChecked && _hintVisible;

    return GlassCapsule(
      height: widget.height,
      margin: widget.bottomMargin,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: <Widget>[
            // 页码 + 提示 + 滑杆放在同一子树：提示插在页码与滑杆之间（即滑杆左侧）。
            // 必须用 Expanded 给有限宽度，否则子树里的 Expanded(Slider) 会拿到
            // 无界约束而布局失败，导致整条底栏消失。
            Expanded(
              child: _ProgressControls(
                currentPage: widget.currentPage,
                total: widget.total,
                onJump: widget.onJump,
                hint: _buildHint(showHint),
                thumbnailOf: widget.thumbnailOf,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 页码 + 滑杆的独立状态容器。
class _ProgressControls extends StatefulWidget {
  const _ProgressControls({
    required this.currentPage,
    required this.total,
    required this.onJump,
    required this.hint,
    this.thumbnailOf,
  });

  final int currentPage;
  final int total;
  final ValueChanged<int> onJump;

  /// 缩略图提供者（见 [ReaderProgressSheet.thumbnailOf]）。
  final Future<ui.Image?> Function(int page)? thumbnailOf;

  /// 首次提示控件，插在页码与滑杆之间（滑杆左侧）。
  final Widget hint;

  @override
  State<_ProgressControls> createState() => _ProgressControlsState();
}

class _ProgressControlsState extends State<_ProgressControls> {
  final TextEditingController _input = TextEditingController();
  final FocusNode _focus = FocusNode();

  /// 滑杆的盒子：拖动时拿它算预览气泡该浮在哪个 x 上。
  final GlobalKey _sliderKey = GlobalKey();

  /// 拖动中的预览文本 / 气泡锚点；`null` 表示没在拖。
  final ValueNotifier<_ScrubPreview?> _scrub =
      ValueNotifier<_ScrubPreview?>(null);
  OverlayEntry? _bubble;

  /// 气泡是否已经插入 Overlay。
  ///
  /// 不能用 `OverlayEntry.mounted` 判断：它表示 entry 的 widget 已经 build，
  /// 而不是已经进入 Overlay 的 entries。insert 之后要等下一帧 Overlay rebuild
  /// 才为 true；同一帧内连续收到多个拖动事件（键盘动画、掉帧时很常见）就会
  /// 重复 insert —— debug 下断言「entry already present」，
  /// release 下同一个 entry 会在 Overlay 里出现两次，元素树被破坏，
  /// 之后所有触摸都不再命中，只剩系统返回键可用。
  bool _bubbleInserted = false;

  /// 已经请求过缩略图的页号（避免同一页重复进加载管线）。
  int? _thumbPage;

  /// 拖动缩略图防抖：快速划过很多页时一页都不加载，停手后才取当前页。
  /// 一口气划过几十页会把几十张整页原图（≈25MB/张）塞进加载管线和 GPU，
  /// 液态玻璃额外占着 atlas / shader 时就会把 UI 拖到冻结。
  Timer? _thumbDebounce;

  Timer? _settleTimer;

  /// 拖动中的预览页。松手后保留，直到父级 [currentPage] 追上目标页再交还控制权，
  /// 否则中间会出现「跳回旧页码」的一帧抖动。
  int? _preview;
  bool _editing = false;

  @override
  void dispose() {
    _settleTimer?.cancel();
    _thumbDebounce?.cancel();
    _hideBubble();
    _scrub.dispose();
    _input.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant _ProgressControls oldWidget) {
    super.didUpdateWidget(oldWidget);
    final preview = _preview;
    if (preview != null && widget.currentPage == preview) {
      setState(() {
        _preview = null;
        _settleTimer?.cancel();
      });
    }
  }

  void _startEditing() {
    _input.text = '${_preview ?? widget.currentPage}';
    setState(() => _editing = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _focus.requestFocus();
      _input.selection = TextSelection(
        baseOffset: 0,
        extentOffset: _input.text.length,
      );
    });
  }

  void _commitInput([String? value]) {
    final page = int.tryParse((value ?? _input.text).trim());
    if (page != null) {
      _requestJump(page);
    }
    if (!mounted) return;
    setState(() => _editing = false);
    _focus.unfocus();
  }

  void _requestJump(int page) {
    final max = widget.total < 1 ? 1 : widget.total;
    final target = page.clamp(1, max);
    setState(() => _preview = target);
    widget.onJump(target);
    // 兜底：即使跳转动画没触发滚动通知，1 秒后也要把控制权交还父级。
    _settleTimer?.cancel();
    _settleTimer = Timer(const Duration(seconds: 1), () {
      if (!mounted) return;
      setState(() => _preview = null);
    });
  }

  /// 拖动中：页码跟着手指走，并在滑杆上方浮一枚带缩略图的小窗户。
  ///
  /// 气泡走 [Overlay] 而不是 `Stack`：进度胶囊是一枚圆角的液态玻璃，画在
  /// 它里面的东西一律被裁到胶囊里，而气泡要浮在胶囊**外面**才有预览感。
  /// 气泡由 [_scrub] 驱动，拖动每帧只重建那一小块，玻璃胶囊不会跟着重建。
  void _scrubTo(double value) {
    final page = value.round();
    setState(() => _preview = page);
    final box = _sliderKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final total = widget.total < 1 ? 1 : widget.total;
    final t = total <= 1
        ? 0.0
        : ((value - 1) / (total - 1)).clamp(0.0, 1.0);
    _scrub.value = (
      page: page,
      center: box.localToGlobal(
        Offset(box.size.width * t, box.size.height / 2),
      ),
      // 换页时先留着旧图：新图落地前窗户不会突然空掉（AnimatedSwitcher 再淡入）。
      thumb: _scrub.value?.thumb,
      loading: _scrub.value?.loading ?? false,
    );
    final bubble = _bubble ??= OverlayEntry(builder: _bubbleBuilder);
    if (!_bubbleInserted) {
      Overlay.of(context, rootOverlay: true).insert(bubble);
      _bubbleInserted = true;
    }
    _loadThumb(page);
  }

  /// 页号变了才去要缩略图：拖动时每帧都会回调，不能每帧都进加载管线。
  ///
  /// 一次性快速划过很多页时，[page] 会在几帧里连跳几十个值。若每次换页都
  /// 立刻 `provider(page)`，就会同时发起几十个加载：每张整页原图 ≈25MB，
  /// 并发解码 + 液态玻璃每帧捕获会把线程压爆，UI 冻结但物理返回仍可用。
  /// 这里做防抖：只有手指停下（或松手）后才真正取最终停留页的缩略图。
  void _loadThumb(int page) {
    final provider = widget.thumbnailOf;
    if (provider == null) return;
    // 已经拿到这一页的图就别再排定时器。
    if (_thumbPage == page && _scrub.value?.thumb != null) return;
    _thumbDebounce?.cancel();
    _thumbDebounce = Timer(_thumbSettle, () {
      if (!mounted) return;
      _thumbPage = page;
      // 先进入 loading：气泡显示小转圈；拿到图或失败后一定要退出 loading，
      // 否则离线阅读等没有缩略图来源的场景会一直转圈。
      final before = _scrub.value;
      if (before != null) {
        _scrub.value = (
          page: before.page,
          center: before.center,
          thumb: before.thumb,
          loading: true,
        );
      }
      unawaited(() async {
        ui.Image? image;
        try {
          image = await provider(page);
        } catch (_) {
          image = null;
        }
        if (!mounted || _thumbPage != page) return;
        final current = _scrub.value;
        if (current == null) return;
        _scrub.value = (
          page: current.page,
          center: current.center,
          // 加载失败时若之前有图，继续留着旧图，避免气泡突然空掉。
          thumb: image ?? current.thumb,
          loading: false,
        );
      }());
    });
  }

  void _hideBubble() {
    _thumbDebounce?.cancel();
    if (_bubbleInserted) {
      _bubble?.remove();
    }
    _bubble = null;
    _bubbleInserted = false;
    _thumbPage = null;
    _scrub.value = null;
  }

  Widget _bubbleBuilder(BuildContext context) {
    return ValueListenableBuilder<_ScrubPreview?>(
      valueListenable: _scrub,
      builder: (context, preview, _) {
        if (preview == null) return const SizedBox.shrink();
        final screen = MediaQuery.sizeOf(context);
        final left = (preview.center.dx - _bubbleWidth / 2)
            .clamp(8.0, math.max(8.0, screen.width - _bubbleWidth - 8))
            .toDouble();
        final top =
            math.max(8.0, preview.center.dy - _bubbleHeight - _bubbleGap);
        return Positioned(
          left: left,
          top: top,
          width: _bubbleWidth,
          height: _bubbleHeight,
          child: IgnorePointer(
            // 出现动画：从小往上弹一点 + 淡入；之后的换页动画在气泡内部。
            child: TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 0, end: 1),
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOutCubic,
              builder: (context, t, child) => Opacity(
                opacity: t,
                child: Transform.scale(
                  scale: 0.9 + 0.1 * t,
                  alignment: Alignment.bottomCenter,
                  child: child,
                ),
              ),
              child: _ScrubBubble(
                page: preview.page,
                thumb: preview.thumb,
                loading: preview.loading,
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.total;
    final max = total < 1 ? 1 : total;
    final shown = _preview ?? widget.currentPage;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: <Widget>[
        GestureDetector(
          onTap: _editing ? null : _startEditing,
          child: SizedBox(
            width: 76,
            child: _editing
                ? TextField(
                    controller: _input,
                    focusNode: _focus,
                    autofocus: true,
                    keyboardType: TextInputType.number,
                    inputFormatters: <TextInputFormatter>[
                      FilteringTextInputFormatter.digitsOnly,
                    ],
                    textInputAction: TextInputAction.done,
                    textAlign: TextAlign.center,
                    decoration: InputDecoration.collapsed(
                      hintText: context.l10n.readerPageInputHint,
                    ),
                    onSubmitted: _commitInput,
                    onTapOutside: (_) => _commitInput(),
                  )
                : Text(
                    '$shown / $total',
                    style: AppTextStyle.footnote.of(context).toTabular,
                  ),
          ),
        ),
        const SizedBox(width: 8),
        // 提示在滑杆左侧：展开时挤占滑杆宽度，回缩后滑杆恢复原长。
        widget.hint,
        const SizedBox(width: 8),
        Expanded(
          child: Slider(
            key: _sliderKey,
            // 滑块位置直接跟着本地预览值走：手指一动就反馈，不等父级滚动通知。
            value: shown.clamp(1, max).toDouble(),
            min: 1,
            max: max.toDouble(),
            divisions: max > 1 ? max - 1 : null,
            // 自带的 floating label 画在滑杆盒子上方、会被玻璃胶囊裁掉，
            // 所以预览交给 [_scrubTo] 里的 Overlay 气泡。
            onChanged: total < 1 ? null : _scrubTo,
            onChangeEnd: total < 1
                ? null
                : (value) {
                    // 手势结束/取消的回调发生在手势竞技场（gesture arena）的
                    // resolve 阶段。若在这里同步 setState + 增删 Overlay +
                    // 启动滚动动画，会让后续的触摸事件路由卡死：界面仍流畅、
                    // 系统返回键仍可用，但所有触摸全部失灵。推迟到下一帧，
                    // 避开竞技场阶段再收尾。
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (!mounted) return;
                      _hideBubble();
                      _requestJump(value.round());
                    });
                  },
          ),
        ),
      ],
    );
  }
}

/// 拖动中的预览：页号 + 滑杆指针对应的全局锚点。
typedef _ScrubPreview = ({
  int page,
  Offset center,
  ui.Image? thumb,
  bool loading,
});

/// 拖动时浮在滑杆上方的「第 N 页」小窗户（深底浅字，和 prism 自带的
/// 滑杆标签同一套配色，只是搬到了胶囊外面）。
class _ScrubBubble extends StatelessWidget {
  const _ScrubBubble({
    required this.page,
    this.thumb,
    this.loading = false,
  });

  final int page;
  final ui.Image? thumb;

  /// 缩略图是否正在加载。没有图片来源（离线阅读等）或加载失败时为 false，
  /// 此时显示静态占位图标而不是一直转圈。
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final image = thumb;
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: SurfaceLevel.floatingOf(scheme).colorOf(scheme),
        shape: AppShape.xl,
        shadows: <BoxShadow>[
          BoxShadow(
            color: scheme.shadow.withValues(alpha: 0.28),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          children: <Widget>[
            Expanded(
              child: ClipRRect(
                borderRadius: AppRadius.all(AppCorner.lg),
                child: ColoredBox(
                  color: SurfaceLevel.inset.colorOf(scheme),
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeInCubic,
                    // 换页时新图从 96% 放大到 100% 淡入，像 iOS 的预览窗。
                    transitionBuilder: (child, animation) => FadeTransition(
                      opacity: animation,
                      child: ScaleTransition(
                        scale: Tween<double>(begin: 0.96, end: 1)
                            .animate(animation),
                        child: child,
                      ),
                    ),
                    child: image == null
                        ? Center(
                            key: ValueKey<String>(
                              loading ? 'loading' : 'placeholder',
                            ),
                            child: loading
                                ? const ActivityIndicator(size: 20)
                                : GlyphIcon(
                                    AppGlyphs.book,
                                    size: 28,
                                    color: scheme.onSurfaceVariant,
                                  ),
                          )
                        : SizedBox.expand(
                            key: ValueKey<int>(page),
                            child: RawImage(
                              image: image,
                              fit: BoxFit.cover,
                              filterQuality: FilterQuality.medium,
                            ),
                          ),
                  ),
                ),
              ),
            ),
            SizedBox(height: 6),
            Text(
              context.l10n.pageLabel(page),
              maxLines: 1,
              style: AppTextStyle.footnote.of(context, emphasized: true).copyWith(
                    color: scheme.onSurface,
                  ),
            ),
          ],
        ),
      ),
    );
  }
}
