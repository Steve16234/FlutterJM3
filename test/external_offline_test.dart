import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutterjm3_plus/core/external_offline.dart';
import 'package:flutterjm3_plus/core/pixiv_store.dart';

void main() {
  test('ExternalOfflineScanner 扫描 Pixiv 下载索引并按作品分组', () async {
    final tmp = await Directory.systemTemp.createTemp('ext_offline_pixiv_');
    addTearDown(() => tmp.delete(recursive: true));

    // 造两个同作品 + 一个不同作品的下载文件。
    final p1 = File('${tmp.path}${Platform.pathSeparator}111_p1.jpg')
      ..writeAsBytesSync(<int>[0xFF, 0xD8]);
    final p2 = File('${tmp.path}${Platform.pathSeparator}111_p2.jpg')
      ..writeAsBytesSync(<int>[0xFF, 0xD8]);
    final p3 = File('${tmp.path}${Platform.pathSeparator}222_p1.png')
      ..writeAsBytesSync(<int>[0x89, 0x50, 0x4E, 0x47]);

    final store = PixivStore(directory: tmp);
    await store.recordDownload(111, 1, p1.path);
    await store.recordDownload(111, 2, p2.path);
    await store.recordDownload(222, 1, p3.path);

    final scanner = ExternalOfflineScanner(pixivStore: store);
    final items = await scanner.scan();
    final pixiv = items.where((e) => e.source == 'pixiv').toList();

    expect(pixiv.length, 2, reason: '两部作品应分成两条');
    final illust111 = pixiv.firstWhere((e) => e.key == 'pixiv_111');
    expect(illust111.pageCount, 2);
    expect(illust111.bytes, greaterThan(0));
    expect(pixiv.firstWhere((e) => e.key == 'pixiv_222').pageCount, 1);
  });

  test('ExternalOfflineScanner 扫描 EHentaiDownloads 下的 zip', () async {
    final root = await Directory.systemTemp.createTemp('ext_offline_eh_');
    addTearDown(() => root.delete(recursive: true));
    final ehDir = Directory(
      '${root.path}${Platform.pathSeparator}EHentaiDownloads',
    )..createSync(recursive: true);
    final zip = File('${ehDir.path}${Platform.pathSeparator}12345_my_gallery_p1-10.zip')
      ..writeAsBytesSync(<int>[0x50, 0x4B, 0x03, 0x04]);

    final scanner = ExternalOfflineScanner(rootOverride: root.path);
    final items = await scanner.scan();
    final eh = items.where((e) => e.source == 'ehentai').toList();

    expect(eh.length, 1);
    expect(eh.first.title, contains('my_gallery'));
    expect(eh.first.paths.single, zip.path);
    expect(eh.first.isZip, isTrue);
  });

  test('无下载时返回空列表且不抛异常', () async {
    final root = await Directory.systemTemp.createTemp('ext_offline_empty_');
    addTearDown(() => root.delete(recursive: true));
    final scanner = ExternalOfflineScanner(rootOverride: root.path);
    expect(await scanner.scan(), isEmpty);
  });
}
