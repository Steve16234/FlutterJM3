import 'dart:convert';

import 'package:http/http.dart' as http;

import 'http_client.dart';

/// 一条「有新版本」的信息。
class UpdateInfo {
  const UpdateInfo({
    required this.tag,
    required this.version,
    required this.notes,
    required this.apkUrl,
    required this.apkName,
    this.buildNumber,
    this.apkSize = 0,
    this.releaseUrl = '',
  });

  /// 原始 tag（形如 `build-23` 或 `v1.2.3`）。
  final String tag;

  /// 展示用的版本名（`build-23` / `1.2.3`）。
  final String version;

  /// Release 说明（可能为空）。
  final String notes;

  /// APK 的 GitHub 直链。
  final String apkUrl;

  /// APK 文件名。
  final String apkName;

  /// 若 tag 是 `build-N` 形式，这里是 N（CI 用构建号发版）。
  final int? buildNumber;

  /// Release API 给的 APK 字节数，用于下载完成后校验是否完整。
  /// 为 0 表示服务端没给，此时跳过大小校验。
  final int apkSize;

  /// Release 页面地址（`html_url`）。桌面端点「下载」时交给浏览器打开。
  final String releaseUrl;

  /// 优先镜像的下载地址。
  String get mirrorUrl => '${UpdateService.mirrorPrefix}$apkUrl';

  /// 依次尝试的下载地址：稳定镜像 → 备用镜像 → GitHub 源站。
  ///
  /// 镜像会断流返回半个包（HTTP 200 但实际字节不足），单靠一个镜像 + 状态
  /// 成功判定会拿到损坏的 APK，所以多个地址都试，并配合 [apkSize] 校验。
  List<String> get downloadUrls => <String>[
        '${UpdateService.mirrorPrefix}$apkUrl',
        '${UpdateService.mirrorFallbackPrefix}$apkUrl',
        apkUrl,
      ];
}

/// 检查 GitHub Releases 是否有新版本。
///
/// 网络策略：**优先镜像站，失败再走源站**（与下载一致），因为国内直连
/// api.github.com 经常超时。
class UpdateService {
  const UpdateService({this.client});

  final http.Client? client;

  /// 开源仓库。
  static const String repo = 'Steve16234/FlutterJM3';

  /// GitHub 仓库主页（设置页展示 / 打开用）。
  static const String repoUrl = 'https://github.com/$repo';

  /// 主镜像前缀。ghfast.top 实测能完整返回大文件（36 MB APK）。
  static const String mirrorPrefix = 'https://ghfast.top/';

  /// 备用镜像前缀。gh-proxy.com 实测会中途断流（HTTP 200 但字节不足），
  /// 只作兜底，且下载后必须用 [UpdateInfo.apkSize] 校验完整性。
  static const String mirrorFallbackPrefix = 'https://gh-proxy.com/';

  /// 构建时注入的版本号，与 Release tag 的 `build-N` 同源。
  ///
  /// CI 用 `--dart-define=JM_BUILD=${{ github.run_number }}` 写入；本地
  /// `flutter build apk` 不传，值为 0，代表「开发版」。
  ///
  /// 为什么不能用 APK 里的 versionCode：它来自 `pubspec.yaml` 的 `+24`，
  /// 只有手动改版本才会变；而 tag 的 N 是 GitHub Actions 的运行序号，
  /// 每推送一次就 +1。拿 24 去和 28 比永远「有新版本」，装完最新的包还是 24，
  /// 于是每次检查都提示更新。构建号必须由 CI 注入才能和 tag 对齐。
  static const int buildStamp = int.fromEnvironment('JM_BUILD');

  static const String _originApi =
      'https://api.github.com/repos/$repo/releases/latest';

  /// 依次尝试的 API 地址：镜像在前，源站在后。
  static const List<String> _apiCandidates = <String>[
    '$mirrorPrefix$_originApi',
    _originApi,
  ];

  Future<UpdateInfo?> checkLatest({
    required String currentVersion,
    int? localBuild,
  }) async {
    final httpClient = client ?? JmHttpClient.create();
    for (final url in _apiCandidates) {
      try {
        final res = await httpClient
            .get(
              Uri.parse(url),
              headers: const <String, String>{
                'Accept': 'application/vnd.github+json',
                'User-Agent': 'FlutterJM3-updater',
              },
            )
            .timeout(const Duration(seconds: 12));
        if (res.statusCode != 200) continue;
        final json = jsonDecode(utf8.decode(res.bodyBytes));
        if (json is! Map) continue;
        final info = _parse(json);
        if (info == null) continue;
        if (isNewerThan(
          info,
          currentVersion: currentVersion,
          localBuild: localBuild,
        )) {
          return info;
        }
        return null; // 拿到最新版了，且不比当前新
      } catch (_) {
        // 换下一个候选地址。
      }
    }
    throw const UpdateException('无法连接更新服务器');
  }

  /// 更新是否比当前版本新。
  ///
  /// 仓库用 CI 的 `build-N` 作为 tag，所以优先按构建号比较；只有 tag 是
  /// 语义化版本时才按 `x.y.z` 比。
  ///
  /// [localBuild] 为当前安装包的构建号，默认取编译期注入的 [buildStamp]。
  /// 拿不到（0）说明这是本地构建的开发版，不提示更新 —— 本地包通常就是
  /// 最新代码，提示只会造成「没推送也说有更新」的误报。
  static bool isNewerThan(
    UpdateInfo info, {
    required String currentVersion,
    int? localBuild,
  }) {
    final latestBuild = info.buildNumber;
    if (latestBuild != null) {
      final stamp = localBuild ?? buildStamp;
      if (stamp <= 0) return false;
      return latestBuild > stamp;
    }
    return isNewer(info.version, currentVersion);
  }

  UpdateInfo? _parse(Map<dynamic, dynamic> json) {
    final tag = '${json['tag_name'] ?? ''}'.trim();
    if (tag.isEmpty) return null;
    final notes = '${json['body'] ?? ''}';
    final assets = (json['assets'] as List?)?.whereType<Map>();
    String? apkUrl;
    String? apkName;
    int apkSize = 0;
    for (final asset in assets ?? const <Map>[]) {
      final name = '${asset['name'] ?? ''}';
      final url = '${asset['browser_download_url'] ?? ''}';
      if (name.toLowerCase().endsWith('.apk') && url.isNotEmpty) {
        apkUrl = url;
        apkName = name;
        final rawSize = asset['size'];
        apkSize = rawSize is int
            ? rawSize
            : int.tryParse('${rawSize ?? ''}') ?? 0;
        break;
      }
    }
    if (apkUrl == null) return null;
    final display = tag.startsWith('v') || tag.startsWith('V')
        ? tag.substring(1)
        : tag;
    final releaseUrl = '${json['html_url'] ?? ''}'.trim();
    return UpdateInfo(
      tag: tag,
      version: display,
      notes: notes,
      apkUrl: apkUrl,
      apkName: apkName!,
      buildNumber: parseBuildTag(tag),
      apkSize: apkSize,
      // 拿不到 html_url（镜像改写过响应）时回落到仓库的 releases 列表。
      releaseUrl: releaseUrl.isNotEmpty
          ? releaseUrl
          : 'https://github.com/$repo/releases/tag/$tag',
    );
  }

  /// `build-23` / `BUILD-23` → 23；其它形式返回 null。
  static int? parseBuildTag(String tag) {
    final match = RegExp(r'^build-(\d+)$', caseSensitive: false).firstMatch(
      tag.trim(),
    );
    return match == null ? null : int.tryParse(match.group(1)!);
  }

  /// 从 `1.0.0+7` 里取构建号 7；没有 `+` 时返回 0。
  static int parseBuildNumber(String version) {
    final plus = version.indexOf('+');
    if (plus < 0) return 0;
    return int.tryParse(version.substring(plus + 1).trim()) ?? 0;
  }

  /// `v1.2.3+4` → `1.2.3`。
  static String normalizeVersion(String raw) {
    var value = raw.trim();
    if (value.startsWith('v') || value.startsWith('V')) {
      value = value.substring(1);
    }
    final plus = value.indexOf('+');
    if (plus >= 0) value = value.substring(0, plus);
    final dash = value.indexOf('-');
    if (dash >= 0) value = value.substring(0, dash);
    return value;
  }

  /// 版本比较：按 `.` 切段逐段数字比较，缺位补 0。
  static bool isNewer(String latest, String current) =>
      _isNewer(normalizeVersion(latest), normalizeVersion(current));

  static bool _isNewer(String latest, String current) {
    final a = latest.split('.').map((e) => int.tryParse(e) ?? 0).toList();
    final b = current.split('.').map((e) => int.tryParse(e) ?? 0).toList();
    final length = a.length > b.length ? a.length : b.length;
    for (var i = 0; i < length; i++) {
      final x = i < a.length ? a[i] : 0;
      final y = i < b.length ? b[i] : 0;
      if (x != y) return x > y;
    }
    return false;
  }
}

class UpdateException implements Exception {
  const UpdateException(this.message);

  final String message;

  @override
  String toString() => message;
}
