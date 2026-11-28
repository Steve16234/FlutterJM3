import 'package:flutter/widgets.dart';
import 'package:prism_ui/card_surface.dart';
import 'package:prism_ui/context.dart';
import 'package:prism_ui/liquid_glass.dart';
import 'package:prism_ui/press_surface.dart';
import 'package:prism_ui/shape.dart';
import 'package:prism_ui/surface.dart';
import 'package:prism_ui/typography.dart';

class SegmentedControl<T> extends StatelessWidget {
  const SegmentedControl({
    super.key,
    required this.segments,
    required this.value,
    required this.onChanged,
    this.onGlass = false,
  });

  static const double _height = 44;
  static const double _inset = 4;

  final List<(T, String)> segments;
  final T value;
  final ValueChanged<T> onChanged;

  /// 底座换成液态玻璃（和搜索胶囊 / dock 同一套 shader）。
  ///
  /// 只有开着 [LiquidGlassScope] 时才生效，低性能模式照样回落成实底
  /// raised surface——玻璃 shader 是这枚控件最贵的一层，不能强行开。
  final bool onGlass;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final count = segments.length;
    final index = segments.indexWhere((segment) => segment.$1 == value);
    final glass = onGlass && LiquidGlassScope.of(context);
    final track = Stack(
      children: [
        if (index >= 0)
          AnimatedAlign(
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOutCubic,
            alignment: AlignmentDirectional(
              count == 1 ? 0 : index * 2 / (count - 1) - 1,
              0,
            ),
            child: FractionallySizedBox(
              widthFactor: 1 / count,
              heightFactor: 1,
              child: DecoratedBox(
                decoration: ShapeDecoration(
                  color: colorScheme.primary,
                  shape: AppShape.full,
                ),
              ),
            ),
          ),
        Row(
          children: [
            for (final (option, label) in segments)
              Expanded(
                child: PressSurface(
                  fill: const Color(0x00000000),
                  shape: AppShape.full,
                  look: option == value ? PressLook.none : PressLook.ink,
                  ringStandsOff: option == value,
                  selected: option == value,
                  childFills: true,
                  // A null onPressed would unfocus the selected segment.
                  onPressed: option == value
                      ? () {}
                      : () => onChanged(option),
                  child: Center(
                    child: AnimatedDefaultTextStyle(
                      duration: const Duration(milliseconds: 200),
                      style: AppTextStyle.subheadline
                          .of(context, emphasized: option == value)
                          .copyWith(
                            color: option == value
                                ? colorScheme.onPrimary
                                : colorScheme.onSurfaceVariant,
                          ),
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
    final padded = Padding(
      padding: const EdgeInsets.all(_inset),
      child: track,
    );
    return SizedBox(
      height: _height,
      child: glass
          // 和胶囊顶栏同一档：弱透镜 + 轻微雾化，不放大内容。
          ? LiquidGlass(
              style: LiquidGlassStyle.pill(
                colorScheme,
              ).copyWith(blur: 0, hazeBlur: 10),
              borderRadius: AppRadius.all(AppCorner.full),
              child: padded,
            )
          : DecoratedBox(
              decoration: ShapeDecoration(
                color: context.raisedSurfaceLevel.colorOf(colorScheme),
                shape: AppShape.full,
              ),
              child: padded,
            ),
    );
  }
}
