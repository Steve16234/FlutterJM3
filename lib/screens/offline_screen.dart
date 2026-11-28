import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

import '../core/download_service.dart';
import '../core/ehentai_download_service.dart';
import '../core/external_offline.dart';
import '../core/pixiv_download_service.dart';
import '../state/app_state.dart';
import '../screens/external_preview_screen.dart';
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
  List<ExternalOfflineItem> _external = <ExternalOfflineItem>[];
  String? _rootPath;

  /// E 站 / Pixiv 下载完成事件订阅。IndexedStack 下本页只 build 一次，
  /// 必须主动监听下载服务流，否则下载完切回来永远是首次扫描的旧结果。
  StreamSubscription<List<EhDownloadTask>>? _ehSub;
  StreamSubscription<List<PixivDownloadTask>>? _pixivSub;
  bool _scanning = false;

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
    unawaited(_scanExternal());

    // 关键：监听两个外部下载服务的流。任务完成时（running=false）或进度更新
    // 都会 emit；这里用「是否有已完成任务」触发重扫，避免每页 emit 都扫磁盘。
    final app = context.app;
    _ehSub = app.ehentaiDownloadService.stream.listen((tasks) {
      if (tasks.any((t) => !t.running && t.zipPath != null)) {
        unawaited(_scanExternal());
      }
    });
    _pixivSub = app.pixivDownloadService.stream.listen((tasks) {
      if (tasks.any((t) => !t.running)) unawaited(_scanExternal());
    });
  }

  @override
  void dispose() {
    _ehSub?.cancel();
    _pixivSub?.cancel();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // 从别的 tab 下载完再切回来时重新扫描外部下载。
    unawaited(_scanExternal());
  }

  /// 扫描 Pixiv / E-Hentai 下载，让它们与 JM 一起出现在「离线」页。
  /// [_scanning] 防止多个 stream 事件并发重入导致重复列表刷新。
  Future<void> _scanExternal() async {
    if (_scanning) return;
    _scanning = true;
    try {
      final scanner = ExternalOfflineScanner(
        pixivStore: context.app.pixivStore,
      );
      final items = await scanner.scan();
      if (mounted) setState(() => _external = items);
    } finally {
      _scanning = false;
    }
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

    final hasAny = _items.isNotEmpty || _external.isNotEmpty;
    final pixivItems =
        _external.where((e) => e.source == 'pixiv').toList(growable: false);
    final ehItems =
        _external.where((e) => e.source == 'ehentai').toList(growable: false);

    return JmPage(
      title: context.l10n.tabOffline,
      showBack: false,
      body: !hasAny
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
                if (_items.isNotEmpty) ...<Widget>[
                  SectionHeader(
                    title: context.l10n.offlineDownloadList(_items.length),
                  ),
                  SectionCard(
                    children: <Widget>[
                      for (final item in _items)
                        _DownloadRow(item: item, rootPath: _rootPath),
                    ],
                  ),
                ],
                if (pixivItems.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 16),
                  SectionHeader(title: context.l10n.offlineSourcePixiv),
                  SectionCard(
                    children: <Widget>[
                      for (final item in pixivItems) _ExternalRow(item: item),
                    ],
                  ),
                ],
                if (ehItems.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 16),
                  SectionHeader(title: context.l10n.offlineSourceEhentai),
                  SectionCard(
                    children: <Widget>[
                      for (final item in ehItems) _ExternalRow(item: item),
                    ],
                  ),
                ],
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

/// Pixiv / E-Hentai 已下载条目的展示行：显示来源、标题、张数。
/// 点击整行或「预览」进入本地展开预览（可缩放）；「分享」走系统分享原文件。
class _ExternalRow extends StatelessWidget {
  const _ExternalRow({required this.item});

  final ExternalOfflineItem item;

  Future<void> _open() async {
    if (item.paths.isEmpty) return;
    await DownloadService.instance.shareExternal(item.paths, item.title);
  }

  void _preview(BuildContext context) {
    BaseNavigator.push<void>(context, ExternalPreviewScreen(item: item));
  }

  static String _formatBytes(int bytes) {
    if (bytes >= 1024 * 1024) {
      return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
    }
    if (bytes >= 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
    return '$bytes B';
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final count = item.pageCount > 0
        ? context.l10n.offlinePagesDone(item.pageCount)
        : (item.isZip ? context.l10n.offlineSourceEhentai : '');
    final size = item.bytes > 0 ? ' · ${_formatBytes(item.bytes)}' : '';
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _preview(context),
        child: Row(
          children: <Widget>[
            GlyphIcon(
              item.source == 'pixiv'
                  ? AppGlyphs.photos
                  : AppGlyphs.book,
              size: 20,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyle.subheadline.of(context),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '$count$size',
                    style: AppTextStyle.caption2.of(context).copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                  ),
                ],
              ),
            ),
            TextButton.icon(
              onPressed: () => _preview(context),
              icon: GlyphIcon(AppGlyphs.eye, size: 18),
              label: Text(context.l10n.offlinePreview),
            ),
            TextButton.icon(
              onPressed: _open,
              icon: GlyphIcon(AppGlyphs.share, size: 18),
              label: Text(context.l10n.offlineShare),
            ),
          ],
        ),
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
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  item.chapterTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyle.subheadline.of(context),
                ),
              ),
              Row(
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
            ],
          ),
          const SizedBox(height: 2),
          Text(
            item.albumTitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyle.caption2.of(context).copyWith(
                  color: scheme.onSurfaceVariant,
                ),
          ),
          const SizedBox(height: 6),
          if (item.status == DownloadStatus.downloading)
            LinearProgressIndicator(value: item.total > 0 ? progress : null),
          const SizedBox(height: 4),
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
    );
  }
}
