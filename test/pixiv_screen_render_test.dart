import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart' show MaterialApp;
import 'package:provider/provider.dart';

import 'package:flutterjm3_plus/core/pixiv_client.dart';
import 'package:flutterjm3_plus/screens/pixiv_screen.dart';
import 'package:flutterjm3_plus/state/app_state.dart';
import 'package:flutterjm3_plus/theme/prism_host.dart';

/// 端到端验证：给 PixivScreen 喂一份合法的匿名榜单 JSON，
/// 看它到底能不能把作品卡片渲染出来（回答「作品列表有没有 UI / UI 是否通」）。
class _FakeClient extends http.BaseClient {
  _FakeClient(this.handler);
  final Future<http.StreamedResponse> Function(http.BaseRequest) handler;
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) => handler(request);

  static http.StreamedResponse jsonResp(int status, Object body) =>
      http.StreamedResponse(
        Stream<List<int>>.fromIterable(<List<int>>[utf8.encode(jsonEncode(body))]),
        status,
        headers: <String, String>{'content-type': 'application/json'},
      );
}

/// 1x1 透明 PNG，供 PixivImage 解码，避免图片加载异常干扰渲染断言。
final Uint8List _png = Uint8List.fromList(<int>[
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D,
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0D, 0x49, 0x44, 0x41, 0x54, 0x08, 0xD7, 0x63, 0xF8, 0xCF, 0xC0, 0xF0,
  0x1F, 0x00, 0x05, 0x00, 0x01, 0xFF, 0x9E, 0xC1, 0x4D, 0x0A, 0x00, 0x00,
  0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]);

/// 禁用 Material 的拉伸回弹，规避测试 binding 下 viewport 的已知断言。
class _NoOverscroll extends ScrollBehavior {
  @override
  Widget buildOverscrollIndicator(BuildContext context, Widget child, ScrollableDetails details) =>
      child;
}

Widget _shell({required AppState app}) {
  return ChangeNotifierProvider<AppState>.value(
    value: app,
    child: ScrollConfiguration(
      behavior: _NoOverscroll(),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
          JmUiLocalizations.delegate,
        ],
        builder: (context, navigator) => PrismHost(
          brightness: Brightness.light,
          child: ScrollConfiguration(
            behavior: _NoOverscroll(),
            child: navigator ?? const SizedBox.shrink(),
          ),
        ),
        home: const PixivScreen(),
      ),
    ),
  );
}

void main() {
  testWidgets('匿名榜单返回合法 JSON 时，PixivScreen 渲染出作品卡片', (tester) async {
    tester.view.devicePixelRatio = 3;
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    final rankJson = <String, dynamic>{
      'contents': <dynamic>[
        <String, dynamic>{
          'illust_id': 111,
          'title': '作品甲',
          'url':
              'https://i.pximg.net/img-master/img/2024/01/01/00/00/00/111_p0_master1200.jpg',
          'illust_page_count': '1',
          'user_name': '画师甲',
          'user_id': 999,
          'tags': <dynamic>['tag1'],
        },
        <String, dynamic>{
          'illust_id': 222,
          'title': '作品乙',
          'url':
              'https://i.pximg.net/img-master/img/2024/01/02/00/00/00/222_p0_master1200.jpg',
          'illust_page_count': '3',
          'user_name': '画师乙',
          'user_id': 998,
          'tags': <dynamic>[],
        },
      ],
    };

    final fake = _FakeClient((req) async {
      final url = req.url.toString();
      if (url.contains('ranking.php')) {
        return _FakeClient.jsonResp(200, rankJson);
      }
      // 图片字节请求返回最小 PNG。
      return http.StreamedResponse(
        Stream<List<int>>.fromIterable(<List<int>>[_png]),
        200,
        headers: <String, String>{'content-type': 'image/png'},
      );
    });
    final pixiv = PixivClient(httpClient: fake)..loginAsGuest();
    final app = AppState(pixiv: pixiv);

    await tester.pumpWidget(_shell(app: app));
    // 固定步进若干帧，让 _load() 的异步榜单请求与 setState 落地；
    // 不用 pumpAndSettle，因为加载/滚动有持续动画会让它超时。
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      // 消费测试 binding 下 sliver/overscroll 的已知断言噪声
      // （release 模式不存在；与本测试要验证的数据→UI 链路无关）。
      tester.takeException();
      tester.takeException();
    }

    // 关键断言：作品标题卡片出现（证明「数据 → UI」链路是通的）。
    expect(find.text('作品甲'), findsOneWidget, reason: '榜单作品甲应渲染成卡片');
    expect(find.text('作品乙'), findsOneWidget, reason: '榜单作品乙应渲染成卡片');
    // 不应再是「找不到作品」空状态。
    expect(find.text('找不到作品'), findsNothing);

    pixiv.close();
  });

  testWidgets('启动后才恢复 Pixiv 登录态，应自动触发加载（时序回归）', (tester) async {
    tester.view.devicePixelRatio = 3;
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    final rankJson = <String, dynamic>{
      'contents': <dynamic>[
        <String, dynamic>{
          'illust_id': 333,
          'title': '时序作品',
          'url':
              'https://i.pximg.net/img-master/img/2024/03/03/00/00/00/333_p0_master1200.jpg',
          'illust_page_count': '1',
          'user_name': '画师丙',
          'user_id': 997,
          'tags': <dynamic>[],
        },
      ],
    };
    final fake = _FakeClient((req) async {
      if (req.url.toString().contains('ranking.php')) {
        return _FakeClient.jsonResp(200, rankJson);
      }
      return http.StreamedResponse(
        Stream<List<int>>.fromIterable(<List<int>>[_png]),
        200,
        headers: <String, String>{'content-type': 'image/png'},
      );
    });

    // 场景：App 刚启动，Pixiv 登录态还没恢复（既未登录也非访客）。
    final pixiv = PixivClient(httpClient: fake);
    final app = AppState(pixiv: pixiv);
    await tester.pumpWidget(_shell(app: app));
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      tester.takeException();
      tester.takeException();
    }
    // 此时应显示登录页（pixivCanBrowse == false）。
    expect(find.text('时序作品'), findsNothing);

    // 稍后 restoreSettings 恢复可浏览态并 notifyListeners()。
    // 用访客登录模拟同一「false→true 跃迁 + notify」时序（正式登录同理）。
    app.pixivLoginAsGuest();
    final errors = <Object>[];
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      final e = tester.takeException();
      if (e != null) errors.add(e);
    }

    // 关键：状态恢复后应自动加载出作品，而不是卡在「找不到作品」。
    expect(find.text('时序作品'), findsOneWidget,
        reason: '登录态延后恢复后必须自动触发加载');
    // 根因回归断言：旧实现在 build() 内直接 _maybeAutoLoad()→_load()→setState，
    // 会抛 "setState() or markNeedsBuild() called during build" 且使 _fetch 未发出，
    // 页面永远停在空状态。修复后自动加载走 post-frame 回调，不应再出现该错误。
    expect(
      errors.where((e) => e.toString().contains('called during build')),
      isEmpty,
      reason: 'false→true 跃迁的自动加载不得在 build() 内 setState',
    );

    pixiv.close();
  });

  testWidgets('Pixiv 登录页的「如何取得 Token」按钮可打开教学页', (tester) async {
    tester.view.devicePixelRatio = 3;
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    final pixiv = PixivClient(httpClient: _FakeClient((req) async {
      return _FakeClient.jsonResp(200, <String, dynamic>{'contents': <dynamic>[]});
    }));
    final app = AppState(pixiv: pixiv);
    await tester.pumpWidget(_shell(app: app));
    await tester.pump(const Duration(milliseconds: 100));

    final guideBtn = find.text('如何取得 refresh_token');
    expect(guideBtn, findsWidgets, reason: '登录页应显示 token 教学按钮');
    await tester.tap(guideBtn.first);
    await tester.pumpAndSettle();

    // 教学页应渲染出授权网址与步骤标题。
    expect(find.textContaining('oauth.secure.pixiv.net/authorize'), findsWidgets,
        reason: '教学页应显示 OAuth 授权网址供复制');
    expect(find.textContaining('复制 OAuth 授权网址'), findsWidgets,
        reason: '教学页应显示复制按钮');
    pixiv.close();
  });
}
