import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

import '../l10n/l10n.dart';

import '../core/download_service.dart';
import '../ui/icons/icons.dart';
import '../ui/states.dart';

/// 章节下载面板：列出 album.series，逐个加入下载队列。
///
/// 以 bottom sheet 内容的形式使用；点击某章即入队，重复的已下载章节会跳过。
class ChapterDownloadSheet extends StatefulWidget {
  const ChapterDownloadSheet({
    super.key,
    required this.albumId,
    required this.albumTitle,
    required this.chapters,
  });

  final String albumId;
  final String albumTitle;
  final List<ChapterInfo> chapters;

  @override
  State<ChapterDownloadSheet> createState() => _ChapterDownloadSheetState();
}

class _ChapterDownloadSheetState extends State<ChapterDownloadSheet> {
  final Set<String> _downloaded = <String>{};
  /// 已点击、正在入队的章节：UI 层防抖，挡住同一帧内的多次连按。
  final Set<String> _tapping = <String>{};
  StreamSubscription<List<DownloadItem>>? _sub;

  @override
  void initState() {
    super.initState();
    _sync(DownloadService.instance.items);
    _sub = DownloadService.instance.stream.listen(_sync);
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  void _sync(List<DownloadItem> items) {
    final set = items
        .where(
          (e) => e.albumId == widget.albumId && e.status == DownloadStatus.done,
        )
        .map((e) => e.chapterId)
        .toSet();
    if (set.length != _downloaded.length ||
        !set.containsAll(_downloaded)) {
      if (mounted) {
        setState(() {
          _downloaded
            ..clear()
            ..addAll(set);
        });
      }
    }
  }

  Future<void> _download(ChapterInfo chapter) async {
    // 防抖：同一章节在本面板生命周期内只处理一次点击，连按直接忽略。
    if (!_tapping.add(chapter.id)) return;
    final banners = BannerHost.maybeOf(context);
    final strings = context.l10n;
    try {
      await DownloadService.instance.enqueue(
        albumId: widget.albumId,
        albumTitle: widget.albumTitle,
        chapter: chapter,
      );
      if (!mounted) return;
      banners?.show(
        strings.downloadAdded(chapter.name),
        level: BannerLevel.success,
      );
    } finally {
      // 保留已入队标记，直到该章进入 downloading/完成；服务层已幂等，
      // 这里只防止重复 banner。短暂延迟后解除，避免永久锁死点击。
      Future<void>.delayed(const Duration(milliseconds: 400), () {
        if (mounted) _tapping.remove(chapter.id);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.chapters.isEmpty) {
      return Padding(
        padding: EdgeInsets.all(32),
        child: JmEmpty(message: context.l10n.downloadNoChapters),
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
          child: Row(
            children: <Widget>[
              const GlyphIcon(AppGlyphs.download),
              SizedBox(width: 8),
              Text(
                context.l10n.downloadSheetTitle(widget.chapters.length),
                style: AppTextStyle.title3.of(context, emphasized: true),
              ),
            ],
          ),
        ),
        Flexible(
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: widget.chapters.length,
            itemBuilder: (context, index) {
              final chapter = widget.chapters[index];
              final done = _downloaded.contains(chapter.id);
              return Card(
                onPressed: done ? null : () => _download(chapter),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            chapter.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyle.subheadline.of(context),
                          ),
                          if (chapter.sort.isNotEmpty)
                            SizedBox(height: 2),
                          if (chapter.sort.isNotEmpty)
                            Text(
                              context.l10n.downloadSort(chapter.sort),
                              style: AppTextStyle.caption2.of(context).copyWith(
                                    color: context.colorScheme.onSurfaceVariant,
                                  ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    GlyphIcon(
                      done ? AppGlyphs.check : AppGlyphs.download,
                      color: done
                          ? context.colorScheme.primary
                          : context.colorScheme.onSurfaceVariant,
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
