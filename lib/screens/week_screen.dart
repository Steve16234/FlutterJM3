import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';

import '../data/models.dart';
import '../core/album_layout.dart';
import '../state/app_state.dart';
import '../ui/album_layout_toggle.dart';
import '../ui/icons/icons.dart';
import '../ui/page.dart';
import '../ui/rows.dart';
import '../ui/section.dart';
import '../ui/states.dart';
import '../widgets/openable_album.dart';
import '../l10n/l10n.dart';

/// 每週必看：先选期数，再看该期榜单。
///
/// 两级页面（期数列表 → 单期榜单）都在本文件里，表现层换成 prism_ui：
/// 列表用 `SectionCard` + `NavigationRow`（一行一期，右侧 chevron），
/// 榜单用 `AlbumCard`（经由 `OpenableAlbumCard`，卡片长成全页的容器变换保持原样）。
///
/// **数据流没变**：`client.week()` / `client.weekFilter(id:)` 的调用点、参数，
/// 以及「进页面就加载，不等转场结束」（`didChangeDependencies`）都和旧实现一致。
class WeekScreen extends StatefulWidget {
  const WeekScreen({super.key});

  @override
  State<WeekScreen> createState() => _WeekScreenState();
}

class _WeekScreenState extends State<WeekScreen> {
  Future<List<WeekIssue>>? _issues;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _issues ??= _loadIssues();
  }

  Future<List<WeekIssue>> _loadIssues() async {
    final client = context.read<AppState>().client;
    final raw = await client.week();
    return raw
        .whereType<Map>()
        .map((e) => WeekIssue.fromJson(e.cast<String, dynamic>()))
        .toList();
  }

  void _openIssue(WeekIssue issue) {
    // 和首页进入「每周必看」走同一套 BaseNavigator：它会按设备形态选
    // 卡片推入 / 淡入过渡，避免两个入口动画不一致。
    BaseNavigator.push<void>(context, _WeekDetailScreen(issue: issue));
  }

  @override
  Widget build(BuildContext context) {
    return JmPage(
      title: context.l10n.weekTitle,
      body: FutureBuilder<List<WeekIssue>>(
        future: _issues,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return JmLoading(label: context.l10n.weekLoadingIssues);
          }
          if (snapshot.hasError) {
            return JmError(
              message: '${snapshot.error}',
              onRetry: () => setState(() {
                _issues = _loadIssues();
              }),
            );
          }

          final issues = snapshot.data ?? const <WeekIssue>[];
          if (issues.isEmpty) {
            return JmEmpty(message: context.l10n.weekEmpty);
          }

          return ListView(
            // 顶部留白放在滚动内容内部：首屏不被标题盖住；滑动时列表仍从
            // 顶栏背后穿过，液态玻璃才有身后内容可折射，不会形成硬边。
            padding: EdgeInsets.fromLTRB(
              16,
              context.appBarInset + 4,
              16,
              24 + context.bottomInset,
            ),
            children: <Widget>[
              // 一期一行、行间发丝线由 `SectionCard` 统一画（不用 Divider 手写）。
              SectionCard(
                children: <Widget>[
                  for (final issue in issues)
                    NavigationRow(
                      glyph: AppGlyphs.clock,
                      title: issue.time.isEmpty ? context.l10n.weekIssueNo(issue.id.toString()) : issue.time,
                      // 期号：旧列表把它画在左侧头像里，这里放到 chevron 左边。
                      trailing: issue.time.isEmpty
                          ? null
                          : MetaChip(label: issue.id),
                      onPressed: () => _openIssue(issue),
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

/// 某一期的榜单（二级页面，保留返回箭头）。
class _WeekDetailScreen extends StatefulWidget {
  const _WeekDetailScreen({required this.issue});

  final WeekIssue issue;

  @override
  State<_WeekDetailScreen> createState() => _WeekDetailScreenState();
}

class _WeekDetailScreenState extends State<_WeekDetailScreen> {
  Future<PagedAlbums>? _future;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _future ??= _load();
  }

  Future<PagedAlbums> _load() async {
    final client = context.read<AppState>().client;
    final json = await client.weekFilter(id: widget.issue.id);
    final page = PagedAlbums.fromJson(json);
    // 榜单接口同样不下发 tags，补拉详情标签后再过滤，避免标签命中的作品漏进来。
    return PagedAlbums(
      items: await client.filterWithDetailTags(page.items),
      total: page.total,
      page: page.page,
    );
  }

  @override
  Widget build(BuildContext context) {
    final imgHost = context.watch<AppState>().imgHost;

    return JmPage(
      title: widget.issue.time.isEmpty
          ? context.l10n.weekIssueNo(widget.issue.id.toString())
          : widget.issue.time,
      actions: <JmBarAction>[albumLayoutToggleAction(context)],
      body: FutureBuilder<PagedAlbums>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return JmLoading(label: context.l10n.weekLoadingList);
          }
          if (snapshot.hasError) {
            return JmError(
              message: '${snapshot.error}',
              onRetry: () => setState(() {
                _future = _load();
              }),
            );
          }

          final albums = filterBlockedAlbums(
            snapshot.data?.items ?? const <AlbumSummary>[],
          );
          if (albums.isEmpty) {
            return JmEmpty(message: context.l10n.weekEmptyIssue);
          }

          if (currentAlbumLayout(context) == AlbumLayout.grid) {
            return _grid(albums, imgHost);
          }
          return PrismListView(
            padding: EdgeInsets.fromLTRB(
              16,
              context.appBarInset + 4,
              16,
              24 + context.bottomInset,
            ),
            gap: 8,
            itemCount: albums.length,
            itemBuilder: (context, index) => OpenableAlbumListTile(
              album: albums[index],
              imgHost: imgHost,
            ),
          );
        },
      ),
    );
  }

  Widget _grid(List<AlbumSummary> albums, String imgHost) {
    return CustomScrollView(
      slivers: <Widget>[
        SliverPadding(
          padding: EdgeInsets.fromLTRB(
            16,
            context.appBarInset + 4,
            16,
            24 + context.bottomInset,
          ),
          sliver: SliverGrid(
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 190,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 0.52,
            ),
            delegate: SliverChildBuilderDelegate(
              (context, index) => OpenableAlbumCard(
                album: albums[index],
                imgHost: imgHost,
                index: index,
              ),
              childCount: albums.length,
            ),
          ),
        ),
      ],
    );
  }
}
