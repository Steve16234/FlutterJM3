import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

import 'pixiv_models.dart';

/// Pixiv 请求异常。
class PixivException implements Exception {
  const PixivException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

/// Pixiv 登录会话。
class PixivSession {
  PixivSession({
    required this.accessToken,
    required this.refreshToken,
    this.userId,
    this.userName,
    this.userAvatar,
    this.expiresIn = 0,
  });

  final String accessToken;
  final String refreshToken;
  final int? userId;
  final String? userName;
  final String? userAvatar;
  final int expiresIn;

  bool get isExpired {
    if (expiresIn <= 0) return false;
    return DateTime.now().isAfter(
      _issuedAt.add(Duration(seconds: expiresIn - 120)),
    );
  }

  final DateTime _issuedAt = DateTime.now();

  Map<String, dynamic> toJson() => <String, dynamic>{
        'accessToken': accessToken,
        'refreshToken': refreshToken,
        'userId': userId,
        'userName': userName,
        'userAvatar': userAvatar,
        'expiresIn': expiresIn,
      };

  factory PixivSession.fromJson(Map<String, dynamic> json) => PixivSession(
        accessToken: (json['accessToken'] as String?) ?? '',
        refreshToken: (json['refreshToken'] as String?) ?? '',
        userId: json['userId'] is int ? json['userId'] as int : null,
        userName: json['userName'] as String?,
        userAvatar: json['userAvatar'] as String?,
        expiresIn: json['expiresIn'] is int ? json['expiresIn'] as int : 0,
      );
}

/// Pixiv 官方 App API 客户端（第三方客户端通用做法，与 venera-miuix 同源）。
///
/// 认证走 refresh_token：用户从浏览器 OAuth 拿到 refresh_token 填进来，
/// 客户端用它换取 access_token 并持久化。所有业务请求带 Bearer。
/// 图片源 host 与画质可在设置里改（i.pximg.net / i.pixiv.re / 自定义）。
class PixivClient {
  PixivClient({http.Client? httpClient, this.imageHost, this.quality = PixivQuality.large})
      : _client = httpClient ?? http.Client();

  final http.Client _client;

  /// 图片源 host（不含 scheme）。null 用官方 i.pximg.net。
  String? imageHost;

  /// 卡片/详情预览画质。下载始终取原图。
  PixivQuality quality;

  PixivSession? _session;

  /// 公开的 Pixiv Android App 客户端凭据（各第三方客户端通用）。
  /// [oauthClientId] 公开给「取得 token 教学」页拼接授权网址使用。
  static const String oauthClientId = 'MOBrBDS8blbauoSck0ZfDbtuzpyT';
  static const String _clientId = oauthClientId;
  static const String _clientSecret = 'lsACyCD94FhDUtGTXi3QzcFE2uU1hqtDaKeqrdwj';

  /// 标准 OAuth 授权网址（浏览器打开 → 登录 → 授权 → 跳转 localhost 带 ?code=）。
  /// redirect_uri 用本机回环，code 直接从地址栏复制即可。
  static const String oauthAuthorizeUrl =
      'https://oauth.secure.pixiv.net/authorize'
      '?client_id=$oauthClientId'
      '&redirect_uri=http%3A%2F%2Flocalhost%3A3124'
      '&response_type=code'
      '&scope=read+write+following+private'
      '&state=jm3plus';
  static const String _userAgent =
      'PixivAndroidApp/5.0.234 (Android 11; Pixel 5)';
  static const String _authHost = 'oauth.secure.pixiv.net';
  static const String _apiHost = 'app-api.pixiv.net';

  /// Pixiv App API 强制的 client hash salt（各第三方客户端通用，pixivpy/pixez 同源）。
  /// X-Client-Hash = md5(RFC3339 时间戳 + 该 salt)；缺失会让 oauth/app-api 直接返回 400。
  static const String _clientHashSalt =
      '28c1fdd170a5204386cb1313c7077b34f83e4aaf4aa829ce78c231e05b0bae2c';

  /// 匿名 AJAX 路线（免登录，借鉴 venera-miuix）：走 www.pixiv.net 的公开端点，
  /// 完全不需要 OAuth token。R-18 / 私人作品会被站方过滤，其余榜单/搜索/详情可读。
  static const String _webHost = 'www.pixiv.net';

  /// www.pixiv.net 的 AJAX 端点必须带 WebKit 形态 UA。
  ///
  /// 权威现量（WallpaperMachine 2026，明确「Browsing needs no account」）：
  /// UA 必须是 `Mozilla/5.0 (...) AppleWebKit/605.1.15 (KHTML, like Gecko) <App>/`。
  /// 关键洞察：pixiv 前置的 Cloudflare 对「登录态 + UA 缺 Mozilla/5.0」回 403 浏览器
  /// 检查页；而**匿名请求用 WebKit 形态 UA 即可通过，无需任何 Cookie**。
  /// 旧代码自作主张种 PHPSESSID Cookie + Chrome Mobile UA，反而可能被判为伪造登录态
  /// 而 302 到首页 HTML（用户截图现象）。改用 cookie-free + WebKit UA 正解。
  static const String _webUserAgent =
      'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 '
      '(KHTML, like Gecko) JM3Plus/1.0';

  /// 匿名 JSON 请求的最小间隔：pixiv/Cloudflare 会对高频请求风控返回首页 HTML。
  /// WallpaperMachine 现量用 350ms；这里留 400ms 更稳。
  static const Duration _webPace = Duration(milliseconds: 400);
  DateTime? _lastWebRequestAt;

  /// 是否处于免登录访客模式。
  bool get isGuest => _guestMode;
  bool _guestMode = false;

  /// 最近一次匿名 AJAX 请求的诊断信息（URL / HTTP 状态 / 响应预览）。
  /// 供 UI 在「找不到作品」时空状态展示，定位是网络、风控还是字段问题。
  String? lastWebDiagnostic;

  // 匿名 AJAX 走 cookie-free（见 _webUserAgent 注释）：不种、不存任何 Cookie。

  bool get loggedIn => _session != null && _session!.accessToken.isNotEmpty;
  PixivSession? get session => _session;

  int? get userId => _session?.userId;

  void restore(PixivSession? session) => _session = session;

  void configure({String? host, PixivQuality? q}) {
    if (host != null) imageHost = host.trim().isEmpty ? null : host.trim();
    if (q != null) quality = q;
  }

  void close() => _client.close();

  /// RFC3339 时间戳（UTC），Pixiv client hash 的输入。
  static String _clientTime() =>
      DateTime.now().toUtc().toIso8601String().replaceFirst(RegExp(r'\.\d+'), '');

  /// X-Client-Hash = md5(time + salt)。Pixiv App API / OAuth 强制要求。
  static String _clientHash(String time) =>
      md5.convert(utf8.encode(time + _clientHashSalt)).toString();

  /// 生成一对 X-Client-Time / X-Client-Hash（每次请求现算，时间不能写死）。
  Map<String, String> get _clientHeaders {
    final t = _clientTime();
    return <String, String>{
      'X-Client-Time': t,
      'X-Client-Hash': _clientHash(t),
    };
  }

  Map<String, String> get _apiHeaders => <String, String>{
        'Authorization': 'Bearer ${_session?.accessToken ?? ''}',
        'User-Agent': _userAgent,
        'App-Version': '5.0.234',
        'Accept-Language': 'zh-CN',
        ..._clientHeaders,
      };

  /// 用 refresh_token 换取 access_token。失败抛 [PixivException]。
  Future<PixivSession> login(String refreshToken) async {
    if (refreshToken.trim().isEmpty) {
      throw const PixivException('refresh_token 不能为空');
    }
    final uri = Uri.https(_authHost, '/auth/token');
    http.Response res;
    try {
      res = await _client
          .post(
            uri,
            headers: <String, String>{
              'User-Agent': _userAgent,
              'Content-Type': 'application/x-www-form-urlencoded',
              ..._clientHeaders,
            },
            body: <String, String>{
              'client_id': _clientId,
              'client_secret': _clientSecret,
              'grant_type': 'refresh_token',
              'refresh_token': refreshToken.trim(),
              'include_policy': 'true',
              'get_secure_url': 'true',
            },
          )
          .timeout(const Duration(seconds: 20));
    } on TimeoutException {
      throw const PixivException('登录超时，请检查网络');
    } catch (e) {
      throw PixivException('登录失败：$e');
    }

    final json = _decode(res.bodyBytes);
    if (res.statusCode >= 400 || json['error'] != null) {
      final msg = json['message'] ?? json['error_description'] ?? 'HTTP ${res.statusCode}';
      throw PixivException('登录失败：$msg', statusCode: res.statusCode);
    }
    final resp = json['response'];
    if (resp is! Map) throw const PixivException('登录响应格式错误');
    final r = resp.cast<String, dynamic>();
    final token = r['access_token'] as String?;
    if (token == null || token.isEmpty) {
      throw const PixivException('登录未返回 access_token');
    }
    final refresh = (r['refresh_token'] as String?) ?? refreshToken.trim();
    final user = r['user'] is Map
        ? (r['user'] as Map).cast<String, dynamic>()
        : const <String, dynamic>{};
    final session = PixivSession(
      accessToken: token,
      refreshToken: refresh,
      userId: user['id'] is int ? user['id'] as int : null,
      userName: user['name'] as String?,
      userAvatar: user['profile_image_url'] as String?,
      expiresIn: r['expires_in'] is int ? r['expires_in'] as int : 0,
    );
    _session = session;
    return session;
  }

  Future<void> logout() async {
    _session = null;
    _guestMode = false;
  }

  /// 进入免登录访客模式（不弹登录、不需要 token）。
  void loginAsGuest() {
    _session = null;
    _guestMode = true;
  }

  // ------------------------------------------------------------------ 匿名 AJAX（免登录）

  /// 匿名 GET www.pixiv.net，cookie-free + WebKit UA（模拟匿名浏览器 XHR）。
  ///
  /// [segments] 为逐段路径（段内好含中文/空格）：走 [Uri.replace] 的 pathSegments
  /// 让每段各自编码一次。若把已 encodeComponent 的词再塞进 [path]，
  /// [Uri.https] 会把 `%` 二次编码成 `%25`，站方收到字面量 `%E5%88%9D...`
  /// 导致「什么都搜不到」——这是之前搜索失效的真正根因。
  ///
  /// 现量（WallpaperMachine 2026）：匿名浏览用 cookie-free + WebKit UA 即可，
  /// 不种/不带任何 Cookie，请求限速 400ms，避免被风控导向首页 HTML。
  Future<Object?> _webGet(
    String path, [
    Map<String, String> query = const <String, String>{},
    List<String>? segments,
  ]) async {
    final uri = segments == null
        ? Uri.https(_webHost, path, query)
        : Uri(scheme: 'https', host: _webHost).replace(
            pathSegments: segments,
            queryParameters: query,
          );

    // cookie-free 匿名请求（WallpaperMachine 现量）：不种、不带任何 Cookie。
    // 只带 WebKit 形态 UA + Referer + 明确 Accept: application/json。
    // 请求间隔限速，避免被风控导向首页 HTML。
    Future<http.Response> doGet() async {
      final now = DateTime.now();
      final last = _lastWebRequestAt;
      if (last != null) {
        final elapsed = now.difference(last);
        if (elapsed < _webPace) {
          await Future<void>.delayed(_webPace - elapsed);
        }
      }
      _lastWebRequestAt = DateTime.now();
      return _client
          .get(
            uri,
            headers: <String, String>{
              'User-Agent': _webUserAgent,
              'Referer': 'https://www.pixiv.net/',
              'Accept': 'application/json',
            },
          )
          .timeout(const Duration(seconds: 20));
    }

    late final http.Response res;
    try {
      res = await doGet();
    } on TimeoutException {
      lastWebDiagnostic = '请求超时：$uri';
      throw const PixivException('请求超时，请检查网络或代理');
    } catch (e) {
      lastWebDiagnostic = '网络错误：$uri → $e';
      throw PixivException('网络错误：$e');
    }
    // 记录响应诊断：HTTP 状态 + 字节数 + 内容预览，供空状态展示定位问题。
    final preview = String.fromCharCodes(res.bodyBytes.take(120)).trim();
    if (res.statusCode >= 400) {
      lastWebDiagnostic =
          'HTTP ${res.statusCode} · ${res.bodyBytes.length} 字节 · $preview';
      throw PixivException('HTTP ${res.statusCode}', statusCode: res.statusCode);
    }

    final decoded = _decodeAny(res.bodyBytes);
    if (decoded == null) {
      // 拿到首页 HTML / Cloudflare 质询页：给出可操作的真实原因。
      // 不重试、不种 Cookie（WallpaperMachine 现量：cookie-free 才是正解）。
      final htmlHint = _looksLikeHtml(preview)
          ? '（被导向 Pixiv 首页/验证页，多为 Cloudflare 拦截此网络出口，'
          '换网络或代理节点通常可解）'
          : '';
      lastWebDiagnostic =
          'HTTP ${res.statusCode} · ${res.bodyBytes.length} 字节 · $preview';
      throw PixivException(
        'Pixiv 未返回 JSON$htmlHint 响应开头：$preview',
      );
    }
    lastWebDiagnostic =
        'HTTP ${res.statusCode} · ${res.bodyBytes.length} 字节 · JSON OK';
    return decoded;
  }

  /// 响应开头是否像 HTML（pixiv 首页 / Cloudflare 质询页）。
  static bool _looksLikeHtml(String preview) {
    final p = preview.toLowerCase();
    return p.contains('<!doctype html') ||
        p.contains('<html') ||
        p.contains('just a moment');
  }

  /// 从 www 的 JSON 信封里取作品列表。
  ///
  /// 榜单：`{"contents":[...]}`。
  /// 搜索（现量 2026-10，借鉴 venera-miuix 实测）：
  ///   `{"error":false,"body":{"illustManga":{"data":[...]}}}`。
  /// 关键修复：站方搜索载荷的作品数组在 `body.illustManga.data`，**不是**
  /// `body.illusts`。旧代码只认后者，导致搜索永远为空（「找不到作品」）。
  List<PixivIllust> _illustsFromWeb(Object? decoded, {bool search = false}) {
    if (decoded is! Map) return const <PixivIllust>[];
    final m = decoded.cast<String, dynamic>();
    // error 字段可能是 bool true / 字符串 'true' / 数字 1，任一都当失败处理。
    final err = m['error'];
    final isError = err == true ||
        (err is String && err.toLowerCase() == 'true') ||
        (err is num && err == 1);
    if (isError) {
      final msg = m['message'];
      throw PixivException('Pixiv: ${msg is String && msg.isNotEmpty ? msg : '请求失败'}');
    }
    final List<dynamic> raw;
    if (search) {
      final body = m['body'];
      if (body is! Map) {
        throw PixivException('Pixiv 搜索响应缺少 body 字段（可能被风控）');
      }
      final bm = body.cast<String, dynamic>();

      // 主路径：body.illustManga.data（现量结构，可能带分页 nextUrl）。
      Object? candidate = bm['illustManga'];
      if (candidate is Map) {
        candidate = candidate.cast<String, dynamic>()['data'];
      }
      // 兼容路径：body.illusts（旧结构 / 部分返回，Map 或 List 都可）。
      candidate ??= bm['illusts'];
      candidate ??= bm['illust'];

      if (candidate is List) {
        raw = candidate;
      } else if (candidate is Map) {
        raw = candidate.values.toList();
      } else {
        throw PixivException('Pixiv 搜索响应缺少作品数组（可能被风控）');
      }
    } else {
      final contents = m['contents'];
      if (contents is! List) {
        throw PixivException('Pixiv 榜单响应缺少 contents（可能被风控或 UA 被拦）');
      }
      raw = contents;
    }
    final items = raw
        .whereType<Map>()
        .map((e) => PixivIllust.fromAjax(e.cast<String, dynamic>()))
        .where((p) => p.pages.isNotEmpty)
        .toList(growable: false);
    // 端点回了作品但全被解析成空 —— 说明字段结构变了，暴露诊断而非静默空。
    if (raw.isNotEmpty && items.isEmpty) {
      throw PixivException('Pixiv 返回 ${raw.length} 条但无法解析出图片（字段结构可能已变）');
    }
    return items;
  }

  /// 匿名榜单（免登录）。mode 用站方口径：daily/weekly/monthly/rookie/original/male/female。
  /// [offset] 即页码（null=第 1 页）；返回 nextOffset 为下一页页码。
  Future<PixivPage<PixivIllust>> guestRanking({
    String mode = 'daily',
    int? offset,
  }) async {
    final page = offset == null || offset < 1 ? 1 : offset;
    final decoded = await _webGet('ranking.php', <String, String>{
      'mode': mode,
      'content': 'illust',
      'format': 'json',
      'p': '$page',
    });
    final items = _illustsFromWeb(decoded);
    return PixivPage<PixivIllust>(items, nextOffset: items.isEmpty ? null : page + 1);
  }

  /// 匿名标签/关键词搜索（免登录）。词走路径段，筛选仅 `order`/`s_mode` 生效。
  /// [offset] 即页码（null=第 1 页）。
  Future<PixivPage<PixivIllust>> guestSearch(
    String word, {
    int? offset,
    String? order,
    String? sMode,
  }) async {
    final trimmed = word.trim();
    if (trimmed.isEmpty) return const PixivPage<PixivIllust>(<PixivIllust>[]);
    final page = offset == null || offset < 1 ? 1 : offset;
    final query = <String, String>{'p': '$page'};
    if (order != null && order.isNotEmpty) query['order'] = order;
    if (sMode != null && sMode.isNotEmpty) query['s_mode'] = sMode;
    // 逐段编码：词里的中文/空格/斜杠都只编码一次，避免双重编码导致搜不到。
    final decoded = await _webGet(
      '',
      query,
      <String>['ajax', 'search', 'artworks', trimmed],
    );
    final items = _illustsFromWeb(decoded, search: true);
    return PixivPage<PixivIllust>(items, nextOffset: items.isEmpty ? null : page + 1);
  }

  /// 匿名推荐（免登录）：用 daily 榜单代替（www 无独立推荐 AJAX）。
  Future<PixivPage<PixivIllust>> guestRecommended({int? offset}) =>
      guestRanking(mode: 'daily', offset: offset);

  /// 匿名作品详情（免登录）。多页作品会补打 `/pages` 拿齐所有原图地址。
  Future<PixivIllust> guestDetail(int id) async {
    final decoded = await _webGet('ajax/illust/$id');
    if (decoded is! Map) throw const PixivException('作品不存在');
    final m = decoded.cast<String, dynamic>();
    final body = m['body'] is Map ? (m['body'] as Map).cast<String, dynamic>() : m;
    var illust = PixivIllust.fromAjax(body);
    final pageCount = _asIntSafe(body['pageCount'] ?? body['illustPageCount']);
    if (pageCount > 1) {
      // 用 /pages 端点取齐每页 urls.original。
      final pagesDecoded = await _webGet('ajax/illust/$id/pages');
      if (pagesDecoded is Map) {
        final pm = pagesDecoded.cast<String, dynamic>();
        final pbody = pm['body'] is Map
            ? (pm['body'] as Map).cast<String, dynamic>()
            : pm;
        final list = pbody['pages'];
        if (list is List) {
          final urls = <String>[];
          for (final p in list) {
            if (p is! Map) continue;
            final u = p['urls'];
            final original = u is Map ? u['original'] : null;
            if (original is String && original.isNotEmpty) {
              urls.add(_ajaxToOriginalPublic(original));
            }
          }
          if (urls.length == pageCount) {
            illust = PixivIllust(
              id: illust.id,
              title: illust.title,
              caption: illust.caption,
              userId: illust.userId,
              userName: illust.userName,
              userAvatar: illust.userAvatar,
              tags: illust.tags,
              totalBookmarks: illust.totalBookmarks,
              totalView: illust.totalView,
              pages: urls,
              r18: illust.r18,
              createTime: illust.createTime,
            );
          }
        }
      }
    }
    return illust;
  }

  static int _asIntSafe(Object? v) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    if (v is String) return int.tryParse(v) ?? 0;
    return 0;
  }

  static String _ajaxToOriginalPublic(String url) {
    var out = url.replaceAllMapped(
      RegExp(r'_(?:master|square)\d+(\.(?:jpg|jpeg|png|webp|gif))'),
      (m) => m.group(1)!,
    );
    if (!RegExp(r'_p\d+\.\w+').hasMatch(out)) {
      final dot = out.lastIndexOf('.');
      if (dot > 0) out = '${out.substring(0, dot)}_p0${out.substring(dot)}';
    }
    return out.replaceFirst('/img-master/', '/img-original/');
  }

  static Object? _decodeAny(List<int> bytes) {
    try {
      return jsonDecode(utf8.decode(bytes, allowMalformed: true));
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, dynamic>> _get(
    String path, [
    Map<String, String> query = const <String, String>{},
  ]) async {
    if (!loggedIn) throw const PixivException('请先登录 Pixiv');
    final uri = Uri.https(_apiHost, path, query);
    late final http.Response res;
    try {
      res = await _client.get(uri, headers: _apiHeaders).timeout(
            const Duration(seconds: 20),
          );
    } on TimeoutException {
      throw const PixivException('请求超时');
    } catch (e) {
      throw PixivException('网络错误：$e');
    }
    final json = _decode(res.bodyBytes);
    if (res.statusCode >= 400 || json['error'] != null) {
      final msg = json['message'] ?? 'HTTP ${res.statusCode}';
      throw PixivException('$msg', statusCode: res.statusCode);
    }
    return json;
  }

  Future<void> _post(String path, Map<String, String> body) async {
    if (!loggedIn) throw const PixivException('请先登录 Pixiv');
    final uri = Uri.https(_apiHost, path);
    late final http.Response res;
    try {
      res = await _client
          .post(uri, headers: _apiHeaders, body: body)
          .timeout(const Duration(seconds: 20));
    } on TimeoutException {
      throw const PixivException('请求超时');
    } catch (e) {
      throw PixivException('网络错误：$e');
    }
    if (res.statusCode >= 400) {
      final json = _decode(res.bodyBytes);
      throw PixivException(
        '${json['message'] ?? 'HTTP ${res.statusCode}'}',
        statusCode: res.statusCode,
      );
    }
  }

  List<PixivIllust> _illustsOf(Map<String, dynamic> json) {
    final list = json['illusts'];
    if (list is! List) return const <PixivIllust>[];
    return list
        .whereType<Map>()
        .map((e) => PixivIllust.fromJson(e.cast<String, dynamic>()))
        .toList(growable: false);
  }

  int? _nextOf(Map<String, dynamic> json) {
    final next = json['next_url'];
    if (next is! String || next.isEmpty) return null;
    final q = Uri.tryParse(next)?.queryParameters['offset'];
    return q == null ? null : int.tryParse(q);
  }

  /// 浏览类请求统一策略：登录态先试官方 App API（带 token，能拿个性化推荐、
  /// 且 Cloudflare 对带票据请求更友好）；一旦抛错或返回空，自动退回匿名 AJAX。
  /// 访客态直接走匿名 AJAX。这样任一条路可用都能显示，不再「整页找不到作品」。
  Future<PixivPage<PixivIllust>> _browse({
    required Future<PixivPage<PixivIllust>> Function() official,
    required Future<PixivPage<PixivIllust>> Function() guest,
  }) async {
    String? officialError;
    if (loggedIn) {
      try {
        final page = await official();
        if (page.items.isNotEmpty) return page;
        officialError = '官方 API 回传空列表';
      } catch (e) {
        // 官方 API 失效（凭据 / 网络 / 风控）——记下真实原因，再回退匿名兜底。
        officialError = e is PixivException ? e.message : '$e';
      }
    }
    try {
      return await guest();
    } on PixivException catch (e) {
      // 匿名路线也失败：合并两条诊断，让用户看到官方 API 的真正错误。
      if (officialError != null && officialError.isNotEmpty) {
        lastWebDiagnostic = '官方 API：$officialError ｜ 匿名：${e.message}';
      }
      rethrow;
    }
  }

  /// 推荐插画（瀑布流首页）。登录态优先官方 API，失败回退日榜 AJAX。
  Future<PixivPage<PixivIllust>> recommended({int? offset}) => _browse(
        official: () async {
          final json = await _get('/v1/illust/recommended', <String, String>{
            'content_type': 'illust',
            'include_ranking_illusts': 'true',
            if (offset != null) 'offset': '$offset',
          });
          return PixivPage<PixivIllust>(_illustsOf(json), nextOffset: _nextOf(json));
        },
        guest: () => guestRecommended(offset: offset),
      );

  /// 榜单。day / week / month / rookie / original / day_male / day_female。
  Future<PixivPage<PixivIllust>> ranking({
    String mode = 'day',
    int? offset,
  }) {
    const webModes = <String, String>{
      'day': 'daily',
      'week': 'weekly',
      'month': 'monthly',
      'rookie': 'rookie',
      'original': 'original',
      'day_male': 'male',
      'day_female': 'female',
    };
    return _browse(
      official: () async {
        final json = await _get('/v1/illust/ranking', <String, String>{
          'mode': mode,
          if (offset != null) 'offset': '$offset',
        });
        return PixivPage<PixivIllust>(_illustsOf(json), nextOffset: _nextOf(json));
      },
      guest: () => guestRanking(mode: webModes[mode] ?? mode, offset: offset),
    );
  }

  /// 搜索插画。登录态优先官方 API，失败回退匿名 AJAX（词逐段编码）。
  Future<PixivPage<PixivIllust>> search(
    String word, {
    int? offset,
    String target = 'partial_match_for_tags',
    String sort = 'date_desc',
  }) =>
      _browse(
        official: () async {
          final json = await _get('/v1/search/illust', <String, String>{
            'word': word,
            'search_target': target,
            'sort': sort,
            if (offset != null) 'offset': '$offset',
          });
          return PixivPage<PixivIllust>(_illustsOf(json), nextOffset: _nextOf(json));
        },
        guest: () => guestSearch(word, offset: offset),
      );

  /// 作品详情。登录态优先官方 API，失败回退匿名 AJAX。
  Future<PixivIllust> detail(int id) async {
    if (loggedIn) {
      try {
        final json = await _get('/v1/illust/detail', <String, String>{
          'illust_id': '$id',
        });
        final illust = json['illust'];
        if (illust is Map) return PixivIllust.fromJson(illust.cast<String, dynamic>());
      } catch (_) {
        // 回退匿名路线。
      }
    }
    return guestDetail(id);
  }

  /// 用户作品列表。
  Future<PixivPage<PixivIllust>> userIllusts(int uid, {int? offset}) async {
    final json = await _get('/v1/user/illusts', <String, String>{
      'user_id': '$uid',
      'type': 'illust',
      if (offset != null) 'offset': '$offset',
    });
    return PixivPage<PixivIllust>(_illustsOf(json), nextOffset: _nextOf(json));
  }

  /// 当前登录用户的收藏（公开/私密）。
  Future<PixivPage<PixivIllust>> bookmarks({
    int? userId,
    String restrict = 'public',
    int? offset,
  }) async {
    final uid = userId ?? userId_;
    if (uid == null) throw const PixivException('无法获取当前用户 ID');
    final json = await _get('/v1/user/bookmarks/illust', <String, String>{
      'user_id': '$uid',
      'restrict': restrict,
      if (offset != null) 'offset': '$offset',
    });
    return PixivPage<PixivIllust>(_illustsOf(json), nextOffset: _nextOf(json));
  }

  int? get userId_ => _session?.userId;

  /// 收藏 / 取消收藏（走官方接口，不污染本地数据）。
  Future<void> setBookmark(int id, {required bool add, String restrict = 'public'}) async {
    if (add) {
      await _post('/v1/illust/bookmark/add', <String, String>{
        'illust_id': '$id',
        'restrict': restrict,
      });
    } else {
      await _post('/v1/illust/bookmark/delete', <String, String>{
        'illust_id': '$id',
      });
    }
  }

  /// 关注 / 取消关注画师。
  Future<void> setFollow(int uid, {required bool add, String restrict = 'public'}) async {
    if (add) {
      await _post('/v1/user/follow/add', <String, String>{
        'user_id': '$uid',
        'restrict': restrict,
      });
    } else {
      await _post('/v1/user/follow/delete', <String, String>{
        'user_id': '$uid',
      });
    }
  }

  /// 下载图片字节（原图预览/保存用），带 Pixiv Referer 防盗链。
  ///
  /// 访客模式（免 token）无法访问 `img-original` 原图（403），而详情页
  /// `/ajax/illust/{id}/pages` 返回的正是原图 URL——这是「详情预览全黑、
  /// 下载失败」的根因。这里在拿到 4xx 时自动降级为 `img-master` 大图
  /// （master1200，访客可读），列表缩图一直用 master 所以正常。
  ///
  /// 关键修复（本次）：pixiv / 反代有时对图片请求回 **200 但内容是 HTML**
  /// （登录/风控/验证页）。旧逻辑只看 statusCode 就把 HTML 当图片字节返回，
  /// `instantiateImageCodec` 解码失败 → 详情预览全黑；下载则把 HTML 写进文件
  /// 或转换失败 → 「下载失败」。现在必须校验图片魔数，非图片一律继续降级，
  /// 并在最后给出真实诊断（不再是笼统的失败）。
  Future<Uint8List> fetchBytes(String url) async {
    final first = await _fetchBytesOnce(url);
    if (first != null) return first;

    // 降级候选：原图 → master1200 → 官方 host（若用了反代）→ 官方 master。
    final candidates = <String>[];
    final master = _masterFromOriginal(url);
    if (master != null && master != url) candidates.add(master);
    final official = _withOfficialHost(url);
    if (official != null && official != url) {
      candidates.add(official);
      final officialMaster = _masterFromOriginal(official);
      if (officialMaster != null && officialMaster != url) {
        candidates.add(officialMaster);
      }
    }
    for (final candidate in candidates) {
      final bytes = await _fetchBytesOnce(candidate);
      if (bytes != null) return bytes;
    }

    lastWebDiagnostic = '图片下载失败（原图/大图/官方源均不可用）：$url';
    throw const PixivException('图片无法访问（可能需要登录或换图片源）');
  }

  /// 单次 GET：仅当响应是「真实图片字节」时才返回，否则 null（交给降级）。
  ///
  /// * 4xx/5xx 与 UA 无关，直接判失败，避免无谓重试；
  /// * 200 但非图片（HTML/JSON 验证页）时换一个 UA 再试一次，仍失败才放弃。
  Future<Uint8List?> _fetchBytesOnce(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return null;
    for (final ua in <String>[_userAgent, _webUserAgent]) {
      try {
        final res = await _client
            .get(
              uri,
              headers: <String, String>{
                'User-Agent': ua,
                'Referer': 'https://www.pixiv.net/',
              },
            )
            .timeout(const Duration(seconds: 20));
        if (res.statusCode >= 400) return null;
        final bytes = res.bodyBytes;
        if (bytes.isEmpty) continue;
        // 只擋明確的 HTML/JSON/XML 文字假響應（驗證頁/風控頁）。
        // 其餘二進位一律放行：Pixiv master1200 近來也可能回 AVIF / BMP 等格式，
        // 舊的白名單魔數校驗會誤殺這些合法圖片，正是「第一張能看、第二張開始
        // 全部失敗」「多圖下載只成功一個」的根因（p0 命中列表封面的進程快取
        // 所以能看，p1+ 走真實請求就被誤判）。
        if (!_looksLikeText(bytes)) return bytes;
        // 200 但明顯是文字（驗證頁）：换 UA 再试（部分 host 对 UA 敏感会回验证页）。
      } catch (_) {
        // 网络错误 / 超时：换 UA 或交给降级。
      }
    }
    return null;
  }

  /// 辨識「200 但其實是文字（HTML/JSON/XML 驗證頁）」的假響應。
  ///
  /// 只擋明確的文字開頭，其餘二進位（JPEG/PNG/GIF/WebP/AVIF/BMP/HEIF…）
  /// 一律當圖片放行——白名單式魔數校驗會誤殺 Pixiv 新的 AVIF 大圖，
  /// 造成「第一張能看（快取命中）、後面全部失敗」。
  static bool _looksLikeText(List<int> src) {
    if (src.isEmpty) return true;
    // 跳過 UTF-8 BOM 與前置空白。
    var i = 0;
    if (src.length >= 3 && src[0] == 0xEF && src[1] == 0xBB && src[2] == 0xBF) {
      i = 3;
    }
    while (i < src.length &&
        (src[i] == 0x20 || src[i] == 0x0A || src[i] == 0x0D || src[i] == 0x09)) {
      i++;
    }
    if (i >= src.length) return true;
    final b = src[i];
    // '<' = HTML/XML 標籤；'{' / '[' = JSON。
    if (b == 0x3C || b == 0x7B || b == 0x5B) return true;
    // 純文字 ASCII 開頭（如 "forbidden"）：若前 32 字節都是可列印 ASCII
    // 且完全沒有二進位控制字元，也視為非圖片。
    var printable = 0;
    for (var k = i; k < src.length && k < i + 32; k++) {
      final c = src[k];
      if (c < 0x20 && c != 0x0A && c != 0x0D && c != 0x09) return false;
      if (c >= 0x20 && c < 0x7F) printable++;
    }
    return printable > 16;
  }

  /// 用户设置了自定义反代 host 时，返回官方 `i.pximg.net` 同路径 URL 作为兜底；
  /// 已是官方 host 返回 null。
  static String? _withOfficialHost(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.host == 'i.pximg.net') return null;
    return uri.replace(host: 'i.pximg.net', port: 443).toString();
  }

  /// 把 `img-original/..._p0.jpg` 转为访客可读的 `img-master/..._p0_master1200.jpg`。
  static String? _masterFromOriginal(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null) return null;
    var path = uri.path;
    if (!path.contains('/img-original/')) return null;
    path = path.replaceFirst('/img-original/', '/img-master/');
    final dot = path.lastIndexOf('.');
    if (dot <= 0) return null;
    path = '${path.substring(0, dot)}_master1200${path.substring(dot)}';
    return uri.replace(path: path).toString();
  }

  static Map<String, dynamic> _decode(List<int> bytes) {
    try {
      final decoded = jsonDecode(utf8.decode(bytes, allowMalformed: true));
      return decoded is Map ? decoded.cast<String, dynamic>() : <String, dynamic>{};
    } catch (_) {
      return <String, dynamic>{};
    }
  }
}
