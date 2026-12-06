import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';

import '../core/image_loader.dart';
import '../core/download_service.dart';
import '../data/models.dart';
import '../l10n/l10n.dart';
import '../state/app_state.dart';
import '../ui/icons/icons.dart';
import '../ui/page.dart';
import '../ui/section.dart';
import '../ui/states.dart';
// 只借这个纯函数（1.2万 这样的数字缩写）；封面 / 三态 / 分组标题都已换成 prism 组件。
import '../core/format.dart' show compactNumber;
import '../widgets/comment_section.dart';
import '../widgets/openable_album.dart';
import 'reader_screen.dart';
import 'search_result_screen.dart';
import '../widgets/chapter_download_sheet.dart';

/// 漫画详情页。
///
/// 信息架构与迁移前逐条对齐（顺序即架构，别动）：
/// 封面折叠头 → 观看按钮 → 元数据 → 标签 → 作品 → 角色 → 系列 →
/// 评论区 → 相关推荐 → 尾部留白。
///
/// prism_ui 没有 `SliverAppBar` / `FlexibleSpaceBar`，所以折叠头是自己写的
/// [SliverPersistentHeader]：`maxExtent` = 屏宽 × 4/3（封面 3:4），
/// `minExtent` = 状态栏 + 72dp 的固定 bar；同一个 `shrinkOffset` 同时驱动
/// 封面视差（半速上移）、顶部压暗和「收起后换成页面底色」的过渡。
class AlbumDetailScreen extends StatefulWidget {
  const AlbumDetailScreen({
    super.key,
    required this.albumId,
    this.summary,
    this.heroTag,
    this.promptBlock = false,
  });

  final String albumId;

  /// 列表里点进来的那条数据。给了就能在详情加载完成前先画出封面，
  /// 让封面 Hero 有落点（进场动画：封面从卡片位置飞到详情页封面位置）。
  final AlbumSummary? summary;

  /// 封面共享元素标签，与来源卡片的 Hero 对应。
  final Object? heroTag;

  /// JM 号直达时为 true：详情命中屏蔽规则时先弹窗询问「是否仍要查看」。
  ///
  /// 收藏 / 历史 / 相关推荐等入口是用户主动保存或点开的内容，保持直接展示。
  final bool promptBlock;

  @override
  State<AlbumDetailScreen> createState() => _AlbumDetailScreenState();
}

class _AlbumDetailScreenState extends State<AlbumDetailScreen> {
  Future<AlbumDetail>? _future;

  /// 「观看漫画」按钮的位置，用于转场时从按钮位置张开光圈。
  final GlobalKey _watchKey = GlobalKey();

  bool _favorited = false;
  bool _tracked = false;
  bool _actionBusy = false;

  /// 命中屏蔽规则时，用户是否已确认「仍然查看」。没有 promptBlock 的入口视为已确认。
  bool _blockApproved = true;

  /// 屏蔽确认弹窗是否已经排过队（避免 build 每帧重复弹）。
  bool _blockPromptScheduled = false;

  @override
  void initState() {
    super.initState();
    _blockApproved = !widget.promptBlock;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // 收藏状态：未登录看本地存档，可立即确定；登录态的云端状态要等详情
    // 接口下发 is_favorite，在 _load() 里回填（这里写死 false 会导致已收藏
    // 的作品图标灭掉）。
    final app = context.read<AppState>();
    if (!app.loggedIn) {
      _favorited = app.isFavorite(widget.albumId);
    }
    // 进页面就加载，不等转场结束。
    _future ??= _load();
  }

  Future<AlbumDetail> _load() async {
    final app = context.read<AppState>();
    final json = await app.client.album(widget.albumId);
    final detail = AlbumDetail.fromJson(json);
    // 登录态以网关 is_favorite 为准：已收藏的作品进详情时图标要点亮。
    // FutureBuilder 拿到数据后会重建，这里回填即可刷新顶栏按钮。
    if (app.loggedIn) _favorited = detail.isFavorite;
    return detail;
  }

  /// 收藏 / 关注需要登录。
  bool _requireLogin() {
    if (context.read<AppState>().loggedIn) return true;
    BannerHost.maybeOf(context)?.show(context.l10n.loginFirst);
    return false;
  }

  Future<void> _favorite(AlbumDetail album) async {
    if (_actionBusy) return;
    final app = context.read<AppState>();
    final banners = BannerHost.maybeOf(context);

    // 有账号 → 云端收藏（服务端）；没账号 → 本地收藏。
    if (app.loggedIn) {
      final wasFavorited = _favorited;
      setState(() => _actionBusy = true);
      try {
        if (wasFavorited) {
          await app.client.removeFavorite(album.id);
          // 登录前/未登录时可能也存过本地收藏，一并清掉，避免登出后又冒出来。
          app.removeLocalFavorite(album.id);
        } else {
          await app.client.addFavorite(album.id);
        }
        if (!mounted) return;
        final next = !wasFavorited;
        setState(() {
          _favorited = next;
          _actionBusy = false;
        });
        banners?.show(
          next ? context.l10n.favoriteAdded : context.l10n.favoriteRemoved,
          level: BannerLevel.success,
        );
      } catch (e) {
        if (!mounted) return;
        setState(() => _actionBusy = false);
        banners?.show('$e', level: BannerLevel.error);
      }
      return;
    }

    final added = app.toggleLocalFavorite(
      AlbumSummary(
        id: album.id,
        name: album.name,
        author: album.authors.join(' / '),
        description: '',
        image: '',
        categoryTitle: '',
        categorySubTitle: '',
        updateAt: 0,
        addDate: '',
        tags: List<String>.of(album.tags),
      ),
    );
    if (!mounted) return;
    setState(() => _favorited = added);
    banners?.show(
      added ? context.l10n.favoriteAdded : context.l10n.favoriteRemoved,
      level: BannerLevel.success,
    );
  }

  Future<void> _track(String aid) async {
    if (_actionBusy || !_requireLogin()) return;
    setState(() => _actionBusy = true);
    final banners = BannerHost.maybeOf(context);
    try {
      await context.read<AppState>().client.toggleTracking(aid);
      if (!mounted) return;
      setState(() {
        _tracked = !_tracked;
        _actionBusy = false;
      });
      banners?.show(
        _tracked ? context.l10n.trackAdded : context.l10n.trackRemoved,
        level: BannerLevel.success,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _actionBusy = false);
      banners?.show('$e', level: BannerLevel.error);
    }
  }

  /// 进入阅读器：以「观看漫画」按钮为圆心的光圈向四周张开，把阅读页揭示出来。
  ///
  /// 圆心只有一个来源：[_watchKey] 的 `RenderBox`。按钮确实离屏（还没被布局出来）
  /// 时才退回屏幕中央的兜底矩形 —— 这条兜底与改造前完全一致。
  void _read(AlbumDetail album) {
    final box = _watchKey.currentContext?.findRenderObject() as RenderBox?;
    final screen = MediaQuery.sizeOf(context);
    final rect = box == null || !box.hasSize
        ? Rect.fromCenter(
            center: Offset(screen.width / 2, screen.height / 2),
            width: screen.width - 32,
            height: 52,
          )
        : box.localToGlobal(Offset.zero) & box.size;

    Navigator.of(context).push<void>(
      PageRouteBuilder<void>(
        transitionDuration: _revealDuration,
        reverseTransitionDuration: _revealDuration,
        pageBuilder: (_, _, _) =>
            ReaderScreen(albumId: album.id, title: album.name),
        transitionsBuilder: (context, animation, _, child) =>
            _RadialRevealFromButton(
              animation: animation,
              from: rect,
              child: child,
            ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final imgHost = context.watch<AppState>().imgHost;

    return FutureBuilder<AlbumDetail>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          // 有列表摘要时先把封面按最终位置画出来：封面 Hero 落地后才不会跳，
          // 详情数据到了再换成完整页面。
          final summary = widget.summary;
          if (summary != null) {
            return _pendingFrame(summary, imgHost);
          }
          return _statusFrame(JmLoading(label: context.l10n.loadAlbum));
        }
        if (snapshot.hasError) {
          return _statusFrame(
            JmError(
              message: '${snapshot.error}',
              // 注意别写成 `setState(() => _future = _load())`：箭头函数会把
              // Future 当成 setState 回调的返回值，debug 下直接 assert 崩。
              onRetry: () => setState(() {
                _future = _load();
              }),
            ),
          );
        }
        final album = snapshot.data!;
        // 命中屏蔽规则时不再显示「作品已屏蔽」的空白页：JM 号直达会先弹窗询问
        // 是否仍要查看，确认后与其它入口（收藏 / 历史 / 相关推荐）一样直接展示。
        if (widget.promptBlock && !_blockApproved) {
          final matched = context.read<AppState>().matchedBlockTermForDetail(
            tags: album.tags,
            authors: album.authors,
            title: album.name,
          );
          if (matched != null) {
            if (!_blockPromptScheduled) {
              _blockPromptScheduled = true;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) _askBlocked(album, matched);
              });
            }
            // 问题还没答完：先显示加载态，避免作品内容在弹窗背后提前渲染。
            return _statusFrame(JmLoading(label: context.l10n.loadAlbum));
          }
        }
        return _body(album, imgHost);
      },
    );
  }

  /// 命中屏蔽规则时询问是否仍要查看；用户选择不看就退回来源页。
  Future<void> _askBlocked(AlbumDetail album, String matched) async {
    final strings = context.l10n;
    final view = await showFloatingDialog<bool>(
      context: context,
      child: AlertDialog(
        title: strings.blockDirectAskTitle,
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(strings.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(strings.blockDirectContinue),
          ),
        ],
        child: Text(strings.blockDirectAskBody(album.name, matched)),
      ),
    );
    if (!mounted) return;
    if (view == true) {
      setState(() => _blockApproved = true);
      return;
    }
    // 用户选择不看：退回来源页（JM 号直达时就是搜索页）。
    Navigator.of(context).maybePop();
  }

  /// 加载 / 出错时的页面骨架：一条常规 bar（带返回）+ 三态视图。
  Widget _statusFrame(Widget body) => JmPage(title: null, body: body);

  /// 加载中的骨架：先把封面画在它在完整页面里的最终位置（Hero 落点），
  /// 下方放转圈。这样进场时封面能从列表卡片位置平滑飞到这里，不跳。
  Widget _pendingFrame(AlbumSummary summary, String imgHost) {
    final wide = !context.isMobileView;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final coverWidth = wide
        ? math.min(320.0, screenWidth * 0.3)
        : math.min(280.0, screenWidth * 0.56);
    final gutter = wide ? 32.0 : 16.0;
    final cover = _coverWidget(summary.coverUrl(imgHost), coverWidth);

    return JmPage(
      title: null,
      showBack: true,
      body: ListView(
        padding: EdgeInsets.zero,
        children: <Widget>[
          Padding(
            padding: EdgeInsets.fromLTRB(
              gutter,
              context.appBarInset + (wide ? 20 : 12),
              gutter,
              8,
            ),
            child: wide
                ? Align(alignment: Alignment.centerLeft, child: cover)
                : Center(child: cover),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(child: ActivityIndicator.page()),
          ),
        ],
      ),
    );
  }

  /// 封面的统一外观（圆角 + 阴影），外面套 Hero 参与共享元素飞行。
  Widget _coverWidget(String url, double width) {
    final radius = AppRadius.all(AppCorner.xxl);
    final cover = SizedBox(
      width: width,
      // 3:4 竖图（封面原图就是这个比例），所以 cover 裁切不会切掉主体。
      child: AspectRatio(
        aspectRatio: 3 / 4,
        child: DecoratedBox(
          decoration: ShapeDecoration(
            shape: AppShape.xxl,
            shadows: const <BoxShadow>[
              BoxShadow(
                color: Color(0x1F000000),
                blurRadius: 24,
                offset: Offset(0, 10),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: radius,
            child: _Cover(url: url),
          ),
        ),
      ),
    );
    final tag = widget.heroTag;
    if (tag == null) return cover;
    return Hero(tag: tag, child: cover);
  }

  Widget _body(AlbumDetail album, String imgHost) {
    final wide = !context.isMobileView;
    final screenWidth = MediaQuery.sizeOf(context).width;
    // 封面不再铺满整屏：手机是一张居中的竖卡（约屏宽 56%），平板是左栏一张
    // 固定宽的竖卡。原来「宽 × 4/3」的算法在平板上会顶出一整屏高的大图，
    // 把标题和「观看漫画」全挤到屏幕外面去。
    final coverWidth = wide
        ? math.min(320.0, screenWidth * 0.3)
        : math.min(280.0, screenWidth * 0.56);
    final cover = _coverCard(album, imgHost, coverWidth);
    final gutter = wide ? 32.0 : 16.0;

    return JmPage(
      // 和其它页面一样：一条悬浮 bar，内容从它背后滚过时用渐变淡出，
      // 不再用 SliverPersistentHeader 做折叠/视差。title=null 让封面自己占头部。
      title: null,
      showBack: true,
      actions: <JmBarAction>[
        JmBarAction(
          glyph: AppGlyphs.download,
          label: context.l10n.settingsDownload,
          tooltip: context.l10n.settingsDownload,
          onPressed: () => _openDownload(album),
        ),
        JmBarAction(
          glyph: AppGlyphs.bookmarks,
          label: _favorited
              ? context.l10n.detailFavorited
              : context.l10n.detailFavorite,
          tooltip: _favorited
              ? context.l10n.favoriteRemove
              : context.l10n.detailFavorite,
          onPressed: () => _favorite(album),
        ),
        JmBarAction(
          glyph: AppGlyphs.add,
          label: _tracked
              ? context.l10n.detailTracked
              : context.l10n.detailTrack,
          tooltip: _tracked
              ? context.l10n.detailTracked
              : context.l10n.detailTrack,
          onPressed: () => _track(album.id),
        ),
      ],
      body: CustomScrollView(
        slivers: <Widget>[
          // ① 头图区：平板是「封面 + 信息」两栏，手机是「居中封面 + 信息」。
          if (wide)
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  gutter,
                  context.appBarInset + 20,
                  gutter,
                  8,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    cover,
                    const SizedBox(width: 28),
                    Expanded(child: _info(album, wide: true)),
                  ],
                ),
              ),
            )
          else ...<Widget>[
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  gutter,
                  context.appBarInset + 12,
                  gutter,
                  0,
                ),
                child: Center(child: cover),
              ),
            ),
            SliverToBoxAdapter(child: _info(album, wide: false)),
          ],
          // ② 标签 / 作品 / 角色：两栏下方，整行铺开。
          if (album.tags.isNotEmpty)
            SliverToBoxAdapter(
              child: _tags(
                context.l10n.sectionTags,
                album.tags,
                blockable: true,
              ),
            ),
          if (album.works.isNotEmpty)
            SliverToBoxAdapter(
              child: _tags(context.l10n.sectionWorks, album.works),
            ),
          if (album.actors.isNotEmpty)
            SliverToBoxAdapter(
              child: _tags(context.l10n.sectionActors, album.actors),
            ),
          // ③ 系列。
          if (album.series.isNotEmpty) ...<Widget>[
            SliverToBoxAdapter(
              child: SectionHeader(title: context.l10n.sectionSeries),
            ),
            SliverToBoxAdapter(child: _horizontal(album.series, imgHost)),
          ],
          // ④ 评论区：拉 forum 接口分页加载，剧透内容默认折叠。
          SliverToBoxAdapter(
            child: CommentSection(
              albumId: album.id,
              totalHint: album.commentTotal,
            ),
          ),
          // ⑤ 相关推荐放在评论区下面。
          if (album.related.isNotEmpty) ...<Widget>[
            SliverToBoxAdapter(
              child: SectionHeader(title: context.l10n.sectionRelated),
            ),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              sliver: SliverGrid(
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 190,
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  childAspectRatio: 0.52,
                ),
                delegate: SliverChildBuilderDelegate((context, index) {
                  final item = album.related[index];
                  return OpenableAlbumCard(album: item, imgHost: imgHost);
                }, childCount: album.related.length),
              ),
            ),
          ],
          // ⑥ 尾部留白。
          const SliverToBoxAdapter(child: SizedBox(height: 24)),
        ],
      ),
    );
  }

  /// 封面卡：3:4 竖图 + 圆角 + 一点投影，浮在页面底色上。
  ///
  /// 不再铺满整列：手机居中一张竖卡，平板左栏一张固定宽的卡。图片本体还是
  /// 走 [_Cover] 的既有加载管线（缓存 / 引用计数 / 失败占位）。
  Widget _coverCard(AlbumDetail album, String imgHost, double width) {
    return _coverWidget('$imgHost/media/albums/${album.id}.jpg', width);
  }

  /// 标题 / 漫画号 / 作者 / 四个统计 / 观看按钮 / 简介。
  ///
  /// [wide] 为 true 时是平板右栏（自身不留外 padding，左对齐）；
  /// 为 false 时是手机正文（16dp 左右内边距）。
  Widget _info(AlbumDetail album, {required bool wide}) {
    final scheme = context.colorScheme;

    return Padding(
      padding: wide
          ? const EdgeInsets.only(top: 4, bottom: 8)
          : const EdgeInsets.fromLTRB(16, 20, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            album.name,
            style: AppTextStyle.title2.of(context, emphasized: true),
          ),
          const SizedBox(height: 10),
          // 漫画号：点一下复制到剪贴板。
          if (album.id.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: GestureDetector(
                onTap: () => _copyId(album.id),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    GlyphIcon(
                      AppGlyphs.copy,
                      size: 16,
                      color: scheme.onSurfaceVariant,
                    ),
                    SizedBox(width: 4),
                    Text(
                      context.l10n.albumIdLabel(album.id),
                      style: AppTextStyle.subheadline
                          .of(context)
                          .copyWith(color: scheme.onSurfaceVariant),
                    ),
                    SizedBox(width: 4),
                    Text(
                      context.l10n.copy,
                      style: AppTextStyle.footnote
                          .of(context)
                          .copyWith(color: scheme.primary),
                    ),
                  ],
                ),
              ),
            ),
          if (album.authors.isNotEmpty)
            Row(
              children: <Widget>[
                GlyphIcon(
                  AppGlyphs.account,
                  size: 16,
                  color: scheme.onSurfaceVariant,
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    album.authors.join(' / '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyle.subheadline
                        .of(context)
                        .copyWith(color: scheme.onSurfaceVariant),
                  ),
                ),
              ],
            ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 16,
            runSpacing: 8,
            children: <Widget>[
              _Stat(
                glyph: AppGlyphs.eye,
                value: compactNumber(album.totalViews),
                label: context.l10n.statViews,
              ),
              _Stat(
                glyph: AppGlyphs.heart,
                value: compactNumber(album.likes),
                label: context.l10n.statLikes,
              ),
              _Stat(
                glyph: AppGlyphs.photos,
                value: '${album.totalPhotos}',
                label: context.l10n.statPages,
              ),
              _Stat(
                glyph: AppGlyphs.comment,
                value: '${album.commentTotal}',
                label: context.l10n.statComments,
              ),
            ],
          ),
          const SizedBox(height: 18),
          // 观看漫画：手机居中、宽度按内容；平板靠左、跟信息栏同一个起点。
          wide
              ? _WatchButton(
                  key: _watchKey,
                  pageCount: album.totalPhotos,
                  onWatch: () => _read(album),
                )
              : Center(
                  child: _WatchButton(
                    key: _watchKey,
                    pageCount: album.totalPhotos,
                    onWatch: () => _read(album),
                  ),
                ),
          if (album.description.isNotEmpty) ...<Widget>[
            const SizedBox(height: 16),
            Text(
              album.description,
              style: AppTextStyle.subheadline.of(context).copyWith(height: 1.5),
            ),
          ],
        ],
      ),
    );
  }

  /// 点漫画号 → 复制到剪贴板并提示。
  void _copyId(String id) {
    if (id.isEmpty) return;
    unawaited(Clipboard.setData(ClipboardData(text: id)));
    BannerHost.maybeOf(context)
        ?.show(context.l10n.albumIdCopied(id), level: BannerLevel.success);
  }

  /// 打开章节下载面板。
  Future<void> _openDownload(AlbumDetail album) async {
    final banners = BannerHost.maybeOf(context);
    final strings = context.l10n;
    try {
      final fetched = await DownloadService.instance.fetchChapters(album.id);
      if (!mounted) return;
      // 单章漫画没有 series：用漫画 id 当章节 id，构造「全本」一项做全量下载。
      // comicRead(albumId) 对单章漫画会返回整本所有页（已实测）。
      final chapters = fetched.isEmpty
          ? <ChapterInfo>[
              ChapterInfo(
                id: album.id,
                name: album.totalPhotos > 0
                    ? context.l10n.wholeAlbumPages(album.totalPhotos)
                    : context.l10n.wholeAlbum,
                sort: '1',
              ),
            ]
          : fetched;
      await showSheet<void>(
        context: context,
        builder: (_) => ChapterDownloadSheet(
          albumId: album.id,
          albumTitle: album.name,
          chapters: chapters,
        ),
      );
    } catch (e) {
      banners?.show(strings.chaptersFailed('$e'), level: BannerLevel.error);
    }
  }

  /// 点标签 → 直接打开该关键词的搜索结果页（不退回首页，无时序问题）。
  void _search(String keyword) {
    final trimmed = keyword.trim();
    if (trimmed.isEmpty) return;
    final app = context.read<AppState>();
    app.addSearchHistory(trimmed);
    BaseNavigator.push<void>(context, SearchResultScreen(keyword: trimmed));
  }

  /// 标签 / 作品 / 角色：小标题 + 标签云（点标签即搜索，长按标签可屏蔽）。
  Widget _tags(String title, List<String> values, {bool blockable = false}) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            title,
            style: AppTextStyle.footnote
                .of(context)
                .copyWith(color: context.colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 8),
          TagWrap(
            tags: values,
            onTagPressed: _search,
            onTagLongPressed: blockable ? _blockTag : null,
          ),
        ],
      ),
    );
  }

  /// 长按标签 → 先确认，再加入屏蔽列表（下次含该标签的作品不再展示）。
  Future<void> _blockTag(String tag) async {
    final strings = context.l10n;
    final confirmed = await showFloatingDialog<bool>(
      context: context,
      child: AlertDialog(
        title: strings.blockConfirmTagTitle,
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(strings.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(strings.blockActionTag),
          ),
        ],
        child: Text(strings.blockConfirmTagBody(tag)),
      ),
    );
    if (confirmed != true || !mounted) return;
    context.read<AppState>().addBlockedTag(tag);
    BannerHost.maybeOf(context)
        ?.show(strings.blockAddedName(tag), level: BannerLevel.success);
  }

  Widget _horizontal(List<AlbumSummary> albums, String imgHost) {
    return SizedBox(
      height: 210,
      child: PrismListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        gap: 12,
        itemCount: albums.length,
        itemBuilder: (context, index) =>
            OpenableAlbumTileCompact(album: albums[index], imgHost: imgHost),
      ),
    );
  }
}

/// 四个统计项之一：图标 + 数值 + 说明。
class _Stat extends StatelessWidget {
  const _Stat({required this.glyph, required this.value, required this.label});

  final Glyph glyph;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        GlyphIcon(glyph, size: 14, color: scheme.onSurfaceVariant),
        const SizedBox(width: 4),
        Text(value, style: AppTextStyle.footnote.of(context, emphasized: true)),
        const SizedBox(width: 3),
        Text(
          label,
          style: AppTextStyle.caption2
              .of(context)
              .copyWith(color: scheme.onSurfaceVariant),
        ),
      ],
    );
  }
}

/// 「观看漫画」主按钮。
///
/// 位于预览图下方、标题上方；[GlobalKey] 由外部持有，用于转场时把它的位置
/// 作为光圈起点（[AlbumDetailScreen] 里的 `_watchKey`）。
class _WatchButton extends StatelessWidget {
  const _WatchButton({
    super.key,
    required this.pageCount,
    required this.onWatch,
  });

  final int pageCount;
  final VoidCallback onWatch;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;

    return FilledButton(
      onPressed: onWatch,
      style: ButtonStyle.from(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          GlyphIcon(AppGlyphs.play, size: 22),
          SizedBox(width: 8),
          Text(
            context.l10n.detailWatch,
            style: AppTextStyle.callout.of(context, emphasized: true),
          ),
          if (pageCount > 0) ...<Widget>[
            const SizedBox(width: 8),
            DecoratedBox(
              decoration: ShapeDecoration(
                color: scheme.onPrimary.withValues(alpha: 0.18),
                shape: AppShape.full,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                child: Text(
                  context.l10n.detailPages(pageCount),
                  style: AppTextStyle.caption2.of(context, emphasized: true),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// 折叠头里的封面：走 `PageImageLoader` 的既有管线（UA / Referer / 三层缓存 /
/// 并发合并），引用计数与 `lib/ui/album_card.dart` 里的封面完全一致 ——
/// `load` 拿到的 `ui.Image` 必须在 dispose 时 `release`，否则那张图永远淘汰不掉。
///
/// 详情页的大封面不是 `AlbumCard` 的一种形态（无圆角、比例由折叠头给定），
/// 所以按同一套 owning 模式在本地实现。封面不做乱序还原：
/// `ImageUnscrambler.segmentCount` 只在 `aid < scrambleId` 时返回 0，
/// 这里固定传 `(aid: 0, scrambleId: 1)` 让管线原样解码。
class _Cover extends StatefulWidget {
  const _Cover({required this.url});

  final String url;

  @override
  State<_Cover> createState() => _CoverState();
}

class _CoverState extends State<_Cover> {
  static const int _coverAid = 0;
  static const int _coverScrambleId = 1;
  static const Duration _fade = Duration(milliseconds: 200);

  ui.Image? _image;
  bool _failed = false;

  /// 已向缓存借出引用、还没归还的 URL。
  String? _heldUrl;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void didUpdateWidget(covariant _Cover oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      _release();
      _failed = false;
      _image = null;
      _start();
    }
  }

  @override
  void dispose() {
    _release();
    super.dispose();
  }

  void _release() {
    final url = _heldUrl;
    if (url == null) return;
    _heldUrl = null;
    PageImageLoader.shared.release(url);
  }

  void _start() {
    final url = widget.url;
    debugPrint('COVER_URL=$url failed=${!url.startsWith('http')}');
    // 空 URL 或没拿到 CDN 前缀的相对地址当失败处理：占位块稳定，不会跳尺寸。
    if (url.isEmpty || !url.startsWith('http')) {
      _failed = true;
      return;
    }
    _fetch(url);
  }

  Future<void> _fetch(String url) async {
    try {
      final image = await PageImageLoader.shared.load(
        url: url,
        aid: _coverAid,
        scrambleId: _coverScrambleId,
      );
      if (!mounted || widget.url != url) {
        PageImageLoader.shared.release(url);
        return;
      }
      _heldUrl = url;
      setState(() => _image = image);
    } catch (_) {
      if (!mounted || widget.url != url) return;
      setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    // 占位色取 inset 层级：亮色下明显更深，暗色下更亮，加载前后不会糊成一片。
    final fill = SurfaceLevel.inset.colorOf(scheme);
    final image = _image;
    return ColoredBox(
      color: fill,
      child: SizedBox.expand(
        child: AnimatedSwitcher(
          duration: _fade,
          switchInCurve: Curves.easeOut,
          child: image == null
              ? SizedBox.expand(
                  key: const ValueKey<String>('placeholder'),
                  child: Center(
                    child: _failed
                        ? GlyphIcon(
                            AppGlyphs.photos,
                            size: 24,
                            color: scheme.onSurfaceVariant.opacity38,
                          )
                        : null,
                  ),
                )
              : SizedBox.expand(
                  key: ValueKey<String>(widget.url),
                  child: RawImage(
                    image: image,
                    fit: BoxFit.cover,
                    filterQuality: FilterQuality.medium,
                  ),
                ),
        ),
      ),
    );
  }
}

/// 旧的 `Durations.long2`（450ms）。Material 的时长 token 不在 prism 里，
/// 这里保留原时长，进 / 退共用同一条曲线，手感与改造前一致。
const Duration _revealDuration = Duration(milliseconds: 450);

/// 阅读器转场：以按钮为圆心的「光圈揭示」。
///
/// 设计思路：不再变换按钮本身，而是把阅读页当成一张被“擦开”的蒙版，
/// 从按钮中心向外张开一个圆形窗口，同时给阅读页一点推近的纵深感。
///
/// 为什么这样更顺：
/// * 只有一层（阅读页）在动，不存在两个图层互相渗透的透明夹层；
/// * 圆窗外露出的就是详情页本身，天然衔接，不需要任何淡入淡出；
/// * 全程只有一次 `ClipPath` + 一次 `Transform.scale`，没有重新布局。
/// * 进 / 退共用一个 `t` 和一条曲线，收起时就是打开时的严格逆放。
class _RadialRevealFromButton extends StatelessWidget {
  const _RadialRevealFromButton({
    required this.animation,
    required this.from,
    required this.child,
  });

  final Animation<double> animation;

  /// 圆心来源：`_watchKey` 那个按钮的矩形。
  final Rect from;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final center = from.center;

    // 圆需要盖住的最远距离：到屏幕四角里最远的那一个。
    final dx = math.max(center.dx, size.width - center.dx);
    final dy = math.max(center.dy, size.height - center.dy);
    final maxRadius = math.sqrt(dx * dx + dy * dy);

    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) {
        final t = animation.value.clamp(0.0, 1.0);

        // 光圈：匀速张开，半径与时间成正比，没有快慢变化。
        final radius = maxRadius * t;

        // 纵深：同样匀速推回 1.0，与光圈同步，避免两者节奏打架。
        final scale = 1.06 - 0.06 * t;

        // 缩放必须绕「按钮中心」而不是屏幕中心，
        // 否则推近的焦点和光圈中心错开，光圈的发出位置会看着不对。
        final alignment = Alignment(
          size.width == 0 ? 0 : center.dx / (size.width / 2) - 1,
          size.height == 0 ? 0 : center.dy / (size.height / 2) - 1,
        );

        return ClipPath(
          clipper: _CircleRevealClipper(center: center, radius: radius),
          child: Transform.scale(
            scale: scale,
            alignment: alignment,
            child: child,
          ),
        );
      },
    );
  }
}

/// 以 [center] 为圆心、[radius] 为半径的圆形裁剪。
class _CircleRevealClipper extends CustomClipper<Path> {
  const _CircleRevealClipper({required this.center, required this.radius});

  final Offset center;
  final double radius;

  @override
  Path getClip(Size size) {
    if (radius <= 0) return Path();
    return Path()..addOval(Rect.fromCircle(center: center, radius: radius));
  }

  @override
  bool shouldReclip(_CircleRevealClipper oldClipper) =>
      oldClipper.radius != radius || oldClipper.center != center;
}
