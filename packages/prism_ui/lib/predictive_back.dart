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

  /// 正在接收本次系统返回手势的路由。
  ///
  /// 必须在 start 时锁定，不能在 update / commit / cancel 时重新找「当前可手势
  /// 返回的路由」：`handleStartBackGesture` 会把路由动画值设到 1 以下，
  /// 而 `ModalRoute.popGestureEnabled` 里有 `if (!animation.isCompleted)
  /// return false;`，动画一动它就不再成立。重新判断只会拿到 null，
  /// 于是 update / commit / cancel 全部丢失 —— start 时加上的
  /// `navigator.didStartUserGesture()` 没人配对，手势计数永远停在 1。
  ///
  /// 计数不为 0 时 `_ModalScope` 会给每个页面套上
  /// `IgnorePointer(ignoring: navigator.userGestureInProgress)`：
  /// 画面照常绘制，但整个 app 都点不动，只有系统返回键还能用。
  PredictiveBackRoute? _gestureRoute;

  /// 手势进行中，接收手势的路由是否已从导航栈移除（[didPop] / [didRemove]）。
  ///
  /// 这种路由自己的 `navigator?.didStopUserGesture()` 会因为 navigator 置空而
  /// 空转，controller 也可能已经 dispose；只能由 observer 把计数放掉。
  bool _gestureRouteDetached = false;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _route = route is ModalRoute<dynamic> ? route : null;
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (identical(_gestureRoute, route)) _gestureRouteDetached = true;
    if (identical(_route, route)) {
      _route = previousRoute is ModalRoute<dynamic> ? previousRoute : null;
    }
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    if (identical(_route, oldRoute)) {
      _route = newRoute is ModalRoute<dynamic> ? newRoute : null;
    }
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (identical(_gestureRoute, route)) _gestureRouteDetached = true;
    if (identical(_route, route)) _route = null;
    // 不清理 _gestureRoute：手势中路由被移除时，系统还会补一次
    // commit / cancel，还要靠它把手势计数放掉。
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
    // 快速连续手势：上一次还没 commit / cancel 就又来一个 start。
    // 这里不能直接 cancel 旧手势再 start 新手势 —— cancel 会先播一次回弹
    // 动画，新 start 又播一次返回动画，看起来就是「一次手势两次动画」。
    // 直接吞掉重复的 start，让系统把 update / commit 继续发给已锁定的路由。
    if (_gestureRoute != null) return true;
    final route = _handlable;
    if (route == null) return false;
    // 按钮触发的返回没有手势预览，交给系统正常 pop。
    if (backEvent.isButtonEvent) return false;
    _gestureRoute = route;
    _gestureRouteDetached = false;
    // 与 Flutter 一致：路由动画值 1 = 完全显示，手势 progress 1 = 返回完成，取反。
    route.handleStartBackGesture(progress: 1 - backEvent.progress);
    return true;
  }

  @override
  void handleUpdateBackGestureProgress(PredictiveBackEvent backEvent) {
    _gestureRoute?.handleUpdateBackGestureProgress(
      progress: 1 - backEvent.progress,
    );
  }

  @override
  void handleCommitBackGesture() => _finishGesture(pops: true);

  @override
  void handleCancelBackGesture() => _finishGesture(pops: false);

  void _finishGesture({required bool pops}) {
    final route = _gestureRoute;
    final detached = _gestureRouteDetached;
    _gestureRoute = null;
    _gestureRouteDetached = false;
    if (route == null) return;
    // 手势期间路由被移除（连续返回、代码里 pop）时，路由自己的
    // `navigator?.didStopUserGesture()` 会因为 navigator 已置空而空转，
    // 而且它的 controller 可能已经 dispose，再调 handle* 会炸。
    // 这种情况直接由 observer 把计数放掉；只在计数器确实还举着时动它，
    // 避免和路由自己的释放重复扣减。
    if (detached) {
      final nav = navigator;
      if (nav != null && nav.userGestureInProgress) nav.didStopUserGesture();
      return;
    }
    if (pops) {
      route.handleCommitBackGesture();
    } else {
      route.handleCancelBackGesture();
    }
  }

  /// 挂到 WidgetsApp 时由 PrismApp 负责 addObserver/removeObserver 的生命周期。
  void attach() {
    final binding = WidgetsBinding.instance;
    // 同一个实例被 add 两次的话，系统会把一次手势分发两次 start，
    // 于是出现两次返回动画。先摘后挂保证只注册一次。
    binding.removeObserver(this);
    binding.addObserver(this);
  }

  void detach() {
    WidgetsBinding.instance.removeObserver(this);
    // observer 被摘掉时手势若还没收尾，把它当成取消，别把计数留在 1。
    if (_gestureRoute != null) _finishGesture(pops: false);
  }
}
