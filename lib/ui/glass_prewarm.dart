import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

/// 预热液态玻璃的 fragment shader。
///
/// prism 是在**第一次绘制玻璃面板**时才去加载并编译 shader 的
/// （`liquid_glass.dart` 里的 `_GlassProgram.request`），桌面端这一次编译
/// 实测要 2 秒以上，而且发生在 UI 线程上——正好卡在「选完线路进主界面」
/// 那一帧（起始页没有任何玻璃，所以问题第一次暴露在那里）。
///
/// 这里在应用启动时就画一个 1×1 的透明玻璃面板，把编译成本挪到用户已经在
/// 等线路测速的时候；等真正进主界面时 `_GlassProgram` 已经缓存好了。
/// 编译完成后（约 3 秒）这个面板就撤掉，不占后续任何一帧。
///
/// 只负责预热，不参与布局：外面套 `IgnorePointer` + `Positioned` 1×1，
/// 用户看不到、也点不到。
class JmGlassPrewarm extends StatefulWidget {
  const JmGlassPrewarm({super.key, this.enabled = true});

  /// 关掉液态玻璃时（低性能模式的极端档）不必预热。
  final bool enabled;

  @override
  State<JmGlassPrewarm> createState() => _JmGlassPrewarmState();
}

class _JmGlassPrewarmState extends State<JmGlassPrewarm> {
  /// shader 编译是异步的，留够时间让它落地，然后撤掉这个 1×1 面板。
  static const Duration _hold = Duration(seconds: 3);

  late bool _done = !widget.enabled;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    if (_done) return;
    _timer = Timer(_hold, () {
      if (mounted) setState(() => _done = true);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_done) return const SizedBox.shrink();
    return Positioned(
      left: 0,
      top: 0,
      width: 1,
      height: 1,
      child: IgnorePointer(
        child: LiquidGlass(
          style: const LiquidGlassStyle(tint: Color(0x00000000)),
        ),
      ),
    );
  }
}
