/// Where a film goes on: at the place the viewer was going to as they left, and
/// at the one another device tells, which only knows how much was seen.
library;

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/core/storage/history_repository.dart';
import 'package:skystream/features/library/presentation/history_provider.dart';
import 'package:skystream/features/player/application/link_reload_provider.dart';
import 'package:skystream/features/player/application/player_session.dart';
import 'package:skystream/features/player/application/player_view_state.dart';
import 'package:skystream/features/player/application/source_check_provider.dart';
import 'package:skystream/features/player/data/proxy/proxy_providers.dart'
    show proxyGatewayProvider;
import 'package:skystream/features/player/domain/source_check.dart';
import 'package:skystream/features/player/domain/stream_resolver.dart'
    show ProbeOutcome;
import 'package:skystream/features/player/presentation/player_keys.dart';
import 'package:skystream/common/tracking/sync_progress_item.dart';
import 'package:skystream/common/tracking/watch_tracker.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../support/neutral_player_harness.dart' hide opens;
import '../support/neutral_player_harness.dart' as harness show opens;
import '../support/player_finders.dart';
import '../support/recording_gateways.dart';
import '../vlc_screen_harness.dart';

late _Proxy _proxy;

/// In place of the app's proxy. It knows whom each of its addresses is for.
class _Proxy extends RecordingGateway {
  final Map<String, Uri> _of = {};

  @override
  Future<RemoteSource> wrap(RemoteSource source, ProxyReason reason) async {
    final wrapped = await super.wrap(source, reason);
    _of['${wrapped.uri}'] = source.uri;
    return wrapped;
  }

  /// [call], with the address that is asked for in the end.
  String origin(String call) => _of.entries.fold(
    call,
    (call, it) => call.replaceFirst('open:${it.key}@', 'open:${it.value}@'),
  );

  /// Whether the last of [calls] is the one before it once more, now through
  /// here: what an engine gets no answer for the proxy asks for in another form.
  bool isOnceMore(List<String> calls) => switch (calls) {
    [..., final before, final last] =>
      origin(before) == before && last != before && origin(last) == before,
    _ => false,
  };
}

/// What [engine] has opened, by the address that is asked for in the end. What
/// it opens [_Proxy.isOnceMore] counts only [withProxy].
List<String> opens(FakePlayerEngine engine, {bool withProxy = false}) {
  final calls = harness.opens(engine);
  return [
    for (var i = 0; i < calls.length; i++)
      if (withProxy || !_proxy.isOnceMore(calls.sublist(0, i + 1)))
        _proxy.origin(calls[i]),
  ];
}

const _a = 'https://a.test/film.mp4';
const _b = 'https://b.test/film.mp4';
const _two = [
  StreamResult(url: _a, source: 'A'),
  StreamResult(url: _b, source: 'B'),
];

final _film = MultimediaItem(
  title: 'Film',
  url: _a,
  posterUrl: '',
  provider: 'Remote',
);

/// The place of a film left at 40:00.
final _atForty = const Duration(minutes: 40).inMilliseconds;

/// 40 % of the film, which is what the other device says was seen.
final _share = filmLength * 0.4;
final _shareMs = _share.inMilliseconds;

void main() {
  late FakePlayerEngine engine;

  /// What a server answers the proxy, as it did the engine; null for nothing.
  int? proxyHears;

  /// Whether it gives the proxy the film.
  var proxyPlays = false;
  late RecordingWatchHistory history;
  late RecordingTrackers trackers;

  setUp(() {
    installEngineMocks();
    engine = FakePlayerEngine();
    proxyHears = null;
    proxyPlays = false;
    _proxy = _Proxy();
    history = RecordingWatchHistory(engine.calls);
    trackers = RecordingTrackers();
  });
  tearDown(removeEngineMocks);

  /// The places written, in minutes, in order.
  List<int> places() => [
    for (final write in history.writes) write.position ~/ 60000,
  ];

  List<String> seeks() => [
    for (final call in engine.calls)
      if (call.startsWith('seek:')) call,
  ];

  /// Opens the film. [elsewhere] is how much of it another device saw, in per
  /// cent; [check] is what recovery finds of a source that failed; [renewed] are
  /// the links there are once one has run out.
  Future<void> open(
    WidgetTester tester, {
    List<StreamResult>? sources,
    double? elsewhere,
    MultimediaItem? item,
    SourceCheck check = answeringCheck,
    List<StreamResult>? renewed,
  }) async {
    trackers.places = () async => [
      if (elsewhere != null)
        SyncProgressItem(
          title: 'Film',
          progressPercentage: elsewhere,
          pausedAt: DateTime(2026),
          type: MultimediaContentType.movie,
        ),
    ];
    // Most servers here give the proxy no more than they gave the engine.
    engine.onOpen = () async {
      if (!proxyPlays && _proxy.isOnceMore(harness.opens(engine))) {
        scheduleMicrotask(
          () => engine.fail(FailureKind.network, httpStatus: proxyHears),
        );
      }
    };
    await pumpPlayerOn(
      tester,
      engine,
      item: item ?? _film,
      videoUrl: _a,
      isTv: false,
      preloadedStreams: sources,
      overrides: [
        watchHistoryProvider.overrideWith(() => history),
        historyRepositoryProvider.overrideWithValue(WrittenHistory(history)),
        watchTrackerProvider.overrideWithValue(trackers),
        sourceCheckProvider.overrideWithValue(check),
        proxyGatewayProvider.overrideWithValue(_proxy),
        if (renewed != null)
          linkReloadProvider.overrideWithValue(
            ({
              required item,
              required episode,
              required videoUrl,
              required playing,
              required quietly,
              required scope,
            }) async => renewed,
          ),
      ],
    );
    await settle(tester);
  }

  /// The source breaks off for good, and its server answers: it opens again.
  Future<void> breakOff(WidgetTester tester) async {
    engine.fail(FailureKind.network);
    await tester.pump(const Duration(seconds: 3));
    await settle(tester);
    expect(opens(engine), hasLength(2));
  }

  /// Leaves the player, which has an engine of its own the next time.
  Future<void> leave(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    engine = FakePlayerEngine();
  }

  group('left after a seek', () {
    const ten = Duration(minutes: 10), forty = Duration(minutes: 40);

    Future<void> playToTen(WidgetTester tester) async {
      await open(tester);
      await firstFrame(tester, engine);
      await report(tester, engine, position: ten);
      trackers.calls.clear();
    }

    Future<void> pauseAndSeek(WidgetTester tester, List<Duration> to) async {
      await report(tester, engine, position: ten, paused: true);
      for (final there in to) {
        await playerHooks(tester).debugPlayback.seekTo(there);
        await report(tester, engine, position: there, paused: true);
      }
    }

    testWidgets(
      'while paused, a film goes on where the viewer went, and nobody is told '
      'that it was watched',
      variant: texturePlatform,
      (tester) async {
        await playToTen(tester);
        await pauseAndSeek(tester, [forty]);
        await leave(tester);
        expect(places().last, 40);
        expect(trackers.calls.last, 'stop:11');
        expect(trackers.calls.join(), isNot(contains('44')));

        await open(tester);
        expect(opens(engine).last, 'open:$_a@2400000');
      },
    );

    testWidgets(
      'on its way, a film goes on there as well',
      variant: texturePlatform,
      (tester) async {
        await playToTen(tester);
        await playerHooks(tester).debugPlayback.seekTo(forty);
        await tester.pump();
        await leave(tester);
        expect(places().last, 40);
        expect(trackers.calls, ['stop:11']);
      },
    );

    testWidgets(
      'near its end, a film goes on where it was before',
      variant: texturePlatform,
      (tester) async {
        await playToTen(tester);
        await pauseAndSeek(tester, [filmLength * 0.95]);
        await leave(tester);
        expect(places().toSet(), {10});
      },
    );

    testWidgets(
      'and played on from there, a film goes on where it got to',
      variant: texturePlatform,
      (tester) async {
        await playToTen(tester);
        await pauseAndSeek(tester, [forty]);
        await report(tester, engine, position: const Duration(minutes: 41));
        await leave(tester);
        expect(places().last, 41);
      },
    );

    testWidgets(
      'a film that only opened where it was left is not written again',
      variant: texturePlatform,
      (tester) async {
        await playToTen(tester);
        await leave(tester);
        history.writes.removeRange(0, history.writes.length - 1);
        await open(tester);
        expect(opens(engine).last, 'open:$_a@600000');
        await report(tester, engine, position: ten, paused: true);
        await leave(tester);
        expect(places(), [10]);
      },
    );
  });

  group('of a film that can only start at its beginning', () {
    const left = Duration(minutes: 40), next = Duration(minutes: 1);

    /// Opens the film, which was left at 40:00, and it starts at 0:00.
    Future<void> startOver(
      WidgetTester tester, {
      List<StreamResult>? sources,
    }) async {
      history.writes.add((
        position: left.inMilliseconds,
        duration: filmLength.inMilliseconds,
        engineCalls: 0,
      ));
      await open(tester, sources: sources);
      expect(opens(engine), ['open:$_a@2400000']);
      history.writes.clear();
      await report(tester, engine, position: Duration.zero);
      await settle(tester);
      expect(find.byKey(PlayerKeys.startupView), findsNothing);
      for (var at = next; at <= next * 2; at += next) {
        await report(tester, engine, position: at);
      }
    }

    testWidgets(
      'the place it was left at stays when it is left again before that',
      variant: texturePlatform,
      (tester) async {
        await startOver(tester);
        expect(find.byKey(PlayerKeys.resumeHint), findsNothing);
        await report(tester, engine, position: next * 2, paused: true);
        await leave(tester);
        expect(history.writes, isEmpty);
        expect(trackers.calls, isEmpty);
      },
    );

    testWidgets(
      'the place moves on once the film has passed it',
      variant: texturePlatform,
      (tester) async {
        await startOver(tester);
        await report(tester, engine, position: left + next);
        await leave(tester);
        expect(places().toSet(), {41});
        expect(trackers.calls, ['start:46', 'stop:46']);
      },
    );

    for (final (way, seek) in <(String, Future<void> Function(WidgetTester))>[
      (
        'in the player',
        (tester) => playerHooks(tester).debugPlayback.seekTo(next * 10),
      ),
      (
        "on the system's controls",
        (tester) async {
          engine.send(const RemoteCommand(RemoteAction.seekTo, handled: true));
          await tester.pump();
        },
      ),
    ]) {
      testWidgets(
        'the place is where the viewer goes, with a seek $way',
        variant: texturePlatform,
        (tester) async {
          await startOver(tester);
          await seek(tester);
          await report(tester, engine, position: next * 10);
          await leave(tester);
          expect(places().toSet(), {10});
          expect(trackers.calls, ['start:11', 'stop:11']);
        },
      );
    }

    testWidgets(
      'opened again after a break it goes on where it was, and the place stays',
      variant: texturePlatform,
      (tester) async {
        await startOver(tester);
        await breakOff(tester);
        expect(opens(engine).last, 'open:$_a@120000');
        // At its beginning once more.
        for (final at in const [0, 1, 3]) {
          await report(tester, engine, position: next * at);
        }
        expect(find.byKey(PlayerKeys.resumeHint), findsNothing);
        await leave(tester);
        expect(history.writes, isEmpty);
        expect(trackers.calls, isEmpty);
      },
    );

    testWidgets(
      'the next source goes on at the place',
      variant: texturePlatform,
      (tester) async {
        await startOver(tester, sources: _two);
        engine.fail(FailureKind.decoder);
        await settle(tester);
        expect(opens(engine).last, 'open:$_b@2400000');
        await report(tester, engine, position: left);
        await settle(tester);
        expect(find.byKey(PlayerKeys.resumeHint), findsOneWidget);
      },
    );
  });

  group('of a film that its server only sends from the start', () {
    const atPlace = '2400000';

    /// The whole file, whatever part is asked for.
    Future<CheckResult> wholeCheck(StreamResult stream) async =>
        const CheckResult(
          kind: CheckClass.answers,
          outcome: ProbeOutcome.unseekable,
          status: 200,
          sentWhole: true,
        );

    void leftAt40() => history.writes.add((
      position: const Duration(minutes: 40).inMilliseconds,
      duration: filmLength.inMilliseconds,
      engineCalls: 0,
    ));

    /// Checks before a source opens: those of [whole] send the whole file, the
    /// others parts. One of [part] sends the whole file for its first bytes.
    /// [asked] gets what is asked for beside those, which waits for [middle].
    MockClient servers({
      required Set<String> whole,
      Set<String> part = const {},
      List<String>? asked,
      FutureOr<void> Function()? middle,
    }) => MockClient((request) async {
      final range = request.headers['Range']!;
      final first = range.startsWith('bytes=0-');
      if (!first) {
        asked?.add(range);
        await middle?.call();
      }
      return whole.contains(request.url.host) ||
              first && part.contains(request.url.host)
          ? http.Response.bytes(
              List.filled(64, 0),
              200,
              headers: const {'content-type': 'video/mp4'},
            )
          : http.Response.bytes(
              List.filled(64, 0),
              206,
              headers: const {
                'content-type': 'video/mp4',
                'content-range': 'bytes 0-63/1000000000',
              },
            );
    });

    /// The film was left at 40:00, and the engine refuses that place.
    Future<void> refuse(
      WidgetTester tester, {
      List<StreamResult>? sources,
      SourceCheck? check,
    }) async {
      leftAt40();
      await open(tester, sources: sources, check: check ?? wholeCheck);
      history.writes.clear();
      for (var i = 0; i < (sources?.length ?? 1); i++) {
        engine.fail(FailureKind.network);
        await settle(tester);
      }
    }

    /// It plays from its start, and is left again.
    Future<void> playAndLeave(WidgetTester tester) async {
      for (final minute in const [0, 1, 2]) {
        await report(tester, engine, position: Duration(minutes: minute));
      }
      expect(find.byKey(PlayerKeys.startupView), findsNothing);
      await leave(tester);
      expect(history.writes, isEmpty, reason: 'the place stays');
      expect(trackers.calls, isEmpty);
    }

    testWidgets(
      'it plays from there where nothing else is left, and the place stays',
      variant: texturePlatform,
      (tester) async {
        await refuse(tester);
        expect(opens(engine), ['open:$_a@$atPlace', 'open:$_a@0']);
        await playAndLeave(tester);
      },
    );

    testWidgets(
      'every other source is asked for the place first',
      variant: texturePlatform,
      (tester) async {
        await refuse(tester, sources: _two);
        expect(opens(engine), [
          'open:$_a@$atPlace',
          'open:$_b@$atPlace',
          'open:$_a@0',
        ]);
        // Each gets that one try, and the last of all is asked twice more.
        for (final seconds in const [0, 1, 2]) {
          engine.fail(FailureKind.network);
          await tester.pump(Duration(seconds: seconds));
          await settle(tester);
          expect(opens(engine).last, 'open:$_b@0');
        }
        engine.fail(FailureKind.network);
        await settle(tester);
        expect(opens(engine), hasLength(6));
        expect(playerHooks(tester).debugSession.stage, PlayerStage.failed);
      },
    );

    testWidgets(
      'a link that is gone is not tried from its start',
      variant: texturePlatform,
      (tester) async {
        await refuse(tester, check: goneCheck);
        expect(opens(engine), ['open:$_a@$atPlace']);
        expect(playerHooks(tester).debugSession.stage, PlayerStage.failed);
      },
    );

    testWidgets(
      'it is asked for nothing else where the check has said so before',
      variant: texturePlatform,
      (tester) => http.runWithClient(() async {
        leftAt40();
        await open(tester, sources: _two);
        history.writes.clear();
        expect(opens(engine), ['open:$_a@0']);
        await playAndLeave(tester);
      }, () => servers(whole: const {'a.test', 'b.test'})),
    );

    testWidgets(
      'one that says it serves parts and does not is tried from there too',
      variant: texturePlatform,
      (tester) async {
        await refuse(
          tester,
          check: (_) async => const CheckResult(
            kind: CheckClass.answers,
            outcome: ProbeOutcome.healthy,
            status: 200,
            sentWhole: true,
          ),
        );
        expect(opens(engine), ['open:$_a@$atPlace', 'open:$_a@0']);
        await playAndLeave(tester);
      },
    );

    testWidgets(
      'one that serves parts is asked for the place each time',
      variant: texturePlatform,
      (tester) async {
        leftAt40();
        await open(tester, sources: _two);
        engine.fail(FailureKind.network);
        await settle(tester);
        for (final minute in const [40, 41, 50]) {
          await report(tester, engine, position: Duration(minutes: minute));
        }
        playerHooks(tester).debugSession.pickSource(0, onTrial: true);
        await settle(tester);
        expect(opens(engine), [
          'open:$_a@$atPlace',
          'open:$_b@$atPlace',
          'open:$_a@3000000',
        ]);
      },
    );

    testWidgets('a slow start is no refusal', variant: texturePlatform, (
      tester,
    ) async {
      leftAt40();
      await open(tester);
      await tester.pump(const Duration(seconds: 70));
      await settle(tester);
      expect(opens(engine), ['open:$_a@$atPlace']);
    });

    testWidgets(
      'a playlist sent whole, and as a file, opens at the place',
      variant: texturePlatform,
      (tester) => http.runWithClient(
        () async {
          leftAt40();
          await open(
            tester,
            sources: const [
              StreamResult(url: 'https://a.test/play?id=1', source: 'A'),
              StreamResult(url: 'https://b.test/play?id=1', source: 'B'),
            ],
          );
          expect(opens(engine), ['open:https://a.test/play?id=1@$atPlace']);
        },
        () => MockClient(
          (_) async => http.Response(
            '#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=1\nv.m3u8\n',
            200,
            headers: const {'content-type': 'application/octet-stream'},
          ),
        ),
      ),
    );

    /// As [servers] for whole files, and slow to answer: a lone link is opened
    /// before it is known.
    MockClient slowServer() => MockClient((_) async {
      await Future<void>.delayed(const Duration(seconds: 3));
      return http.Response.bytes(
        List.filled(64, 0),
        200,
        headers: const {'content-type': 'video/mp4'},
      );
    });

    testWidgets(
      'one that the check knows only after it was opened begins anew too',
      variant: texturePlatform,
      (tester) => http.runWithClient(() async {
        leftAt40();
        await open(tester, check: wholeCheck);
        await tester.pump(const Duration(seconds: 1));
        await settle(tester);
        expect(opens(engine), ['open:$_a@$atPlace']);
        await tester.pump(const Duration(seconds: 2));
        engine.fail(FailureKind.network);
        await settle(tester);
        expect(opens(engine), ['open:$_a@$atPlace', 'open:$_a@0']);
        history.writes.clear();
        await playAndLeave(tester);
        await tester.pump(const Duration(seconds: 3));
      }, slowServer),
    );

    testWidgets(
      'one that has begun at the place does so again, whatever its server says',
      variant: texturePlatform,
      (tester) async {
        leftAt40();
        await open(tester, check: wholeCheck);
        for (final minute in const [40, 41, 50]) {
          await report(tester, engine, position: Duration(minutes: minute));
        }
        await breakOff(tester);
        expect(opens(engine), ['open:$_a@$atPlace', 'open:$_a@3000000']);
      },
    );

    testWidgets(
      'a check that answers after the picture at the place changes nothing',
      variant: texturePlatform,
      (tester) => http.runWithClient(() async {
        leftAt40();
        await open(tester, check: wholeCheck);
        await tester.pump(const Duration(seconds: 1));
        await settle(tester);
        await report(tester, engine, position: const Duration(minutes: 40));
        await tester.pump(const Duration(seconds: 2));
        await report(tester, engine, position: const Duration(minutes: 50));
        await breakOff(tester);
        expect(opens(engine), ['open:$_a@$atPlace', 'open:$_a@3000000']);
      }, slowServer),
    );

    testWidgets(
      'one that took a place early in the film may still refuse a late one',
      variant: texturePlatform,
      (tester) async {
        history.writes.add((
          position: const Duration(minutes: 2).inMilliseconds,
          duration: filmLength.inMilliseconds,
          engineCalls: 0,
        ));
        await open(tester, check: wholeCheck);
        for (final minute in const [2, 3, 50]) {
          await report(tester, engine, position: Duration(minutes: minute));
        }
        await breakOff(tester);
        expect(opens(engine), ['open:$_a@120000', 'open:$_a@0']);
      },
    );

    group('that says it serves parts', () {
      /// The server of the first source says so and sends the whole file, the
      /// second one's does as it says.
      Future<CheckResult> word(StreamResult stream) async => CheckResult(
        kind: CheckClass.answers,
        outcome: ProbeOutcome.healthy,
        status: stream.url == _a ? 200 : 206,
        sentWhole: stream.url == _a,
      );

      testWidgets(
        'it is found out by a place asked for, which another takes then',
        variant: texturePlatform,
        (tester) => http.runWithClient(() async {
          await open(tester, sources: _two, check: word);
          for (final minute in const [0, 1, 50]) {
            await report(tester, engine, position: Duration(minutes: minute));
          }
          engine.calls.clear();
          engine.fail(FailureKind.network);
          await tester.pump(const Duration(seconds: 3));
          await settle(tester);
          // It has yet to be asked for a place.
          expect(opens(engine), ['open:$_a@3000000']);
          engine.fail(FailureKind.network);
          await settle(tester);
          expect(opens(engine), ['open:$_a@3000000', 'open:$_b@3000000']);
        }, () => servers(whole: const {})),
      );

      testWidgets(
        'picked by hand it plays from the start, leaves its place to another '
        'as it breaks off, and is the last resort again',
        variant: texturePlatform,
        (tester) => http.runWithClient(() async {
          leftAt40();
          await open(tester, sources: _two, check: word);
          engine.fail(FailureKind.network);
          await settle(tester);
          expect(opens(engine), ['open:$_a@$atPlace', 'open:$_b@$atPlace']);
          engine.calls.clear();
          playerHooks(tester).debugSession.pickSource(0, onTrial: false);
          await settle(tester);
          expect(opens(engine), ['open:$_a@0']);
          for (final minute in const [0, 1, 50]) {
            await report(tester, engine, position: Duration(minutes: minute));
          }
          engine.fail(FailureKind.network);
          await settle(tester);
          expect(opens(engine).last, 'open:$_b@3000000');
          engine.fail(FailureKind.network);
          await settle(tester);
          expect(opens(engine).last, 'open:$_a@0');
          // It has played, so it is opened again for a while, and that is it.
          for (var i = 0; i < 6; i++) {
            engine.fail(FailureKind.network);
            await settle(tester);
            await tester.pump(const Duration(seconds: 10));
          }
          expect(opens(engine).where((it) => it.contains(_b)), hasLength(1));
          expect(playerHooks(tester).debugSession.stage, PlayerStage.failed);
        }, () => servers(whole: const {})),
      );
    });

    testWidgets(
      'one that failed at its start while the network was away is asked again '
      'after the others',
      variant: texturePlatform,
      (tester) => http.runWithClient(() async {
        leftAt40();
        var away = true;
        await open(
          tester,
          sources: _two,
          check: (stream) async => away
              ? noAnswer
              : CheckResult(
                  kind: CheckClass.answers,
                  outcome: stream.url == _a
                      ? ProbeOutcome.unseekable
                      : ProbeOutcome.healthy,
                  status: stream.url == _a ? 200 : 206,
                  sentWhole: stream.url == _a,
                ),
        );
        playerHooks(tester).debugSession.pickSource(0, onTrial: false);
        await settle(tester);
        engine.calls.clear();
        engine.fail(FailureKind.network);
        await settle(tester);
        away = false;
        await tester.pump(const Duration(seconds: 5));
        await settle(tester);
        expect(opens(engine), ['open:$_b@$atPlace']);
        engine.fail(FailureKind.network);
        await settle(tester);
        expect(opens(engine), ['open:$_b@$atPlace', 'open:$_a@0']);
      }, () => servers(whole: const {'a.test'})),
    );

    testWidgets(
      'it says so, and leaves the film where it is as the viewer jumps',
      variant: texturePlatform,
      (tester) => http.runWithClient(() async {
        final l10n = await AppLocalizations.delegate.load(const Locale('en'));
        final said = find.text(l10n.playerPlaysFromStartOnly);
        leftAt40();
        await open(tester);
        expect(opens(engine), ['open:$_a@0']);
        expect(said, findsNothing);
        for (final minute in const [0, 5]) {
          await report(
            tester,
            engine,
            position: Duration(minutes: minute),
            buffered: Duration(minutes: minute + 1),
          );
        }
        expect(said, findsOneWidget, reason: 'it was left at 40:00');
        await tester.pump(const Duration(seconds: 10));
        await settle(tester);
        expect(said, findsNothing);

        final playback = playerHooks(tester).debugPlayback;
        Future<void> jump(int seconds) =>
            playback.seekTo(Duration(seconds: seconds));
        await jump(30 * 60);
        await settle(tester);
        expect(seeks(), isEmpty);
        expect(said, findsOneWidget);
        // Back past what the engine keeps, and past what it has loaded.
        await jump(4 * 60);
        await jump(6 * 60 + 5);
        expect(seeks(), isEmpty);

        // What it has at hand, and the start of the film.
        await jump(4 * 60 + 50);
        await jump(5 * 60 + 50);
        await jump(0);
        expect(seeks(), ['seek:290000', 'seek:350000', 'seek:0']);
      }, () => servers(whole: const {'a.test'})),
    );

    testWidgets(
      'a jump inside the first minute goes no further than what has loaded',
      variant: texturePlatform,
      (tester) => http.runWithClient(() async {
        final l10n = await AppLocalizations.delegate.load(const Locale('en'));
        final said = find.text(l10n.playerPlaysFromStartOnly);
        await open(tester);
        for (final second in const [0, 5]) {
          await report(
            tester,
            engine,
            position: Duration(seconds: second),
            buffered: Duration(seconds: second + 15),
          );
        }
        final playback = playerHooks(tester).debugPlayback;
        expect(await playback.seekTo(const Duration(seconds: 50)), isFalse);
        await settle(tester);
        expect(seeks(), isEmpty);
        expect(said, findsOneWidget);

        expect(await playback.seekTo(const Duration(seconds: 18)), isTrue);
        await report(
          tester,
          engine,
          position: const Duration(seconds: 18),
          buffered: const Duration(seconds: 30),
        );
        expect(await playback.seekTo(const Duration(seconds: 2)), isTrue);
        expect(seeks(), ['seek:18000', 'seek:2000']);
      }, () => servers(whole: const {'a.test'})),
    );

    testWidgets(
      'steps back stay in what the engine keeps, and begin anew with the film',
      variant: texturePlatform,
      (tester) => http.runWithClient(() async {
        await open(tester);
        final playback = playerHooks(tester).debugPlayback;
        // Loaded up to 11:00 all along.
        Future<void> at(int seconds) => report(
          tester,
          engine,
          position: Duration(seconds: seconds),
          buffered: const Duration(minutes: 11),
        );
        await at(0);
        await at(600);
        for (final seconds in const [590, 580, 570, 560]) {
          if (await playback.seekTo(Duration(seconds: seconds))) {
            await at(seconds);
          }
        }
        expect(seeks(), ['seek:590000', 'seek:580000']);
        // On from there it is the same place that counts.
        await at(585);
        expect(await playback.seekTo(const Duration(seconds: 575)), isFalse);

        await playback.seekTo(const Duration(seconds: 30));
        await at(30);
        await at(90);
        expect(await playback.seekTo(const Duration(seconds: 120)), isTrue);
        expect(await playback.seekTo(const Duration(seconds: 65)), isFalse);
      }, () => servers(whole: const {'a.test'})),
    );

    testWidgets(
      'an engine that says from where on it holds the film is believed',
      variant: texturePlatform,
      (tester) => http.runWithClient(() async {
        await open(tester);
        for (final minute in const [0, 10]) {
          await report(
            tester,
            engine,
            position: Duration(minutes: minute),
            buffered: Duration(minutes: minute + 1),
          );
        }
        final playback = playerHooks(tester).debugPlayback;
        Future<bool> jump(int seconds, {required int from}) async {
          engine.emit(
            engine.current.copyWith(bufferedFrom: Duration(seconds: from)),
          );
          await settle(tester);
          return playback.seekTo(Duration(seconds: seconds));
        }

        expect(await jump(590, from: 595), isFalse, reason: 'it let go of it');
        expect(await jump(499, from: 500), isFalse);
        expect(await jump(30, from: 595), isTrue, reason: 'the first minute');
        await report(
          tester,
          engine,
          position: const Duration(minutes: 10),
          buffered: const Duration(minutes: 11),
        );
        expect(await jump(500, from: 500), isTrue, reason: 'it holds more');
        expect(seeks(), ['seek:30000', 'seek:500000']);
      }, () => servers(whole: const {'a.test'})),
    );

    /// What the system's controls were told of a seek, each time.
    List<String> tellings() => [
      for (final call in engine.calls)
        if (call.startsWith('metadata:')) call,
    ];

    testWidgets(
      "the system's controls offer no seek, until its server turns out to "
      'send parts',
      variant: texturePlatform,
      (tester) => http.runWithClient(() async {
        await open(tester);
        await report(tester, engine, position: const Duration(minutes: 5));
        expect(engine.lastMetadata?.canSeek, isFalse);
        final before = tellings().length;
        await report(tester, engine, position: const Duration(minutes: 6));
        expect(tellings(), hasLength(before), reason: 'nothing has changed');

        final playback = playerHooks(tester).debugPlayback;
        expect(await playback.seekTo(const Duration(minutes: 30)), isTrue);
        await settle(tester);
        expect(engine.lastMetadata?.canSeek, isTrue);
        expect(tellings(), hasLength(before + 1));
      }, () => servers(whole: const {}, part: const {'a.test'})),
    );

    testWidgets(
      "the system's controls offer one again with the next source, and in a "
      'live channel',
      variant: texturePlatform,
      (tester) => http.runWithClient(() async {
        await open(tester, sources: _two);
        final session = playerHooks(tester).debugSession;
        Future<void> pick(int index) async {
          session.pickSource(index, onTrial: false);
          await settle(tester);
          await report(tester, engine, position: const Duration(minutes: 5));
        }

        await pick(0);
        expect(engine.lastMetadata?.canSeek, isFalse);
        await pick(1);
        expect(engine.lastMetadata?.canSeek, isTrue);
        await pick(0);
        expect(engine.lastMetadata?.canSeek, isFalse);

        // The engine finds a channel there.
        await report(
          tester,
          engine,
          position: const Duration(seconds: 1060),
          window: (
            const Duration(seconds: 1000),
            const Duration(seconds: 1120),
          ),
        );
        await settle(tester);
        expect(session.viewState.value.isLive, isTrue);
        expect(engine.lastMetadata?.canSeek, isTrue);
      }, () => servers(whole: const {'a.test'})),
    );

    group('and was too slow to say so as it opened', () {
      /// Its answers to the ranged GET come late until the film is open. Then it
      /// answers them as [later] does, or never with null.
      Future<List<String>> openSilent(
        WidgetTester tester,
        Future<void> Function(
          Future<bool> Function(Duration place, {SeekMode mode}) jump,
        )
        jumps, {
        required http.Response? Function(String range) later,
      }) async {
        var isOpen = false;
        final asked = <String>[];
        await http.runWithClient(
          () async {
            await open(tester);
            await report(tester, engine, position: const Duration(minutes: 5));
            isOpen = true;
            final playback = playerHooks(tester).debugPlayback;
            await jumps((place, {mode = SeekMode.exact}) async {
              final goes = playback.seekTo(place, mode: mode);
              // The answer's first bytes are read as the time goes on.
              await settle(tester);
              return goes;
            });
          },
          () => MockClient((request) async {
            if (request.method == 'HEAD') {
              return http.Response(
                '',
                200,
                headers: const {'content-type': 'video/mp4'},
              );
            }
            final range = request.headers['Range']!;
            if (isOpen) asked.add(range);
            return (isOpen ? later(range) : null) ??
                (throw http.ClientException('late', request.url));
          }),
        );
        return asked;
      }

      http.Response film(int status) => http.Response.bytes(
        List.filled(64, 0),
        status,
        headers: {
          'content-type': 'video/mp4',
          if (status == 206) 'content-range': 'bytes 0-63/1000000000',
        },
      );
      const there = Duration(minutes: 30);

      testWidgets(
        'a jump asks it again, and is refused in words',
        variant: texturePlatform,
        (tester) async {
          final l10n = await AppLocalizations.delegate.load(const Locale('en'));
          final asked = await openSilent(tester, (jump) async {
            expect(await jump(there), isFalse);
            await settle(tester);
            expect(seeks(), isEmpty);
            expect(find.text(l10n.playerPlaysFromStartOnly), findsOneWidget);
            // What it has at hand.
            expect(await jump(const Duration(minutes: 4, seconds: 50)), isTrue);
            expect(await jump(there), isFalse);
          }, later: (_) => film(200));
          expect(asked, hasLength(2), reason: 'its beginning and its middle');
        },
      );

      testWidgets(
        'one that sends parts goes wherever the viewer does, also with a '
        'finger, and is asked once',
        variant: texturePlatform,
        (tester) async {
          final asked = await openSilent(tester, (jump) async {
            expect(await jump(there, mode: SeekMode.keyframe), isTrue);
            expect(await jump(there * 2), isTrue);
            expect(await jump(there), isTrue);
            expect(seeks(), hasLength(3));
          }, later: (_) => film(206));
          expect(asked, hasLength(1));
        },
      );

      testWidgets(
        'one that only sends its first bytes with the rest does so too',
        variant: texturePlatform,
        (tester) async {
          await openSilent(tester, (jump) async {
            expect(await jump(there), isTrue);
            expect(seeks(), ['seek:1800000']);
          }, later: (range) => film(range.startsWith('bytes=0-') ? 200 : 206));
        },
      );

      testWidgets(
        'one that is silent again is left to the engine',
        variant: texturePlatform,
        (tester) async {
          final asked = await openSilent(tester, (jump) async {
            expect(await jump(there), isTrue);
            expect(await jump(there * 2), isTrue);
            expect(seeks(), hasLength(2));
          }, later: (_) => null);
          expect(asked, hasLength(1), reason: 'one jump waits, not each');
        },
      );
    });

    testWidgets(
      'one that sends the whole file for its first bytes alone is asked for its '
      'middle once, and goes wherever the viewer does',
      variant: texturePlatform,
      (tester) async {
        final asked = <String>[];
        await http.runWithClient(
          () async {
            final l10n = await AppLocalizations.delegate.load(
              const Locale('en'),
            );
            await open(tester);
            await report(tester, engine, position: const Duration(minutes: 5));
            final playback = playerHooks(tester).debugPlayback;
            expect(asked, isEmpty);
            // A finger passes over a place, and then it is let go at another.
            const passed = Duration(minutes: 20), there = Duration(minutes: 30);
            expect(
              await playback.seekTo(passed, mode: SeekMode.keyframe),
              isFalse,
            );
            expect(await playback.seekTo(there), isTrue);
            expect(await playback.seekTo(there * 2), isTrue);
            await settle(tester);
            expect(asked, hasLength(1));
            expect(seeks(), ['seek:1800000', 'seek:3600000']);
            expect(find.text(l10n.playerPlaysFromStartOnly), findsNothing);
          },
          () => servers(whole: const {}, part: const {'a.test'}, asked: asked),
        );
      },
    );

    testWidgets(
      'one that says nothing about its middle is asked again at the next jump',
      variant: texturePlatform,
      (tester) async {
        final asked = <String>[];
        var away = true;
        await http.runWithClient(
          () async {
            await open(tester);
            await report(tester, engine, position: const Duration(minutes: 5));
            final playback = playerHooks(tester).debugPlayback;
            const there = Duration(minutes: 30);
            expect(await playback.seekTo(there), isFalse);
            away = false;
            expect(await playback.seekTo(there), isTrue);
            expect(asked, hasLength(2));
            expect(seeks(), ['seek:1800000']);
          },
          () => servers(
            whole: const {},
            part: const {'a.test'},
            asked: asked,
            middle: () {
              if (away) throw http.ClientException('gone');
            },
          ),
        );
      },
    );

    testWidgets(
      'one that sent its middle is opened at the place once more, and begins '
      'anew where that fails',
      variant: texturePlatform,
      (tester) => http.runWithClient(() async {
        final l10n = await AppLocalizations.delegate.load(const Locale('en'));
        await open(tester, check: wholeCheck);
        await report(tester, engine, position: const Duration(minutes: 5));
        final playback = playerHooks(tester).debugPlayback;
        const there = Duration(minutes: 30);
        expect(await playback.seekTo(there), isTrue);
        await report(tester, engine, position: there);
        engine.calls.clear();
        for (final place in const ['1800000', '0']) {
          engine.fail(FailureKind.network);
          await settle(tester);
          await tester.pump(const Duration(seconds: 3));
          await settle(tester);
          expect(opens(engine).last, 'open:$_a@$place');
        }
        expect(opens(engine), hasLength(2));

        // What the engine has seen counts from here on.
        for (final minute in const [0, 5]) {
          await report(tester, engine, position: Duration(minutes: minute));
        }
        expect(await playback.seekTo(there), isFalse);
        await settle(tester);
        expect(find.text(l10n.playerPlaysFromStartOnly), findsOneWidget);
        expect(
          playerHooks(tester).debugToast?.message,
          l10n.playerPlaysFromStartOnly,
        );
      }, () => servers(whole: const {}, part: const {'a.test'})),
    );

    testWidgets(
      'a jump that waits for its answer is dropped with the source, and for '
      'another place, without a word',
      variant: texturePlatform,
      (tester) async {
        final l10n = await AppLocalizations.delegate.load(const Locale('en'));
        final said = find.text(l10n.playerPlaysFromStartOnly);
        final sends = Completer<void>(), refuses = Completer<void>();
        await http.runWithClient(
          () async {
            await open(tester, sources: _two);
            final hooks = playerHooks(tester)
              ..debugSession.pickSource(0, onTrial: false);
            await settle(tester);
            Future<bool> jump() =>
                hooks.debugPlayback.seekTo(const Duration(minutes: 30));
            await report(tester, engine, position: const Duration(minutes: 5));
            final early = jump();
            hooks.debugSession.pickSource(1, onTrial: false);
            await settle(tester);
            await report(tester, engine, position: const Duration(minutes: 5));
            sends.complete();
            expect(await early, isFalse);
            expect(seeks(), isEmpty, reason: 'it was the other source\'s');
            // The second has begun anew, and that is said. Let it go by.
            expect(said, findsOneWidget);
            await tester.pump(const Duration(seconds: 3));
            await settle(tester);
            expect(said, findsNothing);

            // One step back while the second is asked.
            final late = jump();
            await hooks.debugPlayback.seekTo(const Duration(seconds: 290));
            refuses.complete();
            expect(await late, isFalse);
            await settle(tester);
            expect(seeks(), ['seek:290000']);
            expect(said, findsNothing);
          },
          () {
            var asks = 0;
            return servers(
              whole: const {'b.test'},
              part: const {'a.test'},
              middle: () => asks++ == 0 ? sends.future : refuses.future,
            );
          },
        );
      },
    );

    testWidgets(
      'of two jumps that wait for its answer the last one counts',
      variant: texturePlatform,
      (tester) => http.runWithClient(() async {
        await open(tester);
        await report(tester, engine, position: const Duration(minutes: 5));
        final playback = playerHooks(tester).debugPlayback;
        final first = playback.seekTo(const Duration(minutes: 30));
        final last = playback.seekTo(const Duration(minutes: 40));
        expect((await first, await last), (false, true));
        expect(seeks(), ['seek:2400000']);
      }, () => servers(whole: const {}, part: const {'a.test'})),
    );

    testWidgets(
      'a drag says nothing before the finger lifts, and four jumps are said '
      'once',
      variant: texturePlatform,
      (tester) => http.runWithClient(() async {
        final l10n = await AppLocalizations.delegate.load(const Locale('en'));
        final said = find.text(l10n.playerPlaysFromStartOnly);
        await open(tester);
        await report(tester, engine, position: const Duration(minutes: 5));
        final playback = playerHooks(tester).debugPlayback;
        const there = Duration(minutes: 30);
        for (final passed in [const Duration(seconds: 295), there]) {
          expect(
            await playback.seekTo(passed, mode: SeekMode.keyframe),
            isFalse,
            reason: 'the film stays where it is, also in what it holds',
          );
        }
        await settle(tester);
        expect(said, findsNothing);
        for (var i = 0; i < 4; i++) {
          await playback.seekTo(there);
          await settle(tester);
        }
        expect(said, findsOneWidget);
        // One toast's time, the last bit of it for the next to come.
        await tester.pump(const Duration(seconds: 3));
        await settle(tester);
        expect(said, findsNothing);
        expect(seeks(), isEmpty);
      }, () => servers(whole: const {'a.test'})),
    );

    testWidgets(
      'a channel goes anywhere in its window',
      variant: texturePlatform,
      (tester) => http.runWithClient(() async {
        await open(tester);
        await report(
          tester,
          engine,
          position: const Duration(seconds: 3000),
          window: (
            const Duration(seconds: 1000),
            const Duration(seconds: 3010),
          ),
        );
        await playerHooks(tester).debugPlayback
            .seekTo(const Duration(seconds: 1500));
        expect(seeks(), ['seek:1500000']);
      }, () => servers(whole: const {'a.test'})),
    );

    testWidgets(
      'a server that serves parts is sent wherever the viewer goes',
      variant: texturePlatform,
      (tester) => http.runWithClient(() async {
        await open(tester);
        await report(tester, engine, position: const Duration(minutes: 5));
        await playerHooks(tester).debugPlayback
            .seekTo(const Duration(minutes: 30));
        expect(seeks(), ['seek:1800000']);
      }, () => servers(whole: const {})),
    );

    testWidgets(
      'one that breaks off goes on at another, and begins anew where that '
      'fails, once',
      variant: texturePlatform,
      (tester) => http.runWithClient(() async {
        await open(tester, sources: _two, check: wholeCheck);
        playerHooks(tester).debugSession.pickSource(0, onTrial: false);
        await settle(tester);
        Future<void> playTo50() async {
          for (final minute in const [0, 1, 25, 50]) {
            await report(tester, engine, position: Duration(minutes: minute));
          }
        }

        Future<void> breaksOff() async {
          engine.calls.clear();
          engine.fail(FailureKind.network);
          await settle(tester);
          await tester.pump(const Duration(seconds: 3));
          await settle(tester);
        }

        await playTo50();
        await breaksOff();
        expect(opens(engine), ['open:$_b@3000000']);
        await breaksOff();
        expect(opens(engine), ['open:$_a@0']);
        await playTo50();
        for (var i = 0; i < 8; i++) {
          await breaksOff();
          await tester.pump(const Duration(seconds: 10));
        }
        expect(playerHooks(tester).debugSession.stage, PlayerStage.failed);
      }, () => servers(whole: const {'a.test'})),
    );

    group('and whose engine says so by itself', () {
      late int checks;

      /// As [open], left at 40:00 if [left]. A check of recovery's would say
      /// that the server sends parts.
      Future<void> openIt(
        WidgetTester tester, {
        List<StreamResult>? sources,
        bool left = true,
      }) async {
        checks = 0;
        if (left) leftAt40();
        await open(
          tester,
          sources: sources,
          check: (stream) {
            checks++;
            return answeringCheck(stream);
          },
        );
        history.writes.clear();
        engine.calls.clear();
      }

      Future<void> playTo50(WidgetTester tester, {int from = 0}) async {
        for (final minute in [from, from + 1, 50]) {
          await report(tester, engine, position: Duration(minutes: minute));
        }
        engine.calls.clear();
      }

      /// What is opened at once after it. The engine knows. Only where a film
      /// has played ([hasPlayed]) its server is asked whether a page stands there
      /// by now, which an engine may call the same.
      Future<List<String>> says(
        WidgetTester tester, {
        FailureKind kind = FailureKind.wholeFileOnly,
        bool hasPlayed = false,
      }) async {
        engine.calls.clear();
        checks = 0;
        engine.fail(kind);
        await settle(tester);
        expect(checks, hasPlayed ? 1 : 0);
        return opens(engine);
      }

      ProbeOutcome? row(WidgetTester tester, int index) =>
          playerHooks(tester).debugSession.probes[index];

      testWidgets(
        'it begins anew at once where there is no other source, says why, and '
        'keeps its place',
        variant: texturePlatform,
        (tester) async {
          final l10n = await AppLocalizations.delegate.load(const Locale('en'));
          await openIt(tester);
          expect(await says(tester), ['open:$_a@0']);
          expect(row(tester, 0), ProbeOutcome.unseekable);
          await report(tester, engine, position: Duration.zero);
          await settle(tester);
          expect(find.text(l10n.playerPlaysFromStartOnly), findsOneWidget);
          await playAndLeave(tester);
        },
      );

      testWidgets(
        'one that serves parts takes the place, and it begins anew once that '
        'fails too, a single time',
        variant: texturePlatform,
        (tester) => http.runWithClient(() async {
          await openIt(tester, sources: _two);
          expect(await says(tester), ['open:$_b@$atPlace']);
          expect(row(tester, 0), ProbeOutcome.unseekable);
          expect(row(tester, 1), ProbeOutcome.healthy);
          expect(await says(tester, kind: FailureKind.decoder), ['open:$_a@0']);
          await playTo50(tester);
          expect(await says(tester, hasPlayed: true), isEmpty);
          expect(playerHooks(tester).debugSession.stage, PlayerStage.failed);
        }, () => servers(whole: const {})),
      );

      testWidgets(
        'after a break in mid-film each source goes on from there, and then '
        'begins anew, once',
        variant: texturePlatform,
        (tester) => http.runWithClient(() async {
          await openIt(tester, sources: _two, left: false);
          await playTo50(tester);
          expect(await says(tester, hasPlayed: true), ['open:$_b@3000000']);
          expect(await says(tester), ['open:$_a@0']);
          await playTo50(tester);
          expect(await says(tester, hasPlayed: true), ['open:$_b@0']);
          await playTo50(tester);
          expect(await says(tester, hasPlayed: true), isEmpty);
          expect(playerHooks(tester).debugSession.stage, PlayerStage.failed);
        }, () => servers(whole: const {})),
      );

      testWidgets(
        'its word outweighs that the film began at the place',
        variant: texturePlatform,
        (tester) async {
          await openIt(tester);
          await playTo50(tester, from: 40);
          expect(await says(tester, hasPlayed: true), ['open:$_a@0']);
          await playTo50(tester);
          expect(await says(tester, hasPlayed: true), isEmpty);
        },
      );

      testWidgets(
        'it begins anew before another that could not go on either',
        variant: texturePlatform,
        (tester) => http.runWithClient(() async {
          await openIt(tester, sources: _two);
          final session = playerHooks(tester).debugSession;
          // The second is checked as it is picked. Then back to the first.
          for (final pick in const [1, 0]) {
            session.pickSource(pick, onTrial: false);
            await settle(tester);
          }
          expect(row(tester, 1), ProbeOutcome.unseekable);
          expect(opens(engine).last, startsWith('open:$_a@'));
          expect(await says(tester), ['open:$_a@0']);
          expect(await says(tester, kind: FailureKind.decoder), ['open:$_b@0']);
        }, () => servers(whole: const {'b.test'})),
      );

      testWidgets(
        'one that failed at its start is not asked for the start again',
        variant: texturePlatform,
        (tester) => http.runWithClient(() async {
          await openIt(tester, left: false);
          expect(await says(tester), isEmpty);
          expect(row(tester, 0), ProbeOutcome.unseekable);
          expect(playerHooks(tester).debugSession.stage, PlayerStage.failed);
        }, () => servers(whole: const {})),
      );

      testWidgets(
        'one that failed at its start leaves the turn to the next, which can '
        'only begin there too',
        variant: texturePlatform,
        (tester) => http.runWithClient(() async {
          await openIt(tester, sources: _two, left: false);
          final session = playerHooks(tester).debugSession;
          // The second is checked as it is picked. Then back to the first.
          for (final pick in const [1, 0]) {
            session.pickSource(pick, onTrial: false);
            await settle(tester);
          }
          expect(row(tester, 1), ProbeOutcome.unseekable);
          expect(opens(engine).last, 'open:$_a@0');
          expect(await says(tester), ['open:$_b@0']);
          expect(await says(tester), isEmpty);
          expect(session.stage, PlayerStage.failed);
        }, () => servers(whole: const {'b.test'})),
      );

      testWidgets(
        'a check that answers later does not take it back',
        variant: texturePlatform,
        (tester) => http.runWithClient(
          () async {
            leftAt40();
            await open(tester);
            await tester.pump(const Duration(seconds: 1));
            await settle(tester);
            engine.fail(FailureKind.wholeFileOnly);
            await settle(tester);
            await tester.pump(const Duration(seconds: 3));
            await settle(tester);
            expect(opens(engine), ['open:$_a@$atPlace', 'open:$_a@0']);
            expect(row(tester, 0), ProbeOutcome.unseekable);
          },
          () => MockClient((_) async {
            await Future<void>.delayed(const Duration(seconds: 2));
            return http.Response.bytes(
              List.filled(64, 0),
              206,
              headers: const {
                'content-type': 'video/mp4',
                'content-range': 'bytes 0-63/1000000000',
              },
            );
          }),
        ),
      );
    });
  });

  group('of a film whose file breaks off right behind its place', () {
    /// It was watched up to there before.
    void leftAt(Duration place, {Duration length = filmLength}) =>
        history.writes.add((
          position: place.inMilliseconds,
          duration: length.inMilliseconds,
          engineCalls: 0,
        ));
    void leftAt40() => leftAt(const Duration(minutes: 40));

    /// The source that opens breaks off, and whatever comes of it has come.
    Future<void> breaks(
      WidgetTester tester, {
      FailureKind kind = FailureKind.source,
      int? httpStatus,
    }) async {
      proxyHears = httpStatus;
      engine.fail(kind, httpStatus: httpStatus);
      await settle(tester);
      await tester.pump(const Duration(seconds: 10));
      await settle(tester);
    }

    /// Somebody watches what is open for half a minute and more, up to [to].
    Future<void> watch(WidgetTester tester, {required Duration to}) async {
      for (var left = 34; left >= 0; left -= 2) {
        await tester.pump(const Duration(seconds: 2));
        await report(tester, engine, position: to - Duration(seconds: left));
      }
    }

    PlayerStage stage(WidgetTester tester) =>
        playerHooks(tester).debugSession.stage;

    /// How an engine says that a file has no more: by itself, or by what the
    /// server answers. That is the network's for it, before a picture at least.
    const ways = [(FailureKind.source, null), (FailureKind.network, 416)];

    for (final (kind, status) in ways) {
      testWidgets(
        'it begins at its start once nothing else is left, and keeps its place: '
        'status $status',
        variant: texturePlatform,
        (tester) async {
          leftAt40();
          await open(tester, sources: _two);
          for (var i = 0; i < 6 && !opens(engine).last.endsWith('@0'); i++) {
            await breaks(tester, kind: kind, httpStatus: status);
          }
          // The last one may only have had a bad moment, and is tried again.
          expect(opens(engine).toSet().toList(), [
            'open:$_a@$_atForty',
            'open:$_b@$_atForty',
            'open:$_a@0',
          ]);

          final l10n = await AppLocalizations.delegate.load(const Locale('en'));
          for (final minute in const [0, 1, 20]) {
            await report(tester, engine, position: Duration(minutes: minute));
          }
          await settle(tester);
          expect(playerHooks(tester).debugSession.stage, PlayerStage.playing);
          // It goes anywhere, as far as its file does.
          expect(find.text(l10n.playerPlaysFromStartOnly), findsNothing);
          expect(
            await playerHooks(tester).debugPlayback
                .seekTo(const Duration(minutes: 35)),
            isTrue,
          );
          await leave(tester);
          expect(places().toSet(), {40, 35});
        },
      );
    }

    testWidgets(
      'one that breaks at its start as well is not begun again and again',
      variant: texturePlatform,
      (tester) async {
        leftAt40();
        await open(tester, sources: _two);
        for (var i = 0; i < 12; i++) {
          await breaks(tester);
        }
        expect(opens(engine).where((open) => open.endsWith('@0')), [
          'open:$_a@0',
          'open:$_b@0',
        ]);
        expect(playerHooks(tester).debugSession.stage, PlayerStage.failed);
      },
    );

    testWidgets(
      'nobody who has watched it up to there is sent back to its start, and '
      'Retry begins there',
      variant: texturePlatform,
      (tester) async {
        final l10n = await AppLocalizations.delegate.load(const Locale('en'));
        await open(tester);
        await watch(tester, to: const Duration(minutes: 40));
        for (var i = 0; i < 6; i++) {
          await breaks(tester);
        }
        expect(playerHooks(tester).debugSession.stage, PlayerStage.failed);
        expect(opens(engine).skip(1), isNot(contains('open:$_a@0')));
        expect(places().last, 40);

        engine.calls.clear();
        await tester.tap(find.text(l10n.playerStartupTryAgain));
        await settle(tester);
        await breaks(tester);
        expect(opens(engine), ['open:$_a@$_atForty', 'open:$_a@0']);
      },
    );

    testWidgets(
      'nor is who has watched it up to there in another source',
      variant: texturePlatform,
      (tester) async {
        leftAt40();
        await open(tester, sources: _two);
        await report(tester, engine, position: const Duration(minutes: 40));
        await playerHooks(tester).debugPlayback
            .seekTo(const Duration(minutes: 39));
        await watch(tester, to: const Duration(minutes: 40));
        for (var i = 0; i < 8; i++) {
          await breaks(tester);
        }
        expect(opens(engine).skip(1), contains('open:$_b@$_atForty'));
        expect(
          opens(engine).skip(1).where((open) => open.endsWith('@0')),
          isEmpty,
        );
        expect(playerHooks(tester).debugSession.stage, PlayerStage.failed);
      },
    );

    testWidgets(
      'nor who has watched the one that began anew, which goes on where it was',
      variant: texturePlatform,
      (tester) async {
        leftAt40();
        await open(tester, sources: _two);
        await breaks(tester);
        await breaks(tester);
        expect(opens(engine).last, 'open:$_a@0');
        await watch(tester, to: const Duration(minutes: 40));
        final before = opens(engine).length;
        engine.fail(FailureKind.network);
        await tester.pump(const Duration(seconds: 3));
        await settle(tester);
        expect(opens(engine).skip(before), ['open:$_a@$_atForty']);
        for (var i = 0; i < 8; i++) {
          await breaks(tester);
        }
        expect(
          opens(engine).skip(before).where((open) => open.endsWith('@0')),
          isEmpty,
        );
      },
    );

    testWidgets(
      'nor is one begun anew that breaks in its first moments',
      variant: texturePlatform,
      (tester) async {
        leftAt40();
        await open(tester, sources: _two);
        await report(tester, engine, position: const Duration(minutes: 40));
        playerHooks(tester).debugSession.startOverFromHint();
        await report(tester, engine, position: const Duration(seconds: 5));
        for (var i = 0; i < 6; i++) {
          await breaks(tester);
        }
        expect(opens(engine).skip(1), contains('open:$_b@5000'));
        expect(
          opens(engine).skip(1).where((open) => open.endsWith('@0')),
          isEmpty,
        );
        expect(stage(tester), PlayerStage.failed);
      },
    );

    testWidgets(
      'nor is one that was left in its first moments',
      variant: texturePlatform,
      (tester) async {
        // Of anything longer, so early a place isn't kept at all.
        leftAt(
          const Duration(seconds: 20),
          length: const Duration(minutes: 16),
        );
        await open(tester, sources: _two);
        for (var i = 0; i < 6; i++) {
          await breaks(tester);
        }
        expect(opens(engine), ['open:$_a@20000', 'open:$_b@20000']);
        expect(playerHooks(tester).debugSession.stage, PlayerStage.failed);
      },
    );

    testWidgets(
      'nor is who has jumped on at once, to where it breaks',
      variant: texturePlatform,
      (tester) async {
        leftAt40();
        await open(tester, sources: _two);
        await report(tester, engine, position: const Duration(minutes: 40));
        const further = Duration(minutes: 60);
        await playerHooks(tester).debugPlayback.seekTo(further);
        await settle(tester);
        for (var i = 0; i < 6; i++) {
          await breaks(tester);
        }
        // The jump may have failed, and not the file: it gets two tries.
        final there = further.inMilliseconds;
        expect(opens(engine), [
          'open:$_a@$_atForty',
          'open:$_a@$there',
          'open:$_a@$there',
          'open:$_b@$there',
        ]);
        expect(playerHooks(tester).debugSession.stage, PlayerStage.failed);
        expect(places().last, 40, reason: 'Retry goes on where it played');
      },
    );

    for (final (kind, status) in ways) {
      testWidgets(
        'Retry goes on where it was watched, and not where somebody jumped to '
        'as it broke: status $status',
        variant: texturePlatform,
        (tester) async {
          final l10n = await AppLocalizations.delegate.load(const Locale('en'));
          const watched = Duration(minutes: 20);
          await open(tester);
          await watch(tester, to: watched);
          await playerHooks(tester).debugPlayback
              .seekTo(const Duration(minutes: 70));
          await settle(tester);
          for (var i = 0; i < 8 && stage(tester) != PlayerStage.failed; i++) {
            await breaks(tester, kind: kind, httpStatus: status);
          }
          expect(places().last, watched.inMinutes);

          engine.calls.clear();
          await tester.tap(find.text(l10n.playerStartupTryAgain));
          await settle(tester);
          expect(opens(engine), ['open:$_a@${watched.inMilliseconds}']);
        },
      );
    }

    for (final (what, back, goesOn) in const [
      ('a few seconds', Duration(minutes: 39, seconds: 50), 0),
      ('a long way', Duration(minutes: 10), 600000),
    ]) {
      testWidgets(
        'one in which somebody went back $what goes on at $goesOn, once it has '
        'been tried there',
        variant: texturePlatform,
        (tester) async {
          leftAt40();
          await open(tester);
          await report(tester, engine, position: const Duration(minutes: 40));
          await playerHooks(tester).debugPlayback.seekTo(back);
          await settle(tester);
          for (var i = 0; i < 3; i++) {
            await breaks(tester);
          }
          expect(opens(engine).skip(1), [
            for (final at in [back.inMilliseconds, back.inMilliseconds, goesOn])
              'open:$_a@$at',
          ]);
        },
      );
    }

    testWidgets(
      'one that began anew and is watched goes on where it is, also after '
      'another source and with Retry',
      variant: texturePlatform,
      (tester) async {
        final l10n = await AppLocalizations.delegate.load(const Locale('en'));
        const watched = Duration(minutes: 20);
        final there = '${watched.inMilliseconds}';
        leftAt40();
        await open(tester, sources: _two);
        await breaks(tester);
        await breaks(tester);
        expect(opens(engine).last, 'open:$_a@0');
        await watch(tester, to: watched);

        engine.calls.clear();
        playerHooks(tester).debugSession.pickSource(1, onTrial: true);
        await settle(tester);
        expect(places().last, watched.inMinutes);
        await breaks(tester);
        expect(opens(engine), ['open:$_b@$there', 'open:$_a@$there']);
        await breaks(tester);
        expect(stage(tester), PlayerStage.failed);

        engine.calls.clear();
        await tester.tap(find.text(l10n.playerStartupTryAgain));
        await settle(tester);
        expect(opens(engine), ['open:$_a@$there']);
      },
    );

    testWidgets(
      'it begins at its start also where the list is longer than a session may '
      'open',
      variant: texturePlatform,
      (tester) async {
        leftAt40();
        await open(
          tester,
          sources: [
            for (var i = 0; i < 24; i++)
              StreamResult(url: 'https://m$i.test/film.mp4', source: 'M$i'),
          ],
        );
        for (var i = 0; i < 24 && !opens(engine).last.endsWith('@0'); i++) {
          await breaks(tester);
        }
        expect(opens(engine).last, 'open:https://m0.test/film.mp4@0');
      },
    );

    testWidgets(
      'nobody is sent to the start of another source because the one they watch '
      'has broken off too often',
      variant: texturePlatform,
      (tester) async {
        leftAt40();
        await open(tester, sources: _two);
        engine.fail(FailureKind.wholeFileOnly);
        await settle(tester);
        expect(opens(engine).last, 'open:$_b@$_atForty');
        for (
          var minute = 41;
          minute < 71 && stage(tester) != PlayerStage.failed;
          minute++
        ) {
          await watch(tester, to: Duration(minutes: minute));
          engine.fail(FailureKind.network);
          await tester.pump(const Duration(seconds: 3));
          await settle(tester);
        }
        expect(stage(tester), PlayerStage.failed);
        expect(opens(engine), isNot(contains('open:$_a@0')));
      },
    );

    testWidgets(
      'the hint that names the place is not over its start',
      variant: texturePlatform,
      (tester) async {
        final hint = find.byKey(PlayerKeys.resumeHint);
        leftAt40();
        await open(tester);
        await report(tester, engine, position: const Duration(minutes: 40));
        await settle(tester);
        expect(hint, findsOneWidget);
        engine.fail(FailureKind.source);
        await settle(tester);
        expect(opens(engine).last, 'open:$_a@0');
        await report(tester, engine, position: Duration.zero);
        await settle(tester);
        expect(hint, findsNothing);
      },
    );

    testWidgets(
      'one that began right before its place is not sent there again either',
      variant: texturePlatform,
      (tester) async {
        leftAt40();
        await open(tester);
        await report(
          tester,
          engine,
          position: const Duration(minutes: 39, seconds: 56),
        );
        await breaks(tester);
        expect(opens(engine).last, 'open:$_a@0');
        engine.fail(FailureKind.network);
        await tester.pump(const Duration(seconds: 3));
        await settle(tester);
        expect(opens(engine).skip(2), ['open:$_a@0']);
      },
    );

    testWidgets(
      'a web page in its place is no such file',
      variant: texturePlatform,
      (tester) => http.runWithClient(
        () async {
          leftAt40();
          await open(tester);
          await breaks(tester);
          expect(opens(engine), ['open:$_a@$_atForty']);
          expect(stage(tester), PlayerStage.failed);
        },
        () => MockClient(
          (request) async => http.Response(
            '<!DOCTYPE html><html><body>Gone</body></html>',
            200,
            headers: const {'content-type': 'text/html'},
          ),
        ),
      ),
    );

    testWidgets(
      'a new link for it may be good at its place',
      variant: texturePlatform,
      (tester) async {
        const link = '$_a?new';
        leftAt40();
        await open(
          tester,
          sources: _two,
          renewed: const [StreamResult(url: link, source: 'A')],
        );
        await breaks(tester);
        await breaks(tester);
        expect(opens(engine).last, 'open:$_a@0');
        await report(tester, engine, position: const Duration(seconds: 5));
        engine.fail(FailureKind.expired, httpStatus: 403);
        await settle(tester);
        expect(opens(engine).last, 'open:$link@$_atForty');
      },
    );

    testWidgets(
      'one that shows a picture or two first begins at its start all the same',
      variant: texturePlatform,
      (tester) async {
        leftAt40();
        await open(tester);
        for (var i = 0; i < 8 && !opens(engine).last.endsWith('@0'); i++) {
          await report(tester, engine, position: const Duration(minutes: 40));
          await tester.pump(const Duration(seconds: 1));
          await report(
            tester,
            engine,
            position: const Duration(minutes: 40, seconds: 1),
          );
          await breaks(tester);
        }
        expect(opens(engine).last, 'open:$_a@0');
      },
    );

    testWidgets(
      'one that began anew and opens again before its first picture stays at '
      'its start',
      variant: texturePlatform,
      (tester) async {
        leftAt40();
        await open(tester, sources: _two);
        await breaks(tester);
        await breaks(tester);
        final before = opens(engine).length;
        expect(opens(engine).last, 'open:$_a@0');
        proxyPlays = true;
        engine.fail(FailureKind.network);
        await tester.pump(const Duration(seconds: 3));
        await settle(tester);
        final after = opens(engine, withProxy: true).skip(before);
        expect(after, ['open:$_a@0']);
      },
    );

    testWidgets(
      'a link that its server refuses is no such file',
      variant: texturePlatform,
      (tester) async {
        leftAt40();
        await open(tester);
        for (var i = 0; i < 4; i++) {
          await breaks(tester, httpStatus: 404);
        }
        expect(opens(engine), isNot(contains('open:$_a@0')));
      },
    );
  });

  group('of a film that only another device has played', () {
    /// Says how long the film is while it still opens, as some engines do.
    Future<void> sayLength(
      WidgetTester tester, {
      Duration at = Duration.zero,
    }) => report(tester, engine, state: PlaybackState.opening, position: at);

    final startUp = find.byKey(PlayerKeys.startupView);
    final hint = find.byKey(PlayerKeys.resumeHint);

    for (final (moment, state) in const [
      ('before its first picture', PlaybackState.opening),
      ('with its first picture', PlaybackState.ready),
    ]) {
      testWidgets(
        'the place is found as the length comes $moment, and shown once reached',
        variant: texturePlatform,
        (tester) async {
          await open(tester, elsewhere: 40);
          expect(opens(engine), ['open:$_a@0']);
          expect(seeks(), isEmpty);

          await report(tester, engine, state: state, position: Duration.zero);
          expect(seeks(), ['seek:$_shareMs']);
          await tester.pump(const Duration(seconds: 5));
          expect(
            startUp,
            findsOneWidget,
            reason: 'nothing to see of the start',
          );
          expect(hint, findsNothing);

          await report(tester, engine, position: _share);
          await settle(tester);
          expect(startUp, findsNothing);
          expect(hint, findsOneWidget);
          expect(opens(engine), hasLength(1));
          expect(seeks(), hasLength(1));
          expect(places().toSet(), {_share.inMinutes});
          expect(trackers.calls, ['start:40']);
          expect(find.byKey(PlayerKeys.goOnHint), findsNothing);
        },
      );
    }

    testWidgets(
      'a first length of a few seconds is not the one it is a share of',
      variant: texturePlatform,
      (tester) async {
        await open(tester, elsewhere: 40);
        for (final seconds in const [5, 0]) {
          await report(
            tester,
            engine,
            state: PlaybackState.opening,
            position: Duration.zero,
            duration: Duration(seconds: seconds),
          );
        }
        expect(seeks(), isEmpty);
        await sayLength(tester);
        expect(seeks(), ['seek:$_shareMs']);
      },
    );

    testWidgets(
      "a host's clip in its place is not what it is a share of, and the next "
      'source goes there',
      variant: texturePlatform,
      (tester) async {
        await open(tester, sources: _two, elsewhere: 40);
        const clip = Duration(minutes: 2);
        await report(
          tester,
          engine,
          state: PlaybackState.opening,
          position: Duration.zero,
          duration: clip,
        );
        for (final at in const [1, 60, 115, 120]) {
          await report(
            tester,
            engine,
            position: Duration(seconds: at),
            duration: clip,
          );
        }
        expect(seeks(), isEmpty);
        engine.end();
        await settle(tester);
        expect(find.byKey(PlayerKeys.endedCard), findsNothing);
        expect(history.writes, isEmpty);
        expect(trackers.calls, isEmpty);

        expect(opens(engine), ['open:$_a@0', 'open:$_b@0']);
        await sayLength(tester);
        expect(seeks(), ['seek:$_shareMs']);
      },
    );

    testWidgets(
      'one that its page calls as short as that is sent there',
      variant: texturePlatform,
      (tester) async {
        await open(
          tester,
          elsewhere: 40,
          item: MultimediaItem(
            title: 'Film',
            url: _a,
            posterUrl: '',
            provider: 'Remote',
            duration: 3,
          ),
        );
        await report(
          tester,
          engine,
          position: Duration.zero,
          duration: const Duration(minutes: 3),
        );
        expect(seeks(), ['seek:72000']);
      },
    );

    testWidgets(
      'a link that calls itself live is not sent there, and the next one is',
      variant: texturePlatform,
      (tester) async {
        await open(tester, sources: _two, elsewhere: 40);
        await report(
          tester,
          engine,
          position: const Duration(seconds: 1060),
          window: (
            const Duration(seconds: 1000),
            const Duration(seconds: 1120),
          ),
        );
        await settle(tester);
        expect(seeks(), isEmpty);
        playerHooks(tester).debugSession.pickSource(1, onTrial: false);
        await settle(tester);
        await sayLength(tester);
        expect(seeks(), ['seek:$_shareMs']);
      },
    );

    testWidgets(
      'a length that comes after the picture moves nothing, and the place '
      'stays with the other device until the film has passed it',
      variant: texturePlatform,
      (tester) async {
        await open(tester, elsewhere: 40);
        for (final (at, length) in const [
          (0, Duration(seconds: 5)),
          (30, Duration.zero),
          (60, filmLength),
          (120, filmLength),
        ]) {
          await report(
            tester,
            engine,
            position: Duration(seconds: at),
            duration: length,
          );
          await settle(tester);
          expect(startUp, findsNothing);
        }
        expect(seeks(), isEmpty);
        expect(hint, findsNothing);
        expect(history.writes, isEmpty);
        expect(trackers.calls, isEmpty);

        await report(tester, engine, position: _share + _share ~/ 36);
        expect(places(), [_share.inMinutes + 1]);
        expect(trackers.calls, ['start:41']);
      },
    );

    for (final (what, length) in const [
      ('a length that came late', filmLength),
      ('no length at all', Duration.zero),
    ]) {
      testWidgets(
        'a source that played on with $what is not sent there after a break',
        variant: texturePlatform,
        (tester) async {
          await open(tester, elsewhere: 40);
          await report(
            tester,
            engine,
            position: Duration.zero,
            duration: Duration.zero,
          );
          await report(
            tester,
            engine,
            position: const Duration(minutes: 2),
            duration: length,
          );
          await breakOff(tester);
          expect(opens(engine).last, 'open:$_a@120000');
          await sayLength(tester, at: const Duration(minutes: 2));
          await report(tester, engine, position: const Duration(minutes: 2));
          await settle(tester);
          expect(startUp, findsNothing);
          expect(hint, findsNothing);
          expect(seeks(), isEmpty);
          expect(history.writes, isEmpty);
        },
      );
    }

    testWidgets(
      'a source that cannot seek plays it from its start',
      variant: texturePlatform,
      (tester) async {
        await open(tester, elsewhere: 40);
        await report(tester, engine, duration: Duration.zero);
        await settle(tester);
        expect(startUp, findsNothing);
        expect(hint, findsNothing);
        expect(seeks(), isEmpty);
      },
    );

    testWidgets('a live stream has no such place', variant: texturePlatform, (
      tester,
    ) async {
      await open(tester, elsewhere: 40);
      await report(
        tester,
        engine,
        position: const Duration(seconds: 1060),
        window: (const Duration(seconds: 1000), const Duration(seconds: 1120)),
      );
      await settle(tester);
      expect(startUp, findsNothing);
      expect(hint, findsNothing);
      expect(seeks(), isEmpty);
    });

    testWidgets(
      'a seek of the viewer meanwhile wins',
      variant: texturePlatform,
      (tester) async {
        const theirs = Duration(minutes: 50);
        await open(tester, elsewhere: 40);
        await sayLength(tester);
        await playerHooks(tester).debugPlayback.seekTo(theirs);
        await report(tester, engine, position: theirs);
        await settle(tester);
        expect(startUp, findsNothing);
        expect(hint, findsNothing);
        expect(seeks(), ['seek:$_shareMs', 'seek:${theirs.inMilliseconds}']);
      },
    );

    testWidgets(
      'another source picked meanwhile goes there itself, once',
      variant: texturePlatform,
      (tester) async {
        await open(tester, sources: _two, elsewhere: 40);
        playerHooks(tester).debugSession.pickSource(1, onTrial: false);
        await settle(tester);
        expect(opens(engine).last, 'open:$_b@0');
        await sayLength(tester);
        await report(tester, engine, position: _share);
        await settle(tester);
        expect(startUp, findsNothing);
        expect(seeks(), ['seek:$_shareMs']);
      },
    );

    testWidgets(
      'a source that fails on its way there hands the place on',
      variant: texturePlatform,
      (tester) async {
        await open(tester, sources: _two, elsewhere: 40);
        await sayLength(tester);
        engine.fail(FailureKind.source);
        await settle(tester);
        expect(opens(engine), ['open:$_a@0', 'open:$_b@$_shareMs']);
        await report(tester, engine, position: _share);
        await settle(tester);
        expect(hint, findsOneWidget);
        expect(seeks(), hasLength(1));
      },
    );

    testWidgets(
      'Start over begins it at its start, on the hint and after its end',
      variant: texturePlatform,
      (tester) async {
        final l10n = await AppLocalizations.delegate.load(const Locale('en'));
        await open(tester, elsewhere: 40);
        await sayLength(tester);
        await report(tester, engine, position: _share);
        await settle(tester);
        await tester.tap(find.text(l10n.startOver));
        await tester.pump();
        expect(seeks().last, 'seek:0');

        await report(tester, engine, position: filmLength);
        engine.end();
        await settle(tester);
        // A finished film leaves the history.
        history.writes.clear();
        engine.calls.clear();
        await tester.tap(find.text(l10n.startOver));
        await settle(tester);
        await sayLength(tester);
        await firstFrame(tester, engine);
        expect(opens(engine), ['open:$_a@0']);
        expect(seeks(), isEmpty);
      },
    );

    testWidgets(
      'the log counts the time to its first picture from the place',
      variant: texturePlatform,
      (tester) async {
        await open(tester, elsewhere: 40);
        await sayLength(tester);
        expect(playerHooks(tester).debugSession.qoe.startAtMs, _shareMs);
      },
    );

    /// A server that sends the whole file, whatever it is asked for, and says
    /// that it serves parts where it [boasts]. It answers after [wait].
    MockClient whole({bool boasts = false, Duration wait = Duration.zero}) =>
        MockClient((_) async {
          if (wait > Duration.zero) await Future<void>.delayed(wait);
          return http.Response.bytes(
            List.filled(64, 0),
            200,
            headers: {
              'content-type': 'video/mp4',
              if (boasts) 'accept-ranges': 'bytes',
            },
          );
        });

    testWidgets(
      'one that can only start at its beginning says why it does',
      variant: texturePlatform,
      (tester) => http.runWithClient(() async {
        final l10n = await AppLocalizations.delegate.load(const Locale('en'));
        await open(tester, elsewhere: 40);
        await firstFrame(tester, engine);
        await settle(tester);
        expect(opens(engine), ['open:$_a@0']);
        expect(seeks(), isEmpty);
        expect(find.text(l10n.playerPlaysFromStartOnly), findsOneWidget);
      }, whole),
    );

    for (final (server, boasts) in [
      ('that is slow to say so', false),
      ('that says it serves parts', true),
    ]) {
      testWidgets(
        'one whose engine refuses the place plays from its start, from a server '
        '$server',
        variant: texturePlatform,
        (tester) => http.runWithClient(
          () async {
            await open(
              tester,
              elsewhere: 40,
              check: (_) async => CheckResult(
                kind: CheckClass.answers,
                outcome: boasts
                    ? ProbeOutcome.healthy
                    : ProbeOutcome.unseekable,
                status: 200,
                sentWhole: true,
              ),
            );
            // The film opens before the check has its answer.
            await settle(tester);
            await sayLength(tester);
            expect(seeks(), ['seek:$_shareMs']);
            // By now it has.
            await tester.pump(const Duration(seconds: 3));
            engine.fail(FailureKind.network);
            await settle(tester);
            expect(opens(engine), ['open:$_a@0', 'open:$_a@0']);
            await sayLength(tester);
            await firstFrame(tester, engine);
            expect(startUp, findsNothing);
            expect(seeks(), hasLength(1));
          },
          () => whole(boasts: boasts, wait: const Duration(milliseconds: 2500)),
        ),
      );
    }
  });
}
