import 'package:flutter_test/flutter_test.dart';
import 'package:flutterjm/core/update_service.dart';

UpdateInfo _info(String tag, {int? buildNumber, int apkSize = 0}) => UpdateInfo(
  tag: tag,
  version: tag.replaceFirst(RegExp('^[vV]'), ''),
  notes: '',
  apkUrl: 'https://example.com/app.apk',
  apkName: 'app.apk',
  buildNumber: buildNumber,
  apkSize: apkSize,
);

void main() {
  group('版本解析', () {
    test('归一化去掉 v 前缀与 build 后缀', () {
      expect(UpdateService.normalizeVersion('v1.2.3'), '1.2.3');
      expect(UpdateService.normalizeVersion('1.2.3+45'), '1.2.3');
      expect(UpdateService.normalizeVersion('1.2.3-beta.1'), '1.2.3');
    });

    test('CI 的 build-N tag 解析出构建号', () {
      expect(UpdateService.parseBuildTag('build-23'), 23);
      expect(UpdateService.parseBuildTag('BUILD-7'), 7);
      expect(UpdateService.parseBuildTag('v1.0.0'), isNull);
    });

    test('从 pubspec 版本里取构建号', () {
      expect(UpdateService.parseBuildNumber('1.0.0+1'), 1);
      expect(UpdateService.parseBuildNumber('1.0.0'), 0);
    });
  });

  group('新版本判定', () {
    test('build-N 按构建号比较（仓库实际发版形式）', () {
      // 当前构建号 1，最新 build-23 → 有更新
      expect(
        UpdateService.isNewerThan(
          _info('build-23', buildNumber: 23),
          currentVersion: '1.0.0',
          localBuild: 1,
        ),
        isTrue,
      );
      // 当前构建号更大 → 不是更新
      expect(
        UpdateService.isNewerThan(
          _info('build-5', buildNumber: 5),
          currentVersion: '1.0.0',
          localBuild: 9,
        ),
        isFalse,
      );
    });

    test('本地构建没有 JM_BUILD，不把 build-N 当成更新', () {
      // localBuild 缺省时取编译期注入值；测试环境没有注入，为 0。
      expect(
        UpdateService.isNewerThan(
          _info('build-99', buildNumber: 99),
          currentVersion: '1.0.0',
        ),
        isFalse,
      );
    });

    test('语义化 tag 按 x.y.z 比较', () {
      expect(
        UpdateService.isNewerThan(
          _info('v1.1.0'),
          currentVersion: '1.0.9',
        ),
        isTrue,
      );
      expect(
        UpdateService.isNewerThan(
          _info('v1.0.0'),
          currentVersion: '1.0.0',
        ),
        isFalse,
      );
    });
  });

  group('下载地址', () {
    test('主镜像 ghfast 在前，备用镜像与源站兜底', () {
      final urls = _info('build-1').downloadUrls;
      expect(urls.length, 3);
      expect(urls[0], contains('ghfast.top'));
      expect(urls[1], contains('gh-proxy.com'));
      expect(urls[2], 'https://example.com/app.apk');
    });
  });
}
