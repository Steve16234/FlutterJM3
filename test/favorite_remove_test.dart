import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:prism_ui/prism_ui.dart' as prism;
import 'package:provider/provider.dart';

import 'package:flutterjm/core/gateway_client.dart';
import 'package:flutterjm/core/local_favorite_store.dart';
import 'package:flutterjm/data/models.dart';
import 'package:flutterjm/screens/favorites_screen.dart';
import 'package:flutterjm/state/app_state.dart';
import 'package:flutterjm/theme/prism_host.dart';

import 'support/fake_gateway.dart';

AlbumSummary _album(String id) => AlbumSummary(
  id: id,
  name: '作品$id',
  author: '作者',
  description: '',
  image: '',
  categoryTitle: '',
  categorySubTitle: '',
  updateAt: 0,
  addDate: '',
);

Widget _favoritesShell(AppState app) {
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
      home: const FavoritesScreen(),
    ),
  );
}

void main() {
  group('本地收藏的取消', () {
    late Directory dir;
    late AppState app;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('jm_favorite_test');
      app = AppState(
        client: GatewayClient(client: fakeGateway()),
        localFavorites: LocalFavoriteStore(directory: dir),
      );
    });

    tearDown(() async {
      app.dispose();
      await dir.delete(recursive: true);
    });

    test('removeLocalFavorite 移除作品并返回 true', () {
      app.toggleLocalFavorite(_album('1'));
      expect(app.isFavorite('1'), isTrue);

      expect(app.removeLocalFavorite('1'), isTrue);
      expect(app.isFavorite('1'), isFalse);
      expect(app.localFavorites, isEmpty);
    });

    test('removeLocalFavorite 对不存在的作品返回 false', () {
      expect(app.removeLocalFavorite('404'), isFalse);
      expect(app.localFavorites, isEmpty);
    });

    test('再点一次收藏按钮（toggle）也会取消收藏', () {
      expect(app.toggleLocalFavorite(_album('2')), isTrue);
      expect(app.toggleLocalFavorite(_album('2')), isFalse);
      expect(app.isFavorite('2'), isFalse);
    });

    testWidgets('收藏页长按作品可取消收藏', (tester) async {
      app.toggleLocalFavorite(_album('1'));
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(_favoritesShell(app));
      await tester.pumpAndSettle();

      expect(find.text('作品1'), findsWidgets);

      await tester.longPress(find.text('作品1').first);
      await tester.pumpAndSettle();
      expect(find.text('取消收藏'), findsOneWidget);

      await tester.tap(find.text('取消收藏'));
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(prism.TextButton, '取消收藏'));
      await tester.pumpAndSettle();

      expect(app.isFavorite('1'), isFalse);

      // 取消成功的 banner 有自己的定时器，推完再结束测试。
      await tester.pump(const Duration(seconds: 7));
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox());
    });
  });
}
