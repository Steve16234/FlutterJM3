import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// 自绘标题栏与原生窗口之间的桥（仅 Windows 有实现）。
///
/// 原生侧在 `windows/runner/flutter_window.cpp` 注册了 `flutterjm/window`
/// 通道：无边框窗口去掉系统标题栏后，拖动 / 最小化 / 最大化 / 关闭都要
/// 由这里转发给 Win32。其它平台没有这个通道，所有方法都是安全的空操作，
/// 标题栏 UI 也不会显示。
///
/// 用 `defaultTargetPlatform` 而不是 `Platform.isWindows`：后者在 Web 上
/// 不可用，前者在编译期就能定下来，其它桌面平台（macOS / Linux）保留系统
/// 标题栏、不启用这套无边框实现。
class WindowPlatform {
  const WindowPlatform._();

  static const MethodChannel _channel = MethodChannel('flutterjm/window');

  /// 只有 Windows 桌面才画自绘标题栏。
  static bool get enabled =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;

  static final StreamController<bool> _maximized =
      StreamController<bool>.broadcast(sync: true);

  /// 最大化状态变化（原生主动推送：双击标题栏、Win+↑、贴靠等）。
  static Stream<bool> get maximizedChanged => _maximized.stream;

  /// 初始化：注册原生 → Dart 的状态通知监听。
  static void init() {
    if (!enabled) return;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'maximizedChanged') {
        _maximized.add(call.arguments as bool);
      }
    });
  }

  static Future<bool> get isMaximized async {
    if (!enabled) return false;
    try {
      return await _channel.invokeMethod<bool>('isMaximized') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> minimize() => _invoke('minimize');
  static Future<void> maximize() => _invoke('maximize');
  static Future<void> restore() => _invoke('restore');
  static Future<void> close() => _invoke('close');
  static Future<void> startDrag() => _invoke('startDrag');

  static Future<bool?> toggleMaximize() async {
    if (!enabled) return null;
    try {
      return await _channel.invokeMethod<bool>('toggleMaximize');
    } catch (_) {
      return null;
    }
  }

  /// 弹出系统文件夹选择框；返回选中的绝对路径，用户取消返回 null。
  static Future<String?> pickFolder() async {
    if (!enabled) return null;
    try {
      return await _channel.invokeMethod<String>('pickFolder');
    } catch (_) {
      return null;
    }
  }

  /// 用系统默认方式打开一个路径（目录 → 资源管理器）。
  ///
  /// 走原生 `ShellExecuteW`，比 `Process.start('explorer.exe')` 可靠：
  /// 受限进程里后者会被拒且异常被吞掉，表现就是"点了没反应"。
  static Future<bool> openPath(String path) async {
    if (!enabled || path.isEmpty) return false;
    try {
      return await _channel.invokeMethod<bool>(
            'openPath',
            <String, Object?>{'path': path},
          ) ??
          false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> _invoke(String method) async {
    if (!enabled) return;
    try {
      await _channel.invokeMethod<void>(method);
    } catch (_) {}
  }
}
