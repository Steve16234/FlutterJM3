import 'dart:ui' show Locale;

/// 界面语言（领域枚举）。
///
/// 和 [JmThemeMode] 同一个思路：状态层不直接绑死在某个 UI 库的 `Locale`
/// 上，领域层自己定义一份，只有 `lib/main.dart` 负责把它映射成 `Locale`
/// 交给 `PrismApp`；设置页直接用这个枚举。
enum JmLanguage {
  /// 跟随系统：系统是四种语言之一就用它，否则回落简体中文。
  system,
  simplifiedChinese,
  traditionalChinese,
  english,
  japanese;

  /// 持久化用的字符串。
  String get storageName => switch (this) {
        JmLanguage.system => 'system',
        JmLanguage.simplifiedChinese => 'zhHans',
        JmLanguage.traditionalChinese => 'zhHant',
        JmLanguage.english => 'en',
        JmLanguage.japanese => 'ja',
      };

  static JmLanguage fromStorage(Object? value) => switch (value) {
        'zhHans' => JmLanguage.simplifiedChinese,
        'zhHant' => JmLanguage.traditionalChinese,
        'en' => JmLanguage.english,
        'ja' => JmLanguage.japanese,
        _ => JmLanguage.system,
      };

  /// 交给 `PrismApp` 的 `Locale`；[system] 返回 `null`（交给系统去解析）。
  Locale? get locale => switch (this) {
        JmLanguage.system => null,
        JmLanguage.simplifiedChinese => const Locale('zh', 'CN'),
        JmLanguage.traditionalChinese => const Locale('zh', 'TW'),
        JmLanguage.english => const Locale('en'),
        JmLanguage.japanese => const Locale('ja'),
      };

  /// 语言选择列表里的名字：一律用**该语言自己的写法**，不跟着当前界面翻译
  /// （用户在英文界面里也能一眼认出「日本語」）。
  String get nativeName => switch (this) {
        JmLanguage.system => 'System',
        JmLanguage.simplifiedChinese => '简体中文',
        JmLanguage.traditionalChinese => '繁體中文',
        JmLanguage.english => 'English',
        JmLanguage.japanese => '日本語',
      };

  /// 是否为「跟随系统」。
  bool get followsSystem => this == JmLanguage.system;
}
