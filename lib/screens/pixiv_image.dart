import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../core/pixiv_client.dart';

/// Pixiv 网络图片：走 [PixivClient.fetchBytes]（带 Referer 防盗链），
/// 解码成 `ui.Image` 后用 `RawImage` 显示，与项目里 JM 阅读器的渲染方式一致。
///
/// 进程内 LRU 缓存原始字节，避免滚动网格时反复下载同一张图。
class PixivImage extends StatefulWidget {
  const PixivImage({
    super.key,
    required this.url,
    required this.client,
    this.fit = BoxFit.cover,
    this.width,
    this.height,
  });

  final String url;
  final PixivClient client;
  final BoxFit fit;
  final double? width;
  final double? height;

  static final Map<String, Uint8List> _bytesCache = <String, Uint8List>{};
  static const int _maxCache = 120;

  @override
  State<PixivImage> createState() => _PixivImageState();
}

class _PixivImageState extends State<PixivImage> {
  ui.Image? _image;
  bool _loading = true;
  bool _failed = false;
  int _loadToken = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(PixivImage old) {
    super.didUpdateWidget(old);
    if (old.url != widget.url) {
      // 详情页 _refreshDetail() 会在 open 后换 URL；保留旧图直到新图解码成功，
      // 避免「封面正常→点进去 0.3 秒后全黑」的视觉断层。
      _loading = true;
      _failed = false;
      _load();
    }
  }

  Future<void> _retry() async {
    PixivImage._bytesCache.remove(widget.url);
    setState(() {
      _loading = true;
      _failed = false;
    });
    await _load();
  }

  Future<void> _load() async {
    final url = widget.url;
    final token = ++_loadToken;
    if (url.isEmpty) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    try {
      var bytes = PixivImage._bytesCache[url];
      bytes ??= await widget.client.fetchBytes(url);
      if (PixivImage._bytesCache.length >= PixivImage._maxCache) {
        PixivImage._bytesCache.remove(PixivImage._bytesCache.keys.first);
      }
      PixivImage._bytesCache[url] = bytes;
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      if (!mounted || token != _loadToken) return;
      setState(() {
        _image = frame.image;
        _loading = false;
        _failed = false;
      });
    } catch (_) {
      if (!mounted || token != _loadToken) return;
      // 解码失败（多为拿到 200 的 HTML 验证页）时保留旧图；没有旧图才显示错误，
      // 绝不再留下无提示的纯黑块。
      setState(() {
        _loading = false;
        _failed = _image == null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final image = _image;
    if (image != null) {
      return RawImage(
        image: image,
        fit: widget.fit,
        width: widget.width,
        height: widget.height,
      );
    }
    return Container(
      width: widget.width,
      height: widget.height,
      color: const Color(0xFF1C1C1E),
      alignment: Alignment.center,
      child: _loading
          ? const SizedBox(
              width: 20,
              height: 20,
              child: Spinner(),
            )
          : _failed
              ? _ErrorImage(onRetry: _retry)
              : null,
    );
  }
}

/// 图片加载失败时的可见提示 + 重试，取代过去的纯黑块。
class _ErrorImage extends StatelessWidget {
  const _ErrorImage({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        const Text(
          '☁',
          style: TextStyle(color: Color(0xFF8E8E93), fontSize: 26),
        ),
        const SizedBox(height: 4),
        const Text(
          '图片加载失败',
          style: TextStyle(color: Color(0xFF8E8E93), fontSize: 12),
        ),
        const SizedBox(height: 4),
        GestureDetector(
          onTap: onRetry,
          child: const Text(
            '点击重试',
            style: TextStyle(color: Color(0xFF0A84FF), fontSize: 12),
          ),
        ),
      ],
    );
  }
}

/// 极简转圈（prism 的 ActivityIndicator 需要 MeasureScope，这里用自绘避免依赖）。
class Spinner extends StatefulWidget {
  const Spinner({super.key});

  @override
  State<Spinner> createState() => _SpinnerState();
}

class _SpinnerState extends State<Spinner> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RotationTransition(
        turns: _c,
        child: CustomPaint(painter: _ArcPainter(context)),
      );
}

class _ArcPainter extends CustomPainter {
  _ArcPainter(this.context);

  final BuildContext context;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF8E8E93)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;
    final r = (size.width < size.height ? size.width : size.height) / 2 - 2;
    canvas.drawArc(
      Rect.fromCircle(center: size.center(Offset.zero), radius: r),
      0,
      1.6 * 3.14159,
      false,
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}
