import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:provider/provider.dart';

import '../state/app_state.dart';
import '../state/page_visit.dart';
import '../l10n/l10n.dart';
import '../l10n/jm_strings.dart';
import '../ui/icons/icons.dart';
import '../ui/motion.dart';
import '../ui/vertical_dock.dart';
import 'account_screen.dart';
import 'home_screen.dart';
import 'library_screen.dart';
import 'offline_screen.dart';
import 'settings_screen.dart';

/// 主框架：手机宽度是浮动的 [NavigationDock]，平板 / 桌面宽度是悬浮的竖玻璃
/// 胶囊 [_GlassRail]，四个页面各自保留自己的状态。
///
/// 表现层从 `M3ENavigationBar`（Material 3 Expressive）换成了 prism_ui，但
/// **懒构建**与**状态保活**的语义原样保留（见 [_built]）：这只换了导航的壳，
/// 页面的加载时机、请求数量、页签状态都没变。
class RootShell extends StatefulWidget {
  const RootShell({super.key});

  @override
  State<RootShell> createState() => _RootShellState();
}

class _RootShellState extends State<RootShell>
    with SingleTickerProviderStateMixin {
  int _index = 0;

  /// 桌面端切页签时的淡入：桌面没有手机那种转场，直接换页太生硬，
  /// 用 0.35 → 1 的 170ms 淡入把两页接上（内容不位移，避免误以为页面在滚）。
  late final AnimationController _tabFade = AnimationController(
    vsync: this,
    duration: jmTabFadeDuration,
    value: 1,
  );
  late final Animation<double> _tabOpacity = _tabFade.drive(
    Tween<double>(begin: 0.35, end: 1),
  );

  static const List<Widget> _pages = <Widget>[
    HomeScreen(),
    LibraryScreen(),
    OfflineScreen(),
    AccountScreen(),
    SettingsScreen(),
  ];

  /// 只有访问过的页签才真正构建。
  ///
  /// IndexedStack 会把所有 children 一次性 build：那样进主框架那一帧要同时
  /// 发起首页的 3 个请求、书库请求，以及设置页的缓存目录扫描，push 转场直接掉帧。
  final List<bool> _built = <bool>[true, false, false, false, false];

  @override
  void initState() {
    super.initState();
    requestedTab.addListener(_onRequestedTab);
  }

  @override
  void dispose() {
    requestedTab.removeListener(_onRequestedTab);
    _tabFade.dispose();
    super.dispose();
  }

  /// 阅读页空页时可能请求切到「登录」页签；切完立刻清空，避免重复触发。
  void _onRequestedTab() {
    final index = requestedTab.value;
    if (index == null) return;
    requestedTab.value = null;
    if (!mounted) return;
    _select(index);
  }

  void _select(int index) {
    if (index == _index) return;
    setState(() {
      _index = index;
      _built[index] = true;
    });
    // 通知空态插图：页面访问发生变化，切回的页面要重播入场动画。
    bumpPageVisit();
    // 桌面端补一次淡入；手机端保持原来的瞬切（有 dock 的弹性反馈就够）。
    if (jmMotionOn(context)) _tabFade.forward(from: 0);
  }

  /// 四个页签的图标与文案；第三页随登录态在「登录 / 我的」之间切换。
  ///
  /// 图标一律取 [AppGlyphs] 里的 glyph：prism_ui 没有图标字体，`Icons.*` 全部作废。
  /// 文案来自 [JmStrings]，跟着界面语言走。
  List<({Glyph glyph, String label})> _tabs(bool loggedIn, JmStrings strings) {
    return <({Glyph glyph, String label})>[
      (glyph: AppGlyphs.dashboard, label: strings.tabDiscover),
      (glyph: AppGlyphs.bookmarks, label: strings.tabLibrary),
      (glyph: AppGlyphs.download, label: strings.tabOffline),
      // 未登录时这个页签进去就是登录表单本身，所以文案用「登录」。
      loggedIn
          ? (glyph: AppGlyphs.account, label: strings.tabAccount)
          : (glyph: AppGlyphs.login, label: strings.tabLogin),
      (glyph: AppGlyphs.settings, label: strings.tabSettings),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final loggedIn = context.select<AppState, bool>((app) => app.loggedIn);
    final tabs = _tabs(loggedIn, context.l10n);

    final body = FadeTransition(
      opacity: _tabOpacity,
      child: IndexedStack(
        index: _index,
        children: <Widget>[
          for (var i = 0; i < _pages.length; i++)
            _built[i] ? _pages[i] : const SizedBox.shrink(),
        ],
      ),
    );

    final scheme = context.colorScheme;
    return Surface(
      // 页面底色：明度来自 SurfaceLevel，不写字面颜色。
      color: SurfaceLevel.page.colorOf(scheme),
      // `context.isMobileView` 读 ViewScope（迁移期由 PrismHost 提供，断点 720）。
      child: context.isMobileView
          ? _mobile(context, body, tabs)
          : _desktop(context, body, tabs, scheme),
    );
  }

  /// 手机：浮动 dock 压在 body 上，body 用 [BottomInsetScope] 让出它的高度。
  Widget _mobile(
    BuildContext context,
    Widget body,
    List<({Glyph glyph, String label})> tabs,
  ) {
    return Stack(
      children: <Widget>[
        Positioned.fill(
          // dock 自身的底部安全区已经算进 insetOf，所以这里把 body 的
          // MediaQuery 底部内边距去掉，避免让开两次。页面统一用
          // `context.bottomInset` 取这个高度，不写死数字。
          child: MediaQuery.removePadding(
            context: context,
            removeBottom: true,
            child: BottomInsetScope(
              inset: NavigationDock.insetOf(context),
              child: body,
            ),
          ),
        ),
        PositionedDirectional(
          start: 0,
          end: 0,
          bottom: 0,
          child: NavigationDock(
            destinations: <NavigationDockDestination>[
              for (final tab in tabs)
                NavigationDockDestination(glyph: tab.glyph, label: tab.label),
            ],
            selectedIndex: _index,
            onSelected: _select,
          ),
        ),
      ],
    );
  }

  /// 平板 / 桌面：悬浮在左侧的竖玻璃胶囊 + 内容区。
  ///
  /// 侧栏不再贴窗口左边缘、也没有分割线，而是一枚四周留白、上下半圆、
  /// 带投影的玻璃胶囊，浮在内容之上（与手机端 dock 同一套玻璃材质）。
  /// 内容区整体右移给胶囊让位，其余部分在胶囊底下照常延伸。
  Widget _desktop(
    BuildContext context,
    Widget body,
    List<({Glyph glyph, String label})> tabs,
    ColorScheme scheme,
  ) {
    final topInset = MediaQuery.paddingOf(context).top;
    final railHeight = tabs.length * _railItemHeight + _railPad * 2;
    return Stack(
      children: <Widget>[
        // 内容区：右侧整块铺满，左边留出竖胶囊 + 留白，避免首页顶栏被盖住。
        Positioned.fill(
          child: Padding(
            padding: EdgeInsetsDirectional.only(
              start: _railLeading + _railWidth,
            ),
            child: body,
          ),
        ),
        // 悬浮竖玻璃胶囊：直接用 prism dock 原版改造成的竖向版本，
        // 果冻透镜 / 按压光晕 / 弹性拖拽全是原版代码。
        PositionedDirectional(
          start: _railLeading,
          top: topInset + _railLeading,
          child: SizedBox(
            width: _railWidth,
            height: railHeight,
            child: VFloatingBar(
              destinations: <VDockDestination>[
                for (final tab in tabs)
                  VDockDestination(glyph: tab.glyph, label: tab.label),
              ],
              selectedIndex: _index,
              onSelected: _select,
            ),
          ),
        ),
      ],
    );
  }

  /// 竖胶囊距窗口左边缘的留白、胶囊宽度、每个 item 高度、内边距。
  ///
  /// 宽度只留给「图标 + 下面一行标签」：176 那种横向排布的宽胶囊在平板上
  /// 太占地方，缩到 56 后图标居中、标签在下，两侧各留一点气口就够。
  static const double _railLeading = 12;
  static const double _railWidth = 56;
  static const double _railItemHeight = 52;
  static const double _railPad = 4;
}
