import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

import '../l10n/l10n.dart';

import '../core/download_service.dart';
import '../ui/icons/icons.dart';
import '../ui/states.dart';

/// 选页分享面板：列出已下载页，勾选后分享为 zip 或多图。
class SharePagesSheet extends StatefulWidget {
  const SharePagesSheet({super.key, required this.item});

  final DownloadItem item;

  @override
  State<SharePagesSheet> createState() => _SharePagesSheetState();
}

class _SharePagesSheetState extends State<SharePagesSheet> {
  List<String> _pages = const <String>[];
  final Set<String> _selected = <String>{};
  bool _loading = true;
  bool _sharing = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final pages = await DownloadService.instance.listPages(widget.item);
    if (!mounted) return;
    setState(() {
      _pages = pages;
      _loading = false;
    });
  }

  void _toggle(String name) {
    setState(() {
      if (_selected.contains(name)) {
        _selected.remove(name);
      } else {
        _selected.add(name);
      }
    });
  }

  Future<void> _shareZip({required bool all}) async {
    if (_sharing) return;
    setState(() => _sharing = true);
    final names = all || _selected.isEmpty ? null : _selected.toList();
    final ok = await DownloadService.instance.shareZip(widget.item, names: names);
    if (mounted) setState(() => _sharing = false);
    if (!mounted) return;
    BannerHost.maybeOf(context)?.show(
      ok ? context.l10n.shareStartedZip : context.l10n.shareFailed,
      level: ok ? BannerLevel.success : BannerLevel.error,
    );
  }

  Future<void> _shareImages() async {
    if (_sharing || _selected.isEmpty) return;
    setState(() => _sharing = true);
    final ok = await DownloadService.instance.sharePages(
      widget.item,
      _selected.toList(),
    );
    if (mounted) setState(() => _sharing = false);
    if (!mounted) return;
    BannerHost.maybeOf(context)?.show(
      ok ? context.l10n.shareStartedImages : context.l10n.shareFailed,
      level: ok ? BannerLevel.success : BannerLevel.error,
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, context.appBarInset + 8, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Text(
                context.l10n.shareSelection(_pages.length, _selected.length),
                style: AppTextStyle.footnote.of(context).copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
              ),
              const Spacer(),
              TextButton(
                onPressed: _pages.isEmpty
                    ? null
                    : () => setState(() {
                        if (_selected.length == _pages.length) {
                          _selected.clear();
                        } else {
                          _selected
                            ..clear()
                            ..addAll(_pages);
                        }
                      }),
                child: Text(
                  _selected.length == _pages.length ? context.l10n.shareClearSelection : context.l10n.shareSelectAll,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          // 用 Card 作按钮：避免液态玻璃按压快照在窄栏里产生重影。
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Card(
                onPressed: _sharing ? null : () => _shareZip(all: true),
                padding: const EdgeInsets.symmetric(vertical: 14),
                child: Center(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      GlyphIcon(AppGlyphs.share, size: 18),
                      SizedBox(width: 8),
                      Text(context.l10n.shareZipWhole),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Card(
                onPressed: _sharing || _selected.isEmpty
                    ? null
                    : () => _shareZip(all: false),
                padding: const EdgeInsets.symmetric(vertical: 14),
                child: Center(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      const GlyphIcon(AppGlyphs.share, size: 18),
                      SizedBox(width: 8),
                      Text(context.l10n.shareZipSelected(_selected.length)),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Card(
                onPressed: _sharing || _selected.isEmpty
                    ? null
                    : _shareImages,
                padding: const EdgeInsets.symmetric(vertical: 14),
                child: Center(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      GlyphIcon(AppGlyphs.photos, size: 18),
                      SizedBox(width: 8),
                      Text(context.l10n.shareImagesSelected),
                    ],
                  ),
                ),
              ),
            ],
          ),
          Flexible(
          child: _loading
              ? const Center(child: ActivityIndicator(size: 24))
              : _pages.isEmpty
                  ? Padding(
                      padding: EdgeInsets.all(32),
                      child: JmEmpty(message: context.l10n.shareNoPages),
                    )
                  : ListView.builder(
                      shrinkWrap: true,
                      itemCount: _pages.length,
                      itemBuilder: (context, index) {
                        final name = _pages[index];
                        final checked = _selected.contains(name);
                        return Card(
                          onPressed: () => _toggle(name),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 10,
                          ),
                          child: Row(
                            children: <Widget>[
                              Container(
                                width: 20,
                                height: 20,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: checked
                                        ? scheme.primary
                                        : scheme.onSurfaceVariant,
                                    width: 2,
                                  ),
                                  color: checked
                                      ? scheme.primary
                                      : const Color(0x00000000),
                                ),
                                child: checked
                                    ? GlyphIcon(
                                        AppGlyphs.check,
                                        color: scheme.onPrimary,
                                        size: 14,
                                      )
                                    : null,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  name,
                                  style: AppTextStyle.subheadline.of(context),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
        ),
        ],
      ),
    );
  }
}
