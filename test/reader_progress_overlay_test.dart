import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_ui/prism_ui.dart' as prism;

import 'package:flutterjm/ui/reader_progress_sheet.dart';

/// 回归：快速拖动阅读器进度条时，预览气泡的 [OverlayEntry] 会在同一帧内
/// 被连续 insert 两次。
///
/// 原因：`OverlayEntry.mounted` 反映的是 entry 的 widget 是否已经 build，
/// 而不是是否已经在 Overlay 的 entries 里；insert 之后要等下一帧 Overlay
/// rebuild 才变 true。键盘动画/掉帧时同一帧会收到多个 move 事件，于是
/// 第二次 `_scrubTo` 再 insert 一次：debug 下抛
/// 「The specified entry is already present in the target Overlay」，
/// release 下同一个 entry 在 Overlay 里出现两次，元素树/hit-test 被破坏，
/// 表现为所有控件失灵、只有系统返回键可用。
void main() {
  testWidgets('同一帧内连续拖动进度条不会重复插入预览气泡', (tester) async {
    await tester.pumpWidget(
      prism.PrismApp(
        theme: prism.ThemeData(brightness: Brightness.light),
        liquidGlass: prism.LiquidGlassQuality.standard,
        home: Align(
          alignment: Alignment.bottomCenter,
          child: SizedBox(
            width: 800,
            child: ReaderProgressSheet(
              currentPage: 1,
              total: 30,
              onJump: (_) {},
              height: 56,
              bottomMargin: EdgeInsets.zero,
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    final slider = find.byType(prism.Slider);
    expect(slider, findsOneWidget);

    // 连续两次 move 之间不 pump：Overlay 没有机会 rebuild，
    // 旧实现会在第二次 insert 时抛异常。
    final gesture = await tester.startGesture(tester.getCenter(slider));
    await gesture.moveBy(const Offset(30, 0));
    await gesture.moveBy(const Offset(30, 0));
    expect(tester.takeException(), isNull);

    await gesture.up();
    await tester.pump();
    expect(tester.takeException(), isNull);

    // 卸载后把首次提示的 5 秒计时器跑掉，避免 pending timer 失败。
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 6));
  });
}
