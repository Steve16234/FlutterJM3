import 'package:flutter_test/flutter_test.dart';
import 'package:flutterjm/core/http_client.dart';

/// Windows「系统代理」的解析逻辑。
///
/// Dart 的 `HttpClient` 只读环境变量，不认注册表里的系统代理；这两个纯函数
/// 就是把它补上的全部逻辑，所以单独测：
/// `reg query` 的输出格式，以及 `ProxyServer` 的单值 / 按协议两种写法。
void main() {
  group('parseProxyServer', () {
    test('单值 host:port', () {
      expect(JmHttpClient.parseProxyServer('127.0.0.1:7890'), '127.0.0.1:7890');
    });

    test('按协议分开时优先取 https', () {
      expect(
        JmHttpClient.parseProxyServer(
          'http=127.0.0.1:7890;https=127.0.0.1:7891;socks=127.0.0.1:7892',
        ),
        '127.0.0.1:7891',
      );
    });

    test('只有 http 时取 http', () {
      expect(
        JmHttpClient.parseProxyServer('http=10.0.0.2:3128'),
        '10.0.0.2:3128',
      );
    });

    test('只配了 socks 时视作直连', () {
      expect(JmHttpClient.parseProxyServer('socks=127.0.0.1:7892'), isNull);
    });

    test('缺端口补 80', () {
      expect(JmHttpClient.parseProxyServer('proxy.example'), 'proxy.example:80');
    });

    test('空值 / 空串视作直连', () {
      expect(JmHttpClient.parseProxyServer(''), isNull);
      expect(JmHttpClient.parseProxyServer('   '), isNull);
      expect(JmHttpClient.parseProxyServer('http=;https='), isNull);
    });
  });

  group('proxyFromRegQuery', () {
    test('ProxyEnable=1 时返回 ProxyServer', () {
      const output = r'''
HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Internet Settings
    ProxyEnable    REG_DWORD    0x1
    ProxyServer    REG_SZ       127.0.0.1:7890
    ProxyOverride  REG_SZ       <local>
''';
      expect(JmHttpClient.proxyFromRegQuery(output), '127.0.0.1:7890');
    });

    test('ProxyEnable=0 时视作直连', () {
      const output = r'''
    ProxyEnable    REG_DWORD    0x0
    ProxyServer    REG_SZ       127.0.0.1:7890
''';
      expect(JmHttpClient.proxyFromRegQuery(output), isNull);
    });

    test('没有 ProxyEnable（从没配过代理）时视作直连', () {
      const output = r'''
HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Internet Settings
    ProxyOverride  REG_SZ       <local>
''';
      expect(JmHttpClient.proxyFromRegQuery(output), isNull);
    });

    test('ProxyEnable 写成十进制 1 也能识别', () {
      const output = r'''
    ProxyEnable    REG_DWORD    1
    ProxyServer    REG_SZ       10.0.0.2:3128
''';
      expect(JmHttpClient.proxyFromRegQuery(output), '10.0.0.2:3128');
    });
  });
}
