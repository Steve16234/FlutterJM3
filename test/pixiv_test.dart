import 'dart:convert';

import 'package:flutterjm3_plus/core/pixiv_client.dart';
import 'package:flutterjm3_plus/core/pixiv_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class _FakeClient extends http.BaseClient {
  _FakeClient(this.handler);

  final Future<http.StreamedResponse> Function(http.BaseRequest) handler;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) => handler(request);

  static http.StreamedResponse jsonResp(int status, Object body) {
    final bytes = utf8.encode(jsonEncode(body));
    return http.StreamedResponse(
      Stream<List<int>>.fromIterable(<List<int>>[bytes]),
      status,
      headers: <String, String>{'content-type': 'application/json'},
    );
  }
}

void main() {
  group('pixivImageUrl', () {
    const original =
        'https://i.pximg.net/img-original/img/2024/01/01/00/00/00/123_p0.jpg';

    test('原图 + 官方源保持原样', () {
      expect(
        pixivImageUrl(original),
        original,
      );
    });

    test('换图片源 host', () {
      expect(
        pixivImageUrl(original, imageHost: 'i.pixiv.re'),
        contains('https://i.pixiv.re/'),
      );
    });

    test('大图 / 中图走 img-master 与后缀变换', () {
      final large = pixivImageUrl(original, quality: PixivQuality.large);
      expect(large, contains('/img-master/'));
      expect(large, contains('_master1200.jpg'));
      final medium = pixivImageUrl(original, quality: PixivQuality.medium);
      expect(medium, contains('_square1200.jpg'));
    });
  });

  group('PixivIllust.fromJson', () {
    test('多页图解析所有页与标签', () {
      final illust = PixivIllust.fromJson(<String, dynamic>{
        'id': 123,
        'title': '测试',
        'user': <String, dynamic>{'id': 9, 'name': '画师'},
        'meta_pages': <dynamic>[
          <String, dynamic>{
            'image_urls': <String, dynamic>{'original': 'https://a/1.jpg'},
          },
          <String, dynamic>{
            'image_urls': <String, dynamic>{'original': 'https://a/2.jpg'},
          },
        ],
        'tags': <dynamic>[
          <String, dynamic>{'name': '标签A'},
        ],
        'is_bookmarked': true,
      });
      expect(illust.id, 123);
      expect(illust.pages.length, 2);
      expect(illust.pageCount, 2);
      expect(illust.tags, <String>['标签A']);
      expect(illust.bookmarked, isTrue);
      expect(illust.cover, 'https://a/1.jpg');
    });

    test('单页图兜底解析', () {
      final illust = PixivIllust.fromJson(<String, dynamic>{
        'id': 1,
        'meta_single_page': <String, dynamic>{
          'original_image_url': 'https://a/single.jpg',
        },
      });
      expect(illust.pages, <String>['https://a/single.jpg']);
    });
  });

  group('PixivIllust.fromAjax 多图 URL（多图下载失败回归）', () {
    test('urls.original 带 _p0 时多页不产生 _p0_pN 双后缀', () {
      // 匿名 AJAX 详情的 urls.original 形如 ..._p0.jpg（已带页码）。
      // 修复前展开会生成 _p0_p0/_p0_p1，导致多图页全部 404。
      const base = 'https://i.pximg.net/img-original/img/2024/01/01/00/00/00/123';
      final illust = PixivIllust.fromAjax(<String, dynamic>{
        'id': 123,
        'illustTitle': '多图测试',
        'userId': 9,
        'userName': '画师',
        'pageCount': 3,
        'urls': <String, dynamic>{
          'original': '${base}_p0.jpg',
          'thumb': '${base}_p0_square1200.jpg',
        },
      });
      expect(illust.pages.length, 3);
      expect(illust.pages[0], '${base}_p0.jpg');
      expect(illust.pages[1], '${base}_p1.jpg');
      expect(illust.pages[2], '${base}_p2.jpg');
      for (final url in illust.pages) {
        expect(url, isNot(contains('_p0_p')));
        expect(url, matches(RegExp(r'_p\d+\.jpg$')));
      }
    });

    test('urls.original 无 _pN 时同样正确展开', () {
      const base = 'https://i.pximg.net/img-original/img/2024/01/01/00/00/00/456';
      final illust = PixivIllust.fromAjax(<String, dynamic>{
        'id': 456,
        'pageCount': 2,
        'urls': <String, dynamic>{'original': '$base.jpg'},
      });
      expect(illust.pages, <String>['${base}_p0.jpg', '${base}_p1.jpg']);
    });
  });

  group('PixivClient', () {
    test('登录解析 access_token 与用户', () async {
      final client = PixivClient(
        httpClient: _FakeClient((req) async {
          return _FakeClient.jsonResp(200, <String, dynamic>{
            'response': <String, dynamic>{
              'access_token': 'AT',
              'refresh_token': 'RT2',
              'expires_in': 3600,
              'user': <String, dynamic>{'id': 7, 'name': 'u'},
            },
          });
        }),
      );
      final session = await client.login('RT');
      expect(session.accessToken, 'AT');
      expect(session.userId, 7);
      expect(client.loggedIn, isTrue);
      client.close();
    });

    test('登录失败抛 PixivException', () async {
      final client = PixivClient(
        httpClient: _FakeClient((req) async {
          return _FakeClient.jsonResp(400, <String, dynamic>{
            'error': 'invalid_grant',
            'message': 'invalid refresh token',
          });
        }),
      );
      expect(
        () => client.login('bad'),
        throwsA(isA<PixivException>()),
      );
      client.close();
    });

    test('榜单解析作品列表（匿名 AJAX contents 格式）', () async {
      // 榜单/推荐已统一改走 www.pixiv.net 匿名 AJAX，载荷为 {"contents":[...]}，
      // 每条作品带 url（master1200 预览）与字符串 illust_page_count。
      final fake = _FakeClient((req) async {
        return _FakeClient.jsonResp(200, <String, dynamic>{
          'contents': <dynamic>[
            <String, dynamic>{
              'id': 55,
              'title': 'x',
              'url':
                  'https://i.pximg.net/img-master/img/2024/01/01/00/00/00/55_p0_master1200.jpg',
              'illust_page_count': '1',
              'user_id': 7,
              'user_name': 'artist',
              'tags': <String>[],
              'xRestrict': 0,
            },
          ],
        });
      });
      final client = PixivClient(httpClient: fake)
        ..restore(
          PixivSession(accessToken: 'AT', refreshToken: 'RT'),
        );
      final page = await client.ranking(mode: 'day');
      expect(page.items.length, 1);
      expect(page.items.first.id, 55);
      // 匿名榜单分页用页码：第 1 页有数据 → nextOffset = 2。
      expect(page.nextOffset, 2);
      client.close();
    });
  });

  group('fetchBytes 原图降级（访客预览/下载修复）', () {
    // 最小 JPEG 魔数（SOI + 少量填充）：图片校验只看开头两字节。
    final jpegBytes = <int>[0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10];

    test('原图 403 时自动降级 master1200 大图', () async {
      final requested = <String>[];
      final client = PixivClient(
        httpClient: MockClient((req) async {
          final url = req.url.toString();
          requested.add(url);
          if (url.contains('/img-original/')) {
            return http.Response('forbidden', 403);
          }
          if (url.contains('/img-master/') && url.contains('_master1200')) {
            return http.Response.bytes(jpegBytes, 200);
          }
          return http.Response('', 404);
        }),
      );
      final bytes = await client.fetchBytes(
        'https://i.pximg.net/img-original/img/2024/01/01/00/00/00/123_p0.jpg',
      );
      expect(bytes, jpegBytes);
      expect(requested.length, 2, reason: '原图失败后应重试一次大图');
      expect(requested[1], contains('/img-master/'));
      expect(requested[1], contains('_master1200.jpg'));
      client.close();
    });

    test('200 但内容是 HTML 时不返回，继续降级到可用的大图', () async {
      final requested = <String>[];
      final client = PixivClient(
        httpClient: MockClient((req) async {
          final url = req.url.toString();
          requested.add(url);
          if (url.contains('/img-original/')) {
            // 反代对原图回 200 的验证页（旧逻辑会把 HTML 当图片 → 预览全黑）。
            return http.Response('<!doctype html><title>[pixiv]</title>', 200);
          }
          if (url.contains('/img-master/') && url.contains('_master1200')) {
            return http.Response.bytes(jpegBytes, 200);
          }
          return http.Response('', 404);
        }),
      );
      final bytes = await client.fetchBytes(
        'https://i.pximg.net/img-original/img/2024/01/01/00/00/00/456_p0.jpg',
      );
      expect(bytes, jpegBytes, reason: '必须跳过 HTML 假响应，取到真实图片');
      expect(requested.length, greaterThanOrEqualTo(2));
      client.close();
    });

    test('全部返回 HTML 时抛出可读异常（不再静默写入坏文件）', () async {
      final client = PixivClient(
        httpClient: MockClient((req) async {
          return http.Response('<!doctype html><html>verify</html>', 200);
        }),
      );
      expect(
        () => client.fetchBytes(
          'https://i.pximg.net/img-original/img/2024/01/01/00/00/00/789_p0.jpg',
        ),
        throwsA(isA<PixivException>()),
      );
      client.close();
    });

    test('AVIF 等非白名单图片格式不再被误杀（多图第二张修复）', () async {
      // Pixiv master1200 近来也会回 AVIF：旧的白名单魔数校验只认 JPEG/PNG/
      // GIF/WebP，会把 AVIF 当假响应挡掉，导致「第一张（快取命中）能看、
      // 第二张起全部失败」。这里验证 AVIF 字节被正常放行。
      final avifBytes = <int>[
        0x00, 0x00, 0x00, 0x18, 0x66, 0x74, 0x79, 0x70, // size + 'ftyp'
        0x61, 0x76, 0x69, 0x66, 0x00, 0x00, 0x00, 0x00, // 'avif'
        0x61, 0x76, 0x69, 0x66, 0x6D, 0x69, 0x66, 0x31,
      ];
      final client = PixivClient(
        httpClient: MockClient((req) async {
          return http.Response.bytes(avifBytes, 200);
        }),
      );
      final bytes = await client.fetchBytes(
        'https://i.pximg.net/img-master/img/2024/01/01/00/00/00/999_p1_master1200.jpg',
      );
      expect(bytes, avifBytes, reason: 'AVIF 等合法图片格式必须放行');
      client.close();
    });
  });
}
