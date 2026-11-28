#!/usr/bin/env bash
# 一键编译 release APK（需本机已装 Flutter 3.50.0 / Dart 3.14 + Android SDK + JDK 21）。
# 用法：bash build_apk.sh
set -euo pipefail

echo "==> 检查 Flutter 版本（需 3.50.0 / Dart 3.14）"
flutter --version

echo "==> 拉取依赖"
flutter pub get

echo "==> 静态分析（不作为失败条件）"
flutter analyze || true

echo "==> 运行测试（不作为失败条件）"
flutter test || true

echo "==> 编译 release APK"
flutter build apk --release

APK="build/app/outputs/flutter-apk/app-release.apk"
if [ -f "$APK" ]; then
  mkdir -p out
  cp "$APK" "out/FlutterJM3-Plus-release.apk"
  echo "==> 完成：out/FlutterJM3-Plus-release.apk"
  ls -lh out/
else
  echo "!! 未找到 APK，请检查编译日志" >&2
  exit 1
fi
