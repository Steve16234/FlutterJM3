import 'dart:io';

/// 各平台的「系统能力」差异，集中一处判断，避免 `Platform.isXxx` 散落在界面层。
///
/// 这些差异不是渲染层的（那部分由 prism_ui 按 `TargetPlatform` 自己处理），
/// 而是**系统服务**的有无：
///
/// * 相册 / 分享面板 / 应用内安装 APK 只有移动端有；
/// * 桌面端对应的是文件管理器里的「定位到文件」和浏览器里的发布页。
class PlatformCaps {
  const PlatformCaps._();

  /// 桌面（Windows / Linux / macOS）：有窗口、有鼠标键盘、没有系统分享面板。
  static bool get isDesktop =>
      Platform.isWindows || Platform.isLinux || Platform.isMacOS;

  /// 系统会显示窗口 / 可自由改窗口大小：桌面独有。
  static bool get supportsWindow => isDesktop;

  /// 系统相册（Android MediaStore / iOS 照片）。桌面没有这个概念，
  /// 设置页的「在相册中显示」开关在桌面端不展示。
  static bool get hasSystemGallery => Platform.isAndroid || Platform.isIOS;

  /// 有系统分享面板（`ACTION_SEND` / `UIActivityViewController`）。
  /// 桌面端退化为在文件管理器中定位文件。
  static bool get hasSystemShareSheet => Platform.isAndroid || Platform.isIOS;

  /// 能在应用内自更新（系统下载器拉 APK + 拉起安装器）。
  /// 桌面端的「检查更新」只负责把发布页交给浏览器。
  static bool get canInstallApk => Platform.isAndroid;
}
