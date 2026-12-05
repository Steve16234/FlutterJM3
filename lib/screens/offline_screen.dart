import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

import '../core/download_service.dart';
import '../core/offline_read_source.dart';
import '../screens/offline_reader_screen.dart';
import '../screens/share_screen.dart';
import '../l10n/l10n.dart';
import '../ui/icons/icons.dart';
import '../ui/page.dart';
import '../ui/section.dart';
import '../ui/states.dart';

/// 离线漫画页：查看下载进度、管理已下载章节。
class OfflineScreen extends StatefulWidget {
  const OfflineScreen({super.key});

  @override
  State<OfflineScreen> createState() => _OfflineScreenState();
}

class _OfflineScreenState extends State<OfflineScreen>
    with AutomaticKeepAliveClientMixin {
  List<DownloadItem> _items = <DownloadItem>[];
  String? _rootPath;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    // 必须先从磁盘读索引：启动后第一次进下载页时服务里的列表还是空的。
    unawaited(DownloadService.instance.ensureLoaded());
    _items = DownloadService.instance.items;
    DownloadService.instance.stream.listen((items) {
      if (mounted) setState(() => _items = items);
    });
    _loadRoot();
  }

  Future<void> _loadRoot() async {
    try {
      final path = await const MethodChannel('flutterjm/storage')
          .invokeMethod<String>('rootPath');
      if (mounted) setState(() => _rootPath = path);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final active = _items.where(
      (e) => e.status == DownloadStatus.downloading ||
          e.status == DownloadStatus.queued,
    ).length;

    return JmPage(
      title: context.l10n.tabOffline,
      showBack: false,
      body: _items.isEmpty
          ? JmEmpty(
              message: context.l10n.offlineEmptyTitle,
              hint: context.l10n.offlineEmptyBody,
            )
          : ListView(
              padding: EdgeInsets.fromLTRB(
                16,
                context.appBarInset + 4,
                16,
                24 + context.bottomInset,
              ),
              children: <Widget>[
                if (active > 0)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(
                      context.l10n.offlineDownloading(active),
                      style: AppTextStyle.footnote.of(context).copyWith(
                            color: context.colorScheme.primary,
                          ),
                    ),
                  ),
                SectionHeader(title: context.l10n.offlineDownloadList(_items.length)),
                SectionCard(
                  children: <Widget>[
                    for (final item in _items)
                      _DownloadRow(item: item, rootPath: _rootPath),
                  ],
                ),
                if (_rootPath != null) ...<Widget>[
                  SizedBox(height: 16),
                  Text(
                    context.l10n.offlineStorage(_rootPath ?? ''),
                    style: AppTextStyle.caption2.of(context).copyWith(
                          color: context.colorScheme.onSurfaceVariant,
                        ),
                  ),
                ],
              ],
            ),
    );
  }
}

class _DownloadRow extends StatelessWidget {
  const _DownloadRow({required this.item, this.rootPath});

  final DownloadItem item;
  final String? rootPath;

  String _statusText(BuildContext context) {
    switch (item.status) {
      case DownloadStatus.downloading:
        final speed = item.speedBps;
        final speedText = speed > 0 ? ' · ${_formatSpeed(speed)}' : '';
        if (item.total > 0) {
          return context.l10n.offlineProgress(item.progress, item.total, item.method) + speedText;
        }
        final bytes = item.downloadedBytes;
        final sizeText = bytes > 0 ? ' · ${_formatBytes(bytes)}' : '';
        return context.l10n.offlineDownloadingNow + sizeText + speedText;
      case DownloadStatus.queued:
        return context.l10n.offlineQueued;
      case DownloadStatus.done:
        return context.l10n.offlineDone +
              (item.method.isNotEmpty ? ' · ${item.method}' : '');
      case DownloadStatus.failed:
        return context.l10n.offlineFailed(item.error ?? '');
      case DownloadStatus.canceled:
        return context.l10n.offlineCancelled;
    }
  }

  static String _formatSpeed(double bps) {
    if (bps >= 1024 * 1024) return '${(bps / 1024 / 1024).toStringAsFixed(1)} MB/s';
    if (bps >= 1024) return '${(bps / 1024).toStringAsFixed(0)} KB/s';
    return '${bps.toStringAsFixed(0)} B/s';
  }

  static String _formatBytes(int bytes) {
    if (bytes >= 1024 * 1024) return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
    if (bytes >= 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
    return '$bytes B';
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final progress = item.total > 0 ? item.progress / item.total : 0.0;
    // 页数：下载完成用 total，下载中用 progress/total，都没有则不展示。
    final pageText = item.total > 0
        ? (item.status == DownloadStatus.downloading
            ? '${item.progress}/${item.total} ${context.l10n.offlinePageUnit}'
            : '${item.total} ${context.l10n.offlinePageUnit}')
        : '';
    // 标题用作品名（放大），章节名不再是主标题；页数用小子。
    final titleText =
        item.albumTitle.isNotEmpty ? item.albumTitle : item.chapterTitle;
    final chapterLabel = item.chapterTitle.trim();
    // 章节名只在能补充信息时保留：单章的「全本（60 页）」本身已含页数，不重复。
    final showChapter = chapterLabel.isNotEmpty &&
        chapterLabel != titleText &&
        (pageText.isEmpty || !chapterLabel.contains(pageText));
    final subtitleText = pageText.isEmpty
        ? (showChapter ? chapterLabel : '')
        : (showChapter ? '$pageText · $chapterLabel' : pageText);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          // 左边封面预览（3:4 竖版）：直接用已下载的第一页，不走网络。
          ClipRSuperellipse(
            borderRadius: BorderRadius.all(Radius.circular(AppCorner.sm)),
            child: SizedBox(
              width: 56,
              height: 74,
              child: _OfflineCover(item: item),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  titleText,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyle.title3.of(context),
                ),
                if (subtitleText.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 2),
                  // 页数（以及可选的章节名）用小字展示。
                  Text(
                    subtitleText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyle.caption2.of(context).copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                  ),
                ],
                const SizedBox(height: 4),
                Wrap(
                  spacing: 4,
                  runSpacing: 0,
                  children: <Widget>[
                    if (item.status == DownloadStatus.done) ...<Widget>[
                      TextButton.icon(
                        onPressed: () => BaseNavigator.push<void>(
                          context,
                          OfflineReaderScreen(item: item),
                        ),
                        icon: GlyphIcon(AppGlyphs.book, size: 18),
                        label: Text(context.l10n.offlineRead),
                      ),
                      TextButton.icon(
                        onPressed: () => BaseNavigator.push<void>(
                          context,
                          ShareScreen(item: item),
                        ),
                        icon: GlyphIcon(AppGlyphs.share, size: 18),
                        label: Text(context.l10n.offlineShare),
                      ),
                    ],
                    if (item.status == DownloadStatus.failed ||
                        item.status == DownloadStatus.canceled)
                      TextButton.icon(
                        onPressed: () => DownloadService.instance.retry(item),
                        icon: GlyphIcon(AppGlyphs.refresh, size: 18),
                        label: Text(context.l10n.retry),
                      ),
                    TextButton(
                      onPressed: () => DownloadService.instance.remove(item),
                      child: Text(context.l10n.offlineRemove),
                    ),
                  ],
                ),
                if (item.status == DownloadStatus.downloading)
                  LinearProgressIndicator(value: item.total > 0 ? progress : null),
                const SizedBox(height: 2),
                Text(
                  _statusText(context),
                  style: AppTextStyle.caption2.of(context).copyWith(
                        color: item.status == DownloadStatus.failed
                            ? scheme.error
                            : scheme.onSurfaceVariant,
                      ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 离线章节封面：直接用已下载的第一页（下载回来第一页就是封面），完全不走网络。
/// 复用 [OfflineReadSource] 的解码与 PageCache 引用计数，dispose 时归还引用。
class _OfflineCover extends StatefulWidget {
  const _OfflineCover({required this.item});

  final DownloadItem item;

  @override
  State<_OfflineCover> createState() => _OfflineCoverState();
}

class _OfflineCoverState extends State<_OfflineCover> {
  late OfflineReadSource _source = OfflineReadSource(widget.item);
  ui.Image? _image;
  String? _heldPath;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void didUpdateWidget(covariant _OfflineCover oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.item.key != widget.item.key) {
      _release();
      _image = null;
      _source = OfflineReadSource(widget.item);
      unawaited(_load());
    }
  }

  @override
  void dispose() {
    _release();
    super.dispose();
  }

  void _release() {
    final path = _heldPath;
    if (path == null) return;
    _heldPath = null;
    _source.release(path);
  }

  Future<void> _load() async {
    try {
      final pages = await _source.pages();
      if (pages.isEmpty) return;
      final first = pages.first;
      final image = await _source.loadPage(first);
      if (!mounted || widget.item.key != _source.download.key) {
        _source.release(first);
        return;
      }
      _release();
      _heldPath = first;
      if (mounted) setState(() => _image = image);
    } catch (_) {
      // 本地页还没下完 / 已丢失：留空占位，不影响其余信息展示。
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final fill = context.raisedSurfaceLevel.next.colorOf(scheme);
    final image = _image;
    return ColoredBox(
      color: fill,
      child: image == null
          ? Center(
              child: GlyphIcon(
                AppGlyphs.photos,
                size: 20,
                color: scheme.onSurfaceVariant.opacity38,
              ),
            )
          : RawImage(
              image: image,
              fit: BoxFit.cover,
              filterQuality: FilterQuality.medium,
            ),
    );
  }
}
