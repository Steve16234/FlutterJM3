import 'dart:ui' as ui;

import 'package:flutter/services.dart';

/// 下载图片的目标格式（Pixiv / E-Hentai 共用）。
///
/// * [keep]：保留来源原始字节（不做任何重编码，最快、无损）。
/// * png/jpeg/webp：统一重编码为目标格式。
/// * ico：把解码后的图像封装为 ICO 容器（内嵌 PNG，Windows 全兼容）。
enum ImageFormat {
  keep,
  png,
  jpeg,
  webp,
  ico;

  String get ext => switch (this) {
        keep => '',
        png => 'png',
        jpeg => 'jpg',
        webp => 'webp',
        ico => 'ico',
      };

  String get storageName => name;

  static ImageFormat fromStorage(Object? value) => switch (value) {
        'png' => ImageFormat.png,
        'jpeg' => ImageFormat.jpeg,
        'webp' => ImageFormat.webp,
        'ico' => ImageFormat.ico,
        _ => ImageFormat.keep,
      };
}

/// 图片格式转换工具（Pixiv / E-Hentai 共用同一套逻辑）。
///
/// 保留在独立文件，避免 Pixiv 与 E-Hentai 各自维护一份而漂移。
/// Pixiv 通过 `typedef PixivImageFormat = ImageFormat` 复用，API 完全兼容。
class ImageConverter {
  ImageConverter._();

  static const MethodChannel _channel = MethodChannel('flutterjm/storage');

  /// 把任意 Flutter 可解码图片字节转换为目标格式。
  ///
  /// * keep：原样返回。
  /// * png：Flutter 内建编码。
  /// * jpeg/webp：优先走 Android 原生 Bitmap.compress，失败降级为 PNG 字节。
  /// * ico：内嵌 PNG 的 ICO 容器。
  static Future<Uint8List> convert(Uint8List source, ImageFormat format) async {
    switch (format) {
      case ImageFormat.keep:
        return source;
      case ImageFormat.png:
        return await encodePngAsync(source) ?? source;
      case ImageFormat.jpeg:
        final native = await _nativeConvert(source, 'jpeg');
        if (native != null && native.isNotEmpty) return native;
        return await encodePngAsync(source) ?? source;
      case ImageFormat.webp:
        final native = await _nativeConvert(source, 'webp');
        if (native != null && native.isNotEmpty) return native;
        return await encodePngAsync(source) ?? source;
      case ImageFormat.ico:
        final png = await encodePngAsync(source);
        if (png == null) return source;
        return wrapPngAsIco(png);
    }
  }

  static Future<Uint8List?> _nativeConvert(Uint8List bytes, String target) async {
    try {
      return await _channel.invokeMethod<Uint8List>('convertImage', <String, dynamic>{
        'bytes': bytes,
        'format': target,
      });
    } catch (_) {
      return null;
    }
  }

  /// 异步把任意 Flutter 可解码图片编码为 PNG。
  static Future<Uint8List?> encodePngAsync(Uint8List bytes) async {
    try {
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      final image = frame.image;
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      codec.dispose();
      return data?.buffer.asUint8List();
    } catch (_) {
      return null;
    }
  }

  /// 将 PNG 字节封装为单图标 ICO（标准 ICONDIR + ICONDIRENTRY + PNG payload）。
  ///
  /// Windows Vista+ 支持 ICO 内嵌 PNG，可无损保存任意尺寸。
  static Uint8List wrapPngAsIco(Uint8List png) {
    var width = 256;
    var height = 256;
    if (png.length >= 24 &&
        png[0] == 0x89 &&
        png[1] == 0x50 &&
        png[2] == 0x4E &&
        png[3] == 0x47) {
      width = (png[16] << 24) | (png[17] << 16) | (png[18] << 8) | png[19];
      height = (png[20] << 24) | (png[21] << 16) | (png[22] << 8) | png[23];
    }
    final w = width & 0xFF;
    final h = height & 0xFF;
    final header = <int>[
      0x00, 0x00, // reserved
      0x01, 0x00, // type: icon
      0x01, 0x00, // count: 1
    ];
    final size = png.length;
    final entry = <int>[
      w, h, 0x00, 0x00,
      0x01, 0x00, 0x20, 0x00,
      size & 0xFF, (size >> 8) & 0xFF, (size >> 16) & 0xFF, (size >> 24) & 0xFF,
      0x16, 0x00, 0x00, 0x00, // image offset = 6 + 16 = 22
    ];
    return Uint8List.fromList(<int>[...header, ...entry, ...png]);
  }

  /// 从 URL 猜测扩展名（keep 模式用），失败回退 jpg。
  static String extFromUrl(String url) {
    final uri = Uri.tryParse(url);
    final path = uri?.path ?? url;
    final dot = path.lastIndexOf('.');
    if (dot > 0 && path.length - dot <= 6) return path.substring(dot + 1);
    return 'jpg';
  }
}
