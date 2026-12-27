// A film on a device draws nothing of the app: with the player's controls hidden
// no frame is asked for in 30 s, neither while it plays nor over a paused one,
// and with the bars up one a second, for the clock and the seek bar (NP-08 Task
// 9; player_idle.*). What is drawn in that one frame, a widget test holds:
// test/features/player/presentation/player_drawing_test.dart.
//
// It plays the film of support/film_server.dart, from the suite's own process.
// Of the lists of what a run must have, only require/android.txt names these
// metrics yet.
//
// It counts the framework's own frame requests, since the test binding draws
// every vsync (support/perf_binding.dart). The driver,
// test_driver/perf_driver.dart, writes the reported metrics to build/perf/ for
// tool/perf/compare.dart. The live binding's default timeout is Timeout.none, so
// the test passes its own.
//
// It runs only through `flutter drive`, with the flags shell_idle_test.dart
// gives and the reasons it names:
//
// ```
// flutter drive --profile --flavor preview \
//   --dart-define=SKYSTREAM_CHANNEL=preview --no-dds --keep-app-running \
//   --driver test_driver/perf_driver.dart \
//   --target integration_test/perf/player_idle_test.dart -d SERIAL
// adb -s SERIAL shell am force-stop dev.akash.skystream.preview
// ```
//
// On macOS, the same without --keep-app-running, and with the pointer outside
// the window: over it the bars stay up.
// The line that says so is the suite's report in the device log.
// ignore_for_file: avoid_print

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show MultimediaItem, PlayerLaunch;
import 'package:sky_test/sky_test.dart' show press;
import 'package:skystream/app/router/player_on_top.dart'
    show playerOnTopProvider;
import 'package:skystream/app/shell/app_shell.dart' show AppShell;
import 'package:skystream/common/navigation/app_navigator_provider.dart'
    show appNavigatorProvider;
import 'package:skystream/common/navigation/player_up_provider.dart'
    show playerUpProvider;
import 'package:skystream/features/library/presentation/history_provider.dart';
import 'package:skystream/features/player/presentation/screen/player_screen.dart';

import 'support/film_server.dart';
import 'support/perf_binding.dart';
import 'support/perf_report.dart';
import 'support/start_app.dart';

void main() {
  final binding = PerfBinding.ensureInitialized();

  testWidgets('the app draws nothing over a film', (tester) async {
    final server = await FilmServer.start();
    addTearDown(server.close);
    final app = await startApp(tester, binding);
    // Under Reduce Motion an animation that respects it would stop, and the
    // player would read idle when it is not.
    expectAnimationsOn(
      tester,
      find.byType(AppShell),
      why: 'an animation it stops would read as idle',
    );
    await waitForIdle(binding);

    // A direct link, which only such a provider plays as it is.
    final film = MultimediaItem(
      title: 'Perf',
      url: '${server.film}',
      posterUrl: '',
      provider: 'Remote',
    );
    final up = app.container.read(playerUpProvider);
    unawaited(
      app.container
          .read(appNavigatorProvider)
          .openPlayer(PlayerLaunch(item: film, videoUrl: '${server.film}')),
    );
    await pollUntil(
      () => up.value && find.byType(PlayerScreen).evaluate().isNotEmpty,
      within: const Duration(seconds: 10),
      what: 'the player to come up',
    );
    final player =
        tester.state(find.byType(PlayerScreen)) as PlayerScreenTestHooks;
    try {
      await pollUntil(
        () => player.debugSession.viewState.value.pictureUp,
        within: const Duration(seconds: 30),
        what: 'the first picture of the film',
      );

      final chrome = player.debugChrome;
      final playback = player.debugPlayback;

      /// What is asked for in 30 s, in which the film moves on where it [plays].
      Future<int> requests({required bool plays}) async {
        await waitForIdle(binding, quiet: const Duration(milliseconds: 900));
        final bars = chrome.value;
        final from = playback.value.position;
        final before = binding.requests.total;
        await realDelay(const Duration(seconds: 30));
        final asked = binding.requests.total - before;
        final moved = playback.value.position - from;
        expect(
          moved.inSeconds,
          plays ? greaterThan(25) : 0,
          reason: 'it has to ${plays ? 'play' : 'stand still'} all the time',
        );
        expect(chrome.value, bars, reason: 'the bars came or went meanwhile');
        return asked;
      }

      await pollUntil(
        () => !chrome.value,
        within: const Duration(seconds: 15),
        what: 'the controls to hide by themselves',
      );
      reportPerf(binding, 'player_idle', {
        'hidden_requests_30s': await requests(plays: true),
      });

      await playback.pause();
      await pollUntil(
        () => !playback.value.isPlaying,
        within: const Duration(seconds: 5),
        what: 'the film to pause',
      );
      chrome.dismiss();
      reportPerf(binding, 'player_idle', {
        'paused_requests_30s': await requests(plays: false),
      });

      await playback.play();
      chrome.poke(hold: true);
      await pollUntil(
        () => playback.value.isPlaying && chrome.value,
        within: const Duration(seconds: 5),
        what: 'the film to play with its bars up',
      );
      reportPerf(binding, 'player_idle', {
        'bars_requests_30s': await requests(plays: true),
      });
      chrome.release();
    } finally {
      player.debugSession.playback.pause().ignore();
      final onTop = app.container.read(playerOnTopProvider);
      // On a TV the first one may put the bars away.
      await pressWhile(() => onTop.value, () => press(tester, 'B'));
      await pollUntil(
        () => !up.value,
        within: const Duration(seconds: 10),
        what: 'the player to close',
      );
      // The suites after this one find Home as it was, without a row for it.
      await app.container
          .read(watchHistoryProvider.notifier)
          .removeFromHistory(film.url);
      app.restore();
    }
  }, timeout: const Timeout(Duration(minutes: 5)));
}
