# 阅读器「控件全部失效、只剩返回键」排查报告

日期：2026-12-04
设备：`emulator-5554`（SM-A5260 / Android 15 / x86_64 / 1920×1080 横屏）
包名：`com.Steve1623.FlutterJM3`

## 1. 构建与安装（镜像源）

```powershell
$env:ANDROID_HOME='Q:\AndroidstudioSDK'
$env:JAVA_HOME='Q:\Androidstudio\jbr'            # SDK 自带 JDK 27 与 Gradle 9.5 不兼容
$env:PUB_HOSTED_URL='https://pub.flutter-io.cn'
$env:FLUTTER_STORAGE_BASE_URL='https://storage.flutter-io.cn'
flutter build apk --debug --target-platform android-x64
```

- Gradle 走 `android/settings.gradle.kts` 里的阿里云镜像，wrapper 走腾讯镜像。
- 产物：`build/app/outputs/flutter-apk/app-debug.apk`（125,961,807 字节）。
- 安装：`adb install -r -t build/app/outputs/flutter-apk/app-debug.apk` → `Success`。

## 2. 结论（根因）

阅读器底部进度条拖动时，预览气泡的 `OverlayEntry` 会被**同一帧内重复 insert**。

`_scrubTo` 原实现：

```dart
final bubble = _bubble ??= OverlayEntry(builder: _bubbleBuilder);
if (!bubble.mounted) {
  Overlay.of(context, rootOverlay: true).insert(bubble);
}
```

Flutter 3.50 的 `OverlayEntry.mounted` 表示的是 **entry 的 widget 已经 build**，
而不是「已经在 Overlay 的 entries 里」。`OverlayState.insert` 只把 entry 放进
`_entries` 并 `setState`，要等**下一帧** Overlay rebuild 之后 `mounted` 才为 true。
同一帧内连续收到多个 move 事件（键盘动画、掉帧时很常见）时，第二次 `_scrubTo`
仍看到 `mounted == false`，于是对同一个 entry 再 insert 一次：

- debug：`assert` 抛
  `The specified entry is already present in the target Overlay`，
  异常在 `HorizontalDragGestureRecognizer` 的 `onUpdate` 里被捕获，手势状态被破坏；
- release：断言关闭，同一个 `OverlayEntry` 真的在 Overlay 里出现两次，
  `_Theater`/元素树与 hit-test 被破坏。界面仍会绘制、系统返回键仍可用，
  但所有控件都不再命中 —— 与「控件不可用、只有返回键有效」的现象一致。

「卡死时突然弹出键盘」是触发窗口：页号输入框获得焦点后 IME 动画会拖慢帧，
让同一帧内更容易堆积多个拖动事件；触发点就在阅读器底部进度条/页号输入这一行。

## 3. 证据

用 `flutter attach` 连接运行中的 debug 进程后，在「页号输入框打开（键盘显示）
→ 快速拖进度条」时捕获到：

```
EXCEPTION CAUGHT BY GESTURE
The following assertion was thrown while handling a gesture:
The specified entry is already present in the target Overlay.
The OverlayEntry was:
  OverlayEntry#d0f65(opaque: false; maintainState: false)
The Overlay the OverlayEntry was trying to insert to was:
  OverlayState#1c0c5(entries: [OverlayEntry#dacf3(...), OverlayEntry#d0f65(...)])

#0  OverlayState._debugCanInsertEntry (overlay.dart:698)
#1  OverlayState.insert (overlay.dart:745)
#2  _ProgressControlsState._scrubTo (reader_progress_sheet.dart:283)
#3  _SliderState._set (prism_ui/slider.dart:110)
#4  _SliderState.build.<anonymous closure>.<anonymous closure> (slider.dart:183)
#5  DragGestureRecognizer._checkUpdate (monodrag.dart:871)
...
#10 GestureArenaManager._resolveInFavorOf (arena.dart:291)
...
Handler: "onUpdate"
Recognizer: HorizontalDragGestureRecognizer#fac13
```

之后每次拖动都会继续刷同一条异常（entry 已在 `_entries` 里、`mounted` 仍为 false）。

> 说明：服务端 `comic_read` 对未登录请求返回 `total_page: 0 / images: []`，
> 真机直接打开阅读器只能看到「该章节没有可显示的页面」，进度条是禁用的。
> 为了走到真实的手势代码，本次通过 debug 模式的 VM Service 向运行中的
> `ChapterCache` 注入了一个 30 页的临时章节（只存在内存，不改源码、不进 APK），
> 再 push 真实的 `ReaderScreen` 做复现。

## 4. 修复

`lib/ui/reader_progress_sheet.dart`：

- 新增 `bool _bubbleInserted`，insert 成功后置 true，`_hideBubble` remove 后置 false；
- `_scrubTo` 用 `_bubbleInserted` 而不是 `mounted` 做幂等判断；
- `_hideBubble` 只在确实插入过时才 `remove()`，避免 entry 从未插入时 remove 断言。

新增回归测试 `test/reader_progress_overlay_test.dart`：同一帧内连续两次拖动，
断言不抛异常。

## 5. 验证

- `flutter analyze lib/ui/reader_progress_sheet.dart test/reader_progress_overlay_test.dart`
  → `No issues found!`
- `flutter test test/reader_progress_overlay_test.dart` → `All tests passed!`
- 全量 `flutter test`：105 项通过；3 项与本次改动无关的网络用例失败
  （`dump_compare_test` / `find_num_test` / `verify_unscramble_test`，
  `HandshakeException: Connection terminated during handshake`，环境 TLS 问题）。
- 重新构建、安装修复版后，重复「页号输入 + 快速拖进度条 + 显隐 bars」10 轮：
  - logcat 中 `already present` / `EXCEPTION CAUGHT` 计数为 **0**；
  - 页号输入仍能弹键盘，输入 20 回车可跳到 `20 / 30`；
  - 点画面可正常显隐上下 bars，返回键正常。
- 干净重启后 logcat 无 `E/flutter`、无 ANR；唯一的 `F/libc ... uiautomator`
  是 `uiautomator dump` 进程退出时自身崩溃，不是应用。

## 6. 附带发现（未改动）

1. **首页搜索框焦点残留**：搜索框展开输入后按 Home 再回前台，
   `debugDumpFocusTree` 的 `primaryFocus` 仍是隐藏的 `EditableText`；
   在设置页（没有输入框）点刷新时 `mInputShown` 会变成 true，键盘可能“自己弹出来”。
   建议在 `AppLifecycleState.paused` 或切换 tab 时主动 `unfocus()`。
2. **未登录阅读为空**：`comic_read` 对未登录请求返回 0 页，真机阅读器无法加载图片；
   这是接口/登录态问题，与本次触摸失效无关。

## 7. 产物

- APK：`build/app/outputs/flutter-apk/app-debug.apk`
- 修复：`lib/ui/reader_progress_sheet.dart`
- 回归测试：`test/reader_progress_overlay_test.dart`
- 诊断脚本：`tool/diag_reader.dart`、`tool/vm_inspect.dart`、`tool/stress_reader.ps1`
