# FlutterJM

一个用 Flutter 编写的第三方漫画阅读客户端。发现、搜索、阅读、收藏与离线下载漫画，界面基于 [FlClash](https://github.com/chen08209/FlClash) 的 `prism_ui` 设计系统重写，带液态玻璃（Liquid Glass）折射效果，支持手机、平板与桌面自适应布局。

- **许可证**：[GPL-3.0](LICENSE)
- **当前版本**：1.0.0+1
- **构建状态**：[![Build Android APK](https://github.com/Steve16234/FlutterJM3/actions/workflows/build.yml/badge.svg)](https://github.com/Steve16234/FlutterJM3/actions/workflows/build.yml)

> 本项目为学习与技术交流目的的非官方客户端，与漫画站点官方无关。详见文末[免责声明](#免责声明)。

> **群友二改版**：想要 JM + E-Hentai + Pixiv 三站聚合的社区衍生版本，请前往 [`kei/deepseek` 分支](https://github.com/Steve16234/FlutterJM3/tree/kei/deepseek)——由群友基于本分支二次修改，非官方维护。详见[该分支 README](https://github.com/Steve16234/FlutterJM3/blob/kei/deepseek/README.md) 及[与主分支的区别](https://github.com/Steve16234/FlutterJM3/blob/kei/deepseek/README.md#与主分支main的区别)。

## 功能特性

**浏览与发现**
- 首页：推荐板块（横滑小卡）、最新更新、每周连载三个板块并发加载
- 分类筛选、热门标签、随机推荐、每周必看（按期数筛选）
- 搜索：关键词、排序、搜索历史（本地持久化）、JM 号直达

**阅读**
- 纵向逐页滚动阅读，页图走三层缓存 + 乱序还原管线
- 底部进度胶囊：拖动滑杆跳页，浮出缩略图预览窗，松手跳转并自动定位
- 阅读进度记忆（后台/退出时落盘，下次进入自动恢复）
- 拖动预览经防抖与缩略图压缩处理，快速拖动不会冻结界面

**账号（需登录）**
- 登录 / 注销，登录态仅在服务端判定失效（401）时清除
- 收藏（含收藏夹）、浏览历史、追踪作品、站内通知与未读数
- 发表评论 / 回复 / 剧透标记

**离线**
- 章节下载支持两种方式：逐页下载、服务端打包 zip，均支持断点续传（HTTP Range）
- 离线章节从本地图片直接读取，完全不走网络
- 可选择把下载页显示到系统相册

**设置**
- 主题（跟随系统 / 浅色 / 深色）、界面语言（简体中文 / 繁體中文 / English / 日本語 / 跟随系统）
- 线路测速与手动切换（网关线路清单加密下发，带兜底线路）
- 低性能模式（关闭液态玻璃，退回普通填充）
- 缓存占用统计与清理

**界面**
- 手机：底部浮动导航 dock；平板 / 桌面（宽度断点 720）：左侧竖向玻璃胶囊，页面状态保活、按需构建
- 液态玻璃 shader 对 dock、顶栏、搜索框、弹窗做背景折射；低性能模式整体降级
- 矢量 glyph 图标（无图标字体），四级表面层级与连续圆角 token

## 技术架构

| 层 | 实现 |
|---|---|
| 应用根 | `prism.PrismApp`（替代 MaterialApp），`AppState` 经 Provider 注入 |
| 网络 | `GatewayClient`：线路清单 AES-256-ECB 解密、时间签名 Token、响应 base64 密文解密、重试与 401 处理；桌面端经 `JmHttpClient` 读 Windows 系统代理 |
| 图片 | `PageImageLoader` 三层缓存（解码图 / 字节 / 磁盘）+ `ImageUnscrambler` 乱序还原 + 引用计数 |
| 状态 | `AppState`（ChangeNotifier）统一承载登录态、线路、主题、语言、搜索历史 |
| 持久化 | `SettingsStore` 写 `settings.json`；阅读进度、章节索引、缓存各自落盘 |
| 离线存储 | `PlatformStorage`：Android 走 `flutterjm/storage` 原生通道（MediaStore 入库 + 外部私有目录），Windows / Linux / macOS 直接读写 `<文档>/JMComic` |
| 平台能力 | `PlatformCaps`：相册 / 系统分享面板 / 应用内安装 APK 的有无，界面按它决定展示哪些入口 |
| 窗口 | `WindowPlatform` + `window_title_bar.dart`：Windows 无边框自绘标题栏（`flutterjm/window` 通道）；其它平台用系统标题栏 |
| 设计系统 | 内联 `packages/prism_ui`（path 依赖），含液态玻璃 shader 与 glyph 图标 |

核心模块位于 `lib/core/`（网关、缓存、图片管线、下载、离线源、设置等），页面位于 `lib/screens/`，共享组件位于 `lib/ui/`。领域枚举（主题、语言）与 UI 库解耦，仅在 `lib/main.dart` 做一次映射。

## 平台支持

| 能力 | Android | Windows 桌面 |
|---|---|---|
| 布局 | 底部浮动 dock（< 720dp） | 左侧竖向玻璃胶囊（≥ 720dp），无边框窗口 + 沉浸式自绘标题栏 |
| 离线下载目录 | `Android/data/<包名>/files/JMComic` | `%USERPROFILE%\Documents\JMComic` |
| 相册入库 | 设置页开关（MediaStore） | 无此概念，开关不展示；设置页可直接打开下载目录 |
| 分享页 / 章节 | 系统分享面板 | 在资源管理器中定位 zip（`explorer /select`） |
| 检查更新 | 系统下载器拉 APK + 拉起安装器 | 用默认浏览器打开发布页 |
| 返回 | 系统返回手势 / 返回键 | `Esc`、`Alt+←`、鼠标侧键 |
| 阅读器翻页 | 纵向滚动 / 拖进度条 | 以上再加 `↑` `↓` `空格` `PageUp` `PageDown` `Home` `End` |
| 输入 | 触摸 | 鼠标滚轮 / 拖拽滚动（含侧边滚动条）、键盘 |

桌面端与 Android 共用同一套代码，差异都收敛在 `lib/core/platform_caps.dart`（能力判断）、`lib/core/platform_storage.dart`（离线存储）与 `windows/runner`（窗口标题、最小尺寸、应用名与图标）。细节见 [docs/windows_port.md](docs/windows_port.md)。


## 环境要求

- Flutter：**3.50.0**（CI 锁定版本；本地需 ≥ 3.47，见 `packages/prism_ui/pubspec.yaml`）
- Dart SDK：`^3.14.0`（`pubspec.yaml`）
- Android 构建：JDK **21**（CI 使用 Temurin 21）+ Android SDK
- Windows 构建：Windows 10 1809+ / Windows 11 + **Visual Studio 2022**（工作负载「使用 C++ 的桌面开发」，含 Windows 10/11 SDK；Build Tools 版亦可）

## 构建与运行

```bash
flutter pub get
flutter analyze          # 静态分析
flutter test             # 运行测试
flutter build apk --release
flutter build windows --release
```

APK 产物位于 `build/app/outputs/flutter-apk/app-release.apk`，Windows 产物位于 `build/windows/x64/runner/Release/`（整个目录可打包分发，不需要安装器）。
CI（`.github/workflows/build.yml`）会在 push 时自动分析、测试，并行打出**签名 Release APK** 与两种 Windows 包，都挂在同一个 `build-N` Release 上：

- `FlutterJM-windows-x64.exe`：**自解压单文件**，双击即用（首次解压到 `%LOCALAPPDATA%\FlutterJM` 再启动）；
- `FlutterJM-windows-x64-portable.zip`：绿色版文件夹，解压后运行 `flutterjm.exe`。

签名材料通过仓库 Secrets（`ANDROID_KEYSTORE_BASE64` 等）注入。

本地构建若遇到 JDK 版本不匹配，需显式指定环境变量并清理残留的 Java daemon：

```powershell
$env:ANDROID_HOME = "Q:\AndroidstudioSDK"
$env:ANDROID_SDK_ROOT = "Q:\AndroidstudioSDK"
$env:JAVA_HOME = "Q:\Androidstudio\jbr"
Get-Process java | Stop-Process -Force   # 清掉旧 daemon
```

## 测试

`test/` 下有 20+ 个测试文件，覆盖网关协议、图片乱序还原、缓存、登录、通知、阅读器缓存、液态玻璃零尺寸与 ViewScope 回归等。当前 `flutter test` 全量通过（86 项）。`docs/` 内含 UI 套件用法、prism_ui API 速查与迁移规约。

## 许可证

本项目采用 **GNU General Public License v3.0**（GPL-3.0-or-later），完整条款见 [LICENSE](LICENSE)。内联的 `packages/prism_ui` 同样为 GPL v3。

```
Copyright (C) 2026 Steve16234

This program is free software: you can redistribute it and/or modify
it under the terms of the GNU General Public License as published by
the Free Software Foundation, either version 3 of the License, or
(at your option) any later version.

This program is distributed in the hope that it will be useful,
but WITHOUT ANY WARRANTY; without even the implied warranty of
MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
GNU General Public License for more details.
```

## 免责声明

本项目通过对客户端与站点公开接口的观察实现，仅供个人学习、技术研究与交流使用，不提供任何内容，也不代表站点官方立场。使用者应遵守所在地区的法律法规；因使用本项目产生的任何后果由使用者自行承担。
