import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../core/album_layout.dart';
import '../l10n/l10n.dart';
import '../state/app_state.dart';
import 'icons/icons.dart';
import 'page.dart';

/// 生成一个「网格 / 列表」布局切换动作，放进页面的 `JmPage.actions`。
///
/// 点击切换全局偏好（AppState 持久化），所有带这个动作的页面共用同一布局。
/// 当前是列表时显示网格图标（点它切到网格），反之亦然。
JmBarAction albumLayoutToggleAction(BuildContext context) {
  final layout = context.select<AppState, AlbumLayout>((app) => app.albumLayout);
  final toGrid = layout == AlbumLayout.list;
  return JmBarAction(
    glyph: toGrid ? AppGlyphs.grid : AppGlyphs.list,
    tooltip: toGrid ? context.l10n.switchToGrid : context.l10n.switchToList,
    onPressed: () => context.read<AppState>().setAlbumLayout(layout.other),
  );
}

/// 读取当前全局布局偏好（页面据此决定用列表还是网格）。
AlbumLayout currentAlbumLayout(BuildContext context) =>
    context.select<AppState, AlbumLayout>((app) => app.albumLayout);
