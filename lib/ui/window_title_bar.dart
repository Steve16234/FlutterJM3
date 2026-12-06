import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

import '../core/window_platform.dart';

/// Windows 自绘标题栏（沉浸式无边框窗口）。
///
/// 原生窗口去掉了系统标题栏（见 win32_window.cpp 的 WM_NCCALCSIZE），
/// 内容从窗口顶端铺满；这一条悬浮在最上层，左侧显示应用名，右侧是
/// 最小化 / 最大化(还原) / 关闭三个 Win11 风格按钮。
///
/// 动效全部对齐 Win11 的观感，而不是手机端那套弹簧/液态玻璃：
/// * 按钮 hover 是 120ms 的底色淡入（Win11 不用瞬切，也没有涟漪）；
/// * 按下时底色再深一档，松开回弹到 hover 色；
/// * 最大化 ↔ 还原的图标交叉淡入，避免硬切；
/// * 启动时整条标题栏淡入，避免窗口出现的瞬间"啪"地冒出一条；
/// * 窗口失焦（切到别的程序）时标题栏降到 55% 不透明度，和 Windows
///   原生标题栏在非激活窗口上的表现一致；
/// * 悬停显示 prism 的 Tooltip（最小化 / 最大化 / 关闭）。
///
/// 系统开启「减少动画」时（[MediaQuery.disableAnimations]，对应 Windows 的
/// 关闭动画效果 / 辅助功能设置）所有时长归零，直接跳到终态。
///
/// 布局用 Stack + Positioned 把按钮钉在右上角，避免被 Row 的 Expanded 挤出；
/// 图标自己用 CustomPaint 画（dart:ui 原生 API），不依赖 prism 的 Canvas 扩展。
/// 拖拽交给 Win32 的 WM_NCHITTEST（HTCAPTION），保留系统 move/size 行为；
/// 双击标题栏切换最大化。高度 40dp，与 C++ 的 TitleBarHeightPx 一致。
class WindowTitleBar extends StatefulWidget {
  const WindowTitleBar({super.key, required this.child, this.height = 40});

  final Widget child;
  final double height;

  @override
  State<WindowTitleBar> createState() => _WindowTitleBarState();
}

class _WindowTitleBarState extends State<WindowTitleBar>
    with SingleTickerProviderStateMixin {
  bool _maximized = false;

  StreamSubscription<bool>? _sub;

  /// 启动时标题栏的淡入（0 → 1）。
  late final AnimationController _entrance = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 180),
  );

  @override
  void initState() {
    super.initState();
    WindowPlatform.init();
    unawaited(WindowPlatform.isMaximized.then((value) {
      if (mounted) setState(() => _maximized = value);
    }));
    _sub = WindowPlatform.maximizedChanged.listen((value) {
      if (mounted) setState(() => _maximized = value);
    });
    _entrance.forward();
  }

  @override
  void dispose() {
    _sub?.cancel();
    _entrance.dispose();
    super.dispose();
  }

  Future<void> _toggleMaximize() async {
    final value = await WindowPlatform.toggleMaximize();
    if (value != null && mounted) setState(() => _maximized = value);
  }

  @override
  Widget build(BuildContext context) {
    if (!WindowPlatform.enabled) return widget.child;
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (reduceMotion) {
      // 减少动画：直接停在终态，别让首帧停在 0 透明度上。
      _entrance.value = 1;
    }
    return Column(
      children: <Widget>[
        SizedBox(
          height: widget.height,
          width: double.infinity,
          // 注意：**不要**在这里做"失焦变暗"。标题栏下面没有任何东西被绘制
          // （Flutter 的根不画背景），半透明叠加会直接透出引擎清屏的黑色，
          // 看起来就是"标题栏变黑了"。Windows 原生也只是把文字变灰，
          // 不会把整条标题栏压暗。
          child: FadeTransition(
            opacity: _entrance,
            child: _TitleBar(
              maximized: _maximized,
              reduceMotion: reduceMotion,
              onToggleMaximize: _toggleMaximize,
            ),
          ),
        ),
        Expanded(child: widget.child),
      ],
    );
  }
}

class _TitleBar extends StatelessWidget {
  const _TitleBar({
    required this.maximized,
    required this.reduceMotion,
    required this.onToggleMaximize,
  });

  final bool maximized;
  final bool reduceMotion;
  final VoidCallback onToggleMaximize;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return Container(
      color: SurfaceLevel.page.colorOf(scheme),
      child: Stack(
        alignment: AlignmentDirectional.centerStart,
        children: <Widget>[
          // 左侧拖动区：应用名 + 大片可拖拽空白。
          //
          // 拖动必须走 Dart → startDrag：Flutter 的视图窗口铺满整个客户区，
          // 鼠标事件被这个子窗口吃掉，父窗口的 WM_NCHITTEST（HTCAPTION）
          // 根本收不到。用 onPanStart 而不是 onTapDown，是为了让双击最大化
          // 仍然可用（按下就进系统 move 循环会吞掉第二次点击）。
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanStart: (_) => WindowPlatform.startDrag(),
              onDoubleTap: onToggleMaximize,
            ),
          ),
          // 应用名只是标识：IgnorePointer 让它不吃掉下面拖动区的指针事件
          // （RenderParagraph 自己会命中，不放行的话标题栏左侧有一小块拖不动）。
          IgnorePointer(
            child: Padding(
              padding: const EdgeInsetsDirectional.only(start: 16),
              child: Text(
                'JM',
                style: AppTextStyle.footnote.of(context, emphasized: true)
                    .copyWith(color: scheme.onSurfaceVariant),
              ),
            ),
          ),
          // 右上角窗口按钮（Stack 钉住，绝不被 Expanded 挤出）。
          PositionedDirectional(
            end: 0,
            top: 0,
            bottom: 0,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              // 按钮铺满标题栏高度（Win11 的命中区就是整条高度），
              // 不写死的话按钮只有图标那 12dp 高，边缘点不中。
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                _WindowButton(
                  kind: _CaptionKind.minimize,
                  semantic: '最小化',
                  reduceMotion: reduceMotion,
                  onPressed: WindowPlatform.minimize,
                ),
                _WindowButton(
                  kind:
                      maximized ? _CaptionKind.restore : _CaptionKind.maximize,
                  semantic: maximized ? '还原' : '最大化',
                  reduceMotion: reduceMotion,
                  onPressed: onToggleMaximize,
                ),
                _WindowButton(
                  kind: _CaptionKind.close,
                  semantic: '关闭',
                  reduceMotion: reduceMotion,
                  onPressed: WindowPlatform.close,
                  danger: true,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

enum _CaptionKind { minimize, maximize, restore, close }

/// Win11 关闭按钮的 hover 红与按下红。
const _closeHover = Color(0xFFC42B1C);
const _closePressed = Color(0xFFB0271A);

class _WindowButton extends StatefulWidget {
  const _WindowButton({
    required this.kind,
    required this.semantic,
    required this.onPressed,
    required this.reduceMotion,
    this.danger = false,
  });

  final _CaptionKind kind;
  final String semantic;
  final VoidCallback onPressed;
  final bool reduceMotion;
  final bool danger;

  @override
  State<_WindowButton> createState() => _WindowButtonState();
}

class _WindowButtonState extends State<_WindowButton> {
  bool _hovering = false;
  bool _pressed = false;

  Duration get _duration => widget.reduceMotion
      ? Duration.zero
      : const Duration(milliseconds: 120);

  void _setPressed(bool value) {
    if (_pressed != value) setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final Color background;
    if (widget.danger) {
      // 关闭键：hover 就整块变红（Win11 的表现），按下再深一档。
      background = _pressed
          ? _closePressed
          : (_hovering ? _closeHover : const Color(0x00000000));
    } else {
      background = _pressed
          ? scheme.onSurface.withValues(alpha: 0.14)
          : (_hovering
              ? scheme.onSurface.withValues(alpha: 0.08)
              : const Color(0x00000000));
    }
    final highlighted = _hovering || _pressed;
    final iconColor = widget.danger && highlighted
        ? const Color(0xFFFFFFFF)
        : scheme.onSurface;

    // 这里刻意**不用** prism 的 `Tooltip`：它内部是 `RawTooltip` +
    // 长按识别器，会把标题栏按钮的点击手势从竞技场里抢走（实测 onTap 不触发，
    // 点最大化/关闭毫无反应）。标题栏按钮的说明交给 Semantics，辅助功能照样读得到。
    return Semantics(
      label: widget.semantic,
      button: true,
      child: MouseRegion(
        // 标题栏按钮不是可点文本，保持箭头光标（Win11 也不用手型）。
        cursor: SystemMouseCursors.basic,
        onEnter: (_) => setState(() => _hovering = true),
        onExit: (_) {
          setState(() => _hovering = false);
          _setPressed(false);
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => _setPressed(true),
          onTapUp: (_) => _setPressed(false),
          onTapCancel: () => _setPressed(false),
          onTap: widget.onPressed,
          child: AnimatedContainer(
            duration: _duration,
            curve: Curves.easeOut,
            width: 44,
            color: background,
            child: Center(
              child: AnimatedSwitcher(
                duration: _duration,
                switchInCurve: Curves.easeOut,
                switchOutCurve: Curves.easeIn,
                // 最大化 ↔ 还原换图标时交叉淡入，不硬切。
                child: TweenAnimationBuilder<Color?>(
                  key: ValueKey<_CaptionKind>(widget.kind),
                  tween: ColorTween(end: iconColor),
                  duration: _duration,
                  curve: Curves.easeOut,
                  builder: (context, color, _) => CustomPaint(
                    size: const Size.square(12),
                    painter: _CaptionPainter(
                      kind: widget.kind,
                      color: color ?? iconColor,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
  }
}

/// 用 dart:ui 原生 API 画 Win11 风格的标题栏图标，不依赖 prism 的 Canvas 扩展。
class _CaptionPainter extends CustomPainter {
  const _CaptionPainter({required this.kind, required this.color});

  final _CaptionKind kind;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    final box = (Offset.zero & size).deflate(0.5);
    switch (kind) {
      case _CaptionKind.minimize:
        final y = box.top + box.height / 2;
        canvas.drawLine(Offset(box.left, y), Offset(box.right, y), paint);
      case _CaptionKind.maximize:
        canvas.drawRect(box, paint);
      case _CaptionKind.restore:
        final back = Rect.fromLTWH(
          box.left + 2,
          box.top,
          box.width - 2,
          box.height - 2,
        );
        canvas.drawRect(back, paint);
        final front = Rect.fromLTWH(
          box.left,
          box.top + 2,
          box.width - 2,
          box.height - 2,
        );
        canvas.drawRect(front, paint);
      case _CaptionKind.close:
        canvas.drawLine(box.topLeft, box.bottomRight, paint);
        canvas.drawLine(box.topRight, box.bottomLeft, paint);
    }
  }

  @override
  bool shouldRepaint(_CaptionPainter old) =>
      kind != old.kind || color != old.color;
}
