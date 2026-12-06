#include "flutter_window.h"

#include <optional>

#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>

#include "flutter/generated_plugin_registrant.h"
#include "utils.h"  // Utf8FromUtf16

// 自绘标题栏与原生窗口之间的桥。Dart 侧调用 flutterjm/window：
//   minimize / maximize / restore / toggleMaximize / close / startDrag /
//   isMaximized
// 原生侧还会主动推送 'maximizedChanged' 通知，让 Dart 端图标在
// 最大化/还原（含双击标题栏、Win+↑、贴靠等）后保持同步。
class WindowChannel {
 public:
  WindowChannel(flutter::BinaryMessenger* messenger, FlutterWindow* window)
      : channel_(std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
            messenger, "flutterjm/window",
            &flutter::StandardMethodCodec::GetInstance())),
        window_(window) {
    channel_->SetMethodCallHandler(
        [this](const flutter::MethodCall<flutter::EncodableValue>& call,
               std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
          const auto& method = call.method_name();
          if (method == "minimize") {
            window_->Minimize();
            result->Success();
          } else if (method == "maximize") {
            window_->Maximize();
            NotifyMaximized(true);
            result->Success();
          } else if (method == "restore") {
            window_->Restore();
            NotifyMaximized(false);
            result->Success();
          } else if (method == "toggleMaximize") {
            const bool maximized = window_->ToggleMaximize();
            NotifyMaximized(maximized);
            result->Success(flutter::EncodableValue(maximized));
          } else if (method == "close") {
            window_->Close();
            result->Success();
          } else if (method == "startDrag") {
            window_->StartDragging();
            result->Success();
          } else if (method == "pickFolder") {
            const std::wstring picked = window_->PickFolder();
            if (picked.empty()) {
              // 用户取消：回 null，Dart 侧据此什么都不做。
              result->Success(flutter::EncodableValue());
            } else {
              result->Success(
                  flutter::EncodableValue(Utf8FromUtf16(picked.c_str())));
            }
          } else if (method == "openPath") {
            const auto* args =
                std::get_if<flutter::EncodableMap>(call.arguments());
            std::string path;
            if (args != nullptr) {
              const auto it = args->find(flutter::EncodableValue("path"));
              if (it != args->end()) {
                if (const auto* value =
                        std::get_if<std::string>(&it->second)) {
                  path = *value;
                }
              }
            }
            if (path.empty()) {
              result->Success(flutter::EncodableValue(false));
            } else {
              const std::wstring wide = Utf16FromUtf8(path);
              result->Success(
                  flutter::EncodableValue(Win32Window::OpenPath(wide)));
            }
          } else if (method == "isMaximized") {
            result->Success(flutter::EncodableValue(window_->IsWindowMaximized()));
          } else {
            result->NotImplemented();
          }
        });
  }

  // 最大化状态变化后通知 Dart，标题栏据此切换 最大化/还原 图标。
  void NotifyMaximized(bool maximized) {
    channel_->InvokeMethod("maximizedChanged",
                           std::make_unique<flutter::EncodableValue>(maximized));
  }

 private:
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
  FlutterWindow* window_;
};

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  // 注册自绘标题栏的窗口通道（必须在 engine 就绪后）。
  window_channel_ = std::make_unique<WindowChannel>(
      flutter_controller_->engine()->messenger(), this);

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OnDestroy() {
  // 通道持有 messenger 指针，必须先于 engine 释放。
  window_channel_.reset();
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
    case WM_SIZE:
      // 用户可通过双击标题栏 / Win+↑ / 贴靠改变最大化状态，不只走通道；
      // 这里统一把状态变化推给 Dart，标题栏图标才不会失步。
      if (window_channel_ &&
          (wparam == SIZE_MAXIMIZED || wparam == SIZE_RESTORED ||
           wparam == SIZE_MINIMIZED)) {
        // IsZoomed 是 Win32 API（GetWindowPlacement 的快捷判断）。
        window_channel_->NotifyMaximized(::IsZoomed(hwnd) != FALSE);
      }
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
