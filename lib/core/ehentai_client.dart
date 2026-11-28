import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' show parse;

import 'ehentai_models.dart';

/// E-Hentai 客戶端：免登入，借鑒 venera-miuix 的 ehentai.js 現量。
///
/// 列表 / 詳情抓 www HTML（EH 官方 api.php 沒有搜索端點）；图片走 showpage /
/// imagedispatch API。所有图片请求带 Referer，否则 403。
class EhClient {
  EhClient({http.Client? httpClient, this.domain = 'e-hentai.org'})
      : _client = httpClient ?? http.Client();

  final http.Client _client;

  /// e-hentai.org（主站，免登入）或 exhentai.org（需 cookie，默认不用）。
  String domain;

  String get baseUrl => 'https://$domain';
  String get apiUrl =>
      domain.contains('exhentai') ? 'https://exhentai.org/api.php' : 'https://api.e-hentai.org/api.php';

  static const String _ua =
      'Mozilla/5.0 (Linux; Android 13; Pixel 7) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/124.0.0.0 Mobile Safari/537.36';

  Map<String, String> get _webHeaders => <String, String>{
        'User-Agent': _ua,
        'Accept-Language': 'zh-CN,zh;q=0.9,en;q=0.8',
      };

  /// 最近一次請求診斷（URL + 狀態 + 回應開頭），空狀態時顯示。
  String? lastWebDiagnostic;

  void close() => _client.close();

  Future<http.Response> _get(String url,
      {Map<String, String>? headers, Duration timeout = const Duration(seconds: 25)}) async {
    final uri = Uri.parse(url);
    try {
      final res = await _client
          .get(uri, headers: <String, String>{..._webHeaders, ...?headers})
          .timeout(timeout);
      lastWebDiagnostic = 'GET ${uri.path}${uri.query.isEmpty ? '' : '?${uri.query}'} → HTTP ${res.statusCode}, ${res.bodyBytes.length}B';
      return res;
    } on TimeoutException {
      throw const EhException('請求超時，請檢查網絡或代理');
    } catch (e) {
      throw EhException('網絡錯誤：$e');
    }
  }

  Future<http.Response> _postJson(String url, Object body) async {
    try {
      final res = await _client
          .post(
            Uri.parse(url),
            headers: <String, String>{
              ..._webHeaders,
              'Content-Type': 'application/json',
              'Referer': '$baseUrl/',
            },
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 25));
      lastWebDiagnostic = 'POST api.php → HTTP ${res.statusCode}, ${res.bodyBytes.length}B';
      return res;
    } on TimeoutException {
      throw const EhException('API 請求超時');
    } catch (e) {
      throw EhException('API 網絡錯誤：$e');
    }
  }

  /// 抓 EH 列表頁並解析畫廊。url 為完整列表 URL。
  Future<EhPage<EhGallery>> _galleries(String url, {int page = 0}) async {
    final res = await _get(url);
    if (res.statusCode != 200) {
      throw EhException('HTTP ${res.statusCode}', statusCode: res.statusCode);
    }
    final text = utf8.decode(res.bodyBytes, allowMalformed: true);
    if (text.trim().isEmpty) {
      throw const EhException('EH 返回空頁面（可能需要 cookie 或 IP 被限制）');
    }
    if (text.trimLeft()[0] != '<') {
      if (text.toLowerCase().contains('banned') || text.toLowerCase().contains('ip')) {
        throw const EhException('你的 IP 被 EH 限制訪問');
      }
      throw const EhException('EH 未返回 HTML（可能是驗證頁）');
    }
    final doc = parse(text);
    final items = <EhGallery>[];

    // 精簡/緊湊/擴展模式：所有模式共通的是「含 /g/ 連結的列」。
    // 用 a[href*="/g/"] 定位，周圍 td 取封面 / 標題 / 頁數 / 分類。
    for (final a in doc.querySelectorAll('a[href*="/g/"]')) {
      final href = a.attributes['href'] ?? '';
      final m = RegExp(r'/g/(\d+)/([0-9a-f]+)/').firstMatch(href);
      if (m == null) continue;
      final gid = m.group(1)!;
      final token = m.group(2)!;
      final title = a.text.trim();
      if (title.isEmpty) continue;
      if (items.any((g) => g.gid == gid && g.token == token)) continue;

      // 向上找到 <tr> 列容器，從中取封面 / 頁數 / 分類。
      dom.Element? row = a.parent;
      while (row != null && row.localName != 'tr') {
        row = row.parent;
      }
      final scope = row ?? a.parent!;

      String cover = '';
      final img = scope.querySelector('img[src*="ehgt"], img[data-src*="ehgt"], img[src*="exhentai"], img[data-src*="exhentai"]') ??
          scope.querySelector('img');
      if (img != null) {
        cover = img.attributes['data-src'] ?? img.attributes['src'] ?? '';
      }

      var pages = 0;
      final pageMatch = RegExp(r'(\d+)\s*pages?', caseSensitive: false).firstMatch(scope.text);
      if (pageMatch != null) pages = int.tryParse(pageMatch.group(1) ?? '') ?? 0;

      var category = '';
      final catEl = scope.querySelector('.glcat, .cs, td[class*="glcat"]');
      if (catEl != null) category = catEl.text.trim();
      if (category.isEmpty) {
        // 精簡模式：分類在列首個 td。
        final firstTd = scope.querySelector('td');
        if (firstTd != null) category = firstTd.text.trim();
      }

      final uploader = scope.querySelector('a[href*="/user/"]')?.text.trim() ?? '';

      items.add(EhGallery(
        id: href.startsWith('http') ? href : '$baseUrl$href',
        token: token,
        title: title,
        cover: _fixCover(cover),
        pages: pages,
        category: category,
        uploader: uploader,
        posted: _postedOf(scope.text),
      ));
    }

    if (items.isEmpty && !text.contains('/g/')) {
      throw const EhException('列表解析到 0 項（EH 頁面結構可能已變或觸發驗證）');
    }

    // 是否有下一页：分頁條裡的「Next」連結。
    final hasNext = doc.querySelectorAll('a').any((e) =>
        e.text.trim().toLowerCase().contains('next') ||
        (e.attributes['href'] ?? '').contains('next='));
    return EhPage<EhGallery>(items, nextOffset: hasNext ? page + 1 : null);
  }

  /// 首頁最新（popular 為 EH 的「受歡迎」聚合頁）。
  Future<EhPage<EhGallery>> latest({int page = 0}) =>
      _galleries('$baseUrl/${page == 0 ? '' : '?page=$page'}', page: page);

  /// 排行榜：tl = 15(昨日) / 13(月) / 12(年) / 11(所有)。
  Future<EhPage<EhGallery>> ranking({String tl = '15', int page = 0}) =>
      _galleries('$baseUrl/toplist.php?tl=$tl&p=$page', page: page);

  /// 搜索：category 為要「排除」的分類 bit 集合（venera 語義，默認 0=全部）。
  Future<EhPage<EhGallery>> search(
    String word, {
    int page = 0,
    int fCats = 0,
    int minStars = 0,
    String? language,
  }) {
    var q = word.trim();
    if (language != null && language.isNotEmpty && !q.contains('language:')) {
      q = '$q language:$language';
    }
    final query = <String, String>{
      'f_search': q,
      if (fCats != 0) 'f_cats': '$fCats',
      if (minStars > 0) 'f_srdd': '$minStars',
      if (page > 0) 'page': '$page',
    };
    final uri = Uri.https(domain, '/', query);
    return _galleries(uri.toString(), page: page);
  }

  /// 詳情：抓畫廊頁取標籤與 showkey / mpvkey（图片派發憑證）。
  Future<EhDetail> detail(EhGallery gallery) async {
    final res = await _get('${gallery.id}?hc=1', headers: <String, String>{'Cookie': 'nw=1'});
    if (res.statusCode != 200) {
      throw EhException('HTTP ${res.statusCode}', statusCode: res.statusCode);
    }
    final text = utf8.decode(res.bodyBytes, allowMalformed: true);
    if (text.trim().isEmpty) {
      throw const EhException('詳情頁為空（可能無權限或 IP 受限）');
    }
    final doc = parse(text);

    final tags = <String>[];
    for (final tr in doc.querySelectorAll('#taglist table tr')) {
      final tds = tr.querySelectorAll('td');
      if (tds.length < 2) continue;
      for (final div in tds[1].querySelectorAll('div')) {
        final on = div.querySelector('a[onclick]')?.attributes['onclick'] ?? '';
        final mm = RegExp(r"'(.*?)'").firstMatch(on);
        // EH 的 onclick 裡已是完整標籤（如 'artist:foo'），直接用。
        if (mm != null && mm.group(1)!.isNotEmpty) tags.add(mm.group(1)!);
      }
    }

    // showkey：通常在 <script> 的 var showkey="..."。
    String? showKey;
    final sk = RegExp(r'showkey\s*=\s*"([^"]+)"').firstMatch(text);
    if (sk != null) showKey = sk.group(1);

    // ── 圖片路徑 A（首選）：從詳情 #gdt a 抓每頁 /s/ 連結 ──
    // 現量 EH（EHentai-go 2025/2026 做法）最可靠：GET /s/ 頁 → <img id="img" src>。
    // 不依賴 mpvkey/showkey 的時效性，也不走 imagedispatch 派發。
    final pageUrls = <String>[];
    _collectPageLinks(doc, pageUrls);
    // #gdt 只列第一頁縮圖（通常 20–40 張）；超過時抓 ?p=N 後續分頁。
    final perPage = pageUrls.length;
    if (perPage > 0) {
      final gpc = RegExp(r'Showing\s+1\s*-\s*(\d+)\s+of\s+([\d,]+)\s+images?',
              caseSensitive: false)
          .firstMatch(doc.body?.text ?? '');
      if (gpc != null) {
        final total = int.tryParse((gpc.group(2) ?? '').replaceAll(',', '')) ?? 0;
        if (total > perPage) {
          var p = 1;
          while (pageUrls.length < total && p <= 200) {
            try {
              final pr = await _get('${gallery.id}?p=$p',
                  headers: <String, String>{'Cookie': 'nw=1'});
              if (pr.statusCode != 200) break;
              final pdoc = parse(utf8.decode(pr.bodyBytes, allowMalformed: true));
              final before = pageUrls.length;
              _collectPageLinks(pdoc, pageUrls);
              if (pageUrls.length == before) break;
            } catch (_) {
              break;
            }
            p++;
          }
        }
      }
    }

    // ── 圖片路徑 B（兜底）：mpvkey / imagelist（imagedispatch）──
    var mpvKey = _matchQuoted(text, 'mpvkey');
    final imageKeys = <String>[];
    _parseImageList(text, imageKeys);
    String? mpvApiUrl;
    if ((mpvKey == null || mpvKey.isEmpty || imageKeys.isEmpty) &&
        gallery.gid.isNotEmpty) {
      final mpvUrl = '$baseUrl/mpv/${gallery.gid}/${gallery.token}/';
      try {
        final mpvRes = await _get(mpvUrl,
            headers: <String, String>{'Cookie': 'nw=1'});
        if (mpvRes.statusCode == 200) {
          final mpvText = utf8.decode(mpvRes.bodyBytes, allowMalformed: true);
          mpvKey = _matchQuoted(mpvText, 'mpvkey') ?? mpvKey;
          _parseImageList(mpvText, imageKeys);
          final au = _matchQuoted(mpvText, 'api_url');
          if (au != null && au.contains('http')) mpvApiUrl = au;
        }
      } catch (_) {
        // MPV 頁失敗不致命，已優先用 /s/ 路徑。
      }
    }

    // 詳情頁權威字段補齊畫廊。
    var pages = gallery.pages;
    final pm = RegExp(r'(\d+)\s*pages?', caseSensitive: false).firstMatch(doc.body?.text ?? '');
    if (pm != null) pages = int.tryParse(pm.group(1) ?? '') ?? pages;
    var title = gallery.title;
    final glink = doc.querySelector('.glink, h1');
    if (glink != null && glink.text.trim().isNotEmpty) title = glink.text.trim();
    var cover = gallery.cover;
    final cg = doc.querySelector('#gdt img, .gdtm img');
    if (cg != null) cover = _fixCover(cg.attributes['src'] ?? cover);

    final enriched = gallery.copyWith(
      title: title,
      cover: cover,
      pages: pages,
      tags: tags,
    );
    return EhDetail(
      gallery: enriched,
      tags: tags,
      showKey: showKey,
      mpvKey: mpvKey,
      imageKeys: imageKeys,
      apiUrl: mpvApiUrl,
      pageUrls: pageUrls,
    );
  }

  /// 從詳情/分頁 doc 的 #gdt 收集每頁 /s/ 連結（去重、轉絕對 URL）。
  void _collectPageLinks(dom.Document doc, List<String> out) {
    for (final a in doc.querySelectorAll('#gdt a[href*="/s/"]')) {
      var href = a.attributes['href'] ?? '';
      if (href.isEmpty) continue;
      if (href.startsWith('//')) href = 'https:$href';
      final absolute = href.startsWith('http') ? href : '$baseUrl$href';
      if (!out.contains(absolute)) out.add(absolute);
    }
  }

  /// 從文字中抓 `name="..."` 或 `name='...'` 形式的字串值。
  static String? _matchQuoted(String text, String name) {
    final m = RegExp('$name\\s*=\\s*["\']([^"\']+)["\']').firstMatch(text);
    return m?.group(1);
  }

  /// 解析 imagelist（多頁 imgkey 陣列）並寫入 [out]。
  ///
  /// EH 現行格式：`imagelist = [{k:"..",n:"..",t:".."},...]`（標準 JSON），
  /// 或 key 無引號的 JS 物件字面值 `{k:'..'}` / `{k:".."}`。
  /// 先 jsonDecode 試標準 JSON；失敗或 0 項時再逐個 regex 摳 k 欄位。
  static void _parseImageList(String text, List<String> out) {
    final il = RegExp(r'(?:imagelist|imagekeys)\s*=\s*(\[.*?\])',
            caseSensitive: false, dotAll: true)
        .firstMatch(text);
    if (il == null) return;
    final raw = il.group(1)!;
    try {
      final decoded = jsonDecode(raw) as List;
      for (final e in decoded) {
        if (e is Map) {
          final k = e['k'] ?? e['key'];
          if (k is String) out.add(k);
        } else if (e is String) {
          out.add(e);
        } else if (e is List && e.isNotEmpty) {
          out.add(e.first.toString());
        }
      }
    } catch (_) {}
    if (out.isNotEmpty) return;
    // JS 物件字面值：key 無引號，逐個摳 k:'..' / k:".." / "k":'..'。
    for (final m in RegExp(r'''["']?k["']?\s*:\s*["']([^"']+)["']''')
        .allMatches(raw)) {
      final k = m.group(1);
      if (k != null && k.isNotEmpty) out.add(k);
    }
  }

  /// 取得第 [index] 頁（0-based）的可載入圖片 URL。
  ///
  /// 路徑優先序（現量 EHentai-go 2025/2026 做法）：
  ///   A) /s/ 頁 → `<img id="img" src>`（最可靠，不依賴時效性憑證）；
  ///   B) imagedispatch（mpvkey + imgkey）；
  ///   C) showpage（showkey）。
  /// Referer 統一站台根 `https://e-hentai.org/`——與「封面能載入」完全一致。
  Future<EhImage> imageUrl(EhDetail detail, int index) async {
    final gid = detail.gallery.gid;
    final page = index + 1;

    // 路徑 A：/s/ 頁解析（首選）。
    if (index < detail.pageUrls.length) {
      try {
        return await _imageFromPage(detail.pageUrls[index]);
      } on EhException {
        // 落到下面的 MPV / showpage 兜底。
      }
    }

    // 路徑 B：imagedispatch（mpvkey 模式）。
    if (detail.isMultiPage && index < detail.imageKeys.length) {
      final res = await _postJson(detail.apiUrl ?? apiUrl, <String, dynamic>{
        'method': 'imagedispatch',
        'gid': int.tryParse(gid) ?? gid,
        'imgkey': detail.imageKeys[index],
        'page': page,
        'mpvkey': detail.mpvKey,
        'nl': '1',
      });
      final data = _jsonOf(res);
      final url = data['i']?.toString() ?? '';
      if (url.isEmpty) throw const EhException('imagedispatch 未返回圖片地址');
      return EhImage(
        url: url,
        nextLength: data['s']?.toString(),
      );
    }

    if (detail.showKey == null || detail.showKey!.isEmpty) {
      throw const EhException('缺少 showkey，無法載入原圖（可嘗試重新打開詳情）');
    }
    // showpage 的 imgkey 取第一張縮圖 URL 的第 5 段。
    var thumbUrl = detail.gallery.cover;
    if (thumbUrl.isEmpty) {
      throw const EhException('缺少縮圖地址，無法解析 imgkey');
    }
    final seg = Uri.parse(thumbUrl).pathSegments;
    final imgKey = seg.length > 4 ? seg[4] : '';
    if (imgKey.isEmpty) throw const EhException('無法從縮圖解析 imgkey');

    final res = await _postJson(apiUrl, <String, dynamic>{
      'method': 'showpage',
      'gid': int.tryParse(gid) ?? gid,
      'imgkey': imgKey,
      'page': page,
      'showkey': detail.showKey,
      'nl': '1',
    });
    final data = _jsonOf(res);
    final i3 = data['i3']?.toString() ?? data['i']?.toString() ?? '';
    final srcStart = i3.indexOf('src="');
    if (srcStart < 0) throw const EhException('showpage 未返回圖片地址');
    final url = i3.substring(srcStart + 5, i3.indexOf('"', srcStart + 5));
    if (url.isEmpty) throw const EhException('showpage 圖片地址為空');
    String? nl;
    final i6 = data['i6']?.toString() ?? '';
    final nlMatch = RegExp(r"nl\('(.+?)'\)").firstMatch(i6);
    if (nlMatch != null) nl = nlMatch.group(1);
    return EhImage(url: url, nextLength: nl);
  }

  /// 從單頁 /s/ 頁面解析原圖直鏈：<img id="img" src="...">。
  /// 失敗備鏈：#loadfail 的 onclick="nl('...')" → 給當前 /s/ URL 加 &nl=token。
  Future<EhImage> _imageFromPage(String pageUrl) async {
    final res = await _get(pageUrl, headers: <String, String>{'Cookie': 'nw=1'});
    if (res.statusCode != 200) {
      throw EhException('/s/ 頁 HTTP ${res.statusCode}', statusCode: res.statusCode);
    }
    final doc = parse(utf8.decode(res.bodyBytes, allowMalformed: true));
    var img = doc.querySelector('img#img');
    img ??= doc.querySelector('#img img');
    img ??= doc.querySelector('#img');
    var url = img?.attributes['src'] ?? '';
    if (url.startsWith('//')) url = 'https:$url';
    if (url.isEmpty || url.startsWith('data:')) {
      throw const EhException('/s/ 頁未找到 <img id="img"> 原圖地址');
    }
    final onclick = doc.querySelector('#loadfail')?.attributes['onclick'] ?? '';
    final nlMatch = RegExp(r"nl\('(.+?)'\)").firstMatch(onclick);
    return EhImage(url: url, nextLength: nlMatch?.group(1));
  }

  Map<String, dynamic> _jsonOf(http.Response res) {
    if (res.statusCode != 200) {
      throw EhException('API HTTP ${res.statusCode}', statusCode: res.statusCode);
    }
    try {
      final decoded = jsonDecode(utf8.decode(res.bodyBytes, allowMalformed: true));
      if (decoded is Map) return decoded.cast<String, dynamic>();
    } catch (_) {}
    throw const EhException('API 返回非 JSON（可能觸發驗證）');
  }

  /// 抓取圖片字節（带 Referer 防盜鏈）。EH 的 ehgt.org 直接 GET 會 403。
  ///
  /// 第一路徑用站台根 Referer + 原始 URL，與「封面能載入」完全一致。
  /// 之後再多路徑兜底（去 nl / 換 Referer），任一成功即返回，全部失敗才丟可見錯誤。
  ///
  /// 關鍵：EH/反代可能回 HTTP 200 但內容其實是 HTML 驗證頁。若只看狀態碼
  /// 就把 HTML 當圖片寫進 zip，下載會「假成功」（zip 裡全是壞圖）。這裡
  /// 明確擋掉 HTML/XML 假響應，其餘格式（jpg/png/gif/webp/avif/bmp）放行。
  Future<Uint8List> fetchBytes(String url, {String? referer}) async {
    final primaryRef = referer ?? '$baseUrl/';
    final withoutNl = Uri.tryParse(url)?.replace(
      queryParameters: Map<String, String>.from(
        Uri.parse(url).queryParameters,
      )..remove('nl'),
    );
    final attempts = <({String u, String ref})>[
      (u: url, ref: primaryRef),
      if (withoutNl != null)
        (u: withoutNl.toString(), ref: primaryRef),
      (u: url, ref: '$baseUrl/'),
    ];
    Object? lastError;
    for (final a in attempts) {
      try {
        final res = await _client
            .get(
              Uri.parse(a.u),
              headers: <String, String>{
                ..._webHeaders,
                'Referer': a.ref,
              },
            )
            .timeout(const Duration(seconds: 20));
        final body = res.bodyBytes;
        if (res.statusCode == 200 && body.isNotEmpty && !_isHtml(body)) {
          return body;
        }
        lastError = EhException(
          res.statusCode == 200 && body.isNotEmpty
              ? '圖片返回驗證頁（非圖片內容）'
              : '圖片 HTTP ${res.statusCode}',
          statusCode: res.statusCode,
        );
      } catch (e) {
        lastError = e;
      }
    }
    if (lastError is EhException) throw lastError;
    throw EhException('圖片載入失敗：$lastError');
  }

  /// 辨識「HTTP 200 但其實是 HTML 驗證頁」的假圖片響應。
  /// 只擋明確的 HTML/XML 開頭（跳過 BOM 與前置空白），其餘二進位圖片格式
  /// （jpg/png/gif/webp/avif/bmp 等）一律放行，避免誤傷少見格式。
  static bool _isHtml(Uint8List b) {
    if (b.length < 5) return false;
    var i = 0;
    // UTF-8 BOM
    if (b.length >= 3 && b[0] == 0xEF && b[1] == 0xBB && b[2] == 0xBF) i = 3;
    // 前置空白（空白 / \n / \r / \t）
    while (i < b.length &&
        (b[i] == 0x20 || b[i] == 0x0A || b[i] == 0x0D || b[i] == 0x09)) {
      i++;
    }
    if (i >= b.length || b[i] != 0x3C) return false; // '<'
    // 只有當看起來像標記（<!DOCTYPE / <html / <head / <body / <?xml）才判定。
    var j = i + 1;
    while (j < b.length &&
        (b[j] == 0x21 || b[j] == 0x2F || b[j] == 0x3F || b[j] == 0x20 ||
            (b[j] >= 0x41 && b[j] <= 0x5A) ||
            (b[j] >= 0x61 && b[j] <= 0x7A))) {
      j++;
    }
    final tag = String.fromCharCodes(b, i + 1, j).toLowerCase();
    return tag.startsWith('doctype') ||
        tag.startsWith('html') ||
        tag.startsWith('head') ||
        tag.startsWith('body') ||
        tag.startsWith('xml') ||
        tag.startsWith('script') ||
        tag.startsWith('br') ||
        tag.startsWith('title') ||
        tag.startsWith('meta');
  }

  /// 縮圖/CDN 修正：s.exhentai.org → ehgt.org，補 https。
  String _fixCover(String url) {
    if (url.isEmpty) return url;
    if (url.startsWith('//')) url = 'https:$url';
    if (url.startsWith('data:')) return '';
    return url.replaceFirst('s.exhentai.org', 'ehgt.org');
  }

  /// 從列文字裡抓上傳時間（yyyy-mm-dd HH:mm）。
  String _postedOf(String text) {
    final m = RegExp(r'\d{4}-\d{2}-\d{2}\s+\d{2}:\d{2}').firstMatch(text);
    return m?.group(0) ?? '';
  }
}
