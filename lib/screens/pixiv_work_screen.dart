import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

import '../core/pixiv_client.dart';
import '../core/pixiv_models.dart';
import '../l10n/l10n.dart';
import '../state/app_state.dart';
import '../ui/icons/icons.dart';
import '../ui/page.dart';
import '../ui/section.dart';
import '../ui/states.dart';
import 'pixiv_image.dart';

/// Pixiv 作品详情：多页连读 + 信息面板 + 官方收藏/关注 + 原图下载 + 本地收藏。
///
/// 官方收藏/关注走 [PixivClient]，不污染本地数据（双轨隔离）；
/// 本地收藏与下载记录走 [AppState.pixivStore]。
class PixivWorkScreen extends StatefulWidget {
  const PixivWorkScreen({super.key, required this.illust});

  final PixivIllust illust;

  @override
  State<PixivWorkScreen> createState() => _PixivWorkScreenState();
}

class _PixivWorkScreenState extends State<PixivWorkScreen> {
  late PixivIllust _illust;
  final PageController _pageCtrl = PageController();
  int _page = 0;
  bool _busy = false;
  bool _favBusy = false;
  String? _toast;

  @override
  void initState() {
    super.initState();
    _illust = widget.illust;
    _refreshDetail();
  }

  @override
  void dispose() {
    _pageCtrl.dispose();
    super.dispose();
  }

  /// 拉一次详情，拿到最新收藏/关注状态与完整多页图。
  Future<void> _refreshDetail() async {
    final app = context.app;
    if (!app.pixivCanBrowse) return;
    try {
      final fresh = await app.pixivDetail(_illust.id);
      if (!mounted) return;
      setState(() => _illust = fresh);
    } catch (_) {
      // 详情拉取失败就用列表带过来的数据，不影响阅读。
    }
  }

  void _showToast(String msg) {
    if (!mounted) return;
    setState(() => _toast = msg);
    Future<void>.delayed(const Duration(seconds: 2), () {
      if (mounted) setState(() => _toast = null);
    });
  }

  /// 官方收藏 / 取消收藏。
  Future<void> _toggleBookmark() async {
    if (_favBusy) return;
    final app = context.app;
    setState(() => _favBusy = true);
    try {
      final add = !_illust.bookmarked;
      await app.pixiv.setBookmark(_illust.id, add: add);
      if (!mounted) return;
      setState(() => _illust = _illust.copyWith(bookmarked: add));
      _showToast(add ? context.l10n.pixivBookmarkAdded : context.l10n.pixivBookmarkRemoved);
    } on PixivException catch (e) {
      _showToast(e.message);
    } catch (e) {
      _showToast('$e');
    } finally {
      if (mounted) setState(() => _favBusy = false);
    }
  }

  /// 关注 / 取消关注画师。
  Future<void> _toggleFollow() async {
    if (_favBusy || _illust.userId == 0) return;
    final app = context.app;
    setState(() => _favBusy = true);
    try {
      final add = !_illust.following;
      await app.pixiv.setFollow(_illust.userId, add: add);
      if (!mounted) return;
      setState(() => _illust = _illust.copyWith(following: add));
      _showToast(add ? context.l10n.pixivFollowed : context.l10n.pixivUnfollowed);
    } on PixivException catch (e) {
      _showToast(e.message);
    } catch (e) {
      _showToast('$e');
    } finally {
      if (mounted) setState(() => _favBusy = false);
    }
  }

  /// 本地收藏（离线保存元数据，不调官方接口）。
  Future<void> _toggleLocalFavorite() async {
    final app = context.app;
    final l10n = context.l10n;
    await app.togglePixivFavorite(_illust);
    if (!mounted) return;
    _showToast(
      app.pixivStore.isFavorite(_illust.id)
          ? l10n.pixivLocalFavAdded
          : l10n.pixivLocalFavRemoved,
    );
  }

  /// 下载当前页原图到本地（走统一服务，含格式转换与相册隔离）。
  Future<void> _downloadCurrent() async {
    if (_busy) return;
    final app = context.app;
    final original = _illust.pages.isEmpty ? null : _illust.pages[_page];
    if (original == null) return;
    setState(() => _busy = true);
    final path = await app.pixivDownloadService.downloadSingle(
      _illust,
      _page + 1,
      original,
    );
    if (!mounted) return;
    setState(() => _busy = false);
    _showToast(path != null
        ? context.l10n.pixivDownloaded
        : context.l10n.pixivDownloadFailed);
  }

  /// 下载作品的全部页（多图批量，可配置并发/格式/相册）。
  Future<void> _downloadAll() async {
    if (_busy) return;
    final app = context.app;
    if (_illust.pages.isEmpty) return;
    setState(() => _busy = true);
    _showToast(context.l10n.pixivDownloading);
    try {
      final ok = await app.pixivDownloadService.downloadAll(_illust);
      if (!mounted) return;
      _showToast(ok
          ? context.l10n.pixivDownloadDone
          : context.l10n.pixivDownloadFailed);
    } catch (e) {
      if (!mounted) return;
      _showToast('$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.l10n;
    final app = context.app;
    final pages = _illust.pages;
    return Stack(
      children: <Widget>[
        JmPage(
          title: s.pixivWorkTitle,
          actions: <JmBarAction>[
            JmBarAction(
              glyph: _illust.bookmarked ? AppGlyphs.heart : AppGlyphs.star,
              tooltip: s.pixivBookmark,
              onPressed: _toggleBookmark,
            ),
            JmBarAction(
              glyph: AppGlyphs.download,
              tooltip: s.pixivDownload,
              onPressed: _downloadCurrent,
            ),
            if (pages.length > 1)
              JmBarAction(
                glyph: AppGlyphs.layers,
                tooltip: s.pixivDownloadAll,
                onPressed: _downloadAll,
              ),
          ],
          body: Column(
            children: <Widget>[
              Expanded(
                child: pages.isEmpty
                    ? JmEmpty(message: s.pixivNoImages)
                    : PageView.builder(
                        controller: _pageCtrl,
                        itemCount: pages.length,
                        onPageChanged: (i) => setState(() => _page = i),
                        itemBuilder: (context, i) {
                          final url = pixivImageUrl(
                            pages[i],
                            imageHost: app.pixivImageHost,
                            quality: app.pixivQuality,
                          );
                          return Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: PixivImage(
                              url: url,
                              client: app.pixiv,
                              fit: BoxFit.contain,
                            ),
                          );
                        },
                      ),
              ),
              _infoPanel(context),
            ],
          ),
        ),
        if (pages.length > 1)
          Positioned(
            bottom: 150,
            left: 0,
            right: 0,
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0x99000000),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '${_page + 1} / ${pages.length}',
                  style: const TextStyle(color: Color(0xFFFFFFFF), fontSize: 12),
                ),
              ),
            ),
          ),
        if (_toast != null)
          Positioned(
            bottom: 24 + context.bottomInset,
            left: 16,
            right: 16,
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: const Color(0xEE2C2C2E),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  _toast!,
                  style: const TextStyle(color: Color(0xFFFFFFFF), fontSize: 13),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _infoPanel(BuildContext context) {
    final s = context.l10n;
    return Container(
      constraints: const BoxConstraints(maxHeight: 160),
      padding: EdgeInsets.fromLTRB(16, 8, 16, 12 + context.bottomInset),
      child: ListView(
        shrinkWrap: true,
        children: <Widget>[
          Text(
            _illust.title,
            style: AppTextStyle.headline.of(context),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 4),
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  '${s.pixivAuthor}: ${_illust.userName}',
                  style: context.listCaptionStyle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (_illust.userId != 0)
                TextButton(
                  onPressed: _favBusy ? null : _toggleFollow,
                  child: Text(
                    _illust.following ? s.pixivUnfollow : s.pixivFollow,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: <Widget>[
              Text(
                '❤ ${_illust.totalBookmarks}',
                style: context.listCaptionStyle,
              ),
              const SizedBox(width: 12),
              Text(
                '👁 ${_illust.totalView}',
                style: context.listCaptionStyle,
              ),
              const Spacer(),
              TextButton(
                onPressed: _toggleLocalFavorite,
                child: Text(
                  context.app.pixivStore.isFavorite(_illust.id)
                      ? s.pixivLocalFavRemove
                      : s.pixivLocalFavAdd,
                ),
              ),
            ],
          ),
          if (_illust.tags.isNotEmpty) ...<Widget>[
            const SizedBox(height: 4),
            TagWrap(tags: _illust.tags),
          ],
        ],
      ),
    );
  }
}
