// Which stop is to have the focus, told by itself: with no button that has it,
// as for mpv's window.
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/player/presentation/view_models/focus_rules.dart';
import 'package:skystream/features/player/presentation/view_models/player_metrics.dart'
    show DeviceClass;
import 'package:skystream/features/player/presentation/view_models/player_stops.dart';

const _row = [PlayerStop.playPause, PlayerStop.next, PlayerStop.options];

/// A window of [device] with the controls up, and nothing that has the focus.
FocusRules _up(DeviceClass device) => FocusRules()
  ..present(
    at: null,
    device: device,
    controls: true,
    rows: const [_row],
    seekable: true,
  );

void main() {
  test('a remote is on a button as soon as the controls are up', () {
    expect(_up(DeviceClass.tv).settle(null), PlayerStop.playPause);
    expect(_up(DeviceClass.desktop).settle(null), isNull);
  });

  test('a way in is gone once', () {
    final focus = _up(DeviceClass.desktop)..enter(WayIn.tab);
    expect(focus.settle(null), PlayerStop.back);
    expect(focus.settle(null), isNull);
  });

  test('a stop that has gone is lost: a remote is on Play/Pause then, and on a '
      'desktop the film has the keys', () {
    for (final (device, then) in [
      (DeviceClass.tv, PlayerStop.playPause),
      (DeviceClass.desktop, null),
    ]) {
      final focus = _up(device);
      final changed = focus.present(
        at: PlayerStop.next,
        rows: const [
          [PlayerStop.playPause, PlayerStop.options],
        ],
      );
      expect(changed, isTrue);
      expect(focus.settle(PlayerStop.next), then, reason: '$device');
    }
  });

  test('one that is there again before anybody asks keeps it', () {
    final focus = _up(DeviceClass.tv)
      ..present(at: PlayerStop.options, controls: false)
      ..present(at: null, controls: true);
    expect(focus.settle(null), PlayerStop.options);
  });

  test('it goes back to where something was opened from', () {
    final focus = _up(DeviceClass.desktop)..returnTo(PlayerStop.options);
    expect(focus.settle(null), PlayerStop.options);
    focus
      ..returnTo(PlayerStop.options)
      ..park();
    expect(focus.settle(null), isNull);
  });

  test(
    'a card has it once it is asked for, and nothing takes it from there',
    () {
      const answers = [PlayerStop.playNext, PlayerStop.notNext];
      for (final (device, then) in [
        (DeviceClass.tv, PlayerStop.playPause),
        (DeviceClass.desktop, null),
      ]) {
        final focus = _up(device)..present(at: null, answers: answers);
        expect(focus.settle(null), then, reason: 'it only came up');
        focus.enter(WayIn.asked);
        expect(focus.settle(then), PlayerStop.playNext);

        final last = focus.move(PlayerStop.playNext, StopMove.down);
        expect(last, PlayerStop.notNext);
        focus
          ..present(at: last, rows: const [])
          ..enter(WayIn.ok);
        expect(focus.settle(last), last);
        focus
          ..present(at: last, rows: const [_row])
          ..present(at: last, answers: const []);
        expect(focus.settle(last), then, reason: 'the card has gone');
      }
    },
  );

  test('a key pressed in the panel brings nothing in as that closes, and what '
      'is asked by then does', () {
    final focus = _up(DeviceClass.tv)
      ..enter(WayIn.ok)
      ..returnTo(PlayerStop.options);
    expect(focus.settle(null), PlayerStop.options);

    focus
      ..present(at: null, answers: [PlayerStop.playNext, PlayerStop.notNext])
      ..enter(WayIn.asked)
      ..returnTo(PlayerStop.options);
    expect(focus.settle(null), PlayerStop.playNext);
  });

  test('the same again changes nothing', () {
    final focus = _up(DeviceClass.tv);
    expect(focus.present(at: null, controls: true), isFalse);
  });

  test('a band knows the button one left it from', () {
    final focus = _up(DeviceClass.tv);
    expect(focus.move(PlayerStop.options, StopMove.up), PlayerStop.seekBar);
    expect(focus.move(PlayerStop.seekBar, StopMove.down), PlayerStop.options);
  });
}
