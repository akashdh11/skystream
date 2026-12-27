/// Recovery on the real screen over the fake engine (spec 2): the check, the
/// back-off, the wait, the labels, and what the viewer can do while it
/// recovers.
library;

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sky_core/sky_core.dart';
import 'package:skystream/features/player/application/source_check_provider.dart';
import 'package:skystream/features/player/domain/qoe_log.dart';
import 'package:skystream/features/player/domain/source_check.dart';
import 'package:skystream/features/player/domain/stream_resolver.dart'
    show ProbeOutcome;
import 'package:skystream/features/player/presentation/screen/player_screen.dart'
    show openingOverlayKey;
import 'package:skystream/l10n/generated/app_localizations.dart';

import 'support/engine_driver.dart';
import 'support/player_finders.dart';
import 'vlc_screen_harness.dart';

const _answers = CheckResult(
  kind: CheckClass.answers,
  outcome: ProbeOutcome.healthy,
  status: 206,
);

/// Two sources on two hosts.
const _two = <StreamResult>[
  StreamResult(url: 'https://a.test/film.m3u8', source: 'A', providerName: 'A'),
  StreamResult(url: 'https://b.test/film.m3u8', source: 'B', providerName: 'B'),
];

/// One source.
const _one = <StreamResult>[
  StreamResult(url: 'https://a.test/film.m3u8', source: 'A', providerName: 'A'),
];

void main() => onEveryEngine(_cases);

void _cases() {
  /// What the server answers, by host; a host not listed answers.
  late Map<String, CheckResult> answers;
  late List<String> checked;

  Future<CheckResult> check(StreamResult stream) async {
    final host = Uri.parse(stream.url).host;
    checked.add(host);
    return answers[host] ?? _answers;
  }

  setUp(() {
    installEngineMocks();
    answers = <String, CheckResult>{};
    checked = <String>[];
  });
  tearDown(removeEngineMocks);

  Future<AppLocalizations> english() =>
      AppLocalizations.delegate.load(const Locale('en'));

  Future<void> play(WidgetTester tester, List<StreamResult> sources) async {
    await pumpPlayer(
      tester,
      preloadedStreams: sources,
      overrides: [sourceCheckProvider.overrideWithValue(check)],
    );
    await sendFirstFrame(tester);
    await sendEvent(tester, snapshot(position: 120000, duration: 5400000));
    await settle(tester);
  }

  /// The opens that were to play.
  List<EngineOpen> played() => [
    for (final open in engineOpens())
      if (open.plays) open,
  ];

  Future<void> fail(WidgetTester tester) async {
    await sendEvent(tester, snapshot(state: 'error'));
    await settle(tester);
  }

  testWidgets(
    'offline: Waiting for network…, nothing checked until the network comes '
    'back, then checked at once',
    variant: texturePlatform,
    (tester) async {
      final l10n = await english();
      await play(tester, _one);
      await sendConnectivity(tester, ['none']);

      await fail(tester);
      checked.clear();
      await tester.pump(const Duration(seconds: 5));

      expect(find.text(l10n.playerWaitingForNetwork), findsOneWidget);
      expect(checked, isEmpty);

      await sendConnectivity(tester, ['wifi']);
      await settle(tester);

      expect(checked, ['a.test']);
      expect(engineOpens().last.plays, isTrue);

      await sendEvent(tester, snapshot(state: 'paused'));
    },
  );

  testWidgets(
    'a film opened while offline opens again when the network comes back',
    variant: texturePlatform,
    (tester) async {
      // One source, never played: the network coming back is no proof it's
      // dead, and giving it up there left the failed screen as the network
      // returned (P1 Part 3 review, finding 2).
      final l10n = await english();
      await pumpPlayer(
        tester,
        preloadedStreams: _one,
        overrides: [sourceCheckProvider.overrideWithValue(check)],
      );
      await sendConnectivity(tester, ['none']);
      await fail(tester);
      final before = played().length;
      await tester.pump(const Duration(seconds: 5));

      await sendConnectivity(tester, ['wifi']);
      await settle(tester);

      expect(
        played(),
        hasLength(before + 1),
        reason: 'opened again, not given up',
      );
      expect(played().last.url, 'https://a.test/film.m3u8');
      expect(find.text(l10n.playerNoSourcesPlayable(1)), findsNothing);

      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'a source that never played fails over at once, with the start-up view '
    'naming the next',
    variant: texturePlatform,
    (tester) async {
      await pumpPlayer(
        tester,
        preloadedStreams: _two,
        overrides: [sourceCheckProvider.overrideWithValue(check)],
      );

      await fail(tester);

      expect(engineOpens().last.url, 'https://b.test/film.m3u8');
      expect(find.byKey(openingOverlayKey), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'a pause during a wait opens the reopen paused',
    variant: texturePlatform,
    (tester) async {
      await play(tester, _one);
      answers['a.test'] = noAnswer;
      await fail(tester);

      await pausePlayback(tester);
      answers.remove('a.test');
      await tester.pump(const Duration(seconds: 2));
      await settle(tester);

      expect(engineOpens().last.plays, isFalse);

      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'a pick during a wait replaces the recovery',
    variant: texturePlatform,
    (tester) async {
      await play(tester, _two);
      answers['a.test'] = noAnswer;
      answers['b.test'] = noAnswer;
      await fail(tester);

      // The startup view's row, as a remote picks it: B, not on trial.
      playerHooks(tester).debugPickSource(1);
      await settle(tester);
      final afterPick = engineOpens().length;
      checked.clear();
      await tester.pump(const Duration(seconds: 10));

      expect(engineOpens().last.url, 'https://b.test/film.m3u8');
      expect(
        engineOpens(),
        hasLength(afterPick),
        reason: 'the old recovery reopened nothing',
      );
      expect(checked, isNot(contains('a.test')));

      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'leaving during a check leaves nothing running',
    variant: texturePlatform,
    (tester) async {
      final held = Completer<CheckResult>();
      await pumpPlayer(
        tester,
        preloadedStreams: _one,
        overrides: [
          sourceCheckProvider.overrideWithValue((stream) => held.future),
        ],
      );
      await sendFirstFrame(tester);
      await settle(tester);
      await fail(tester);

      await tester.pumpWidget(const SizedBox());
      held.complete(_answers);
      await tester.pump(const Duration(minutes: 1));

      // flutter_test fails the test on a timer still pending here.
    },
  );

  testWidgets(
    'a source that answers but keeps failing ends on the failed screen with '
    'Retry',
    variant: texturePlatform,
    (tester) async {
      final l10n = await english();
      await play(tester, _one);

      for (var i = 0; i < 5; i++) {
        await fail(tester);
        await tester.pump(const Duration(seconds: 9));
        await settle(tester);
        if (find.text(l10n.playerStartupTryAgain).evaluate().isNotEmpty) break;
        await sendEvent(tester, snapshot(position: 120400, duration: 5400000));
      }

      expect(find.text(l10n.playerStartupTryAgain), findsOneWidget);
      expect(
        QoeLog.latest!.events.where((e) => e.kind == QoeEventKind.gaveUp),
        hasLength(1),
      );

      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'a wait that never ends lets the display sleep after 30 minutes',
    variant: texturePlatform,
    (tester) async {
      // A played source whose server never answers waits for ever (spec 2),
      // and a phone left on "Reconnecting..." stayed lit all night (P1 Part 3
      // review, finding 7).
      final wakelock = FakeWakelock.install();
      answers['a.test'] = noAnswer;
      await play(tester, _one);
      await fail(tester);
      await tester.pump(const Duration(minutes: 29));
      expect(wakelock.held, isTrue, reason: 'a wait keeps the screen on');

      await tester.pump(const Duration(minutes: 2));
      expect(wakelock.held, isFalse, reason: 'not all night');

      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'the screen stays awake while recovery waits over the picture',
    variant: texturePlatform,
    (tester) async {
      // A not-playing edge after a picture lets the display sleep, and a
      // dropped file says ended: a phone slept through the wait, and the
      // reopen played its sound to a dark screen.
      final l10n = await english();
      final wakelock = FakeWakelock.install();
      answers['a.test'] = noAnswer;
      await play(tester, _one);
      expect(wakelock.held, isTrue, reason: 'playing');

      await sendEvent(
        tester,
        snapshot(state: 'ended', position: 130000, duration: 5400000),
      );
      await settle(tester);
      await tester.pump(const Duration(seconds: 10));

      expect(find.text(l10n.playerReconnecting), findsOneWidget);
      expect(wakelock.held, isTrue, reason: 'recovery is waiting');

      await sendEvent(tester, snapshot(state: 'paused'));
    },
  );

  testWidgets(
    'the failed screen lets the display sleep, and Retry wakes it',
    variant: texturePlatform,
    (tester) async {
      final l10n = await english();
      final wakelock = FakeWakelock.install();
      answers['a.test'] = noAnswer;
      await pumpPlayer(
        tester,
        preloadedStreams: _one,
        overrides: [sourceCheckProvider.overrideWithValue(check)],
      );
      await settle(tester);

      // It never plays, and its server never answers: recovery waits, then
      // gives up.
      await fail(tester);
      for (
        var i = 0;
        i < 12 && find.text(l10n.playerStartupTryAgain).evaluate().isEmpty;
        i++
      ) {
        await tester.pump(const Duration(seconds: 5));
        await settle(tester);
      }
      expect(find.text(l10n.playerStartupTryAgain), findsOneWidget);
      expect(
        wakelock.held,
        isFalse,
        reason: 'nothing plays on the failed screen',
      );

      await tester.tap(find.text(l10n.playerStartupTryAgain));
      await settle(tester);
      expect(wakelock.held, isTrue, reason: 'Retry opens again');

      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'a live feed that drops reconnects 2 s later at the live start',
    variant: texturePlatform,
    (tester) async {
      final l10n = await english();
      const url = 'https://a.test/live/index.m3u8';
      await pumpPlayer(
        tester,
        item: MultimediaItem(
          title: 'Channel',
          url: url,
          posterUrl: '',
          contentType: MultimediaContentType.livestream,
          provider: 'Remote',
        ),
        videoUrl: url,
        overrides: [sourceCheckProvider.overrideWithValue(check)],
      );
      await sendFirstFrame(tester);
      await settle(tester);
      final before = played().length;

      await sendEvent(tester, snapshot(state: 'ended'));
      await settle(tester);
      expect(find.text(l10n.playerReconnecting), findsOneWidget);
      // Over its last picture, which this engine can keep.
      expect(find.byKey(openingOverlayKey), findsNothing);
      expect(loggedFailures(), ['falseEnd: live feed dropped repeatedly']);

      await tester.pump(const Duration(seconds: 2));
      await settle(tester);

      expect(played(), hasLength(before + 1));
      expect(played().last.at, isNull);

      await sendEvent(tester, snapshot(state: 'paused'));
    },
  );
}
