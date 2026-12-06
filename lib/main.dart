import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';
// PrismApp 与 MaterialApp 是两套应用根；prism 自带 ThemeMode / ThemeData，
// 用前缀导入避免和我们的领域枚举 JmThemeMode 混淆。
import 'package:prism_ui/prism_ui.dart' as prism;

import 'core/language.dart';
import 'core/page_cache.dart';
import 'core/theme_mode.dart';
import 'core/window_platform.dart';
import 'l10n/l10n.dart';
import 'screens/start_screen.dart';
import 'state/app_state.dart';
import 'theme/prism_host.dart';
import 'theme/prism_theme.dart';
import 'ui/desktop_shortcuts.dart';
import 'ui/glass_prewarm.dart';
import 'ui/window_title_bar.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // 预热磁盘缓存目录，省掉第一次进阅读器时的初始化开销。
  unawaited(PageCache.instance.warmUp());
  runApp(const FlutterJMApp());
}

class FlutterJMApp extends StatelessWidget {
  const FlutterJMApp({super.key});

  /// 桌面端快捷键（Esc / Alt+← / 鼠标侧键）要靠它找到当前 Navigator 栈，
  /// 因为这些快捷键挂在 Navigator **外面**（见 DesktopNavigationShortcuts）。
  static final GlobalKey<NavigatorState> _navigatorKey =
      GlobalKey<NavigatorState>();

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<AppState>(
      create: (_) {
        final app = AppState();
        // 读回主题 / 搜索历史等已保存的设置。
        unawaited(app.restoreSettings());
        return app;
      },
      // 只监听影响应用根的三项（主题 + 玻璃 + 语言）：线路测速、搜索历史等
      // 状态变更不该重建整个应用。
      child: Selector<AppState, ({JmThemeMode theme, bool glass, JmLanguage language})>(
        selector: (_, app) =>
            (theme: app.themeMode, glass: app.liquidGlass, language: app.language),
        builder: (context, settings, _) {
          final themeMode = settings.theme;
          return prism.PrismApp(
            title: 'JM',
            debugShowCheckedModeBanner: false,
            navigatorKey: _navigatorKey,
            theme: PrismTheme.light(),
            darkTheme: PrismTheme.dark(),
            // 领域枚举 → prism 的 ThemeMode，只在这里映射一次。
            themeMode: switch (themeMode) {
              JmThemeMode.system => prism.ThemeMode.system,
              JmThemeMode.light => prism.ThemeMode.light,
              JmThemeMode.dark => prism.ThemeMode.dark,
            },
            // 界面语言：null = 跟随系统。四种语言之外由 delegate 回落简体中文。
            locale: settings.language.locale,
            supportedLocales: const <Locale>[
              Locale('zh', 'CN'),
              Locale('zh', 'TW'),
              Locale('zh', 'HK'),
              Locale('en'),
              Locale('ja'),
            ],
            // prism 的组件（sheet / dialog / 右键菜单 / 返回按钮）要从这里取文案；
            // JmLocalizations 是应用自己的文案表。
            localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
              JmUiLocalizations.delegate,
              JmLocalizations.delegate,
            ],
            // 液态玻璃（FlClash 的 Liquid Glass）：dock、bar 按钮、搜索框、
            // 弹窗菜单与 alert 都会用 shader 折射背后的内容。
            //
            // 由设置页的「低性能模式」控制档位，语义与 kei 分支的「玻璃品质·省电」一致：
            // * 关闭（默认）：ultra 档，完整色散 + 磨砂 + 折射，效果华丽但更耗电；
            // * 开启：standard 档，关掉色散与局部磨砂（haze），每帧少一轮
            //   snapshot，更流畅、不易发热，但保留了液态玻璃本身。
            // 只有真正不支持 shader 的设备仍需另行彻底关闭玻璃。
            liquidGlass: settings.glass
                ? prism.LiquidGlassQuality.ultra
                : prism.LiquidGlassQuality.standard,
            // PrismApp 自带 Theme / MeasureScope / BannerHost，只缺 ViewScope。
            //
            // JmViewScope 必须放在 builder 里包住整个 Navigator，**不能**放在
            // home 里：home 只是 Navigator 的第一个路由，被 pushReplacement /
            // push 出来的新页（例如起始页 → RootShell）是 Navigator 的兄弟路由，
            // 不在 home 的子树下，会报 `No ViewScope found above RootShell`。
            // Windows：无边框 + 自绘标题栏，内容从标题栏下方铺满窗口；
            // 其它平台原样返回 navigator（系统标题栏保持不变）。
            builder: (context, navigator) => WindowTitleBar(
              child: JmViewScope(
                windowControls: WindowPlatform.enabled
                    ? const Size(138, 0)
                    : Size.zero,
                child: DesktopNavigationShortcuts(
                  navigatorKey: _navigatorKey,
                  child: Stack(
                    children: <Widget>[
                      navigator ?? const SizedBox.shrink(),
                      // 启动时预热玻璃 shader：否则第一次绘制玻璃（进主界面）
                      // 会在 UI 线程上卡 2 秒以上。只在 Windows 上做，避免改变
                      // Android 的冷启动时序。
                      JmGlassPrewarm(
                        enabled: settings.glass && WindowPlatform.enabled,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            home: const StartScreen(),
          );
        },
      ),
    );
  }
}
