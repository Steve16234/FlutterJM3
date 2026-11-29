import 'package:flutter/services.dart' show PredictiveBackEvent;
import 'package:flutter/widgets.dart';

/// 让 Android 系统级「预测式返回」手势驱动 prism 自己的路由转场动画。
///
/// Material 应用默认靠 `PredictiveBackPageTransitionsBuilder` 接收系统返回手势，
/// 但 prism_ui 用自定义路由（`CardPageRoute` / `_OpenContainerRoute` 等），
/// 不走 Material 的 PageTransitionsTheme，所以系统手势没有接收方 —— 从屏幕边缘
/// 返回时只会瞬间 pop，没有跟手的预览动画。
///
/// prism 的路由都继承 `TransitionRoute`，已实现 [PredictiveBackRoute] 的四个方法；
/// 这里补上缺的那环：一个 [WidgetsBindingObserver] 接收系统事件，一个
/// [NavigatorObserver] 跟踪当前路由，把事件转发给它。
/// 手势进度写进路由的 animation controller，就驱动了 prism 的卡片形变 / 淡出。
///
/// 用法：作为 [WidgetsApp.navigatorObservers] 的一项挂上即可（[PrismApp] 已接入）。
class PredictiveBackObserver extends NavigatorObserver
    with WidgetsBindingObserver {
  ModalRoute<dynamic>? _route;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _route = route as ModalRoute<dynamic>;
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (identical(_route, route)) {
      _route = previousRoute as ModalRoute<dynamic>?;
    }
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    if (identical(_route, oldRoute)) {
      _route = newRoute as ModalRoute<dynamic>?;
    }
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (identical(_route, route)) _route = null;
  }

  /// 当前接收手势的路由：必须是 current 且还能 pop。
  PredictiveBackRoute? get _handlable {
    final route = _route;
    if (route == null) return null;
    // ModalRoute（TransitionRoute）都实现了 PredictiveBackRoute。
    if (!route.isCurrent || !route.popGestureEnabled) return null;
    return route;
  }

  @override
  bool handleStartBackGesture(PredictiveBackEvent backEvent) {
    final route = _handlable;
    if (route == null) return false;
    // 按钮触发的返回没有手势预览，交给系统正常 pop。
    if (backEvent.isButtonEvent) return false;
    // 与 Flutter 一致：路由动画值 1 = 完全显示，手势 progress 1 = 返回完成，取反。
    route.handleStartBackGesture(progress: 1 - backEvent.progress);
    return true;
  }

  @override
  void handleUpdateBackGestureProgress(PredictiveBackEvent backEvent) {
    _handlable?.handleUpdateBackGestureProgress(
      progress: 1 - backEvent.progress,
    );
  }

  @override
  void handleCommitBackGesture() => _handlable?.handleCommitBackGesture();

  @override
  void handleCancelBackGesture() => _handlable?.handleCancelBackGesture();

  /// 挂到 WidgetsApp 时由 PrismApp 负责 addObserver/removeObserver 的生命周期。
  void attach() => WidgetsBinding.instance.addObserver(this);
  void detach() => WidgetsBinding.instance.removeObserver(this);
}
