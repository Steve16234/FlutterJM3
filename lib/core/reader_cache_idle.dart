import 'dart:async';

import 'page_cache.dart';

/// 阅读缓存空闲管理：没有任何阅读页打开、且 5 分钟没再阅读时自动清空页图缓存。
///
/// 每次进出阅读页都会重置计时；只要还有一个阅读页在前台就不清。
/// 清的是 [PageCache]（解码图 / 原始字节 / 磁盘三层），不影响下载的离线漫画。
class ReaderCacheIdle {
  ReaderCacheIdle._();

  static const Duration idleTimeout = Duration(minutes: 5);

  static int _activeReaders = 0;
  static Timer? _timer;

  /// 有阅读页进入前台。
  static void enter() {
    _cancel();
    _activeReaders++;
  }

  /// 阅读页离开（关闭 / 切到后台）。开始倒计时，时间到且仍无阅读页则清缓存。
  static void leave() {
    if (_activeReaders > 0) _activeReaders--;
    if (_activeReaders > 0) return;
    _cancel();
    _timer = Timer(idleTimeout, () {
      if (_activeReaders == 0) unawaited(PageCache.instance.clear());
    });
  }

  /// App 回到前台：只要有阅读页活跃就取消计时。
  static void resumed() {
    if (_activeReaders > 0) _cancel();
  }

  /// App 进入后台：若没有阅读页活跃，开始倒计时。
  static void paused() {
    if (_activeReaders == 0) leave();
  }

  static void _cancel() {
    _timer?.cancel();
    _timer = null;
  }
}
