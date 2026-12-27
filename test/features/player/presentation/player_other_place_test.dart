// The offer to go on from where another device left the film, on each kind of
// device: it comes in the place of "Start over", takes no focus, and waits for
// room.
import 'dart:async';

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:skystream/common/tracking/sync_progress_item.dart';
import 'package:skystream/common/tracking/watch_tracker.dart';
import 'package:skystream/features/player/presentation/player_keys.dart';
import 'package:skystream/features/player/presentation/screen/app_in_pip.dart';
import 'package:skystream/features/player/presentation/view_models/player_stops.dart';

import '../../../support/fake_watch_tracker.dart';
import '../support/neutral_player_harness.dart';
import '../support/player_finders.dart';
import '../support/whole_player.dart';
import '../vlc_screen_harness.dart';

const _offer = 'Go on from 1:03:00';
const _named = '$_offer, where you stopped on another device';
const _there = 'seek:3780000';

void main() {
  /// Made in the test, whose clock it goes by, and not before it.
  Completer<List<SyncProgressItem>>? answer;
  Completer<List<SyncProgressItem>> told() => answer ??= Completer();
  final offer = find.byKey(PlayerKeys.goOnHint);
  final startOver = find.byKey(PlayerKeys.resumeHint);

  setUp(() {
    installEngineMocks();
    answer = null;
  });
  tearDown(removeEngineMocks);

  /// A film that was left at 31 minutes here.
  WholePlayer player(Seat seat) => WholePlayer(
    seat,
    leftAt: true,
    overrides: [
      watchTrackerProvider.overrideWithValue(
        FakeWatchTracker()..places = () => told().future,
      ),
    ],
  );

  /// The other device was at 70 % of it, and that is known only now.
  Future<void> tell(WidgetTester tester) async {
    told().complete([
      SyncProgressItem(
        title: 'Harbour Lights',
        progressPercentage: 70,
        pausedAt: DateTime(2026),
        type: MultimediaContentType.movie,
      ),
    ]);
    await playFor(tester, const Duration(milliseconds: 1500));
  }

  List<String> seeks(WholePlayer player) => [
    for (final call in player.engine.calls)
      if (call.startsWith('seek:')) call,
  ];

  for (final seat in Seat.values.where((seat) => seat != Seat.tv)) {
    playerTest('a press on it goes there: ${seat.name}', () => player(seat), (
      tester,
      player,
    ) async {
      expect(startOver, findsOneWidget);
      await tell(tester);
      expect(startOver, findsNothing);
      expect(find.text(_offer), findsOneWidget);
      expect(find.bySemanticsLabel(_named), findsOneWidget);
      expect(filmControls(tester).focus.at, isNull);
      // In the window, no lower than the clock.
      final room = seat.insets.deflateRect(Offset.zero & seat.window);
      final clock = tester.getRect(find.byKey(PlayerKeys.clock));
      expect(
        room.expandToInclude(clock),
        predicate<Rect>(
          (room) => room.expandToInclude(tester.getRect(offer)) == room,
          'holds all of it',
        ),
      );

      await tester.tap(offer);
      await settle(tester);
      expect(seeks(player), [_there]);
      expect(offer, findsNothing);
      expect(startOver, findsNothing);
    });
  }

  playerTest(
    'the controls come with the offer to begin again, and it ends two minutes on',
    () => player(Seat.phone),
    (tester, player) async {
      final bars = find.byKey(PlayerKeys.bottomBar);
      expect(startOver, findsOneWidget);
      // They stay while it is read, and take it along.
      await playFor(tester, const Duration(seconds: 4));
      expect(startOver, findsOneWidget);
      await playFor(tester, const Duration(seconds: 3));
      expect(bars, findsNothing);
      expect(startOver, findsNothing);

      Future<void> look() async {
        await tester.tapAt(player.seat.window.center(Offset.zero));
        await settle(tester);
        expect(bars, findsOneWidget);
      }

      await look();
      expect(startOver, findsOneWidget);
      await playFor(tester, const Duration(minutes: 2));
      expect(bars, findsNothing);
      await look();
      expect(startOver, findsNothing);
    },
  );

  for (final seat in [Seat.phone, Seat.desktop]) {
    playerTest(
      'a press that begins on "Start over" is none on it: ${seat.name}',
      () => player(seat),
      (tester, player) async {
        final press = await tester.startGesture(
          tester.getCenter(startOver),
          kind: seat.isTouch
              ? PointerDeviceKind.touch
              : PointerDeviceKind.mouse,
        );
        await tell(tester);
        expect(offer, findsOneWidget);
        await press.up();
        await settle(tester);
        expect(seeks(player), isEmpty);
        expect(offer, findsOneWidget);
      },
    );
  }

  playerTest('with a keyboard Tab goes to it', () => player(Seat.desktop), (
    tester,
    player,
  ) async {
    final focus = filmControls(tester).focus;
    await tell(tester);
    for (var i = 0; i < 20 && focus.at != PlayerStop.startOver; i++) {
      await player.key(tester, LogicalKeyboardKey.tab);
    }
    expect(focus.at, PlayerStop.startOver);
    await player.key(tester, LogicalKeyboardKey.enter);
    expect(seeks(player), [_there]);
    expect(offer, findsNothing);
  });

  playerTest(
    'with a remote the first OK is the film’s, and it is beside the clock',
    () => player(Seat.tv),
    (tester, player) async {
      final focus = filmControls(tester).focus;
      expect(focus.at, PlayerStop.playPause);
      await tell(tester);
      expect(offer, findsOneWidget);
      expect(focus.at, PlayerStop.playPause);
      await player.key(tester, LogicalKeyboardKey.select);
      expect(player.engine.calls, contains('pause'));
      expect(seeks(player), isEmpty);

      await player.key(tester, LogicalKeyboardKey.arrowRight);
      expect(focus.at, PlayerStop.startOver);
      // It stays for as long as somebody is there.
      await tester.pump(const Duration(seconds: 30));
      expect(offer, findsOneWidget);
      await player.key(tester, LogicalKeyboardKey.select);
      expect(seeks(player), [_there]);
      expect(offer, findsNothing);
      expect(focus.at, PlayerStop.playPause);
    },
  );

  playerTest(
    'a remote that is on "Start over" as it comes is not on it',
    () => player(Seat.tv),
    (tester, player) async {
      final focus = filmControls(tester).focus;
      await player.key(tester, LogicalKeyboardKey.arrowRight);
      expect(focus.at, PlayerStop.startOver);
      await tell(tester);
      expect(offer, findsOneWidget);
      expect(focus.at, PlayerStop.playPause);
      await player.key(tester, LogicalKeyboardKey.select);
      expect(seeks(player), isEmpty);
    },
  );

  for (final seat in [Seat.phone, Seat.desktop]) {
    playerTest(
      'a small window has no room for it, and it waits: ${seat.name}',
      () => player(seat),
      (tester, player) async {
        Future<void> pull(Size size) async {
          player.resize(tester, size);
          await tester.pump();
          await tester.pump(AppInPip.apart);
          await settle(tester);
        }

        await pull(const Size(260, 180));
        await tell(tester);
        await tester.pump(const Duration(seconds: 20));
        expect(offer, findsNothing);
        await pull(seat.window);
        expect(offer, findsOneWidget);
        expect(seeks(player), isEmpty);
      },
    );
  }
}
