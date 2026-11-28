import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:flutterjm3_plus/core/ehentai_client.dart';
import 'package:flutterjm3_plus/core/ehentai_download_service.dart';
import 'package:flutterjm3_plus/core/ehentai_models.dart';

/// 驗證 E 站「直接爬蟲」下載：逐頁 /s/ 解析 → fetchBytes → zip 封裝。
/// 用 MockClient + 臨時目錄，不碰真實網路/磁碟下載區。
void main() {
  test('downloadAll 抓取所有頁並封裝成 zip，頁數/順序/內容正確', () async {
    final pageCount = 3;
    final pages = List<int>.generate(pageCount, (i) => i);

    final client = EhClient(
      httpClient: MockClient((req) async {
        final url = req.url.toString();
        if (url.contains('/s/')) {
          // /s/ 單頁：回傳 <img id="img"> 原圖直鏈。
          final idx = pages.firstWhere((i) => url.contains('page$i'),
              orElse: () => 0);
          return http.Response.bytes(
            utf8Bytes(
              '<html><body><div id="img">'
              '<img id="img" src="https://ehgt.org/img/page$idx.jpg">'
              '</div></body></html>',
            ),
            200,
          );
        }
        if (url.contains('ehgt.org/img/')) {
          // 原圖：回傳可辨識的字節（首字母 = 頁號）。
          final m = RegExp(r'page(\d+)\.jpg').firstMatch(url);
          final idx = int.tryParse(m?.group(1) ?? '0') ?? 0;
          return http.Response.bytes(Uint8List.fromList(<int>[idx, 0x50, 0x4E, 0x47]), 200);
        }
        return http.Response('', 404);
      }),
    );

    final tmp = await Directory.systemTemp.createTemp('eh_dl_test_');
    final svc = EhDownloadService(client: client, directory: tmp);

    final detail = EhDetail(
      gallery: EhGallery(
        id: 'https://e-hentai.org/g/999/tok/',
        token: 'tok',
        title: '下載測試',
        cover: 'https://ehgt.org/cover.jpg',
        pages: pageCount,
      ),
      pageUrls: [
        for (final i in pages) 'https://e-hentai.org/s/page$i/999-${i + 1}',
      ],
    );

    final ok = await svc.downloadAll(detail);
    expect(ok, isTrue, reason: '三頁都應成功抓取並封裝');

    final task = svc.taskOf(detail)!;
    expect(task.done, pageCount);
    expect(task.failed, 0);
    expect(task.running, isFalse);
    expect(task.zipPath, isNotNull);

    final zipBytes = await File(task.zipPath!).readAsBytes();
    final archive = ZipDecoder().decodeBytes(zipBytes);
    expect(archive.files.length, pageCount);
    // 檔名補零到總頁數位數（3 頁 → 1.jpg/2.jpg/3.jpg），順序與內容對應。
    for (final i in pages) {
      final name = '${(i + 1).toString().padLeft('$pageCount'.length, '0')}.jpg';
      final f = archive.files.firstWhere((e) => e.name == name);
      expect(f.content[0], i, reason: '頁 $i 內容首字母應為 $i');
    }

    svc.dispose();
    client.close();
    tmp.deleteSync(recursive: true);
  });

  test('重複下載命中快取 zip，不重複爬取', () async {
    var fetchCount = 0;
    final client = EhClient(
      httpClient: MockClient((req) async {
        fetchCount++;
        final url = req.url.toString();
        if (url.contains('/s/')) {
          // /s/ 單頁：回傳 <img id="img"> 原圖直鏈。
          return http.Response.bytes(
            utf8Bytes('<html><img id="img" src="https://ehgt.org/x.jpg"></html>'),
            200,
          );
        }
        // 原圖：回傳真實 JPEG 魔數字節（不能回 HTML，否則會被 _isHtml 擋下）。
        return http.Response.bytes(
          Uint8List.fromList(<int>[0xFF, 0xD8, 0xFF, 0xE0]),
          200,
        );
      }),
    );
    final tmp = await Directory.systemTemp.createTemp('eh_dl_cache_');
    final svc = EhDownloadService(client: client, directory: tmp);
    final detail = EhDetail(
      gallery: EhGallery(
        id: 'https://e-hentai.org/g/888/tok2/',
        token: 'tok2',
        title: '快取測試',
        pages: 1,
      ),
      pageUrls: ['https://e-hentai.org/s/t/888-1'],
    );

    expect(await svc.downloadAll(detail), isTrue);
    final firstFetches = fetchCount;
    expect(firstFetches, greaterThan(0));

    fetchCount = 0;
    expect(await svc.downloadAll(detail), isTrue);
    expect(fetchCount, 0, reason: '已有 zip 應直接命中快取，不再發出任何請求');

    svc.dispose();
    client.close();
    tmp.deleteSync(recursive: true);
  });

  test('指定范围只抓选中页，zip 文件名保留绝对页码', () async {
    final hitPages = <int>[];
    final client = EhClient(
      httpClient: MockClient((req) async {
        final url = req.url.toString();
        if (url.contains('/s/')) {
          final m = RegExp(r'page(\d+)').firstMatch(url);
          final idx = int.tryParse(m?.group(1) ?? '0') ?? 0;
          hitPages.add(idx);
          return http.Response.bytes(
            utf8Bytes('<html><img id="img" src="https://ehgt.org/img/page$idx.jpg"></html>'),
            200,
          );
        }
        if (url.contains('ehgt.org/img/')) {
          final m = RegExp(r'page(\d+)\.jpg').firstMatch(url);
          final idx = int.tryParse(m?.group(1) ?? '0') ?? 0;
          return http.Response.bytes(Uint8List.fromList(<int>[idx]), 200);
        }
        return http.Response('', 404);
      }),
    );
    final tmp = await Directory.systemTemp.createTemp('eh_dl_range_');
    final svc = EhDownloadService(client: client, directory: tmp);
    final detail = EhDetail(
      gallery: EhGallery(
        id: 'https://e-hentai.org/g/777/tok3/',
        token: 'tok3',
        title: '範圍測試',
        cover: 'https://ehgt.org/cover.jpg',
        pages: 5,
      ),
      pageUrls: [
        for (var i = 0; i < 5; i++) 'https://e-hentai.org/s/page$i/777-${i + 1}',
      ],
    );

    final ok = await svc.downloadAll(detail, start: 2, end: 3);
    expect(ok, isTrue);
    final task = svc.taskOf(detail)!;
    expect(task.total, 2);
    expect(task.done, 2);
    expect(hitPages.toSet(), <int>{1, 2}, reason: '只应抓第 2、3 页（0-based index 1、2）');

    final archive = ZipDecoder().decodeBytes(await File(task.zipPath!).readAsBytes());
    expect(archive.files.map((e) => e.name).toList(), <String>['2.jpg', '3.jpg']);

    svc.dispose();
    client.close();
    tmp.deleteSync(recursive: true);
  });
}

Uint8List utf8Bytes(String s) => Uint8List.fromList(s.codeUnits);
