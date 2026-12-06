import 'dart:async';

import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/widgets.dart';

/// 桌面（Windows）动效的时长与曲线。
///
/// 桌面动效比手机端快一档、幅度更小：鼠标操作频繁，过渡一慢就显得拖沓；
/// 幅度小，鼠标来回移动时才不晃眼。手机端仍走原来那套（卡片形变、
/// 弹簧按压、液态玻璃），这里只描述"桌面多出来的那一层"。
const Duration jmPageDuration = Duration(milliseconds: 220);
const Duration jmPageReverseDuration = Duration(milliseconds: 170);
const Duration jmHoverDuration = Duration(milliseconds: 180);
const Duration jmEntranceDuration = Duration(milliseconds: 260);
const Duration jmTabFadeDuration = Duration(milliseconds: 170);

/// 进入用 easeOutCubic：起步快、收尾稳，符合 Windows 的过渡手感。
const Curve jmEnterCurve = Curves.easeOutCubic;

/// 是否走桌面动效。
///
/// 用 `defaultTargetPlatform` 而不是 `dart:io Platform.isWindows`：widget 测试
/// 的默认平台是 android，桌面分支不会污染既有用例；Android 构建里这个判断
/// 恒为 false，动效保持原样。
bool jmDesktopMotion(BuildContext context) =>
    defaultTargetPlatform == TargetPlatform.windows;

/// 系统是否要求减少动画。
///
/// 对应 Windows 的「设置 → 辅助功能 → 视觉效果 → 动画效果」关闭，Flutter
/// 侧体现为 `MediaQuery.disableAnimations`。开了就全部直接跳终态。
bool jmReduceMotion(BuildContext context) =>
    MediaQuery.maybeDisableAnimationsOf(context) ?? false;

/// 桌面动效是否生效（平台对 + 用户没要求减少动画）。
bool jmMotionOn(BuildContext context) =>
    jmDesktopMotion(context) && !jmReduceMotion(context);

/// 列表项入场：淡入 + 轻微上移，只播一次。
///
/// [index] 用来错峰（每项晚 24ms，最多 8 项 ≈ 190ms），一屏卡片是"依次浮现"
/// 而不是整块同时出现。[enabled] 由调用方决定（非桌面 / 减少动画 / 首屏之外的
/// 项都不播，避免滚动时每建一项都动一下）。
class JmEntrance extends StatefulWidget {
  const JmEntrance({
    super.key,
    required this.child,
    this.index = 0,
    this.enabled = true,
  });

  final Widget child;
  final int index;
  final bool enabled;

  /// 首屏最多错峰多少项；再往后直接显示。
  static const int staggerLimit = 8;

  /// 只给首屏前若干项播入场（滚动新建的项不播）。
  static const int indexLimit = 12;

  @override
  State<JmEntrance> createState() => _JmEntranceState();
}

class _JmEntranceState extends State<JmEntrance>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: jmEntranceDuration,
  );
  late final Animation<double> _curve = CurvedAnimation(
    parent: _controller,
    curve: jmEnterCurve,
  );
  Timer? _delay;

  @override
  void initState() {
    super.initState();
    if (!widget.enabled) {
      _controller.value = 1;
      return;
    }
    final delayMs =
        widget.index.clamp(0, JmEntrance.staggerLimit) * 24;
    _delay = Timer(Duration(milliseconds: delayMs), () {
      if (mounted) _controller.forward();
    });
  }

  @override
  void dispose() {
    _delay?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;
    return FadeTransition(
      opacity: _curve,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, 0.06),
          end: Offset.zero,
        ).animate(_curve),
        child: widget.child,
      ),
    );
  }
}

/// 鼠标悬停时把内容轻微放大（封面专用）。
///
/// 放大被父级的圆角裁剪吸收，所以不会溢出卡片、也不会挤动相邻元素；
/// 这是桌面端最常见、也最不打扰的"可点"暗示。
class JmHoverZoom extends StatefulWidget {
  const JmHoverZoom({
    super.key,
    required this.child,
    this.scale = 1.04,
    this.enabled = true,
  });

  final Widget child;
  final double scale;
  final bool enabled;

  @override
  State<JmHoverZoom> createState() => _JmHoverZoomState();
}

class _JmHoverZoomState extends State<JmHoverZoom> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovering = true),
      onExit: (_) => setState(() => _hovering = false),
      child: AnimatedScale(
        scale: _hovering ? widget.scale : 1,
        duration: jmHoverDuration,
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}
