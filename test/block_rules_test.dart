import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show MaterialApp;
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';

import 'package:flutterjm/l10n/l10n.dart';
import 'package:flutterjm/screens/block_rules_screen.dart';
import 'package:flutterjm/state/app_state.dart';
import 'package:flutterjm/theme/prism_host.dart';

Widget _shell({required AppState app}) {
  return ChangeNotifierProvider<AppState>.value(
    value: app,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      locale: const Locale('zh', 'CN'),
      localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
        JmUiLocalizations.delegate,
        JmLocalizations.delegate,
      ],
      builder: (context, navigator) => PrismHost(
        brightness: Brightness.light,
        child: navigator ?? const SizedBox.shrink(),
      ),
      home: const BlockRulesScreen(),
    ),
  );
}

void _phoneSurface(WidgetTester tester) {
  tester.view.devicePixelRatio = 3;
  tester.view.physicalSize = const Size(390 * 3, 844 * 3);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
}

void main() {
  testWidgets('输入屏蔽标签并确认后不崩溃', (tester) async {
    _phoneSurface(tester);
    final app = AppState();
    await tester.pumpWidget(_shell(app: app));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Add tag'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'test-tag');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();

    expect(app.blockedTags, contains('test-tag'));
    expect(tester.takeException(), isNull);
  });
}
