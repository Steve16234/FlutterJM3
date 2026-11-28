import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:flutter/widgets.dart';

import 'jm_strings.dart';

/// 把 [JmStrings] 挂进 Flutter 的 [Localizations] 体系。
///
/// 和 prism 的 `UiLocalizations` 并行：那边管组件自带文案（返回 / 取消 /
/// 复制……），这边管应用自己的文案。两边都从 `Localizations.localeOf` 取
/// 语言，所以 `PrismApp.supportedLocales` 里列了哪几种，两边就同步切。
class JmLocalizations {
  const JmLocalizations(this.strings);

  final JmStrings strings;

  static const LocalizationsDelegate<JmLocalizations> delegate =
      _JmLocalizationsDelegate();

  /// 取当前语言的文案表；没有 [JmLocalizations]（裸 widget 测试）时回落中文。
  static JmStrings of(BuildContext context) =>
      Localizations.of<JmLocalizations>(context, JmLocalizations)?.strings ??
      JmStrings.zhHans;
}

/// `context.l10n.tabSettings` —— 页面里少写一层 `Localizations.of`。
extension JmStringsX on BuildContext {
  JmStrings get l10n => JmLocalizations.of(this);
}

class _JmLocalizationsDelegate
    extends LocalizationsDelegate<JmLocalizations> {
  const _JmLocalizationsDelegate();

  /// 四种语言 + 任何「认不出来」的系统语言都接收，由 [JmStrings.forLocale]
  /// 自己回落——不然系统语言不在列表里时 Flutter 会拿 supportedLocales 的
  /// 第一个硬顶上来，界面语言和系统语言就会对不上。
  @override
  bool isSupported(Locale locale) => true;

  @override
  Future<JmLocalizations> load(Locale locale) {
    final strings = JmStrings.forLocale(locale);
    // 数据层（网关错误、格式化工具）没有 BuildContext，读的是这个全局值。
    JmStrings.setCurrent(strings);
    return SynchronousFuture<JmLocalizations>(JmLocalizations(strings));
  }

  @override
  bool shouldReload(_JmLocalizationsDelegate old) => false;
}
