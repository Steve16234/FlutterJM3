/// 与界面无关的纯格式化工具。
///
/// 放在 core 层是为了让已经迁移到 prism_ui 的页面不必再 import 旧的
/// `widgets/common.dart`（那个文件还带着 Material 的视图组件）。
library;

import '../l10n/jm_strings.dart';

/// 相对时间：刚刚 / x 分钟前 / x 小时前 / x 天前 / yyyy-MM-dd。
String relativeTime(DateTime time) {
  final diff = DateTime.now().difference(time);
  // 修复：未来时间（服务器时钟比本机快，或本机时间被回调）的差为负，
  // 原来会一律落到「刚刚」——连几小时后的时间也显示「刚刚」，明显错误。
  // 未来时间统一走绝对日期，避免「-3 分钟前」这类文案。
  if (diff.isNegative) return _absoluteDate(time);
  if (diff.inMinutes < 1) return JmStrings.current.timeJustNow;
  if (diff.inHours < 1) {
    return JmStrings.current.timeMinutesAgo(diff.inMinutes);
  }
  if (diff.inDays < 1) {
    return JmStrings.current.timeHoursAgo(diff.inHours);
  }
  if (diff.inDays < 30) {
    return JmStrings.current.timeDaysAgo(diff.inDays);
  }
  return _absoluteDate(time);
}

/// yyyy-MM-dd（相对时间超过 30 天，或时间在未来时走这里）。
String _absoluteDate(DateTime time) =>
    '${time.year}-${time.month.toString().padLeft(2, '0')}-'
    '${time.day.toString().padLeft(2, '0')}';

/// 数字缩写：1.2万 / 3.4亿。
String compactNumber(int value) {
  if (value >= 100000000) {
    return '${(value / 100000000).toStringAsFixed(1)}'
        '${JmStrings.current.unitHundredMillion}';
  }
  if (value >= 10000) {
    return '${(value / 10000).toStringAsFixed(1)}'
        '${JmStrings.current.unitTenThousand}';
  }
  return '$value';
}
