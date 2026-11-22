import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

import '../l10n/l10n.dart';

import 'glass_capsule.dart';
import 'icons/icons.dart';

/// 叠在可滚动页面上的「返回顶部」圆钮。
///
/// 监听传入的 [controller]：滚动超过 [threshold] 时淡入，点击后平滑滚回顶部，
/// 回到顶部后淡出。它与内容同属一个 Stack，不占布局空间。
/// 视觉复用 [GlassCapsule] 圆钮，和页面上的其它玻璃控件保持同一套材质。
class ScrollToTopButton extends StatefulWidget {
  const ScrollToTopButton({
    super.key,
    required this.controller,
    this.threshold = 480,
    this.right = 16,
    this.bottom = 16,
  });

  final ScrollController controller;

  /// 超过这个滚动距离后显示按钮。
  final double threshold;

  final double right;

  /// 距底部的安全距离；调用方一般传 `16 + context.bottomInset` 让开浮动 dock。
  final double bottom;

  @override
  State<ScrollToTopButton> createState() => _ScrollToTopButtonState();
}

class _ScrollToTopButtonState extends State<ScrollToTopButton> {
  static const _duration = Duration(milliseconds: 200);
  static const _scrollDuration = Duration(milliseconds: 420);

  bool _visible = false;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onScroll);
  }

  @override
  void didUpdateWidget(ScrollToTopButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onScroll);
      widget.controller.addListener(_onScroll);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onScroll);
    super.dispose();
  }

  void _onScroll() {
    if (!widget.controller.hasClients) return;
    final show = widget.controller.offset > widget.threshold;
    if (show != _visible) setState(() => _visible = show);
  }

  void _toTop() {
    widget.controller.animateTo(
      0,
      duration: _scrollDuration,
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return Positioned.fill(
      child: AnimatedOpacity(
        opacity: _visible ? 1 : 0,
        duration: _duration,
        curve: Curves.easeOut,
        child: AnimatedScale(
          scale: _visible ? 1 : 0.8,
          duration: _duration,
          curve: Curves.easeOutBack,
          alignment: Alignment.bottomRight,
          child: IgnorePointer(
            ignoring: !_visible,
            child: Align(
              alignment: Alignment.bottomRight,
              child: Padding(
                padding: EdgeInsets.only(
                  right: widget.right,
                  bottom: widget.bottom,
                ),
                child: Semantics(
                  button: true,
                  label: context.l10n.scrollToTop,
                  child: GlassCapsule(
                    height: 56,
                    child: SizedBox(
                      width: 56,
                      child: IconButton(
                        tooltip: context.l10n.scrollToTop,
                        onPressed: _toTop,
                        padding: EdgeInsets.zero,
                        icon: GlyphIcon(
                          AppGlyphs.arrowUp,
                          color: scheme.onSurface,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
