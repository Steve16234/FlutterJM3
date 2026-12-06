import 'dart:io';

import 'package:flutter/services.dart';

import 'platform_caps.dart';

/// APK 下载状态（对应 Android `DownloadManager` 的状态码）。
class ApkDownloadStatus {
  const ApkDownloadStatus({
    required this.status,
    required this.downloaded,
    required this.total,
  });

  /// 1 等待 / 2 下载中 / 4 暂停 / 8 成功 / 16 失败。
  final int status;
  final int downloaded;
  final int total;

  bool get isRunning => status == 1 || status == 2 || status == 4;
  bool get isSuccess => status == 8;
  bool get isFailure => status == 16;

  double get progress => total > 0 ? (downloaded / total).clamp(0.0, 1.0) : 0.0;
}

/// 平台侧更新相关能力：打开链接、下载 APK（系统通知栏显示进度）、安装。
///
/// * **Android**：实现在 `MainActivity` 的 `flutterjm/update` 通道里，用系统
///   `DownloadManager` 下载并在通知栏显示进度，装完拉起系统安装器。
/// * **桌面（Windows / Linux / macOS）**：没有系统安装器，只有「用默认浏览器
///   打开链接」有意义；检查更新后直接把 Releases 页面交给浏览器（见
///   [supportsInstall]）。下载 / 安装相关方法在桌面端会抛
///   [UnsupportedError]，调用点必须先判断 [supportsInstall]。
class UpdatePlatform {
  const UpdatePlatform();

  static const MethodChannel _channel = MethodChannel('flutterjm/update');

  /// 本平台是否支持「应用内下载并安装更新包」。目前只有 Android 有。
  static bool get supportsInstall => PlatformCaps.canInstallApk;

  /// 用系统默认浏览器打开链接。
  Future<void> openUrl(String url) async {
    if (PlatformCaps.canInstallApk) {
      await _channel.invokeMethod<void>('openUrl', <String, Object?>{'url': url});
      return;
    }
    await _openWithSystemBrowser(url);
  }

  /// Android 交给系统下载器；**通知栏会自动显示进度**。返回下载 id。
  Future<int?> download({
    required String url,
    required String fileName,
  }) async {
    _requireAndroid('download');
    final id = await _channel.invokeMethod<int>('download', <String, Object?>{
      'url': url,
      'fileName': fileName,
    });
    return id;
  }

  /// 查询下载进度。
  Future<ApkDownloadStatus?> downloadStatus(int id) async {
    if (!PlatformCaps.canInstallApk) return null;
    final raw = await _channel.invokeMapMethod<String, Object?>(
      'downloadStatus',
      <String, Object?>{'id': id},
    );
    if (raw == null) return null;
    int asInt(Object? v) => v is int ? v : int.tryParse('${v ?? ''}') ?? 0;
    return ApkDownloadStatus(
      status: asInt(raw['status']),
      downloaded: asInt(raw['downloaded']),
      total: asInt(raw['total']),
    );
  }

  /// 调起系统安装界面（仅 Android）。
  Future<void> install(int id) async {
    _requireAndroid('install');
    await _channel.invokeMethod<void>('install', <String, Object?>{'id': id});
  }

  /// 删除一个已完成的下载（APK 安装后清理 / 镜像断了换下一个时用）。
  Future<void> deleteDownload(int id) async {
    _requireAndroid('deleteDownload');
    await _channel.invokeMethod<void>(
      'deleteDownload',
      <String, Object?>{'id': id},
    );
  }

  /// 读取当前安装包的真实版本（versionName / versionCode）。
  ///
  /// 用它而不是写死常量，避免 `pubspec.yaml` 改了版本、界面还显示旧号码。
  /// 桌面端没有 PackageManager，返回 null（调用方回落到 pubspec 常量）。
  Future<({String versionName, int versionCode})?> versionInfo() async {
    if (!PlatformCaps.canInstallApk) return null;
    final raw = await _channel.invokeMapMethod<String, Object?>('versionInfo');
    if (raw == null) return null;
    final code = raw['versionCode'];
    return (
      versionName: '${raw['versionName'] ?? ''}',
      versionCode: code is int ? code : int.tryParse('${code ?? ''}') ?? 0,
    );
  }

  void _requireAndroid(String method) {
    if (PlatformCaps.canInstallApk) return;
    throw UnsupportedError(
      '$method 只有 Android 有系统安装器；桌面端请用浏览器打开 Releases 页面',
    );
  }

  /// 桌面端打开链接：Windows 走 `ShellExecute`（默认浏览器），macOS/Linux 走
  /// `open` / `xdg-open`。
  static Future<void> _openWithSystemBrowser(String url) async {
    if (Platform.isWindows) {
      // rundll32 内部就是 ShellExecute，比 `cmd /c start` 少一层引号转义。
      try {
        final result = await Process.run(
          'rundll32',
          <String>['url.dll,FileProtocolHandler', url],
        );
        if (result.exitCode == 0) return;
      } catch (_) {
        // 继续用 cmd 兜底。
      }
      await Process.start(
        'cmd',
        <String>['/c', 'start', '', url],
        runInShell: true,
      );
      return;
    }
    if (Platform.isMacOS) {
      await Process.start('open', <String>[url]);
      return;
    }
    await Process.start('xdg-open', <String>[url]);
  }
}
