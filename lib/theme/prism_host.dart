import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

import '../l10n/jm_strings.dart';
import 'prism_theme.dart';

/// prism_ui 组件自己会用到的文案。
///
/// `showSheet` / `showFloatingDialog` / `Scaffold` 的返回按钮 / `ContextMenuRegion`
/// 都会调 `UiLocalizations.of(context)`，而它在缺省会直接 assert 失败
/// （`packages/prism_ui/lib/l10n.dart:11`）。所以必须在 App 上注册这个 delegate。
///
/// 和应用的 [JmStrings] 走同一套语言判定（`JmStrings.forLocale`），
/// 这样组件文案和页面文案不会一个中文一个英文。
class JmUiLocalizations extends UiLocalizations {
  JmUiLocalizations(this._values);

  final Map<String, String> _values;

  static const LocalizationsDelegate<UiLocalizations> delegate =
      _JmUiLocalizationsDelegate();

  /// 按语言挑一张表；四种语言之外一律回落简体中文。
  static JmUiLocalizations forLocale(Locale locale) {
    final resolved = JmStrings.forLocale(locale).locale;
    final table = switch (resolved.languageCode) {
      'en' => _en,
      'ja' => _ja,
      'zh' => resolved.countryCode == 'TW' ? _zhHant : _zh,
      _ => _zh,
    };
    return JmUiLocalizations(table);
  }

  String _v(String key) => _values[key] ?? _zh[key]!;

  @override
  String get back => _v('back');

  @override
  String get cancel => _v('cancel');

  @override
  String get clearSearch => _v('clearSearch');

  @override
  String get close => _v('close');

  @override
  String get copy => _v('copy');

  @override
  String get cut => _v('cut');

  @override
  String get dialog => _v('dialog');

  @override
  String get hidePassword => _v('hidePassword');

  @override
  String get more => _v('more');

  @override
  String get noSearchResults => _v('noSearchResults');

  @override
  String get paste => _v('paste');

  @override
  String get reset => _v('reset');

  @override
  String get select => _v('select');

  @override
  String get search => _v('search');

  @override
  String get selectAll => _v('selectAll');

  @override
  String get showLess => _v('showLess');

  @override
  String get showMore => _v('showMore');

  @override
  String get showPassword => _v('showPassword');

  @override
  String get sort => _v('sort');

  @override
  String get submit => _v('submit');
}

const Map<String, String> _zh = <String, String>{
  'back': '返回',
  'cancel': '取消',
  'clearSearch': '清空搜索',
  'close': '关闭',
  'copy': '复制',
  'cut': '剪切',
  'dialog': '对话框',
  'hidePassword': '隐藏密码',
  'more': '更多',
  'noSearchResults': '没有搜索结果',
  'paste': '粘贴',
  'reset': '重置',
  'select': '选择',
  'search': '搜索',
  'selectAll': '全选',
  'showLess': '收起',
  'showMore': '展开',
  'showPassword': '显示密码',
  'sort': '排序',
  'submit': '确定',
};

const Map<String, String> _zhHant = <String, String>{
  'back': '返回',
  'cancel': '取消',
  'clearSearch': '清空搜尋',
  'close': '關閉',
  'copy': '複製',
  'cut': '剪下',
  'dialog': '對話框',
  'hidePassword': '隱藏密碼',
  'more': '更多',
  'noSearchResults': '沒有搜尋結果',
  'paste': '貼上',
  'reset': '重設',
  'select': '選取',
  'search': '搜尋',
  'selectAll': '全選',
  'showLess': '收合',
  'showMore': '展開',
  'showPassword': '顯示密碼',
  'sort': '排序',
  'submit': '確定',
};

const Map<String, String> _en = <String, String>{
  'back': 'Back',
  'cancel': 'Cancel',
  'clearSearch': 'Clear search',
  'close': 'Close',
  'copy': 'Copy',
  'cut': 'Cut',
  'dialog': 'Dialog',
  'hidePassword': 'Hide password',
  'more': 'More',
  'noSearchResults': 'No results',
  'paste': 'Paste',
  'reset': 'Reset',
  'select': 'Select',
  'search': 'Search',
  'selectAll': 'Select all',
  'showLess': 'Show less',
  'showMore': 'Show more',
  'showPassword': 'Show password',
  'sort': 'Sort',
  'submit': 'OK',
};

const Map<String, String> _ja = <String, String>{
  'back': '戻る',
  'cancel': 'キャンセル',
  'clearSearch': '検索をクリア',
  'close': '閉じる',
  'copy': 'コピー',
  'cut': '切り取り',
  'dialog': 'ダイアログ',
  'hidePassword': 'パスワードを隠す',
  'more': 'もっと見る',
  'noSearchResults': '検索結果がありません',
  'paste': '貼り付け',
  'reset': 'リセット',
  'select': '選択',
  'search': '検索',
  'selectAll': 'すべて選択',
  'showLess': '閉じる',
  'showMore': '展開',
  'showPassword': 'パスワードを表示',
  'sort': '並べ替え',
  'submit': 'OK',
};

/// PrismApp 自己会建 Theme / MeasureScope / BannerHost，但**不**建 ViewScope
/// （`packages/prism_ui/lib/view_scope.dart:25` 缺了会 assert 崩）。
/// 这一层补上它，作为 `PrismApp.home` 的包装。
class JmViewScope extends StatelessWidget {
  const JmViewScope({
    super.key,
    required this.child,
    this.windowControls = Size.zero,
  });

  final Widget child;

  /// 自绘标题栏占据的顶部区域（Windows 无边框窗口）。prism 的 sheet /
  /// sidebar 会读它给窗口按钮留出安全区；Android / 系统标题栏平台为 0。
  final Size windowControls;

  /// 宽度超过这个逻辑像素就切到桌面布局（和迁移期 PrismHost 的断点一致）。
  static const double desktopBreakpoint = 720;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.hasBoundedWidth && constraints.hasBoundedHeight
            ? constraints.biggest
            : MediaQuery.sizeOf(context);
        return ViewScope(
          size: size,
          isMobile: size.width < desktopBreakpoint,
          // 高度给的 0：标题栏用 Column 占位、不覆盖内容，所以 sheet 不需要
          // 额外让位；宽度留给系统窗口按钮区（约 3×46dp），供大页面避让。
          windowControls: windowControls,
          child: child,
        );
      },
    );
  }
}

class _JmUiLocalizationsDelegate
    extends LocalizationsDelegate<UiLocalizations> {
  const _JmUiLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) => true;

  @override
  Future<UiLocalizations> load(Locale locale) =>
      SynchronousFuture<UiLocalizations>(JmUiLocalizations.forLocale(locale));

  @override
  bool shouldReload(_JmUiLocalizationsDelegate old) => false;
}

/// prism 组件需要的运行环境。
///
/// 说明：最终形态是整个 App 都跑在 `PrismApp` 里（它自带 Theme / MeasureScope /
/// BannerHost）。迁移期还不能这么做——旧页面仍然是 Material 组件，脱离
/// `MaterialApp` 会因为没有 `Material` 祖先而崩。所以这一层在迁移阶段塞进
/// `MaterialApp.builder` 里，等所有页面都搬完，再把根换成 `PrismApp` 并删掉它。
///
/// 它补齐 prism 组件**必需但不会被自动提供**的三样东西：
/// 1. [ViewScope]：`AppBar` / `ScaffoldBar` / `showSheet` 都会读它，
///    缺了直接 assert 崩（`packages/prism_ui/lib/view_scope.dart:25`）。
/// 2. [MeasureScope]：`AppBar` / `ListRow` / `ListHeader` 的高度计算依赖它
///    （`packages/prism_ui/lib/measure.dart:99`）。
/// 3. [BannerHost]：它就是 prism 的 Toast/SnackBar 替代品。
class PrismHost extends StatelessWidget {
  const PrismHost({super.key, required this.brightness, required this.child});

  final Brightness brightness;
  final Widget child;

  /// 宽度超过这个逻辑像素就切到桌面布局。
  static const double _desktopBreakpoint = 720;

  @override
  Widget build(BuildContext context) {
    // PrismApp 内部也是这么取缩放比的：系统缩放因子，而不是 MediaQuery 的
    // 非线性 TextScaler，因为 Measure 只接受一个线性倍数。
    final factor = WidgetsBinding.instance.platformDispatcher.textScaleFactor;
    // Measure 构造时会读 Localizations.localeOf，必须在 Localizations 之下建。
    final measure = Measure.of(context, factor);
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.hasBoundedWidth && constraints.hasBoundedHeight
            ? constraints.biggest
            : MediaQuery.sizeOf(context);
        return ViewScope(
          size: size,
          isMobile: size.width < _desktopBreakpoint,
          child: MeasureScope(
            measure: measure,
            child: Theme(
              data: PrismTheme.of(brightness),
              // 内容默认坐落于 page 层级；卡片 / 块 / 内嵌由组件自己向下取一层。
              child: SurfaceScope(
                level: SurfaceLevel.page,
                child: BannerHost(
                  stacked: false,
                  topInset: 0,
                  child: child,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
