#include "flutter_window.h"

#include <optional>
#include <flutter/standard_method_codec.h>

#include "flutter/generated_plugin_registrant.h"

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
  caption_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      flutter_controller_->engine()->messenger(), "finora/windows_caption",
      &flutter::StandardMethodCodec::GetInstance());
  caption_->SetMethodCallHandler([this](const auto& call, auto result) {
    const HWND window = GetHandle();
    const auto& method = call.method_name();
    if (method == "isMaximized") {
      result->Success(flutter::EncodableValue(IsZoomed(window) != FALSE));
      return;
    }
#ifdef _DEBUG
    if (method == "isMinimized") {
      result->Success(flutter::EncodableValue(IsIconic(window) != FALSE));
      return;
    }
    if (method == "hasExtendedClient") {
      RECT outer{};
      GetWindowRect(window, &outer);
      POINT client_top{};
      ClientToScreen(window, &client_top);
      result->Success(flutter::EncodableValue(client_top.y == outer.top));
      return;
    }
    if (method == "resizeForCapture") {
      const auto* size = std::get_if<flutter::EncodableList>(call.arguments());
      if (!size || size->size() != 2) {
        result->Error("bad_size", "Pass the window width and height.");
        return;
      }
      const auto* width = std::get_if<int32_t>(&(*size)[0]);
      const auto* height = std::get_if<int32_t>(&(*size)[1]);
      if (!width || !height || *width < 500 || *height < 500) {
        result->Error("bad_size", "The window must be at least 500 by 500.");
        return;
      }
      if (IsIconic(window) || IsZoomed(window)) ShowWindow(window, SW_RESTORE);
      const UINT dpi = GetDpiForWindow(window);
      SetWindowPos(window, nullptr, 0, 0, MulDiv(*width, dpi, 96),
                   MulDiv(*height, dpi, 96),
                   SWP_NOMOVE | SWP_NOZORDER | SWP_NOACTIVATE);
      result->Success();
      return;
    }
#endif
    if (method == "minimize") {
      PostMessage(window, WM_SYSCOMMAND, SC_MINIMIZE, 0);
    } else if (method == "toggleMaximize") {
      PostMessage(window, WM_SYSCOMMAND, IsZoomed(window) ? SC_RESTORE : SC_MAXIMIZE, 0);
    } else if (method == "close") {
      PostMessage(window, WM_CLOSE, 0, 0);
    } else {
      result->NotImplemented();
      return;
    }
    result->Success();
  });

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
  caption_.reset();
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
      if (flutter_controller_) flutter_controller_->engine()->ReloadSystemFonts();
      break;
    case WM_SIZE:
      if (caption_ && wparam != SIZE_MINIMIZED) {
        caption_->InvokeMethod(
            "maximized", std::make_unique<flutter::EncodableValue>(
                             wparam == SIZE_MAXIMIZED));
      }
      break;
    case WM_NCMOUSEMOVE:
    case WM_NCMOUSELEAVE: {
      const bool hovering = message == WM_NCMOUSEMOVE && wparam == HTMAXBUTTON;
      if (caption_ && hovering != maximize_hovered_) {
        maximize_hovered_ = hovering;
        caption_->InvokeMethod("maximizeHovered",
                               std::make_unique<flutter::EncodableValue>(hovering));
        if (hovering) {
          TRACKMOUSEEVENT tracking{};
          tracking.cbSize = sizeof(tracking);
          tracking.dwFlags = TME_LEAVE | TME_NONCLIENT;
          tracking.hwndTrack = hwnd;
          TrackMouseEvent(&tracking);
        }
      }
      break;
    }
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
