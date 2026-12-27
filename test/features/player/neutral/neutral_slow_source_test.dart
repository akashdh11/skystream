/// A source that comes too slowly for its film: the film goes on in another one at
/// the same second, or whoever picked the source hears where the others are.
library;

import 'dart:async' show Completer, FutureOr;

import 'package:flutter/widgets.dart' show Locale, SizedBox;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/features/player/application/link_reload_provider.dart';
import 'package:skystream/features/player/application/player_session.dart';
import 'package:skystream/features/player/application/slow_hosts.dart';
import 'package:skystream/features/player/data/proxy/proxy_providers.dart'
    show proxyGatewayProvider;
import 'package:skystream/features/player/data/registry/base_provider.dart';
import 'package:skystream/features/player/data/registry/extension_manager.dart'
    show activeProviderProvider;
import 'package:skystream/features/player/domain/stream_resolver.dart'
    show ProbeOutcome;
import 'package:skystream/features/player/presentation/player_keys.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../support/neutral_player_harness.dart';
import '../support/player_finders.dart';
import '../support/recording_gateways.dart';
import '../support/slow_host_findings.dart';
import '../vlc_screen_harness.dart';

const _second = Duration(seconds: 1);

StreamResult _link(
  int height, {
  String host = 'a.test',
  String from = 'Alpha',
  String type = 'mp4',
  String says = '',
  String age = '',
}) => StreamResult(
  url: 'https://$host/$height.$type${age.isEmpty ? '' : '?at=$age'}',
  source: '${height}p$says',
  quality: height,
  providerName: from,
);

final _film = MultimediaItem(
  title: 'Harbour Lights',
  url: 'https://site.test/film',
  posterUrl: '',
  provider: 'Alpha',
);

TrackInfo _video(int height, {int? width}) => TrackInfo(
  ref: TrackRef(TrackType.video, 'v$height'),
  label: '${height}p',
  width: width ?? height * 16 ~/ 9,
  height: height,
);

/// A stream, and files behind it.
final _linksWithFiles = [
  _link(1080, type: 'm3u8'),
  _link(1080, host: 'b.test'),
  _link(720),
];

/// Gives the film's links, best first.
class _Plugin extends SkyStreamProvider {
  _Plugin(this.links);

  final List<StreamResult> links;

  @override
  String get name => 'Alpha';
  @override
  String get packageName => 'test.alpha';
  @override
  Future<List<StreamResult>> loadStreams(
    String url, {
    required CallScope scope,
  }) async => links;
}

void main() {
  late FakePlayerEngine engine;
  late AppLocalizations l10n;

  /// What the measurement of a server finds: whether several connections help.
  late Future<bool> Function() finds;

  /// Where the film is, and how fast it plays.
  late Duration at;
  late double rate;

  /// What the servers answer that don't send a part of their film, by the
  /// address.
  late Map<String, FutureOr<http.Response> Function()> answers;

  setUp(() async {
    installEngineMocks();
    engine = FakePlayerEngine();
    l10n = await AppLocalizations.delegate.load(const Locale('en'));
    finds = () async => false;
    at = const Duration(minutes: 10);
    rate = 1;
    answers = {};
  });
  tearDown(removeEngineMocks);

  PlayerSession session(WidgetTester tester) =>
      playerHooks(tester).debugSession;

  /// A film's size by its height, as the address names that: one of 720 lines has
  /// less than half of the bytes of one of 1080.
  int sizeOf(Uri address) {
    final height = int.parse(address.pathSegments.last.split('.').first);
    return height * height * 1000;
  }

  /// Runs [body] with links that all answer as a film does.
  Future<void> online(Future<void> Function() body) => http.runWithClient(
    body,
    () => MockClient(
      (request) async =>
          await answers['${request.url}']?.call() ??
          http.Response(
            'x',
            206,
            headers: {
              'content-type': 'video/mp4',
              'content-range': 'bytes 0-1023/${sizeOf(request.url)}',
            },
          ),
    ),
  );

  /// The film plays in the first of [links], which nobody has picked. When they
  /// are [handed] over they come from the title's page, where somebody may have
  /// [picked] it. Asked again, its extension has [renewed].
  Future<void> plays(
    WidgetTester tester,
    List<StreamResult> links, {
    List<StreamResult>? renewed,
    bool handed = false,
    bool picked = false,
    int? height,
  }) async {
    await pumpPlayerOn(
      tester,
      engine,
      isTv: false,
      item: _film,
      videoUrl: _film.url,
      preloadedStreams: handed || picked ? links : null,
      isPicked: picked,
      overrides: [
        activeProviderProvider.overrideWithValue(_Plugin(links)),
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
        proxyGatewayProvider.overrideWithValue(RecordingGateway()),
        slowHostsProvider.overrideWithValue(
          SlowHosts(
            (_, {required at, required lasts, required within}) async =>
                await finds() ? kSlowsEach : null,
            reads: toldNobody,
          ),
        ),
      ],
    );
    await settle(tester);
    await report(
      tester,
      engine,
      position: at,
      height: height ?? links.first.quality!,
    );
    await settle(tester);
    engine.calls.clear();
  }

  /// Each report of the engine's has the plain speed.
  Future<void> hurries(WidgetTester tester) async {
    if (rate == 1) return;
    await engine.setRate(rate);
    await settle(tester);
  }

  /// The film goes on for [seconds], and has little ahead.
  Future<void> goesOn(
    WidgetTester tester, {
    int seconds = 12,
    int height = 1080,
    int? width,
  }) async {
    await report(
      tester,
      engine,
      position: at,
      buffered: at + _second * 4,
      height: height,
      width: width,
    );
    await hurries(tester);
    await playFor(tester, _second * seconds);
    at += _second * seconds * rate;
  }

  /// The film stands still for [seconds], for nothing more has come.
  Future<void> waits(
    WidgetTester tester, {
    int seconds = 3,
    int height = 1080,
    int? width,
  }) async {
    await report(
      tester,
      engine,
      state: PlaybackState.buffering,
      position: at,
      buffered: at,
      height: height,
      width: width,
    );
    await hurries(tester);
    await playFor(tester, _second * seconds);
  }

  /// Three waits, the last of them still on.
  Future<void> threeWaits(
    WidgetTester tester, {
    int height = 1080,
    int? width,
  }) async {
    for (var i = 0; i < 3; i++) {
      await goesOn(tester, height: height, width: width);
      await waits(tester, height: height, width: width);
    }
  }

  /// The film gets a tenth of what it needs: it goes on for a second, and stands
  /// for ten, [times] over. What has come by then is told each
  /// second. It ends early where [until] says so.
  Future<void> crawls(
    WidgetTester tester, {
    int times = 1,
    bool Function()? until,
  }) async {
    for (var i = 0; i < times; i++) {
      await goesOn(tester, seconds: 1);
      for (var second = 0; second < 10; second++) {
        await report(
          tester,
          engine,
          state: PlaybackState.buffering,
          position: at,
          buffered: at + _second * second * .1,
          height: 1080,
        );
        await playFor(tester, _second);
        if (until?.call() ?? false) return;
      }
    }
  }

  /// The new source has its first picture, [height] lines tall.
  Future<void> newPicture(WidgetTester tester, int height) async {
    await report(tester, engine, position: at, height: height);
    await settle(tester);
  }

  String? toast(WidgetTester tester) => playerHooks(tester).debugToast?.message;

  /// Ends the film, so that no timer outlives the test.
  Future<void> leave(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(_second * 10);
  }

  testWidgets(
    'the film goes on in a smaller one at the same second, under the bars, and '
    'says so once its picture is there',
    (tester) => online(() async {
      await plays(tester, [_link(1080), _link(720), _link(480)]);
      for (var i = 0; i < 2; i++) {
        await goesOn(tester);
        await waits(tester);
      }
      expect(opens(engine), isEmpty, reason: 'two waits are nothing yet');
      await goesOn(tester);
      await waits(tester);
      expect(opens(engine), [
        'open:https://a.test/720.mp4@${at.inMilliseconds}',
      ]);
      expect(engine.lastKeepPicture, isTrue);
      expect(find.byKey(PlayerKeys.startupView), findsNothing);
      expect(find.byKey(PlayerKeys.controls), findsOneWidget);
      expect(find.text(l10n.playerReconnecting), findsOneWidget);
      expect(toast(tester), isNull, reason: 'it is not so yet');

      await newPicture(tester, 720);
      expect(find.text(l10n.playerReconnecting), findsNothing);
      final said = l10n.playerQualityLoweredSlow('720p', '1080p');
      expect(toast(tester), said);
      expect(find.text(said), findsOneWidget);
      await tester.pump(_second * 5);
      expect(find.text(said), findsOneWidget, reason: 'it takes a second look');

      final panel = session(tester).panelData.value;
      expect(panel.currentSourceIndex, 1);
      expect(panel.failedSources, isEmpty, reason: 'it can be picked again');
      await leave(tester);
    }),
  );

  testWidgets(
    'with no smaller one it goes on in the same quality from another host',
    (tester) => online(() async {
      await plays(tester, [
        _link(1080, from: 'Maple'),
        _link(1080, host: 'b.test', from: 'Cedar'),
      ]);
      await threeWaits(tester);
      expect(opens(engine), [
        'open:https://b.test/1080.mp4@${at.inMilliseconds}',
      ]);
      await newPicture(tester, 1080);
      final said = l10n.playerSourceChangedSlow('Cedar', 'Maple');
      expect(find.text(said), findsOneWidget);
      await leave(tester);
    }),
  );

  testWidgets(
    'a source that calls itself smaller, and is not, is named instead',
    (tester) => online(() async {
      await plays(tester, [
        _link(1080, from: 'Maple'),
        _link(720, from: 'Cedar'),
      ]);
      await threeWaits(tester);
      await newPicture(tester, 1080);
      expect(toast(tester), l10n.playerSourceChangedSlow('Cedar', 'Maple'));
      await leave(tester);
    }),
  );

  for (final onTitle in [true, false]) {
    testWidgets(
      'whoever has picked it ${onTitle ? 'on the title\'s page' : 'here'} '
      'keeps it, and hears once where the others are',
      (tester) => online(() async {
        await plays(tester, [
          _link(1080),
          _link(1080, host: 'b.test'),
          _link(720),
        ], picked: onTitle);
        if (!onTitle) {
          playerHooks(tester).debugPickSource(1);
          await settle(tester);
          await newPicture(tester, 1080);
          engine.calls.clear();
        }
        await threeWaits(tester);
        expect(opens(engine), isEmpty);
        final said = l10n.playerTooSlowOffer(l10n.options, l10n.sources);
        expect(find.text(said), findsOneWidget);
        await goesOn(tester);
        expect(find.text(said), findsNothing);

        await threeWaits(tester);
        expect(opens(engine), isEmpty);
        expect(find.text(said), findsNothing);
        await leave(tester);
      }),
    );
  }

  testWidgets(
    'where Play has taken the first link of the title\'s page, nobody has picked '
    'it',
    (tester) => online(() async {
      await plays(tester, [_link(1080), _link(720)], handed: true);
      await threeWaits(tester);
      expect(opens(engine).single, startsWith('open:https://a.test/720.mp4@'));
      await leave(tester);
    }),
  );

  testWidgets(
    'a smaller one that is too slow as well stays, and the others are offered',
    (tester) => online(() async {
      await plays(tester, [_link(1080), _link(720), _link(480)]);
      await threeWaits(tester);
      await newPicture(tester, 720);
      // Until it has played for half a minute the film may go back.
      await goesOn(tester, seconds: 32, height: 720);
      await threeWaits(tester, height: 720);
      expect(opens(engine), hasLength(1));
      expect(
        toast(tester),
        l10n.playerTooSlowOffer(l10n.options, l10n.sources),
      );
      await leave(tester);
    }),
  );

  testWidgets(
    'one that will not play gives the film back to the slow one, under the bars '
    'and without a word',
    (tester) => online(() async {
      await plays(tester, [_link(1080), _link(720), _link(480)]);
      await threeWaits(tester);
      expect(opens(engine), hasLength(1));
      engine.fail(FailureKind.source);
      for (var i = 0; i < 40 && opens(engine).length < 2; i++) {
        await tester.pump(const Duration(milliseconds: 250));
        expect(find.byKey(PlayerKeys.startupView), findsNothing);
      }
      expect(
        opens(engine).last,
        'open:https://a.test/1080.mp4@${at.inMilliseconds}',
      );
      expect(engine.lastKeepPicture, isTrue);
      await newPicture(tester, 1080);
      expect(toast(tester), isNull);
      expect(session(tester).panelData.value.failedSources, {1});

      // It is still too slow, and the next one has a try.
      await goesOn(tester, seconds: 32);
      await threeWaits(tester);
      expect(
        opens(engine).last,
        'open:https://a.test/480.mp4@${at.inMilliseconds}',
      );
      await leave(tester);
    }),
  );

  testWidgets(
    'one that breaks after the change was said gives the film back with a word',
    (tester) => online(() async {
      await plays(tester, [_link(1080), _link(720)]);
      await threeWaits(tester);
      await newPicture(tester, 720);
      expect(toast(tester), l10n.playerQualityLoweredSlow('720p', '1080p'));
      engine.fail(FailureKind.source);
      for (var i = 0; i < 40 && opens(engine).length < 2; i++) {
        await tester.pump(const Duration(milliseconds: 250));
      }
      expect(opens(engine).last, startsWith('open:https://a.test/1080.mp4@'));
      await newPicture(tester, 1080);
      // Each toast has its time, and this one comes after the first.
      await tester.pump(_second * 6);
      await tester.pump(_second);
      expect(toast(tester), l10n.playerSourceRestoredPrevious);
      await leave(tester);
    }),
  );

  group('one that nobody has looked at so far is asked first', () {
    /// Only the first three are looked at before the film begins.
    final first = [
      for (final host in ['a.test', 'b.test', 'c.test'])
        _link(1080, host: host),
    ];
    final fourth = _link(720, host: 'd.test');
    final fifth = _link(480, host: 'e.test');

    ProbeOutcome? known(WidgetTester tester, int row) =>
        session(tester).panelData.value.probes[row];

    testWidgets(
      'and the film stays until it has answered',
      (tester) => online(() async {
        final answer = Completer<http.Response>();
        answers[fourth.url] = () => answer.future;
        await plays(tester, [...first, fourth, fifth]);
        await threeWaits(tester);
        expect(opens(engine), isEmpty);
        expect(engine.calls, isNot(contains('stop')));
        expect(known(tester, 3), ProbeOutcome.trying);
        expect(known(tester, 4), isNull, reason: 'one at a time');
        answer.complete(
          http.Response(
            'x',
            206,
            headers: {
              'content-type': 'video/mp4',
              'content-range': 'bytes 0-1023/5000000',
            },
          ),
        );
        await tester.pump(_second);
        expect(opens(engine).single, startsWith('open:${fourth.url}@'));
        await leave(tester);
      }),
    );

    testWidgets(
      'and a dead one costs the film nothing: the next one is asked',
      (tester) => online(() async {
        answers[fourth.url] = () => http.Response('', 404);
        await plays(tester, [...first, fourth, fifth]);
        await threeWaits(tester);
        await tester.pump(_second);
        expect(opens(engine).single, startsWith('open:${fifth.url}@'));
        expect(known(tester, 3), ProbeOutcome.gone);
        expect(known(tester, 4), ProbeOutcome.healthy);
        await leave(tester);
      }),
    );

    testWidgets(
      'and one that is only busy is no dead one',
      (tester) => online(() async {
        answers[fourth.url] = () => http.Response('', 503);
        await plays(tester, [...first, fourth, fifth]);
        await threeWaits(tester);
        await tester.pump(_second);
        expect(opens(engine).single, startsWith('open:${fourth.url}@'));
        await leave(tester);
      }),
    );

    testWidgets(
      'and one that sends its film only from the start is passed over',
      (tester) => online(() async {
        answers[fourth.url] = () =>
            http.Response('x', 200, headers: {'content-type': 'video/mp4'});
        await plays(tester, [...first, fourth]);
        await threeWaits(tester);
        await tester.pump(_second);
        // There is no smaller one, and the same picture elsewhere.
        expect(opens(engine).single, startsWith('open:${first[1].url}@'));
        expect(known(tester, 3), ProbeOutcome.unseekable);
        await leave(tester);
      }),
    );
  });

  testWidgets(
    'a server that refuses the film is not a slow one, however often it waits',
    (tester) => online(() async {
      await plays(tester, [_link(1080), _link(720)]);
      for (var i = 0; i < 3; i++) {
        await goesOn(tester);
        engine.fail(FailureKind.expired, recoverable: true, httpStatus: 403);
        await waits(tester);
      }
      expect(opens(engine), isEmpty);
      await leave(tester);
    }),
  );

  testWidgets(
    'one that names another language is passed over',
    (tester) => online(() async {
      await plays(tester, [
        _link(1080, says: ' English'),
        _link(720, says: ' Hindi'),
        _link(480, says: ' English'),
      ]);
      await threeWaits(tester);
      expect(opens(engine).single, startsWith('open:https://a.test/480.mp4@'));
      await leave(tester);
    }),
  );

  testWidgets(
    'the waits before the same source opened again count',
    (tester) => online(() async {
      await plays(tester, [_link(1080), _link(720)]);
      for (var i = 0; i < 2; i++) {
        await goesOn(tester);
        await waits(tester);
      }
      engine.fail(FailureKind.network);
      for (var i = 0; i < 80 && opens(engine).isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 250));
      }
      expect(opens(engine).single, startsWith('open:https://a.test/1080.mp4@'));
      await newPicture(tester, 1080);
      await goesOn(tester);
      await waits(tester);
      expect(opens(engine).last, startsWith('open:https://a.test/720.mp4@'));
      await leave(tester);
    }),
  );

  group('a server at a tenth of the rate', () {
    testWidgets(
      'is left, though the film never gets out of its first wait',
      (tester) => online(() async {
        await plays(tester, [_link(1080), _link(720)]);
        await goesOn(tester);
        await crawls(tester, times: 2);
        expect(opens(engine), isEmpty, reason: 'it has stood for 20 s only');
        await crawls(tester, times: 2);
        expect(
          opens(engine).single,
          startsWith('open:https://a.test/720.mp4@'),
        );
        await newPicture(tester, 720);
        expect(toast(tester), l10n.playerQualityLoweredSlow('720p', '1080p'));
        await leave(tester);
      }),
    );

    testWidgets(
      'stays where it was picked, and the others are offered',
      (tester) => online(() async {
        await plays(tester, [_link(1080), _link(720)], picked: true);
        await goesOn(tester);
        await crawls(tester, times: 2);
        expect(toast(tester), isNull, reason: 'it has stood for 20 s only');
        // The message goes by itself after a while.
        await crawls(tester, times: 2, until: () => toast(tester) != null);
        expect(opens(engine), isEmpty);
        expect(
          toast(tester),
          l10n.playerTooSlowOffer(l10n.options, l10n.sources),
        );
        await leave(tester);
      }),
    );

    testWidgets(
      'and one that is silent is left to recovery',
      (tester) => online(() async {
        await plays(tester, [_link(1080), _link(720)]);
        await goesOn(tester);
        await waits(tester, seconds: 45);
        // That asks for the same one again.
        expect(
          opens(engine),
          everyElement(startsWith('open:https://a.test/1080.mp4@')),
        );
        expect(toast(tester), isNull);
        await leave(tester);
      }),
    );
  });

  group('by the figures of the engine', () {
    void tells({required int line, required int film}) =>
        engine.statsNow = PlaybackStats(
          extra: {
            'networkBytesPerSecond': '${line ~/ 8}',
            'filmBitsPerSecond': '$film',
          },
        );

    testWidgets(
      'a line that gives enough is not to blame, and nobody asks before the '
      'film has waited',
      (tester) => online(() async {
        tells(line: 9000000, film: 8000000);
        await plays(tester, [_link(1080), _link(720)]);
        await goesOn(tester, seconds: 4);
        expect(engine.statsAsked, 0);
        await goesOn(tester);
        await threeWaits(tester);
        await goesOn(tester);
        await waits(tester);
        expect(engine.statsAsked, greaterThan(4));
        expect(opens(engine), isEmpty);
        await leave(tester);
      }),
    );

    testWidgets(
      'one that gives less is',
      (tester) => online(() async {
        tells(line: 5000000, film: 8000000);
        await plays(tester, [_link(1080), _link(720)]);
        await threeWaits(tester);
        expect(opens(engine), hasLength(1));
        await leave(tester);
      }),
    );
  });

  /// The server refuses the engine, which goes on asking.
  Future<void> refuses(WidgetTester tester) async {
    engine.fail(FailureKind.expired, httpStatus: 403, recoverable: true);
    await settle(tester);
  }

  /// The film has gone on in the smaller one because the other was too slow, and
  /// not because it failed.
  Future<void> expectChanged(WidgetTester tester) async {
    expect(opens(engine).single, startsWith('open:https://a.test/720.mp4@'));
    await newPicture(tester, 720);
    expect(toast(tester), l10n.playerQualityLoweredSlow('720p', '1080p'));
    expect(session(tester).panelData.value.failedSources, isEmpty);
  }

  testWidgets(
    'one whose server has let the engine in again counts, also with a new link in '
    'reserve',
    (tester) => online(() async {
      await plays(
        tester,
        [_link(1080), _link(720)],
        renewed: [
          _link(1080, age: 'new'),
          _link(720),
        ],
      );
      // Enough is loaded, so that the new link has time.
      Future<void> loaded(int seconds, {int plays = 3}) async {
        await report(
          tester,
          engine,
          position: at,
          buffered: at + _second * seconds,
          height: 1080,
        );
        await playFor(tester, _second * plays);
        at += _second * plays;
      }

      // Nobody asks for one again that has only just come.
      await loaded(120, plays: 70);
      await loaded(40);
      await refuses(tester);
      await loaded(37);
      // The server lets it in again.
      await loaded(60);
      await loaded(60);
      expect(opens(engine), isEmpty);
      await threeWaits(tester);
      await expectChanged(tester);
      await leave(tester);
    }),
  );

  group('nothing changes', () {
    testWidgets(
      'after one dip of twenty seconds',
      (tester) => online(() async {
        await plays(tester, [_link(1080), _link(720)]);
        await goesOn(tester);
        await crawls(tester, times: 2);
        for (var i = 0; i < 5; i++) {
          await goesOn(tester);
        }
        expect(opens(engine), isEmpty);
        expect(toast(tester), isNull);
        await leave(tester);
      }),
    );

    testWidgets(
      'after three jumps that took their time',
      (tester) => online(() async {
        await plays(tester, [_link(1080), _link(720)]);
        for (var i = 0; i < 4; i++) {
          await goesOn(tester);
          at += const Duration(minutes: 5);
          await playerHooks(tester).debugPlayback.seekTo(at);
          await waits(tester);
        }
        expect(opens(engine), isEmpty);
        expect(toast(tester), isNull);
        await leave(tester);
      }),
    );

    testWidgets(
      'where the film is hurried on, and the line is good enough for it',
      (tester) => online(() async {
        await plays(tester, [_link(1080), _link(720)]);
        rate = 2;
        await threeWaits(tester);
        await goesOn(tester);
        await waits(tester);
        expect(opens(engine), isEmpty);
        expect(toast(tester), isNull);
        await leave(tester);
      }),
    );

    testWidgets(
      'while its server refuses the engine: only what it waits for once it is '
      'let in counts',
      (tester) => online(() async {
        await plays(tester, [_link(1080), _link(720)]);
        for (var i = 0; i < 2; i++) {
          await goesOn(tester);
          await waits(tester);
        }
        await goesOn(tester);
        await refuses(tester);
        await waits(tester, seconds: 5);
        expect(opens(engine), isEmpty);
        expect(toast(tester), isNull);

        // More is loaded, and more again: it is let in.
        for (var i = 0; i < 3; i++) {
          await goesOn(tester);
        }
        await waits(tester);
        await expectChanged(tester);
        await leave(tester);
      }),
    );

    testWidgets(
      'in a small window, which has no room for a word',
      (tester) => online(() async {
        await plays(tester, [_link(1080), _link(720)]);
        engine.send(const PipChanged(true));
        await settle(tester);
        await threeWaits(tester);
        expect(opens(engine), isEmpty);
        await leave(tester);
      }),
    );

    testWidgets(
      'while it is being found out whether several connections help',
      (tester) => online(() async {
        final answer = Completer<bool>();
        finds = () => answer.future;
        await plays(tester, [_link(1080), _link(720)]);
        await threeWaits(tester);
        expect(opens(engine), isEmpty);
        answer.complete(false);
        await tester.pump(_second);
        expect(opens(engine), hasLength(1), reason: 'the wait is still on');
        await leave(tester);
      }),
    );

    testWidgets(
      'where they do help: the film goes on in its own source that way',
      (tester) => online(() async {
        final answer = Completer<bool>();
        finds = () => answer.future;
        await plays(tester, [_link(1080), _link(720)]);
        await threeWaits(tester);
        answer.complete(true);
        await tester.pump(_second);
        expect(
          opens(engine).single,
          'open:http://127.0.0.1:9000/slowHost/1@${at.inMilliseconds}',
        );
        expect(session(tester).panelData.value.currentSourceIndex, 0);
        await leave(tester);
      }),
    );
  });

  group('a stream', () {
    final links = [_link(1080, type: 'm3u8'), _link(720)];

    testWidgets(
      'whose quality the engine changes by itself is left to it',
      (tester) => online(() async {
        await plays(tester, links);
        engine.setTracks([_video(1080), _video(720)]);
        await settle(tester);
        await threeWaits(tester);
        expect(opens(engine), isEmpty);
        expect(toast(tester), isNull);
        await leave(tester);
      }),
    );

    testWidgets(
      'with one quality only is left as a file is',
      (tester) => online(() async {
        await plays(tester, links);
        engine.setTracks([_video(1080)]);
        await settle(tester);
        await threeWaits(tester);
        expect(opens(engine), hasLength(1));
        await leave(tester);
      }),
    );

    testWidgets(
      'that the engine leaves in its quality is left as a file is, and has its '
      'lower ones in that tab',
      (tester) => online(() async {
        for (final all in [links, links.take(1).toList()]) {
          engine = FakePlayerEngine(
            capabilities: FakePlayerEngine.everything.copyWith(
              adaptiveBitrate: false,
            ),
          );
          at = const Duration(minutes: 10);
          await plays(tester, all);
          engine.setTracks([_video(1080), _video(720)]);
          await settle(tester);
          await threeWaits(tester);
          expect(opens(engine), hasLength(all.length - 1));
          if (all.length == 1) {
            expect(
              toast(tester),
              l10n.playerTooSlowOffer(l10n.options, l10n.playerQuality),
            );
          }
          await leave(tester);
        }
      }),
    );

    testWidgets(
      'that was held to a lower quality for the device is not left to the '
      'engine',
      (tester) => online(() async {
        await plays(tester, [_link(2160, type: 'm3u8')], height: 2160);
        engine.setTracks([_video(2160), _video(1080), _video(480)]);
        await settle(tester);
        var pictures = 0;
        for (var i = 0; i < 4; i++) {
          pictures += 60;
          engine.statsNow = PlaybackStats(
            droppedFrames: pictures,
            renderedFrames: pictures,
          );
          await goesOn(tester, seconds: 5, height: 2160);
        }
        expect(engine.calls, contains('track:video:v1080'));
        await threeWaits(tester);
        expect(opens(engine), isEmpty);
        expect(
          toast(tester),
          l10n.playerTooSlowOffer(l10n.options, l10n.playerQuality),
        );
        await leave(tester);
      }),
    );

    testWidgets(
      'at the smallest of them goes on in a stream from another host',
      (tester) => online(() async {
        await plays(tester, [
          _link(1080, type: 'm3u8'),
          _link(720, host: 'b.test'),
          _link(1080, host: 'c.test', from: 'Gamma', type: 'm3u8'),
        ]);
        engine.setTracks([_video(1080), _video(360)]);
        await settle(tester);
        // The engine may still go down.
        await threeWaits(tester);
        expect(opens(engine), isEmpty);
        await threeWaits(tester, height: 360);
        expect(
          opens(engine).last,
          startsWith('open:https://c.test/1080.m3u8@'),
        );
        await newPicture(tester, 480);
        expect(toast(tester), l10n.playerSourceChangedSlow('Gamma', 'Alpha'));
        await leave(tester);
      }),
    );

    testWidgets(
      'at the smallest of them is judged by what it waits for there, also where '
      'the film is a wide one',
      (tester) => online(() async {
        await plays(tester, [
          _link(1080, type: 'm3u8'),
          _link(1080, host: 'c.test', type: 'm3u8'),
        ]);
        engine.setTracks([_video(804, width: 1920), _video(268, width: 640)]);
        await settle(tester);
        for (var i = 0; i < 2; i++) {
          await goesOn(tester, height: 804, width: 1920);
          await waits(tester, height: 804, width: 1920);
        }
        await goesOn(tester, height: 268, width: 640);
        await waits(tester, height: 268, width: 640);
        expect(opens(engine), isEmpty, reason: 'only one of them was here');
        await threeWaits(tester, height: 268, width: 640);
        expect(
          opens(engine).last,
          startsWith('open:https://c.test/1080.m3u8@'),
        );
        await leave(tester);
      }),
    );

    testWidgets(
      'whose quality was picked says nothing of the file after it',
      (tester) => online(() async {
        await plays(tester, [..._linksWithFiles]);
        engine.setTracks([_video(1080), _video(720)]);
        await settle(tester);
        session(tester).pickQuality(1080);
        await settle(tester);
        engine.fail(FailureKind.source);
        for (var i = 0; i < 40 && opens(engine).isEmpty; i++) {
          await tester.pump(const Duration(milliseconds: 250));
        }
        expect(opens(engine).last, startsWith('open:https://b.test/1080.mp4@'));
        await newPicture(tester, 1080);
        await goesOn(tester, seconds: 32);
        await threeWaits(tester);
        expect(opens(engine).last, startsWith('open:https://a.test/720.mp4@'));
        await leave(tester);
      }),
    );

    testWidgets(
      'whose quality the viewer has picked has the others in that tab',
      (tester) => online(() async {
        await plays(tester, [links.first]);
        engine.setTracks([_video(1080), _video(720)]);
        await settle(tester);
        session(tester).pickQuality(1080);
        await settle(tester);
        await threeWaits(tester);
        expect(opens(engine), isEmpty);
        expect(
          toast(tester),
          l10n.playerTooSlowOffer(l10n.options, l10n.playerQuality),
        );
        await leave(tester);
      }),
    );
  });
}
