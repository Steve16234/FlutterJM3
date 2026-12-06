import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

import 'motion.dart';

/// 页面转场：Windows 用「淡入 + 轻微上移」，其它平台沿用 prism 的卡片形变。
///
/// 手机端那套卡片形变（从被点卡片的矩形放大到全屏）是为触摸设计的，
/// 桌面鼠标点开一个列表项时，"整页从卡片位置长出来"幅度太大、也慢；
/// Windows 上改成 220ms 的淡入 + 12dp 上移，和系统里打开窗口/页面的手感一致。
///
/// 其余语义全部继承 [CardPageRoute]（`offstage` 处理、`KeyboardInsetHold`、
/// 预测式返回等），所以只是换了视觉过渡，不是另造一套路由。
class JmPageRoute<T> extends CardPageRoute<T> {
  JmPageRoute({required super.builder, super.settings});

  /// 桌面动效是否生效。
  ///
  /// 路由的时长是 getter、拿不到 `BuildContext`，所以这里用全局的
  /// `defaultTargetPlatform` 与无障碍开关；`buildTransitions` 里再用 context
  /// 复核一次（两处判断必须一致，否则会出现"时长按桌面算、过渡按手机画"）。
  static bool get _desktopMotion =>
      defaultTargetPlatform == TargetPlatform.windows &&
      !WidgetsBinding.instance.platformDispatcher.accessibilityFeatures
          .disableAnimations;

  @override
  Duration get transitionDuration =>
      _desktopMotion ? jmPageDuration : super.transitionDuration;

  @override
  Duration get reverseTransitionDuration =>
      _desktopMotion ? jmPageReverseDuration : super.reverseTransitionDuration;

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (!_desktopMotion || !jmMotionOn(context)) {
      return super.buildTransitions(
        context,
        animation,
        secondaryAnimation,
        child,
      );
    }
    final curved = CurvedAnimation(
      parent: animation,
      curve: jmEnterCurve,
      reverseCurve: Curves.easeInCubic,
    );
    return FadeTransition(
      opacity: curved,
      child: SlideTransition(
        // 0.014 ≈ 1280 高窗口下的 12dp：只够读出"从下方进入"，不晃。
        position: Tween<Offset>(
          begin: const Offset(0, 0.014),
          end: Offset.zero,
        ).animate(curved),
        child: child,
      ),
    );
  }
}
