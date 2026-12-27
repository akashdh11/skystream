#ifndef RUNNER_GRAPHICS_LOSS_H_
#define RUNNER_GRAPHICS_LOSS_H_

#include <flutter/encodable_value.h>
#include <flutter/flutter_engine.h>
#include <flutter/method_channel.h>
#include <windows.h>

#include <memory>
#include <thread>

// Has the app start itself again once Windows has taken its graphics device
// away: a driver that starts anew does that, a sleep can, and so can a virtual
// machine that was suspended. Flutter makes no new device then
// (https://github.com/flutter/flutter/issues/124194), and the window stays black
// for as long as the app runs.
//
// A device of our own on Flutter's graphics card goes with Flutter's, and
// Windows tells a thread that sleeps until then. In a virtual machine that was
// suspended it tells nobody as long as the device rests, so this one gets a
// little to do when the computer has slept, the screens change or the window
// comes to the front. Nothing but a lost device counts: no new monitor, no other
// resolution, no remote session and no locked screen by itself.
//
// Dart then has two seconds to put away where the app is
// (lib/app/desktop/graphics_loss.dart). After that this starts the new process
// and closes the window as its X does. The thread does all of that and never
// waits for the window's: that one can hang on a card that is gone.
//
// Everything here is called on the window's thread.
class GraphicsLoss {
 public:
  // What the window's thread and the watching one share.
  struct State;

  // |engine| has to outlive this.
  GraphicsLoss(HWND window, flutter::FlutterEngine* engine);
  ~GraphicsLoss();

  GraphicsLoss(const GraphicsLoss&) = delete;
  GraphicsLoss& operator=(const GraphicsLoss&) = delete;

  // Begins to watch, once Flutter has drawn its first picture. It does nothing
  // where Flutter draws without a graphics card.
  void Begin();

  // Has to see every message of the window, before anybody handles it.
  void SeeMessage(UINT message, WPARAM wparam);

 private:
  // Asks Dart whether the app is to start itself again.
  void AskDart();

  flutter::FlutterEngine* engine_;
  flutter::MethodChannel<> channel_;
  std::shared_ptr<State> state_;
  std::thread watch_;
};

#endif  // RUNNER_GRAPHICS_LOSS_H_
