import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:prism_ui/prism_ui.dart' as prism;
import 'package:provider/provider.dart';

import 'package:flutterjm/core/content_block.dart';
import 'package:flutterjm/core/gateway_client.dart';
import 'package:flutterjm/screens/album_detail_screen.dart';
import 'package:flutterjm/state/app_state.dart';
import 'package:flutterjm/theme/prism_host.dart';
import 'package:flutterjm/widgets/album_open_transition.dart';

import 'support/fake_gateway.dart';

Widget _wrap(AppState app, Widget child) {
  return ChangeNotifierProvider<AppState>.value(
    value: app,
    child: MaterialApp(
      localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
        JmUiLocalizations.delegate,
      ],
      builder: (context, inner) => PrismHost(
        brightness: Brightness.light,
        child: inner ?? const SizedBox.shrink(),
      ),
      home: Scaffold(body: Center(child: child)),
    ),
  );
}

AppState _blockedApp() => AppState(
      client: GatewayClient(
        client: fakeGateway(
          responses: <String, dynamic>{
            'album': <String, dynamic>{
              'id': '1488098',
              'name': 'NTR测试作品',
              'total_photos': 2,
              'tags': <String>['NTR', '其他'],
            },
          },
        ),
      ),
    );

void main() {
  tearDown(() {
    ContentBlockRules.instance.replace(
      tags: const <String>[],
      authors: const <String>[],
    );
  });

  testWidgets('JM 号直达命中屏蔽标签：先弹窗，取消则不打开作品页', (tester) async {
    final app = _blockedApp();
    app.addBlockedTag('NTR');
    final originKey = GlobalKey();

    await tester.pumpWidget(
      _wrap(
        app,
        Builder(
          builder: (context) => SizedBox(
            key: originKey,
            width: 120,
            height: 40,
            child: prism.FilledButton(
              onPressed: () => openAlbumPreviewFromCenter(
                context,
                albumId: '1488098',
                originKey: originKey,
              ),
              child: const Text('直达'),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.text('直达'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 800));
    await tester.pump();

    expect(find.text('这部作品命中了屏蔽规则'), findsOneWidget);
    expect(find.textContaining('NTR'), findsWidgets);

    await tester.tap(find.text('取消'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 800));

    expect(find.byType(AlbumDetailScreen), findsNothing);

    await tester.pumpWidget(const SizedBox());
    app.dispose();
  });

  testWidgets('JM 号直达命中屏蔽标签：确认后展示作品内容', (tester) async {
    final app = _blockedApp();
    app.addBlockedTag('NTR');
    final originKey = GlobalKey();

    await tester.pumpWidget(
      _wrap(
        app,
        Builder(
          builder: (context) => SizedBox(
            key: originKey,
            width: 120,
            height: 40,
            child: prism.FilledButton(
              onPressed: () => openAlbumPreviewFromCenter(
                context,
                albumId: '1488098',
                originKey: originKey,
              ),
              child: const Text('直达'),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.text('直达'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 800));
    await tester.pump();

    expect(find.text('这部作品命中了屏蔽规则'), findsOneWidget);

    await tester.tap(find.text('仍然查看'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('这部作品命中了屏蔽规则'), findsNothing);
    expect(find.text('NTR测试作品'), findsOneWidget);
    expect(find.text('作品已屏蔽'), findsNothing);

    await tester.pumpWidget(const SizedBox());
    app.dispose();
  });
}
