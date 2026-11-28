import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutterjm3_plus/core/ehentai_client.dart';
import 'package:flutterjm3_plus/core/ehentai_models.dart';

/// 偽造 EH 精簡列表頁（含兩部作品），驗證 HTML 解析。
const String _listHtml = r'''
<html><body>
<div class="itg">
<table class="itg gltc"><tbody>
<tr>
  <td class="gl1c glcat"><div><a>Doujinshi</a></div></td>
  <td class="gl2c glname">
    <div class="glthumb"><img src="https://ehgt.org/aa/bb/thumb1.jpg"></div>
    <div><div>2024-01-02 10:20</div><div class="ir" style="background-position:0px -16px"></div></div>
  </td>
  <td class="gl3c glname">
    <a href="https://e-hentai.org/g/111111/abcdef1234/">測試作品甲</a>
    <div><a title="artist:foo">foo</a></div>
  </td>
  <td class="gl4c"><a href="https://e-hentai.org/user/foo">uploaderA</a><div>12 pages</div></td>
</tr>
<tr>
  <td class="gl1c glcat"><div><a>Manga</a></div></td>
  <td class="gl2c glname">
    <div class="glthumb"><img data-src="https://ehgt.org/cc/dd/thumb2.jpg"></div>
    <div><div>2024-02-03 11:00</div></div>
  </td>
  <td class="gl3c glname"><a href="https://e-hentai.org/g/222222/bcdef12345/">測試作品乙</a></td>
  <td class="gl4c"><a>uploaderB</a><div>5 pages</div></td>
</tr>
</tbody></table>
</div>
<a href="?page=1">Next &gt;</a>
</body></html>
''';

const String _detailHtml = r'''
<html><body>
<h1 class="glink">測試作品甲</h1>
<div id="gdt"><div><a><img src="https://ehgt.org/aa/bb/thumb1.jpg"></a></div></div>
<div>30 pages</div>
<div id="taglist"><table><tbody>
<tr><td class="tc">artist:</td><td><div><a onclick="tag('artist:foo',1)">foo</a></div></td></tr>
</tbody></table></div>
<script>
var showkey = "abc123showkey";
</script>
</body></html>
''';

void main() {
  test('EH 列表 HTML 解析出作品', () async {
    final client = EhClient(
      httpClient: MockClient((req) async => http.Response.bytes(utf8.encode(_listHtml), 200)),
    );
    final page = await client.latest();
    expect(page.items.length, 2);
    expect(page.items.first.title, '測試作品甲');
    expect(page.items.first.gid, '111111');
    expect(page.items.first.pages, 12);
    expect(page.items.first.cover, contains('ehgt.org'));
    expect(page.items[1].pages, 5);
    expect(page.nextOffset, 1);
    client.close();
  });

  test('EH 搜索按關鍵詞構造 URL', () async {
    Uri? captured;
    final client = EhClient(
      httpClient: MockClient((req) async {
        captured = req.url;
        return http.Response.bytes(utf8.encode(_listHtml), 200);
      }),
    );
    await client.search('初音 未来', page: 2, minStars: 3);
    expect(captured!.queryParameters['f_search'], '初音 未来');
    expect(captured!.queryParameters['page'], '2');
    expect(captured!.queryParameters['f_srdd'], '3');
    client.close();
  });

  test('EH 詳情解析 showkey 與標籤', () async {
    final client = EhClient(
      httpClient: MockClient((req) async => http.Response.bytes(utf8.encode(_detailHtml), 200)),
    );
    final g = EhGallery(
      id: 'https://e-hentai.org/g/111111/abcdef1234/',
      token: 'abcdef1234',
      title: '舊標題',
    );
    final detail = await client.detail(g);
    expect(detail.gallery.title, '測試作品甲');
    expect(detail.gallery.pages, 30);
    expect(detail.showKey, 'abc123showkey');
    expect(detail.tags, contains('artist:foo'));
    client.close();
  });

  test('EH 非 HTML 回應丟出可見錯誤', () async {
    final client = EhClient(
      httpClient: MockClient((req) async => http.Response('Just a moment...', 200)),
    );
    expect(client.latest(), throwsA(isA<EhException>()));
    client.close();
  });

  test('EH imagedispatch 圖片 URL 解析', () async {
    final client = EhClient(
      httpClient: MockClient((req) async {
        return http.Response(jsonEncode(<String, dynamic>{
          'i': 'https://ehgt.org/full/img1.jpg',
          's': 'nltoken',
        }), 200);
      }),
    );
    final detail = EhDetail(
      gallery: EhGallery(
        id: 'https://e-hentai.org/g/111111/abcdef1234/',
        token: 'abcdef1234',
        title: 't',
      ),
      mpvKey: 'mpvkey1',
      imageKeys: const <String>['key0', 'key1'],
    );
    final img = await client.imageUrl(detail, 1);
    expect(img.url, 'https://ehgt.org/full/img1.jpg');
    expect(img.referer, 'https://e-hentai.org/');
    expect(img.nextLength, 'nltoken');
    client.close();
  });

  test('EH 詳情 imagelist 為 JS 物件陣列（key 無引號）仍解析出 imgkey', () async {
    // 根因回歸：EH 現行 imagelist = [{k:'..',n:'..',t:'..'},...]，
    // jsonDecode 會失敗，必須靠 regex 摳 k；且 isMultiPage 需成立以走 imagedispatch。
    const detailJs = r'''
<html><body>
<h1 class="glink">多頁作品</h1>
<div>3 pages</div>
<script>
var mpvkey = "MPVKEY_XYZ";
var imagelist = [{k:'imgkey_a',n:'001',t:'https://ehgt.org/x/a.jpg'},{k:'imgkey_b',n:'002',t:'https://ehgt.org/x/b.jpg'}];
</script>
</body></html>
''';
    var postBody = '';
    final client = EhClient(
      httpClient: MockClient((req) async {
        if (req.method == 'POST') {
          postBody = req.body;
          return http.Response(jsonEncode(<String, dynamic>{
            'i': 'https://ehgt.org/full/page.jpg',
          }), 200);
        }
        return http.Response.bytes(utf8.encode(detailJs), 200);
      }),
    );
    final g = EhGallery(
      id: 'https://e-hentai.org/g/999999/deadbeef00/',
      token: 'deadbeef00',
      title: 't',
    );
    final detail = await client.detail(g);
    expect(detail.mpvKey, 'MPVKEY_XYZ');
    expect(detail.isMultiPage, isTrue, reason: 'imagelist 應解析出 imgkey 使 isMultiPage 成立');
    expect(detail.imageKeys, <String>['imgkey_a', 'imgkey_b']);
    final img = await client.imageUrl(detail, 0);
    expect(img.url, contains('ehgt.org'));
    expect(postBody, contains('"imgkey":"imgkey_a"'), reason: 'imagedispatch 應帶解析出的 imgkey');
    client.close();
  });

  test('EH 詳情收集 #gdt 的 /s/ 頁連結', () async {
    const detailHtml = r'''
<html><body>
<h1 class="glink">多頁作品</h1>
<div class="gpc">Showing 1 - 2 of 2 images</div>
<div id="gdt">
  <a href="https://e-hentai.org/s/tok1/123-1"><img src="https://ehgt.org/t/1.jpg"></a>
  <a href="/s/tok2/123-2"><img src="https://ehgt.org/t/2.jpg"></a>
</div>
</body></html>
''';
    final client = EhClient(
      httpClient: MockClient((req) async =>
          http.Response.bytes(utf8.encode(detailHtml), 200)),
    );
    final detail = await client.detail(EhGallery(
      id: 'https://e-hentai.org/g/123/tok/', token: 'tok', title: 't'));
    expect(detail.hasPageUrls, isTrue);
    expect(detail.pageUrls.length, 2);
    expect(detail.pageUrls[0], 'https://e-hentai.org/s/tok1/123-1');
    expect(detail.pageUrls[1], 'https://e-hentai.org/s/tok2/123-2');
    client.close();
  });

  test('EH /s/ 頁解析 <img id="img"> 原圖，優先於 imagedispatch', () async {
    var apiCalled = false;
    const sPage = r'''
<html><body>
<img id="img" src="https://ehgt.org/orig/page9.jpg">
<a id="loadfail" onclick="nl('abc123nl')">Reload broken image</a>
</body></html>
''';
    final client = EhClient(
      httpClient: MockClient((req) async {
        if (req.method == 'POST') {
          apiCalled = true;
          return http.Response(jsonEncode(<String, dynamic>{'i': 'x'}), 200);
        }
        return http.Response.bytes(utf8.encode(sPage), 200);
      }),
    );
    final detail = EhDetail(
      gallery: EhGallery(id: 'https://e-hentai.org/g/1/t/', token: 't', title: 't'),
      pageUrls: const <String>['https://e-hentai.org/s/tok/1-1'],
      mpvKey: 'mpv', imageKeys: const <String>['k0'],
    );
    final img = await client.imageUrl(detail, 0);
    expect(img.url, 'https://ehgt.org/orig/page9.jpg');
    expect(img.nextLength, 'abc123nl');
    expect(apiCalled, isFalse, reason: '有 /s/ 頁連結時不應呼叫 imagedispatch');
    client.close();
  });
}
