import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:flutterjm3_plus/core/search_options.dart';
import 'package:flutterjm3_plus/core/settings_store.dart';
import 'package:flutterjm3_plus/core/theme_mode.dart';
import 'package:flutterjm3_plus/state/app_state.dart';

void main() {
  late Directory tmp;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('jm_settings_test');
  });

  tearDown(() async {
    if (await tmp.exists()) await tmp.delete(recursive: true);
  });

  test('设置写入后可被新实例读回', () async {
    await SettingsStore(directory: tmp).write(
      const AppSettings(
        themeMode: JmThemeMode.dark,
        searchHistory: <String>['黑客', '催眠'],
      ),
    );

    final read = await SettingsStore(directory: tmp).read();
    expect(read.themeMode, JmThemeMode.dark);
    expect(read.searchHistory, <String>['黑客', '催眠']);
  });

  test('没有存档时返回默认值', () async {
    final read = await SettingsStore(directory: Directory('${tmp.path}/sub'))
        .read();
    expect(read.themeMode, JmThemeMode.system);
    expect(read.searchHistory, isEmpty);
    // 液态玻璃默认开启；不支持的设备可在设置页打开「低性能模式」关闭。
    expect(read.liquidGlass, isTrue);
  });

  test('液态玻璃开关可持久化', () async {
    await SettingsStore(directory: tmp).write(
      const AppSettings(liquidGlass: true),
    );
    final read = await SettingsStore(directory: tmp).read();
    expect(read.liquidGlass, isTrue);
  });

  test('旧版存档的 liquidGlass=false 不盖掉新版默认开启', () async {
    // 旧版（默认关）写过 liquidGlass 键；新版换用 glassEnabled 键，
    // 且低性能模式是全新语义，旧值应当被忽略，玻璃仍默认开启。
    final file = File('${tmp.path}${Platform.pathSeparator}'
        '${SettingsStore.fileName}');
    file.writeAsStringSync(
      '{"themeMode":"system","searchHistory":[],"liquidGlass":false}',
    );
    final read = await SettingsStore(directory: tmp).read();
    expect(read.liquidGlass, isTrue);
  });

  test('存档损坏时回落到默认值，不影响启动', () async {
    final dir = Directory('${tmp.path}/corrupt')
      ..createSync(recursive: true);
    File('${dir.path}${Platform.pathSeparator}${SettingsStore.fileName}')
        .writeAsStringSync('{ 这不是 json');

    final read = await SettingsStore(directory: dir).read();
    expect(read.themeMode, JmThemeMode.system);
    expect(read.searchHistory, isEmpty);
  });

  test('切到深色后「重启」仍是深色', () async {
    final first = AppState(settings: SettingsStore(directory: tmp));
    await first.restoreSettings();
    expect(first.themeMode, JmThemeMode.system);

    first.setThemeMode(JmThemeMode.dark);
    await Future<void>.delayed(const Duration(milliseconds: 80));
    first.dispose();

    final second = AppState(settings: SettingsStore(directory: tmp));
    await second.restoreSettings();
    expect(second.themeMode, JmThemeMode.dark);
    second.dispose();
  });

  test('搜索历史也会被记住', () async {
    final first = AppState(settings: SettingsStore(directory: tmp));
    await first.restoreSettings();
    first.addSearchHistory('  催眠  ');
    first.addSearchHistory('无修正');
    await Future<void>.delayed(const Duration(milliseconds: 80));
    first.dispose();

    final second = AppState(settings: SettingsStore(directory: tmp));
    await second.restoreSettings();
    expect(second.searchHistory, <String>['无修正', '催眠']);
    second.dispose();
  });

  test('清空搜索历史也会落盘', () async {
    final first = AppState(settings: SettingsStore(directory: tmp));
    await first.restoreSettings();
    first.addSearchHistory('abc');
    await Future<void>.delayed(const Duration(milliseconds: 60));
    first.clearSearchHistory();
    await Future<void>.delayed(const Duration(milliseconds: 80));
    first.dispose();

    final second = AppState(settings: SettingsStore(directory: tmp));
    await second.restoreSettings();
    expect(second.searchHistory, isEmpty);
    second.dispose();
  });

  test('损坏的布尔字段不会连带丢掉登录态与主题', () async {
    // 修复回归：手改/损坏的存档里 glassEnabled 若是
    // 字符串，`as bool?` 会抛 TypeError 使整次 read 落入 catch，默认值把
    // 已保存的 jwtToken 也一起吞掉。现在用 `is bool` 守卫后不应再发生。
    final file = File('${tmp.path}${Platform.pathSeparator}'
        '${SettingsStore.fileName}');
    file.writeAsStringSync(jsonEncode(<String, dynamic>{
      'themeMode': 'dark',
      'jwtToken': 'token-abc',
      'glassEnabled': 'true', // 故意写错类型
    }));
    final read = await SettingsStore(directory: tmp).read();
    expect(read.themeMode, JmThemeMode.dark);
    expect(read.jwtToken, 'token-abc');
    expect(read.liquidGlass, isTrue); // 错误类型回落默认
  });

  test('搜索偏好（排序/时间/范围/历史上限/开关）可持久化', () async {
    await SettingsStore(directory: tmp).write(
      const AppSettings(
        searchOrder: SearchOrder.likes,
        searchTime: SearchTime.week,
        searchScope: SearchScope.author,
        searchHistoryLimit: 20,
        autoCompleteQuery: false,
        searchDirectWhenId: false,
      ),
    );
    final read = await SettingsStore(directory: tmp).read();
    expect(read.searchOrder, SearchOrder.likes);
    expect(read.searchTime, SearchTime.week);
    expect(read.searchScope, SearchScope.author);
    expect(read.searchHistoryLimit, 20);
    expect(read.autoCompleteQuery, isFalse);
    expect(read.searchDirectWhenId, isFalse);
  });

  test('搜索偏好损坏值安全回落到默认，不丢其他设置', () async {
    final file = File('${tmp.path}${Platform.pathSeparator}'
        '${SettingsStore.fileName}');
    file.writeAsStringSync(jsonEncode(<String, dynamic>{
      'jwtToken': 'token-keep',
      'searchOrder': 123, // 错误类型
      'searchTime': <String>[], // 错误类型
      'searchHistoryLimit': 9999, // 超范围
      'autoCompleteQuery': 'yes', // 错误类型
    }));
    final read = await SettingsStore(directory: tmp).read();
    expect(read.jwtToken, 'token-keep');
    expect(read.searchOrder, SearchOrder.latest);
    expect(read.searchTime, SearchTime.all);
    expect(read.searchHistoryLimit,
        SettingsStore.maxSearchHistoryLimit); // 钳制到上限
    expect(read.autoCompleteQuery, isTrue);
  });

  test('AppState 历史上限按设置值裁剪，searchDefaults 映射 API 参数', () async {
    final app = AppState(settings: SettingsStore(directory: tmp));
    await app.restoreSettings();

    // 默认：latest 的 o 为空（不传），time=a，scope 空（不传）。
    expect(app.searchDefaults['order'], isNull);
    expect(app.searchDefaults['time'], 'a');
    expect(app.searchDefaults['scope'], isNull);

    app.setSearchOrder(SearchOrder.views);
    app.setSearchScope(SearchScope.tag);
    expect(app.searchDefaults['order'], 'mv');
    expect(app.searchDefaults['scope'], '3');

    // 历史上限收紧到 5。
    app.setSearchHistoryLimit(5);
    for (var i = 0; i < 10; i++) {
      app.addSearchHistory('词$i');
    }
    expect(app.searchHistory.length, 5);
    expect(app.searchHistory.first, '词9');

    app.dispose();
  });

  test('枚举 fromStorage 兼容存储名与 API 值', () async {
    expect(SearchOrder.fromStorage('likes'), SearchOrder.likes);
    expect(SearchOrder.fromStorage('tf'), SearchOrder.likes);
    expect(SearchOrder.fromStorage('nope'), SearchOrder.latest);
    expect(SearchTime.fromStorage('w'), SearchTime.week);
    expect(SearchScope.fromStorage('actor'), SearchScope.actor);
  });

  test('玻璃品质默认省电档，可持久化，损坏值回落', () async {
    // 默认：省电档。
    final first = AppState(settings: SettingsStore(directory: tmp));
    await first.restoreSettings();
    expect(first.glassQuality, GlassQuality.standard);
    first.setGlassQuality(GlassQuality.ultra);
    await Future<void>.delayed(const Duration(milliseconds: 80));
    first.dispose();

    // 换一个实例读回，仍是 ultra。
    final second = AppState(settings: SettingsStore(directory: tmp));
    await second.restoreSettings();
    expect(second.glassQuality, GlassQuality.ultra);
    second.dispose();

    // 损坏的存档值（非 ultra 字符串）回落到省电档，且不丢登录态。
    await File('${tmp.path}/settings.json').writeAsString(jsonEncode({
      'jwtToken': 'glass-token',
      'glassQuality': 'ultra ultra',
    }));
    final read = await SettingsStore(directory: tmp).read();
    expect(read.glassQuality, GlassQuality.standard);
    expect(read.jwtToken, 'glass-token');
  });

  test('捕获 DPR 上限默认 2x，可持久化，off 映射为不限制', () async {
    // 默认 2x；off 档的 value 为 null（不限制）。
    final app = AppState(settings: SettingsStore(directory: tmp));
    await app.restoreSettings();
    expect(app.captureDprCap, CaptureDprCap.d2);
    expect(app.captureDprCap.value, 2.0);
    expect(CaptureDprCap.off.value, isNull);
    expect(CaptureDprCap.d15.value, 1.5);

    app.setCaptureDprCap(CaptureDprCap.off);
    await Future<void>.delayed(const Duration(milliseconds: 80));
    app.dispose();

    final second = AppState(settings: SettingsStore(directory: tmp));
    await second.restoreSettings();
    expect(second.captureDprCap, CaptureDprCap.off);
    second.dispose();

    // 损坏值回落到 2x。
    expect(CaptureDprCap.fromStorage('garbage'), CaptureDprCap.d2);
    expect(CaptureDprCap.fromStorage('d15'), CaptureDprCap.d15);
  });
}
