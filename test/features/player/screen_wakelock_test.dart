/// When the player keeps the display on: from the moment it opens, through
/// waits of minutes with nothing playing, until a pause, a failure or the end
/// of the session. A wait over a picture is `screen_recovery_test.dart`'s.
library;

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:skystream/features/player/application/source_check_provider.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import 'support/engine_driver.dart';
import 'support/player_finders.dart';
import 'vlc_screen_harness.dart';

void main() => onEveryEngine(_cases);

void _cases() {
  late FakeWakelock wakelock;

  setUp(() {
    installEngineMocks();
    wakelock = FakeWakelock.install();
  });
  tearDown(removeEngineMocks);

  int opens() => engineOpens().length;

  /// The check of the link, while it waits for its answer.
  Completer<void>? check;

  /// Runs [body] with a server that answers in [waitForTheOpen]. The player
  /// waits a second for it before it opens anything, which is where a test sees
  /// it with no open to take the wakelock.
  Future<void> onSlowServer(Future<void> Function() body) {
    check = null;
    return http.runWithClient(
      body,
      () => MockClient((_) async {
        await (check ??= Completer()).future;
        return http.Response('', 206, headers: {'content-type': 'video/mp4'});
      }),
    );
  }

  Future<void> waitForTheOpen(WidgetTester tester) async {
    final before = opens();
    check!.complete();
    check = null;
    await settle(tester);
    expect(opens(), before + 1);
  }

  testWidgets(
    'the display stays on while resolving and playing, and sleeps on a pause '
    'after a picture and when the viewer leaves',
    variant: texturePlatform,
    (tester) => onSlowServer(() async {
      await pumpPlayer(tester);
      expect(opens(), 0);
      expect(
        wakelock.held,
        isTrue,
        reason: 'a cold magnet resolves for minutes',
      );

      await waitForTheOpen(tester);
      await sendEvent(tester, snapshot(position: 0));
      await sendEvent(tester, snapshot(state: 'buffering', position: 0));
      expect(
        wakelock.held,
        isTrue,
        reason: 'before a picture, not playing is a source still opening',
      );

      await sendFirstFrame(tester);
      expect(wakelock.held, isTrue);
      await pausePlayback(tester);
      await sendEvent(tester, snapshot(state: 'paused', position: 2000));
      expect(wakelock.held, isFalse);
      await resumePlayback(tester);
      await sendEvent(tester, snapshot(position: 3000));
      expect(wakelock.held, isTrue);

      await tester.pumpWidget(const SizedBox());
      expect(wakelock.held, isFalse);
    }),
  );

  testWidgets(
    'the failed screen lets the display sleep, and Retry or a pick wakes it',
    variant: texturePlatform,
    (tester) => onSlowServer(() async {
      final l10n = await AppLocalizations.delegate.load(const Locale('en'));
      Future<void> playAndFail() async {
        await waitForTheOpen(tester);
        await sendFirstFrame(tester);
        expect(wakelock.held, isTrue);
        await sendEvent(tester, snapshot(state: 'error'));
        await settle(tester);
        await waitGone(tester);
        expect(find.text(l10n.playerStartupTryAgain), findsOneWidget);
        expect(wakelock.held, isFalse);
      }

      await pumpPlayer(
        tester,
        overrides: [sourceCheckProvider.overrideWithValue(goneCheck)],
      );
      await playAndFail();

      final before = opens();
      await tester.tap(find.text(l10n.playerStartupTryAgain));
      await settle(tester);
      expect(opens(), before);
      expect(wakelock.held, isTrue, reason: 'awake before Retry opens a thing');

      await playAndFail();
      playerHooks(tester).debugPickSource(0);
      await settle(tester);
      expect(wakelock.held, isTrue);

      await tester.pumpWidget(const SizedBox());
    }),
  );
}
