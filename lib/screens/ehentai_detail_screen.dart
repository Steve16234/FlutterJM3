import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

import '../core/ehentai_client.dart';
import '../core/ehentai_download_service.dart';
import '../core/ehentai_models.dart';
import '../core/image_format.dart';
import '../ui/icons/icons.dart';
import '../l10n/l10n.dart';
import '../state/app_state.dart';
import '../ui/page.dart';
import 'ehentai_image.dart';

/// E-Hentai 詳情 / 閱讀页：先抓詳情（showkey/mpvkey），再一次解析每頁原圖 URL
/// 並以可捲動大圖列表顯示（EH 原圖需逐頁 showpage，不能一次性拼 URL）。
class EhDetailScreen extends StatefulWidget {
  const EhDetailScreen({super.key, required this.gallery});

  final EhGallery gallery;

  @override
  State<EhDetailScreen> createState() => _EhDetailScreenState();
}

class _EhDetailScreenState extends State<EhDetailScreen> {
  EhDetail? _detail;
  String? _error;
  bool _loading = true;

  /// index → 已解析出的圖片 URL 快取（showpage 每頁一次）。
  final Map<int, EhImage> _imageUrls = <int, EhImage>{};

  StreamSubscription<List<EhDownloadTask>>? _dlSub;
  EhDownloadTask? _dlTask;
  String? _dlMessage;

  @override
  void dispose() {
    _dlSub?.cancel();
    super.dispose();
  }

  /// 下载前先询问范围与格式：避免十几万页的画廊一次下载爆量。
  Future<void> _startDownload() async {
    final detail = _detail;
    if (detail == null) return;
    final svc = context.app.ehentaiDownloadService;
    if (svc.taskOf(detail)?.running == true) return;

    final total = detail.gallery.pages > 0
        ? detail.gallery.pages
        : detail.pageUrls.length;
    if (total <= 0) return;

    final range = await _promptRange(total, svc.format);
    if (!mounted || range == null) return;

    setState(() => _dlMessage = null);
    _dlSub?.cancel();
    _dlSub = svc.stream.listen((_) {
      if (mounted) setState(() => _dlTask = svc.taskOf(detail));
    });
    final ok = await svc.downloadAll(
      detail,
      start: range.start,
      end: range.end,
      format: range.format,
    );
    if (!mounted) return;
    final task = svc.taskOf(detail);
    setState(() {
      _dlTask = task;
      _dlMessage = ok
          ? context.l10n.ehDownloadDone
          : (task?.error ?? context.l10n.ehDownloadFail);
    });
  }

  Future<_EhRange?> _promptRange(int total, ImageFormat currentFormat) async {
    final s = context.l10n;
    final startCtrl = TextEditingController(text: '1');
    final endCtrl = TextEditingController(text: '$total');
    ImageFormat picked = currentFormat;

    return showFloatingDialog<_EhRange>(
      context: context,
      child: StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: s.ehDownloadRangeTitle,
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(s.cancel),
            ),
            FilledButton(
              onPressed: () {
                final st = int.tryParse(startCtrl.text.trim());
                final en = int.tryParse(endCtrl.text.trim());
                final start = st ?? 1;
                final end = en ?? total;
                final valid = start >= 1 &&
                    end <= total &&
                    start <= end;
                if (!valid) {
                  Navigator.of(context).pop();
                  if (mounted) {
                    setState(() => _dlMessage = s.ehDownloadRangeInvalid.replaceAll('{max}', '$total'));
                  }
                  return;
                }
                Navigator.of(context).pop(
                  _EhRange(start: start, end: end, format: picked),
                );
              },
              child: Text(s.confirm),
            ),
          ],
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(s.ehDownloadRangeHint, style: context.listCaptionStyle),
              const SizedBox(height: 12),
              Row(
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(s.ehDownloadStartPage, style: context.listCaptionStyle),
                        const SizedBox(height: 4),
                        TextField(
                          controller: startCtrl,
                          keyboardType: TextInputType.number,
                          inputFormatters: <TextInputFormatter>[
                            FilteringTextInputFormatter.digitsOnly,
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(s.ehDownloadEndPage, style: context.listCaptionStyle),
                        const SizedBox(height: 4),
                        TextField(
                          controller: endCtrl,
                          keyboardType: TextInputType.number,
                          inputFormatters: <TextInputFormatter>[
                            FilteringTextInputFormatter.digitsOnly,
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(s.ehDownloadFormat, style: context.listCaptionStyle),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                children: <Widget>[
                  for (final f in ImageFormat.values)
                    TextButton(
                      onPressed: () => setDialogState(() => picked = f),
                      child: Text(
                        picked == f
                            ? '✓ ${f.storageName.toUpperCase()}'
                            : f.storageName.toUpperCase(),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final detail = await context.app.ehentai.detail(widget.gallery);
      if (!mounted) return;
      setState(() {
        _detail = detail;
        _loading = false;
      });
    } on EhException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.message;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '$e';
      });
    }
  }

  Future<EhImage?> _imageAt(int index) async {
    final cached = _imageUrls[index];
    if (cached != null) return cached;
    final detail = _detail;
    if (detail == null) return null;
    try {
      final img = await context.app.ehentai.imageUrl(detail, index);
      _imageUrls[index] = img;
      return img;
    } on EhException {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final detail = _detail;
    return JmPage(
      title: detail?.gallery.title ?? context.l10n.ehDetailTitle,
      actions: detail == null
          ? const <JmBarAction>[]
          : <JmBarAction>[
              JmBarAction(
                glyph: AppGlyphs.download,
                label: context.l10n.ehDownload,
                tooltip: context.l10n.ehDownload,
                onPressed: _startDownload,
              ),
            ],
      body: _body(context),
    );
  }

  Widget _body(BuildContext context) {
    if (_loading) return const Center(child: Spinner());
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: _load,
                child: Text(context.l10n.ehRetry),
              ),
            ],
          ),
        ),
      );
    }
    final detail = _detail;
    if (detail == null) return const SizedBox.shrink();

    final pages = detail.gallery.pages > 0 ? detail.gallery.pages : 1;
    return CustomScrollView(
      slivers: <Widget>[
        SliverToBoxAdapter(child: _info(context, detail)),
        SliverList.builder(
          itemCount: pages,
          itemBuilder: (context, index) => _PageImage(
            index: index,
            resolve: _imageAt,
            client: context.app.ehentai,
          ),
        ),
      ],
    );
  }

  Widget _info(BuildContext context, EhDetail detail) {
    final s = context.l10n;
    final g = detail.gallery;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, context.appBarInset + 8, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(g.title, style: context.listTitleStyle),
          if (g.subTitle.isNotEmpty) ...<Widget>[
            const SizedBox(height: 4),
            Text(g.subTitle, style: context.listCaptionStyle),
          ],
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: <Widget>[
              if (g.category.isNotEmpty) Chip(label: g.category),
              if (g.pages > 0) Chip(label: '${g.pages} ${s.ehPages}'),
              if (g.uploader.isNotEmpty) Chip(label: g.uploader),
              if (g.posted.isNotEmpty) Chip(label: g.posted),
            ],
          ),
          if (detail.tags.isNotEmpty) ...<Widget>[
            const SizedBox(height: 8),
            Text(detail.tags.join(' · '), style: context.listCaptionStyle),
          ],
          if (_dlTask != null || _dlMessage != null) ...<Widget>[
            const SizedBox(height: 10),
            _downloadStatus(context),
          ],
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  Widget _downloadStatus(BuildContext context) {
    final s = context.l10n;
    final task = _dlTask;
    if (_dlMessage != null) {
      return Row(
        children: <Widget>[
          const GlyphIcon(AppGlyphs.checkCircle, size: 16),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              _dlMessage!,
              style: context.listCaptionStyle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      );
    }
    if (task == null) return const SizedBox.shrink();
    final pct = (task.progress * 100).round();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            const GlyphIcon(AppGlyphs.download, size: 16),
            const SizedBox(width: 6),
            Text(
              '${s.ehDownloading} ${task.done}/${task.total}'
              '${task.failed > 0 ? ' · ${s.ehDownloadFail} ${task.failed}' : ''}',
              style: context.listCaptionStyle,
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: task.progress,
            minHeight: 6,
          ),
        ),
        const SizedBox(height: 2),
        Text('$pct%', style: context.listCaptionStyle),
      ],
    );
  }
}

/// 下载范围询问结果（1-based，含端点）。
class _EhRange {
  const _EhRange({required this.start, required this.end, required this.format});

  final int start;
  final int end;
  final ImageFormat format;
}

/// 單頁大圖：首次進入視窗才解析 showpage URL（懒加载），带 Referer 顯示。
class _PageImage extends StatefulWidget {
  const _PageImage({
    required this.index,
    required this.resolve,
    required this.client,
  });

  final int index;
  final Future<EhImage?> Function(int index) resolve;
  final EhClient client;

  @override
  State<_PageImage> createState() => _PageImageState();
}

class _PageImageState extends State<_PageImage> {
  EhImage? _img;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _resolve();
  }

  Future<void> _resolve() async {
    final img = await widget.resolve(widget.index);
    if (!mounted) return;
    setState(() {
      _img = img;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final img = _img;
    if (img != null) {
      return EhImageWidget(
        url: img.url,
        client: widget.client,
        referer: img.referer,
        fit: BoxFit.contain,
        width: double.infinity,
      );
    }
    return SizedBox(
      height: 320,
      child: Center(
        child: _loading
            ? const Spinner()
            : Text(context.l10n.ehImageFailed),
      ),
    );
  }
}
