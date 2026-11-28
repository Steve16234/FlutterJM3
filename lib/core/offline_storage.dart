import 'dart:io';

import 'package:flutter/services.dart';

/// 统一的「离线下载根目录」与相册可见性控制。
///
/// 目标：JM / Pixiv / E-Hentai 三个内容源的下载都落在同一个原生离线根目录
/// （`getExternalFilesDir/JMComic`，由原生 `rootPath` 暴露），并共用同一个
/// 「在系统相册显示」开关——即设置页的 `settingsShowInGallery`（走原生
/// `setGalleryVisible`，它会遍历整个 storageRoot）。
///
/// 这样：
/// * 用户只需一个开关控制所有下载是否在相册出现；
/// * 关闭时原生 MediaStore 不收录 + 各子目录写入 `.nomedia` 双保险；
/// * 下载文件路径稳定，用户可在「离线」入口附近找到 PixivDownloads / EHentaiDownloads。
class OfflineStorage {
  OfflineStorage._();

  static const MethodChannel _channel = MethodChannel('flutterjm/storage');

  /// 原生离线根目录（getExternalFilesDir/JMComic）。失败回退 null。
  static Future<String?> rootPath() async {
    try {
      return await _channel.invokeMethod<String>('rootPath');
    } catch (_) {
      return null;
    }
  }

  /// 在离线根目录下取得子目录（如 `PixivDownloads` / `EHentaiDownloads`）。
  ///
  /// [subDir] 为空时返回根目录本身。测试环境可用 [rootOverride] 注入临时目录。
  static Future<Directory?> subDirectory(
    String subDir, {
    String? rootOverride,
  }) async {
    try {
      final root = rootOverride ?? await rootPath();
      if (root == null || root.isEmpty) return null;
      final dir = subDir.isEmpty ? Directory(root) : Directory('$root${Platform.pathSeparator}$subDir');
      if (!await dir.exists()) await dir.create(recursive: true);
      return dir;
    } catch (_) {
      return null;
    }
  }

  /// 应用相册可见性到某个下载子目录。
  ///
  /// * 原生 `setGalleryVisible` 统一收录/移除整个 storageRoot（包含本子目录）；
  /// * Dart 侧再按 [visible] 增删 `.nomedia`，双保险。
  static Future<void> applyGalleryVisibility(
    Directory dir, {
    required bool visible,
  }) async {
    try {
      final nomedia = File('${dir.path}${Platform.pathSeparator}.nomedia');
      if (visible) {
        if (await nomedia.exists()) await nomedia.delete();
      } else {
        if (!await nomedia.exists()) await nomedia.writeAsString('');
      }
      // 交给 JM 统一开关处理 MediaStore 增删（覆盖整个离线根目录）。
      await _channel.invokeMethod<void>('setGalleryVisible', <String, dynamic>{
        'visible': visible,
      });
    } catch (_) {}
  }
}
