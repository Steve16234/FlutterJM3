# Windows 桌面版适配说明

这份文档记录「让 Android 版跑在 Windows 上」改了什么、为什么这么改，以及哪些
系统差异是**故意不做**的。适配只动平台边界，不改业务逻辑（网关、缓存、阅读器
数据流一行没变）。

## 1. 适配前的问题

代码里只有两处真正依赖 Android 原生：

| 通道 | 方法 | 用途 |
|---|---|---|
| `flutterjm/storage` | `rootPath` / `savePage` / `listPages` / `fileSize` / `deleteFile` / `moveFile` / `makeZip` / `shareFiles` / `setGalleryVisible` | 离线下载落盘、分享、相册入库 |
| `flutterjm/update` | `openUrl` / `download` / `downloadStatus` / `install` / `deleteDownload` / `versionInfo` | 检查更新、下载安装 APK |

桌面端没有这两个通道的实现，调用直接抛 `MissingPluginException`，所以离线页、
下载、分享、检查更新、GitHub 链接全部失效。另外 Dart 的 `HttpClient` 在
Windows 上**不读系统代理**，而漫画站基本都要经代理才连得上。

## 2. 改动清单

### `lib/core/platform_caps.dart`（新增）

把「系统能力」的判断收在一处，界面层不再散落 `Platform.isAndroid`：

- `isDesktop`：Windows / Linux / macOS
- `hasSystemGallery`：Android / iOS（决定设置页是否展示「在相册中显示」）
- `hasSystemShareSheet`：Android / iOS（桌面退化为资源管理器定位）
- `canInstallApk`：仅 Android（决定「检查更新」是装 APK 还是打开发布页）

### `lib/core/platform_storage.dart`（新增）

与原生通道**同名同语义**的跨平台存储层，`DownloadService` 与离线页只认它：

- Android：仍然转发给 `flutterjm/storage`（MediaStore 入库、外部私有目录、
  系统分享面板，行为与适配前完全一致）；
- 桌面：直接在 Dart 里读写 `<文档>/JMComic`
  （`path_provider` 的 `getApplicationDocumentsDirectory`），
  分享 = `explorer /select,<file>`（macOS `open -R`，Linux `xdg-open`），
  相册开关 = 空操作，`makeZip` 用 `package:archive` 的 `ZipFileEncoder`。

安全与健壮性：

- 所有相对路径按 `/` 切段后逐段检查，`..` 直接拒绝（阻断目录穿越）；
- 桌面端不存在 `MediaStore`，`savePage` 就是普通文件写入；
- 缓存目录不可用时 `makeZip` 退到系统临时目录。

### `lib/core/download_service.dart`

- 存储调用改走 `PlatformStorage`；
- 路径段按 Windows 规则清洗：非法字符 `\ / : * ? " < > |`、控制字符、
  结尾的点与空格、`CON`/`NUL`/`COM1` 等保留名，并把每段截断到 64 字符
  （桌面路径上限比 Android 严格，作品名往往很长）；zip 包内条目名同样清洗；
- 注释里的「仅 Android」随之去掉。

### `lib/core/update_platform.dart`

- `openUrl`：Android 走通道；桌面用 `rundll32 url.dll,FileProtocolHandler`
  （失败退到 `cmd /c start`），macOS `open`，Linux `xdg-open`；
- `download` / `install` / `deleteDownload`：非 Android 抛 `UnsupportedError`，
  调用点先用 `UpdatePlatform.supportsInstall` 判断；
- `versionInfo`：桌面返回 null，设置页回落到 `pubspec.yaml` 的版本常量。

### `lib/screens/settings_screen.dart`

- 「在相册中显示」只在有系统相册的平台展示；
- 新增「下载目录」行（显示根目录绝对路径，桌面端点击在资源管理器中打开）；
- 「检查更新」在桌面端说明「由浏览器打开发布页」，发现新版本时按钮改为
  「打开发布页」，直接把 `UpdateInfo.releaseUrl` 交给浏览器，不再走 APK 下载。

### `lib/core/http_client.dart`（新增）

`JmHttpClient.create()` 取代裸 `http.Client()`（网关、图片加载、更新检查三处）：
Windows 上读注册表 `HKCU\...\Internet Settings` 的 `ProxyEnable` / `ProxyServer`，
把 `host:port` 设成 `HttpClient.findProxy`；只配了 socks 时按直连处理（Dart 的
`findProxy` 只支持 HTTP 代理）。其它平台保持 Dart 默认（读环境变量）。

### 桌面输入

- `lib/ui/desktop_shortcuts.dart`（新增）：`Esc`、`Alt+←`（macOS `Cmd+←`）、
  鼠标侧键都走 Navigator 的 `maybePop()`，与手机返回键同一条路径；只在桌面
  启用，挂在 Navigator 外层，因此对话框 / sheet 也能用 `Esc` 关掉。
- `lib/screens/reader_screen.dart`：阅读器加键盘翻页（`↑` `↓` `空格`
  `PageUp` `PageDown` `Home` `End`）。一页正好一屏，所以按页跳转等价于滚一屏。

### `windows/runner`

- 窗口标题 `JM`，默认 1280×800（刚好放下左侧竖胶囊 + 一行 4 张卡）；
- `WM_GETMINMAXINFO` 给最小尺寸 640×480（按 DPI 缩放），避免拖成不可用的窄条；
- `Runner.rc` 的 `ProductName` / `FileDescription` 改成 `JM`；
- `resources/app_icon.ico` 用 Android 的 launcher 图重新生成（16/24/32/48/64/128/256
  多尺寸，PNG 编码条目）。

## 3. 数据目录

| 用途 | Android | Windows |
|---|---|---|
| 设置 / 阅读进度 / 缓存索引 | `getApplicationSupportDirectory` | `%APPDATA%\com.steve1623\JM\` |
| 页图磁盘缓存 | `getApplicationCacheDirectory/jm_pages` | `%LOCALAPPDATA%` 下同名目录 |
| 离线章节 | `Android/data/<包名>/files/JMComic` | `%USERPROFILE%\Documents\JMComic` |
| 分享 / 打包的 zip | `externalCacheDir/share` | `<缓存目录>/share` |

Windows 的应用支持目录由 exe 的版本信息推导（`CompanyName` + `ProductName`），
所以改 `Runner.rc` 里的 `ProductName` 会改变数据目录，改之前要考虑旧数据迁移。

**下载目录是有兜底的**：`Documents` 并不总是可写（被安全软件保护、被重定向、
进程以受限令牌运行等，表现是创建目录时 `OS Error 5 拒绝访问`）。
`PlatformStorage._desktopRoot()` 按下面的顺序挑第一个真的能建出来的目录：

1. `<文档>/JMComic`
2. `<应用支持目录>/JMComic`
3. exe 所在目录下的 `JMComic`（便携版）
4. 系统临时目录下的 `JMComic`

全都失败时返回 null，设置页的「下载目录」行会显示「无法创建下载目录，点此重试」
（点一下重新探测），而不是一直停在「统计中…」。

**自定义下载目录**：设置页「下载目录」行尾有「打开」「更改」两个按钮。
「更改」会弹原生文件夹选择框（`flutterjm/window` 的 `pickFolder`，实现是
`IFileOpenDialog` + `FOS_PICKFOLDERS`，COM 由 `main.cpp` 里的
`CoInitializeEx(APARTMENTTHREADED)` 保证，runner 额外链了 `ole32.lib`）；
选中的路径存进 `<应用支持目录>/download_dir.json`，之后 `rootPath()` 优先用它，
失效（被删 / 不可写）时静默回落到上面的默认链。对话框里还有「恢复默认」。
「打开」= 在资源管理器里定位到该目录。实现顺序：

1. 原生 `SHOpenFolderAndSelectItems`（`flutterjm/window` 的 `openPath`）；
2. 失败则 `Process.start('explorer.exe', [path])`；
3. 还失败就把路径**复制到剪贴板**并提示（用户可直接粘到地址栏）。

第 3 步是给「以管理员身份运行」准备的：Windows 的 UIPI 会拦住提权进程驱动
非提权的资源管理器，`SHOpenFolderAndSelectItems` 直接返回
`E_ACCESSDENIED(0x80070005)`，`explorer.exe` 虽然起得来但会立刻退出、什么也
不打开。非提权运行（普通双击）时第 1 步就能成功。

注意：切换目录不会搬动已下载的章节——旧文件留在原目录，列表里的条目会读不到
（离线页会显示「本地页丢失」）。这是刻意的：搬几十 GB 文件的风险更大。

## 4. 故意不做 / 已知差异

- **应用内自动更新**：桌面没有安装器，也不该在运行中替换 exe。检查更新只负责
  打开发布页，用户手动下载新 zip 覆盖旧目录。
- **相册入库**：Windows 没有「相册 = 系统数据库」的概念，离线目录本身就是
  用户可见的普通文件夹。
- **系统分享面板**：桌面共享面板没有统一 API，改为在资源管理器中定位文件。
- **单实例 / 文件关联 / 托盘**：不在本次范围内。
- **本机已验证 `flutter build windows --release`**：开发机安装了 VS 2022 Build
  Tools（工作负载「使用 C++ 的桌面开发」，17.14 / MSVC 14.44 / SDK 10.0.26100）
  后本地构建通过。CI 里 `.github/workflows/build.yml` 的 `windows` job 用
  `windows-latest` 再复核一次，并把便携版 zip 和 APK 一起挂到同一个
  `build-N` Release。

### 沉浸式无边框标题栏

Windows 版去掉了系统标题栏（`WM_NCCALCSIZE` 返回 0），Flutter 内容从窗口
顶端铺满，顶部一条自绘标题栏由 Dart 画（`lib/ui/window_title_bar.dart`）：

- 左侧显示应用名 `JM`，整条区域可拖动；
- 双击标题栏切换最大化；右上角三个 Win11 风格按钮（最小化 / 最大化·还原 /
  关闭），图标用 `CustomPaint` 按 Win11 的线条规格自绘（不依赖 prism 的
  Canvas 扩展），关闭按钮 hover 变红，按钮命中区是整条标题栏高度；
- 窗口边缘 8px 为八个方向的缩放手柄；最大化时按**工作区**贴边，不遮任务栏；
- Dart 侧通过 `flutterjm/window` 通道和原生通信，`WindowPlatform` 封装调用，
  原生还主动推送 `maximizedChanged`（双击 / Win+↑ / 贴靠都会同步图标）。
  其它平台（Android / macOS / Linux）没有这个通道，标题栏不显示、系统
  标题栏保持不变；
- `JmViewScope.windowControls` 传入窗口按钮区宽度（138dp），prism 的 sheet /
  sidebar 据此避让。

三个踩过的坑，改这里之前先看：

1. **拖动必须走 Dart → `startDrag`**，不能只靠 C++ 的 `WM_NCHITTEST`。
   Flutter 的视图窗口铺满整个客户区，鼠标事件被这个子窗口吃掉，父窗口的
   `WM_NCHITTEST`（返回 `HTCAPTION`）根本收不到，结果就是"窗口拖不动"。
   所以标题栏用 `GestureDetector(onPanStart: WindowPlatform.startDrag)`，
   C++ 侧再 `PostMessage(WM_NCLBUTTONDOWN, HTCAPTION)` 进入系统 move 循环
   （贴靠、拖到顶部最大化等系统行为都还在）。用 `onPanStart` 而不是
   `onTapDown`，双击最大化才不会被 move 循环吞掉。
2. **标题栏按钮不要用 prism 的 `Tooltip`**。它内部是 `RawTooltip` + 长按
   识别器，会把按钮的点击手势从竞技场里抢走——实测 `onTap` 完全不触发，
   点最大化/关闭毫无反应。说明文案交给 `Semantics` 就够。
3. **不要做"失焦变暗"**。标题栏下面没有任何东西被绘制（Flutter 的根不画
   背景），半透明叠加会直接透出引擎清屏的黑色，看起来就是"标题栏变黑了"。
   Windows 原生也只是把文字变灰，不会压暗整条标题栏。

### 液态玻璃 shader 首次编译（进主界面卡 2 秒）

prism 是在**第一次绘制玻璃面板**时才加载并编译 `liquid_glass.frag` 的
（`liquid_glass.dart` 的 `_GlassProgram.request`）。桌面端这一次 D3D 编译实测
要 2~3 秒，且发生在 UI 线程上——起始页没有任何玻璃，所以第一次撞上它正好是
「选完线路进主界面」那一帧，表现就是点完线路卡一下。

`lib/ui/glass_prewarm.dart` 在应用启动时就画一个 1×1 的透明玻璃面板，把这次
编译提前到冷启动（窗口在首帧完成后才显示，所以用户看到的是"启动稍慢"，而不是
"界面卡住"）；编译完成后约 3 秒撤掉这个面板，之后每帧零成本。只在 Windows 上
启用，避免改变 Android 的冷启动时序。

排查手法：`SchedulerBinding.instance.addTimingsCallback` 按秒统计
`totalSpan / buildDuration / rasterDuration`，写成表格。判读要点：

- `totalSpan` 很大但 `build` 和 `raster` 都很小 → UI 线程在帧与帧之间被同步
  阻塞（或平台线程被占住），不是"画得慢"；
- `raster` 很大 → 真正的光栅化 / shader 编译成本。

### 全应用动效（桌面层）

除了标题栏，页面内容在 Windows 上也换了一套更"桌面"的动效，全部收敛在
`lib/ui/motion.dart` + `lib/ui/page_route.dart`，开关是
`defaultTargetPlatform == TargetPlatform.windows`（widget 测试默认平台是
android，所以既有用例不受影响；Android 构建里这些分支恒不生效）。

| 位置 | 手机端（原样） | Windows |
|---|---|---|
| 页面转场 | prism `CardPageRoute`：从卡片矩形放大到全屏，约 400ms | `JmPageRoute`：淡入 + 12dp 上移，220ms 进入 / 170ms 返回 |
| 页签切换 | `IndexedStack` 瞬切（靠 dock 的弹性反馈） | 叠一层 0.35 → 1 的 170ms 淡入 |
| 列表入场 | 无 | 淡入 + 6% 上移，260ms；按 index 每项错峰 24ms（最多 8 项），只对首屏前 12 项播 |
| 封面 hover | 无（触摸没有 hover） | 鼠标悬停放大到 1.04，180ms，放大被卡片圆角裁剪吸收 |

几点取舍：

- **页面转场不换路由语义**：`JmPageRoute` 继承 `CardPageRoute`，只覆盖
  `buildTransitions` 和两个时长 getter，`offstage` 处理、`KeyboardInsetHold`、
  预测式返回全部沿用，所以是"换视觉"不是"换导航"。
- **时长 getter 里拿不到 context**，用全局 `defaultTargetPlatform` +
  `platformDispatcher.accessibilityFeatures.disableAnimations` 判断，
  并在 `buildTransitions` 里用 context 复核一次，避免"时长按桌面算、
  过渡按手机画"。
- **列表入场只播首屏**：滚动时新建的项不播，否则每划一屏都在闪。
- **减少动画**：`MediaQuery.disableAnimations` 为 true 时，入场直接跳到终态、
  转场退回 prism 原实现、hover 缩放不启用。

### 标题栏动效（对齐 Win11）

桌面端不套手机那套弹簧 / 液态玻璃，标题栏按 Windows 的观感单独做了一套：

| 交互 | 表现 | 时长 / 曲线 |
|---|---|---|
| 按钮 hover | 底色淡入（关闭键整块变红） | 120ms `easeOut` |
| 按钮按下 | 底色再深一档，松开回到 hover 色 | 120ms `easeOut` |
| 最大化 ↔ 还原 | 图标交叉淡入，不硬切 | 120ms `easeOut`/`easeIn` |
| 应用启动 | 整条标题栏淡入 | 180ms |
| 窗口失焦 | 整条标题栏降到 55% 不透明度（同 Windows 非激活窗口） | 200ms `easeOut` |
| 悬停按钮 | prism `Tooltip` 显示「最小化 / 最大化 / 关闭」 | prism 默认 |

失焦检测走 `AppLifecycleListener`：桌面端 Flutter 在窗口失去 / 获得焦点时
报告 `inactive` / `resumed`，正好对应 Windows 标题栏的两种画法。

系统开启「减少动画」（Windows 设置 → 辅助功能 → 视觉效果 → 动画效果关闭，
Flutter 侧体现为 `MediaQuery.disableAnimations`）时，上面所有时长归零、
直接跳到终态，不做无意义的过渡。

卡片、列表行、左侧 dock 的 hover / 按压动效由 prism_ui 自己负责（卡片
hover 底色、dock 的磁吸弹性），Windows 上沿用同一套，没有另写一份。

### MSVC 中文注释坑（C4819）

`windows/CMakeLists.txt` 给 runner 目标加了 `/utf-8`：MSVC 默认按系统代码页
（简中是 936/GBK）读源码，UTF-8 的中文注释会报 C4819，而模板自带的 `/WX`
又把警告升为错误，导致编译失败。加 `/utf-8` 后中文注释可保留、且不影响
Windows SDK 头文件编译。

## 5. 验证方式

```powershell
flutter analyze
flutter test                      # test/platform_storage_test.dart、test/http_proxy_test.dart 覆盖桌面分支
flutter build windows --release   # 需要 VS 2022「使用 C++ 的桌面开发」
```

`test/` 里有三个用例（`dump_compare_test`、`find_num_test`、
`verify_unscramble_test`）会真的去请求线上站点，断网 / 代理不通时失败，
与平台无关。
