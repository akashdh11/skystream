/// A film whose server refuses the engine in mid-film. That goes on asking while
/// the picture plays what is loaded, and the app gets a new link ready for it.
library;

import 'dart:async';

import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter/foundation.dart' show TargetPlatform;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show Episode, MultimediaItem, StreamResult;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/features/player/application/link_reload_provider.dart';
import 'package:skystream/features/player/application/player_session.dart';
import 'package:skystream/features/player/application/source_check_provider.dart';
import 'package:skystream/features/player/data/player_platform_service.dart'
    show PlayerFormFactor;
import 'package:skystream/features/player/presentation/player_keys.dart';

import '../support/film_session.dart';
import '../support/neutral_player_harness.dart';
import '../support/player_finders.dart';
import '../vlc_screen_harness.dart';

StreamResult _link(String mirror, String age) => StreamResult(
  url: 'https://$mirror.test/film.mp4?at=$age',
  source: 'Mirror $mirror',
);
List<StreamResult> _list(String age) => [
  for (final mirror in const ['a', 'b']) _link(mirror, age),
];

const _at = Duration(minutes: 2);
const _s = Duration(seconds: 1);

void main() {
  late FakePlayerEngine engine;

  /// How whoever has the links was asked: quietly, or with somebody waiting.
  late List<String> asked;
  late FutureOr<List<StreamResult>?> Function({required bool quietly}) answer;

  setUp(() {
    installEngineMocks();
    FakeWakelock.install();
    engine = FakePlayerEngine();
    asked = [];
    answer = ({required quietly}) => _list('new');
  });
  tearDown(removeEngineMocks);

  Future<List<StreamResult>?> reload({
    required MultimediaItem item,
    required Episode? episode,
    required String videoUrl,
    required StreamResult playing,
    required bool quietly,
    required CallScope scope,
  }) async {
    asked.add(quietly ? 'quietly' : 'aloud');
    return answer(quietly: quietly);
  }

  final overrides = [
    sourceCheckProvider.overrideWithValue(answeringCheck),
    linkReloadProvider.overrideWithValue(reload),
  ];

  /// Stands at [at], with the film loaded for [ahead] more.
  Future<void> stands(
    WidgetTester tester, {
    Duration at = _at,
    Duration ahead = const Duration(seconds: 30),
    bool paused = false,
  }) => report(
    tester,
    engine,
    paused: paused,
    position: at,
    buffered: at + ahead,
  );

  Future<void> play(WidgetTester tester) async {
    await pumpPlayerOn(
      tester,
      engine,
      preloadedStreams: _list('old'),
      overrides: overrides,
    );
    await firstFrame(tester, engine);
    await stands(tester);
  }

  Future<void> refuse(WidgetTester tester, {bool goesOn = true}) async {
    engine.fail(FailureKind.expired, httpStatus: 403, recoverable: goesOn);
    await settle(tester);
  }

  Future<void> appIs(
    WidgetTester tester,
    List<AppLifecycleState> states,
  ) async {
    for (final state in states) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await settle(tester);
  }

  /// Plays for [seconds] from [from]. [grows] is how much more is loaded each
  /// second, of [ahead] at first.
  Future<Duration> plays(
    WidgetTester tester, {
    required int seconds,
    Duration from = _at,
    Duration ahead = const Duration(seconds: 30),
    Duration grows = Duration.zero,
  }) async {
    for (var s = 1; s <= seconds; s++) {
      await stands(tester, at: from + _s * s, ahead: ahead + (grows - _s) * s);
      await tester.pump(_s);
    }
    return from + _s * seconds;
  }

  testWidgets('the new link waits until 5 s are left', (tester) async {
    await play(tester);
    await refuse(tester);
    expect(asked, ['quietly']);
    final at = await plays(tester, seconds: 24);
    expect(opens(engine), hasLength(1));
    await plays(
      tester,
      seconds: 2,
      from: at,
      ahead: const Duration(seconds: 6),
    );
    expect(opens(engine), hasLength(2));
    expect(opens(engine).last, startsWith('open:${_link('a', 'new').url}@'));
    expect(asked, ['quietly']);
  }, variant: texturePlatform);

  testWidgets('an engine that can goes on from it without a stop', (
    tester,
  ) async {
    engine.canGoOn = true;
    await play(tester);
    await refuse(tester);
    expect(engine.calls, contains('goOnFrom:${_link('a', 'new').url}'));
    await plays(tester, seconds: 40, grows: _s);
    expect(opens(engine), hasLength(1));
    expect(find.byKey(PlayerKeys.startupView), findsNothing);

    // From there on it is what plays: its server has a refusal of its own, and
    // what opens again is the new one.
    answer = ({required quietly}) => _list('newest');
    engine.canGoOn = false;
    await refuse(tester);
    expect(asked, ['quietly', 'quietly']);
    engine.fail(FailureKind.network);
    await settle(tester);
    await tester.pump(const Duration(seconds: 2));
    await settle(tester);
    expect(opens(engine).last, isNot(contains('at=old')));
  }, variant: texturePlatform);

  testWidgets('one that is still finding out is waited for until the picture '
      'stands', (tester) async {
    final found = Completer<void>();
    engine
      ..canGoOn = true
      ..onGoOnFrom = () => found.future;
    await play(tester);
    await refuse(tester);
    await plays(tester, seconds: 27);
    expect(opens(engine), hasLength(1));
    found.complete();
    await settle(tester);
    await tester.pump(_s);
    expect(opens(engine), hasLength(1));
  }, variant: texturePlatform);

  for (final jumps in [false, true]) {
    testWidgets(
      'a server that lets the engine in again is heard${jumps ? ', also after '
                'a jump back' : ''}',
      variant: texturePlatform,
      (tester) async {
        await play(tester);
        await refuse(tester);
        expect(asked, hasLength(1));
        var from = _at;
        if (jumps) {
          from = const Duration(seconds: 30);
          unawaited(playerHooks(tester).debugPlayback.seekTo(from));
          await settle(tester);
        }
        await plays(
          tester,
          seconds: 60,
          from: from,
          ahead: Duration(seconds: jumps ? 10 : 30),
          grows: _s,
        );
        expect(opens(engine), hasLength(1));
        // The next refusal is another one, and the link that was got ready for
        // the last is still good. In ten minutes it isn't.
        const ahead = Duration(minutes: 11);
        from += _s * 60;
        await stands(tester, at: from, ahead: ahead);
        await refuse(tester);
        expect(asked, hasLength(1));
        await plays(tester, seconds: 600, from: from, ahead: ahead);
        expect(asked, ['quietly', 'quietly']);
        expect(opens(engine), hasLength(1));
      },
    );
  }

  testWidgets('the other source has its new link at once', (tester) async {
    await play(tester);
    await refuse(tester);
    expect(opens(engine), hasLength(1));
    playerHooks(tester).debugPickSource(1);
    await settle(tester);
    expect(opens(engine).last, startsWith('open:${_link('b', 'new').url}@'));
    expect(asked, ['quietly']);
  }, variant: texturePlatform);

  testWidgets(
    'a link that comes while nobody is at the film is offered to the engine as '
    'they are back',
    variant: TargetPlatformVariant.only(TargetPlatform.android),
    (tester) async {
      final given = Completer<List<StreamResult>?>();
      answer = ({required quietly}) => given.future;
      engine.canGoOn = true;
      await play(tester);
      await refuse(tester);
      await appIs(tester, const [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ]);
      given.complete(_list('new'));
      await settle(tester);
      final offer = 'goOnFrom:${_link('a', 'new').url}';
      expect(engine.calls, isNot(contains(offer)));
      await appIs(tester, const [
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]);
      expect(engine.calls.where((call) => call == offer), hasLength(1));
      expect(opens(engine), hasLength(1));
      expect(
        playerHooks(tester).debugSession.history.lastStreamUrl,
        _link('a', 'new').url,
        reason: 'it is what plays, and what is stored',
      );
    },
  );

  group('asked quietly, somebody had to pass a check first:', () {
    setUp(() => answer = ({required quietly}) => quietly ? null : _list('new'));

    testWidgets('nothing comes up over the film until it needs the link', (
      tester,
    ) async {
      await play(tester);
      await refuse(tester);
      final at = await plays(tester, seconds: 24);
      expect(asked, ['quietly']);
      await plays(
        tester,
        seconds: 2,
        from: at,
        ahead: const Duration(seconds: 6),
      );
      expect(asked, ['quietly', 'aloud']);
      expect(opens(engine).last, startsWith('open:${_link('a', 'new').url}@'));
    }, variant: texturePlatform);

    testWidgets('a server that refuses and lets in by turns has them asked '
        'twice in ten minutes', (tester) async {
      await play(tester);
      var at = _at;
      for (var times = 0; times < 4; times++) {
        await refuse(tester);
        at = await plays(tester, seconds: 60, from: at, grows: _s);
      }
      expect(asked, ['quietly', 'quietly']);
      // That takes nothing from who waits for it.
      await refuse(tester);
      await refuse(tester, goesOn: false);
      expect(asked, ['quietly', 'quietly', 'aloud']);
      expect(opens(engine).last, startsWith('open:${_link('a', 'new').url}@'));
    }, variant: texturePlatform);

    testWidgets('they are asked as the engine gives up, before another source '
        'has its turn', (tester) async {
      final given = Completer<List<StreamResult>?>();
      answer = ({required quietly}) => quietly ? given.future : _list('new');
      await play(tester);
      await refuse(tester);
      await refuse(tester, goesOn: false);
      expect(asked, ['quietly']);
      given.complete(null);
      await settle(tester);
      expect(asked, ['quietly', 'aloud']);
      expect(opens(engine).last, startsWith('open:${_link('a', 'new').url}@'));
    }, variant: texturePlatform);
  });

  testWidgets('a paused film asks for a new link once, and for a newer one as '
      'it plays on', (tester) async {
    await play(tester);
    await refuse(tester);
    unawaited(playerHooks(tester).debugPlayback.pause());
    await stands(tester, paused: true);
    for (var m = 0; m < 65; m++) {
      await tester.pump(const Duration(minutes: 1));
    }
    expect(asked, hasLength(1));
    unawaited(playerHooks(tester).debugPlayback.play());
    await stands(tester, at: _at + _s);
    await tester.pump(_s);
    await settle(tester);
    expect(asked, hasLength(2));
  }, variant: texturePlatform);

  testWidgets('the ended card stays under a refusal', (tester) async {
    await play(tester);
    const left = Duration(seconds: 20);
    await stands(
      tester,
      at: filmLength - left,
      ahead: left - const Duration(seconds: 2),
    );
    await refuse(tester);
    for (var s = 19; s >= 1; s--) {
      await stands(tester, at: filmLength - _s * s, ahead: _s * (s - 1));
      await tester.pump(_s);
    }
    engine.end();
    await settle(tester);
    final card = find.byKey(PlayerKeys.endedCard);
    expect(card, findsOneWidget);
    final before = opens(engine).length;
    await tester.pump(const Duration(minutes: 3));
    await settle(tester);
    expect(opens(engine), hasLength(before));
    expect(card, findsOneWidget);
  }, variant: texturePlatform);

  testWidgets(
    'what a person lets through behind a site check is what opens, where the '
    'film has a window of its own',
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
    (tester) async {
      final given = Completer<List<StreamResult>?>();
      answer = ({required quietly}) => quietly ? null : given.future;
      final film = FilmSession(
        PlayerFormFactor.desktop,
        links: _list('old'),
        capabilities: FakePlayerEngine.everything.copyWith(
          ownsWindow: true,
          controlsDrawnByEngine: true,
        ),
        overrides: overrides,
      )..make();
      engine = film.engine;
      film.session.start();
      await settle(tester);
      await firstFrame(tester, engine);
      await stands(tester);
      await refuse(tester);
      await stands(tester, ahead: const Duration(seconds: 4));
      await tester.pump(_s);
      expect(asked, ['quietly', 'aloud']);
      film.session.onCovered(covered: true);
      await settle(tester);
      expect(film.session.isHeld, isTrue);
      await tester.pump(const Duration(seconds: 30));
      film.session.onCovered(covered: false);
      await settle(tester);
      expect(opens(engine), hasLength(1), reason: 'the answer is on its way');
      given.complete(_list('new'));
      await settle(tester);
      final all = [...opens(engine)];
      await film.dispose(tester);
      expect(all, hasLength(2));
      expect(all.last, startsWith('open:${_link('a', 'new').url}@'));
      expect(asked, ['quietly', 'aloud']);
    },
  );
}
