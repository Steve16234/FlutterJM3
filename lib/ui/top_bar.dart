import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:ios_liquid_glass/ios_liquid_glass.dart' as ilg;
import 'package:prism_ui/prism_ui.dart';

import 'icons/icons.dart';
import 'glass_fallback.dart' show frostFallbackStyle;

/// 顶栏右侧动作的数据描述。页面只描述「图标 + 提示 + 回调」，
/// 由 [JmTopBar] 统一包成玻璃图标按钮。
@immutable
class JmBarAction {
  const JmBarAction({
    required this.glyph,
    required this.tooltip,
    required this.onPressed,
    this.label,
  });

  final Glyph glyph;
  final String tooltip;
  final VoidCallback onPressed;

  /// 玻璃按钮上跟着图标一起显示的文字；`null` = 只有圆钮（默认行为）。
  ///
  /// 一级入口（下载 / 收藏 / 关注）给文案更认得出；刷新、更多这类大家
  /// 一眼就懂的动作保持圆钮，顶栏才不会太吵。
  final String? label;
}

/// 顶栏玻璃按钮直径。
const double _buttonSize = 44;

/// 独立的 iOS 26 液态玻璃圆形图标按钮。
///
/// 顶栏右侧的动作和首页顶部那种「自己排一行」的玻璃按钮都用它：
/// - 液态玻璃开启（完整档 / 低性能模式的省电档）：prism 的 [LiquidGlass]
///   圆形透镜，色散 + 折射 + 磨砂，和搜索胶囊 / dock 是同一套 shader；
/// - 玻璃彻底关闭：ios_liquid_glass 的磨砂按钮，走 BackdropFilter，
///   不吃 shader，性能友好。
///
/// 按钮尺寸 44dp，符合 iOS 26 触控目标。
class GlassIconButton extends StatelessWidget {
  const GlassIconButton({
    super.key,
    required this.glyph,
    required this.tooltip,
    required this.onPressed,
    this.iconColor,
  });

  final Glyph glyph;
  final String tooltip;
  final VoidCallback onPressed;

  /// 图标着色（收藏 / 关注这类选中态用 primary 高亮）。null 走主题默认色。
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    if (LiquidGlassScope.of(context)) {
      return _LiquidIcon(
        glyph: glyph,
        tooltip: tooltip,
        onPressed: onPressed,
        iconColor: iconColor,
      );
    }
    return ilg.LiquidGlassIconButton(
      size: _buttonSize,
      iconSize: 22,
      style: frostFallbackStyle,
      icon: GlyphIcon(glyph, color: iconColor),
      semanticLabel: tooltip,
      onPressed: onPressed,
    );
  }
}

/// 「图标 + 文字」的玻璃胶囊按钮：给顶栏动作加上可见文案。
///
/// 和 [GlassIconButton] 是同一套材质，只是不再裁成圆：液态玻璃下是一枚
/// pill 透镜（色散 + 折射 + 轻微雾化），玻璃彻底关闭时回落成实底浮层胶囊。
/// 高度固定 44dp，文字用 footnote 加粗，和 iOS 26 的工具栏胶囊一致。
///
/// [expanded] 为 false 时文字卷起、按钮缩回 44dp 圆钮，配合 [revealDuration]
/// 就是首页「每周必看」那种卷轴式提示。
class GlassLabelButton extends StatelessWidget {
  const GlassLabelButton({
    super.key,
    required this.glyph,
    required this.label,
    required this.tooltip,
    required this.onPressed,
    this.iconColor,
    this.expanded = true,
    this.revealDuration = const Duration(milliseconds: 420),
  });

  final Glyph glyph;

  /// 图标右侧的文字（下载 / 收藏 / 关注），保持 1 行，放不下就省略。
  final String label;
  final String tooltip;
  final VoidCallback onPressed;

  /// 选中态着色（已收藏 / 已关注这类），null 走主题默认色。
  final Color? iconColor;

  /// 文字是否展开。收起时宽度回到 [GlassIconButton] 的 44dp 圆钮。
  final bool expanded;

  /// 卷起 / 展开的时长。
  final Duration revealDuration;

  static const double _height = 44;
  static const double _iconSize = 18;
  static const double _gap = 6;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final textStyle = AppTextStyle.footnote
        .of(context, emphasized: true)
        .copyWith(color: scheme.onSurface);
    // 卷轴式展开：先量出文字的整宽，外面套一个 0 ↔ 整宽的裁剪窗口，
    // 文字本身始终按整宽左对齐、被裁掉右侧——窗口变宽就逐字露出来，
    // 而不是整段文字一起缩放（AnimatedSize 的默认观感）。
    final painter = TextPainter(
      text: TextSpan(text: label, style: textStyle),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final labelWidth = painter.width + _gap;
    painter.dispose();

    final content = AnimatedContainer(
      duration: revealDuration,
      curve: Curves.easeOutCubic,
      // 收起到 44dp 时图标两侧各 (44 - 18) / 2 = 13dp，正好是圆钮的留白。
      padding: EdgeInsets.symmetric(horizontal: expanded ? 14 : 13),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          GlyphIcon(glyph, size: _iconSize, color: iconColor),
          AnimatedContainer(
            duration: revealDuration,
            curve: Curves.easeOutCubic,
            width: expanded ? labelWidth : 0,
            alignment: AlignmentDirectional.centerStart,
            clipBehavior: Clip.hardEdge,
            // container.dart 断言：clipBehavior 非 none 时必须给非空 decoration。
            decoration: const BoxDecoration(),
            child: SizedBox(
              width: labelWidth,
              child: Padding(
                padding: const EdgeInsetsDirectional.only(start: _gap),
                child: Text(
                  label,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: textStyle,
                ),
              ),
            ),
          ),
        ],
      ),
    );

    final Widget surface;
    final bool glass = LiquidGlassScope.of(context);
    if (glass) {
      // 和胶囊顶栏 / 搜索框同一档：弱透镜、不放大内容，只留一点雾化。
      surface = LiquidGlass(
        style: LiquidGlassStyle.pill(scheme).copyWith(blur: 0, hazeBlur: 12),
        borderRadius: AppRadius.all(AppCorner.full),
        shadows: const <BoxShadow>[
          BoxShadow(
            color: Color(0x33000000),
            blurRadius: 16,
            offset: Offset(0, 6),
          ),
        ],
        child: SizedBox(height: _height, child: content),
      );
    } else {
      // 玻璃彻底关闭时和刷新圆钮同一档磨砂：走 ios_liquid_glass 的
      // BackdropFilter 回落（而不是不透明实底），日历按钮的磨砂才不会丢。
      // 用 Container 而非 IconButton 版本，因为这里要装「图标 + 文字」。
      surface = ilg.LiquidGlassContainer(
        borderRadius: _height / 2,
        style: frostFallbackStyle,
        height: _height,
        onTap: onPressed,
        child: content,
      );
    }

    // 关键修复：LiquidGlass 本身不消费手势，Semantics.onTap 只服务于无障碍、
    // 不响应真实触摸。玻璃分支若只套 Semantics，点击会「完全没反应」（每周
    // 必看 / 下载 / 收藏这些带文字的顶栏按钮全部失效）。这里用 opaque 的
    // GestureDetector 兜住整块 44dp 玻璃面，和圆形图标按钮 _LiquidIcon 一致。
    // 非玻璃分支的 LiquidGlassContainer 已自带 onTap，不能再叠加，否则双触发。
    final Widget tappable = glass
        ? GestureDetector(
            onTap: onPressed,
            behavior: HitTestBehavior.opaque,
            child: surface,
          )
        : surface;

    return Semantics(
      button: true,
      label: tooltip,
      onTap: onPressed,
      child: tappable,
    );
  }
}

/// 顶栏：大标题 + 按玻璃档位切换材质的玻璃控件。
///
/// 档位由全局 [LiquidGlassScope] 决定（设置页「低性能模式」语义反转为
/// `app.liquidGlass`）：
///
/// - **完整玻璃**（未开低性能模式）：用 prism 的 [LiquidGlass]
///   （pill 透镜 + 色散 + 折射 + 磨砂，quality 为 ultra 档），和搜索框、
///   dock 是同一套 shader，真机上有真实折射；
/// - **省电玻璃**（开启低性能模式）：仍是同一套 prism shader，但 quality
///   切到 standard 档，关掉色散与局部磨砂，更省电；
/// - **磨砂玻璃**（彻底关闭玻璃）：用 ios_liquid_glass 的
///   [ilg.LiquidGlassIconButton]，它的 frosted fallback 走 BackdropFilter
///   磨砂，不吃 shader。
///
/// header 本体不画整条玻璃板；顶部一层滚动边缘效果让内容从下方滚过时
/// 渐进模糊淡出。实现 [PreferredSizeWidget]，直接作为 [PrismScaffold.bar]。
class JmTopBar extends StatelessWidget implements PreferredSizeWidget {
  const JmTopBar({
    super.key,
    required this.title,
    required this.showBack,
    required this.actions,
    required this.loading,
    required this.onBack,
    required this.backLabel,
  });

  final String? title;
  final bool showBack;
  final List<JmBarAction> actions;
  final ValueListenable<bool> loading;
  final VoidCallback onBack;
  final String backLabel;

  static const Color _brandStart = Color(0xFFE53935);
  static const Color _brandEnd = Color(0xFFFF8A65);

  @override
  Size get preferredSize =>
      Size.fromHeight(pageToolbarHeight + LoadingBar.extent);

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final top = MediaQuery.paddingOf(context).top;
    final headerHeight = top + pageToolbarHeight;
    return Semantics(
      container: true,
      child: Stack(
        clipBehavior: Clip.none,
        children: <Widget>[
          // 顶栏背景：只用与页面同色的渐变 scrim，末端完全透明地溶解，
          // 不画全宽玻璃板——大 pane 在深色下显脏，还会和内容出色差硬边。
          // 玻璃质感交给下面的小圆钮；内容从 scrim 背后滑过时渐隐。
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: headerHeight,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: <Color>[
                      SurfaceLevel.page.colorOf(scheme).withValues(alpha: 0.97),
                      SurfaceLevel.page.colorOf(scheme).withValues(alpha: 0.82),
                      SurfaceLevel.page.colorOf(scheme).withValues(alpha: 0),
                    ],
                    stops: const <double>[0, 0.45, 1],
                  ),
                ),
              ),
            ),
          ),
          SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: <Widget>[
                  if (showBack)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Tooltip(
                        message: backLabel,
                        child: _glassIcon(
                          context,
                          glyph: Glyphs.arrowBack,
                          tooltip: backLabel,
                          onPressed: onBack,
                        ),
                      ),
                    ),
                  Expanded(child: _title(context)),
                  const SizedBox(width: 8),
                  ..._actions(context),
                ],
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: LoadingBar.extent,
            child: ValueListenableBuilder<bool>(
              valueListenable: loading,
              builder: (_, active, _) => LoadingBar(active: active),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _actions(BuildContext context) {
    if (actions.isEmpty) return const <Widget>[];
    return <Widget>[
      for (final action in actions)
        Padding(
          padding: const EdgeInsets.only(left: 8),
          child: Tooltip(
            message: action.tooltip,
            child: action.label == null
                ? _glassIcon(
                    context,
                    glyph: action.glyph,
                    tooltip: action.tooltip,
                    onPressed: action.onPressed,
                  )
                : GlassLabelButton(
                    glyph: action.glyph,
                    label: action.label!,
                    tooltip: action.tooltip,
                    onPressed: action.onPressed,
                  ),
          ),
        ),
    ];
  }

  /// 按全局液态玻璃开关选择按钮材质（复用公共 [GlassIconButton]）。
  Widget _glassIcon(
    BuildContext context, {
    required Glyph glyph,
    required String tooltip,
    required VoidCallback onPressed,
  }) {
    return GlassIconButton(
      glyph: glyph,
      tooltip: tooltip,
      onPressed: onPressed,
    );
  }

  Widget _title(BuildContext context) {
    final text = title;
    if (text == null) return const SizedBox.shrink();

    final scheme = context.colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: <Widget>[
        Container(
          width: 5,
          height: 32,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: <Color>[_brandStart, _brandEnd],
            ),
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 12),
        Flexible(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyle.title1.of(context, emphasized: true).copyWith(
                  color: scheme.onSurface,
                  letterSpacing: -0.5,
                ),
          ),
        ),
      ],
    );
  }
}

/// 液态玻璃完全体圆形图标按钮：prism 的 pill 透镜（色散 + 折射 + 磨砂），
/// 圆形 clipper 让它成为一枚独立玻璃圆钮。按压时发光反馈。
class _LiquidIcon extends StatefulWidget {
  const _LiquidIcon({
    required this.glyph,
    required this.tooltip,
    required this.onPressed,
    this.iconColor,
  });

  final Glyph glyph;
  final String tooltip;
  final VoidCallback onPressed;
  final Color? iconColor;

  @override
  State<_LiquidIcon> createState() => _LiquidIconState();
}

class _LiquidIconState extends State<_LiquidIcon> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    // pill 本身就是透镜（负 refraction + 色散 + 磨砂），
    // 这里保持默认 full optics，只在按压时提亮，即「完全体」。
    final style = LiquidGlassStyle.pill(scheme);
    // 液态玻璃圆钮：GestureDetector / Listener 必须用 opaque 覆盖整块
    // 44dp 玻璃面。默认 deferToChild 只有中间的 22dp 图标能命中，
    // 就会出现「看到一大圈、只有中间能点」的错觉。
    return GestureDetector(
      onTap: widget.onPressed,
      behavior: HitTestBehavior.opaque,
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (_) => setState(() => _pressed = true),
        onPointerUp: (_) => setState(() => _pressed = false),
        onPointerCancel: (_) => setState(() => _pressed = false),
        child: Semantics(
          button: true,
          label: widget.tooltip,
          onTap: widget.onPressed,
          child: LiquidGlass(
            style: style,
            pressed: _pressed,
            clipper: const _CircleGlassClipper(),
            child: SizedBox(
              width: _buttonSize,
              height: _buttonSize,
              child: Center(
                child: GlyphIcon(widget.glyph, size: 22, color: widget.iconColor),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 把玻璃裁成圆形（pill 透镜会沿圆形边缘弯折出高光与色散）。
class _CircleGlassClipper extends CustomClipper<Path> {
  const _CircleGlassClipper();

  @override
  Path getClip(Size size) => Path()..addOval(Offset.zero & size);

  @override
  bool shouldReclip(_CircleGlassClipper oldDelegate) => false;
}
