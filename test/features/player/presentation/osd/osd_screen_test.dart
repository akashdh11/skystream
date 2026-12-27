// The player's screen with an engine that draws the controls itself, in a window
// of its own: the app's window shows none, and what the screen has to say goes
// to the other one.

// These tests read the player's scoped providers from the scope the player's
// own widgets have, which is what the rule asks for.
// ignore_for_file: riverpod_lint/provider_dependencies

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_player_mpv/osd.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/common/playback/running_film.dart';
import 'package:skystream/features/player/application/player_notice.dart';
import 'package:skystream/features/player/application/player_session.dart';
import 'package:skystream/features/player/presentation/osd/osd_host.dart';
import 'package:skystream/features/player/presentation/osd/osd_player_view.dart';
import 'package:skystream/features/player/presentation/screen/player_backdrop.dart';
import 'package:skystream/features/player/presentation/screen/player_over_film.dart';
import 'package:skystream/features/player/presentation/screen/player_screen.dart';
import 'package:skystream/features/player/presentation/screen/player_startup.dart';

import '../../support/neutral_player_harness.dart';
import '../../support/player_finders.dart';
import '../../vlc_screen_harness.dart';

FakePlayerEngine _mpv() => FakePlayerEngine(
  capabilities: FakePlayerEngine.everything.copyWith(
    controlsDrawnByEngine: true,
    ownsWindow: true,
    pip: false,
  ),
);

Future<void> _rest(WidgetTester tester) =>
    tester.pump(const Duration(milliseconds: 400));

void main() {
  setUpAll(OsdTextMeasurer.load);
  setUp(installEngineMocks);
  tearDown(removeEngineMocks);

  testWidgets('the controls are in the window of the film, and only there', (
    tester,
  ) async {
    final engine = _mpv();
    await pumpPlayerOn(tester, engine, pushed: true);
    await settle(tester);
    expect(engine.osd!.layers, isEmpty, reason: 'no picture yet');

    engine.osd!.resize(const Size(960, 540));
    await firstFrame(tester, engine);
    expect(find.byType(OsdPlayerView), findsOneWidget);
    expect(find.byType(PlayerOverFilm), findsNothing);
    engine.osd!.press('UP');
    await _rest(tester);
    expect(
      engine.osd!.layers.keys,
      containsAll([OsdLayer.title.index, OsdLayer.buttons.index]),
    );
    // The measuring rows go through it.
    expect(playerHooks(tester).debugFilm, isNotNull);

    // What passes by itself.
    final host = tester.state(find.byType(PlayerScreen)) as PlayerSessionHost;
    host.showToast(const SourceRestoredNotice());
    await _rest(tester);
    expect(engine.osd!.layers.keys, contains(OsdLayer.toast.index));

    // Back puts the controls away first, and then leaves.
    engine.osd!.press('ESC');
    await _rest(tester);
    expect(find.byType(PlayerScreen), findsOneWidget);
    engine.osd!.press('ESC');
    await settle(tester);
    expect(find.byType(PlayerScreen), findsNothing);
    expect(engine.osd!.layers, isEmpty);
  });

  testWidgets('closed from outside, it goes with what is over its page', (
    tester,
  ) async {
    final engine = _mpv();
    await pumpPlayerOn(tester, engine, pushed: true);
    engine.osd!.resize(const Size(960, 540));
    await firstFrame(tester, engine);
    final page = tester.element(find.byType(PlayerScreen));
    final films = ProviderScope.containerOf(page).read(runningFilmProvider);
    unawaited(
      Navigator.of(page).push(
        PageRouteBuilder<void>(pageBuilder: (_, _, _) => const Text('A check')),
      ),
    );
    await settle(tester);
    // The viewer's own press waits for that.
    engine.osd!.press('ESC');
    await _rest(tester);
    expect(find.text('A check'), findsOneWidget);

    films.value!.leave();
    await settle(tester);
    expect(find.text('A check'), findsNothing);
    expect(find.byType(PlayerScreen, skipOffstage: false), findsNothing);
    expect(films.value, isNull);
    expect(engine.osd!.layers, isEmpty);
  });

  testWidgets("the title's picture stays behind the film's window, for what is "
      'seen as that comes and goes', (tester) async {
    final engine = _mpv();
    await pumpPlayerOn(tester, engine, pushed: true);
    await settle(tester);
    final ground = find.descendant(
      of: find.byType(PlayerBackdrop),
      matching: find.byType(ColoredBox),
    );
    expect(ground, findsWidgets);
    engine.osd!.resize(const Size(960, 540));
    await firstFrame(tester, engine);
    await _rest(tester);
    expect(find.byType(OsdPlayerView), findsOneWidget);
    expect(ground, findsWidgets);
    expect(find.byType(PlayerStartup), findsNothing);
  });

  testWidgets('another source is picked in the panel, which closes for it', (
    tester,
  ) async {
    final engine = _mpv();
    await pumpPlayerOn(
      tester,
      engine,
      pushed: true,
      isTv: false,
      preloadedStreams: const [
        StreamResult(url: 'https://a.test/one.mkv', source: 'One 1080p'),
        StreamResult(url: 'https://a.test/two.mkv', source: 'Two 720p'),
      ],
    );
    await settle(tester);
    engine.osd!.resize(const Size(1440, 810));
    await firstFrame(tester, engine);
    engine.osd!.press('o');
    await _rest(tester);
    expect(engine.osd!.layers.keys, contains(OsdLayer.panel.index));
    engine.osd!.press('DOWN');
    await _rest(tester);
    engine.osd!.press('ENTER');
    await settle(tester);
    expect(engine.osd!.layers.keys, isNot(contains(OsdLayer.panel.index)));
    expect(opens(engine).last, startsWith('open:https://a.test/two.mkv'));
  });
}
