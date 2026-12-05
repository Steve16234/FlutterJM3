import 'package:flutter/services.dart';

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
/// 实现在 `MainActivity` 的 `flutterjm/update` 通道里；非 Android 平台没有实现，
/// 调用会抛 [MissingPluginException]，调用点要兜住。
class UpdatePlatform {
  const UpdatePlatform();

  static const MethodChannel _channel = MethodChannel('flutterjm/update');

  /// 用系统浏览器打开链接。
  Future<void> openUrl(String url) =>
      _channel.invokeMethod<void>('openUrl', <String, Object?>{'url': url});

  /// 交给系统下载器下载 APK；**通知栏会自动显示进度**。返回下载 id。
  Future<int?> download({
    required String url,
    required String fileName,
  }) async {
    final id = await _channel.invokeMethod<int>('download', <String, Object?>{
      'url': url,
      'fileName': fileName,
    });
    return id;
  }

  /// 查询下载进度。
  Future<ApkDownloadStatus?> downloadStatus(int id) async {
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

  /// 调起系统安装界面。
  Future<void> install(int id) =>
      _channel.invokeMethod<void>('install', <String, Object?>{'id': id});

  /// 删除一个已完成的下载（APK 安装后清理 / 镜像断了换下一个时用）。
  Future<void> deleteDownload(int id) => _channel.invokeMethod<void>(
        'deleteDownload',
        <String, Object?>{'id': id},
      );

  /// 读取当前安装包的真实版本（versionName / versionCode）。
  ///
  /// 用它而不是写死常量，避免 `pubspec.yaml` 改了版本、界面还显示旧号码。
  Future<({String versionName, int versionCode})?> versionInfo() async {
    final raw = await _channel.invokeMapMethod<String, Object?>('versionInfo');
    if (raw == null) return null;
    final code = raw['versionCode'];
    return (
      versionName: '${raw['versionName'] ?? ''}',
      versionCode: code is int ? code : int.tryParse('${code ?? ''}') ?? 0,
    );
  }
}
