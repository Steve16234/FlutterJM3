import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'language.dart';
import 'theme_mode.dart';
import 'album_layout.dart';

/// 需要持久化的设置项。
class AppSettings {
  const AppSettings({
    this.themeMode = JmThemeMode.system,
    this.searchHistory = const <String>[],
    this.jwtToken,
    this.avs,
    this.memberInfo,
    this.liquidGlass = true,
    this.language = JmLanguage.system,
    this.blockedTags = const <String>[],
    this.blockedAuthors = const <String>[],
    this.blockedCommentWords = const <String>[],
    this.albumLayout = AlbumLayout.list,
  });

  /// 主题模式（深浅色记忆就靠它）。
  final JmThemeMode themeMode;

  /// 界面语言；默认跟随系统。
  final JmLanguage language;

  /// 是否开启低性能模式。
  ///
  /// 默认关闭（完整玻璃）；打开后液态玻璃切换为省电档（standard：关掉色散与
  /// 局部磨砂），而不是彻底关闭玻璃。Already-saved settings keep their own value.
  final bool liquidGlass;

  /// 搜索历史。
  final List<String> searchHistory;

  /// 被屏蔽的标签：作品含其中任一条就不展示。
  final List<String> blockedTags;

  /// 被屏蔽的作者：作者命中其中任一条就不展示。
  final List<String> blockedAuthors;

  /// 被屏蔽的评论词：评论正文含其中任一条就不展示。
  final List<String> blockedCommentWords;

  /// 漫画列表全局布局偏好（搜索 / 每周 / 收藏等共用）。
  final AlbumLayout albumLayout;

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
    List<String>? blockedTags,
    List<String>? blockedAuthors,
    List<String>? blockedCommentWords,
    String? jwtToken,
    String? avs,
    Map<String, dynamic>? memberInfo,
    bool? liquidGlass,
    AlbumLayout? albumLayout,
    bool clearSession = false,
  }) {
    if (clearSession) {
      return AppSettings(
        themeMode: themeMode ?? this.themeMode,
        language: language ?? this.language,
        searchHistory: searchHistory ?? this.searchHistory,
        blockedTags: blockedTags ?? this.blockedTags,
        blockedAuthors: blockedAuthors ?? this.blockedAuthors,
        blockedCommentWords:
            blockedCommentWords ?? this.blockedCommentWords,
        liquidGlass: liquidGlass ?? this.liquidGlass,
        albumLayout: albumLayout ?? this.albumLayout,
      );
    }
    return AppSettings(
      themeMode: themeMode ?? this.themeMode,
      language: language ?? this.language,
      searchHistory: searchHistory ?? this.searchHistory,
      blockedTags: blockedTags ?? this.blockedTags,
      blockedAuthors: blockedAuthors ?? this.blockedAuthors,
      blockedCommentWords: blockedCommentWords ?? this.blockedCommentWords,
      jwtToken: jwtToken ?? this.jwtToken,
      avs: avs ?? this.avs,
      memberInfo: memberInfo ?? this.memberInfo,
      liquidGlass: liquidGlass ?? this.liquidGlass,
      albumLayout: albumLayout ?? this.albumLayout,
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
        other.albumLayout == albumLayout &&
        _sameList(other.searchHistory, searchHistory) &&
        _sameList(other.blockedTags, blockedTags) &&
        _sameList(other.blockedAuthors, blockedAuthors) &&
        _sameList(other.blockedCommentWords, blockedCommentWords) &&
        _sameJson(other.memberInfo, memberInfo);
  }

  @override
  int get hashCode => Object.hash(
        themeMode,
        language,
        Object.hashAll(searchHistory),
        Object.hashAll(blockedTags),
        Object.hashAll(blockedAuthors),
        Object.hashAll(blockedCommentWords),
        jwtToken,
        avs,
        liquidGlass,
        albumLayout,
        memberInfo == null ? null : jsonEncode(memberInfo),
      );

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
        blockedTags: (map['blockedTags'] as List?)
                ?.whereType<String>()
                .toList(growable: false) ??
            const <String>[],
        blockedAuthors: (map['blockedAuthors'] as List?)
                ?.whereType<String>()
                .toList(growable: false) ??
            const <String>[],
        blockedCommentWords: (map['blockedCommentWords'] as List?)
                ?.whereType<String>()
                .toList(growable: false) ??
            const <String>[],
        jwtToken: map['jwtToken'] as String?,
        avs: map['avs'] as String?,
        memberInfo: member is Map ? member.cast<String, dynamic>() : null,
        // 键名从旧的 liquidGlass 换成 glassEnabled：开关语义已反转为
        // 「低性能模式」，旧存档里的 liquidGlass=false 是「旧版默认关」，
        // 不该让它把新版的默认开启盖掉，换键后自然回落到 true。
        liquidGlass: map['glassEnabled'] as bool? ?? true,
        albumLayout: AlbumLayout.fromStorage(map['albumLayout']),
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
      'blockedTags': settings.blockedTags,
      'blockedAuthors': settings.blockedAuthors,
      'blockedCommentWords': settings.blockedCommentWords,
      'jwtToken': settings.jwtToken,
      'avs': settings.avs,
      'memberInfo': settings.memberInfo,
      // 存储键用 glassEnabled（见 read 里的注释），与旧版 liquidGlass 隔离。
      'glassEnabled': settings.liquidGlass,
      'albumLayout': settings.albumLayout.storageName,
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
}
