import 'package:flutter/foundation.dart';

/// 主框架页签切换计数器。
///
/// RootShell 切换页签时递增；空态插图（JmEmpty）监听它，让每次「回到」一个
/// 页面都像第一次打开那样重播插画入场动画（IndexedStack 会保活页面 State，
/// 仅靠 didChangeDependencies 无法感知重新可见）。
final ValueNotifier<int> pageVisit = ValueNotifier<int>(0);

/// 切换页签时调用，通知所有监听者当前页面访问发生变化。
void bumpPageVisit() => pageVisit.value++;
