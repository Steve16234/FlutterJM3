import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';

import '../core/download_service.dart';
import '../core/language.dart';
import '../core/page_cache.dart';
import '../core/theme_mode.dart';
import '../l10n/l10n.dart';
import '../l10n/jm_strings.dart';
import '../state/app_state.dart';
import '../ui/icons/icons.dart';
import '../ui/page.dart';
import '../ui/rows.dart';
import '../ui/section.dart';

/// 设置页：主题、语言、线路切换、缓存管理、关于信息。
///
/// 表现层按 prism_ui（FlClash）的规范重写：`JmPage` 骨架 + `SectionHeader` /
/// `SectionCard` 的 inset grouped 分组 + `SettingRow` / `ValueRow` 行，
/// 主题三选一用 `SegmentedControl`（连体模式切换才允许实心 primary 填充）。
///
/// **数据流一点没动**（见 `docs/jm_ui_inventory.md` §2.5）：
/// * 进页面就 `PageCache.instance.usage()`，不等转场结束；
/// * 清理必须**同时**清 `PageCache` 与 `app.chapters`（只清一个会让阅读器拿到
///   旧章节列表但图片全丢）；
/// * 切主题立即经 `AppState.setThemeMode` 持久化；换线路走 `AppState.switchHost`。
/// 提示从 `SnackBar` 换成了 prism 的 `BannerHost`，文案不变。
///
/// 界面文案全部走 `context.l10n`（简中 / 繁中 / English / 日本語）。
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  /// 版本号：与 `pubspec.yaml` 的 `version:` 逐字一致。
  ///
  /// 项目没有 `package_info_plus` 依赖（加依赖超出本页范围），所以这里只能
  /// 写常量；改版本号时两处一起改。见交付说明「需要补进套件」。
  static const String _appVersion = '1.0.0+1';

  CacheUsage? _usage;
  bool _busy = false;
  bool _showInGallery = false;

  @override
  void initState() {
    super.initState();
    _refreshUsage();
    _loadDownloadSettings();
  }

  Future<void> _loadDownloadSettings() async {
    final show = await DownloadService.instance.showInGallery;
    if (mounted) setState(() => _showInGallery = show);
  }

  Future<void> _setShowInGallery(bool value) async {
    final strings = context.l10n;
    setState(() => _showInGallery = value);
    await DownloadService.instance.setShowInGallery(value);
    if (mounted) {
      BannerHost.maybeOf(context)?.show(
        value ? strings.galleryOn : strings.galleryOff,
        level: BannerLevel.success,
      );
    }
  }

  /// 重新统计缓存占用（行点击与清理后各走一次，和旧实现一致）。
  Future<void> _refreshUsage() async {
    final usage = await PageCache.instance.usage();
    if (!mounted) return;
    setState(() => _usage = usage);
  }

  Future<void> _clearCache() async {
    if (_busy) return;
    final strings = context.l10n;
    // 提示条宿主在 await 之后可能已经拿不到了（路由/页面可能已销毁），先握住。
    final banners = BannerHost.maybeOf(context);
    final confirmed = await showFloatingDialog<bool>(
      context: context,
      child: AlertDialog(
        title: strings.settingsClearCache,
        // 最后一个动作是默认动作（primary 填充），第一个是取消。
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(strings.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(strings.clear),
          ),
        ],
        child: Text(strings.settingsClearCacheBody),
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _busy = true);
    final app = context.read<AppState>();

    await PageCache.instance.clear();
    app.chapters.clear();
    await _refreshUsage();

    if (!mounted) return;
    setState(() => _busy = false);
    banners?.show(strings.settingsCacheCleared, level: BannerLevel.success);
  }

  /// 换线路：先切网关，再提示（顺序与旧实现一致）。
  Future<void> _switchHost(String host) async {
    final app = context.read<AppState>();
    final banners = BannerHost.maybeOf(context);
    await app.switchHost(host);
    if (!mounted) return;
    banners?.show(context.l10n.switchedHost(host));
  }

  /// 语言选择：浮层对话框里列一遍，选完立刻生效（整棵树会按新 locale 重建）。
  Future<void> _pickLanguage() async {
    final app = context.read<AppState>();
    final strings = context.l10n;
    final choice = await showFloatingDialog<JmLanguage>(
      context: context,
      child: AlertDialog(
        title: strings.settingsLanguage,
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(strings.cancel),
          ),
        ],
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            for (final language in JmLanguage.values)
              _LanguageRow(
                label: language.followsSystem
                    ? strings.followSystem
                    : language.nativeName,
                selected: language == app.language,
                onPressed: () => Navigator.of(context).pop(language),
              ),
          ],
        ),
      ),
    );
    if (choice != null) app.setLanguage(choice);
  }

  /// 缓存占用的副标题：统计中 / 暂无缓存 / 「磁盘 · 内存」。
  String _usageSubtitle(JmStrings strings) {
    final usage = _usage;
    if (usage == null) return strings.cacheCounting;
    if (usage.totalBytes == 0) return strings.cacheEmpty;
    return strings.cacheStats(
      _formatBytes(usage.diskBytes),
      _formatBytes(usage.memoryBytes),
    );
  }

  /// 当前线路：去掉协议与结尾斜杠（旧页面的显示口径）。
  String _lineLabel(JmStrings strings, String? baseUrl) {
    if (baseUrl == null) return strings.settingsNotConnected;
    return baseUrl.replaceAll('https://', '').replaceAll('/', '');
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final strings = context.l10n;
    final hosts = app.client.hosts;
    final baseUrl = app.baseUrl;

    return JmPage(
      title: strings.tabSettings,
      // 一级页面（底部导航的第四个页签），没有上级页面可返回。
      showBack: false,
      body: ListView(
        // 顶部留白交给 JmPage；底部让开浮动 dock（不写死数字）。
        padding: EdgeInsets.fromLTRB(
          16,
          context.appBarInset + 4,
          16,
          24 + context.bottomInset,
        ),
        children: <Widget>[
          SectionHeader(title: strings.settingsAppearance),
          SectionCard(
            // 主题滑块自己就是一枚玻璃胶囊，行间发丝线横穿过去太杂。
            dividers: false,
            children: <Widget>[
              SettingRow(
                glyph: AppGlyphs.palette,
                title: strings.settingsTheme,
                subtitle: switch (app.themeMode) {
                  JmThemeMode.system => strings.followSystem,
                  JmThemeMode.light => strings.themeLight,
                  JmThemeMode.dark => strings.themeDark,
                },
              ),
              // 模式切换：连体选择组，选中项实心 primary（规范允许的唯一实心填充场景）。
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: SegmentedControl<JmThemeMode>(
                  onGlass: true,
                  segments: <(JmThemeMode, String)>[
                    for (final mode in JmThemeMode.values)
                      (
                        mode,
                        switch (mode) {
                          JmThemeMode.system => strings.followSystem,
                          JmThemeMode.light => strings.themeLight,
                          JmThemeMode.dark => strings.themeDark,
                        },
                      ),
                  ],
                  value: app.themeMode,
                  onChanged: app.setThemeMode,
                ),
              ),
              SettingRow(
                glyph: AppGlyphs.language,
                title: strings.settingsLanguage,
                subtitle: app.language.followsSystem
                    ? strings.followSystem
                    : app.language.nativeName,
                onPressed: _pickLanguage,
              ),
              SettingRow(
                glyph: AppGlyphs.liquidGlass,
                title: strings.settingsLowPerf,
                subtitle: strings.settingsLowPerfSubtitle,
                trailing: Switch(
                  // 语义反转：开关是「低性能模式」，打开=关闭玻璃。
                  value: !app.liquidGlass,
                  semanticLabel: strings.settingsLowPerf,
                  onChanged: (value) {
                    // 低性能模式开 → 关玻璃；关 → 开玻璃。
                    app.setLiquidGlass(!value);
                    if (value) {
                      BannerHost.maybeOf(context)?.show(
                        strings.lowPerfOn,
                        level: BannerLevel.info,
                      );
                    }
                  },
                ),
              ),
            ],
          ),

          SectionHeader(title: strings.settingsLines),
          SectionCard(
            // 芯片组同理：线上贴着 chips，看着像多出来一条横杠。
            dividers: false,
            children: <Widget>[
              SettingRow(
                glyph: AppGlyphs.dns,
                title: strings.settingsCurrentLine,
                subtitle: _lineLabel(strings, baseUrl),
              ),
              if (hosts.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: <Widget>[
                      for (final host in hosts)
                        Chip(
                          label: host,
                          // 一排紧凑 choice chip：选中项实心 primary，只允许一个。
                          selected: baseUrl != null && baseUrl.contains(host),
                          onPressed: () => _switchHost(host),
                        ),
                    ],
                  ),
                ),
            ],
          ),

          SectionHeader(title: strings.settingsDownload),
          SectionCard(
            children: <Widget>[
              SettingRow(
                glyph: AppGlyphs.photos,
                title: strings.settingsShowInGallery,
                subtitle: strings.settingsShowInGallerySubtitle,
                trailing: Switch(
                  value: _showInGallery,
                  semanticLabel: strings.settingsShowInGallery,
                  onChanged: _setShowInGallery,
                ),
              ),
            ],
          ),

          SectionHeader(title: strings.settingsCache),
          SectionCard(
            children: <Widget>[
              SettingRow(
                glyph: AppGlyphs.broom,
                title: strings.settingsPageCache,
                subtitle: _usageSubtitle(strings),
                // 点行刷新统计（旧行为）；清理入口在行尾。
                onPressed: _busy ? null : _refreshUsage,
                trailing: _busy
                    ? const ActivityIndicator(size: 20)
                    : TextButton(
                        onPressed: _clearCache,
                        child: Text(strings.clear),
                      ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
            child: Text(
              strings.settingsCacheNote,
              // 说明文字：footnote + 次要色，字号/颜色都来自令牌。
              style: context.listCaptionStyle,
            ),
          ),

          SectionHeader(title: strings.settingsAbout),
          SectionCard(
            children: <Widget>[
              ValueRow(title: strings.settingsVersion, value: _appVersion),
              SettingRow(
                glyph: AppGlyphs.link,
                title: strings.settingsImageCdn,
                subtitle: app.imgHost,
              ),
              SettingRow(
                glyph: AppGlyphs.memory,
                title: strings.settingsRenderEngine,
                subtitle: strings.settingsRenderEngineValue,
              ),
              SettingRow(
                glyph: AppGlyphs.warning,
                title: strings.settingsDisclaimerTitle,
                subtitle: strings.settingsDisclaimerBody,
              ),
            ],
          ),
        ],
      ),
    );
  }

}

/// 语言选择里的一行：左边语言名，选中时右边打勾。
class _LanguageRow extends StatelessWidget {
  const _LanguageRow({
    required this.label,
    required this.selected,
    required this.onPressed,
  });

  final String label;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return GestureDetector(
      onTap: onPressed,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyle.subheadline.of(context).copyWith(
                      color: scheme.onSurface,
                    ),
              ),
            ),
            if (selected)
              GlyphIcon(AppGlyphs.check, size: 18, color: scheme.primary),
          ],
        ),
      ),
    );
  }
}

String _formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  const units = <String>['KB', 'MB', 'GB'];
  var value = bytes / 1024;
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  return '${value.toStringAsFixed(value >= 10 ? 0 : 1)} ${units[unit]}';
}
