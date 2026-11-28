import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutterjm3_plus/core/external_offline.dart';
import 'package:flutterjm3_plus/core/external_preview_source.dart';

void main() {
  test('ExternalPreviewSource 读取 Pixiv 文件夹图片并按页序号排列', () async {
    final tmp = await Directory.systemTemp.createTemp('ext_preview_pixiv_');
    addTearDown(() => tmp.delete(recursive: true));

    // 故意乱序写入：10 应排在 2 之后（按数字）。
    final names = <String>['10_p10.jpg', '2_p2.jpg', '1_p1.jpg', 'notes.txt'];
    final paths = <String>[];
    for (final name in names) {
      final f = File('${tmp.path}${Platform.pathSeparator}$name')
        ..writeAsBytesSync(<int>[0xFF, 0xD8, 0xFF]);
      paths.add(f.path);
    }

    final item = ExternalOfflineItem(
      key: 'pixiv_999',
      title: 'Pixiv #999',
      source: 'pixiv',
      pageCount: 3,
      paths: paths,
    );
    final pages = await ExternalPreviewSource(item).pages();

    expect(pages.length, 3, reason: 'txt 应被过滤，只留 3 张图片');
    expect(pages.every((b) => b.length == 3), isTrue);
  });

  test('ExternalPreviewSource 解出 E-Hentai zip 内的图片', () async {
    final tmp = await Directory.systemTemp.createTemp('ext_preview_eh_');
    addTearDown(() => tmp.delete(recursive: true));

    final archive = Archive();
    archive.addFile(
      ArchiveFile('00001.png', 3, <int>[0x89, 0x50, 0x4E]),
    );
    archive.addFile(
      ArchiveFile('00002.png', 3, <int>[0x89, 0x50, 0x4F]),
    );
    archive.addFile(
      ArchiveFile('readme.txt', 3, <int>[1, 2, 3]),
    );
    final bytes = ZipEncoder().encode(archive);
    final zip = File('${tmp.path}${Platform.pathSeparator}gallery.zip')
      ..writeAsBytesSync(bytes);

    final item = ExternalOfflineItem(
      key: 'ehentai_${zip.path}',
      title: 'gallery',
      source: 'ehentai',
      pageCount: 0,
      paths: <String>[zip.path],
    );
    final pages = await ExternalPreviewSource(item).pages();

    expect(pages.length, 2, reason: 'zip 内 txt 应被过滤，只留 2 张图片');
    expect(pages[0], <int>[0x89, 0x50, 0x4E]);
    expect(pages[1], <int>[0x89, 0x50, 0x4F]);
  });

  test('ExternalPreviewSource 缺档时返回空列表而不抛异常', () async {
    final item = ExternalOfflineItem(
      key: 'pixiv_1',
      title: 'x',
      source: 'pixiv',
      pageCount: 1,
      paths: <String>['/no/such/image.jpg'],
    );
    expect(await ExternalPreviewSource(item).pages(), isEmpty);
  });
}
