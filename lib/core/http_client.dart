import 'dart:io';

import 'package:flutter/foundation.dart' show visibleForTesting;import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

/// 全局 HTTP 客户端工厂。
///
/// 为什么不用裸 `http.Client()`：**Windows 上 Dart 不读「系统代理」**。
/// `HttpClient` 只认 `http_proxy` / `https_proxy` 环境变量，而 Clash、v2rayN
/// 这类工具给的「系统代理」只写进注册表
/// `HKCU\Software\Microsoft\Windows\CurrentVersion\Internet Settings`。
/// 漫画站与图片 CDN 大多要经代理才连得上，所以桌面上建客户端时顺手读一次
/// 注册表（结果缓存，只读一次），把 `host:port` 设成 `findProxy`。
///
/// 其它平台保持 Dart 默认行为（Linux / macOS 的代理一般也会写同名环境变量，
/// `HttpClient` 自己就能读到）。
class JmHttpClient {
  const JmHttpClient._();

  static const String _inetSettingsKey =
      r'HKCU\Software\Microsoft\Windows\CurrentVersion\Internet Settings';

  static String? _proxy;
  static bool _probed = false;

  /// 建一个带系统代理的客户端。调用方负责 `close()`。
  static http.Client create() {
    final inner = HttpClient();
    final proxy = systemProxy();
    if (proxy != null) {
      inner.findProxy = (Uri uri) => 'PROXY $proxy';
    }
    return IOClient(inner);
  }

  /// 系统代理 `host:port`；没配置或读不到时返回 null（= 直连）。
  static String? systemProxy() {
    if (_probed) return _proxy;
    _probed = true;
    if (!Platform.isWindows) return null;
    try {
      final result = Process.runSync('reg', <String>['query', _inetSettingsKey]);
      if (result.exitCode != 0) return null;
      _proxy = proxyFromRegQuery('${result.stdout}');
    } catch (_) {
      _proxy = null;
    }
    return _proxy;
  }

  /// 解析 `reg query` 的输出（`ProxyEnable` / `ProxyServer` 两行）。
  ///
  /// 输出形如：
  /// ```
  ///     ProxyEnable    REG_DWORD    0x1
  ///     ProxyServer    REG_SZ       127.0.0.1:7890
  /// ```
  @visibleForTesting
  static String? proxyFromRegQuery(String output) {
    String? valueOf(String name) {
      final pattern = RegExp(
        '^\\s*${RegExp.escape(name)}\\s+REG_\\w+\\s+(.+?)\\s*\$',
        multiLine: true,
        caseSensitive: false,
      );
      return pattern.firstMatch(output)?.group(1);
    }

    final enabled = valueOf('ProxyEnable');
    if (enabled == null) return null;
    final bool on;
    if (enabled.toLowerCase().startsWith('0x')) {
      on = (int.tryParse(enabled.substring(2), radix: 16) ?? 0) != 0;
    } else {
      on = (int.tryParse(enabled) ?? 0) != 0;
    }
    if (!on) return null;

    final server = valueOf('ProxyServer');
    if (server == null) return null;
    return parseProxyServer(server);
  }

  /// 把注册表里的 `ProxyServer` 归一成 `host:port`。
  ///
  /// 可能是单值 `127.0.0.1:7890`，也可能是按协议分开的
  /// `http=127.0.0.1:7890;https=127.0.0.1:7890;socks=127.0.0.1:7891`。
  /// Dart 的 `findProxy` 只支持 HTTP 代理，所以只取 http / https 那两个；
  /// 只配了 socks 的情况返回 null（当作直连，免得把 HTTP 请求发给 socks 端口）。
  @visibleForTesting
  static String? parseProxyServer(String raw) {
    var value = raw.trim();
    if (value.isEmpty) return null;
    if (value.contains('=')) {
      final byScheme = <String, String>{};
      for (final part in value.split(';')) {
        final index = part.indexOf('=');
        if (index <= 0) continue;
        final scheme = part.substring(0, index).trim().toLowerCase();
        final host = part.substring(index + 1).trim();
        if (scheme.isNotEmpty && host.isNotEmpty) byScheme[scheme] = host;
      }
      value = byScheme['https'] ?? byScheme['http'] ?? '';
    }
    if (value.isEmpty) return null;
    if (!value.contains(':')) value = '$value:80';
    return value;
  }
}
