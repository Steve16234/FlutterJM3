import 'dart:async';

// 状态层不依赖 Material：只需要 widgets 层的 ChangeNotifier 与 BuildContext。
import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../core/chapter_cache.dart';
import '../core/download_service.dart';
import '../core/ehentai_client.dart';
import '../core/ehentai_download_service.dart';
import '../core/gateway_client.dart';
import '../core/glass_tuning.dart';
import '../core/language.dart';
import '../core/page_cache.dart';
import '../core/pixiv_client.dart';
import '../core/pixiv_download_service.dart';
import '../core/pixiv_models.dart';
import '../core/pixiv_store.dart';
import '../core/search_options.dart';
import '../core/settings_store.dart';
import '../core/theme_mode.dart';

/// 全局状态：网关客户端、线路测速、主题模式、图片 CDN、搜索历史。
class AppState extends ChangeNotifier {
  AppState({
    GatewayClient? client,
    SettingsStore? settings,
    PixivClient? pixiv,
    PixivStore? pixivStore,
    EhClient? ehentai,
  })  : client = client ?? GatewayClient(),
        settings = settings ?? SettingsStore() {
    // 服务端 401：登录态失效，清存档并刷新 UI。
    this.client.onAuthExpired = _onAuthExpired;
    this.pixiv = pixiv ?? PixivClient();
    this.ehentai = ehentai ?? EhClient();
    this.pixivStore = pixivStore ?? PixivStore();
    pixivDownloadService = PixivDownloadService(
      client: this.pixiv,
      store: this.pixivStore,
    );
    ehentaiDownloadService = EhDownloadService(client: this.ehentai);
  }

  final GatewayClient client;

  /// Pixiv 模块：API 客户端 + 本地存储 + 多图下载服务（与 JM 数据双轨隔离）。
  late final PixivClient pixiv;
  late final PixivStore pixivStore;
  late final PixivDownloadService pixivDownloadService;

  /// E-Hentai 模块：免登录内容源（列表/搜索/详情/看图）+ 爬虫下载服务，
  /// 与 JM/Pixiv 双轨隔离。
  late final EhClient ehentai;
  late final EhDownloadService ehentaiDownloadService;

  /// 设置持久化（主题、搜索历史）。
  final SettingsStore settings;

  /// 章节页列表缓存：重复进入同一章不再等接口。
  late final ChapterCache chapters = ChapterCache(fetch: client.comicRead);

  /// 启动页展示的线路数量。
  static const int lineCount = 4;

  JmThemeMode _themeMode = JmThemeMode.system;

  /// 界面语言（默认跟随系统）。
  JmLanguage _language = JmLanguage.system;
  // 液态玻璃默认开启；设置页的「低性能模式」打开时会把它置 false。
  bool _liquidGlass = true;
  // 玻璃品质默认省电档；ultra 档更华丽但更耗电。
  GlassQuality _glassQuality = GlassQuality.standard;
  // 背景捕获 DPR 上限默认 2x（无损提速）。
  CaptureDprCap _captureDprCap = CaptureDprCap.d2;

  // 搜索偏好（排序 / 时间 / 范围 / 历史 / 补全 / 直达）。
  SearchOrder _searchOrder = SearchOrder.latest;
  SearchTime _searchTime = SearchTime.all;
  SearchScope _searchScope = SearchScope.all;
  int _searchHistoryLimit = 12;
  bool _autoCompleteQuery = true;
  bool _searchDirectWhenId = true;

  // 扩展设置
  bool _gifAutoPlay = true;
  GlassTuning _glassTuning = GlassTuning.empty;
  int _readerPrefetch = 3;
  int _downloadConcurrency = 2;
  int _cardDensity = 0;
  double _animationScale = 1.0;
  int _pageCacheLimitMb = 96;

  bool _ready = false;
  String? _error;

  List<String> _lines = const <String>[];
  final Map<String, LineProbe> _probes = <String, LineProbe>{};
  bool _probing = false;
  String? _selectedHost;

  final List<String> _searchHistory = <String>[];

  /// 已经读过存档。读完之前不写盘，避免把用户刚改的值覆盖掉。
  bool _restored = false;
  bool _dirty = false;
  bool _writing = false;
  bool _pendingWrite = false;
  bool _disposed = false;



  JmThemeMode get themeMode => _themeMode;

  /// 界面语言。
  JmLanguage get language => _language;

  /// 是否开启液态玻璃（默认开；设置页「低性能模式」打开时为 false）。
  bool get liquidGlass => _liquidGlass;

  /// 液态玻璃渲染品质（默认省电档）。
  GlassQuality get glassQuality => _glassQuality;

  /// 背景捕获 DPR 上限（默认 2x，无损提速）。
  CaptureDprCap get captureDprCap => _captureDprCap;

  // ---- 搜索偏好 ----
  SearchOrder get searchOrder => _searchOrder;
  SearchTime get searchTime => _searchTime;
  SearchScope get searchScope => _searchScope;
  int get searchHistoryLimit => _searchHistoryLimit;
  bool get autoCompleteQuery => _autoCompleteQuery;
  bool get searchDirectWhenId => _searchDirectWhenId;

  // ---- 扩展设置 ----
  bool get gifAutoPlay => _gifAutoPlay;
  GlassTuning get glassTuning => _glassTuning;
  int get readerPrefetch => _readerPrefetch;
  int get downloadConcurrency => _downloadConcurrency;
  int get cardDensity => _cardDensity;

  /// 卡片密度 → 网格最大列宽：0 舒适(220) / 1 标准(190) / 2 紧凑(155)。
  double get gridMaxExtent => switch (_cardDensity) {
        0 => 220.0,
        1 => 190.0,
        _ => 155.0,
      };

  double get animationScale => _animationScale;

  /// 动画时长倍率的倒数：scale=1 原速；scale=2（快）→ 0.5；scale=0.5（慢）→ 2。
  double get animationDurationFactor => _animationScale > 0
      ? (1.0 / _animationScale).clamp(0.25, 4.0)
      : 1.0;

  int get pageCacheLimitMb => _pageCacheLimitMb;

  bool get ready => _ready;
  String? get error => _error;

  /// 是否已登录。
  bool get loggedIn => client.loggedIn;

  /// 登录用户名（未登录为空串）。
  String get username {
    final info = client.memberInfo;
    if (info == null) return '';
    return (info['username'] ?? info['email'] ?? '').toString();
  }

  /// 用户 ID（未登录为 0）。
  int get userId => int.tryParse('${client.memberInfo?['id'] ?? ''}') ?? 0;

  /// 头像 URL（无头像时为空串）。「`{img_host}/media/users/{photo}`」
  String get avatarUrl {
    final photo = (client.memberInfo?['photo'] ?? '').toString();
    if (photo.isEmpty ||
        photo == 'default.jpg' ||
        photo == 'nopic.jpg' ||
        photo == 'default.png') {
      return '';
    }
    if (photo.startsWith('http')) return photo;
    return '${client.imgHost}/media/users/$photo';
  }

  /// 四条候选线路（启动页按钮，竖向排列）。
  List<String> get lines => List<String>.unmodifiable(_lines);

  /// 各线路的最新测速结果。
  Map<String, LineProbe> get probes => Map<String, LineProbe>.unmodifiable(_probes);

  /// 是否正在测速。
  bool get probing => _probing;

  /// 当前选中的线路 host。
  String? get selectedHost => _selectedHost;

  /// 最快线路（仅在测速完成后有值）。
  String? get fastestHost {
    LineProbe? best;
    for (final probe in _probes.values) {
      if (!probe.ok) continue;
      if (best == null || probe.latencyMs < best.latencyMs) best = probe;
    }
    return best?.host;
  }

  List<String> get searchHistory => List<String>.unmodifiable(_searchHistory);

  /// 图片 CDN 根地址。
  String get imgHost => client.imgHost;

  String? get baseUrl => client.baseUrl;

  /// 拉线路清单并对前 [lineCount] 条线路并发测速。
  Future<void> refreshLines() async {
    if (_probing) return;
    _probing = true;
    _error = null;
    _probes.clear();
    notifyListeners();

    try {
      final hosts = await client.resolveHosts();
      _lines = hosts.take(lineCount).toList(growable: false);
      for (final host in _lines) {
        _probes[host] = LineProbe(host: host);
      }
      notifyListeners();

      // 并发测速，每完成一条立即刷新 UI。
      await Future.wait<void>(
        _lines.map((host) async {
          final probe = await client.probeHost(host);
          _probes[host] = probe;
          notifyListeners();
        }),
      );
    } catch (e) {
      _error = e.toString();
    } finally {
      _probing = false;
      notifyListeners();
    }
  }

  /// 使用指定线路进入主界面。
  Future<void> selectLine(String host) async {
    _selectedHost = host;
    _error = null;
    notifyListeners();
    try {
      await client.switchHost(host);
      _ready = true;
    } catch (e) {
      _error = e.toString();
      _ready = false;
    }
    notifyListeners();
  }

  /// 初始化网关：拉线路清单 -> 选线路 -> 拉全局配置。
  Future<void> bootstrap() async {
    _error = null;
    notifyListeners();
    try {
      await client.ensureReady();
      _ready = true;
    } catch (e) {
      _error = e.toString();
      _ready = false;
    }
    notifyListeners();
  }

  /// 换一条线路后重新拉配置。
  Future<void> switchHost(String host) async {
    _selectedHost = host;
    await client.switchHost(host);
    _ready = true;
    notifyListeners();
  }

  /// 从本地读回设置（主题、搜索历史、登录态）。App 启动时调用一次。
  Future<void> restoreSettings() async {
    final saved = await settings.read();
    // Pixiv 存档与 JM 设置并行读取，互不阻塞。
    // 关键：Pixiv 是双轨隔离的附加模块，任何异常都不能中断 JM 的
    // 登录态 / 下载并发注入，否则漫画下载会「完全失效」。
    try {
      await pixivStore.load();
      pixiv.configure(
        host: pixivStore.imageHost,
        q: pixivStore.quality,
      );
      pixiv.restore(pixivStore.session);
      // 访客模式（免登录）：无会话时按存档恢复，直接进入匿名 AJAX 路线。
      if (pixivStore.session == null && pixivStore.guestMode) {
        pixiv.loginAsGuest();
      }
      // Pixiv 下载偏好套用到服务（格式/并发/相册隔离）。
      pixivDownloadService.configure(
        concurrency: pixivStore.downloadConcurrency,
        format: PixivImageFormat.fromStorage(pixivStore.downloadFormat),
        showInGallery: pixivStore.showInGallery,
      );
    } catch (_) {
      // Pixiv 初始化失败不影响 JM 主体功能。
    }
    if (_disposed) return;
    _restored = true;

    // 登录态：只要存过 token 就回填（是否有效由服务端 401 判定）。
    if (saved.hasSession) {
      client.restoreSession(
        jwtToken: saved.jwtToken,
        avs: saved.avs,
        memberInfo: saved.memberInfo,
      );
    } else if (saved.jwtToken != null) {
      client.clearSession();
    }

    if (!_dirty) {
      _themeMode = saved.themeMode;
      _language = saved.language;
      _liquidGlass = saved.liquidGlass;
      _glassQuality = saved.glassQuality;
      _captureDprCap = saved.captureDprCap;
      _searchOrder = saved.searchOrder;
      _searchTime = saved.searchTime;
      _searchScope = saved.searchScope;
      _searchHistoryLimit = saved.searchHistoryLimit;
      _autoCompleteQuery = saved.autoCompleteQuery;
      _searchDirectWhenId = saved.searchDirectWhenId;
      _gifAutoPlay = saved.gifAutoPlay;
      _glassTuning = saved.glassTuning;
      _readerPrefetch = saved.readerPrefetch;
      _downloadConcurrency = saved.downloadConcurrency;
      _cardDensity = saved.cardDensity;
      _animationScale = saved.animationScale;
      _pageCacheLimitMb = saved.pageCacheLimitMb;
      // 把存档的扩展参数应用到全局服务，保证行为与设置一致。
      PageCache.instance.setImageBudgetMb(_pageCacheLimitMb);
      DownloadService.instance.maxConcurrency = _downloadConcurrency;
      _searchHistory
        ..clear()
        ..addAll(saved.searchHistory);
      // 历史上限可能已调小，恢复时也裁一次，避免超限条目残留。
      while (_searchHistory.length > _searchHistoryLimit) {
        _searchHistory.removeLast();
      }
      notifyListeners();
    } else {
      // 读存档期间用户已经改过，以用户当前选择为准，直接回写。
      unawaited(_persist());
    }
  }

  // ---------------------------------------------------------------- 登录

  /// 登录：成功后立即落盘。
  ///
  /// token 不设本地过期时间 —— 官方客户端能长期保持登录，寿命由服务端控制；
  /// 服务端返回 401 时会自动清掉登录态（[client.onAuthExpired]）。
  Future<void> login({
    required String username,
    required String password,
  }) async {
    await client.login(username: username, password: password);
    _dirty = true;
    notifyListeners();
    await _persist();
  }

  /// 登出。[remote] 为 false 时只清本地（服务端已失效 / 主动清除）。
  Future<void> logout({bool remote = true}) async {
    if (remote) {
      await client.logout();
    } else {
      client.clearSession();
    }
    _dirty = true;
    notifyListeners();
    await _persist();
  }

  /// 服务端判定登录失效时的回调：清掉本地存档并通知 UI。
  void _onAuthExpired() {
    if (_disposed) return;
    _dirty = true;
    notifyListeners();
    unawaited(_persist());
  }

  void setThemeMode(JmThemeMode mode) {
    if (_themeMode == mode) return;
    _themeMode = mode;
    _dirty = true;
    notifyListeners();
    unawaited(_persist());
  }

  /// 切换界面语言：立即生效（`PrismApp.locale` 变了就重建整棵树），并落盘。
  void setLanguage(JmLanguage value) {
    if (_language == value) return;
    _language = value;
    _dirty = true;
    notifyListeners();
    unawaited(_persist());
  }

  /// 切换液态玻璃。默认开启；设置页的「低性能模式」打开时会传 false 关掉它。
  /// 开启后实际渲染档位由 [glassQuality] 决定（默认省电档）。
  void setLiquidGlass(bool enabled) {
    if (_liquidGlass == enabled) return;
    _liquidGlass = enabled;
    _dirty = true;
    notifyListeners();
    unawaited(_persist());
  }

  /// 切换液态玻璃渲染品质（standard 省电 / ultra 完整）。会被持久化。
  ///
  /// 只在玻璃开启时生效；压力模式开启时应用根会临时强制 ultra 拉满开销，
  /// 不影响这里保存的用户选择，压力模式关闭后自然回落到本档位。
  void setGlassQuality(GlassQuality quality) {
    if (_glassQuality == quality) return;
    _glassQuality = quality;
    _dirty = true;
    notifyListeners();
    unawaited(_persist());
  }

  /// 切换背景捕获 DPR 上限（无损提速）。会被持久化。
  void setCaptureDprCap(CaptureDprCap cap) {
    if (_captureDprCap == cap) return;
    _captureDprCap = cap;
    _dirty = true;
    notifyListeners();
    unawaited(_persist());
  }

  /// 通用扩展设置写入：赋值 → 标记脏 → 通知 → 落盘。
  void _setExtra<T>(void Function(T value) assign, T value) {
    assign(value);
    _dirty = true;
    notifyListeners();
    unawaited(_persist());
  }

  void setGifAutoPlay(bool value) => _setExtra((v) => _gifAutoPlay = v, value);

  void setGlassTuning(GlassTuning value) =>
      _setExtra((v) => _glassTuning = v, value);

  void setReaderPrefetch(int value) => _setExtra(
      (v) => _readerPrefetch = v.clamp(0, 8), value);

  void setDownloadConcurrency(int value) {
    final clamped = value.clamp(1, 16);
    _setExtra((v) => _downloadConcurrency = v, clamped);
    DownloadService.instance.maxConcurrency = clamped;
  }

  void setCardDensity(int value) =>
      _setExtra((v) => _cardDensity = v.clamp(0, 2), value);

  void setAnimationScale(double value) => _setExtra(
      (v) => _animationScale = v.isFinite ? v.clamp(0.25, 2.0) : 1.0, value);

  void setPageCacheLimitMb(int value) {
    final clamped = value.clamp(16, 512);
    _setExtra((v) => _pageCacheLimitMb = v, clamped);
    PageCache.instance.setImageBudgetMb(clamped);
  }

  // ---------------------------------------------------------------- Pixiv

  /// 是否已登录 Pixiv（refresh_token 正式登录）。
  bool get pixivLoggedIn => pixiv.loggedIn;

  /// 是否处于免登录访客模式（匿名 AJAX 路线）。
  bool get pixivIsGuest => pixiv.isGuest;

  /// 是否可以浏览 Pixiv（正式登录或访客模式任一）。
  bool get pixivCanBrowse => pixiv.loggedIn || pixiv.isGuest;

  /// Pixiv 当前登录用户名（未登录为空）。
  String get pixivUserName => pixiv.session?.userName ?? '';

  /// Pixiv 图片源 host（设置页显示用）。
  String? get pixivImageHost => pixivStore.imageHost;

  /// Pixiv 预览画质。
  PixivQuality get pixivQuality => pixivStore.quality;

  /// 拉作品详情：访客走匿名 AJAX，正式登录走官方 API。
  Future<PixivIllust> pixivDetail(int id) =>
      pixiv.isGuest ? pixiv.guestDetail(id) : pixiv.detail(id);

  /// Pixiv 下载格式。
  PixivImageFormat get pixivDownloadFormat =>
      PixivImageFormat.fromStorage(pixivStore.downloadFormat);

  /// Pixiv 下载并发数（同时进程数）。
  int get pixivDownloadConcurrency => pixivStore.downloadConcurrency;

  /// Pixiv 下载是否显示在系统相册。
  bool get pixivShowInGallery => pixivStore.showInGallery;

  /// 设置 Pixiv 下载偏好：格式 / 并发数 / 相册可见性，立即生效并落盘。
  void setPixivDownloadPrefs({
    PixivImageFormat? format,
    int? concurrency,
    bool? showInGallery,
  }) {
    pixivStore.setDownloadPrefs(
      format: format?.storageName,
      concurrency: concurrency,
      showInGallery: showInGallery,
    );
    pixivDownloadService.configure(
      concurrency: concurrency ?? pixivStore.downloadConcurrency,
      format: format ?? pixivDownloadFormat,
      showInGallery: showInGallery ?? pixivStore.showInGallery,
    );
    // 相册可见性与 JM 离线漫画共用同一开关：任一处修改都联动到 JM。
    if (showInGallery != null) {
      DownloadService.instance.setShowInGallery(showInGallery);
    }
    notifyListeners();
  }

  /// 用 refresh_token 登录 Pixiv，成功后持久化会话并刷新 UI。
  Future<void> pixivLogin(String refreshToken) async {
    final session = await pixiv.login(refreshToken);
    pixivStore.setSession(session);
    notifyListeners();
  }

  /// 进入免登录访客模式（借鑒 venera 的匿名 AJAX 路线，无需任何 token）。
  void pixivLoginAsGuest() {
    pixiv.loginAsGuest();
    pixivStore.setGuestMode(true);
    notifyListeners();
  }

  /// 退出 Pixiv 登录 / 访客模式（保留本地收藏与下载）。
  Future<void> pixivLogout() async {
    await pixiv.logout();
    pixivStore.setSession(null);
    pixivStore.setGuestMode(false);
    notifyListeners();
  }

  /// 设置 Pixiv 图片源与画质，立即应用到客户端并持久化。
  void setPixivConfig({String? imageHost, PixivQuality? quality}) {
    pixivStore.setConfig(imageHost: imageHost, quality: quality);
    pixiv.configure(host: pixivStore.imageHost, q: pixivStore.quality);
    notifyListeners();
  }

  /// 本地收藏切换（Pixiv 官方收藏走 pixiv.setBookmark，不写这里）。
  Future<void> togglePixivFavorite(PixivIllust illust) async {
    await pixivStore.toggleFavorite(illust);
    notifyListeners();
  }

  /// 记录一次 Pixiv 搜索词。
  Future<void> addPixivHistory(String word) => pixivStore.addHistory(word);

  /// 修改搜索偏好并落盘。泛型写法避免为 6 个字段各写一遍样板。
  void _setSearchPrefs<T>(void Function(T value) assign, T value) {
    assign(value);
    _dirty = true;
    notifyListeners();
    unawaited(_persist());
  }

  void setSearchOrder(SearchOrder value) =>
      _setSearchPrefs((v) => _searchOrder = v, value);

  void setSearchTime(SearchTime value) =>
      _setSearchPrefs((v) => _searchTime = v, value);

  void setSearchScope(SearchScope value) =>
      _setSearchPrefs((v) => _searchScope = v, value);

  void setSearchHistoryLimit(int value) => _setSearchPrefs(
      (v) => _searchHistoryLimit = v.clamp(
          SettingsStore.minSearchHistoryLimit,
          SettingsStore.maxSearchHistoryLimit),
      value);

  void setAutoCompleteQuery(bool value) =>
      _setSearchPrefs((v) => _autoCompleteQuery = v, value);

  void setSearchDirectWhenId(bool value) =>
      _setSearchPrefs((v) => _searchDirectWhenId = v, value);

  /// 根据当前默认偏好构造一次搜索的过滤条件（结果页 / 面板共用）。
  Map<String, String?> get searchDefaults => <String, String?>{
        'order': _searchOrder.apiValue.isEmpty ? null : _searchOrder.apiValue,
        'time': _searchTime.apiValue,
        'scope': _searchScope.apiValue.isEmpty ? null : _searchScope.apiValue,
      };

  void addSearchHistory(String keyword) {
    final trimmed = keyword.trim();
    if (trimmed.isEmpty) return;
    _searchHistory.remove(trimmed);
    _searchHistory.insert(0, trimmed);
    while (_searchHistory.length > _searchHistoryLimit) {
      _searchHistory.removeLast();
    }
    _dirty = true;
    notifyListeners();
    unawaited(_persist());
  }

  void clearSearchHistory() {
    _searchHistory.clear();
    _dirty = true;
    notifyListeners();
    unawaited(_persist());
  }

  /// 写盘：合并短时间内的多次修改，避免重复 IO。
  Future<void> _persist() async {
    if (!_restored) return; // 还没读到存档，等 restoreSettings 里回写
    if (_writing) {
      _pendingWrite = true;
      return;
    }
    _writing = true;
    try {
      do {
        _pendingWrite = false;
        await settings.write(
          AppSettings(
            themeMode: _themeMode,
            language: _language,
            searchHistory: List<String>.of(_searchHistory),
            jwtToken: client.jwtToken,
            avs: client.avs,
            memberInfo: client.memberInfo,
            liquidGlass: _liquidGlass,
            glassQuality: _glassQuality,
            captureDprCap: _captureDprCap,
            searchOrder: _searchOrder,
            searchTime: _searchTime,
            searchScope: _searchScope,
            searchHistoryLimit: _searchHistoryLimit,
            autoCompleteQuery: _autoCompleteQuery,
            searchDirectWhenId: _searchDirectWhenId,
            gifAutoPlay: _gifAutoPlay,
            glassTuning: _glassTuning,
            readerPrefetch: _readerPrefetch,
            downloadConcurrency: _downloadConcurrency,
            cardDensity: _cardDensity,
            animationScale: _animationScale,
            pageCacheLimitMb: _pageCacheLimitMb,
          ),
        );
      } while (_pendingWrite && !_disposed);
    } finally {
      _writing = false;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    client.onAuthExpired = null;
    client.dispose();
    pixiv.close();
    super.dispose();
  }
}

/// 便捷访问：`context.app`。
extension AppStateContext on BuildContext {
  AppState get app => read<AppState>();
}
