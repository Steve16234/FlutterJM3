/// Pixiv 模块的数据模型（纯 Dart，不依赖 Flutter / 组件包）。
///
/// 设计参照 venera-miuix 的「作品页 / 画师页 / 收藏双轨隔离」思路：
/// * 一张插画可能有多页，`pages` 存的是**原始** original 图 URL；
/// * 图片源（i.pximg.net / 反代镜像）与画质（原图/大图/中图）不写死在模型里，
///   显示时由 [pixivImageUrl] 现算——这样改设置后无需重新拉列表。
library;

/// Pixiv 图片画质档。
enum PixivQuality {
  original,
  large,
  medium;

  String get storageName => switch (this) {
        PixivQuality.original => 'original',
        PixivQuality.large => 'large',
        PixivQuality.medium => 'medium',
      };

  static PixivQuality fromStorage(Object? value) => switch (value) {
        'large' => PixivQuality.large,
        'medium' => PixivQuality.medium,
        _ => PixivQuality.original,
      };
}

/// 把 Pixiv 返回的 original 图 URL 按当前图片源与画质转换成可访问的 URL。
///
/// * `imageHost`：为空用官方 `i.pximg.net`；可由设置换成反代镜像（免代理直连）。
/// * 画质变换遵循 Pixiv 的 URL 规则：
///   - 原图：`img-original/.../xxx_p0.jpg`
///   - 大图：`img-master/.../xxx_p0_master1200.jpg`
///   - 中图：`img-master/.../xxx_p0_square1200.jpg`
String pixivImageUrl(
  String original, {
  String? imageHost,
  PixivQuality quality = PixivQuality.original,
}) {
  if (original.isEmpty) return original;
  var uri = Uri.tryParse(original);
  if (uri == null) return original;

  // 换图片源 host（含端口）。
  final host = imageHost?.trim();
  if (host != null && host.isNotEmpty && host != 'i.pximg.net') {
    var h = host;
    var port = uri.port;
    final maybePort = RegExp(r'^(\[[^\]]+\]|[^:]+):(\d+)$').firstMatch(h);
    if (maybePort != null) {
      h = maybePort.group(1)!;
      port = int.tryParse(maybePort.group(2)!) ?? port;
    }
    uri = uri.replace(host: h, port: port);
  }

  if (quality == PixivQuality.original) return uri.toString();

  var path = uri.path;
  final suffix = quality == PixivQuality.large
      ? '_master1200'
      : '_square1200';
  path = path.replaceFirst('/img-original/', '/img-master/');
  // 去掉原图分页后缀里的扩展名，追加大/中图后缀。
  final dot = path.lastIndexOf('.');
  if (dot > 0) {
    path = '${path.substring(0, dot)}$suffix${path.substring(dot)}';
  }
  return uri.replace(path: path).toString();
}

/// 一张 Pixiv 插画（可能含多页）。
class PixivIllust {
  PixivIllust({
    required this.id,
    required this.title,
    this.caption = '',
    this.userId = 0,
    this.userName = '',
    this.userAvatar = '',
    this.tags = const <String>[],
    this.totalBookmarks = 0,
    this.totalView = 0,
    this.pages = const <String>[],
    this.bookmarked = false,
    this.following = false,
    this.ugoira = false,
    this.r18 = false,
    this.createTime = '',
  });

  final int id;
  final String title;
  final String caption;
  final int userId;
  final String userName;
  final String userAvatar;
  final List<String> tags;
  final int totalBookmarks;
  final int totalView;

  /// 各页 original 图 URL（未经图片源/画质转换）。
  final List<String> pages;

  final bool bookmarked;
  final bool following;
  final bool ugoira;
  final bool r18;
  final String createTime;

  int get pageCount => pages.isNotEmpty ? pages.length : 1;

  /// 封面（第一页）original URL。
  String get cover => pages.isNotEmpty ? pages.first : '';

  PixivIllust copyWith({
    bool? bookmarked,
    bool? following,
  }) =>
      PixivIllust(
        id: id,
        title: title,
        caption: caption,
        userId: userId,
        userName: userName,
        userAvatar: userAvatar,
        tags: tags,
        totalBookmarks: totalBookmarks,
        totalView: totalView,
        pages: pages,
        bookmarked: bookmarked ?? this.bookmarked,
        following: following ?? this.following,
        ugoira: ugoira,
        r18: r18,
        createTime: createTime,
      );

  factory PixivIllust.fromJson(Map<String, dynamic> json) {
    final pages = <String>[];
    // 单页图：meta_single_page.original_image_url
    final single = json['meta_single_page'];
    if (single is Map) {
      final url = single['original_image_url'];
      if (url is String && url.isNotEmpty) pages.add(url);
    }
    // 多页图：meta_pages[].image_urls.original
    final metaPages = json['meta_pages'];
    if (metaPages is List) {
      for (final p in metaPages) {
        if (p is! Map) continue;
        final urls = p['image_urls'];
        final url = urls is Map ? urls['original'] : null;
        if (url is String && url.isNotEmpty) pages.add(url);
      }
    }
    // 兜底：image_urls.original（部分接口直接在顶层）
    if (pages.isEmpty) {
      final urls = json['image_urls'];
      final url = urls is Map ? urls['original'] : null;
      if (url is String && url.isNotEmpty) pages.add(url);
    }

    final user = json['user'] is Map
        ? (json['user'] as Map).cast<String, dynamic>()
        : const <String, dynamic>{};
    final tags = <String>[];
    final tagList = json['tags'];
    if (tagList is List) {
      for (final t in tagList) {
        if (t is Map) {
          final name = t['name'] ?? t['translated_name'];
          if (name is String && name.isNotEmpty) tags.add(name);
        } else if (t is String && t.isNotEmpty) {
          tags.add(t);
        }
      }
    }

    return PixivIllust(
      id: _asInt(json['id']),
      title: (json['title'] as String?) ?? '',
      caption: (json['caption'] as String?) ?? '',
      userId: _asInt(user['id']),
      userName: (user['name'] as String?) ?? '',
      userAvatar: (user['profile_image_url'] as String?) ?? '',
      tags: tags,
      totalBookmarks: _asInt(json['total_bookmarks']),
      totalView: _asInt(json['total_view']),
      pages: pages,
      bookmarked: json['is_bookmarked'] == true,
      following: user['is_followed'] == true,
      ugoira: json['type'] == 'ugoira',
      r18: (json['x_restrict'] ?? 0) == 1,
      createTime: (json['create_date'] as String?) ?? '',
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'title': title,
        'caption': caption,
        'userId': userId,
        'userName': userName,
        'userAvatar': userAvatar,
        'tags': tags,
        'totalBookmarks': totalBookmarks,
        'totalView': totalView,
        'pages': pages,
        'bookmarked': bookmarked,
        'following': following,
        'ugoira': ugoira,
        'r18': r18,
        'createTime': createTime,
      };

  /// 解析 www.pixiv.net 匿名 AJAX 端點的作品物件（免登录路线，借鉴 venera）。
  ///
  /// 这些端点返回的字段与 App API 不同：
  /// * 列表（ranking.php?format=json / ajax/search/artworks/词）：每条含
  ///   `id` / `title` / `url`（大图，形如 `..._p0_master1200.jpg`）/ `illust_page_count` /
  ///   `user_name` / `user_id` / `total_bookmarks`；单页图 `url` 直接是图片地址。
  /// * 详情（ajax/illust/{id}）：`illustId`/`illustTitle`/`userName`/`userId`/
  ///   `urls.original`（无 `_p0` 后缀的整图）/ `urls.thumb`/`urls.regular`/
  ///   `pageCount`/`bookmarkCount`/`tags[].tag`。
  ///
  /// 因为 `url` 多为 master1200 预览，这里把它转成 `img-original` 的 original URL，
  /// 以便沿用统一的 [pixivImageUrl] 画质/图片源转换链路。
  factory PixivIllust.fromAjax(Map<String, dynamic> json) {
    final pages = <String>[];

    // 详情形状：urls.original
    final urls = json['urls'];
    if (urls is Map) {
      final original = urls['original'];
      if (original is String && original.isNotEmpty) {
        final count = _asInt(json['pageCount'] ?? json['illustPageCount']);
        final normalized = _ajaxToOriginal(original);
        if (count > 1) {
          // 关键修复：_ajaxToOriginal 已把 urls.original 正规化成带 _p0 的
          // `..._p0.jpg`。若直接拿它当 base 再拼 `_p$i`，会生成 `_p0_p0.jpg`
          // 这类双后缀错误 URL，导致多图页全部 404、只剩单图成功。
          // 先剥掉已有的 _pN 再展开，确保得到干净的 base。
          final noPage = normalized.replaceFirst(
            RegExp(r'_p\d+(?=\.[^.]+$)'),
            '',
          );
          final dot = noPage.lastIndexOf('.');
          final base = dot > 0 ? noPage.substring(0, dot) : noPage;
          final ext = dot > 0 ? noPage.substring(dot) : '.jpg';
          for (var i = 0; i < count; i++) {
            pages.add('${base}_p$i$ext');
          }
        } else {
          pages.add(normalized);
        }
      }
    }

    // 列表形状：url（可能是 _p0_master1200.jpg）
    if (pages.isEmpty) {
      final url = json['url'];
      if (url is String && url.isNotEmpty) {
        pages.add(_ajaxToOriginal(url));
      }
    }

    final tags = <String>[];
    final tagList = json['tags'];
    if (tagList is List) {
      for (final t in tagList) {
        if (t is Map) {
          final name = t['tag'] ?? t['name'] ?? t['translated_name'];
          if (name is String && name.isNotEmpty) tags.add(name);
        } else if (t is String && t.isNotEmpty) {
          tags.add(t);
        }
      }
    }

    // 榜单载荷用 illust_id，搜索载荷用 id，详情用 illustId（字符串）。
    final id = _asInt(json['id'] ?? json['illustId'] ?? json['illust_id']);
    final userId = _asInt(json['userId'] ?? json['user_id']);
    final userName = (json['userName'] ?? json['user_name'] ?? '') as String;

    return PixivIllust(
      id: id,
      title: (json['title'] ?? json['illustTitle'] ?? '') as String,
      caption: (json['caption'] ?? json['illustComment'] ?? '') as String,
      userId: userId,
      userName: userName,
      userAvatar: (json['userAvatar'] ?? '') as String,
      tags: tags,
      totalBookmarks: _asInt(json['total_bookmarks'] ?? json['bookmarkCount']),
      totalView: _asInt(json['total_view'] ?? json['viewCount']),
      pages: pages,
      // 现量：搜索/详情端点用 xRestrict（数字 0/1/2），非 x_restrict。
      r18: _asInt(json['xRestrict'] ?? json['x_restrict'] ?? json['r18'] ?? 0) > 0,
      createTime: (json['create_date'] ?? json['createDate'] ?? '') as String,
    );
  }

  factory PixivIllust.fromCache(Map<String, dynamic> json) => PixivIllust(
        id: _asInt(json['id']),
        title: (json['title'] as String?) ?? '',
        caption: (json['caption'] as String?) ?? '',
        userId: _asInt(json['userId']),
        userName: (json['userName'] as String?) ?? '',
        userAvatar: (json['userAvatar'] as String?) ?? '',
        tags: (json['tags'] as List?)?.whereType<String>().toList() ??
            const <String>[],
        totalBookmarks: _asInt(json['totalBookmarks']),
        totalView: _asInt(json['totalView']),
        pages: (json['pages'] as List?)?.whereType<String>().toList() ??
            const <String>[],
        bookmarked: json['bookmarked'] == true,
        following: json['following'] == true,
        ugoira: json['ugoira'] == true,
        r18: json['r18'] == true,
        createTime: (json['createTime'] as String?) ?? '',
      );

  @override
  String toString() => 'PixivIllust($id, $title, ${pages.length}p)';
}

int _asInt(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value) ?? 0;
  return 0;
}

/// 把匿名 AJAX 端点返回的预览图地址归一成 original 图 URL。
///
/// 列表给的是 `i.pximg.net/img-master/.../xxx_p0_master1200.jpg`，
/// 详情给的 `urls.original` 已是 original。统一到
/// `img-original/.../xxx_pN.ext` 后即可复用 [pixivImageUrl] 的画质/镜像转换。
String _ajaxToOriginal(String url) {
  var out = url;
  // master1200 / square1200 / 其它 _xxxx 后缀：去掉画质尾巴。
  out = out.replaceAllMapped(
    RegExp(r'_(?:master|square)\d+(\.(?:jpg|jpeg|png|webp|gif))'),
    (m) => m.group(1)!,
  );
  // 详情的 urls.original 可能没有 _pN：补 _p0，让多页规则一致。
  if (!RegExp(r'_p\d+\.\w+').hasMatch(out)) {
    final dot = out.lastIndexOf('.');
    if (dot > 0) {
      out = '${out.substring(0, dot)}_p0${out.substring(dot)}';
    }
  }
  return out.replaceFirst('/img-master/', '/img-original/');
}

/// Pixiv API 列表响应统一信封。
class PixivPage<T> {
  const PixivPage(this.items, {this.nextOffset});

  final List<T> items;
  final int? nextOffset;

  bool get isEmpty => items.isEmpty;
}
