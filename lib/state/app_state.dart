import 'dart:async';

// 状态层不依赖 Material：只需要 widgets 层的 ChangeNotifier 与 BuildContext。
import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../core/chapter_cache.dart';
import '../core/content_block.dart' as content_block;
import '../core/gateway_client.dart';
import '../core/album_layout.dart';
import '../core/history_store.dart';
import '../core/favorite_folder_store.dart';
import '../core/local_favorite_store.dart';
import '../data/models.dart' show AlbumSummary;
import '../core/language.dart';
import '../core/settings_store.dart';
import '../core/theme_mode.dart';

/// 全局状态：网关客户端、线路测速、主题模式、图片 CDN、搜索历史。
class AppState extends ChangeNotifier {
  AppState({
    GatewayClient? client,
    SettingsStore? settings,
    HistoryStore? history,
    FavoriteFolderStore? favoriteFolders,
    LocalFavoriteStore? localFavorites,
  }) : client = client ?? GatewayClient(),
       settings = settings ?? SettingsStore(),
       historyStore = history ?? HistoryStore(),
       favoriteFolderStore = favoriteFolders ?? FavoriteFolderStore(),
       localFavoriteStore = localFavorites ?? LocalFavoriteStore() {
    // 服务端 401：登录态失效，清存档并刷新 UI。
    this.client.onAuthExpired = _onAuthExpired;
  }

  final GatewayClient client;

  /// 设置持久化（主题、搜索历史）。
  final SettingsStore settings;

  /// 本地浏览历史持久化（纯本地，不上传）。
  final HistoryStore historyStore;

  /// 本地收藏分组持久化（纯本地，不上传）。
  final FavoriteFolderStore favoriteFolderStore;

  /// 本地收藏持久化（纯本地；登录后可手动同步到云端）。
  final LocalFavoriteStore localFavoriteStore;

  /// 章节页列表缓存：重复进入同一章不再等接口。
  late final ChapterCache chapters = ChapterCache(fetch: client.comicRead);

  /// 启动页展示的线路数量。
  static const int lineCount = 4;

  JmThemeMode _themeMode = JmThemeMode.system;

  /// 界面语言（默认跟随系统）。
  JmLanguage _language = JmLanguage.system;
  // 完整玻璃默认开启；设置页的「低性能模式」打开时会切到省电档。
  bool _liquidGlass = true;
  AlbumLayout _albumLayout = AlbumLayout.list;
  bool _ready = false;
  String? _error;

  List<String> _lines = const <String>[];
  final Map<String, LineProbe> _probes = <String, LineProbe>{};
  bool _probing = false;
  String? _selectedHost;

  final List<String> _searchHistory = <String>[];

  /// 内容屏蔽规则：命中的标签/作者不展示。
  final List<String> _blockedTags = <String>[];
  final List<String> _blockedAuthors = <String>[];

  /// 评论屏蔽词：评论正文含其中任一条就不展示。
  final List<String> _blockedCommentWords = <String>[];

  /// 本地浏览历史（最近阅读在前）。纯本地，未登录也记录。
  final List<HistoryEntry> _history = <HistoryEntry>[];

  /// 本地自定义收藏分组 + 作品归属（纯本地）。
  List<LocalFavoriteFolder> _favFolders = <LocalFavoriteFolder>[];
  Map<String, String> _favAssignments = <String, String>{};

  /// 本地收藏（最近收藏在前）。
  List<LocalFavorite> _localFavorites = <LocalFavorite>[];

  /// 已经读过存档。读完之前不写盘，避免把用户刚改的值覆盖掉。
  bool _restored = false;
  bool _dirty = false;
  bool _writing = false;
  bool _pendingWrite = false;
  bool _disposed = false;

  JmThemeMode get themeMode => _themeMode;

  /// 界面语言。
  JmLanguage get language => _language;

  /// 是否使用完整玻璃（默认 true；设置页「低性能模式」打开时为 false，
  /// 此时应用根会渲染省电档玻璃，而不是彻底关闭玻璃）。
  bool get liquidGlass => _liquidGlass;

  /// 漫画列表全局布局偏好。
  AlbumLayout get albumLayout => _albumLayout;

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
  Map<String, LineProbe> get probes =>
      Map<String, LineProbe>.unmodifiable(_probes);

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

  /// 被屏蔽的标签（只读视图）。
  List<String> get blockedTags => List<String>.unmodifiable(_blockedTags);

  /// 被屏蔽的作者（只读视图）。
  List<String> get blockedAuthors => List<String>.unmodifiable(_blockedAuthors);

  /// 评论屏蔽词（只读视图）。
  List<String> get blockedCommentWords =>
      List<String>.unmodifiable(_blockedCommentWords);

  /// 本地浏览历史（最近阅读在前）。
  List<HistoryEntry> get history => List<HistoryEntry>.unmodifiable(_history);

  /// 本地自定义收藏分组（按创建时间排序）。
  List<LocalFavoriteFolder> get favoriteFolders =>
      List<LocalFavoriteFolder>.unmodifiable(_favFolders);

  /// 某部作品归属的本地分组 ID；未分组返回 null。
  String? folderOf(String albumId) => _favAssignments[albumId];

  /// 本地收藏（最近收藏在前）。
  List<LocalFavorite> get localFavorites =>
      List<LocalFavorite>.unmodifiable(_localFavorites);

  /// 是否已收藏（本地）。
  bool isFavorite(String albumId) =>
      _localFavorites.any((f) => f.id == albumId);

  /// 列表作品是否命中屏蔽规则（标签 / 作者 / 标题）。
  bool isAlbumBlocked({
    required Iterable<String> tags,
    required String author,
    String title = '',
  }) => content_block.isAlbumBlocked(
    blockedTags: _blockedTags,
    blockedAuthors: _blockedAuthors,
    tags: tags,
    author: author,
    title: title,
  );

  /// 详情作品是否命中屏蔽规则（作者是列表）。
  bool isDetailBlocked({
    required Iterable<String> tags,
    required Iterable<String> authors,
    String title = '',
  }) => content_block.isAlbumBlocked(
    blockedTags: _blockedTags,
    blockedAuthors: _blockedAuthors,
    tags: tags,
    authors: authors,
    title: title,
  );

  /// 详情作品命中的第一个屏蔽词（原样），未命中返回 null。
  ///
  /// 用于 JM 号直达时的「命中屏蔽词，仍要查看吗」提示；与 [isDetailBlocked]
  /// 使用同一套匹配规则。
  String? matchedBlockTermForDetail({
    required Iterable<String> tags,
    required Iterable<String> authors,
    String title = '',
  }) => content_block.findMatchedBlockTerm(
    blockedTags: _blockedTags,
    blockedAuthors: _blockedAuthors,
    tags: tags,
    authors: authors,
    title: title,
  );

  /// 评论正文是否命中评论屏蔽词。
  bool isCommentBlocked(String content) => content_block.isCommentBlocked(
    content: content,
    blockedWords: _blockedCommentWords,
  );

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
    // 设置 / 本地历史 / 本地收藏分组三份存档并行读回，全部读完再继续，
    // 避免异步竞态（测试里尤其明显）。
    final results = await Future.wait<Object?>(<Future<Object?>>[
      settings.read(),
      historyStore.read(),
      favoriteFolderStore.read(),
      localFavoriteStore.read(),
    ]);
    final saved = results[0] as AppSettings;
    if (_disposed) return;
    _history
      ..clear()
      ..addAll(results[1] as List<HistoryEntry>);
    final folderData = results[2] as FavoriteFolderData;
    _favFolders = List<LocalFavoriteFolder>.of(folderData.folders);
    _favAssignments = Map<String, String>.of(folderData.assignments);
    _localFavorites = List<LocalFavorite>.of(results[3] as List<LocalFavorite>);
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
      _albumLayout = saved.albumLayout;
      _searchHistory
        ..clear()
        ..addAll(saved.searchHistory);
      _blockedTags
        ..clear()
        ..addAll(saved.blockedTags);
      _blockedAuthors
        ..clear()
        ..addAll(saved.blockedAuthors);
      _blockedCommentWords
        ..clear()
        ..addAll(saved.blockedCommentWords);
      content_block.ContentBlockRules.instance.replace(
        tags: _blockedTags,
        authors: _blockedAuthors,
      );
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

  /// 切换完整玻璃 / 省电档。默认 true；设置页的「低性能模式」打开时会传
  /// false，应用根此时渲染 standard 省电档（关色散与局部磨砂）。
  void setLiquidGlass(bool enabled) {
    if (_liquidGlass == enabled) return;
    _liquidGlass = enabled;
    _dirty = true;
    notifyListeners();
    unawaited(_persist());
  }

  /// 切换漫画列表布局偏好（搜索 / 每周 / 收藏共用），立即生效并落盘。
  void setAlbumLayout(AlbumLayout layout) {
    if (_albumLayout == layout) return;
    _albumLayout = layout;
    _dirty = true;
    notifyListeners();
    unawaited(_persist());
  }

  void addSearchHistory(String keyword) {
    final trimmed = keyword.trim();
    if (trimmed.isEmpty) return;
    _searchHistory.remove(trimmed);
    _searchHistory.insert(0, trimmed);
    if (_searchHistory.length > 12) _searchHistory.removeLast();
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

  // ------------------------------------------------------------ 内容屏蔽

  void addBlockedTag(String tag) {
    final value = tag.trim();
    if (value.isEmpty || _blockedTags.contains(value)) return;
    _blockedTags.add(value);
    _dirty = true;
    notifyListeners();
    unawaited(_persist());
  }

  void removeBlockedTag(String tag) {
    if (!_blockedTags.remove(tag)) return;
    _dirty = true;
    notifyListeners();
    unawaited(_persist());
  }

  void addBlockedAuthor(String author) {
    final value = author.trim();
    if (value.isEmpty || _blockedAuthors.contains(value)) return;
    _blockedAuthors.add(value);
    _dirty = true;
    notifyListeners();
    unawaited(_persist());
  }

  void removeBlockedAuthor(String author) {
    if (!_blockedAuthors.remove(author)) return;
    _dirty = true;
    notifyListeners();
    unawaited(_persist());
  }

  void addBlockedCommentWord(String word) {
    final value = word.trim();
    if (value.isEmpty || _blockedCommentWords.contains(value)) return;
    _blockedCommentWords.add(value);
    _dirty = true;
    notifyListeners();
    unawaited(_persist());
  }

  void removeBlockedCommentWord(String word) {
    if (!_blockedCommentWords.remove(word)) return;
    _dirty = true;
    notifyListeners();
    unawaited(_persist());
  }

  // ------------------------------------------------------------ 本地浏览历史

  /// 记录一次阅读（本地保存，未登录也记录；同一作品只保留最新一条）。
  void recordHistory({
    required String id,
    required String name,
    String author = '',
    List<String> tags = const <String>[],
  }) {
    final albumId = id.trim();
    if (albumId.isEmpty) return;
    _history.removeWhere((e) => e.id == albumId);
    _history.insert(
      0,
      HistoryEntry(
        id: albumId,
        name: name.trim(),
        author: author.trim(),
        viewedAt: DateTime.now().millisecondsSinceEpoch,
        tags: List<String>.of(tags),
      ),
    );
    if (_history.length > HistoryStore.maxEntries) {
      _history.removeRange(HistoryStore.maxEntries, _history.length);
    }
    notifyListeners();
    unawaited(historyStore.write(_history));
  }

  /// 补上某条历史记录的标签快照（用于本地搜索），不改变阅读时间。
  void updateHistoryTags(String albumId, List<String> tags) {
    if (tags.isEmpty) return;
    final index = _history.indexWhere((e) => e.id == albumId);
    if (index < 0) return;
    if (_history[index].tags.isNotEmpty) return;
    _history[index] = _history[index].withTags(List<String>.of(tags));
    notifyListeners();
    unawaited(historyStore.write(_history));
  }

  /// 清空本地浏览历史。
  void clearHistory() {
    if (_history.isEmpty) return;
    _history.clear();
    notifyListeners();
    unawaited(historyStore.write(_history));
  }

  // ------------------------------------------------------------ 本地收藏分组

  /// 新建本地分组，返回新分组（空名忽略）。
  LocalFavoriteFolder? createFavoriteFolder(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return null;
    final now = DateTime.now().millisecondsSinceEpoch;
    final folder = LocalFavoriteFolder(
      id: 'f$now${_favFolders.length}',
      name: trimmed,
      createdAt: now,
    );
    _favFolders = <LocalFavoriteFolder>[..._favFolders, folder];
    notifyListeners();
    unawaited(_persistFavoriteFolders());
    return folder;
  }

  /// 重命名本地分组。
  void renameFavoriteFolder(String folderId, String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    final index = _favFolders.indexWhere((f) => f.id == folderId);
    if (index < 0) return;
    final old = _favFolders[index];
    _favFolders = <LocalFavoriteFolder>[
      for (final folder in _favFolders)
        folder.id == folderId
            ? LocalFavoriteFolder(
                id: old.id,
                name: trimmed,
                createdAt: old.createdAt,
              )
            : folder,
    ];
    notifyListeners();
    unawaited(_persistFavoriteFolders());
  }

  /// 删除本地分组；组内作品回到「未分组」，不会影响服务端收藏本身。
  void deleteFavoriteFolder(String folderId) {
    if (!_favFolders.any((f) => f.id == folderId)) return;
    _favFolders = _favFolders
        .where((f) => f.id != folderId)
        .toList(growable: false);
    _favAssignments = <String, String>{
      for (final entry in _favAssignments.entries)
        if (entry.value != folderId) entry.key: entry.value,
    };
    notifyListeners();
    unawaited(_persistFavoriteFolders());
  }

  /// 把作品放进某个本地分组；[folderId] 为 null 表示移出分组。
  void setAlbumFolder(String albumId, String? folderId) {
    final id = albumId.trim();
    if (id.isEmpty) return;
    final next = <String, String>{..._favAssignments};
    if (folderId == null || folderId.isEmpty) {
      if (!next.containsKey(id)) return;
      next.remove(id);
    } else {
      if (next[id] == folderId) return;
      // 只允许归到已存在的组（避免脏数据）。
      if (!_favFolders.any((f) => f.id == folderId)) return;
      next[id] = folderId;
    }
    _favAssignments = next;
    notifyListeners();
    unawaited(_persistFavoriteFolders());
  }

  Future<void> _persistFavoriteFolders() => favoriteFolderStore.write(
    FavoriteFolderData(
      folders: List<LocalFavoriteFolder>.of(_favFolders),
      assignments: Map<String, String>.of(_favAssignments),
    ),
  );

  // ------------------------------------------------------------ 本地收藏

  /// 切换收藏（本地）。返回切换后是否为「已收藏」。
  bool toggleLocalFavorite(AlbumSummary album) {
    final id = album.id.trim();
    if (id.isEmpty) return false;
    if (isFavorite(id)) {
      // 取消收藏顺带清掉它的本地分组归属（统一走 removeLocalFavorite）。
      removeLocalFavorite(id);
      return false;
    }
    _localFavorites = <LocalFavorite>[
      LocalFavorite.fromSummary(album),
      ..._localFavorites,
    ];
    notifyListeners();
    unawaited(localFavoriteStore.write(_localFavorites));
    return true;
  }

  /// 取消本地收藏（不存在时返回 false）。
  bool removeLocalFavorite(String albumId) {
    final id = albumId.trim();
    if (id.isEmpty) return false;
    if (!_localFavorites.any((f) => f.id == id)) return false;
    _localFavorites = _localFavorites
        .where((f) => f.id != id)
        .toList(growable: false);
    // 取消收藏顺带清掉它的本地分组归属。
    if (_favAssignments.containsKey(id)) {
      final next = <String, String>{..._favAssignments}..remove(id);
      _favAssignments = next;
      unawaited(_persistFavoriteFolders());
    }
    notifyListeners();
    unawaited(localFavoriteStore.write(_localFavorites));
    return true;
  }

  /// 标记若干本地收藏已上报云端（同步后调用）。
  void markFavoritesSynced(Iterable<String> ids) {
    final set = ids.toSet();
    if (set.isEmpty) return;
    var changed = false;
    _localFavorites = <LocalFavorite>[
      for (final item in _localFavorites)
        if (set.contains(item.id) && !item.synced)
          (() {
            changed = true;
            return item.copyWith(synced: true);
          })()
        else
          item,
    ];
    if (!changed) return;
    notifyListeners();
    unawaited(localFavoriteStore.write(_localFavorites));
  }

  /// 写盘：合并短时间内的多次修改，避免重复 IO。
  Future<void> _persist() async {
    // 同步到全局规则单例，供数据模型解析层过滤（无 context 场景）。
    content_block.ContentBlockRules.instance.replace(
      tags: _blockedTags,
      authors: _blockedAuthors,
    );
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
            blockedTags: List<String>.of(_blockedTags),
            blockedAuthors: List<String>.of(_blockedAuthors),
            blockedCommentWords: List<String>.of(_blockedCommentWords),
            jwtToken: client.jwtToken,
            avs: client.avs,
            memberInfo: client.memberInfo,
            liquidGlass: _liquidGlass,
            albumLayout: _albumLayout,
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
    super.dispose();
  }
}

/// 便捷访问：`context.app`。
extension AppStateContext on BuildContext {
  AppState get app => read<AppState>();
}
