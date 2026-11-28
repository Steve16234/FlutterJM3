import 'package:flutter/physics.dart';
import 'package:flutter/widgets.dart';

/// A subtle physical press: the card bends towards the touch point, its near
/// corner dips, the far corner lifts and its shadow deepens. The transform is
/// paint-only, so hit testing and the built-in ink/tint feedback of the card
/// keep using the original, untransformed geometry.
class PhysicalPress extends StatefulWidget {
  const PhysicalPress({
    super.key,
    this.enabled = true,
    this.maxTilt = 0.16,
    this.perspective = 600,
    this.pressedScale = 0.955,
    this.depth = 26,
    this.shape,
    required this.child,
  });

  final bool enabled;

  /// Maximum rotation around each axis, in radians. 0.16 is about 9.2°.
  final double maxTilt;

  /// Camera distance for the perspective matrix. Smaller = stronger 3D.
  final double perspective;

  final double pressedScale;

  /// How far the card sinks along Z while held.
  final double depth;

  /// Shadow outline. Usually the card's own [OutlinedBorder].
  final OutlinedBorder? shape;

  final Widget child;

  @override
  State<PhysicalPress> createState() => _PhysicalPressState();
}

class _PhysicalPressState extends State<PhysicalPress>
    with SingleTickerProviderStateMixin {
  static final SpringDescription _downSpring = SpringDescription.withDampingRatio(
    mass: 1,
    stiffness: 520,
    ratio: 0.86,
  );
  static final SpringDescription _releaseSpring =
      SpringDescription.withDampingRatio(
    mass: 1,
    stiffness: 320,
    ratio: 0.62,
  );

  late final AnimationController _press = AnimationController(vsync: this);
  Offset _tilt = Offset.zero;
  int? _pointer;

  @override
  void dispose() {
    _press.dispose();
    super.dispose();
  }

  double _normalized(double value, double extent) {
    if (extent <= 0) return 0;
    return ((value / extent) * 2 - 1).clamp(-1.0, 1.0).toDouble();
  }

  Offset _tiltOf(PointerEvent event) {
    final box = context.findRenderObject();
    if (box is! RenderBox || box.size.isEmpty) return Offset.zero;
    return Offset(
      _normalized(event.localPosition.dx, box.size.width),
      _normalized(event.localPosition.dy, box.size.height),
    );
  }

  void _animateTo(double target, SpringDescription spring) {
    _press.animateWith(SpringSimulation(spring, _press.value, target, 0));
  }

  void _down(PointerDownEvent event) {
    if (!widget.enabled || _pointer != null) return;
    _pointer = event.pointer;
    setState(() => _tilt = _tiltOf(event));
    _animateTo(1, _downSpring);
  }

  void _move(PointerMoveEvent event) {
    if (!widget.enabled || event.pointer != _pointer) return;
    setState(() => _tilt = _tiltOf(event));
  }

  void _end(PointerEvent event) {
    if (event.pointer != _pointer) return;
    _pointer = null;
    _animateTo(0, _releaseSpring);
  }

  Matrix4 _matrixOf(double value) {
    final p = value.clamp(0.0, 1.0).toDouble();
    final scale = 1 - (1 - widget.pressedScale) * p;
    // Touch below the center => dy > 0; rotateX negative makes the lower edge
    // sink and the opposite edge lift, like pressing a physical card corner.
    final rotateX = -_tilt.dy * widget.maxTilt * p;
    final rotateY = _tilt.dx * widget.maxTilt * p;
    return Matrix4.identity()
      ..setEntry(3, 2, -1 / widget.perspective)
      ..translateByDouble(0, 0, -widget.depth * p, 1)
      ..rotateX(rotateX)
      ..rotateY(rotateY)
      ..scaleByDouble(scale, scale, 1, 1);
  }

  @override
  Widget build(BuildContext context) {
    final listener = Listener(
      onPointerDown: _down,
      onPointerMove: _move,
      onPointerUp: _end,
      onPointerCancel: _end,
      child: widget.child,
    );

    return AnimatedBuilder(
      animation: _press,
      child: listener,
      builder: (context, child) {
        final p = _press.value.clamp(0.0, 1.0).toDouble();
        final shadow = BoxShadow(
          color: Color(0x3D000000).withValues(alpha: 0.18 + 0.26 * p),
          blurRadius: 10 + 24 * p,
          offset: Offset(0, 3 + 10 * p),
          spreadRadius: -2 - 3 * p,
        );
        final transformed = Transform(
          transformHitTests: false,
          alignment: Alignment.center,
          transform: _matrixOf(_press.value),
          child: child,
        );
        final shape = widget.shape;
        if (shape == null) return transformed;
        return DecoratedBox(
          decoration: ShapeDecoration(
            color: const Color(0x00000000),
            shadows: <BoxShadow>[shadow],
            shape: shape,
          ),
          child: transformed,
        );
      },
    );
  }
}
