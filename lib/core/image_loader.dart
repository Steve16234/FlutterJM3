import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:http/http.dart' as http;
import '../l10n/jm_strings.dart';

import 'image_unscramble.dart';
import 'page_cache.dart';

/// 页图加载器：缓存 -> 下载 -> 解码 -> 必要时还原乱序。
///
/// 缓存策略见 [PageCache]（解码图 / 原始字节 / 磁盘三层），所以退出阅读器
/// 再进来、甚至重启 App，都不会重新下载已经看过的页。
class PageImageLoader {
  PageImageLoader({http.Client? client, PageCache? cache})
      : _client = client ?? http.Client(),
        _cache = cache ?? PageCache.instance;

  /// 全局共享实例：所有阅读器共用一个缓存池。
  static final PageImageLoader shared = PageImageLoader();

  static const Map<String, String> _headers = <String, String>{
    'User-Agent': 'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36',
    'Referer': 'https://18comic.vip/',
    'Accept': 'image/avif,image/webp,image/*,*/*;q=0.8',
  };

  final http.Client _client;
  final PageCache _cache;

  /// 同一 URL 的并发请求合并成一个。
  final Map<String, Future<void>> _inflight = <String, Future<void>>{};

  /// 解码并发闸门：拖动进度条时可能瞬间请求几十页，若每页都同步解码一帧
  /// RGBA（约 25MB），内存与 CPU 会瞬间打满，表现为「完全无法动的卡死」。
  /// 这里把「解码 + 乱序还原」限制在最多 [_maxDecodes] 个并发内，其余排队。
  static const int _maxDecodes = 3;
  int _activeDecodes = 0;
  final List<Completer<void>> _decodeWaiters = <Completer<void>>[];

  Future<ui.Image> _decodeBounded(Uint8List data, int num) async {
    if (_activeDecodes >= _maxDecodes) {
      final gate = Completer<void>();
      _decodeWaiters.add(gate);
      await gate.future;
    }
    _activeDecodes++;
    try {
      final decoded = await _decode(data);
      if (num <= 0) return decoded;
      final restored = await ImageUnscrambler.unscramble(decoded, num);
      if (!identical(restored, decoded)) decoded.dispose();
      return restored;
    } finally {
      _activeDecodes--;
      if (_decodeWaiters.isNotEmpty) {
        _decodeWaiters.removeAt(0).complete();
      }
    }
  }

  /// 加载单页，返回已还原好的图片。
  ///
  /// 返回的 `ui.Image` 已被 `obtain`（引用计数 +1），使用方在销毁时必须调用
  /// [release]，否则该图无法被淘汰释放。
  Future<ui.Image> load({
    required String url,
    required int aid,
    required int scrambleId,
  }) async {
    final cached = _cache.obtainImage(url);
    if (cached != null) return cached;

    await _fetch(url, aid, scrambleId);
    final image = _cache.obtainImage(url);
    if (image != null) return image;

    // 极端情况：刚放进缓存就被淘汰了（单页超出预算），直接同步再取一次。
    await _fetch(url, aid, scrambleId, force: true);
    final retry = _cache.obtainImage(url);
    if (retry == null) throw StateError(JmStrings.current.errImageCache);
    return retry;
  }

  /// 预取：只塞进缓存，不占用引用计数，失败静默。
  Future<void> prefetch({
    required String url,
    required int aid,
    required int scrambleId,
  }) async {
    if (_cache.hasImage(url)) return;
    try {
      await _fetch(url, aid, scrambleId);
    } catch (_) {
      // 预取失败不影响主流程。
    }
  }

  /// 释放 [load] 拿到的引用。
  void release(String url) => _cache.releaseImage(url);

  /// 取某页的原始字节（命中内存/磁盘缓存），用于动图自动播放。
  ///
  /// 未缓存时返回 null —— 调用方不应为此主动下载，避免绕开 [load] 的统一管线。
  Future<Uint8List?> bytesOf(String url) => _cache.readBytes(url);

  /// 字节是否为可自动播放的动图（GIF / APNG / 动画 WebP）。
  static bool isAnimated(Uint8List bytes) {
    if (bytes.length < 12) return false;
    // GIF87a / GIF89a
    if (bytes[0] == 0x47 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x38) {
      return true;
    }
    // APNG：ASCII "acTL" 出现在 PNG 头部之后。
    if (bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4e &&
        bytes[3] == 0x47) {
      const actl = <int>[0x61, 0x63, 0x54, 0x4c];
      final limit = bytes.length < 512 ? bytes.length : 512;
      for (var i = 8; i + 4 <= limit; i++) {
        if (bytes[i] == actl[0] &&
            bytes[i + 1] == actl[1] &&
            bytes[i + 2] == actl[2] &&
            bytes[i + 3] == actl[3]) {
          return true;
        }
      }
      return false;
    }
    // 动画 WebP："RIFF....WEBP" 且含 "ANIM"。
    if (bytes.length >= 16 &&
        bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x45 &&
        bytes[10] == 0x42 &&
        bytes[11] == 0x50) {
      const anim = <int>[0x41, 0x4e, 0x49, 0x4d];
      for (var i = 12; i + 4 <= bytes.length; i++) {
        if (bytes[i] == anim[0] &&
            bytes[i + 1] == anim[1] &&
            bytes[i + 2] == anim[2] &&
            bytes[i + 3] == anim[3]) {
          return true;
        }
      }
    }
    return false;
  }

  Future<void> _fetch(
    String url,
    int aid,
    int scrambleId, {
    bool force = false,
  }) {
    if (!force) {
      final running = _inflight[url];
      if (running != null) return running;
    }
    late final Future<void> future;
    future = _download(url, aid, scrambleId).whenComplete(() {
      if (identical(_inflight[url], future)) _inflight.remove(url);
    });
    _inflight[url] = future;
    return future;
  }

  Future<void> _download(String url, int aid, int scrambleId) async {
    final bytes = await _loadBytes(url);

    final num = ImageUnscrambler.segmentCount(
      scrambleId: scrambleId,
      aid: aid,
      fileName: ImageUnscrambler.fileNameOf(url),
    );

    // 解码 + 乱序还原走并发闸门，避免拖动跳页时瞬间解码爆炸导致卡死。
    final image = await _decodeBounded(bytes, num);

    _cache.putImage(url, image);
  }

  Future<Uint8List> _loadBytes(String url) async {
    final cached = await _cache.readBytes(url);
    if (cached != null) return cached;

    final res = await _client
        .get(Uri.parse(url), headers: _headers)
        .timeout(const Duration(seconds: 30));

    if (res.statusCode != 200 || res.bodyBytes.isEmpty) {
      throw StateError(JmStrings.current.errImageLoad(res.statusCode));
    }

    unawaited(_cache.writeBytes(url, res.bodyBytes));
    return res.bodyBytes;
  }

  static Future<ui.Image> _decode(Uint8List data) async {
    final codec = await ui.instantiateImageCodec(data);
    try {
      final frame = await codec.getNextFrame();
      return frame.image;
    } finally {
      codec.dispose();
    }
  }

  /// 关闭网络连接。共享实例不要调用（[shared] 随进程存活）。
  void dispose() {
    _inflight.clear();
    _client.close();
  }
}
