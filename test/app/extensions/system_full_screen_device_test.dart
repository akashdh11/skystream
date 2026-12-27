// The device the app gives the plain host's full screens (plan 2F-10, Ruling
// 2F-72), v2's `SystemFullScreenDevice` (extension_full_screen.dart:30-63 at
// f5523ae0), made one holder for the app that its full screens share:
// - the system bars hidden on Android and iOS while a full screen is up;
// - the wakelock taken when the window asks for the screen to stay on, and a
//   wakelock held before still held when the full screens go;
// - the orientation pinned through the player's own `pinOrientation`, and
//   given back through its `restoreOrientation`;
// - the first full screen takes the device, the latest one's wants apply, and
//   the last one gives everything back.
// Over the player (`playerOnTopProvider`), the bars, the orientation and the
// wakelock's release are the player's, and nothing touches them; once the
// player goes, the full screens' wants apply again.
//
// The system's calls are fakes that record what they are asked.
import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:flutter/services.dart' show DeviceOrientation;
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/app/extensions/system_full_screen_device.dart';

const _landscape = [
  DeviceOrientation.landscapeLeft,
  DeviceOrientation.landscapeRight,
];

void main() {
  late List<String> calls;
  late bool wakelockHeld;
  late ValueNotifier<bool> playerOnTop;

  /// A holder whose system calls record into [calls], on a phone unless
  /// [mobile] says otherwise.
  SystemCloudStreamFullScreen holder({bool mobile = true}) {
    final screens = SystemCloudStreamFullScreen(
      playerOnTop: playerOnTop,
      mobile: mobile,
      setBarsHidden: (hidden) async =>
          calls.add(hidden ? 'hide bars' : 'show bars'),
      wakelockHeld: () async => wakelockHeld,
      setWakelock: (on) async {
        calls.add(on ? 'wakelock on' : 'wakelock off');
        wakelockHeld = on;
      },
      pinOrientation: (orientations) => calls.add(
        'pin ${orientations.map((orientation) => orientation.name).join('+')}',
      ),
      restoreOrientation: () => calls.add('restore orientation'),
    );
    addTearDown(screens.dispose);
    return screens;
  }

  /// The test's one holder, as the app has one.
  late SystemCloudStreamFullScreen screens;

  setUp(() {
    calls = [];
    wakelockHeld = false;
    playerOnTop = ValueNotifier(false);
    addTearDown(playerOnTop.dispose);
    screens = holder();
  });

  test('it hides the bars, keeps the screen on and pins the orientation as '
      'the full screen opens, and gives all three back as it goes', () async {
    final full = screens.device();
    await full.enter(keepScreenOn: true, orientations: _landscape);
    expect(calls, [
      'hide bars',
      'wakelock on',
      'pin landscapeLeft+landscapeRight',
    ]);
    calls.clear();
    await full.leave();
    expect(calls, ['restore orientation', 'wakelock off', 'show bars']);
  });

  test(
    'a wakelock held before the full screen is still held after it',
    () async {
      wakelockHeld = true;
      final full = screens.device();
      await full.enter(keepScreenOn: true);
      await full.leave();
      expect(calls, ['hide bars', 'wakelock on', 'show bars']);
      expect(wakelockHeld, isTrue);
    },
  );

  test('a window that asks for neither touches neither the wakelock nor the '
      'orientation', () async {
    final full = screens.device();
    await full.enter(keepScreenOn: false);
    await full.leave();
    expect(calls, ['hide bars', 'show bars']);
  });

  test('asked again (a new window, or back from the background), it hides '
      'the bars again, takes the wakelock it holds, and gives the pin back '
      'when the window no longer asks for one', () async {
    final full = screens.device();
    await full.enter(keepScreenOn: true, orientations: _landscape);
    calls.clear();
    await full.enter(keepScreenOn: true);
    expect(calls, ['hide bars', 'wakelock on', 'restore orientation']);
    calls.clear();
    await full.leave();
    expect(calls, ['wakelock off', 'show bars'], reason: 'pinned no more');
  });

  test('a desktop has no bars to hide', () async {
    final full = holder(mobile: false).device();
    await full.enter(keepScreenOn: true);
    await full.leave();
    expect(calls, ['wakelock on', 'wakelock off']);
  });

  test('over the player nothing is touched: the bars and the orientation are '
      "the player's, and so is the wakelock it holds", () async {
    playerOnTop.value = true;
    wakelockHeld = true;
    final full = screens.device();
    await full.enter(keepScreenOn: true, orientations: _landscape);
    await full.leave();
    expect(calls, ['wakelock on'], reason: 'the wakelock it held, held');
    expect(wakelockHeld, isTrue);
  });

  test('a player that comes on top while the full screen is up keeps the '
      'bars and the orientation as it wants them', () async {
    final full = screens.device();
    await full.enter(keepScreenOn: false, orientations: _landscape);
    playerOnTop.value = true;
    calls.clear();
    await full.leave();
    expect(calls, isEmpty);
  });

  test('with the player on top as the full screen ends, the wakelock is '
      "left to the player, as the bars and the orientation are (N1)", () async {
    final full = screens.device();
    await full.enter(keepScreenOn: true, orientations: _landscape);
    playerOnTop.value = true;
    calls.clear();
    await full.leave();
    expect(calls, isEmpty);
    expect(wakelockHeld, isTrue);
  });

  test('the player going while a full screen is up gives the full screen its '
      'bars, orientation and wakelock again (N1)', () async {
    final full = screens.device();
    await full.enter(keepScreenOn: true, orientations: _landscape);
    playerOnTop.value = true;
    // The player, as it goes, gives back what it held.
    wakelockHeld = false;
    calls.clear();
    playerOnTop.value = false;
    await pumpEventQueue();
    expect(calls, [
      'hide bars',
      'wakelock on',
      'pin landscapeLeft+landscapeRight',
    ]);
    calls.clear();
    await full.leave();
    expect(calls, ['restore orientation', 'wakelock off', 'show bars']);
  });

  test('a wakelock first taken over the player counts none of the '
      "player's as held before: once the player has gone, the full screen's "
      'end gives it back (N1)', () async {
    playerOnTop.value = true;
    wakelockHeld = true; // The playing player's.
    final full = screens.device();
    await full.enter(keepScreenOn: true);
    playerOnTop.value = false;
    await pumpEventQueue();
    calls.clear();
    await full.leave();
    expect(calls, ['wakelock off', 'show bars']);
    expect(wakelockHeld, isFalse);
  });

  test('two full screens share the device: the first takes it, the latest '
      'asks what it wants, one that ends undoes nothing of the other, and the '
      'last gives everything back (N2)', () async {
    final first = screens.device();
    final second = screens.device();
    await first.enter(keepScreenOn: true, orientations: _landscape);
    await second.enter(keepScreenOn: false);
    expect(calls, [
      'hide bars',
      'wakelock on',
      'pin landscapeLeft+landscapeRight',
      'hide bars',
      'wakelock off',
      'restore orientation',
    ], reason: "the latest's wants");
    calls.clear();
    await second.leave();
    expect(calls, [
      'hide bars',
      'wakelock on',
      'pin landscapeLeft+landscapeRight',
    ], reason: "the first's wants again, and nothing given back");
    calls.clear();
    await first.leave();
    expect(calls, ['restore orientation', 'wakelock off', 'show bars']);
    expect(wakelockHeld, isFalse);
  });

  test(
    "a full screen's device that has left asks nothing more: its enter "
    'and leave do nothing, and the holder counts only the others (N5)',
    () async {
      final gone = screens.device();
      await gone.enter(keepScreenOn: true, orientations: _landscape);
      await gone.leave();
      calls.clear();
      await gone.enter(keepScreenOn: true, orientations: _landscape);
      expect(calls, isEmpty, reason: 'an enter after its leave');
      final next = screens.device();
      await next.enter(keepScreenOn: true, orientations: _landscape);
      calls.clear();
      await gone.leave();
      expect(calls, isEmpty, reason: 'a second leave');
      await next.leave();
      expect(calls, [
        'restore orientation',
        'wakelock off',
        'show bars',
      ], reason: 'the last real leave gives everything back');
      expect(wakelockHeld, isFalse);
    },
  );

  test(
    'once the last full screen has left, the player coming and going '
    'asks nothing, even after a device that has left asks again (N5)',
    () async {
      final full = screens.device();
      await full.enter(keepScreenOn: true, orientations: _landscape);
      await full.leave();
      calls.clear();
      playerOnTop.value = true;
      playerOnTop.value = false;
      await pumpEventQueue();
      expect(calls, isEmpty, reason: 'nothing holds the device');
      await full.enter(keepScreenOn: true, orientations: _landscape);
      playerOnTop.value = true;
      playerOnTop.value = false;
      await pumpEventQueue();
      expect(calls, isEmpty, reason: 'a device that has left holds nothing');
    },
  );

  test('a system call that fails stops neither the others nor the full '
      'screen', () async {
    final failing = SystemCloudStreamFullScreen(
      playerOnTop: playerOnTop,
      mobile: true,
      setBarsHidden: (_) async => throw StateError('no bars here'),
      wakelockHeld: () async => throw StateError('no wakelock here'),
      setWakelock: (_) async => throw StateError('no wakelock here'),
      pinOrientation: (_) => throw StateError('no orientation here'),
      restoreOrientation: () => calls.add('restore orientation'),
    );
    addTearDown(failing.dispose);
    final full = failing.device();
    await full.enter(keepScreenOn: true, orientations: _landscape);
    await full.leave();
    expect(calls, isEmpty, reason: 'nothing was pinned, so nothing restored');
  });
}
