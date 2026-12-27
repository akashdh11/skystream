/// A link whose token runs out while its film plays: the player asks for the
/// same mirror again and goes on where it was.
library;

import 'dart:async';

import 'package:flutter/foundation.dart' show TargetPlatform;
import 'package:flutter/widgets.dart'
    show AppLifecycleState, Locale, Navigator, PageRouteBuilder, SizedBox;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart' show Scaffold;
import 'package:riverpod_annotation/riverpod_annotation.dart' show Override;
import 'package:sky_core/sky_core.dart'
    show
        Episode,
        MultimediaContentType,
        MultimediaItem,
        StreamResult,
        kTmdbItemSource;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/common/sources/episode_links.dart';
import 'package:skystream/core/services/download_service.dart';
import 'package:skystream/features/player/application/engine_choices.dart';
import 'package:skystream/features/player/application/link_reload_provider.dart';
import 'package:skystream/features/player/application/player_notice.dart';
import 'package:skystream/features/player/application/player_session.dart';
import 'package:skystream/features/player/application/player_view_state.dart';
import 'package:skystream/features/player/application/source_check_provider.dart';
import 'package:skystream/features/player/domain/playback_recovery.dart';
import 'package:skystream/features/player/domain/qoe_log.dart';
import 'package:skystream/features/player/domain/recovery_policy.dart'
    show RecoveryLimits;
import 'package:skystream/features/player/domain/source_check.dart';
import 'package:skystream/features/player/domain/stream_resolver.dart';
import 'package:skystream/features/player/presentation/player_keys.dart';
import 'package:skystream/features/player/presentation/screen/player_screen.dart';
import 'package:skystream/features/player/presentation/view_models/player_stops.dart';
import 'package:skystream/features/settings/presentation/player_settings_provider.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../../support/fake_episode_links.dart';
import '../support/neutral_player_harness.dart';
import '../support/player_finders.dart';
import '../vlc_screen_harness.dart';

/// The link of [mirror], as it was given at [age].
StreamResult _link(String mirror, String age) => StreamResult(
  url: 'https://$mirror.test/film.mp4?at=$age',
  source: 'Mirror $mirror',
);

/// A provider's answer: five mirrors, of which the player checks the first.
List<StreamResult> _list(String age) => [
  for (final mirror in const ['a', 'b', 'c', 'd', 'e']) _link(mirror, age),
];

/// What the engine is told for [mirror]'s link of [age].
String _open(String mirror, String age, [String at = '120000']) =>
    'open:https://$mirror.test/film.mp4?at=$age@$at';

/// Where the film stands when its link runs out.
const _at = Duration(minutes: 2);

/// A link that nobody would ask for again, whatever its server says.
const _file = StreamResult(url: '/films/film.mkv', source: 'File');
const _torrent = StreamResult(
  url: 'http://127.0.0.1:8090/stream?link=abc&index=2&play',
  source: 'Torrent (film.mkv)',
);

/// A check of recovery's that finds the link refused.
Future<CheckResult> _refusedCheck(StreamResult _) async => const CheckResult(
  kind: CheckClass.gone,
  outcome: ProbeOutcome.unhealthy,
  status: 403,
);

/// A film that has played is asked for again as long as this, before one that
/// its server refuses is given up ([RecoveryLimits.refusedChecks]).
final Duration _refusedFor = const RecoveryLimits().refusedChecks.reduce(
  (all, one) => all + one,
);

/// Until that is over.
Future<void> _waitRefused(WidgetTester tester) async {
  for (var s = 0; s <= _refusedFor.inSeconds; s++) {
    await tester.pump(const Duration(seconds: 1));
  }
  await settle(tester);
}

/// A check of recovery's that finds a certificate nobody can trust.
Future<CheckResult> _notSafeCheck(StreamResult _) async => const CheckResult(
  kind: CheckClass.network,
  outcome: ProbeOutcome.unhealthy,
  fault: NetworkFault.certificate,
);

/// A check of recovery's that a site's check comes in the way of.
Future<CheckResult> _siteCheck(StreamResult _) async => const CheckResult(
  kind: CheckClass.gone,
  outcome: ProbeOutcome.unhealthy,
  status: 503,
);

final _channel = MultimediaItem(
  title: 'Channel',
  url: 'https://example.com/channel',
  posterUrl: '',
  contentType: MultimediaContentType.livestream,
);

/// A film whose links are looked for, not handed over.
final _film = MultimediaItem(
  title: 'Film',
  url: 'tmdb:movie:1',
  posterUrl: '',
  source: kTmdbItemSource,
  tmdbId: 1,
);

/// Whoever has the links, as the player asks once more.
final class _Links {
  final asked = <StreamResult>[];
  final scopes = <CallScope>[];
  FutureOr<List<StreamResult>?> Function() answer = () => _list('new');

  Future<List<StreamResult>?> reload({
    required MultimediaItem item,
    required Episode? episode,
    required String videoUrl,
    required StreamResult playing,
    required bool quietly,
    required CallScope scope,
  }) async {
    asked.add(playing);
    scopes.add(scope);
    return answer();
  }
}

void main() {
  late FakePlayerEngine engine;
  late _Links links;

  /// The addresses that are refused by their servers, as a check hears it. Any
  /// other plays.
  late Set<String> refused;

  /// Those for which a site's check comes instead, by a server that calls itself
  /// busy.
  late Set<String> guarded;

  /// What an answer of a server waits for.
  late Future<void> Function(Uri uri) wait;

  late FakeWakelock wakelock;

  setUp(() {
    installEngineMocks();
    wakelock = FakeWakelock.install();
    engine = FakePlayerEngine();
    links = _Links();
    refused = {};
    guarded = {};
    wait = (_) async {};
  });
  tearDown(removeEngineMocks);

  /// A test in which the mirrors' servers answer.
  void onScreen(
    String description,
    Future<void> Function(WidgetTester) body, {
    TargetPlatformVariant? on,
  }) => testWidgets(
    description,
    variant: on ?? texturePlatform,
    (tester) => http.runWithClient(
      () => body(tester),
      () => MockClient((request) async {
        await wait(request.url);
        if (guarded.contains('${request.url}')) {
          return http.Response(
            '',
            429,
            headers: const {'x-vercel-mitigated': 'challenge'},
          );
        }
        return http.Response(
          '',
          refused.contains('${request.url}') ? 403 : 206,
          headers: const {
            'content-type': 'video/mp4',
            'content-range': 'bytes 0-0/1000',
          },
        );
      }),
    ),
  );

  Future<void> open(
    WidgetTester tester, {
    List<StreamResult>? sources,
    Future<CheckResult> Function(StreamResult) check = goneCheck,
    MultimediaItem? item,
    Episode? episode,
    bool pushed = false,
    PlayerSettings settings = const PlayerSettings(),
    List<Override> overrides = const [],
  }) => pumpPlayerOn(
    tester,
    engine,
    preloadedStreams: sources ?? _list('old'),
    item: item,
    episode: episode,
    videoUrl: episode?.url,
    pushed: pushed,
    settings: settings,
    overrides: [
      sourceCheckProvider.overrideWithValue(check),
      linkReloadProvider.overrideWithValue(links.reload),
      ...overrides,
    ],
  );

  /// What is open shows its picture and stands at [_at].
  Future<void> toTwoMinutes(WidgetTester tester) async {
    await firstFrame(tester, engine);
    await report(tester, engine, position: _at);
  }

  /// The first mirror, playing at [_at].
  Future<void> play(
    WidgetTester tester, {
    List<StreamResult>? sources,
    Future<CheckResult> Function(StreamResult) check = goneCheck,
    bool pushed = false,
    PlayerSettings settings = const PlayerSettings(),
    List<Override> overrides = const [],
  }) async {
    await open(
      tester,
      sources: sources,
      check: check,
      pushed: pushed,
      settings: settings,
      overrides: overrides,
    );
    await toTwoMinutes(tester);
  }

  /// The picture stands still at [_at].
  Future<void> stand(WidgetTester tester) => report(
    tester,
    engine,
    state: PlaybackState.buffering,
    position: _at,
    buffered: _at,
  );

  /// The server refuses what plays, and the engine says so. One that hasn't
  /// played is [gone]: after a plain refusal it would first be asked for through
  /// the proxy, under another name.
  Future<void> expire(WidgetTester tester, {bool gone = false}) async {
    engine.fail(FailureKind.expired, httpStatus: gone ? 410 : 403);
    await settle(tester);
  }

  /// Makes the links wait for the future of what it returns.
  Completer<List<StreamResult>?> held() {
    final answer = Completer<List<StreamResult>?>();
    links.answer = () => answer.future;
    return answer;
  }

  List<String> shown(WidgetTester tester) => [
    for (final link in playerHooks(tester).debugPanelData.value.sources)
      link.url.split('at=').last,
  ];

  onScreen('an expired link is asked for again and goes on where it was', (
    tester,
  ) async {
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    final wakelock = FakeWakelock.install();
    await play(tester);
    final answer = held();
    await expire(tester);

    expect(links.asked.map((link) => link.url), [_link('a', 'old').url]);
    expect(find.byKey(openingOverlayKey), findsNothing);
    expect(find.text(l10n.playerReconnecting), findsOneWidget);
    expect(find.byKey(PlayerKeys.controls), findsOneWidget);
    expect(opens(engine), hasLength(1));
    expect(wakelock.held, isTrue);

    answer.complete(_list('new'));
    await settle(tester);
    expect(opens(engine), [_open('a', 'old', '0'), _open('a', 'new')]);
    expect(
      QoeLog.latest!.events
          .lastWhere((event) => event.kind == QoeEventKind.open)
          .fields['reason'],
      'refresh',
    );
    await firstFrame(tester, engine);
    expect(find.byKey(openingOverlayKey), findsNothing);
    expect(find.text(l10n.playerReconnecting), findsNothing);
  });

  onScreen('the other mirrors get their fresh addresses too', (tester) async {
    await play(tester);
    await expire(tester);
    expect(shown(tester), List.filled(5, 'new'));
    await toTwoMinutes(tester);

    engine.fail(FailureKind.source);
    await settle(tester);
    expect(opens(engine).last, _open('b', 'new'));
    expect(links.asked, hasLength(1));
  });

  onScreen('a film that is refused in its middle, and with a new link too, is '
      'asked for again at its place under the bars', (tester) async {
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    var isRefused = true;
    await play(
      tester,
      check: (link) => isRefused ? _refusedCheck(link) : answeringCheck(link),
    );
    await expire(tester);
    expect(opens(engine).last, _open('a', 'new'));
    // It comes from the same server.
    await expire(tester);
    for (var s = 0; s < 40; s++) {
      expect(find.byKey(openingOverlayKey), findsNothing);
      expect(find.byKey(PlayerKeys.controls), findsOneWidget);
      expect(find.text(l10n.playerReconnecting), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
    }
    expect(opens(engine), hasLength(2));

    isRefused = false;
    await tester.pump(const Duration(seconds: 15));
    await settle(tester);
    expect(opens(engine).skip(2), [_open('a', 'new')]);
    expect(links.asked, hasLength(1));
    await firstFrame(tester, engine);
    expect(find.byKey(openingOverlayKey), findsNothing);
    expect(find.text(l10n.playerReconnecting), findsNothing);
  });

  onScreen('a third expiry inside ten minutes goes to the next mirror', (
    tester,
  ) async {
    await play(tester);
    for (final age in ['1', '2']) {
      links.answer = () => _list(age);
      await expire(tester);
      expect(opens(engine).last, _open('a', age));
      await toTwoMinutes(tester);
    }
    await expire(tester);
    await waitGone(tester);
    expect(links.asked, hasLength(2));
    expect(opens(engine).last, _open('b', '2'));

    // The next one has asks of its own.
    await toTwoMinutes(tester);
    await expire(tester);
    expect(links.asked.last.url, _link('b', '2').url);
  });

  onScreen('a channel is not reopened at a place', (tester) async {
    await open(tester, item: _channel);
    await firstFrame(tester, engine);
    await report(
      tester,
      engine,
      position: _at,
      window: (Duration.zero, const Duration(minutes: 3)),
    );
    await expire(tester);
    expect(opens(engine).last, _open('a', 'new', 'default'));
  });

  onScreen('nor a film whose link its engine has called live, at its new '
      'address', (tester) async {
    await open(tester);
    expect(opens(engine).single, _open('a', 'old', '0'));
    await firstFrame(tester, engine);
    await report(
      tester,
      engine,
      position: _at,
      window: (Duration.zero, const Duration(minutes: 3)),
    );
    await expire(tester);
    expect(opens(engine).last, _open('a', 'new', 'default'));
    expect((engine.lastSource! as RemoteSource).isLiveHint, isTrue);
  });

  onScreen('a channel whose link has run out goes on without its controls', (
    tester,
  ) async {
    Future<void> plays(int seconds) async {
      for (var s = 0; s < seconds; s++) {
        await report(
          tester,
          engine,
          position: _at + Duration(seconds: s),
          window: (Duration.zero, Duration(minutes: 3, seconds: s)),
        );
        await tester.pump(const Duration(seconds: 1));
      }
      await settle(tester);
    }

    await open(tester, item: _channel);
    await firstFrame(tester, engine);
    expect(chromeShown(tester), isTrue);
    await plays(8);
    expect(chromeShown(tester), isFalse);
    await expire(tester);
    expect(opens(engine), hasLength(2));
    await plays(2);
    expect(playerHooks(tester).debugSession.stage, PlayerStage.playing);
    expect(chromeShown(tester), isFalse);
  });

  group('a viewer', () {
    onScreen('who had paused finds it paused', (tester) async {
      await play(tester);
      await playerHooks(tester).debugPlayback.pause();
      await report(tester, engine, paused: true, position: _at);
      await expire(tester);
      expect(opens(engine).last, '${_open('a', 'new')}:paused');
    });

    onScreen('who pauses while the link is asked for finds it paused, and who '
        'then plays finds it playing', (tester) async {
      await play(tester);
      var answer = held();
      await expire(tester);
      await playerHooks(tester).debugPlayback.pause();
      answer.complete(_list('1'));
      await settle(tester);
      expect(opens(engine).last, '${_open('a', '1')}:paused');

      await toTwoMinutes(tester);
      answer = held();
      await expire(tester);
      await playerHooks(tester).debugPlayback.pause();
      playerHooks(tester).debugSession.play();
      await settle(tester);
      expect(opens(engine), hasLength(2), reason: 'not the old link again');
      answer.complete(_list('2'));
      await settle(tester);
      expect(opens(engine).last, _open('a', '2'));
    });

    onScreen('hears the track they picked, though it names no language', (
      tester,
    ) async {
      TrackInfo audio(String id, String language, {bool on = false}) =>
          TrackInfo(
            ref: TrackRef(TrackType.audio, id),
            label: '',
            language: language,
            selected: on,
          );
      // The setting's language would go on wherever their own pick can't be
      // told.
      await play(
        tester,
        settings: const PlayerSettings(preferredAudioLanguage: 'hi'),
      );
      engine.setTracks([audio('a1', 'hi', on: true), audio('a2', '')]);
      await settle(tester);
      await playerHooks(tester).debugSession.trackActions
          .selectAudio(audio('a2', ''));
      engine.setTracks([audio('a1', 'hi'), audio('a2', '', on: true)]);
      await settle(tester);

      await expire(tester);
      engine.calls.clear();
      engine.setTracks([audio('a1', 'hi', on: true), audio('a2', '')]);
      await toTwoMinutes(tester);
      await settle(tester);
      expect(engine.calls.where((call) => call.startsWith('track:audio')), [
        'track:audio:a2',
      ]);
    });
  });

  group(
    'an expired pick is asked for again, not given up for the one before:',
    () {
      onScreen('one that was checked', (tester) async {
        // The first is dead, so the others were checked as well.
        refused = {_link('a', 'old').url};
        await open(tester);
        await toTwoMinutes(tester);
        playerHooks(tester).debugPickSource(2);
        await settle(tester);
        await expire(tester, gone: true);
        expect(opens(engine).last, _open('c', 'new'));
        expect(links.asked, hasLength(1));
      });

      for (final (name, engineFirst) in const [
        ("one that wasn't, with the engine's word first", true),
        ("one that wasn't, with the check's word first", false),
      ]) {
        onScreen(name, (tester) async {
          await play(tester);
          final old = _link('c', 'old').url;
          refused = {old};
          final server = Completer<void>();
          wait = (uri) async => '$uri' == old ? server.future : null;
          final answer = held();
          playerHooks(tester).debugPickSource(2);
          await settle(tester);
          expect(opens(engine).last, _open('c', 'old'));

          if (engineFirst) {
            await expire(tester, gone: true);
            server.complete();
            await settle(tester);
          } else {
            server.complete();
            await settle(tester);
            expect(links.asked, hasLength(1), reason: 'by the check alone');
            await expire(tester, gone: true);
          }
          expect(links.asked.map((link) => link.url), [old]);
          expect(opens(engine), hasLength(2));

          answer.complete(_list('new'));
          await settle(tester);
          expect(opens(engine).last, _open('c', 'new'));
          expect(opens(engine), hasLength(3));
        });
      }

      onScreen("and the one before comes back when nobody has a new link, "
          "whoever's word was first", (tester) async {
        await play(tester);
        refused = {_link('c', 'old').url};
        links.answer = () => null;
        playerHooks(tester).debugPickSource(2);
        await settle(tester);
        expect(links.asked, hasLength(1));
        expect(opens(engine).last, _open('a', 'old'));
      });

      onScreen('unless its picture comes after all', (tester) async {
        await play(tester);
        refused = {_link('c', 'old').url};
        final answer = held();
        playerHooks(tester).debugPickSource(2);
        await settle(tester);
        expect(links.asked, hasLength(1));

        await firstFrame(tester, engine);
        expect(links.scopes.single.isCancelled, isTrue);
        expect(find.byKey(openingOverlayKey), findsNothing);
        answer.complete(_list('new'));
        await settle(tester);
        expect(opens(engine), hasLength(2));
      });
    },
  );

  group('the next mirror opens', () {
    for (final (name, answer) in <(String, List<StreamResult>? Function())>[
      ('when nobody can be asked', () => null),
      ('when none of the answer is this one', () => [_link('f', 'new')]),
      ('when it is the same address again', () => _list('old')),
      ('when the ask fails', () => throw StateError('site down')),
    ]) {
      onScreen(name, (tester) async {
        await play(tester);
        links.answer = answer;
        await expire(tester);
        expect(links.asked, hasLength(1));
        expect(opens(engine), hasLength(1));
        await waitGone(tester);
        expect(opens(engine).last, _open('b', 'old'));
      });
    }

    onScreen('when 20 s have gone by without an answer', (tester) async {
      await play(tester);
      final answer = held();
      await expire(tester);
      await tester.pump(const Duration(seconds: 19));
      expect(opens(engine), hasLength(1));
      await tester.pump(const Duration(seconds: 1));
      await settle(tester);
      expect(links.scopes.single.isCancelled, isTrue);
      await waitGone(tester);
      expect(opens(engine).last, _open('b', 'old'));

      answer.complete(_list('new'));
      await settle(tester);
      expect(opens(engine), hasLength(2));
    });

    onScreen('and the time runs behind the options of the player itself', (
      tester,
    ) async {
      await play(tester);
      await revealPlayerControls(tester);
      await tester.tap(playerButton(PlayerStop.options));
      await settle(tester);
      expect(find.byKey(PlayerKeys.panel), findsOneWidget);
      held();
      await expire(tester);
      await tester.pump(const Duration(seconds: 20));
      await settle(tester);
      expect(links.scopes.single.isCancelled, isTrue);
      await waitGone(tester);
      expect(opens(engine).last, _open('b', 'old'));
    });

    onScreen('and no second runs while a page of the app is in front of the '
        'player', (tester) async {
      await play(tester);
      held();
      await expire(tester);
      final hooks = playerHooks(tester);
      await tester.pump(const Duration(seconds: 10));

      // Such as a site's check, which takes a person as long as it takes.
      final navigator = Navigator.of(tester.element(find.byType(Scaffold)));
      final built = hooks.debugBuildCount;
      unawaited(
        navigator.push<void>(
          PageRouteBuilder(
            opaque: false,
            pageBuilder: (_, _, _) => const SizedBox(),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(minutes: 2));
      expect(links.scopes.single.isCancelled, isFalse);
      expect(hooks.debugBuildCount, built);

      navigator.pop();
      await tester.pump();
      await tester.pump(const Duration(seconds: 8));
      expect(opens(engine), hasLength(1));
      await tester.pump(const Duration(seconds: 2));
      await settle(tester);
      expect(links.scopes.single.isCancelled, isTrue);
      await waitGone(tester);
      expect(opens(engine).last, _open('b', 'old'));
    });

    onScreen('unless the answer comes behind such a page, one that was there '
        'before the ask', (tester) async {
      await play(tester);
      final answer = held();
      final session = playerHooks(tester).debugSession;
      session.onCovered(covered: true);
      await expire(tester);
      await tester.pump(const Duration(minutes: 2));
      expect(opens(engine), hasLength(1));

      answer.complete(_list('new'));
      await settle(tester);
      expect(opens(engine).last, _open('a', 'new'));
      await toTwoMinutes(tester);
      session.onCovered(covered: false);
      await tester.pump(const Duration(seconds: 21));
      expect(opens(engine), hasLength(2));
    });

    onScreen('at its fresh address, when that is all that came', (
      tester,
    ) async {
      await play(tester);
      links.answer = () => [_link('b', 'new')];
      await expire(tester);
      await waitGone(tester);
      expect(opens(engine).last, _open('b', 'new'));
      expect(shown(tester), ['old', 'new', 'old', 'old', 'old']);
    });

    onScreen('unless the server answers the old link after all', (
      tester,
    ) async {
      await play(tester, check: answeringCheck);
      links.answer = () => null;
      await expire(tester);
      await tester.pump(const Duration(seconds: 2));
      await settle(tester);
      expect(opens(engine).last, _open('a', 'old'));
    });
  });

  onScreen(
    'Retry goes to the edge of what was live, also at the address it has '
    'then',
    (tester) async {
      final found = FakeEpisodeLinks(_list('old'));
      await pumpPlayerOn(
        tester,
        engine,
        item: _film,
        videoUrl: _film.url,
        overrides: [
          sourceCheckProvider.overrideWithValue(goneCheck),
          episodeLinksProvider.overrideWithValue(found),
        ],
      );
      await firstFrame(tester, engine);
      await report(
        tester,
        engine,
        position: _at,
        window: (Duration.zero, const Duration(minutes: 3)),
      );
      found.onFind = (_, _) => _list('new');
      playerHooks(tester).debugSession.retry();
      await settle(tester);
      expect(opens(engine).last, _open('a', 'new', 'default'));
      expect((engine.lastSource! as RemoteSource).isLiveHint, isTrue);
    },
  );

  for (final (name, again) in <(String, void Function(PlayerSession))>[
    ('Retry', (session) => session.retry()),
    ('Start over', (session) => session.startOver()),
  ]) {
    onScreen('the sound picked on a source goes on again after $name, under '
        'the address it has then', (tester) async {
      final found = FakeEpisodeLinks(_list('old'));
      await pumpPlayerOn(
        tester,
        engine,
        item: _film,
        videoUrl: _film.url,
        overrides: [
          sourceCheckProvider.overrideWithValue(goneCheck),
          episodeLinksProvider.overrideWithValue(found),
        ],
      );
      Future<void> list() async {
        await toTwoMinutes(tester);
        engine.setTracks([
          for (final id in const ['1', '2'])
            TrackInfo(
              ref: TrackRef(TrackType.audio, id),
              label: 'Track $id',
              selected: id == '1',
            ),
        ]);
        await settle(tester);
      }

      await list();
      final session = playerHooks(tester).debugSession;
      await session.trackActions.selectAudio(engine.tracks.last);
      await settle(tester);
      found.onFind = (_, _) => _list('new');
      again(session);
      await settle(tester);
      expect(opens(engine).last, startsWith('open:${_link('a', 'new').url}'));
      engine.calls.clear();
      await list();
      expect(engine.calls, contains('track:audio:2'));
    });
  }

  group('is not asked for again:', () {
    onScreen('a source refused before its first picture, from links just asked '
        'for', (tester) async {
      final found = FakeEpisodeLinks(_list('old'));
      await pumpPlayerOn(
        tester,
        engine,
        item: _film,
        videoUrl: _film.url,
        overrides: [
          sourceCheckProvider.overrideWithValue(goneCheck),
          episodeLinksProvider.overrideWithValue(found),
        ],
      );
      expect(found.calls, hasLength(1));
      await expire(tester, gone: true);
      expect(found.calls, hasLength(1));
      expect(opens(engine).last, _open('b', 'old', '0'));

      // The next one plays, and then runs out.
      await toTwoMinutes(tester);
      found.onFind = (_, _) => _list('new');
      await expire(tester);
      expect(found.calls, hasLength(2));
      expect(found.calls.last.playing!.url, _link('b', 'old').url);
      expect(opens(engine).last, _open('b', 'new'));
    });

    onScreen('one that debrid made a moment ago', (tester) async {
      await pumpPlayerOn(
        tester,
        engine,
        item: _film,
        videoUrl: _film.url,
        overrides: [
          sourceCheckProvider.overrideWithValue(goneCheck),
          linkReloadProvider.overrideWithValue(links.reload),
          episodeLinksProvider.overrideWithValue(
            FakeEpisodeLinks([
              _link('a', 'old').copyWith(
                madeFrom: (magnet: 'magnet:?xt=urn:btih:ab', filename: null),
              ),
              _link('b', 'old'),
            ]),
          ),
        ],
      );
      await expire(tester, gone: true);
      expect(links.asked, isEmpty);
      expect(opens(engine).last, _open('b', 'old', '0'));
    });

    onScreen('one whose fresh link the server refuses too', (tester) async {
      await play(tester);
      refused = {for (final link in _list('new')) link.url};
      await expire(tester);
      expect(opens(engine).last, _open('a', 'new'));
      await expire(tester);
      await waitGone(tester);
      expect(opens(engine).last, _open('b', 'new'));
      await expire(tester, gone: true);
      expect(links.asked, hasLength(1));
    });

    for (final link in const [_torrent, _file]) {
      onScreen('${link.source}, which never runs out', (tester) async {
        await play(tester, sources: [link, _link('b', 'old')]);
        await expire(tester);
        // Recovery opens it again by itself, as after any failure.
        await tester.pump(const Duration(seconds: 2));
        await settle(tester);
        expect(opens(engine), hasLength(2));
        expect(opens(engine).last, isNot(contains('b.test')));
        expect(links.asked, isEmpty);
      });
    }
  });

  group("a refusal that recovery's own check finds", () {
    Future<void> breakOff(
      WidgetTester tester, {
      Future<CheckResult> Function(StreamResult) check = _refusedCheck,
    }) async {
      await play(tester, check: check);
      engine.fail(FailureKind.network);
      await settle(tester);
      expect(links.asked, hasLength(1));
    }

    onScreen('is asked about as well', (tester) async {
      await breakOff(tester);
      expect(opens(engine).last, _open('a', 'new'));
    });

    onScreen("is asked about too where it is a site's check", (tester) async {
      await breakOff(tester, check: _siteCheck);
      expect(opens(engine).last, _open('a', 'new'));
    });

    onScreen('goes on to the next mirror when nothing comes of it', (
      tester,
    ) async {
      links.answer = () => null;
      await breakOff(tester);
      expect(opens(engine), hasLength(1), reason: 'it may be let in again');
      await _waitRefused(tester);
      expect(opens(engine).last, _open('b', 'old'));
      expect(links.asked, hasLength(1));
    });
  });

  group('a link that is given up says why:', () {
    const expired = LinkGoneFailure('HTTP 403', notRenewed: true);

    PlayerStartupModel said(WidgetTester tester) =>
        playerHooks(tester).debugSession.viewState.value.startup;

    onScreen('it has expired, and there was no new one', (tester) async {
      await play(tester);
      links.answer = () => const [];
      await expire(tester);
      await waitGone(tester);
      expect(opens(engine).last, _open('b', 'old'));
      expect(said(tester).failures, {0: expired});
    });

    onScreen('it is gone, where nobody could be asked for another', (
      tester,
    ) async {
      await play(tester);
      links.answer = () => null;
      await expire(tester);
      await waitGone(tester);
      expect(opens(engine).last, _open('b', 'old'));
      expect(said(tester).failures, {0: const LinkGoneFailure('HTTP 403')});
    });

    onScreen("it has expired, by the check's word alone", (tester) async {
      links.answer = () => const [];
      await play(tester, check: _refusedCheck);
      engine.fail(FailureKind.network);
      await _waitRefused(tester);
      expect(opens(engine).last, _open('b', 'old'));
      expect(said(tester).failures, {
        0: const LinkGoneFailure('network', notRenewed: true),
      });
    });

    onScreen('it has expired, by the word of the check as it opens', (
      tester,
    ) async {
      links.answer = () => const [];
      await play(tester);
      refused = {_link('c', 'old').url};
      playerHooks(tester).debugPickSource(2);
      await settle(tester);
      expect(opens(engine).last, _open('a', 'old'));
      expect(said(tester).failures, {2: expired});
    });

    onScreen("it is behind a site's check, by the word of the check as it "
        'opens', (tester) async {
      links.answer = () => const [];
      await play(tester);
      guarded = {_link('c', 'old').url};
      playerHooks(tester).debugPickSource(2);
      await settle(tester);
      expect(links.asked, hasLength(1));
      expect(opens(engine).last, _open('a', 'old'));
      expect(said(tester).failures, {
        2: const LinkGoneFailure('HTTP 429', notRenewed: true),
      });
    });

    onScreen('it is gone, and a new link is asked for then too', (
      tester,
    ) async {
      links.answer = () => null;
      await play(tester);
      engine.fail(FailureKind.network);
      await settle(tester);
      expect(links.asked, hasLength(1));
      await waitGone(tester);
      expect(opens(engine).last, _open('b', 'old'));
      expect(said(tester).failures, {0: const LinkGoneFailure('network')});
    });

    onScreen('it is gone, where all that was seen is a picture that stands', (
      tester,
    ) async {
      links.answer = () => null;
      await play(tester);
      for (var s = 0; s < 60 && opens(engine).length == 1; s++) {
        await stand(tester);
        await tester.pump(const Duration(seconds: 1));
      }
      expect(opens(engine).last, _open('b', 'old'));
      expect(said(tester).failures, {
        0: LinkGoneFailure(const StoppedRespondingFailure().code),
      });
    });

    onScreen('it is gone, of a channel that has dropped', (tester) async {
      links.answer = () => null;
      await open(tester, item: _channel);
      await firstFrame(tester, engine);
      await report(
        tester,
        engine,
        state: PlaybackState.ended,
        position: _at,
        window: (Duration.zero, const Duration(minutes: 3)),
      );
      await settle(tester);
      await waitGone(tester);
      expect(opens(engine).last, startsWith('open:https://b.test'));
      expect(said(tester).failures, {
        0: LinkGoneFailure(const LiveFeedDroppedFailure().code),
      });
    });

    onScreen('nobody can trust its certificate, and the page that comes when '
        'that is so of every one says it as well', (tester) async {
      final l10n = await AppLocalizations.delegate.load(const Locale('en'));
      await open(tester, check: _notSafeCheck);
      for (final (row, mirror) in const ['a', 'b', 'c', 'd', 'e'].indexed) {
        expect(opens(engine).last, startsWith('open:https://$mirror.test'));
        engine.fail(FailureKind.network);
        await settle(tester);
        expect(said(tester).failures[row], const NotSafeFailure());
      }
      expect(
        find.textContaining(
          l10n.playerNoSourcesPlayableWithReason(5, l10n.playerReasonNotSafe),
        ),
        findsOneWidget,
      );
      expect(links.asked, isEmpty);
    });

    // A host whose name leads nowhere, say.
    onScreen('that nobody answered, and not only that it failed', (
      tester,
    ) async {
      await open(
        tester,
        check: (_) async => const CheckResult(
          kind: CheckClass.network,
          outcome: ProbeOutcome.unhealthy,
          fault: NetworkFault.other,
        ),
      );
      for (var i = 0; i < 8 && said(tester).failures.isEmpty; i++) {
        engine.fail(FailureKind.network);
        await settle(tester);
        await tester.pump(const Duration(seconds: 10));
      }
      expect(said(tester).failures, {0: const NoAnswerFailure()});
    });

    onScreen("not that it is gone, where the check's refusal proves nothing", (
      tester,
    ) async {
      // As for a link that only its extension can read.
      await open(
        tester,
        check: (_) async => const CheckResult(
          kind: CheckClass.answers,
          outcome: ProbeOutcome.healthy,
          status: 403,
        ),
      );
      for (var i = 0; i < 8 && said(tester).failures.isEmpty; i++) {
        engine.fail(FailureKind.network);
        await settle(tester);
        await tester.pump(const Duration(seconds: 10));
      }
      expect(said(tester).failures, {
        0: const EngineErrorFailure.ofThePort('network'),
      });
    });

    for (final (kind, why) in const [
      (FailureKind.decoder, UndecodableFailure('decoder')),
      (FailureKind.source, EngineErrorFailure.ofThePort('source')),
    ]) {
      onScreen('something else, once the server has answered after all '
          '(${kind.name})', (tester) async {
        await play(tester, check: answeringCheck);
        links.answer = () => const [];
        await expire(tester);
        await tester.pump(const Duration(seconds: 2));
        await settle(tester);
        expect(opens(engine).last, _open('a', 'old'));
        engine.fail(kind);
        await settle(tester);
        expect(opens(engine).last, startsWith('open:https://b.test'));
        expect(said(tester).failures, {0: why});
      });
    }

    onScreen('nothing any more, once the next one brings it a new address', (
      tester,
    ) async {
      await play(tester);
      links.answer = () => const [];
      await expire(tester);
      await waitGone(tester);
      expect(said(tester).failedRows, {0});
      await toTwoMinutes(tester);
      links.answer = () => _list('new');
      await expire(tester);
      expect(opens(engine).last, _open('b', 'new'));
      expect(said(tester).failures, isEmpty);
      expect(said(tester).failedRows, isEmpty, reason: 'nobody has tried it');

      // So it has its turn again.
      for (final next in const ['c', 'd', 'e', 'a']) {
        engine.fail(FailureKind.source);
        await settle(tester);
        expect(opens(engine).last, _open(next, 'new'));
      }
    });

    onScreen('that it is gone, when its server refuses it for good after it '
        'has played again', (tester) async {
      await play(tester, check: answeringCheck);
      links.answer = () => const [];
      await expire(tester);
      await tester.pump(const Duration(seconds: 2));
      await settle(tester);
      expect(opens(engine).last, _open('a', 'old'));
      await toTwoMinutes(tester);
      // Its extension has gone meanwhile.
      links.answer = () => null;
      for (var i = 0; i < 8 && said(tester).failures.isEmpty; i++) {
        await expire(tester);
        await tester.pump(const Duration(seconds: 10));
      }
      expect(said(tester).failures, {0: const LinkGoneFailure('HTTP 403')});
    });
  });

  group('a link that runs out while the engine tries again by itself', () {
    /// The picture stands at [_at], and the engine says that it tries again.
    Future<void> breakOff(
      WidgetTester tester, {
      required Future<CheckResult> Function(StreamResult) check,
    }) async {
      await play(tester, check: check);
      engine.fail(FailureKind.network, recoverable: true);
      await stand(tester);
    }

    onScreen("is asked for at the engine's last word", (tester) async {
      await breakOff(tester, check: answeringCheck);
      await tester.pump(const Duration(seconds: 5));
      expect(links.asked, isEmpty);
      await expire(tester);
      expect(links.asked, hasLength(1));
      expect(opens(engine).last, _open('a', 'new'));
    });

    /// The server refuses the engine, which plays on over [ahead] of the film
    /// that is loaded and asks for the rest again by itself.
    Future<void> isRefused(
      WidgetTester tester, {
      Duration ahead = const Duration(seconds: 30),
      Future<CheckResult> Function(StreamResult) check = _refusedCheck,
    }) async {
      await play(tester, check: check);
      await report(tester, engine, position: _at, buffered: _at + ahead);
      engine.fail(FailureKind.expired, httpStatus: 403, recoverable: true);
      await settle(tester);
    }

    /// Plays [seconds] on from [from], with the film loaded up to [to].
    Future<void> playsOn(
      WidgetTester tester,
      int seconds, {
      Duration from = _at,
      required Duration Function(int second) to,
    }) async {
      for (var s = 1; s <= seconds; s++) {
        await report(
          tester,
          engine,
          position: from + Duration(seconds: s),
          buffered: to(s),
        );
        await tester.pump(const Duration(seconds: 1));
      }
    }

    const loaded = Duration(minutes: 2, seconds: 30);

    onScreen('is asked for at once when its server refuses the engine, and the '
        'new one opens as the loaded film runs out', (tester) async {
      await isRefused(tester);
      expect(links.asked.map((link) => link.url), [_link('a', 'old').url]);
      expect(opens(engine), hasLength(1));

      await playsOn(tester, 23, to: (_) => loaded);
      expect(opens(engine), hasLength(1), reason: 'seven seconds are left');
      expect(find.byKey(PlayerKeys.statusNotice), findsNothing);

      await playsOn(
        tester,
        3,
        from: _at + const Duration(seconds: 23),
        to: (_) => loaded,
      );
      expect(opens(engine), hasLength(2));
      expect(
        opens(engine).last,
        startsWith('open:${_link('a', 'new').url}@14'),
      );
      expect(find.byKey(PlayerKeys.startupView), findsNothing);
      expect(links.asked, hasLength(1));
    });

    onScreen('opens at the place of a jump behind what is loaded, at once', (
      tester,
    ) async {
      await isRefused(tester);
      const there = Duration(minutes: 40);
      unawaited(playerHooks(tester).debugPlayback.seekTo(there));
      await report(
        tester,
        engine,
        state: PlaybackState.buffering,
        position: there,
        buffered: there,
      );
      await settle(tester);
      expect(opens(engine).last, _open('a', 'new', '2400000'));
      expect(find.byKey(PlayerKeys.startupView), findsNothing);
    });

    onScreen('and is put aside once its server lets the engine in again', (
      tester,
    ) async {
      await isRefused(tester);
      await playsOn(tester, 10, to: (_) => loaded);
      await playsOn(
        tester,
        10,
        from: _at + const Duration(seconds: 10),
        to: (s) => loaded + Duration(seconds: 3 * s),
      );
      // Only what is loaded now is little, as on a slow line.
      await playsOn(
        tester,
        20,
        from: _at + const Duration(seconds: 20),
        to: (s) => _at + Duration(seconds: 22 + s),
      );
      expect(opens(engine), hasLength(1));

      // The next refusal finds it.
      engine.fail(FailureKind.expired, httpStatus: 403, recoverable: true);
      await settle(tester);
      await tester.pump(const Duration(seconds: 1));
      await settle(tester);
      expect(opens(engine), hasLength(2));
      expect(opens(engine).last, contains('at=new@'));
      expect(links.asked, hasLength(1));
    });

    onScreen('and is kept as long as they have paused', (tester) async {
      await play(tester);
      await playerHooks(tester).debugPlayback.pause();
      Future<void> stands({required bool paused}) => report(
        tester,
        engine,
        paused: paused,
        position: _at,
        buffered: _at + const Duration(seconds: 3),
      );
      await stands(paused: true);
      engine.fail(FailureKind.expired, httpStatus: 403, recoverable: true);
      await settle(tester);
      expect(links.asked, hasLength(1));
      await tester.pump(const Duration(minutes: 2));
      expect(opens(engine), hasLength(1));

      await stands(paused: false);
      await tester.pump(const Duration(seconds: 1));
      await settle(tester);
      expect(opens(engine).last, _open('a', 'new'));
    });

    onScreen('is not opened when it is the one there was, and its server is '
        'asked by the engine alone', (tester) async {
      var checks = 0;
      links.answer = () => _list('old');
      await isRefused(
        tester,
        ahead: Duration.zero,
        check: (link) {
          checks++;
          return _refusedCheck(link);
        },
      );
      for (var s = 0; s < 58; s++) {
        await stand(tester);
        await tester.pump(const Duration(seconds: 1));
        expect(opens(engine), hasLength(1));
        expect(find.byKey(PlayerKeys.startupView), findsNothing);
      }
      expect(checks, 0);
      expect(links.asked, hasLength(1));

      // Its last word, after a minute of that.
      await expire(tester);
      await tester.pump(const Duration(seconds: 1));
      await settle(tester);
      expect(opens(engine).last, _open('b', 'old'));
      expect(links.asked, hasLength(1));
    });

    onScreen("opens at the engine's last word when it comes only then", (
      tester,
    ) async {
      final answer = held();
      await isRefused(tester, ahead: Duration.zero);
      for (var s = 0; s < 10; s++) {
        await stand(tester);
        await tester.pump(const Duration(seconds: 1));
      }
      await expire(tester);
      expect(links.asked, hasLength(1));
      expect(opens(engine), hasLength(1));
      expect(wakelock.held, isTrue);
      answer.complete(_list('new'));
      await settle(tester);
      expect(opens(engine).last, _open('a', 'new'));
    });

    onScreen('is asked for as soon as our own check finds it refused', (
      tester,
    ) async {
      await breakOff(tester, check: _refusedCheck);
      // They pause it and play it on while the picture stands.
      engine.emit(engine.current.copyWith(paused: true));
      await tester.pump();
      engine.emit(engine.current.copyWith(paused: false));
      for (var s = 0; s < 40 && links.asked.isEmpty; s++) {
        await stand(tester);
        await tester.pump(const Duration(seconds: 1));
      }
      await settle(tester);
      expect(links.asked, hasLength(1));
      expect(opens(engine).last, _open('a', 'new'));
    });
  });

  onScreen('while the link is asked for, a source that has long been opening '
      'is not given up on', (tester) async {
    await open(tester);
    await tester.pump(kFirstFrameDeadline - const Duration(seconds: 5));
    final answer = held();
    await expire(tester, gone: true);
    await tester.pump(const Duration(seconds: 15));
    expect(opens(engine), hasLength(1));
    answer.complete(_list('new'));
    await settle(tester);
    expect(opens(engine).last, _open('a', 'new', '0'));
  });

  group('an ask that something else replaces leaves no trace:', () {
    for (final (name, late) in <(String, void Function(Completer<Object?>))>[
      ('a late answer', (answer) => answer.complete(_list('new'))),
      ('a late error', (answer) => answer.completeError(StateError('late'))),
    ]) {
      onScreen('$name after a pick', (tester) async {
        await play(tester);
        final answer = held();
        await expire(tester);
        playerHooks(tester).debugPickSource(3);
        await settle(tester);
        expect(links.scopes.single.isCancelled, isTrue);
        late(answer);
        await tester.pump(const Duration(seconds: 25));
        await settle(tester);

        expect(opens(engine), [_open('a', 'old', '0'), _open('d', 'old')]);
        expect(shown(tester), List.filled(5, 'old'));
        expect(playerHooks(tester).debugPanelData.value.failedSources, isEmpty);
      });

      onScreen('$name after Back', (tester) async {
        await play(tester, pushed: true);
        final answer = held();
        await expire(tester);
        // The first puts the bars away.
        await sendBack(tester);
        await settle(tester);
        expect(links.scopes.single.isCancelled, isFalse);
        await sendBack(tester);
        expect(links.scopes.single.isCancelled, isTrue);
        late(answer);
        await tester.pump(const Duration(seconds: 25));
        await settle(tester);
        expect(find.byType(PlayerScreen), findsNothing);
        expect(opens(engine), hasLength(1));
      });
    }

    onScreen('a late answer after Next', (tester) async {
      final episodes = [
        for (final number in const [1, 2])
          Episode(
            name: 'Episode $number',
            url: 'https://example.com/e$number.mp4',
            season: 1,
            episode: number,
          ),
      ];
      await open(
        tester,
        item: MultimediaItem(
          title: 'Show',
          url: 'https://example.com/show',
          posterUrl: '',
          contentType: MultimediaContentType.series,
          provider: 'Remote',
          episodes: episodes,
        ),
        episode: episodes.first,
        overrides: [
          downloadServiceProvider.overrideWith(
            (ref) => GatedDownloads(ref)..gate.complete(),
          ),
        ],
      );
      await toTwoMinutes(tester);
      final answer = held();
      await expire(tester);
      playerHooks(tester).debugNext!();
      await tester.pump();
      expect(links.scopes.single.isCancelled, isTrue);
      answer.complete(_list('new'));
      await settle(tester);
      expect(opens(engine), [
        _open('a', 'old', '0'),
        'open:https://example.com/e2.mp4@0',
      ]);
    });
  });

  group('while the app is off screen', () {
    Future<void> appIs(WidgetTester tester, AppLifecycleState state) async {
      tester.binding.handleAppLifecycleStateChanged(state);
      await settle(tester);
    }

    Future<void> leave(WidgetTester tester) async {
      await appIs(tester, AppLifecycleState.inactive);
      await appIs(tester, AppLifecycleState.hidden);
      await appIs(tester, AppLifecycleState.paused);
    }

    Future<void> comeBack(WidgetTester tester) async {
      await appIs(tester, AppLifecycleState.hidden);
      await appIs(tester, AppLifecycleState.inactive);
      await appIs(tester, AppLifecycleState.resumed);
    }

    // A phone's engine pauses as the app goes.
    final phone = TargetPlatformVariant.only(TargetPlatform.android);

    onScreen('nothing is asked, and the way back asks', (tester) async {
      await play(tester, check: _refusedCheck);
      await leave(tester);
      await expire(tester);
      expect(links.asked, isEmpty);
      expect(opens(engine), hasLength(1));

      await comeBack(tester);
      expect(links.asked, hasLength(1));
      expect(opens(engine).last, _open('a', 'new'));
    }, on: phone);

    onScreen('a film that is heard meanwhile gets its new link at once', (
      tester,
    ) async {
      await play(
        tester,
        check: _refusedCheck,
        overrides: [
          engineChoicesProvider.overrideWithValue(
            const EngineChoices(backgroundAudio: true),
          ),
        ],
      );
      await leave(tester);
      engine.calls.clear();
      await expire(tester);
      expect(links.asked, hasLength(1));
      expect(opens(engine), [_open('a', 'new')]);
      expect(
        told(engine),
        isNot(contains('stop')),
        reason: 'it ends the sound',
      );
    }, on: phone);

    onScreen('one paused and played on while its link is asked for opens', (
      tester,
    ) async {
      await play(
        tester,
        check: _refusedCheck,
        overrides: [
          engineChoicesProvider.overrideWithValue(
            const EngineChoices(backgroundAudio: true),
          ),
        ],
      );
      await leave(tester);
      final answer = held();
      await expire(tester);
      const gaveUp = PlaybackState.failed;
      await report(tester, engine, state: gaveUp, paused: true);
      answer.complete(_list('new'));
      await settle(tester);
      expect(opens(engine), hasLength(1));

      await report(tester, engine, state: gaveUp);
      engine.send(const RemoteCommand(RemoteAction.play, handled: true));
      await settle(tester);
      expect(opens(engine).last, _open('a', 'new'));
      expect(opens(engine), hasLength(2));
    }, on: phone);

    onScreen('an answer waits to be opened', (tester) async {
      await play(tester);
      final answer = held();
      await expire(tester);
      await leave(tester);
      answer.complete(_list('new'));
      await tester.pump(const Duration(minutes: 5));
      expect(opens(engine), hasLength(1));

      await comeBack(tester);
      expect(opens(engine).last, _open('a', 'new'));
      expect(opens(engine), hasLength(2));
    }, on: phone);

    onScreen('an answer waits too while the engine has put the film down, and '
        'the film plays on', (tester) async {
      await play(
        tester,
        check: _refusedCheck,
        overrides: [
          engineChoicesProvider.overrideWithValue(
            const EngineChoices(backgroundAudio: true),
          ),
        ],
      );
      await leave(tester);
      final answer = held();
      await expire(tester);
      expect(links.asked, hasLength(1));
      engine.putDown();
      await settle(tester);
      answer.complete(_list('new'));
      await tester.pump(const Duration(minutes: 5));
      await comeBack(tester);
      expect(opens(engine), hasLength(1));

      engine.takeUp();
      await settle(tester);
      expect(opens(engine), hasLength(2));
      expect(opens(engine).last, _open('a', 'new'));
    }, on: phone);

    onScreen('a link that runs out while the engine has put the film down is '
        'asked for on the return', (tester) async {
      await play(tester, check: _refusedCheck);
      await leave(tester);
      await tester.pump(const Duration(seconds: 30));
      engine.putDown();
      await tester.pump(const Duration(minutes: 5));
      expect(links.asked, isEmpty);

      await comeBack(tester);
      engine.takeUp();
      await expire(tester);
      expect(links.asked, hasLength(1));
      expect(opens(engine).last, _open('a', 'new'));
    }, on: phone);

    for (final (name, check) in const [
      ("after the engine's word", goneCheck),
      ("after recovery's check", _refusedCheck),
    ]) {
      onScreen('an ask that fails fails over on the way back, $name', (
        tester,
      ) async {
        await play(tester, check: check);
        final answer = held();
        engine.fail(
          check == goneCheck ? FailureKind.expired : FailureKind.network,
        );
        await settle(tester);
        expect(links.asked, hasLength(1));
        await leave(tester);
        answer.complete(null);
        await tester.pump(const Duration(minutes: 5));
        expect(opens(engine), hasLength(1));

        await comeBack(tester);
        await (check == goneCheck ? waitGone : _waitRefused)(tester);
        expect(opens(engine).last, _open('b', 'old'));
        expect(links.asked, hasLength(1));
      }, on: phone);
    }

    onScreen('a check that finds the pick refused leaves it to the engine', (
      tester,
    ) async {
      await play(tester, check: _refusedCheck);
      final old = _link('c', 'old').url;
      refused = {old};
      final server = Completer<void>();
      wait = (uri) async => '$uri' == old ? server.future : null;
      playerHooks(tester).debugPickSource(2);
      await settle(tester);
      await leave(tester);
      server.complete();
      await settle(tester);
      await expire(tester, gone: true);
      expect(links.asked, isEmpty);
      expect(opens(engine), hasLength(2));

      await comeBack(tester);
      expect(opens(engine).last, _open('c', 'new'));
    }, on: phone);
  });
}
