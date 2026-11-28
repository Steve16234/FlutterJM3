import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';
// PrismApp 与 MaterialApp 是两套应用根；prism 自带 ThemeMode / ThemeData，
// 用前缀导入避免和我们的领域枚举 JmThemeMode 混淆。
import 'package:prism_ui/prism_ui.dart' as prism;

import 'core/glass_tuning.dart';
import 'core/language.dart';
import 'core/page_cache.dart';
import 'core/settings_store.dart';
import 'core/theme_mode.dart';
import 'l10n/l10n.dart';
import 'screens/start_screen.dart';
import 'state/app_state.dart';
import 'theme/prism_host.dart';
import 'theme/prism_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // 预热磁盘缓存目录，省掉第一次进阅读器时的初始化开销。
  unawaited(PageCache.instance.warmUp());
  runApp(const FlutterJMApp());
}

class FlutterJMApp extends StatelessWidget {
  const FlutterJMApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<AppState>(
      create: (_) {
        final app = AppState();
        // 读回主题 / 搜索历史等已保存的设置。
        unawaited(app.restoreSettings());
        return app;
      },
      // 只监听影响应用根的几项（主题 + 玻璃开关 + 品质 + DPR 上限 + 语言）：
      // 线路测速、搜索历史等状态变更不该重建整个应用。
      child: Selector<AppState, ({JmThemeMode theme, bool glass, GlassQuality quality, CaptureDprCap dprCap, JmLanguage language, GlassTuning tuning})>(
        selector: (_, app) => (
          theme: app.themeMode,
          glass: app.liquidGlass,
          quality: app.glassQuality,
          dprCap: app.captureDprCap,
          language: app.language,
          tuning: app.glassTuning,
        ),
        builder: (context, settings, _) {
          final themeMode = settings.theme;
          // core 的 GlassTuning → prism 的 LiquidGlassTuning（只映射一次）。
          final gt = settings.tuning;
          final prism.LiquidGlassTuning? glassTuning = gt.isEmpty
              ? null
              : prism.LiquidGlassTuning(
                  blur: gt.blur,
                  hazeBlur: gt.hazeBlur,
                  refraction: gt.refraction,
                  bevel: gt.bevel,
                  saturation: gt.saturation,
                  brightness: gt.brightness,
                  dispersion: gt.dispersion,
                );
          // 液态玻璃品质：完全按用户在设置页选的档位渲染。
          final prism.LiquidGlassQuality? glassQuality = !settings.glass
              ? null
              : switch (settings.quality) {
                      GlassQuality.ultra => prism.LiquidGlassQuality.ultra,
                      GlassQuality.standard => prism.LiquidGlassQuality.standard,
                      GlassQuality.extreme => prism.LiquidGlassQuality.extreme,
                      GlassQuality.supreme => prism.LiquidGlassQuality.supreme,
                      GlassQuality.ultimate => prism.LiquidGlassQuality.ultimate,
                    };
          return prism.PrismApp(
            title: 'JM3-Plus',
            debugShowCheckedModeBanner: false,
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
            // 由设置页的两个开关控制：
            // * 「低性能模式」打开 → glass=false → 整体退回普通填充方案；
            // * 否则按「玻璃品质」档渲染，默认 standard（省电，关掉色散与
            //   局部磨砂，每帧少一轮 snapshot），ultra 才是完整效果；
            liquidGlass: glassQuality,
            // 无损提速：限制背景捕获 DPR（3x→2x），ultra 的全部 shader 效果
            // 仍完整运行，只是捕获 atlas 更小、纹理带宽更低。off 则不限制。
            maxCaptureDpr: settings.glass ? settings.dprCap.value : null,
            // 用户自定义玻璃参数（已在 core 与 prism 两层 clamp 防炸）。
            glassTuning: settings.glass ? glassTuning : null,
            // PrismApp 自带 Theme / MeasureScope / BannerHost，只缺 ViewScope。
            //
            // JmViewScope 必须放在 builder 里包住整个 Navigator，**不能**放在
            // home 里：home 只是 Navigator 的第一个路由，被 pushReplacement /
            // push 出来的新页（例如起始页 → RootShell）是 Navigator 的兄弟路由，
            // 不在 home 的子树下，会报 `No ViewScope found above RootShell`。
            builder: (context, navigator) => JmViewScope(
                  child: navigator ?? const SizedBox.shrink(),
                ),
            home: const StartScreen(),
          );
        },
      ),
    );
  }
}
