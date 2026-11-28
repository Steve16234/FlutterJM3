import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'glass_tuning.dart';
import 'language.dart';
import 'search_options.dart';
import 'theme_mode.dart';

/// 液态玻璃的渲染品质档。
///
/// * [standard]（默认，省电）：关闭色散与局部磨砂，每帧只对背后内容做一次
///   采样 / 快照，GPU 填充与功耗显著更低；折射、圆角、高光仍在，观感接近。
/// * [ultra]（完整）：完整色散 + 局部磨砂，prism 会为 haze 多做一轮 snapshot
///   与 atlas，效果最华丽但明显更耗电、更容易发热掉帧。
///
/// 该枚举故意与 prism_ui 的 `LiquidGlassQuality` 解耦：core 层不依赖组件包，
/// 只在应用根 `main.dart` 做一次映射。
enum GlassQuality {
  standard,
  ultra,
  extreme,
  supreme,
  ultimate;

  String get storageName => switch (this) {
        GlassQuality.standard => 'standard',
        GlassQuality.ultra => 'ultra',
        GlassQuality.extreme => 'extreme',
        GlassQuality.supreme => 'supreme',
        GlassQuality.ultimate => 'ultimate',
      };

  static GlassQuality fromStorage(Object? value) => switch (value) {
        'ultra' => GlassQuality.ultra,
        'extreme' => GlassQuality.extreme,
        'supreme' => GlassQuality.supreme,
        'ultimate' => GlassQuality.ultimate,
        _ => GlassQuality.standard,
      };
}

/// 液态玻璃背景捕获的 DPR 上限（「无损提速」核心）。
///
/// ultra 档的色散/磨砂/折射全部保留，只限制捕获背景的分辨率：
/// * [d25]：2.5x 超采样，比 2x 更精细、更耗电（比真实 DPR 稍省）。
/// * [d2]（默认，推荐）：3x 屏降到 2x，atlas 像素少约 55%，快照/模糊与
///   shader 纹理带宽同步下降；背景经磨砂折射后本就模糊，2x 已无肉眼差异。
/// * [d15]：1.5x，更激进的省电，老旧设备可选用。
/// * [off]：不限制，用真实 DPR（最高画质，功耗也最高）。
enum CaptureDprCap {
  d25,
  d2,
  d15,
  off;

  /// 返回传给 prism 的 DPR 上限；[off] 返回 null（不限制）。
  /// [d25]：2.5x 超采样，比 2x 更高、更耗电，玻璃更精细。
  double? get value => switch (this) {
        CaptureDprCap.d25 => 2.5,
        CaptureDprCap.d2 => 2.0,
        CaptureDprCap.d15 => 1.5,
        CaptureDprCap.off => null,
      };

  String get storageName => switch (this) {
        CaptureDprCap.d25 => 'd25',
        CaptureDprCap.d2 => 'd2',
        CaptureDprCap.d15 => 'd15',
        CaptureDprCap.off => 'off',
      };

  static CaptureDprCap fromStorage(Object? value) => switch (value) {
        'd25' => CaptureDprCap.d25,
        'd15' => CaptureDprCap.d15,
        'off' => CaptureDprCap.off,
        _ => CaptureDprCap.d2,
      };
}

/// 需要持久化的设置项。
class AppSettings {
  const AppSettings({
    this.themeMode = JmThemeMode.system,
    this.searchHistory = const <String>[],
    this.jwtToken,
    this.avs,
    this.memberInfo,
    this.liquidGlass = true,
    this.glassQuality = GlassQuality.standard,
    this.captureDprCap = CaptureDprCap.d2,
    this.language = JmLanguage.system,
    this.searchOrder = SearchOrder.latest,
    this.searchTime = SearchTime.all,
    this.searchScope = SearchScope.all,
    this.searchHistoryLimit = 12,
    this.autoCompleteQuery = true,
    this.searchDirectWhenId = true,
    this.gifAutoPlay = true,
    this.glassTuning = GlassTuning.empty,
    this.readerPrefetch = 3,
    this.downloadConcurrency = 2,
    this.cardDensity = 0,
    this.animationScale = 1.0,
    this.pageCacheLimitMb = 96,
  });

  /// 主题模式（深浅色记忆就靠它）。
  final JmThemeMode themeMode;

  /// 界面语言；默认跟随系统。
  final JmLanguage language;

  /// 是否开启液态玻璃。
  ///
  /// 默认开启；不支持 shader 的设备可在设置页打开「低性能模式」关闭它，
  /// 整体退回普通填充方案。 Already-saved settings keep their own value.
  final bool liquidGlass;

  /// 液态玻璃渲染品质（默认省电档 standard）。
  ///
  /// 只在 [liquidGlass] 为 true 时生效。ultra 档会做色散 + 局部磨砂，
  /// 每帧多一轮 snapshot；standard 关闭这两项，功耗与发热显著更低。
  final GlassQuality glassQuality;

  /// 背景捕获 DPR 上限（默认 2x，无损提速）。ultra/standard 均生效。
  final CaptureDprCap captureDprCap;

  /// 搜索历史。
  final List<String> searchHistory;

  /// 搜索默认排序。
  final SearchOrder searchOrder;

  /// 搜索默认时间范围。
  final SearchTime searchTime;

  /// 搜索默认范围（全站 / 作品 / 作者 / 标签 / 角色）。
  final SearchScope searchScope;

  /// 搜索历史最多保留条数（1–50）。
  final int searchHistoryLimit;

  /// 输入时是否显示基于历史的自动补全建议。
  final bool autoCompleteQuery;

  /// 输入纯 JM 号时是否直达作品页（而不是走关键词搜索）。
  final bool searchDirectWhenId;



  /// 液态玻璃自定义参数覆盖（null 字段沿用预设）。
  final GlassTuning glassTuning;

  /// 阅读器预取页数（0–8）。
  final int readerPrefetch;

  /// 下载并发数（1–8）。
  final int downloadConcurrency;

  /// 列表卡片密度（0 标准 / 1 紧凑 / 2 宽松）。
  final int cardDensity;

  /// 界面动画速度倍率（0.25–2.0）。
  final double animationScale;

  /// 页面图缓存上限 MB（16–512）。
  final int pageCacheLimitMb;

  /// GIF / 动图是否自动播放（阅读器与图片预览）。
  final bool gifAutoPlay;

  /// 登录态：`jwttoken`（请求头 `Authorization: Bearer <jwttoken>`）。
  final String? jwtToken;

  /// 服务端会话串（请求头 `Cookie: AVS=<avs>`），即 `memberInfo.s`。
  final String? avs;

  /// 登录返回的用户信息（含 `id` / `username` / `photo` 等）。
  final Map<String, dynamic>? memberInfo;

  static const AppSettings defaults = AppSettings();

  /// 是否有登录态。
  ///
  /// 只在「服务端明确说失效」时清除，不由客户端定时器决定 —— 官方 App
  /// 能长期保持登录，说明 token 生命周期由服务端控制（见 GatewayClient 的 401 处理）。
  bool get hasSession => jwtToken?.isNotEmpty ?? false;

  AppSettings copyWith({
    JmThemeMode? themeMode,
    JmLanguage? language,
    List<String>? searchHistory,
    String? jwtToken,
    String? avs,
    Map<String, dynamic>? memberInfo,
    bool? liquidGlass,
    GlassQuality? glassQuality,
    CaptureDprCap? captureDprCap,
    GlassTuning? glassTuning,
    int? readerPrefetch,
    int? downloadConcurrency,
    int? cardDensity,
    double? animationScale,
    int? pageCacheLimitMb,
    bool? gifAutoPlay,
    SearchOrder? searchOrder,
    SearchTime? searchTime,
    SearchScope? searchScope,
    int? searchHistoryLimit,
    bool? autoCompleteQuery,
    bool? searchDirectWhenId,
    bool clearSession = false,
  }) {
    if (clearSession) {
      return AppSettings(
        themeMode: themeMode ?? this.themeMode,
        language: language ?? this.language,
        searchHistory: searchHistory ?? this.searchHistory,
        liquidGlass: liquidGlass ?? this.liquidGlass,
        glassQuality: glassQuality ?? this.glassQuality,
        captureDprCap: captureDprCap ?? this.captureDprCap,
        glassTuning: glassTuning ?? this.glassTuning,
        readerPrefetch: readerPrefetch ?? this.readerPrefetch,
        downloadConcurrency: downloadConcurrency ?? this.downloadConcurrency,
        cardDensity: cardDensity ?? this.cardDensity,
        animationScale: animationScale ?? this.animationScale,
        pageCacheLimitMb: pageCacheLimitMb ?? this.pageCacheLimitMb,
        gifAutoPlay: gifAutoPlay ?? this.gifAutoPlay,
        searchOrder: searchOrder ?? this.searchOrder,
        searchTime: searchTime ?? this.searchTime,
        searchScope: searchScope ?? this.searchScope,
        searchHistoryLimit: searchHistoryLimit ?? this.searchHistoryLimit,
        autoCompleteQuery: autoCompleteQuery ?? this.autoCompleteQuery,
        searchDirectWhenId: searchDirectWhenId ?? this.searchDirectWhenId,
      );
    }
    return AppSettings(
      themeMode: themeMode ?? this.themeMode,
      language: language ?? this.language,
      searchHistory: searchHistory ?? this.searchHistory,
      jwtToken: jwtToken ?? this.jwtToken,
      avs: avs ?? this.avs,
      memberInfo: memberInfo ?? this.memberInfo,
      liquidGlass: liquidGlass ?? this.liquidGlass,
      glassQuality: glassQuality ?? this.glassQuality,
      captureDprCap: captureDprCap ?? this.captureDprCap,
      glassTuning: glassTuning ?? this.glassTuning,
      readerPrefetch: readerPrefetch ?? this.readerPrefetch,
      downloadConcurrency: downloadConcurrency ?? this.downloadConcurrency,
      cardDensity: cardDensity ?? this.cardDensity,
      animationScale: animationScale ?? this.animationScale,
      pageCacheLimitMb: pageCacheLimitMb ?? this.pageCacheLimitMb,
      gifAutoPlay: gifAutoPlay ?? this.gifAutoPlay,
      searchOrder: searchOrder ?? this.searchOrder,
      searchTime: searchTime ?? this.searchTime,
      searchScope: searchScope ?? this.searchScope,
      searchHistoryLimit: searchHistoryLimit ?? this.searchHistoryLimit,
      autoCompleteQuery: autoCompleteQuery ?? this.autoCompleteQuery,
      searchDirectWhenId: searchDirectWhenId ?? this.searchDirectWhenId,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AppSettings &&
        other.themeMode == themeMode &&
        other.language == language &&
        other.jwtToken == jwtToken &&
        other.avs == avs &&
        other.liquidGlass == liquidGlass &&
        other.glassQuality == glassQuality &&
        other.captureDprCap == captureDprCap &&
        other.glassTuning == glassTuning &&
        other.readerPrefetch == readerPrefetch &&
        other.downloadConcurrency == downloadConcurrency &&
        other.cardDensity == cardDensity &&
        other.animationScale == animationScale &&
        other.pageCacheLimitMb == pageCacheLimitMb &&
        other.gifAutoPlay == gifAutoPlay &&
        other.searchOrder == searchOrder &&
        other.searchTime == searchTime &&
        other.searchScope == searchScope &&
        other.searchHistoryLimit == searchHistoryLimit &&
        other.autoCompleteQuery == autoCompleteQuery &&
        other.searchDirectWhenId == searchDirectWhenId &&
        _sameList(other.searchHistory, searchHistory) &&
        _sameJson(other.memberInfo, memberInfo);
  }

  @override
  int get hashCode => Object.hashAll(<Object?>[
        themeMode,
        language,
        Object.hashAll(searchHistory),
        jwtToken,
        avs,
        liquidGlass,
        glassQuality,
        captureDprCap,
        glassTuning,
        readerPrefetch,
        downloadConcurrency,
        cardDensity,
        animationScale,
        pageCacheLimitMb,
        gifAutoPlay,
        searchOrder,
        searchTime,
        searchScope,
        searchHistoryLimit,
        autoCompleteQuery,
        searchDirectWhenId,
        memberInfo == null ? null : jsonEncode(memberInfo),
      ]);

  static bool _sameList(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  static bool _sameJson(Map<String, dynamic>? a, Map<String, dynamic>? b) {
    if (a == null || b == null) return a == b;
    return jsonEncode(a) == jsonEncode(b);
  }
}

/// 轻量设置持久化：写入 `<appSupportDir>/settings.json`。
///
/// 只有很少几个键值，直接用 path_provider（已有依赖）+ JSON 文件，
/// 不再引入 shared_preferences 这类原生插件，改设置逻辑时热重载即可生效。
class SettingsStore {
  SettingsStore({this.directory});

  static const String fileName = 'settings.json';

  /// 存储目录（测试注入用）；为 null 时使用应用的 support 目录。
  final Directory? directory;

  /// 读设置；文件不存在 / 损坏 / 拿不到目录时返回默认值。
  Future<AppSettings> read() async {
    final file = await _file();
    if (file == null) return AppSettings.defaults;
    try {
      if (!await file.exists()) return AppSettings.defaults;
      final raw = await file.readAsString();
      if (raw.trim().isEmpty) return AppSettings.defaults;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return AppSettings.defaults;
      final map = decoded.cast<String, dynamic>();
      final member = map['memberInfo'];
      return AppSettings(
        themeMode: _themeModeFrom(map['themeMode']),
        language: JmLanguage.fromStorage(map['language']),
        searchHistory: (map['searchHistory'] as List?)
                ?.whereType<String>()
                .toList(growable: false) ??
            const <String>[],
        jwtToken: map['jwtToken'] as String?,
        avs: map['avs'] as String?,
        memberInfo: member is Map ? member.cast<String, dynamic>() : null,
        // 键名从旧的 liquidGlass 换成 glassEnabled：开关语义已反转为
        // 「低性能模式」，旧存档里的 liquidGlass=false 是「旧版默认关」，
        // 不该让它把新版的默认开启盖掉，换键后自然回落到 true。
        // 修复：用 `is bool` 守卫，损坏的手改存档里若该键是字符串/数字，
        // 不再抛 TypeError 把整次 read 打进 catch（那会连带丢掉登录态）。
        liquidGlass: map['glassEnabled'] is bool
            ? map['glassEnabled'] as bool
            : true,
        // 玻璃品质：旧存档没有这个键，回落到省电档 standard。
        // 用 fromStorage 兜底任意损坏值，绝不因它把整次读取打进 catch。
        glassQuality: GlassQuality.fromStorage(map['glassQuality']),
        // 捕获 DPR 上限：旧存档没有这个键，回落到 2x 无损提速档。
        captureDprCap: CaptureDprCap.fromStorage(map['captureDprCap']),
        searchOrder: SearchOrder.fromStorage(map['searchOrder']),
        searchTime: SearchTime.fromStorage(map['searchTime']),
        searchScope: SearchScope.fromStorage(map['searchScope']),
        // 历史上限做范围钳制，损坏值不会让列表失控。
        searchHistoryLimit: _clampHistoryLimit(map['searchHistoryLimit']),
        autoCompleteQuery: map['autoCompleteQuery'] is bool
            ? map['autoCompleteQuery'] as bool
            : true,
        searchDirectWhenId: map['searchDirectWhenId'] is bool
            ? map['searchDirectWhenId'] as bool
            : true,
        // 新增项：旧存档缺键时全部回落到安全默认值，损坏值经各自的
        // fromStorage clamp，绝不因它们把整次读取打进 catch。
        gifAutoPlay: map['gifAutoPlay'] is bool
            ? map['gifAutoPlay'] as bool
            : true,
        glassTuning: GlassTuning.fromStorage(map['glassTuning']),
        readerPrefetch: _clampInt(map['readerPrefetch'], 0, 8, 3),
        downloadConcurrency: _clampInt(map['downloadConcurrency'], 1, 16, 2),
        cardDensity: _clampInt(map['cardDensity'], 0, 2, 0),
        animationScale: _clampDouble(map['animationScale'], 0.25, 2.0, 1.0),
        pageCacheLimitMb: _clampInt(map['pageCacheLimitMb'], 16, 512, 96),
      );
    } catch (_) {
      return AppSettings.defaults;
    }
  }

  /// 写设置；失败静默（不因为存档失败打断使用）。
  Future<void> write(AppSettings settings) async {
    final file = await _file();
    if (file == null) return;
    final payload = jsonEncode(<String, dynamic>{
      'themeMode': _themeModeName(settings.themeMode),
      'language': settings.language.storageName,
      'searchHistory': settings.searchHistory,
      'jwtToken': settings.jwtToken,
      'avs': settings.avs,
      'memberInfo': settings.memberInfo,
      // 存储键用 glassEnabled（见 read 里的注释），与旧版 liquidGlass 隔离。
      'glassEnabled': settings.liquidGlass,
      // 玻璃品质档（standard 省电 / ultra 完整）。
      'glassQuality': settings.glassQuality.storageName,
      // 背景捕获 DPR 上限（无损提速）。
      'captureDprCap': settings.captureDprCap.storageName,
      'searchOrder': settings.searchOrder.storageName,
      'searchTime': settings.searchTime.storageName,
      'searchScope': settings.searchScope.storageName,
      'searchHistoryLimit': settings.searchHistoryLimit,
      'autoCompleteQuery': settings.autoCompleteQuery,
      'searchDirectWhenId': settings.searchDirectWhenId,
      // 新增可调参数（见各字段注释）。
      'gifAutoPlay': settings.gifAutoPlay,
      'glassTuning': settings.glassTuning.toStorage(),
      'readerPrefetch': settings.readerPrefetch,
      'downloadConcurrency': settings.downloadConcurrency,
      'cardDensity': settings.cardDensity,
      'animationScale': settings.animationScale,
      'pageCacheLimitMb': settings.pageCacheLimitMb,
    });
    try {
      // 先写临时文件再改名，避免进程被杀时留下半个 JSON。
      final tmp = File('${file.path}.tmp');
      await tmp.writeAsString(payload, flush: true);
      await tmp.rename(file.path);
    } catch (_) {
      // 忽略
    }
  }

  Future<File?> _file() async {
    final dir = await _ensureDirectory();
    if (dir == null) return null;
    return File('${dir.path}${Platform.pathSeparator}$fileName');
  }

  Future<Directory?> _ensureDirectory() async {
    try {
      final dir = directory ?? await getApplicationSupportDirectory();
      if (!await dir.exists()) await dir.create(recursive: true);
      return dir;
    } catch (_) {
      return null; // 没有存储目录时退化为纯内存
    }
  }

  static String _themeModeName(JmThemeMode mode) => mode.storageName;

  static JmThemeMode _themeModeFrom(Object? value) =>
      JmThemeMode.fromStorage(value);

  /// 搜索历史上限允许的最小值 / 最大值（设置页滑块共用）。
  static const int minSearchHistoryLimit = 1;
  static const int maxSearchHistoryLimit = 50;

  static int _clampHistoryLimit(Object? value) {
    if (value is int) {
      return value.clamp(minSearchHistoryLimit, maxSearchHistoryLimit);
    }
    if (value is num) {
      return value.toInt().clamp(minSearchHistoryLimit, maxSearchHistoryLimit);
    }
    return 12;
  }

  static int _clampInt(Object? value, int min, int max, int fallback) {
    if (value is int) return value.clamp(min, max);
    if (value is num) return value.toInt().clamp(min, max);
    return fallback;
  }

  static double _clampDouble(Object? value, double min, double max,
      double fallback) {
    if (value is num) {
      final d = value.toDouble();
      if (!d.isFinite) return fallback;
      return d.clamp(min, max);
    }
    return fallback;
  }
}
