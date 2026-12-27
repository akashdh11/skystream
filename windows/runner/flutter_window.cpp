#include "flutter_window.h"

#include <optional>

#include "flutter/generated_plugin_registrant.h"

#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>
#include <windows.h>

#include <cstdint>

#include "sign_in.h"

namespace {

// Marks a window as this app's, so that a second launch finds the first one's:
// the window class is the one every Flutter app has. A preview build has a mark
// of its own, since it runs beside the released app.
#ifdef SKYSTREAM_PREVIEW
constexpr const wchar_t kAppWindowMark[] = L"SkyStream.Preview.Window";
#else
constexpr const wchar_t kAppWindowMark[] = L"SkyStream.Window";
#endif

// Lets the process of |window| take the foreground, when the window is this
// app's and another process's. Stops the search (FALSE) once it has.
BOOL CALLBACK PassForegroundTo(HWND window, LPARAM passed) {
  DWORD process = 0;
  ::GetWindowThreadProcessId(window, &process);
  if (process == 0 || process == ::GetCurrentProcessId() ||
      ::GetProp(window, kAppWindowMark) == nullptr) {
    return TRUE;
  }
  *reinterpret_cast<bool*>(passed) =
      ::AllowSetForegroundWindow(process) != FALSE;
  return FALSE;
}

}  // namespace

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
  // What the player sizes its read-ahead from (lib/core/providers/device_memory.dart).
  // The engine's messenger keeps the handler after this channel object goes.
  flutter::MethodChannel<> memory_channel(
      flutter_controller_->engine()->messenger(),
      "dev.akash.skystream/device_memory",
      &flutter::StandardMethodCodec::GetInstance());
  memory_channel.SetMethodCallHandler(
      [](const flutter::MethodCall<>& call,
         std::unique_ptr<flutter::MethodResult<>> result) {
        if (call.method_name() != "read") {
          result->NotImplemented();
          return;
        }
        MEMORYSTATUSEX status{};
        status.dwLength = sizeof(status);
        if (!GlobalMemoryStatusEx(&status)) {
          result->Error("unavailable", "GlobalMemoryStatusEx failed");
          return;
        }
        const uint64_t mb = 1024 * 1024;
        flutter::EncodableMap reading{
            {flutter::EncodableValue("totalMb"),
             flutter::EncodableValue(
                 static_cast<int64_t>(status.ullTotalPhys / mb))},
            {flutter::EncodableValue("freeMb"),
             flutter::EncodableValue(
                 static_cast<int64_t>(status.ullAvailPhys / mb))},
            {flutter::EncodableValue("lowRam"), flutter::EncodableValue(false)},
        };
        result->Success(flutter::EncodableValue(reading));
      });
  // What a second launch does for the first (lib/app/desktop/foreground.dart).
  // Windows gives the foreground to a process the person has just started, and
  // that process may pass it on:
  // https://devblogs.microsoft.com/oldnewthing/20090220-00/?p=19083
  ::SetProp(GetHandle(), kAppWindowMark, reinterpret_cast<HANDLE>(1));
  flutter::MethodChannel<> foreground_channel(
      flutter_controller_->engine()->messenger(), "skystream/foreground",
      &flutter::StandardMethodCodec::GetInstance());
  foreground_channel.SetMethodCallHandler(
      [](const flutter::MethodCall<>& call,
         std::unique_ptr<flutter::MethodResult<>> result) {
        if (call.method_name() != "passOn") {
          result->NotImplemented();
          return;
        }
        bool passed = false;
        ::EnumWindows(PassForegroundTo, reinterpret_cast<LPARAM>(&passed));
        result->Success(flutter::EncodableValue(passed));
      });
  // Whether the Wi-Fi first wants a sign-in (lib/common/net/sign_in_probe.dart).
  flutter::MethodChannel<> sign_in_channel(
      flutter_controller_->engine()->messenger(), "skystream/sign_in",
      &flutter::StandardMethodCodec::GetInstance());
  sign_in_channel.SetMethodCallHandler(
      [](const flutter::MethodCall<>& call,
         std::unique_ptr<flutter::MethodResult<>> result) {
        if (call.method_name() != "isWanted") {
          result->NotImplemented();
          return;
        }
        result->Success(flutter::EncodableValue(IsSignInWanted()));
      });
  // Dart asks it early in the start whether this process comes in place of
  // another one (lib/app/desktop/graphics_loss.dart).
  graphics_loss_ = std::make_unique<GraphicsLoss>(GetHandle(),
                                                  flutter_controller_->engine());
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    // Show is handled by Dart's window_manager to prevent flashing/ghosting on startup.
    // this->Show();
    if (graphics_loss_) {
      graphics_loss_->Begin();
    }
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OnDestroy() {
  graphics_loss_ = nullptr;
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  if (graphics_loss_) {
    graphics_loss_->SeeMessage(message, wparam);
  }

  // Give Flutter, including plugin, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case WM_DESTROY:
      ::RemoveProp(hwnd, kAppWindowMark);
      break;
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
