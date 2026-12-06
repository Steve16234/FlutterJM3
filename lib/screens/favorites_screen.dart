import 'package:flutter/services.dart' show TextInputAction;
import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';

import '../core/album_layout.dart';
import '../core/album_search.dart';
import '../core/favorite_folder_store.dart';
import '../data/models.dart';
import '../l10n/l10n.dart';
import '../state/app_state.dart';
import '../ui/album_layout_toggle.dart';
import '../ui/icons/icons.dart';
import '../ui/page.dart';
import '../ui/search_field.dart';
import '../ui/states.dart';
import '../widgets/openable_album.dart';

/// 我的收藏。
///
/// 规则：**有账号用云端收藏，没账号用本地收藏**。
/// * 已登录：列表来自服务端 `favorite`；顶栏多一个「同步」动作，把未上报的
///   本地收藏逐个 POST 到云端（未登录期间攒下的收藏）。
/// * 未登录：列表来自本地 `local_favorites.json`，不联网。
///
/// 两种模式下都支持：本地自定义分组（纯本地）、标题/标签搜索、列表/网格切换。
class FavoritesScreen extends StatefulWidget {
  const FavoritesScreen({super.key});

  @override
  State<FavoritesScreen> createState() => _FavoritesScreenState();
}

class _FavoritesScreenState extends State<FavoritesScreen> {
  final ScrollController _controller = ScrollController();
  final List<AlbumSummary> _cloudItems = <AlbumSummary>[];
  final ValueNotifier<bool> _refreshing = ValueNotifier<bool>(false);
  final TextEditingController _query = TextEditingController();

  /// 当前选中的分组：`null` = 全部，「__ungrouped__」= 未分组，其余 = 分组 ID。
  String? _selected;

  static const String _ungrouped = '__ungrouped__';

  int _page = 1;
  bool _loading = false;
  bool _more = true;
  bool _busy = false;
  String? _error;
  bool _syncing = false;

  /// 上次为哪种登录态加载过（登录/登出切换时重新取数据）。
  bool? _loadedForLoggedIn;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onScroll);
    _query.addListener(_onQueryChanged);
  }

  @override
  void dispose() {
    _controller.removeListener(_onScroll);
    _controller.dispose();
    _query.removeListener(_onQueryChanged);
    _refreshing.dispose();
    super.dispose();
  }

  void _onQueryChanged() => setState(() {});

  /// 登录态变化时切换数据源（云端 ↔ 本地）。
  void _reloadForMode() {
    if (!mounted) return;
    final loggedIn = context.read<AppState>().loggedIn;
    if (loggedIn) {
      _loadCloud(refresh: true);
    } else {
      setState(() {
        _cloudItems.clear();
        _loading = false;
        _error = null;
      });
    }
  }

  void _onScroll() {
    if (!_controller.hasClients) return;
    if (!context.read<AppState>().loggedIn) return;
    final position = _controller.position;
    if (position.pixels >= position.maxScrollExtent - 400) {
      _loadCloud();
    }
  }

  Future<void> _loadCloud({bool refresh = false}) async {
    if (_busy) return;
    if (!refresh && !_more) return;
    _busy = true;
    if (refresh) {
      if (_cloudItems.isEmpty) {
        setState(() {
          _loading = true;
          _error = null;
        });
      } else {
        _refreshing.value = true;
        setState(() => _error = null);
      }
    }

    final page = refresh ? 1 : _page;
    try {
      final result = await context.read<AppState>().client.favorites(
        page: page,
      );
      if (!mounted) return;
      setState(() {
        if (refresh) _cloudItems.clear();
        _cloudItems.addAll(result.items);
        _page = page + 1;
        _more = result.hasMore;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '$e';
      });
      if (_cloudItems.isNotEmpty) {
        BannerHost.maybeOf(context)
            ?.show(context.l10n.loadFailed('$e'), level: BannerLevel.error);
      }
    } finally {
      _busy = false;
      if (mounted) _refreshing.value = false;
    }
  }

  /// 把未上报的本地收藏逐个推到云端。
  Future<void> _syncLocalToCloud() async {
    if (_syncing) return;
    final app = context.read<AppState>();
    final banners = BannerHost.maybeOf(context);
    if (!app.loggedIn) return;
    final pending = app.localFavorites
        .where((f) => !f.synced)
        .toList(growable: false);
    if (pending.isEmpty) {
      banners?.show(context.l10n.favoriteSyncNone, level: BannerLevel.info);
      return;
    }

    setState(() => _syncing = true);
    final uploaded = <String>[];
    try {
      for (final item in pending) {
        // 逐条上报：服务端只提供「收藏某部作品」，没有批量接口。
        await app.client.addFavorite(item.id);
        uploaded.add(item.id);
      }
      app.markFavoritesSynced(uploaded);
      if (!mounted) return;
      banners?.show(
        context.l10n.favoriteSyncDone('${uploaded.length}'),
        level: BannerLevel.success,
      );
      // 云端列表可能变了，刷一次。
      await _loadCloud(refresh: true);
    } catch (e) {
      if (uploaded.isNotEmpty) app.markFavoritesSynced(uploaded);
      if (!mounted) return;
      banners?.show(
        context.l10n.favoriteSyncFailed('$e'),
        level: BannerLevel.error,
      );
    } finally {
      if (mounted) setState(() => _syncing = false);
    }
  }

  /// 当前模式下过滤后的可见列表（分组 + 搜索）。
  List<AlbumSummary> _visible(AppState app) {
    final source = app.loggedIn
        ? _cloudItems
        : app.localFavorites.map((f) => f.toSummary()).toList(growable: false);

    var items = source;
    final selected = _selected;
    if (selected == _ungrouped) {
      items = items
          .where((a) => app.folderOf(a.id) == null)
          .toList(growable: false);
    } else if (selected != null) {
      items = items
          .where((a) => app.folderOf(a.id) == selected)
          .toList(growable: false);
    }
    return filterAlbumsByQuery(items, _query.text);
  }

  /// 长按作品：移动分组 / 取消收藏。
  Future<void> _showAlbumActions(AlbumSummary album) async {
    final choice = await showFloatingDialog<String>(
      context: context,
      child: AlertDialog(
        title: album.name,
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(context.l10n.close),
          ),
        ],
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _FolderOption(
              label: context.l10n.folderMoveTo,
              glyph: AppGlyphs.bookmarks,
              onPressed: () => Navigator.of(context).pop('__folder__'),
            ),
            _FolderOption(
              label: context.l10n.favoriteRemove,
              glyph: AppGlyphs.delete,
              onPressed: () => Navigator.of(context).pop('__remove__'),
            ),
          ],
        ),
      ),
    );
    if (choice == null || !mounted) return;
    if (choice == '__folder__') {
      await _pickFolder(album);
    } else if (choice == '__remove__') {
      await _removeFavorite(album);
    }
  }

  /// 取消收藏：登录态走云端，未登录走本地；成功后从当前列表移除。
  Future<void> _removeFavorite(AlbumSummary album) async {
    final app = context.read<AppState>();
    final strings = context.l10n;
    final banners = BannerHost.maybeOf(context);

    final confirmed = await showFloatingDialog<bool>(
      context: context,
      child: AlertDialog(
        title: strings.favoriteRemove,
        destructive: true,
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(strings.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(strings.favoriteRemove),
          ),
        ],
        child: Text(strings.favoriteRemoveConfirm(album.name)),
      ),
    );
    if (confirmed != true || !mounted) return;

    try {
      if (app.loggedIn) {
        await app.client.removeFavorite(album.id);
        // 云端取消成功后，本地同名影子收藏也清掉，避免登出后又出现。
        app.removeLocalFavorite(album.id);
        if (!mounted) return;
        setState(() {
          _cloudItems.removeWhere((item) => item.id == album.id);
        });
      } else {
        app.removeLocalFavorite(album.id);
      }
      banners?.show(strings.favoriteRemoved, level: BannerLevel.success);
    } catch (e) {
      if (!mounted) return;
      banners?.show(strings.loadFailed('$e'), level: BannerLevel.error);
    }
  }

  Future<void> _pickFolder(AlbumSummary album) async {
    final app = context.read<AppState>();
    final current = app.folderOf(album.id);
    final folders = app.favoriteFolders;
    final choice = await showFloatingDialog<String>(
      context: context,
      child: AlertDialog(
        title: context.l10n.folderMoveTo,
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(context.l10n.cancel),
          ),
        ],
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _FolderOption(
              label: context.l10n.folderNew,
              glyph: AppGlyphs.add,
              onPressed: () => Navigator.of(context).pop('__new__'),
            ),
            if (current != null)
              _FolderOption(
                label: context.l10n.folderRemoveFrom,
                glyph: AppGlyphs.delete,
                onPressed: () => Navigator.of(context).pop('__none__'),
              ),
            for (final folder in folders)
              _FolderOption(
                label: folder.name,
                glyph: folder.id == current
                    ? AppGlyphs.check
                    : AppGlyphs.bookmarks,
                onPressed: () => Navigator.of(context).pop(folder.id),
              ),
          ],
        ),
      ),
    );
    if (choice == null || !mounted) return;

    if (choice == '__none__') {
      app.setAlbumFolder(album.id, null);
      return;
    }
    if (choice == '__new__') {
      final name = await _promptName(context.l10n.folderNew);
      if (name == null || !mounted) return;
      final folder = app.createFavoriteFolder(name);
      if (folder != null) {
        app.setAlbumFolder(album.id, folder.id);
        setState(() => _selected = folder.id);
      }
      return;
    }
    app.setAlbumFolder(album.id, choice);
  }

  Future<String?> _promptName(String title, {String initial = ''}) {
    return showFloatingDialog<String>(
      context: context,
      child: _NamePromptDialog(title: title, initial: initial),
    );
  }

  Future<void> _manageFolders() async {
    await showFloatingDialog<void>(
      context: context,
      child: _FolderManageDialog(
        onCreate: () async {
          final name = await _promptName(context.l10n.folderNew);
          if (name == null || !mounted) return;
          context.read<AppState>().createFavoriteFolder(name);
          BannerHost.maybeOf(context)
              ?.show(context.l10n.folderCreated, level: BannerLevel.success);
        },
        onRename: (folder) async {
          final name = await _promptName(
            context.l10n.folderRename,
            initial: folder.name,
          );
          if (name == null || !mounted) return;
          context.read<AppState>().renameFavoriteFolder(folder.id, name);
          BannerHost.maybeOf(context)
              ?.show(context.l10n.folderRenamed, level: BannerLevel.success);
        },
        onDelete: (folder) async {
          final confirmed = await showFloatingDialog<bool>(
            context: context,
            child: AlertDialog(
              title: context.l10n.folderDelete,
              destructive: true,
              actions: <Widget>[
                TextButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: Text(context.l10n.cancel),
                ),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(true),
                  child: Text(context.l10n.folderDelete),
                ),
              ],
              child: Text(context.l10n.folderDeleteConfirm),
            ),
          );
          if (confirmed != true || !mounted) return;
          context.read<AppState>().deleteFavoriteFolder(folder.id);
          if (_selected == folder.id) setState(() => _selected = null);
          BannerHost.maybeOf(context)
              ?.show(context.l10n.folderDeleted, level: BannerLevel.success);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final imgHost = app.imgHost;
    final folders = app.favoriteFolders;
    final loggedIn = app.loggedIn;
    final visible = _visible(app);

    // 登录态变化时切数据源（不能在 build 里改状态，放到帧后）。
    if (_loadedForLoggedIn != loggedIn) {
      _loadedForLoggedIn = loggedIn;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _reloadForMode();
      });
    }

    return JmPage(
      title: context.l10n.myFavorites,
      loading: _refreshing,
      actions: <JmBarAction>[
        albumLayoutToggleAction(context),
        if (loggedIn)
          JmBarAction(
            glyph: AppGlyphs.refresh,
            tooltip: _syncing
                ? context.l10n.favoriteSyncing
                : context.l10n.favoriteSync,
            onPressed: _syncing ? () {} : _syncLocalToCloud,
          ),
        JmBarAction(
          glyph: AppGlyphs.bookmarks,
          tooltip: context.l10n.folderManage,
          onPressed: _manageFolders,
        ),
        if (loggedIn)
          JmBarAction(
            glyph: AppGlyphs.download,
            tooltip: context.l10n.refresh,
            onPressed: () => _loadCloud(refresh: true),
          ),
      ],
      bottom: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: JmSearchField(
              controller: _query,
              hint: context.l10n.searchInList,
              onClear: () => _query.clear(),
            ),
          ),
          _folderBar(folders),
        ],
      ),
      body: _body(visible, imgHost, loggedIn),
    );
  }

  Widget _folderBar(List<LocalFavoriteFolder> folders) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Row(
        spacing: 8,
        children: <Widget>[
          Chip(
            label: context.l10n.folderAll,
            selected: _selected == null,
            onPressed: () => setState(() => _selected = null),
          ),
          Chip(
            label: context.l10n.folderUngrouped,
            selected: _selected == _ungrouped,
            onPressed: () => setState(() => _selected = _ungrouped),
          ),
          for (final folder in folders)
            Chip(
              label: folder.name,
              selected: _selected == folder.id,
              onPressed: () => setState(() => _selected = folder.id),
            ),
        ],
      ),
    );
  }

  Widget _body(List<AlbumSummary> visible, String imgHost, bool loggedIn) {
    if (visible.isEmpty) {
      if (_loading) return const JmLoading();
      final error = _error;
      if (error != null && loggedIn) {
        return JmError(
          message: error,
          onRetry: () => _loadCloud(refresh: true),
        );
      }
      return JmEmpty(
        message: _query.text.trim().isNotEmpty
            ? context.l10n.emptyNoContent
            : (_selected == null
                  ? context.l10n.favoritesEmpty
                  : context.l10n.folderEmpty),
      );
    }

    if (currentAlbumLayout(context) == AlbumLayout.list) {
      return PrismListView(
        controller: _controller,
        padding: EdgeInsets.fromLTRB(16, 0, 16, 24 + context.bottomInset),
        gap: 8,
        itemCount: visible.length + (_more && loggedIn ? 1 : 0),
        itemBuilder: (context, index) {
          if (index >= visible.length) {
            return const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Center(child: ActivityIndicator(size: 22)),
            );
          }
          final album = visible[index];
          return OpenableAlbumListTile(
            album: album,
            imgHost: imgHost,
            onLongPress: () => _showAlbumActions(album),
          );
        },
      );
    }

    return CustomScrollView(
      controller: _controller,
      slivers: <Widget>[
        SliverPadding(
          padding: EdgeInsets.fromLTRB(16, 0, 16, 24 + context.bottomInset),
          sliver: SliverGrid(
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 190,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 0.52,
            ),
            delegate: SliverChildBuilderDelegate((context, index) {
              if (index >= visible.length) {
                return const Center(child: ActivityIndicator(size: 22));
              }
              final album = visible[index];
              return OpenableAlbumCard(
                album: album,
                imgHost: imgHost,
                index: index,
                onLongPress: () => _showAlbumActions(album),
              );
            }, childCount: visible.length + (_more && loggedIn ? 1 : 0)),
          ),
        ),
      ],
    );
  }
}

/// 弹窗里的一行可选操作。
class _FolderOption extends StatelessWidget {
  const _FolderOption({
    required this.label,
    required this.glyph,
    required this.onPressed,
  });

  final String label;
  final Glyph glyph;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return PressSurface(
      fill: Colors.transparent,
      shape: AppShape.none,
      onPressed: onPressed,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
        child: Row(
          children: <Widget>[
            GlyphIcon(glyph, size: 20),
            const SizedBox(width: 12),
            Expanded(child: Text(label)),
          ],
        ),
      ),
    );
  }
}

/// 分组管理弹窗：列出所有分组，可新建 / 重命名 / 删除。
class _FolderManageDialog extends StatelessWidget {
  const _FolderManageDialog({
    required this.onCreate,
    required this.onRename,
    required this.onDelete,
  });

  final Future<void> Function() onCreate;
  final Future<void> Function(LocalFavoriteFolder folder) onRename;
  final Future<void> Function(LocalFavoriteFolder folder) onDelete;

  @override
  Widget build(BuildContext context) {
    final folders = context.watch<AppState>().favoriteFolders;
    return AlertDialog(
      title: context.l10n.folderManage,
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(context.l10n.close),
        ),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _FolderOption(
            label: context.l10n.folderNew,
            glyph: AppGlyphs.add,
            onPressed: onCreate,
          ),
          if (folders.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(context.l10n.folderNoneYet),
            ),
          for (final folder in folders)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: <Widget>[
                  Expanded(child: Text(folder.name)),
                  IconButton(
                    tooltip: context.l10n.folderRename,
                    onPressed: () => onRename(folder),
                    icon: const GlyphIcon(AppGlyphs.edit, size: 18),
                  ),
                  IconButton(
                    tooltip: context.l10n.folderDelete,
                    onPressed: () => onDelete(folder),
                    icon: const GlyphIcon(AppGlyphs.delete, size: 18),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// 输入分组名的对话框；控制器随对话框 State 释放。
class _NamePromptDialog extends StatefulWidget {
  const _NamePromptDialog({required this.title, required this.initial});

  final String title;
  final String initial;

  @override
  State<_NamePromptDialog> createState() => _NamePromptDialogState();
}

class _NamePromptDialogState extends State<_NamePromptDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initial);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit(String value) {
    final trimmed = value.trim();
    Navigator.of(context).pop(trimmed.isEmpty ? null : trimmed);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: widget.title,
      hasFields: true,
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(context.l10n.cancel),
        ),
        TextButton(
          onPressed: () => _submit(_controller.text),
          child: Text(context.l10n.confirm),
        ),
      ],
      child: TextField(
        controller: _controller,
        autofocus: true,
        autocorrect: false,
        textInputAction: TextInputAction.done,
        decoration: InputDecoration(hintText: context.l10n.folderNameHint),
        onSubmitted: _submit,
      ),
    );
  }
}
