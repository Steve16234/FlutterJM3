import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

import '../core/download_service.dart';
import '../core/external_offline.dart';
import '../core/external_preview_source.dart';
import '../l10n/l10n.dart';
import '../ui/icons/icons.dart';
import '../ui/page.dart';
import '../ui/states.dart';

/// 外部离线条目（Pixiv 多图 / E-Hentai zip）的展开预览页。
///
/// 完全本地读盘，无网络请求。支持：
/// - 左右滑动切页；
/// - 捏合缩放（[InteractiveViewer]）+ 双击放大/还原；
/// - 顶栏显示 当前页/总数，并可系统分享原文件。
class ExternalPreviewScreen extends StatefulWidget {
  const ExternalPreviewScreen({super.key, required this.item});

  final ExternalOfflineItem item;

  @override
  State<ExternalPreviewScreen> createState() => _ExternalPreviewScreenState();
}

class _ExternalPreviewScreenState extends State<ExternalPreviewScreen> {
  List<Uint8List> _pages = const <Uint8List>[];
  bool _loading = true;
  int _current = 1;
  final PageController _controller = PageController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final pages = await ExternalPreviewSource(widget.item).pages();
    if (!mounted) return;
    setState(() {
      _pages = pages;
      _loading = false;
    });
  }

  void _onPageChanged(int index) {
    if (mounted) setState(() => _current = index + 1);
  }

  Future<void> _share() async {
    if (widget.item.paths.isEmpty) return;
    await DownloadService.instance.shareExternal(
      widget.item.paths,
      widget.item.title,
    );
  }

  @override
  Widget build(BuildContext context) {
    final total = _pages.length;
    return JmPage(
      title: widget.item.title,
      showBack: true,
      actions: <JmBarAction>[
        if (!_loading && total > 0)
          JmBarAction(
            glyph: AppGlyphs.share,
            tooltip: context.l10n.offlineShare,
            onPressed: _share,
          ),
      ],
      body: _loading
          ? JmLoading(label: context.l10n.offlinePreviewLoading)
          : total == 0
              ? JmEmpty(message: context.l10n.offlinePreviewEmpty)
              : Stack(
                  children: <Widget>[
                    PageView.builder(
                      controller: _controller,
                      itemCount: total,
                      onPageChanged: _onPageChanged,
                      itemBuilder: (context, index) =>
                          _ZoomableImage(bytes: _pages[index]),
                    ),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 12 + context.bottomInset * 0.3,
                      child: IgnorePointer(
                        child: Center(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0x99000000),
                              borderRadius: BorderRadius.circular(18),
                            ),
                            child: Text(
                              context.l10n.offlinePreviewPage(_current, total),
                              style: AppTextStyle.footnote.of(context).copyWith(
                                    color: const Color(0xFFFFFFFF),
                                  ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
    );
  }
}

/// 单页：捏合缩放 + 拖曳平移 + 双击放大/还原。
///
/// 解码走 `dart:ui`，复用本地字节，不经过网络也不依赖 Material 的 Image provider。
class _ZoomableImage extends StatefulWidget {
  const _ZoomableImage({required this.bytes});

  final Uint8List bytes;

  @override
  State<_ZoomableImage> createState() => _ZoomableImageState();
}

class _ZoomableImageState extends State<_ZoomableImage> {
  final TransformationController _transform = TransformationController();
  ui.Image? _image;
  double _scale = 1;

  @override
  void initState() {
    super.initState();
    _decode();
  }

  @override
  void dispose() {
    _image?.dispose();
    _transform.dispose();
    super.dispose();
  }

  Future<void> _decode() async {
    try {
      final codec = await ui.instantiateImageCodec(widget.bytes);
      final frame = await codec.getNextFrame();
      codec.dispose();
      if (!mounted) {
        frame.image.dispose();
        return;
      }
      final old = _image;
      setState(() => _image = frame.image);
      old?.dispose();
    } catch (_) {
      if (mounted) setState(() => _image = null);
    }
  }

  void _onDoubleTap() {
    // 双击在 1x 与 2.5x 间切换，并以视口中心为缩放锚点。
    final target = _scale > 1.2 ? 1.0 : 2.5;
    final size = MediaQuery.sizeOf(context);
    final center = Offset(size.width / 2, size.height / 2);
    // 以视口中心为锚点缩放：平移量 = 中心 * (1 - 倍率)。
    final matrix = Matrix4.diagonal3Values(target, target, 1)
      ..setTranslationRaw(
        center.dx * (1 - target),
        center.dy * (1 - target),
        0,
      );
    setState(() {
      _scale = target;
      _transform.value = matrix;
    });
  }

  @override
  Widget build(BuildContext context) {
    final image = _image;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onDoubleTap: _onDoubleTap,
      child: Container(
        alignment: Alignment.center,
        color: const Color(0xFF000000),
        child: image == null
            ? const Center(child: ActivityIndicator(size: 24))
            : InteractiveViewer(
                transformationController: _transform,
                minScale: 0.5,
                maxScale: 8,
                panEnabled: true,
                scaleEnabled: true,
                onInteractionEnd: (_) {
                  if (mounted) setState(() => _scale = _transform.value.getMaxScaleOnAxis());
                },
                child: Center(
                  child: RawImage(
                    image: image,
                    fit: BoxFit.contain,
                    filterQuality: FilterQuality.high,
                  ),
                ),
              ),
      ),
    );
  }
}
