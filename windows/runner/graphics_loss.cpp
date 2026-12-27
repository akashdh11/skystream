#include "graphics_loss.h"

#include <d3d11_4.h>
#include <dxgi.h>
#include <flutter/method_result_functions.h>
#include <flutter/standard_method_codec.h>
#include <psapi.h>
#include <wrl/client.h>
#include <wrl/wrappers/corewrappers.h>

#include <algorithm>
#include <atomic>
#include <cstdint>
#include <cstdio>
#include <cwchar>
#include <string>
#include <utility>
#include <variant>
#include <vector>

namespace {

using Microsoft::WRL::ComPtr;
using Microsoft::WRL::Wrappers::Event;

// Tells the new process that it comes in place of one that lost its device. It
// says nothing else: every program can read another one's command line.
constexpr const wchar_t kStartedAgainArgument[] = L"--after-graphics-loss";

// How long Dart may take. It answers after 1.7 seconds at the latest.
constexpr DWORD kAnswerLimitMs = 2000;

// The app starts itself again once in this time, and then stays as it is.
// Dart has the same rule, and says so in the log.
constexpr ULONGLONG kAgainWithinMs = 10 * 60 * 1000;

// The longest the watch waits at a time, and how much longer than it was to
// a wait takes in which the computer slept.
constexpr DWORD kWaitMs = 3 * 1000;
constexpr ULONGLONG kSleptMs = 1000;

// After a reason to look at the device it is looked at again, in case the driver
// was still starting: so long after the first look each time.
constexpr DWORD kLookAgainMs[] = {2 * 1000, 10 * 1000};

// How long the graphics card may take to come back.
constexpr DWORD kCardLimitMs = 10 * 1000;

// How long this process may take to end once the new one runs. That one waits
// ten seconds for it (kPredecessorLimit in lib/app/desktop/single_instance.dart).
constexpr DWORD kEndLimitMs = 5 * 1000;

// What Dart said. kNone also when it couldn't be asked.
enum class Answer { kNone, kStart, kStay };

// A loss that is only pretended, to try all this without one. Only a debug or a
// preview build knows it, by the environment variable SKYSTREAM_LOSE_GRAPHICS:
//
//   30       the device is "lost" 30 seconds after the watch began
//   30 hang  so that the window's thread hangs as well, and Dart can't answer
//   0        nothing is lost
//
// Each also prints to stderr what the watching device costs in memory. The new
// process inherits the variable, so it loses its device too, and stays.
struct Trial {
  bool is_on = false;
  bool hangs = false;
  DWORD lose_after_ms = INFINITE;
};

Trial ReadTrial() {
  Trial trial;
#if defined(SKYSTREAM_PREVIEW) || defined(_DEBUG)
  wchar_t text[32] = {};
  const DWORD length = ::GetEnvironmentVariableW(L"SKYSTREAM_LOSE_GRAPHICS",
                                                 text, ARRAYSIZE(text));
  if (length > 0 && length < ARRAYSIZE(text)) {
    trial.is_on = true;
    trial.hangs = std::wcsstr(text, L"hang") != nullptr;
    const unsigned long seconds = std::wcstoul(text, nullptr, 10);
    if (seconds > 0) {
      trial.lose_after_ms = seconds * 1000;
    }
  }
#endif
  return trial;
}

void Print(const char* line) {
  std::fprintf(stderr, "Graphics: %s\n", line);
  std::fflush(stderr);
}

void PrintMemory(const char* when) {
  PROCESS_MEMORY_COUNTERS_EX memory{};
  memory.cb = sizeof(memory);
  if (!::GetProcessMemoryInfo(
          ::GetCurrentProcess(),
          reinterpret_cast<PROCESS_MEMORY_COUNTERS*>(&memory),
          sizeof(memory))) {
    return;
  }
  std::fprintf(stderr, "Graphics: %s: working set %llu KB, private %llu KB\n",
               when,
               static_cast<unsigned long long>(memory.WorkingSetSize / 1024),
               static_cast<unsigned long long>(memory.PrivateUsage / 1024));
  std::fflush(stderr);
}

bool WasStartedAgain() {
  return std::wcsstr(::GetCommandLineW(), kStartedAgainArgument) != nullptr;
}

// The message by which the watching thread has the window's thread ask Dart.
UINT LostMessage() {
  static const UINT message =
      ::RegisterWindowMessageW(L"SkyStream.GraphicsLost");
  return message;
}

}  // namespace

struct GraphicsLoss::State {
  HWND window = nullptr;

  // Set for good once the window closes or Windows shuts down.
  Event closing{::CreateEventW(nullptr, TRUE, FALSE, nullptr)};

  // The rest wake the watching thread once each: Windows has removed the
  // device, it may have, and Dart has answered.
  Event removed{::CreateEventW(nullptr, FALSE, FALSE, nullptr)};
  Event look{::CreateEventW(nullptr, FALSE, FALSE, nullptr)};
  Event answered{::CreateEventW(nullptr, FALSE, FALSE, nullptr)};

  std::atomic<Answer> answer{Answer::kNone};
  std::atomic<bool> is_lost{false};

  // The time a computer sleeps counts too.
  const ULONGLONG started_at = ::GetTickCount64();
  const bool was_started_again = WasStartedAgain();
  const Trial trial = ReadTrial();

  ULONGLONG Age() const { return ::GetTickCount64() - started_at; }

  // Whether the app closes within |limit_ms|.
  bool ClosesWithin(DWORD limit_ms) const {
    return ::WaitForSingleObject(closing.Get(), limit_ms) != WAIT_TIMEOUT;
  }
};

namespace {

// A device on |adapter| that draws nothing, or null when none can be made.
ComPtr<ID3D11Device> MakeDevice(IDXGIAdapter* adapter) {
  ComPtr<ID3D11Device> device;
  const HRESULT made = ::D3D11CreateDevice(
      adapter, D3D_DRIVER_TYPE_UNKNOWN, nullptr,
      // The driver needs no threads for it.
      D3D11_CREATE_DEVICE_PREVENT_INTERNAL_THREADING_OPTIMIZATIONS, nullptr, 0,
      D3D11_SDK_VERSION, device.GetAddressOf(), nullptr, nullptr);
  if (FAILED(made)) {
    return nullptr;
  }
  return device;
}

// MakeDevice, for a trial with what it costs.
ComPtr<ID3D11Device> MakeWatchingDevice(const GraphicsLoss::State& state,
                                        IDXGIAdapter* adapter) {
  if (!state.trial.is_on) {
    return MakeDevice(adapter);
  }
  // The start takes memory and gives it back for a while.
  if (state.ClosesWithin(15 * 1000)) {
    return nullptr;
  }
  PrintMemory("before the watching device");
  ComPtr<ID3D11Device> device = MakeDevice(adapter);
  if (state.ClosesWithin(2 * 1000)) {
    return nullptr;
  }
  PrintMemory("with the watching device");
  return device;
}

// Gives |device| a little to do. One that rests doesn't notice that its card has
// gone: in a virtual machine that had been suspended nothing was heard of it for
// a minute and more, while Flutter's window was black.
void GiveWork(ID3D11Device* device) {
  D3D11_BUFFER_DESC few_bytes{};
  few_bytes.ByteWidth = 16;
  few_bytes.BindFlags = D3D11_BIND_VERTEX_BUFFER;
  ComPtr<ID3D11Buffer> from;
  ComPtr<ID3D11Buffer> to;
  if (FAILED(device->CreateBuffer(&few_bytes, nullptr, from.GetAddressOf())) ||
      FAILED(device->CreateBuffer(&few_bytes, nullptr, to.GetAddressOf()))) {
    return;
  }
  ComPtr<ID3D11DeviceContext> context;
  device->GetImmediateContext(context.GetAddressOf());
  context->CopyResource(to.Get(), from.Get());
  context->Flush();
}

// The time of day. Nobody tells the apps in a virtual machine that it was
// suspended, but this has gone on meanwhile.
ULONGLONG TimeOfDayMs() {
  FILETIME now{};
  ::GetSystemTimeAsFileTime(&now);
  return (static_cast<ULONGLONG>(now.dwHighDateTime) << 32 |
          now.dwLowDateTime) /
         10000;
}

// Sleeps until |device| is lost. False when the app closes first.
bool WaitForLoss(const GraphicsLoss::State& state,
                 const ComPtr<ID3D11Device>& device) {
  // A Windows that is too old for this doesn't tell. Then the looks have to do.
  ComPtr<ID3D11Device4> telling;
  DWORD registration = 0;
  const bool is_told =
      SUCCEEDED(device.As(&telling)) &&
      SUCCEEDED(telling->RegisterDeviceRemovedEvent(state.removed.Get(),
                                                    &registration));

  const HANDLE events[] = {state.closing.Get(), state.removed.Get(),
                           state.look.Get()};
  const ULONGLONG began = ::GetTickCount64();
  const auto until = [](ULONGLONG from, DWORD after_ms) {
    const ULONGLONG passed = ::GetTickCount64() - from;
    return passed < after_ms ? static_cast<DWORD>(after_ms - passed) : 0;
  };
  ULONGLONG looked = 0;
  size_t looks = ARRAYSIZE(kLookAgainMs);
  bool is_lost = false;
  while (true) {
    if (FAILED(device->GetDeviceRemovedReason())) {
      is_lost = true;
      break;
    }
    const DWORD lose_after = state.trial.lose_after_ms;
    DWORD wait = kWaitMs;
    if (looks < ARRAYSIZE(kLookAgainMs)) {
      wait = std::min(wait, until(looked, kLookAgainMs[looks]));
    }
    if (lose_after != INFINITE) {
      wait = std::min(wait, until(began, lose_after));
    }
    const ULONGLONG before = TimeOfDayMs();
    const DWORD woken =
        ::WaitForMultipleObjects(ARRAYSIZE(events), events, FALSE, wait);
    const bool has_slept = TimeOfDayMs() > before + wait + kSleptMs;
    if (woken == WAIT_OBJECT_0 || woken == WAIT_FAILED) {
      break;
    }
    if (lose_after != INFINITE && until(began, lose_after) == 0) {
      Print("the loss is pretended");
      is_lost = true;
      break;
    }
    if (woken == WAIT_OBJECT_0 + 2 || has_slept) {
      looked = ::GetTickCount64();
      looks = 0;
      GiveWork(device.Get());
    } else if (looks < ARRAYSIZE(kLookAgainMs) &&
               until(looked, kLookAgainMs[looks]) == 0) {
      looks++;
      GiveWork(device.Get());
    }
  }
  if (is_told) {
    telling->UnregisterDeviceRemoved(registration);
  }
  return is_lost;
}

// Whether the |card| that was lost makes a device again. The first factory made
// after the loss sees what there is now; an older one doesn't.
bool IsBack(const DXGI_ADAPTER_DESC& card) {
  ComPtr<IDXGIFactory1> factory;
  if (FAILED(::CreateDXGIFactory1(IID_PPV_ARGS(&factory)))) {
    return false;
  }
  ComPtr<IDXGIAdapter> adapter;
  for (UINT i = 0;
       SUCCEEDED(factory->EnumAdapters(i, adapter.ReleaseAndGetAddressOf()));
       i++) {
    DXGI_ADAPTER_DESC found{};
    if (SUCCEEDED(adapter->GetDesc(&found)) &&
        found.VendorId == card.VendorId && found.DeviceId == card.DeviceId) {
      return MakeDevice(adapter.Get()) != nullptr;
    }
  }
  return false;
}

// Runs this program once more. The rest it needs lies in the file that Dart
// wrote.
bool StartAgain() {
  std::vector<wchar_t> buffer(32768);
  const DWORD length = ::GetModuleFileNameW(
      nullptr, buffer.data(), static_cast<DWORD>(buffer.size()));
  if (length == 0 || length >= buffer.size()) {
    return false;
  }
  const std::wstring program(buffer.data(), length);
  std::wstring command_line =
      L"\"" + program + L"\" " + kStartedAgainArgument;
  STARTUPINFOW startup{};
  startup.cb = sizeof(startup);
  PROCESS_INFORMATION started{};
  if (!::CreateProcessW(program.c_str(), command_line.data(), nullptr, nullptr,
                        FALSE, 0, nullptr, nullptr, &startup, &started)) {
    return false;
  }
  // Its window comes to the front if this one is there. Windows says no else.
  ::AllowSetForegroundWindow(started.dwProcessId);
  ::CloseHandle(started.hThread);
  ::CloseHandle(started.hProcess);
  return true;
}

// The watching thread, from the first picture to the end.
void Watch(std::shared_ptr<GraphicsLoss::State> state,
           ComPtr<IDXGIAdapter> adapter) {
  DXGI_ADAPTER_DESC card{};
  if (FAILED(adapter->GetDesc(&card))) {
    return;
  }
  // It is kept to the end of this: a driver that has failed can take long to
  // let go of a device.
  const ComPtr<ID3D11Device> device =
      MakeWatchingDevice(*state, adapter.Get());
  adapter.Reset();
  if (device == nullptr || !WaitForLoss(*state, device)) {
    return;
  }
  Print("Windows took the device away");
  state->is_lost = true;
  ::PostMessageW(state->window, LostMessage(), 0, 0);

  const HANDLE events[] = {state->closing.Get(), state->answered.Get()};
  const DWORD woken = ::WaitForMultipleObjects(ARRAYSIZE(events), events, FALSE,
                                               kAnswerLimitMs);
  if (woken == WAIT_OBJECT_0) {
    return;
  }
  const Answer answer = state->answer;
  const bool is_a_circle =
      state->was_started_again && state->Age() < kAgainWithinMs;
  if (answer == Answer::kStay || (answer == Answer::kNone && is_a_circle)) {
    Print("it happened a short while ago too, so the app stays as it is");
    return;
  }

  // Before its card is back, the new process would draw without one, and go on
  // doing so.
  const ULONGLONG card_limit = ::GetTickCount64() + kCardLimitMs;
  while (!IsBack(card) && ::GetTickCount64() < card_limit) {
    if (state->ClosesWithin(250)) {
      return;
    }
  }
  if (state->ClosesWithin(0)) {
    return;
  }
  if (!StartAgain()) {
    Print("the app could not be started again");
    return;
  }

  // It ends as by its X. What hangs on the lost card is not waited for: by then
  // Dart has put everything away, and the new process waits for this one's end.
  std::thread([] {
    ::Sleep(kEndLimitMs);
    ::TerminateProcess(::GetCurrentProcess(), 0);
  }).detach();
  ::PostMessageW(state->window, WM_CLOSE, 0, 0);
}

}  // namespace

GraphicsLoss::GraphicsLoss(HWND window, flutter::FlutterEngine* engine)
    : engine_(engine),
      channel_(engine->messenger(), "skystream/graphics_loss",
               &flutter::StandardMethodCodec::GetInstance()),
      state_(std::make_shared<State>()) {
  state_->window = window;
  // The engine's messenger keeps the handler after this object goes.
  channel_.SetMethodCallHandler(
      [was_started_again = state_->was_started_again](
          const flutter::MethodCall<>& call,
          std::unique_ptr<flutter::MethodResult<>> result) {
        if (call.method_name() == "wasStartedAgain") {
          result->Success(flutter::EncodableValue(was_started_again));
          return;
        }
        if (call.method_name() == "isOnScreen") {
          const auto* place =
              std::get_if<std::vector<int32_t>>(call.arguments());
          if (place == nullptr || place->size() != 2) {
            result->Error("arguments", "A place is an x and a y");
            return;
          }
          const POINT point{(*place)[0], (*place)[1]};
          result->Success(flutter::EncodableValue(
              ::MonitorFromPoint(point, MONITOR_DEFAULTTONULL) != nullptr));
          return;
        }
        result->NotImplemented();
      });
}

GraphicsLoss::~GraphicsLoss() {
  ::SetEvent(state_->closing.Get());
  if (!watch_.joinable()) {
    return;
  }
  // It ends at once, unless a driver holds it. The app's end waits for no
  // driver, and the thread needs nothing of this object.
  if (::WaitForSingleObject(watch_.native_handle(), 1000) == WAIT_OBJECT_0) {
    watch_.join();
  } else {
    watch_.detach();
  }
}

void GraphicsLoss::Begin() {
  if (watch_.joinable()) {
    return;
  }
  ComPtr<IDXGIAdapter> adapter;
  if (!engine_->GetGraphicsAdapter(adapter.GetAddressOf()) ||
      adapter == nullptr) {
    return;
  }
  watch_ = std::thread(Watch, state_, std::move(adapter));
}

void GraphicsLoss::SeeMessage(UINT message, WPARAM wparam) {
  if (message == LostMessage()) {
    // Any program can send a registered message.
    if (state_->is_lost) {
      AskDart();
    }
    return;
  }
  switch (message) {
    case WM_POWERBROADCAST:
      if (wparam == PBT_APMRESUMEAUTOMATIC || wparam == PBT_APMRESUMESUSPEND) {
        ::SetEvent(state_->look.Get());
      }
      break;
    case WM_ACTIVATE:
      if (LOWORD(wparam) != WA_INACTIVE) {
        ::SetEvent(state_->look.Get());
      }
      break;
    case WM_DISPLAYCHANGE:
      ::SetEvent(state_->look.Get());
      break;
    case WM_CLOSE:
      ::SetEvent(state_->closing.Get());
      break;
    case WM_ENDSESSION:
      if (wparam != FALSE) {
        ::SetEvent(state_->closing.Get());
      }
      break;
  }
}

void GraphicsLoss::AskDart() {
  if (state_->trial.hangs) {
    ::Sleep(60 * 1000);
  }
  // How long ago the app started itself again, or null when somebody did.
  auto since_last = std::make_unique<flutter::EncodableValue>();
  if (state_->was_started_again) {
    *since_last =
        flutter::EncodableValue(static_cast<int64_t>(state_->Age()));
  }
  const auto answer = [state = state_](Answer said) {
    state->answer = said;
    ::SetEvent(state->answered.Get());
  };
  channel_.InvokeMethod(
      "lost", std::move(since_last),
      std::make_unique<flutter::MethodResultFunctions<>>(
          [answer](const flutter::EncodableValue* result) {
            const bool* starts =
                result == nullptr ? nullptr : std::get_if<bool>(result);
            if (starts == nullptr) {
              answer(Answer::kNone);
            } else {
              answer(*starts ? Answer::kStart : Answer::kStay);
            }
          },
          [answer](const std::string&, const std::string&,
                   const flutter::EncodableValue*) { answer(Answer::kNone); },
          [answer]() { answer(Answer::kNone); }));
}
