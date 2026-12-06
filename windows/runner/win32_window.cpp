#include "win32_window.h"

#include <dwmapi.h>
#include <flutter_windows.h>
#include <shellapi.h>  // ShellExecuteW（打开文件）
#include <shlobj.h>    // SHOpenFolderAndSelectItems（打开目录）
#include <shobjidl.h>  // IFileOpenDialog（选文件夹）
#include <windowsx.h>  // GET_X_LPARAM / GET_Y_LPARAM

#include "resource.h"

namespace {

// ── 沉浸式无边框窗口 ────────────────────────────────────────────────
// 原生标题栏被去掉（WM_NCCALCSIZE 返回 0），Flutter 内容铺满整个窗口；
// 顶部一条自绘标题栏由 Dart 侧画（window_title_bar.dart），通过
// flutterjm/window 通道把「最小化 / 最大化 / 还原 / 关闭 / 拖动」交给这里。
// 系统级的窗口行为仍然保留：拖拽移动、八个方向的缩放、双击标题栏最大化、
// 最大化时贴边不遮任务栏（工作区由 WM_GETMINMAXINFO 给出）。

/// 自绘标题栏的物理高度（逻辑 40dp × DPI），用于命中测试里判断哪些位置算
/// 「标题栏」（可拖动、双击最大化），哪些位置算客户区（交给 Flutter）。
int TitleBarHeightPx(HWND hwnd) {
  const UINT dpi = FlutterDesktopGetDpiForHWND(hwnd);
  const double scale = dpi > 0 ? dpi / 96.0 : 1.0;
  return static_cast<int>(40 * scale);
}

/// 判断窗口是否处于最大化状态。
bool IsWindowZoomed(HWND hwnd) {
  WINDOWPLACEMENT placement{};
  placement.length = sizeof(placement);
  return GetWindowPlacement(hwnd, &placement) &&
         placement.showCmd == SW_SHOWMAXIMIZED;
}

/// Window attribute that enables dark mode window decorations.
///
/// Redefined in case the developer's machine has a Windows SDK older than
/// version 10.0.22000.0.
/// See: https://docs.microsoft.com/windows/win32/api/dwmapi/ne-dwmapi-dwmwindowattribute
#ifndef DWMWA_USE_IMMERSIVE_DARK_MODE
#define DWMWA_USE_IMMERSIVE_DARK_MODE 20
#endif

// Windows 11 的圆角偏好：无边框窗口默认方角，必须显式请求 ROUND 才有圆角。
// 最大化时 DWM 会自动切成方角（系统行为，无需干预）。
#ifndef DWMWA_WINDOW_CORNER_PREFERENCE
#define DWMWA_WINDOW_CORNER_PREFERENCE 33
#endif
// DWMWCP_ROUND 是 dwmapi.h 里的枚举值（SDK 10.0.22000+ 都有），直接用。

constexpr const wchar_t kWindowClassName[] = L"FLUTTER_RUNNER_WIN32_WINDOW";

/// Registry key for app theme preference.
///
/// A value of 0 indicates apps should use dark mode. A non-zero or missing
/// value indicates apps should use light mode.
constexpr const wchar_t kGetPreferredBrightnessRegKey[] =
  L"Software\\Microsoft\\Windows\\CurrentVersion\\Themes\\Personalize";
constexpr const wchar_t kGetPreferredBrightnessRegValue[] = L"AppsUseLightTheme";

// The number of Win32Window objects that currently exist.
static int g_active_window_count = 0;

using EnableNonClientDpiScaling = BOOL __stdcall(HWND hwnd);

// Scale helper to convert logical scaler values to physical using passed in
// scale factor
int Scale(int source, double scale_factor) {
  return static_cast<int>(source * scale_factor);
}

// Dynamically loads the |EnableNonClientDpiScaling| from the User32 module.
// This API is only needed for PerMonitor V1 awareness mode.
void EnableFullDpiSupportIfAvailable(HWND hwnd) {
  HMODULE user32_module = LoadLibraryA("User32.dll");
  if (!user32_module) {
    return;
  }
  auto enable_non_client_dpi_scaling =
      reinterpret_cast<EnableNonClientDpiScaling*>(
          GetProcAddress(user32_module, "EnableNonClientDpiScaling"));
  if (enable_non_client_dpi_scaling != nullptr) {
    enable_non_client_dpi_scaling(hwnd);
  }
  FreeLibrary(user32_module);
}

}  // namespace

// Manages the Win32Window's window class registration.
class WindowClassRegistrar {
 public:
  ~WindowClassRegistrar() = default;

  // Returns the singleton registrar instance.
  static WindowClassRegistrar* GetInstance() {
    if (!instance_) {
      instance_ = new WindowClassRegistrar();
    }
    return instance_;
  }

  // Returns the name of the window class, registering the class if it hasn't
  // previously been registered.
  const wchar_t* GetWindowClass();

  // Unregisters the window class. Should only be called if there are no
  // instances of the window.
  void UnregisterWindowClass();

 private:
  WindowClassRegistrar() = default;

  static WindowClassRegistrar* instance_;

  bool class_registered_ = false;
};

WindowClassRegistrar* WindowClassRegistrar::instance_ = nullptr;

const wchar_t* WindowClassRegistrar::GetWindowClass() {
  if (!class_registered_) {
    WNDCLASS window_class{};
    window_class.hCursor = LoadCursor(nullptr, IDC_ARROW);
    window_class.lpszClassName = kWindowClassName;
    window_class.style = CS_HREDRAW | CS_VREDRAW;
    window_class.cbClsExtra = 0;
    window_class.cbWndExtra = 0;
    window_class.hInstance = GetModuleHandle(nullptr);
    window_class.hIcon =
        LoadIcon(window_class.hInstance, MAKEINTRESOURCE(IDI_APP_ICON));
    window_class.hbrBackground = 0;
    window_class.lpszMenuName = nullptr;
    window_class.lpfnWndProc = Win32Window::WndProc;
    RegisterClass(&window_class);
    class_registered_ = true;
  }
  return kWindowClassName;
}

void WindowClassRegistrar::UnregisterWindowClass() {
  UnregisterClass(kWindowClassName, nullptr);
  class_registered_ = false;
}

Win32Window::Win32Window() {
  ++g_active_window_count;
}

Win32Window::~Win32Window() {
  --g_active_window_count;
  Destroy();
}

bool Win32Window::Create(const std::wstring& title,
                         const Point& origin,
                         const Size& size) {
  Destroy();

  const wchar_t* window_class =
      WindowClassRegistrar::GetInstance()->GetWindowClass();

  const POINT target_point = {static_cast<LONG>(origin.x),
                              static_cast<LONG>(origin.y)};
  HMONITOR monitor = MonitorFromPoint(target_point, MONITOR_DEFAULTTONEAREST);
  UINT dpi = FlutterDesktopGetDpiForMonitor(monitor);
  double scale_factor = dpi / 96.0;

  HWND window = CreateWindow(
      window_class, title.c_str(), WS_OVERLAPPEDWINDOW,
      Scale(origin.x, scale_factor), Scale(origin.y, scale_factor),
      Scale(size.width, scale_factor), Scale(size.height, scale_factor),
      nullptr, nullptr, GetModuleHandle(nullptr), this);

  if (!window) {
    return false;
  }

  UpdateTheme(window);

  return OnCreate();
}

bool Win32Window::Show() {
  return ShowWindow(window_handle_, SW_SHOWNORMAL);
}

// static
LRESULT CALLBACK Win32Window::WndProc(HWND const window,
                                      UINT const message,
                                      WPARAM const wparam,
                                      LPARAM const lparam) noexcept {
  if (message == WM_NCCREATE) {
    auto window_struct = reinterpret_cast<CREATESTRUCT*>(lparam);
    SetWindowLongPtr(window, GWLP_USERDATA,
                     reinterpret_cast<LONG_PTR>(window_struct->lpCreateParams));

    auto that = static_cast<Win32Window*>(window_struct->lpCreateParams);
    EnableFullDpiSupportIfAvailable(window);
    that->window_handle_ = window;
  } else if (Win32Window* that = GetThisFromHandle(window)) {
    return that->MessageHandler(window, message, wparam, lparam);
  }

  return DefWindowProc(window, message, wparam, lparam);
}

LRESULT
Win32Window::MessageHandler(HWND hwnd,
                            UINT const message,
                            WPARAM const wparam,
                            LPARAM const lparam) noexcept {
  switch (message) {
    case WM_DESTROY:
      window_handle_ = nullptr;
      Destroy();
      if (quit_on_close_) {
        PostQuitMessage(0);
      }
      return 0;

    case WM_NCCALCSIZE:
      // 沉浸式无边框：把整个窗口都作为 Flutter 的客户区，去掉系统标题栏。
      // 顶部那条标题栏由 Dart 侧自绘（window_title_bar.dart），窗口按钮通过
      // flutterjm/window 通道驱动。
      //
      // wParam == FALSE 也必须返回 0：窗口创建初期 Windows 会用 FALSE 调一次，
      // 若交给 DefWindowProc 会短暂保留系统标题栏，和自绘标题栏叠成两条，
      // 首帧后才消失（启动闪两个标题栏的根因）。
      return 0;

    case WM_GETMINMAXINFO: {
      // 桌面布局在 720dp 处从左下 dock 切成左侧竖胶囊，再窄就会把内容区
      // 挤成一条缝；给一个按 DPI 缩放的最小尺寸，别让窗口能被拖到不可用。
      auto* info = reinterpret_cast<MINMAXINFO*>(lparam);
      const UINT dpi = FlutterDesktopGetDpiForHWND(hwnd);
      const double scale = dpi > 0 ? dpi / 96.0 : 1.0;
      info->ptMinTrackSize.x = static_cast<LONG>(640 * scale);
      info->ptMinTrackSize.y = static_cast<LONG>(480 * scale);
      // 无边框窗口最大化时必须贴「工作区」，否则会盖住任务栏：DWM 对
      // WS_THICKFRAME 的无边框窗口仍会按整屏计算最大化尺寸。
      HMONITOR monitor = MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST);
      MONITORINFO monitor_info{};
      monitor_info.cbSize = sizeof(monitor_info);
      if (GetMonitorInfo(monitor, &monitor_info)) {
        info->ptMaxPosition.x = monitor_info.rcWork.left;
        info->ptMaxPosition.y = monitor_info.rcWork.top;
        info->ptMaxSize.x = monitor_info.rcWork.right - monitor_info.rcWork.left;
        info->ptMaxSize.y = monitor_info.rcWork.bottom - monitor_info.rcWork.top;
      }
      return 0;
    }

    case WM_NCHITTEST: {
      // 无边框窗口失去系统自带的拖拽/缩放命中，这里手动补回：
      // 顶部一条自绘标题栏区域 = 可拖动（HTCAPTION，支持双击最大化）；
      // 窗口边缘 = 八个方向的缩放手柄；其余 = 客户区交给 Flutter。
      POINT screen = {GET_X_LPARAM(lparam), GET_Y_LPARAM(lparam)};
      POINT local = screen;
      ScreenToClient(hwnd, &local);
      RECT client{};
      GetClientRect(hwnd, &client);
      const int title_h = TitleBarHeightPx(hwnd);
      const int border = 8;  // 物理像素的缩放手柄宽度

      const bool left = local.x < border;
      const bool right = local.x >= client.right - border;
      const bool top = local.y < border;
      const bool bottom = local.y >= client.bottom - border;
      // 四角优先于四边，保证斜向缩放。
      if (left && top) return HTTOPLEFT;
      if (right && top) return HTTOPRIGHT;
      if (left && bottom) return HTBOTTOMLEFT;
      if (right && bottom) return HTBOTTOMRIGHT;
      if (left) return HTLEFT;
      if (right) return HTRIGHT;
      if (bottom) return HTBOTTOM;
      // 顶部标题栏：仅在非边缘的横向区间可拖动，避免和右上缩放手柄冲突。
      if (top) return HTTOP;
      if (local.y < title_h) return HTCAPTION;
      return HTCLIENT;
    }

    case WM_DPICHANGED: {
      auto newRectSize = reinterpret_cast<RECT*>(lparam);
      LONG newWidth = newRectSize->right - newRectSize->left;
      LONG newHeight = newRectSize->bottom - newRectSize->top;

      SetWindowPos(hwnd, nullptr, newRectSize->left, newRectSize->top, newWidth,
                   newHeight, SWP_NOZORDER | SWP_NOACTIVATE);

      return 0;
    }
    case WM_SIZE: {
      RECT rect = GetClientArea();
      if (child_content_ != nullptr) {
        // Size and position the child window.
        MoveWindow(child_content_, rect.left, rect.top, rect.right - rect.left,
                   rect.bottom - rect.top, TRUE);
      }
      return 0;
    }

    case WM_ACTIVATE:
      if (child_content_ != nullptr) {
        SetFocus(child_content_);
      }
      return 0;

    case WM_DWMCOLORIZATIONCOLORCHANGED:
      UpdateTheme(hwnd);
      return 0;
  }

  return DefWindowProc(window_handle_, message, wparam, lparam);
}

void Win32Window::Destroy() {
  OnDestroy();

  if (window_handle_) {
    DestroyWindow(window_handle_);
    window_handle_ = nullptr;
  }
  if (g_active_window_count == 0) {
    WindowClassRegistrar::GetInstance()->UnregisterWindowClass();
  }
}

Win32Window* Win32Window::GetThisFromHandle(HWND const window) noexcept {
  return reinterpret_cast<Win32Window*>(
      GetWindowLongPtr(window, GWLP_USERDATA));
}

void Win32Window::SetChildContent(HWND content) {
  child_content_ = content;
  SetParent(content, window_handle_);
  RECT frame = GetClientArea();

  MoveWindow(content, frame.left, frame.top, frame.right - frame.left,
             frame.bottom - frame.top, true);

  SetFocus(child_content_);
}

RECT Win32Window::GetClientArea() {
  RECT frame;
  GetClientRect(window_handle_, &frame);
  return frame;
}

HWND Win32Window::GetHandle() {
  return window_handle_;
}

// ── 自绘标题栏的窗口操作 ──────────────────────────────────────────────
void Win32Window::Minimize() {
  if (window_handle_) {
    ShowWindow(window_handle_, SW_MINIMIZE);
  }
}

bool Win32Window::IsWindowMaximized() const {
  return window_handle_ && IsWindowZoomed(window_handle_);
}

void Win32Window::Maximize() {
  if (window_handle_) {
    ShowWindow(window_handle_, SW_MAXIMIZE);
  }
}

void Win32Window::Restore() {
  if (window_handle_) {
    ShowWindow(window_handle_, SW_RESTORE);
  }
}

bool Win32Window::ToggleMaximize() {
  if (!window_handle_) return false;
  if (IsWindowMaximized()) {
    Restore();
    return false;
  }
  Maximize();
  return true;
}

void Win32Window::Close() {
  if (window_handle_) {
    // 走 PostMessage 而不是 DestroyWindow，让 WM_CLOSE → WM_DESTROY 正常流转，
    // quit_on_close_ 才能生效（和点系统关闭按钮完全同一条路径）。
    PostMessage(window_handle_, WM_CLOSE, 0, 0);
  }
}

void Win32Window::StartDragging() {
  if (!window_handle_) return;
  // 模拟在标题栏按下左键，让系统进入内置的 move/size 循环（支持贴靠、
  // 拖动到顶部最大化等 Windows 原生行为），松开后自然结束。
  ReleaseCapture();
  PostMessage(window_handle_, WM_NCLBUTTONDOWN, HTCAPTION, 0);
}

bool Win32Window::OpenPath(const std::wstring& path) {
  if (path.empty()) return false;

  // 目录用 SHOpenFolderAndSelectItems（返回 HRESULT，专为"在资源管理器里打开
  // 文件夹"设计）；文件才退回 ShellExecute 走文件关联。
  //
  // 为什么不用 ShellExecute 开目录：它在这种情况下会返回
  // SE_ERR_ACCESSDENIED(5)——目录明明已经打开了，返回值却是失败，调用方就会
  // 误报"打不开下载目录"。
  const DWORD attributes = ::GetFileAttributesW(path.c_str());
  if (attributes != INVALID_FILE_ATTRIBUTES &&
      (attributes & FILE_ATTRIBUTE_DIRECTORY) != 0) {
    PIDLIST_ABSOLUTE item = ::ILCreateFromPathW(path.c_str());
    if (item == nullptr) return false;
    const HRESULT hr = ::SHOpenFolderAndSelectItems(item, 0, nullptr, 0);
    ::ILFree(item);
    return SUCCEEDED(hr);
  }

  const HINSTANCE result = ShellExecuteW(nullptr, L"open", path.c_str(),
                                         nullptr, nullptr, SW_SHOWNORMAL);
  return reinterpret_cast<INT_PTR>(result) > 32;
}

std::wstring Win32Window::PickFolder() {
  std::wstring result;
  if (!window_handle_) return result;

  IFileOpenDialog* dialog = nullptr;
  HRESULT hr = CoCreateInstance(CLSID_FileOpenDialog, nullptr,
                                CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&dialog));
  if (FAILED(hr) || dialog == nullptr) {
    return result;
  }

  DWORD options = 0;
  if (SUCCEEDED(dialog->GetOptions(&options))) {
    // 只选文件夹、必须是真实文件系统路径、必须已存在。
    dialog->SetOptions(options | FOS_PICKFOLDERS | FOS_FORCEFILESYSTEM |
                       FOS_PATHMUSTEXIST);
  }
  dialog->SetTitle(L"选择下载目录");

  if (SUCCEEDED(dialog->Show(window_handle_))) {
    IShellItem* item = nullptr;
    if (SUCCEEDED(dialog->GetResult(&item)) && item != nullptr) {
      PWSTR path = nullptr;
      if (SUCCEEDED(item->GetDisplayName(SIGDN_FILESYSPATH, &path)) &&
          path != nullptr) {
        result = path;
        CoTaskMemFree(path);
      }
      item->Release();
    }
  }
  dialog->Release();
  return result;
}

void Win32Window::SetQuitOnClose(bool quit_on_close) {
  quit_on_close_ = quit_on_close;
}

bool Win32Window::OnCreate() {
  // No-op; provided for subclasses.
  return true;
}

void Win32Window::OnDestroy() {
  // No-op; provided for subclasses.
}

void Win32Window::UpdateTheme(HWND const window) {
  DWORD light_mode;
  DWORD light_mode_size = sizeof(light_mode);
  LSTATUS result = RegGetValue(HKEY_CURRENT_USER, kGetPreferredBrightnessRegKey,
                               kGetPreferredBrightnessRegValue,
                               RRF_RT_REG_DWORD, nullptr, &light_mode,
                               &light_mode_size);

  if (result == ERROR_SUCCESS) {
    BOOL enable_dark_mode = light_mode == 0;
    DwmSetWindowAttribute(window, DWMWA_USE_IMMERSIVE_DARK_MODE,
                          &enable_dark_mode, sizeof(enable_dark_mode));
  }

  // 无边框窗口要显式请求圆角，否则 Win11 上也是方角。
  // 旧版 Windows 10 不认识这个 attribute，DwmSetWindowAttribute 会失败，
  // 忽略即可（Win10 本来也没有窗口圆角）。
  const DWM_WINDOW_CORNER_PREFERENCE corner = DWMWCP_ROUND;
  DwmSetWindowAttribute(window, DWMWA_WINDOW_CORNER_PREFERENCE, &corner,
                        sizeof(corner));
}
