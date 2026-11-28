import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';

import '../core/pixiv_models.dart';
import '../l10n/l10n.dart';
import '../state/app_state.dart';
import '../ui/icons/icons.dart';
import '../ui/page.dart';
import '../ui/states.dart';
import 'pixiv_image.dart';
import 'pixiv_work_screen.dart';

/// Pixiv 本地收藏 / 已下载列表。
///
/// 收藏是「本地收藏」（元数据离线保存），下载记录指向本地文件。
/// 官方云端收藏请从 Pixiv 主页登录后在账号里查看（双轨隔离）。
class PixivCollectionScreen extends StatefulWidget {
  const PixivCollectionScreen({super.key});

  @override
  State<PixivCollectionScreen> createState() => _PixivCollectionScreenState();
}

class _PixivCollectionScreenState extends State<PixivCollectionScreen> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final s = context.l10n;
    return JmPage(
      title: s.pixivCollections,
      actions: <JmBarAction>[],
      bottom: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: SizedBox(
          height: 40,
          child: SegmentedControl<int>(
            onGlass: true,
            segments: <(int, String)>[
              (0, s.pixivTabFavorites),
              (1, s.pixivTabDownloads),
            ],
            value: _tab,
            onChanged: (v) => setState(() => _tab = v),
          ),
        ),
      ),
      body: _tab == 0 ? _favorites(context) : _downloads(context),
    );
  }

  Widget _favorites(BuildContext context) {
    final favs = context.select<AppState, List<PixivIllust>>(
      (app) => app.pixivStore.favorites,
    );
    if (favs.isEmpty) {
      return JmEmpty(
        message: context.l10n.pixivNoFavorites,
        hint: context.l10n.pixivNoFavoritesHint,
      );
    }
    return ListView.separated(
      padding: EdgeInsets.fromLTRB(16, 8, 16, 24 + context.bottomInset),
      itemCount: favs.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, i) {
        final illust = favs[i];
        final app = context.app;
        final url = pixivImageUrl(
          illust.cover,
          imageHost: app.pixivImageHost,
          quality: app.pixivQuality,
        );
        return Card(
          onPressed: () => Navigator.of(context).push(
            CardPageRoute<void>(
              builder: (_) => PixivWorkScreen(illust: illust),
            ),
          ),
          radius: AppCorner.lg,
          padding: const EdgeInsets.all(8),
          child: Row(
            children: <Widget>[
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(
                  width: 64,
                  height: 64,
                  child: PixivImage(url: url, client: app.pixiv),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      illust.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.listTitleStyle,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${illust.userName} · ${illust.pageCount}P',
                      style: context.listCaptionStyle,
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: context.l10n.pixivLocalFavRemove,
                onPressed: () => context.app.togglePixivFavorite(illust),
                icon: GlyphIcon(
                  AppGlyphs.removeCircle,
                  color: context.colorScheme.error,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _downloads(BuildContext context) {
    final dl = context.select<AppState, Map<String, String>>(
      (app) => app.pixivStore.downloads,
    );
    if (dl.isEmpty) {
      return JmEmpty(
        message: context.l10n.pixivNoDownloads,
        hint: context.l10n.pixivNoDownloadsHint,
      );
    }
    final entries = dl.entries.toList()..sort((a, b) => b.key.compareTo(a.key));
    return ListView.separated(
      padding: EdgeInsets.fromLTRB(16, 8, 16, 24 + context.bottomInset),
      itemCount: entries.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, i) {
        final e = entries[i];
        final exists = File(e.value).existsSync();
        return Card(
          radius: AppCorner.lg,
          inert: true,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: <Widget>[
              GlyphIcon(
                exists ? AppGlyphs.checkCircle : AppGlyphs.warning,
                color: exists
                    ? context.colorScheme.primary
                    : context.colorScheme.error,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(e.key, style: context.listTitleStyle),
                    const SizedBox(height: 4),
                    Text(
                      exists ? e.value : context.l10n.pixivFileMissing,
                      style: context.listCaptionStyle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
