import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../core/platform_caps.dart';

/// 桌面端的「返回」输入约定。
///
/// Windows / Linux / macOS 没有系统返回手势，用户习惯的是：
/// * `Esc`
/// * `Alt+←`（macOS 上 `Cmd+←`）
/// * 鼠标侧键（后退键）
///
/// 三者都映射到当前 Navigator 的 `maybePop()`，所以对话框、sheet、二级页面
/// 与手机端返回键的行为完全一致。手机上没有这些输入设备，组件原样返回 child。
class DesktopNavigationShortcuts extends StatefulWidget {
  const DesktopNavigationShortcuts({
    super.key,
    required this.navigatorKey,
    required this.child,
  });

  final GlobalKey<NavigatorState> navigatorKey;
  final Widget child;

  @override
  State<DesktopNavigationShortcuts> createState() =>
      _DesktopNavigationShortcutsState();
}

class _DesktopNavigationShortcutsState
    extends State<DesktopNavigationShortcuts> {
  bool _goBack() {
    final navigator = widget.navigatorKey.currentState;
    if (navigator == null || !navigator.canPop()) return false;
    navigator.maybePop();
    return true;
  }

  KeyEventResult _onKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    final keyboard = HardwareKeyboard.instance;
    final altOrCmd = keyboard.isAltPressed || keyboard.isMetaPressed;
    final isBack = key == LogicalKeyboardKey.escape ||
        key == LogicalKeyboardKey.goBack ||
        key == LogicalKeyboardKey.browserBack ||
        (altOrCmd && key == LogicalKeyboardKey.arrowLeft);
    if (!isBack) return KeyEventResult.ignored;
    // 根路由上没有可返回的页面：交回给框架（Esc 在别处可能还有别的用途）。
    return _goBack() ? KeyEventResult.handled : KeyEventResult.ignored;
  }

  void _onPointerDown(PointerDownEvent event) {
    if (event.kind != PointerDeviceKind.mouse) return;
    if (event.buttons == kBackMouseButton) _goBack();
  }

  @override
  Widget build(BuildContext context) {
    if (!PlatformCaps.isDesktop) return widget.child;
    return Listener(
      onPointerDown: _onPointerDown,
      child: Focus(
        autofocus: true,
        onKeyEvent: _onKeyEvent,
        child: widget.child,
      ),
    );
  }
}
