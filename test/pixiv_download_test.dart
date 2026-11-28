import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutterjm3_plus/core/pixiv_download_service.dart';

void main() {
  group('PixivImageFormat', () {
    test('副档名与存储名对应正确', () {
      expect(PixivImageFormat.keep.ext, '');
      expect(PixivImageFormat.png.ext, 'png');
      expect(PixivImageFormat.jpeg.ext, 'jpg');
      expect(PixivImageFormat.webp.ext, 'webp');
      expect(PixivImageFormat.ico.ext, 'ico');
    });

    test('fromStorage 正确解析且对未知值回退 keep', () {
      expect(PixivImageFormat.fromStorage('png'), PixivImageFormat.png);
      expect(PixivImageFormat.fromStorage('jpeg'), PixivImageFormat.jpeg);
      expect(PixivImageFormat.fromStorage('webp'), PixivImageFormat.webp);
      expect(PixivImageFormat.fromStorage('ico'), PixivImageFormat.ico);
      expect(PixivImageFormat.fromStorage('garbage'), PixivImageFormat.keep);
      expect(PixivImageFormat.fromStorage(null), PixivImageFormat.keep);
    });
  });

  group('wrapPngAsIco', () {
    test('产出合法 ICONDIR 头与单一图项', () {
      // 构造一个最小 PNG：签名 + IHDR(宽 32 高 48, 大端)。
      final png = Uint8List.fromList(<int>[
        0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, // signature
        0, 0, 0, 13, 0x49, 0x48, 0x44, 0x52, // IHDR length + type
        0, 0, 0, 32, // width = 32
        0, 0, 0, 48, // height = 48
      ]);
      final ico = PixivDownloadService.wrapPngAsIco(png);

      // ICONDIR: reserved(2)=0, type(2)=1, count(2)=1
      expect(ico[0], 0);
      expect(ico[1], 0);
      expect(ico[2], 1);
      expect(ico[3], 0);
      expect(ico[4], 1);
      expect(ico[5], 0);
      // ICONDIRENTRY: width/height
      expect(ico[6], 32);
      expect(ico[7], 48);
      // ICONDIR 6 bytes；ICONDIRENTRY 的 bytesInRes 在 offset 14，imageOffset 在 18。
      expect(ico[14], png.length & 0xFF);
      expect(ico[18], 22); // imageOffset = 22
      expect(ico[19], 0);
      // payload 原样内嵌 PNG
      expect(ico.sublist(22), equals(png));
    });

    test('非 PNG 输入也能产出 22 字节头 + 原始负载', () {
      final raw = Uint8List.fromList(<int>[1, 2, 3, 4]);
      final ico = PixivDownloadService.wrapPngAsIco(raw);
      expect(ico.length, 22 + raw.length);
      expect(ico.sublist(22), equals(raw));
    });
  });
}
