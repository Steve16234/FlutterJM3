// E-Hentai 數據模型（借鑒 venera-miuix 的 ehentai.js 現量）。
//
// EH 的列表 / 詳情都靠抓 www 頁面 HTML 解析，官方 api.php 只提供 metadata
// 與 showpage/showkey 圖片派發，沒有搜索端點，故模型同時容納 HTML 與 API 兩種來源。

/// 一個 EH 畫廊（專輯）。
class EhGallery {
  const EhGallery({
    required this.id,
    required this.token,
    required this.title,
    this.subTitle = '',
    this.cover = '',
    this.pages = 0,
    this.category = '',
    this.rating = 0.0,
    this.uploader = '',
    this.posted = '',
    this.tags = const <String>[],
  });

  /// 畫廊完整 URL（詳情/圖片請求都用它），如 https://e-hentai.org/g/123/abc/ 。
  final String id;

  /// 畫廊 token（URL 第二段）。
  final String token;

  final String title;
  final String subTitle;

  /// 封面圖 URL（ehgt.org / s.exhentai.org 縮圖）。
  final String cover;

  /// 頁數。
  final int pages;

  /// 分類（Doujinshi / Manga / ...）。
  final String category;

  /// 評分 0–5。
  final double rating;

  final String uploader;
  final String posted;
  final List<String> tags;

  /// gid（從 id 解析出的數字 id）。
  String get gid {
    final m = RegExp(r'/g/(\d+)/').firstMatch(id);
    return m?.group(1) ?? '';
  }

  /// 穩定 key。
  String get key => '$gid$token';

  EhGallery copyWith({
    String? title,
    String? cover,
    int? pages,
    String? category,
    double? rating,
    List<String>? tags,
  }) =>
      EhGallery(
        id: id,
        token: token,
        title: title ?? this.title,
        subTitle: subTitle,
        cover: cover ?? this.cover,
        pages: pages ?? this.pages,
        category: category ?? this.category,
        rating: rating ?? this.rating,
        uploader: uploader,
        posted: posted,
        tags: tags ?? this.tags,
      );
}

/// 詳情頁：在畫廊基礎上補封面大圖 / 標籤分組。
class EhDetail {
  EhDetail({
    required this.gallery,
    List<String>? tags,
    this.showKey,
    this.mpvKey,
    this.imageKeys = const <String>[],
    this.apiUrl,
    this.pageUrls = const <String>[],
  }) : tags = tags ?? <String>[];

  final EhGallery gallery;

  /// language:xxx / artist:xxx 等完整標籤。
  final List<String> tags;

  /// 單頁模式 showpage 需要的 showkey（詳情頁 HTML 中提取）。
  final String? showKey;

  /// 多頁模式 imagedispatch 需要的 mpvkey。
  final String? mpvKey;

  /// 多頁模式每頁的 imgkey。
  final List<String> imageKeys;

  /// MPV 頁提供的 imagedispatch 端點（可選），缺省用客戶端預設 apiUrl。
  final String? apiUrl;

  /// 每頁的 /s/{ptoken}/{gid}-{page} 頁面連結（從詳情 #gdt a 解析）。
  /// 這是現量 EH 最可靠的圖片取得路徑：GET /s/ 頁 → <img id="img" src>。
  final List<String> pageUrls;

  /// 是否取得可用的 /s/ 頁連結（優先走此路径）。
  bool get hasPageUrls => pageUrls.isNotEmpty;

  bool get isMultiPage => mpvKey != null && imageKeys.isNotEmpty;
}

/// 一張圖片的最終可載入 URL（含必備 Referer 頭，EH 防盜鏈）。
class EhImage {
  const EhImage({
    required this.url,
    this.referer = 'https://e-hentai.org/',
    this.nextLength,
  });

  final String url;
  final String referer;

  /// showpage 返回的 nl，用于失敗重試換源。
  final String? nextLength;
}

/// 分頁結果。
class EhPage<T> {
  const EhPage(this.items, {this.nextOffset});

  final List<T> items;
  final int? nextOffset;
}

/// EH 異常，UI 用 message 顯示。
class EhException implements Exception {
  const EhException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}
