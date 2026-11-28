import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';

import '../core/download_service.dart';
import '../core/glass_tuning.dart';
import '../core/language.dart';
import '../core/page_cache.dart';
import '../core/pixiv_download_service.dart';
import '../core/pixiv_models.dart';
import '../core/search_options.dart';
import '../core/settings_store.dart';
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

  /// 通用「整数输入」对话框：clamp 由调用方给，非法输入回落 [fallback]。
  Future<int?> _pickInt({
    required String title,
    required String hint,
    required int value,
    required int min,
    required int max,
  }) async {
    final controller = TextEditingController(text: '$value');
    final result = await showFloatingDialog<int>(
      context: context,
      child: AlertDialog(
        title: title,
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(context.l10n.cancel),
          ),
          FilledButton(
            onPressed: () {
              final parsed = int.tryParse(controller.text.trim());
              Navigator.of(context).pop(
                parsed == null
                    ? value.clamp(min, max)
                    : parsed.clamp(min, max),
              );
            },
            child: Text(context.l10n.confirm),
          ),
        ],
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(hint, style: context.listCaptionStyle),
            const SizedBox(height: 10),
            TextField(
              controller: controller,
              autofocus: true,
              keyboardType: TextInputType.number,
              inputFormatters: <TextInputFormatter>[
                FilteringTextInputFormatter.allow(RegExp(r'-?\d+')),
              ],
              decoration: InputDecoration(
                hintText: '$min – $max',
              ),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
    return result;
  }

  /// 编辑一个扩展整数参数：弹对话框 → 校验 clamp → 经 setter 落盘。
  Future<void> _editInt({
    required String title,
    required int min,
    required int max,
    required int current,
    required ValueChanged<int> setter,
  }) async {
    final got = await _pickInt(
      title: title,
      hint: '$min – $max',
      value: current,
      min: min,
      max: max,
    );
    if (got != null) setter(got);
  }

  /// 切换玻璃画质。切到「极致」/「超级」/「终极」档前先二次确认（超级耗电 / 发热 / 卡顿）。
  Future<void> _changeGlassQuality(GlassQuality quality) async {
    final app = context.read<AppState>();
    const heavy = <GlassQuality>{GlassQuality.extreme, GlassQuality.supreme, GlassQuality.ultimate};
    if (heavy.contains(quality) && app.glassQuality != quality) {
      final s = context.l10n;
      final title = switch (quality) {
        GlassQuality.ultimate => s.glassQualityUltimateConfirmTitle,
        GlassQuality.supreme => s.glassQualitySupremeConfirmTitle,
        _ => s.glassQualityExtremeConfirmTitle,
      };
      final body = switch (quality) {
        GlassQuality.ultimate => s.glassQualityUltimateConfirmBody,
        GlassQuality.supreme => s.glassQualitySupremeConfirmBody,
        _ => s.glassQualityExtremeConfirmBody,
      };
      final ok = await showFloatingDialog<bool>(
        context: context,
        child: AlertDialog(
          title: title,
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(s.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(s.confirm),
            ),
          ],
          child: Text(body),
        ),
      );
      if (ok != true || !mounted) return;
    }
    if (!mounted) return;
    app.setGlassQuality(quality);
    if (mounted) {
      final s = context.l10n;
      BannerHost.maybeOf(context)?.show(
        switch (quality) {
          GlassQuality.standard => s.glassQualityStandardHint,
          GlassQuality.ultra => s.glassQualityUltraWarn,
          GlassQuality.extreme => s.glassQualityExtremeWarn,
          GlassQuality.supreme => s.glassQualitySupremeWarn,
          GlassQuality.ultimate => s.glassQualityUltimateWarn,
        },
        level: quality == GlassQuality.standard
            ? BannerLevel.success
            : BannerLevel.warning,
      );
    }
  }

  /// 玻璃自定义参数 dialog：7 个字段一次编辑，输入统一走 GlassTuning.parse
  /// 的 clamp + NaN/Infinity 守卫，从源头杜绝 Shader 参数炸裂。
  Future<void> _pickGlassTuning() async {
    final app = context.read<AppState>();
    final cur = app.glassTuning;
    final strings = context.l10n;
    final fields = <(String, String, String?)>[
      ('blur', strings.t('tuneBlur'), cur.blur?.toString()),
      ('hazeBlur', strings.t('tuneHazeBlur'), cur.hazeBlur?.toString()),
      ('refraction', strings.t('tuneRefraction'), cur.refraction?.toString()),
      ('bevel', strings.t('tuneBevel'), cur.bevel?.toString()),
      ('saturation', strings.t('tuneSaturation'), cur.saturation?.toString()),
      ('brightness', strings.t('tuneBrightness'), cur.brightness?.toString()),
      ('dispersion', strings.t('tuneDispersion'), cur.dispersion?.toString()),
    ];
    final controllers = <String, TextEditingController>{
      for (final f in fields) f.$1: TextEditingController(text: f.$3 ?? ''),
    };
    final result = await showFloatingDialog<GlassTuning>(
      context: context,
      child: AlertDialog(
        title: strings.settingsGlassTuning,
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(strings.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(GlassTuning.parse(
                  blur: controllers['blur']?.text,
                  hazeBlur: controllers['hazeBlur']?.text,
                  refraction: controllers['refraction']?.text,
                  bevel: controllers['bevel']?.text,
                  saturation: controllers['saturation']?.text,
                  brightness: controllers['brightness']?.text,
                  dispersion: controllers['dispersion']?.text,
                )),
            child: Text(strings.confirm),
          ),
        ],
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              for (final f in fields)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: TextField(
                    controller: controllers[f.$1],
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                      signed: true,
                    ),
                    inputFormatters: <TextInputFormatter>[
                      FilteringTextInputFormatter.allow(
                        RegExp(r'-?\d*\.?\d*'),
                      ),
                    ],
                    decoration: InputDecoration(
                      hintText: '${f.$2} · ${GlassTuning.rangeOf(f.$1)}',
                    ),
                  ),
                ),
              Text(
                strings.settingsGlassTuningHint,
                style: context.listCaptionStyle,
              ),
            ],
          ),
        ),
      ),
    );
    controllers.forEach((_, c) => c.dispose());
    if (result != null && mounted) {
      app.setGlassTuning(result);
      BannerHost.maybeOf(context)?.show(
        strings.t('tuneSaved'),
        level: BannerLevel.success,
      );
    }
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
              // 玻璃品质：仅玻璃开启时有意义。省电档关掉色散与局部磨砂，
              // 每帧少一轮 snapshot，明显更省电、不易发热。
              if (app.liquidGlass) ...<Widget>[
                SettingRow(
                  glyph: AppGlyphs.sparkle,
                  title: strings.settingsGlassQuality,
                  subtitle: switch (app.glassQuality) {
                    GlassQuality.standard => strings.glassQualityStandardHint,
                    GlassQuality.ultra => strings.glassQualityUltraHint,
                    GlassQuality.extreme => strings.glassQualityExtremeHint,
                    GlassQuality.supreme => strings.glassQualitySupremeHint,
                    GlassQuality.ultimate => strings.glassQualityUltimateHint,
                  },
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: SegmentedControl<GlassQuality>(
                    onGlass: true,
                    segments: <(GlassQuality, String)>[
                      (
                        GlassQuality.standard,
                        strings.glassQualityStandard,
                      ),
                      (
                        GlassQuality.ultra,
                        strings.glassQualityUltra,
                      ),
                      (
                        GlassQuality.extreme,
                        strings.glassQualityExtreme,
                      ),
                      (
                        GlassQuality.supreme,
                        strings.glassQualitySupreme,
                      ),
                      (
                        GlassQuality.ultimate,
                        strings.glassQualityUltimate,
                      ),
                    ],
                    value: app.glassQuality,
                    onChanged: _changeGlassQuality,
                  ),
                ),
                SettingRow(
                  glyph: AppGlyphs.speed,
                  title: strings.settingsCaptureDpr,
                  subtitle: strings.settingsCaptureDprHint,
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: SegmentedControl<CaptureDprCap>(
                    onGlass: true,
                    segments: <(CaptureDprCap, String)>[
                      (
                        CaptureDprCap.d15,
                        strings.captureDpr15,
                      ),
                      (
                        CaptureDprCap.d2,
                        strings.captureDpr2,
                      ),
                      (
                        CaptureDprCap.d25,
                        strings.captureDpr25,
                      ),
                      (
                        CaptureDprCap.off,
                        strings.captureDprOff,
                      ),
                    ],
                    value: app.captureDprCap,
                    onChanged: app.setCaptureDprCap,
                  ),
                ),
                // 玻璃参数微调：文本输入 + clamp/NaN 防炸，留空=沿用默认。
                SettingRow(
                  glyph: AppGlyphs.sparkle,
                  title: strings.settingsGlassTuning,
                  subtitle: app.glassTuning.isEmpty
                      ? strings.followSystem
                      : strings.t('tuneCustom'),
                  onPressed: _pickGlassTuning,
                ),
              ],
            ],
          ),

          // GIF 自动播放 + 一堆扩展参数。
          SectionHeader(title: strings.settingsExtended),
          SectionCard(
            children: <Widget>[
              SettingRow(
                glyph: AppGlyphs.play,
                title: strings.settingsGifAutoPlay,
                subtitle: strings.settingsGifAutoPlayHint,
                trailing: Switch(
                  value: app.gifAutoPlay,
                  semanticLabel: strings.settingsGifAutoPlay,
                  onChanged: app.setGifAutoPlay,
                ),
              ),
              _IntRow(
                glyph: AppGlyphs.layers,
                title: strings.extReaderPrefetch,
                value: '$app.readerPrefetch',
                onPressed: () => _editInt(
                  title: strings.extReaderPrefetch,
                  min: 0,
                  max: 8,
                  current: app.readerPrefetch,
                  setter: app.setReaderPrefetch,
                ),
              ),
              _IntRow(
                glyph: AppGlyphs.download,
                title: strings.extDownloadConcurrency,
                value: '$app.downloadConcurrency',
                onPressed: () => _editInt(
                  title: strings.extDownloadConcurrency,
                  min: 1,
                  max: 16,
                  current: app.downloadConcurrency,
                  setter: app.setDownloadConcurrency,
                ),
              ),
              _IntRow(
                glyph: AppGlyphs.grid,
                title: strings.extCardDensity,
                value: '$app.cardDensity',
                onPressed: () => _editInt(
                  title: strings.extCardDensity,
                  min: 0,
                  max: 2,
                  current: app.cardDensity,
                  setter: app.setCardDensity,
                ),
              ),
              _IntRow(
                glyph: AppGlyphs.sparkle,
                title: strings.extAnimationScale,
                value: '${(app.animationScale * 100).round()}%',
                onPressed: () => _editInt(
                  title: strings.extAnimationScale,
                  min: 25,
                  max: 200,
                  current: (app.animationScale * 100).round(),
                  setter: (v) => app.setAnimationScale(v / 100),
                ),
              ),
              _IntRow(
                glyph: AppGlyphs.memory,
                title: strings.extPageCacheLimit,
                value: '${app.pageCacheLimitMb}MB',
                onPressed: () => _editInt(
                  title: strings.extPageCacheLimit,
                  min: 16,
                  max: 512,
                  current: app.pageCacheLimitMb,
                  setter: app.setPageCacheLimitMb,
                ),
              ),
            ],
          ),

          SectionHeader(title: strings.settingsSearch),
          SectionCard(
            dividers: false,
            children: <Widget>[
              // 默认排序
              _SearchChoiceRow<SearchOrder>(
                glyph: AppGlyphs.sort,
                title: strings.settingsSearchOrder,
                values: SearchOrder.values,
                selected: app.searchOrder,
                labelOf: (v) => strings.t(v.labelKey),
                onChanged: app.setSearchOrder,
              ),
              // 默认时间范围
              _SearchChoiceRow<SearchTime>(
                glyph: AppGlyphs.clock,
                title: strings.settingsSearchTime,
                values: SearchTime.values,
                selected: app.searchTime,
                labelOf: (v) => strings.t(v.labelKey),
                onChanged: app.setSearchTime,
              ),
              // 默认搜索范围
              _SearchChoiceRow<SearchScope>(
                glyph: AppGlyphs.filter,
                title: strings.settingsSearchScope,
                values: SearchScope.values,
                selected: app.searchScope,
                labelOf: (v) => strings.t(v.labelKey),
                onChanged: app.setSearchScope,
              ),
              // 搜索历史条数
              SettingRow(
                glyph: AppGlyphs.search,
                title: strings.settingsHistoryLimit,
                subtitle: strings.historyLimitValue(app.searchHistoryLimit),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: SegmentedControl<int>(
                  onGlass: true,
                  segments: <(int, String)>[
                    (5, '5'),
                    (12, '12'),
                    (20, '20'),
                    (50, '50'),
                  ],
                  value: app.searchHistoryLimit,
                  onChanged: app.setSearchHistoryLimit,
                ),
              ),
              SettingRow(
                glyph: AppGlyphs.search,
                title: strings.settingsAutoComplete,
                subtitle: strings.settingsAutoCompleteSubtitle,
                trailing: Switch(
                  value: app.autoCompleteQuery,
                  semanticLabel: strings.settingsAutoComplete,
                  onChanged: app.setAutoCompleteQuery,
                ),
              ),
              SettingRow(
                glyph: AppGlyphs.link,
                title: strings.settingsDirectWhenId,
                subtitle: strings.settingsDirectWhenIdSubtitle,
                trailing: Switch(
                  value: app.searchDirectWhenId,
                  semanticLabel: strings.settingsDirectWhenId,
                  onChanged: app.setSearchDirectWhenId,
                ),
              ),
            ],
          ),

          SectionHeader(title: strings.t('settingsPixiv')),
          SectionCard(
            dividers: false,
            children: <Widget>[
              SettingRow(
                glyph: AppGlyphs.account,
                title: strings.t('pixivAccountStatus'),
                subtitle: app.pixivLoggedIn
                    ? strings.t('pixivLoggedInAs') + app.pixivUserName
                    : strings.t('pixivNotLoggedIn'),
              ),
              _SearchChoiceRow<String>(
                glyph: AppGlyphs.cloudSync,
                title: strings.t('pixivImageSource'),
                values: const <String>['', 'i.pixiv.re', 'i.pixiv.nl'],
                selected: app.pixivImageHost ?? '',
                labelOf: (v) => v.isEmpty
                    ? strings.t('pixivSourceOfficial')
                    : v,
                onChanged: (v) => app.setPixivConfig(imageHost: v),
              ),
              _SearchChoiceRow<PixivQuality>(
                glyph: AppGlyphs.photos,
                title: strings.t('pixivQuality'),
                values: PixivQuality.values,
                selected: app.pixivQuality,
                labelOf: (v) => switch (v) {
                  PixivQuality.original => strings.t('pixivQualityOriginal'),
                  PixivQuality.large => strings.t('pixivQualityLarge'),
                  PixivQuality.medium => strings.t('pixivQualityMedium'),
                },
                onChanged: (v) => app.setPixivConfig(quality: v),
              ),
              _SearchChoiceRow<PixivImageFormat>(
                glyph: AppGlyphs.photos,
                title: strings.t('pixivDownloadFormat'),
                values: PixivImageFormat.values,
                selected: app.pixivDownloadFormat,
                labelOf: (v) => switch (v) {
                  PixivImageFormat.keep => strings.t('pixivSourceOfficial'),
                  PixivImageFormat.png => 'PNG',
                  PixivImageFormat.jpeg => 'JPEG',
                  PixivImageFormat.webp => 'WebP',
                  PixivImageFormat.ico => 'ICO',
                },
                onChanged: (v) =>
                    app.setPixivDownloadPrefs(format: v),
              ),
              _IntRow(
                glyph: AppGlyphs.layers,
                title: strings.t('pixivDownloadConcurrency'),
                value: '${app.pixivDownloadConcurrency}',
                onPressed: () => _editInt(
                  title: strings.t('pixivDownloadConcurrency'),
                  min: 1,
                  max: 16,
                  current: app.pixivDownloadConcurrency,
                  setter: (v) => app.setPixivDownloadPrefs(concurrency: v),
                ),
              ),
              SettingRow(
                glyph: AppGlyphs.photos,
                title: strings.t('pixivShowInGallery'),
                subtitle: strings.t('pixivShowInGalleryHint'),
                trailing: Switch(
                  value: app.pixivShowInGallery,
                  semanticLabel: strings.t('pixivShowInGallery'),
                  onChanged: (v) =>
                      app.setPixivDownloadPrefs(showInGallery: v),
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
              ValueRow(
                title: strings.settingsGlassStatus,
                // 实时渲染状态诊断：让用户直观看到品质 / DPR 优化是否生效。
                value: !app.liquidGlass
                    ? strings.glassStatusOff
                    : '${switch (app.glassQuality) {
                        GlassQuality.standard => strings.glassQualityStandard,
                        GlassQuality.ultra => strings.glassQualityUltra,
                        GlassQuality.extreme => strings.glassQualityExtreme,
                        GlassQuality.supreme => strings.glassQualitySupreme,
                        GlassQuality.ultimate => strings.glassQualityUltimate,
                      }} · ${switch (app.captureDprCap) {
                        CaptureDprCap.d25 => strings.captureDpr25,
                        CaptureDprCap.d2 => strings.captureDpr2,
                        CaptureDprCap.d15 => strings.captureDpr15,
                        CaptureDprCap.off => strings.captureDprOff,
                      }}',
              ),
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

/// 设置页里「一组枚举选项」的一行：左侧标题 + 图标，下面一排 choice chip。
/// 用于搜索排序 / 时间 / 范围，选中项实心 primary。
class _SearchChoiceRow<T> extends StatelessWidget {
  const _SearchChoiceRow({
    required this.glyph,
    required this.title,
    required this.values,
    required this.selected,
    required this.labelOf,
    required this.onChanged,
  });

  final Glyph glyph;
  final String title;
  final List<T> values;
  final T selected;
  final String Function(T) labelOf;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              GlyphIcon(glyph, size: 18),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: AppTextStyle.subheadline.of(context),
                ),
              ),
            ],
          ),
          SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: <Widget>[
              for (final value in values)
                Chip(
                  label: labelOf(value),
                  selected: value == selected,
                  onPressed: () => onChanged(value),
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

/// 扩展参数的一行：图标 + 标题 + 当前值（点击由外部弹对话框编辑）。
class _IntRow extends StatelessWidget {
  const _IntRow({
    required this.glyph,
    required this.title,
    required this.value,
    required this.onPressed,
  });

  final Glyph glyph;
  final String title;
  final String value;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SettingRow(
      glyph: glyph,
      title: title,
      trailing: Text(
        value,
        style: context.listCaptionStyle.copyWith(
          color: context.colorScheme.onSurfaceVariant,
        ),
      ),
      onPressed: onPressed,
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
