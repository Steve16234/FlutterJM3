import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../core/ehentai_client.dart';
import 'pixiv_image.dart' show Spinner;

export 'pixiv_image.dart' show Spinner;

/// E-Hentai 網絡圖片：走 [EhClient.fetchBytes]（帶 Referer 防盜鏈），
/// 解碼成 ui.Image 後用 RawImage 顯示。進程內 LRU 快取原始字節。
class EhImageWidget extends StatefulWidget {
  const EhImageWidget({
    super.key,
    required this.url,
    required this.client,
    this.referer,
    this.fit = BoxFit.cover,
    this.width,
    this.height,
  });

  final String url;
  final EhClient client;
  final String? referer;
  final BoxFit fit;
  final double? width;
  final double? height;

  static final Map<String, Uint8List> _bytesCache = <String, Uint8List>{};
  static const int _maxCache = 160;

  @override
  State<EhImageWidget> createState() => _EhImageWidgetState();
}

class _EhImageWidgetState extends State<EhImageWidget> {
  ui.Image? _image;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(EhImageWidget old) {
    super.didUpdateWidget(old);
    if (old.url != widget.url) {
      _image = null;
      _error = null;
      _loading = true;
      _load();
    }
  }

  Future<void> _load() async {
    final url = widget.url;
    if (url.isEmpty) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = '圖片地址為空';
        });
      }
      return;
    }
    try {
      var bytes = EhImageWidget._bytesCache[url];
      bytes ??= await widget.client.fetchBytes(url, referer: widget.referer);
      if (EhImageWidget._bytesCache.length >= EhImageWidget._maxCache) {
        EhImageWidget._bytesCache.remove(EhImageWidget._bytesCache.keys.first);
      }
      EhImageWidget._bytesCache[url] = bytes;
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      if (!mounted) return;
      setState(() {
        _image = frame.image;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = '$e';
        });
      }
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
          ? const SizedBox(width: 20, height: 20, child: Spinner())
          : (_error != null
              ? const Padding(
                  padding: EdgeInsets.all(10),
                  child: Text('!',
                      style: TextStyle(color: Color(0xFF8E8E93), fontSize: 24)),
                )
              : null),
    );
  }
}
