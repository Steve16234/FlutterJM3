import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';

import '../core/download_service.dart';
import '../core/language.dart';
import '../core/page_cache.dart';
import '../core/platform_caps.dart';
import '../core/platform_storage.dart';
import '../core/theme_mode.dart';
import '../core/update_platform.dart';
import '../core/update_service.dart';
import '../core/window_platform.dart';
import '../l10n/l10n.dart';
import '../l10n/jm_strings.dart';
import '../state/app_state.dart';
import '../ui/icons/icons.dart';
import '../ui/page.dart';
import '../ui/page_route.dart';
import '../ui/rows.dart';
import '../ui/section.dart';
import 'block_rules_screen.dart';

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
  /// 兜底版本号：拿不到系统真实版本时才用，与 `pubspec.yaml` 的 `version:` 一致。
  static const String _fallbackVersion = '1.1.0+24';

  /// 展示用版本号（运行时用系统真实值覆盖：`1.1.0+24`）。
  String _appVersion = _fallbackVersion;

  /// 用于比较的纯版本号（`1.1.0`）。
  String _versionName = '1.1.0';

  CacheUsage? _usage;
  bool _busy = false;
  bool _showInGallery = false;

  /// 下载根目录（桌面端可点行打开；Android 只作为展示）。
  String? _downloadDir;

  /// 当前下载目录是不是用户自定义的（决定要不要显示"自定义"标记与"恢复默认"）。
  bool _customDir = false;

  /// 正在检查更新（避免重复点击）。
  bool _checkingUpdate = false;

  /// 读真实版本号（系统 PackageManager），避免和 pubspec 写死的常量对不上。
  Future<void> _loadVersion() async {
    try {
      final info = await const UpdatePlatform().versionInfo();
      if (info == null || !mounted) return;
      setState(() {
        _versionName = info.versionName;
        var display = info.versionCode > 0
            ? '${info.versionName}+${info.versionCode}'
            : info.versionName;
        // CI 包的构建号和 Release tag 同源，显示出来方便和 build-N 对照。
        if (UpdateService.buildStamp > 0) {
          display = '$display (build ${UpdateService.buildStamp})';
        }
        _appVersion = display;
      });
    } catch (_) {
      // 拿不到就沿用兜底常量。
    }
  }

  /// 检查更新：优先镜像站查 GitHub Release，失败回落源站。
  Future<void> _checkUpdate() async {
    if (_checkingUpdate) return;
    final banners = BannerHost.maybeOf(context);
    setState(() => _checkingUpdate = true);
    banners?.show(context.l10n.updateChecking, level: BannerLevel.info);
    try {
      final info = await const UpdateService().checkLatest(
        currentVersion: _versionName,
      );
      if (!mounted) return;
      if (info == null) {
        banners?.show(context.l10n.updateNone, level: BannerLevel.success);
        return;
      }
      final accepted = await showFloatingDialog<bool>(
        context: context,
        child: AlertDialog(
          title: context.l10n.updateFoundTitle(info.version),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(context.l10n.updateLater),
            ),
            // prism 的 AlertDialog 要求 actions 用 TextButton：它会给最后一个
            // 动作自动套 primary 填充。用 FilledButton 会绕过这层样式，
            // 内边距/高度和旁边的灰按钮对不上。
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              // 桌面端没有安装器：按钮直接把发布页交给浏览器。
              child: Text(
                UpdatePlatform.supportsInstall
                    ? context.l10n.updateDownload
                    : context.l10n.updateOpenRelease,
              ),
            ),
          ],
          child: Text(
            info.notes.trim().isEmpty
                ? context.l10n.settingsCurrentVersion(_appVersion)
                : info.notes.trim(),
          ),
        ),
      );
      if (accepted != true || !mounted) return;
      if (!UpdatePlatform.supportsInstall) {
        await const UpdatePlatform().openUrl(info.releaseUrl);
        return;
      }
      await _downloadAndInstall(info);
    } catch (e) {
      if (!mounted) return;
      banners?.show(
        context.l10n.updateCheckFailed('$e'),
        level: BannerLevel.error,
      );
    } finally {
      if (mounted) setState(() => _checkingUpdate = false);
    }
  }

  /// 下载并安装：依次尝试镜像 → 备用镜像 → GitHub 源站。
  ///
  /// 进度由系统下载器显示在通知栏。镜像可能返回 HTTP 200 但只给半个包
  /// （实测 gh-proxy.com 把 36 MB 的 APK 断成几百 KB / 几 MB），所以下载
  /// 完成后必须用 Release API 给的 [UpdateInfo.apkSize] 校验字节数，不完整
  /// 就删掉这份残包、换下一个地址重试。安装成功后删除已下载的 APK。
  Future<void> _downloadAndInstall(UpdateInfo info) async {
    if (!UpdatePlatform.supportsInstall) return;
    final banners = BannerHost.maybeOf(context);
    const platform = UpdatePlatform();
    var lastError = '下载未完成';

    for (final url in info.downloadUrls) {
      final id = await platform.download(url: url, fileName: info.apkName);
      if (id == null) {
        lastError = '无法创建下载任务';
        continue;
      }
      if (!mounted) return;
      banners?.show(context.l10n.updateDownloadStarted, level: BannerLevel.info);

      final status = await _waitForDownload(id);
      if (!mounted) return;

      // 校验完整性：DownloadManager 报成功也不代表字节齐了。
      if (status == null || !status.isSuccess) {
        lastError = status?.isFailure == true ? '下载失败' : '下载超时';
        await _safeDeleteDownload(platform, id);
        continue;
      }
      if (!_isDownloadComplete(status, info.apkSize)) {
        lastError = '下载不完整（${status.downloaded}/${info.apkSize} 字节），已换线路';
        await _safeDeleteDownload(platform, id);
        continue;
      }

      banners?.show(context.l10n.updateInstalling, level: BannerLevel.success);
      // install 只是「拉起」系统安装界面，安装器随后才异步读取 APK。
      // 这里立刻 delete 会让安装器读到空文件，报「解析软件包时出现问题
      // (11) open failed: ENOENT」。native 侧记下 id，等安装完成、app 下次
      // 启动时再清理下载包。
      await platform.install(id);
      return;
    }

    if (!mounted) return;
    banners?.show(
      context.l10n.updateDownloadFailed(lastError),
      level: BannerLevel.error,
    );
  }

  /// 删除下载任务失败不影响主流程（文件可能已被系统清理）。
  Future<void> _safeDeleteDownload(UpdatePlatform platform, int id) async {
    try {
      await platform.deleteDownload(id);
    } on Object {
      // 忽略：删除失败无所谓，残包下次也会被系统下载器同名覆盖。
    }
  }

  /// 下载字节数是否达到预期。容差 1%，兼容分包 / 统计误差；服务端没给
  /// 预期大小（apkSize<=0）时跳过校验，仅凭状态判定。
  static bool _isDownloadComplete(ApkDownloadStatus status, int apkSize) {
    if (apkSize <= 0) return true;
    final threshold = apkSize * 0.99;
    return status.downloaded >= threshold;
  }

  /// 轮询下载状态，返回最终状态；失败/超时返回 null。
  Future<ApkDownloadStatus?> _waitForDownload(int id) async {
    const platform = UpdatePlatform();
    // 最多等 20 分钟（大包 + 慢速镜像）。
    for (var i = 0; i < 1200; i++) {
      await Future<void>.delayed(const Duration(seconds: 1));
      final status = await platform.downloadStatus(id);
      if (status == null) return null;
      if (status.isSuccess || status.isFailure) return status;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    _refreshUsage();
    _loadDownloadSettings();
    _loadVersion();
    _loadDownloadDir();
  }

  Future<void> _loadDownloadDir() async {
    final path = await DownloadService.storageRootPath();
    final custom = await PlatformStorage.customRootPath();
    if (!mounted) return;
    // null = 连兜底目录都建不出来（文档/应用目录/exe 目录/临时目录全不可写），
    // 行上显示「点此重试」，不再一直停在"统计中…"。
    setState(() {
      _downloadDir = path;
      _customDir = custom != null;
    });
  }

  /// 更改下载目录：先问「选文件夹 / 恢复默认」，再落到 [PlatformStorage]。
  Future<void> _changeDownloadDir() async {
    final strings = context.l10n;
    final banners = BannerHost.maybeOf(context);
    final choice = await showFloatingDialog<String>(
      context: context,
      child: AlertDialog(
        title: strings.settingsDownloadDir,
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(strings.cancel),
          ),
          if (_customDir)
            TextButton(
              onPressed: () => Navigator.of(context).pop('default'),
              child: Text(strings.useDefaultDir),
            ),
          TextButton(
            onPressed: () => Navigator.of(context).pop('pick'),
            child: Text(strings.pickFolder),
          ),
        ],
        child: Text(_downloadDir ?? strings.settingsDownloadDirFailed),
      ),
    );
    if (choice == null || !mounted) return;

    String? target;
    if (choice == 'pick') {
      // 原生文件夹选择框；用户取消时什么都不做。
      target = await WindowPlatform.pickFolder();
      if (target == null || target.trim().isEmpty) return;
    }
    // choice == 'default' → target 保持 null = 恢复默认位置。

    final ok = await PlatformStorage.setCustomRoot(target);
    if (!mounted) return;
    if (!ok) {
      banners?.show(strings.downloadDirChangeFailed, level: BannerLevel.error);
      return;
    }
    await _loadDownloadDir();
    if (!mounted) return;
    banners?.show(strings.downloadDirChanged, level: BannerLevel.success);
  }

  /// 桌面端：在资源管理器里打开下载目录。
  ///
  /// 打不开时（典型情况：以管理员身份运行，Windows 的 UIPI 拦住提权进程驱动
  /// 非提权的资源管理器）把路径复制到剪贴板，用户可以直接粘到地址栏。
  Future<void> _openDownloadDir() async {
    final path = _downloadDir;
    if (path == null) return;
    final banners = BannerHost.maybeOf(context);
    final ok = await PlatformStorage.openDirectory(path);
    if (ok || !mounted) return;
    await Clipboard.setData(ClipboardData(text: path));
    if (!mounted) return;
    banners?.show(context.l10n.downloadDirCopied, level: BannerLevel.error);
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
          TextButton(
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
                  // 低性能模式开 → 省电档；关 → 完整档。
                  value: !app.liquidGlass,
                  semanticLabel: strings.settingsLowPerf,
                  onChanged: (value) {
                    // 低性能模式开 → 切省电档；关 → 切回完整档。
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
              NavigationRow(
                glyph: AppGlyphs.block,
                title: strings.settingsBlock,
                subtitle: strings.settingsBlockSubtitle,
                onPressed: () => Navigator.of(context).push(
                  JmPageRoute<void>(
                    builder: (_) => const BlockRulesScreen(),
                  ),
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
              // 系统相册只有移动端有：桌面端下载的章节就在 <文档>/JMComic，
              // 不需要「入库」这一步，开关也就不展示。
              if (PlatformCaps.hasSystemGallery)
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
              SettingRow(
                glyph: AppGlyphs.download,
                title: strings.settingsDownloadDir,
                subtitle: _downloadDir == null
                    ? strings.settingsDownloadDirFailed
                    : (_customDir
                        ? '${strings.downloadDirCustom} · $_downloadDir'
                        : _downloadDir),
                // 桌面端：行尾给「打开」「更改」两个按钮（行本身也可点打开）。
                // 用 WindowPlatform.enabled（按 defaultTargetPlatform 判断）
                // 而不是 PlatformCaps.isDesktop（按 dart:io 判断）：后者在
                // Windows 主机上跑 widget 测试时也为 true，会把手机布局撑变。
                trailing: WindowPlatform.enabled
                    ? Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          TextButton(
                            onPressed:
                                _downloadDir == null ? _loadDownloadDir : _openDownloadDir,
                            child: Text(strings.openFolder),
                          ),
                          TextButton(
                            onPressed: _changeDownloadDir,
                            child: Text(strings.changeDir),
                          ),
                        ],
                      )
                    : null,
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
                glyph: AppGlyphs.refresh,
                title: strings.settingsCheckUpdate,
                // 桌面端没有安装器：说明点下去是打开发布页，而不是直接安装。
                subtitle: UpdatePlatform.supportsInstall
                    ? strings.settingsCurrentVersion(_appVersion)
                    : strings.settingsUpdateDesktop,
                onPressed: _checkingUpdate ? null : _checkUpdate,
              ),
              SettingRow(
                glyph: AppGlyphs.github,
                title: strings.settingsGitHub,
                subtitle: UpdateService.repoUrl,
                onPressed: () => const UpdatePlatform().openUrl(
                  UpdateService.repoUrl,
                ),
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
