import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';

import '../core/image_loader.dart';
import '../data/models.dart';
import '../l10n/l10n.dart';
import '../screens/album_detail_screen.dart';
import '../state/app_state.dart';
import '../ui/album_card.dart';
import '../ui/icons/icons.dart';
import '../ui/motion.dart';

/// 卡片里的封面比例（3:4 竖版），和网格 / 列表 / 旧 `CoverImage` 一致。
const double _coverRatio = 3 / 4;

/// 打开作品详情页：封面走 Hero 飞行，页面本身只做淡入。
///
/// 为什么不用 `OpenContainer` 的 zoom：那是「整张卡片长成整页」，封面只是被
/// 一起缩放的其中一块。这里要的是**封面图从它在列表里的位置，飞到详情页
/// 封面的位置**，所以用 Hero 做共享元素，页面淡入作为背景变化。
///
/// `heroTag` 每个列表项实例一个（见各 Openable* 的 State），避免同一页面里
/// 同一作品出现两次时 Hero 标签冲突。
Future<void> _openAlbumDetail(
  BuildContext context, {
  required AlbumSummary album,
  required Object heroTag,
}) {
  return Navigator.of(context).push<void>(
    PageRouteBuilder<void>(
      // 关键：路由必须**非不透明**。否则淡出期间下层列表不会被绘制，
      // 就露出路由的黑底，看起来像「退出时黑一下」。
      opaque: false,
      barrierColor: null,
      transitionDuration: const Duration(milliseconds: 340),
      reverseTransitionDuration: const Duration(milliseconds: 300),
      // 页面淡入；封面的位移交给 Hero。
      pageBuilder: (context, animation, secondaryAnimation) => AlbumDetailScreen(
        albumId: album.id,
        summary: album,
        heroTag: heroTag,
      ),
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        );
        return FadeTransition(opacity: curved, child: child);
      },
    ),
  );
}

/// prism 的卡片 → 详情页（封面 Hero 飞行 + 页面淡入）。
class OpenableAlbumCard extends StatefulWidget {
  const OpenableAlbumCard({
    super.key,
    required this.album,
    required this.imgHost,
    this.onLongPress,
    this.index = 0,
  });

  final AlbumSummary album;
  final String imgHost;

  /// 覆盖默认的长按行为（默认是「屏蔽该作者」）。收藏页用它来分配本地分组。
  final VoidCallback? onLongPress;

  /// 在列表里的位置，用于桌面端的错峰入场（见 [JmEntrance]）。
  final int index;

  @override
  State<OpenableAlbumCard> createState() => _OpenableAlbumCardState();
}

class _OpenableAlbumCardState extends State<OpenableAlbumCard> {
  /// 每个实例一个稳定的 Hero 标签（同一页面里同一作品出现两次也不会冲突）。
  final Object _heroTag = Object();

  @override
  Widget build(BuildContext context) {
    final album = widget.album;
    return JmEntrance(
      index: widget.index,
      enabled: jmMotionOn(context) &&
          widget.index < JmEntrance.indexLimit,
      child: GestureDetector(
        onLongPress: widget.onLongPress ?? () => _maybeBlockAuthor(context, album),
        child: AlbumCard(
          album: album,
          imgHost: widget.imgHost,
          heroTag: _heroTag,
          onPressed: () {
            _openWithHaptic(
              () => _openAlbumDetail(
                context,
                album: album,
                heroTag: _heroTag,
              ),
            );
          },
        ),
      ),
    );
  }
}

/// 横滑小卡（首页推荐位 / 详情页相关推荐）。
///
/// 卡片高度由外层给定（`SizedBox(height: 210)` 里的横向 `ListView`），
/// 所以内容只占「封面 + 两行标题」，标题区用 [LayoutBuilder] 判断有没有确定的
/// 高度可分配，避免换行时把 [Column] 撑出边框。
class OpenableAlbumTileCompact extends StatefulWidget {
  const OpenableAlbumTileCompact({
    super.key,
    required this.album,
    required this.imgHost,
    this.width = 124,
  });

  final AlbumSummary album;
  final String imgHost;
  final double width;

  /// 124 宽落在 `AppCorner` 的「中等卡片」区间（64–180），用 `lg`。
  static const double _radius = AppCorner.lg;

  @override
  State<OpenableAlbumTileCompact> createState() =>
      _OpenableAlbumTileCompactState();
}

class _OpenableAlbumTileCompactState extends State<OpenableAlbumTileCompact> {
  final Object _heroTag = Object();

  @override
  Widget build(BuildContext context) {
    final album = widget.album;
    return GestureDetector(
      onLongPress: () => _maybeBlockAuthor(context, album),
      child: SizedBox(
        width: widget.width,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final title = _title(context);
            return Card(
              onPressed: () => _openWithHaptic(
                () => _openAlbumDetail(
                  context,
                  album: album,
                  heroTag: _heroTag,
                ),
              ),
              radius: OpenableAlbumTileCompact._radius,
              padding: EdgeInsets.zero,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  AspectRatio(
                    aspectRatio: _coverRatio,
                    child: Hero(
                      tag: _heroTag,
                      child: _CompactCover(
                        url: album.coverUrl(widget.imgHost),
                        borderRadius: AppRadius.top(
                          OpenableAlbumTileCompact._radius,
                        ),
                      ),
                    ),
                  ),
                  // 高度确定时把剩下的空间给标题（并裁掉可能多出来的一行），
                  // 高度不定时按内容自然排布。
                  if (constraints.hasBoundedHeight)
                    Expanded(child: ClipRect(child: title))
                  else
                    title,
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _title(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 6),
      child: Text(
        widget.album.name,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: AppTextStyle.caption1.of(context),
      ),
    );
  }
}

/// 列表行（搜索结果 / 分类列表）。
class OpenableAlbumListTile extends StatefulWidget {
  const OpenableAlbumListTile({
    super.key,
    required this.album,
    required this.imgHost,
    this.onLongPress,
    this.index = 0,
  });

  final AlbumSummary album;
  final String imgHost;

  /// 覆盖默认的长按行为（默认是「屏蔽该作者」）。收藏页用它来分配本地分组。
  final VoidCallback? onLongPress;

  /// 在列表里的位置，用于桌面端的错峰入场（见 [JmEntrance]）。
  final int index;

  @override
  State<OpenableAlbumListTile> createState() => _OpenableAlbumListTileState();
}

class _OpenableAlbumListTileState extends State<OpenableAlbumListTile> {
  final Object _heroTag = Object();

  @override
  Widget build(BuildContext context) {
    final album = widget.album;
    return JmEntrance(
      index: widget.index,
      enabled: jmMotionOn(context) && widget.index < JmEntrance.indexLimit,
      child: GestureDetector(
        onLongPress: widget.onLongPress ?? () => _maybeBlockAuthor(context, album),
        child: AlbumListTile(
          album: album,
          imgHost: widget.imgHost,
          heroTag: _heroTag,
          onPressed: () => _openWithHaptic(
            () => _openAlbumDetail(
              context,
              album: album,
              heroTag: _heroTag,
            ),
          ),
        ),
      ),
    );
  }
}

/// 长按作品卡片 → 确认后屏蔽该作品的作者。
Future<void> _maybeBlockAuthor(BuildContext context, AlbumSummary album) async {
  final author = album.author.trim();
  if (author.isEmpty) return;
  final strings = context.l10n;
  final confirmed = await showFloatingDialog<bool>(
    context: context,
    child: AlertDialog(
      title: strings.blockActionAuthor,
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(strings.cancel),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(strings.confirm),
        ),
      ],
      child: Text(author),
    ),
  );
  if (confirmed != true) return;
  // 对话框是异步的，期间发起方（卡片 / 列表项）可能已经被销毁；
  // 这里先确认还在树上，再往下用 context 读 AppState、弹 Banner。
  if (!context.mounted) return;
  context.read<AppState>().addBlockedAuthor(author);
  BannerHost.maybeOf(context)?.show(
    strings.blockAddedName(author),
    level: BannerLevel.success,
  );
}

/// 旧 `M3ECard` 每次打开都带一次轻触觉（`M3EHapticFeedback.light`）；prism 的
/// `Card` 只有墨迹 / sparkle，没有触觉，所以在这里补回同样的手感。
void _openWithHaptic(VoidCallback open) {
  HapticFeedback.lightImpact();
  open();
}

/// 横滑小卡的封面：走 `PageImageLoader` 的既有管线（UA / Referer / 三层缓存 /
/// 并发合并），引用计数与 `lib/ui/album_card.dart` 里的封面完全一致 ——
/// `load` 拿到的 `ui.Image` 必须在 dispose 时 `release`，否则那张图永远淘汰不掉。
///
/// 封面不做乱序还原：`ImageUnscrambler.segmentCount` 只在 `aid < scrambleId` 时
/// 返回 0，所以这里固定传 `(aid: 0, scrambleId: 1)` 让管线原样解码。
///
/// 待对齐：`lib/ui/album_card.dart` 目前只有网格 / 列表两种形态，没有小卡形态，
/// 所以这段是本地实现；等它提供 compact 变体后换成那个组件、删掉这里。
class _CompactCover extends StatefulWidget {
  const _CompactCover({required this.url, this.borderRadius = BorderRadius.zero});

  final String url;
  final BorderRadius borderRadius;

  @override
  State<_CompactCover> createState() => _CompactCoverState();
}

class _CompactCoverState extends State<_CompactCover> {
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
  void didUpdateWidget(covariant _CompactCover oldWidget) {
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
    // 空 URL 或没拿到 CDN 前缀的相对地址（以 `/` 开头）当失败处理，占位块是
    // 稳定的，不会出现「空框跳一下」。测试里的 `imgHost` 为空，走这一支，不联网。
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
    // 占位色 = 卡片内的下一级表面（block），所以加载前后都不会跳。
    final fill = context.raisedSurfaceLevel.colorOf(scheme);
    final image = _image;
    return ClipRSuperellipse(
      borderRadius: widget.borderRadius,
      child: ColoredBox(
        color: fill,
        child: SizedBox.expand(
          child: AnimatedSwitcher(
            duration: _fade,
            switchInCurve: Curves.easeOut,
            child: image == null
                ? SizedBox.expand(
                    key: const ValueKey<String>('placeholder'),
                    child: _placeholder(scheme),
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
      ),
    );
  }

  Widget _placeholder(ColorScheme scheme) {
    return Center(
      child: _failed
          ? GlyphIcon(
              AppGlyphs.photos,
              size: 20,
              color: scheme.onSurfaceVariant.opacity38,
            )
          : null,
    );
  }
}
