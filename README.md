# FlutterJM3-Plus

> ⚠️ **群友二改版本**：本分支由群友基于 [FlutterJM](https://github.com/Steve16234/FlutterJM3) 的 `main` 分支**二次修改**而来，属于社区衍生版本，**非原作者维护、非官方发布**。功能与稳定性以本分支实际代码为准，使用问题请自行排查。

一个用 Flutter 编写的第三方漫画 / 图像聚合阅读客户端。在 `main` 分支的 JM 阅读能力之上，本分支新增 **E-Hentai** 与 **Pixiv** 两个数据源，形成 JM / E-Hentai / Pixiv 三站统一入口；界面沿用 [FlClash](https://github.com/chen08209/FlClash) 的 `prism_ui` 设计系统，带液态玻璃（Liquid Glass）折射效果，支持手机、平板与桌面自适应布局。

- **许可证**：[GPL-3.0](LICENSE)
- **版本**：1.0.0+1（Dart SDK `^3.14.0`）
- **构建状态**：[![Build Android APK](https://github.com/Steve16234/FlutterJM3/actions/workflows/build.yml/badge.svg)](https://github.com/Steve16234/FlutterJM3/actions/workflows/build.yml)

> 本项目为学习与技术交流目的的非官方客户端，与任何站点官方无关。详见文末[免责声明](#免责声明)。

## 与主分支（main）的区别

> 本分支是**群友二次修改版**，不是官方 main 的简单同步，而是围绕「多站点聚合」做了实质性扩展。以下差异均可在 `lib/core/` 与 `lib/screens/` 的源码中核对。

| 对比项 | 官方 `main` 分支 | `kei/deepseek`（群友二改版） |
| --- | --- | --- |
| **版本性质** | 原作者维护的官方版本 | 群友二次修改的社区衍生版，非官方 |
| **数据源** | JM 单站 | JM + E-Hentai + Pixiv **三站聚合** |
| **站点客户端** | `gateway_client` | `gateway_client` + `ehentai_client` + `pixiv_client` |
| **登录方式** | 站点账号登录 | 站点账号 + Pixiv OAuth（Access / Refresh Token） |
| **详情页** | 通用专辑详情 | 每站独立详情：`ehentai_detail_screen`、`pixiv_work_screen`、`pixiv_collection_screen` |
| **下载服务** | JM 章节下载 | 三站各自下载：`download_service` / `ehentai_download_service` / `pixiv_download_service` |
| **离线阅读** | 本地图片直读 | 新增统一离线源 + 各站离线读取（`offline_read_source` / `external_offline`） |
| **外部预览** | — | 新增 `external_preview_screen` / `external_preview_source` |
| **界面基础** | prism_ui 液态玻璃 | **继承并保留** main 的 prism_ui 全套界面重构（液态玻璃、竖向 dock、glyph 图标等） |

一句话概括：**官方 main 是 JM 单站客户端；本分支在其界面与阅读能力之上，由群友追加了 E-Hentai、Pixiv 两个数据源及对应的登录、详情、下载、离线链路。**

## 功能特性

### 多站点

- **JM**：网关线路加密下发、时间签名 Token、响应解密与 401 处理，支持关键词 / 排序 / 历史搜索与 JM 号直达
- **E-Hentai**：列表 / 详情页 HTML 解析（官方 API 无搜索端点），支持搜索与章节打包下载
- **Pixiv**：OAuth 登录（Access / Refresh Token）、作品与合集浏览、插画阅读

### 浏览与发现

- 首页推荐、最新更新、每周连载等板块并发加载
- 分类筛选、热门标签、随机推荐、每周必看（按期数筛选）
- 搜索历史本地持久化

### 阅读

- 纵向逐页滚动阅读，页图走三层缓存 + 乱序还原管线
- 底部进度胶囊：拖动滑杆跳页，浮出缩略图预览窗，松手跳转并自动定位
- 阅读进度记忆（后台 / 退出时落盘，下次进入自动恢复）
- 快速拖动经防抖与缩略图压缩处理，避免界面冻结

### 账号（需登录）

- 登录 / 注销，登录态仅在服务端判定失效（401）时清除
- 收藏（含收藏夹）、浏览历史、追踪作品、站内通知与未读数
- 发表评论 / 回复 / 剧透标记

### 离线

- 章节下载支持逐页下载与服务端打包 zip 两种方式，均支持断点续传（HTTP Range）
- 统一离线源从本地图片直接读取，完全不走网络
- 支持把下载页显示到系统相册

### 设置

- 主题（跟随系统 / 浅色 / 深色）、界面语言（简体中文 / 繁體中文 / English / 日本語 / 跟随系统）
- 线路测速与手动切换（带兜底线路）
- 低性能模式：关闭液态玻璃，退回普通填充
- 缓存占用统计与清理

### 界面

- 手机：底部浮动导航 dock；平板 / 桌面（宽度断点 720）：左侧竖向玻璃胶囊，页面状态保活、按需构建
- 液态玻璃 shader 对 dock、顶栏、搜索框、弹窗做背景折射；低性能模式整体降级
- 矢量 glyph 图标（无图标字体），四级表面层级与连续圆角 token

## 技术架构

| 层 | 实现 |
| --- | --- |
| 应用根 | `prism.PrismApp`（替代 `MaterialApp`），`AppState` 经 Provider 注入 |
| 网络 | `http` + `pointycastle` / `crypto`：线路清单解密、时间签名 Token、响应解密、重试与 401 处理 |
| 页面解析 | `html`：E-Hentai / Pixiv 列表与详情的 HTML 解析 |
| 站点客户端 | `gateway_client`（JM）、`ehentai_client`、`pixiv_client` |
| 图片 | `image_loader` 三层缓存（解码图 / 字节 / 磁盘）+ `image_unscramble` 乱序还原 + 引用计数 |
| 下载 / 离线 | `download_service` / `ehentai_download_service` / `pixiv_download_service` + `offline_storage` / `offline_read_source`，`archive` 解压 zip |
| 状态 | `AppState`（`ChangeNotifier`）统一承载登录态、线路、主题、语言、搜索历史 |
| 持久化 | `settings_store` 写 `settings.json`；阅读进度、章节索引、缓存各自落盘 |
| 设计系统 | 内联 `packages/prism_ui`（path 依赖），含液态玻璃 shader 与 glyph 图标 |
| 多语言 | `lib/l10n/jm_strings.dart`，四种语言文案，领域枚举 `JmLanguage` 仅在 `main.dart` 映射为 `Locale` |

领域枚举（主题 `JmThemeMode`、语言 `JmLanguage`）与 UI 库解耦，状态层不依赖任何具体 UI 库。

## 环境要求

- Flutter：**3.50.0**（CI 锁定版本；本地需 ≥ 3.47，见 `packages/prism_ui/pubspec.yaml`）
- Dart SDK：`^3.14.0`
- Android 构建：JDK **21**（CI 使用 Temurin 21）+ Android SDK

## 构建与运行

```bash
flutter pub get
flutter analyze          # 静态分析
flutter test             # 运行测试
flutter build apk --release
```

产物位于 `build/app/outputs/flutter-apk/app-release.apk`。CI（`.github/workflows/build.yml`）会在 push 时自动分析、测试并打出**签名 Release APK**，签名材料通过仓库 Secrets（`ANDROID_KEYSTORE_BASE64` 等）注入。

本地构建若遇到 JDK 版本不匹配（Windows / PowerShell 示例）：

```powershell
$env:ANDROID_HOME = "Q:\AndroidstudioSDK"
$env:ANDROID_SDK_ROOT = "Q:\AndroidstudioSDK"
$env:JAVA_HOME = "Q:\Androidstudio\jbr"
Get-Process java | Stop-Process -Force   # 清掉旧 daemon
```

## 目录结构

```
lib/
├── core/       站点客户端、网关协议、缓存、图片管线、下载与离线源、设置 / 主题 / 语言
├── data/       数据模型（账号、专辑等）
├── l10n/       多语言文案与本地化 delegate
├── screens/    页面（首页、搜索、书库、各站详情、阅读器、设置、账号等）
├── state/      AppState 全局状态
├── theme/      Prism 主题接入
├── ui/         共享组件（页面骨架、卡片、行、分组、搜索框、竖向 dock、玻璃胶囊等）与 glyph 图标
└── widgets/    业务组件（卡片转场、下载面板、评论区、分享面板等）
packages/prism_ui/   内联的 Prism 设计系统（path 依赖）
docs/                设计系统 API 速查、UI 套件用法与迁移规约
test/                单元 / widget 测试
```

## 测试

`test/` 下有 20+ 个测试文件，覆盖网关协议、图片乱序还原、缓存、登录、通知、阅读器缓存、液态玻璃零尺寸与 ViewScope 回归等。`docs/` 内含 UI 套件用法、`prism_ui` API 速查与迁移规约。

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

本项目通过对客户端与站点公开接口的观察实现，仅供个人学习、技术研究与交流使用，**不提供、不托管任何内容**，也不代表任何站点官方立场。使用者应遵守所在地区的法律法规，因使用本项目产生的任何后果由使用者自行承担。
