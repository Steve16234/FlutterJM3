import 'package:flutter/widgets.dart';

import '../core/download_service.dart';
import '../ui/page.dart';
import '../widgets/share_pages_sheet.dart';
import '../l10n/l10n.dart';

/// 全屏分享页：用普通路由打开，避免横屏 side sheet 的玻璃快照重影。
class ShareScreen extends StatelessWidget {
  const ShareScreen({super.key, required this.item});

  final DownloadItem item;

  @override
  Widget build(BuildContext context) {
    return JmPage(
      title: context.l10n.shareTitle(item.chapterTitle),
      showBack: true,
      body: SharePagesSheet(item: item),
    );
  }
}
