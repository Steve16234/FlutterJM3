import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive_io.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutterjm/core/platform_storage.dart';

/// 桌面端（Windows/Linux/macOS）的存储实现：直接读写 `<文档>/JMComic`。
///
/// 测试把根目录换成临时目录，验证 Android 通道之外的这条 Dart 路径：
/// 落盘 / 列举 / 断点续传用的文件大小 / zip 改名与打包 / 目录穿越拦截。
/// 这些正是 Windows 版与 Android 版唯一的实现差异所在。
void main() {
  late Directory root;

  Uint8List bytesOf(String text) => Uint8List.fromList(text.codeUnits);

  setUp(() async {
    root = await Directory.systemTemp.createTemp('jm_platform_storage');
    PlatformStorage.debugOverrideRoot(root.path);
  });

  tearDown(() async {
    PlatformStorage.debugOverrideRoot(null);
    if (await root.exists()) await root.delete(recursive: true);
  });

  test('savePage 建目录落盘，fileSize 与 listPages 能读回来', () async {
    final saved = await PlatformStorage.savePage(
      bytesOf('page-1'),
      'Album_1/Chapter_2/00001.png',
    );
    expect(saved, isNotNull);
    expect(File(saved!).existsSync(), isTrue);

    await PlatformStorage.savePage(
      bytesOf('page-22'),
      'Album_1/Chapter_2/00002.png',
    );

    expect(await PlatformStorage.fileSize('Album_1/Chapter_2/00001.png'), 6);
    expect(
      await PlatformStorage.listPages('Album_1/Chapter_2'),
      <String>['00001.png', '00002.png'],
    );
  });

  test('隐藏文件不算页，反斜杠路径按同一套规则解析', () async {
    await PlatformStorage.savePage(bytesOf('a'), 'A/B/00001.png');
    await PlatformStorage.savePage(bytesOf('meta'), 'A/B/.nomedia');
    await PlatformStorage.savePage(bytesOf('b'), r'A\B\00003.png');

    expect(
      await PlatformStorage.listPages('A/B'),
      <String>['00001.png', '00003.png'],
    );
  });

  test('fileSize 对不存在的文件返回 0', () async {
    expect(await PlatformStorage.fileSize('nope/none.bin'), 0);
  });

  test('moveFile 覆盖目标并留下完整文件', () async {
    await PlatformStorage.savePage(bytesOf('partial'), 'A/B/x.zip.part');
    await PlatformStorage.savePage(bytesOf('old'), 'A/B/x.zip');

    expect(await PlatformStorage.moveFile('A/B/x.zip.part', 'A/B/x.zip'), isTrue);
    expect(await PlatformStorage.fileSize('A/B/x.zip'), 7);
    expect(await PlatformStorage.fileSize('A/B/x.zip.part'), 0);
  });

  test('deleteFile 删除已落盘文件', () async {
    await PlatformStorage.savePage(bytesOf('a'), 'A/B/00001.png');
    expect(await PlatformStorage.deleteFile('A/B/00001.png'), isTrue);
    expect(await PlatformStorage.fileSize('A/B/00001.png'), 0);
  });

  test('相对路径不能穿越到根目录之外', () async {
    expect(await PlatformStorage.savePage(bytesOf('evil'), '../escape.png'), isNull);
    expect(await PlatformStorage.deleteFile('../../escape.png'), isFalse);
    expect(await PlatformStorage.listPages('../..'), isEmpty);
    // 根目录之外不应该出现任何文件。
    final outside = File('${root.parent.path}${Platform.pathSeparator}escape.png');
    expect(outside.existsSync(), isFalse);
  });

  test('makeZip 只打包页图，条目是裸文件名', () async {
    await PlatformStorage.savePage(bytesOf('a'), 'A/B/00001.png');
    await PlatformStorage.savePage(bytesOf('bb'), 'A/B/00002.png');

    final zipPath = await PlatformStorage.makeZip('A/B', null, 'chapter.zip');
    expect(zipPath, isNotNull);
    final file = File(zipPath!);
    expect(await file.exists(), isTrue);

    final archive = ZipDecoder().decodeBytes(await file.readAsBytes());
    expect(
      archive.files.map((f) => f.name).toList(),
      <String>['00001.png', '00002.png'],
    );

    await file.delete();
  });

  test('makeZip 支持只挑选中页，空目录返回 null', () async {
    await PlatformStorage.savePage(bytesOf('a'), 'A/B/00001.png');
    await PlatformStorage.savePage(bytesOf('bb'), 'A/B/00002.png');

    final zipPath = await PlatformStorage.makeZip('A/B', <String>['00002.png'], 'one.zip');
    expect(zipPath, isNotNull);
    final archive = ZipDecoder().decodeBytes(await File(zipPath!).readAsBytes());
    expect(archive.files.map((f) => f.name).toList(), <String>['00002.png']);
    await File(zipPath).delete();

    expect(await PlatformStorage.makeZip('A/none', null, 'empty.zip'), isNull);
  });
}
