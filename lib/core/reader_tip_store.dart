import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// 阅读页「点击页数输入跳转」首次提示的一次性标记。
///
/// 跟着应用 support 目录里的 reader_tips.json 走，重启 App 也只提示一次；
/// 和设置项分开存，避免为了一个布尔值改动整份 AppSettings 的读写/判等链路。
class ReaderTipStore {
  ReaderTipStore._();

  static const String _fileName = 'reader_tips.json';
  static const String _key = 'pageJumpHintShown';

  static bool? _cached;

  /// 是否还没展示过提示。
  static Future<bool> shouldShowPageJumpHint() async {
    final cached = _cached;
    if (cached != null) return !cached;
    final file = await _file();
    if (file != null && await file.exists()) {
      try {
        final decoded = jsonDecode(await file.readAsString());
        if (decoded is Map && decoded[_key] is bool) {
          _cached = decoded[_key] as bool;
          return !_cached!;
        }
      } catch (_) {}
    }
    _cached = false;
    return true;
  }

  /// 提示开始展示时落盘，中途杀进程也不会重复弹。
  static Future<void> markPageJumpHintShown() async {
    _cached = true;
    final file = await _file();
    if (file == null) return;
    try {
      await file.writeAsString(
        jsonEncode(<String, dynamic>{_key: true}),
        flush: true,
      );
    } catch (_) {}
  }

  static Future<File?> _file() async {
    try {
      final dir = await getApplicationSupportDirectory();
      if (!await dir.exists()) await dir.create(recursive: true);
      return File('${dir.path}${Platform.pathSeparator}$_fileName');
    } catch (_) {
      return null;
    }
  }
}
