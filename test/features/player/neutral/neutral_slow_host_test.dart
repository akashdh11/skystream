/// A film whose server slows each connection: found out while it plays, and
/// opened once more through the app's proxy, which reads it over several.
library;

import 'dart:async' show Completer;

import 'package:flutter/widgets.dart'
    show AppLifecycleState, SizedBox, ValueNotifier;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show StreamResult;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/features/library/presentation/history_provider.dart';
import 'package:skystream/features/player/application/slow_hosts.dart';
import 'package:skystream/features/player/application/source_check_provider.dart';
import 'package:skystream/features/player/data/proxy/proxy_providers.dart';

import '../support/neutral_player_harness.dart';
import '../support/player_finders.dart';
import '../support/recording_gateways.dart';
import '../support/slow_host_findings.dart';
import '../vlc_screen_harness.dart';

const _film = StreamResult(url: 'https://a.test/x.mp4', source: 'A');
const _list = StreamResult(url: 'https://a.test/x.m3u8', source: 'A list');

/// [_film] as the engine gets it.
final _source = RemoteSource(
  uri: Uri.parse(_film.url),
  mediaType: MediaType.progressive,
);

const _channel = StreamResult(url: 'https://a.test/live/2.ts', source: 'TV');

const _direct = 'open:https://a.test/x.mp4';

/// The [n]th source that the gateway wrapped.
String _openWrapped(int n) => 'open:http://127.0.0.1:9000/slowHost/$n';

/// A proxy that takes its time.
final class _SlowGateway extends RecordingGateway {
  final Completer<void> ready = Completer<void>();

  @override
  Future<RemoteSource> wrap(RemoteSource source, ProxyReason reason) async {
    await ready.future;
    return super.wrap(source, reason);
  }
}

void main() {
  late FakePlayerEngine engine;
  late RecordingGateway gateway;
  late SlowHosts hosts;

  /// What was measured: the source's address, and the place in percent.
  late List<String> measured;

  /// How long each of these may take.
  late List<Duration?> limits;

  /// The sources whose trial was ended.
  late List<String> ended;

  /// Whether a measurement finds that several connections help.
  late Future<bool> Function() finds;

  /// What is known of servers after a start of the app: nothing.
  SlowHosts fresh() => SlowHosts(
    (source, {required at, required lasts, required within}) async {
      measured.add('${source.uri} ${(at * 100).round()}');
      limits.add(within);
      return await finds() ? kSlowsEach : null;
    },
    ends: (source) => ended.add('${source.uri}'),
    reads: toldNobody,
  );

  setUp(() {
    installEngineMocks();
    engine = FakePlayerEngine();
    gateway = RecordingGateway();
    measured = [];
    limits = [];
    ended = [];
    finds = () async => true;
    hosts = fresh();
  });
  tearDown(removeEngineMocks);

  Future<void> open(
    WidgetTester tester, [
    List<StreamResult> sources = const [_film],
    RecordingWatchHistory? history,
    bool shows = true,
  ]) async {
    await pumpPlayerOn(
      tester,
      engine,
      preloadedStreams: sources,
      overrides: [
        sourceCheckProvider.overrideWithValue(goneCheck),
        proxyGatewayProvider.overrideWithValue(gateway),
        slowHostsProvider.overrideWithValue(hosts),
        if (history != null) watchHistoryProvider.overrideWith(() => history),
      ],
    );
    if (shows) await firstFrame(tester, engine);
  }

  /// The film opens for [seconds] and shows nothing. By how much it is loaded
  /// from its place [at] on says [loaded], in seconds, for each time; null where
  /// the engine can't tell.
  Future<void> opening(
    WidgetTester tester,
    double seconds, {
    double at = 0,
    double from = 0,
    double Function(double time)? loaded,
    Duration duration = filmLength,
  }) async {
    for (var time = from; time < from + seconds; time += 0.5) {
      await report(
        tester,
        engine,
        state: PlaybackState.opening,
        position: _seconds(at),
        duration: duration,
        buffered: loaded == null ? Duration.zero : _seconds(at + loaded(time)),
      );
      await playFor(tester, const Duration(milliseconds: 500));
    }
  }

  /// What an engine says that knows how fast a film comes and how fast it is
  /// played, in bits a second.
  PlaybackStats line({int? brings, int? film}) => PlaybackStats(
    route: 'fake',
    extra: {
      if (brings != null) 'networkBytesPerSecond': '${brings ~/ 8}',
      if (film != null) 'filmBitsPerSecond': '$film',
    },
  );

  Future<void> leave(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  }

  /// The film plays [seconds] from [from] on, with [ahead] in hand at first,
  /// while [rate] of what is played comes. What is in hand at the end.
  Future<double> play(
    WidgetTester tester,
    double seconds, {
    double from = 600,
    double ahead = 12,
    double rate = 0.4,
  }) async {
    var inHand = ahead;
    for (var played = 0.0; played <= seconds; played += 0.25) {
      inHand = ahead + played * (rate - 1);
      await report(
        tester,
        engine,
        position: _seconds(from + played),
        buffered: _seconds(from + played + inHand),
      );
      await playFor(tester, const Duration(milliseconds: 250));
    }
    return inHand;
  }

  /// It plays nine seconds [from] a place on, and runs low by then: its server
  /// is measured with a little more than four seconds in hand, which are left at
  /// the end.
  Future<void> runsLow(WidgetTester tester, {double from = 600}) =>
      play(tester, 9, from: from, ahead: 7, rate: 0.7);

  testWidgets(
    'it is measured once, and opens again when little is ahead',
    variant: texturePlatform,
    (tester) async {
      await open(tester);
      final inHand = await play(tester, 9);
      expect(inHand, greaterThan(6));
      expect(measured, isEmpty, reason: 'enough is ahead');

      await play(tester, 3, from: 609.25, ahead: 6.45);
      expect(measured, ['https://a.test/x.mp4 11']);
      expect(opens(engine).first, '$_direct@0');
      expect(opens(engine), hasLength(2));
      expect(opens(engine).last, startsWith('${_openWrapped(1)}@61'));
      expect(opens(engine).last, isNot(endsWith(':paused')));

      await firstFrame(tester, engine);
      await play(tester, 10, from: 612, ahead: 9, rate: 0.4);
      expect(opens(engine), hasLength(2), reason: 'it has its several now');
      expect(measured, hasLength(1));
      await leave(tester);
      expect(gateway.out, isEmpty);
    },
  );

  testWidgets(
    'it goes on as it is where several would bring no more than it had by '
    'itself',
    variant: texturePlatform,
    (tester) async {
      await open(tester);
      engine.statsNow = line(brings: 8 * 3000000);
      await play(tester, 9);
      await play(tester, 3, from: 609.25, ahead: 6.45);
      expect(measured, hasLength(1));
      await play(tester, 3, from: 612.5, ahead: 4.5);
      expect(opens(engine), hasLength(1));
      await leave(tester);

      engine = FakePlayerEngine()..statsNow = line(brings: 8 * 1000000);
      hosts = fresh();
      await open(tester);
      await play(tester, 9);
      await play(tester, 3, from: 609.25, ahead: 6.45);
      expect(opens(engine), hasLength(2));
      await leave(tester);
    },
  );

  testWidgets(
    'a film that waits opens again as soon as the answer is there',
    variant: texturePlatform,
    (tester) async {
      final answer = Completer<bool>();
      finds = () => answer.future;
      await open(tester);
      await play(tester, 2, ahead: 1.5);
      expect(measured, isEmpty);
      const there = Duration(seconds: 602);
      await report(
        tester,
        engine,
        state: PlaybackState.buffering,
        position: there,
        buffered: there,
      );
      // What loads is judged after four seconds of it, and the downloads have
      // one to say whether one rests for the film.
      await playFor(tester, const Duration(seconds: 1));
      expect(measured, isEmpty);
      await playFor(tester, const Duration(milliseconds: 2500));
      expect(measured, hasLength(1));
      expect(opens(engine), hasLength(1));

      answer.complete(true);
      await playFor(tester, const Duration(seconds: 1));
      expect(opens(engine).last, '${_openWrapped(1)}@602000');
      await leave(tester);
    },
  );

  testWidgets(
    'a film that stands before a second of it was played is measured too, and '
    'not for a short wait',
    variant: texturePlatform,
    (tester) async {
      Future<void> standsAt(double at, {required Duration time}) async {
        await report(
          tester,
          engine,
          state: PlaybackState.buffering,
          position: _seconds(at),
          buffered: _seconds(at),
        );
        await playFor(tester, time);
      }

      await open(tester);
      // As much as some devices start with.
      await play(tester, 0.75, from: 0, ahead: 0.75, rate: 0);
      await standsAt(0.75, time: const Duration(milliseconds: 500));
      await play(tester, 5, from: 0.75, ahead: 12, rate: 1);
      expect(measured, isEmpty, reason: 'it goes on at once');

      await leave(tester);
      engine = FakePlayerEngine();
      await open(tester);
      await play(tester, 0.75, from: 0, ahead: 0.75, rate: 0);
      await standsAt(0.75, time: const Duration(seconds: 6));
      expect(measured, hasLength(1));
      await leave(tester);
    },
  );

  group('a film that has shown nothing yet', () {
    testWidgets(
      'and gets too little is measured after some seconds, and opens again',
      variant: texturePlatform,
      (tester) async {
        await open(tester, const [_film], null, false);
        await opening(tester, 5, loaded: (time) => time * 0.15);
        expect(measured, isEmpty, reason: 'any film may take that long');
        await opening(tester, 3, from: 5, loaded: (time) => time * 0.15);
        expect(measured, ['https://a.test/x.mp4 0']);
        expect(opens(engine), ['$_direct@0', '${_openWrapped(1)}@0']);
        await firstFrame(tester, engine);
        await play(tester, 20, from: 1, rate: 1.5);
        expect(opens(engine), hasLength(2));
        await leave(tester);
      },
    );

    testWidgets(
      'is measured by what the engine says of the line, where it can\'t tell '
      'how much is there',
      variant: texturePlatform,
      (tester) async {
        engine.statsNow = line(brings: 3200000, film: 21000000);
        await open(tester, const [_film], null, false);
        await opening(tester, 9);
        expect(measured, hasLength(1));
        expect(opens(engine).last, '${_openWrapped(1)}@0');
        await leave(tester);
      },
    );

    testWidgets(
      'is let be with enough ahead for a picture: it waits for something else',
      variant: texturePlatform,
      (tester) async {
        // The buffer is full after three seconds, or the film is that short.
        for (final (full, duration) in [
          (8.0, filmLength),
          (4.0, const Duration(seconds: 12)),
        ]) {
          engine = FakePlayerEngine();
          await open(tester, const [_film], null, false);
          await opening(
            tester,
            12,
            loaded: (time) => time < 3 ? time * full / 3 : full,
            duration: duration,
          );
          expect(measured, isEmpty, reason: '$full');
          expect(opens(engine), hasLength(1));
          await leave(tester);
        }
        // An engine that can't tell that says how many bytes it has.
        engine = FakePlayerEngine()
          ..statsNow = PlaybackStats(
            route: 'fake',
            bufferedBytes: 15000000,
            extra: line(brings: 0, film: 21000000).extra,
          );
        await open(tester, const [_film], null, false);
        await opening(tester, 12);
        expect(measured, isEmpty);
        await leave(tester);
      },
    );

    testWidgets(
      'is measured no further once it is left, and not in what follows',
      variant: texturePlatform,
      (tester) async {
        final answer = Completer<bool>();
        finds = () => answer.future;
        await open(tester, const [_film], null, false);
        await opening(tester, 9, loaded: (time) => time * 0.15);
        expect(measured, hasLength(1));
        expect(ended, isEmpty);
        await leave(tester);
        expect(ended, ['https://a.test/x.mp4']);
        answer.complete(false);
        await tester.pump();
      },
    );

    testWidgets(
      'and is refused while its server is measured opens once more, through '
      'the proxy',
      variant: texturePlatform,
      (tester) async {
        for (final status in [403, 429, 503]) {
          engine = FakePlayerEngine();
          gateway = RecordingGateway();
          measured.clear();
          final answer = Completer<bool>();
          finds = () => answer.future;
          await open(tester, const [_film], null, false);
          await opening(tester, 9, loaded: (time) => time * 0.15);
          expect(measured, hasLength(1), reason: '$status');
          engine.fail(
            status == 403 ? FailureKind.expired : FailureKind.network,
            httpStatus: status,
          );
          await settle(tester);
          expect(opens(engine), [
            '$_direct@0',
            '${_openWrapped(1)}@0',
          ], reason: '$status');
          expect(ended, isNotEmpty);
          answer.complete(false);
          await leave(tester);
          // The next film's server is another one.
          hosts = fresh();
        }
      },
    );

    testWidgets(
      'is let be where nothing says that too little comes',
      variant: texturePlatform,
      (tester) async {
        // The engine doesn't know the film, or the line; the line is wide
        // enough, or the film's length isn't known.
        for (final (says, duration) in [
          (line(), filmLength),
          (line(brings: 3200000), filmLength),
          (line(film: 21000000), filmLength),
          (line(brings: 20000000, film: 21000000), filmLength),
          (line(brings: 3200000, film: 21000000), Duration.zero),
        ]) {
          engine = FakePlayerEngine()..statsNow = says;
          await open(tester, const [_film], null, false);
          await opening(tester, 10, duration: duration);
          expect(measured, isEmpty);
          expect(opens(engine), hasLength(1));
          await leave(tester);
        }
      },
    );

    testWidgets(
      'is let be while more comes by the second',
      variant: texturePlatform,
      (tester) async {
        await open(tester, const [_film], null, false);
        await opening(tester, 9, loaded: (time) => time * time * time * 0.004);
        expect(measured, isEmpty);
        await leave(tester);

        engine = FakePlayerEngine();
        await open(tester, const [_film], null, false);
        for (var time = 0; time < 9; time++) {
          engine.statsNow = line(brings: 300000 << time, film: 90000000);
          await opening(tester, 1);
        }
        expect(measured, isEmpty);
        await leave(tester);
      },
    );

    testWidgets(
      'begins where the viewer wants it by then, and paused if they paused it',
      variant: texturePlatform,
      (tester) async {
        final slow = _SlowGateway();
        gateway = slow;
        await open(tester, const [_film], null, false);
        await opening(tester, 8, loaded: (time) => time * 0.15);
        expect(hosts.knows(_source), isTrue);
        expect(opens(engine), hasLength(1), reason: 'the proxy is not ready');
        final playback = playerHooks(tester).debugSession.playback;
        await playback.seekTo(const Duration(seconds: 700));
        await playback.pause();
        slow.ready.complete();
        await settle(tester);
        expect(opens(engine).last, '${_openWrapped(1)}@700000:paused');
        await leave(tester);
      },
    );
  });

  testWidgets(
    'where several connections bring no more it goes on as it was, and is '
    'asked again after five minutes at the earliest',
    variant: texturePlatform,
    (tester) async {
      finds = () async => false;
      await open(tester);
      await runsLow(tester);
      await play(tester, 20, from: 609.25, ahead: 4.2, rate: 0.85);
      expect(measured, hasLength(1));
      expect(opens(engine), hasLength(1));
      expect(hosts.knows(_source), isFalse);

      await playFor(tester, const Duration(minutes: 5));
      await runsLow(tester, from: 900);
      expect(measured, hasLength(2));
      await leave(tester);
    },
  );

  testWidgets(
    'a film that loads as it plays is never measured',
    variant: texturePlatform,
    (tester) async {
      await open(tester);
      await play(tester, 20, ahead: 3, rate: 1);
      expect(measured, isEmpty);
      await leave(tester);
    },
  );

  testWidgets(
    'a film that is all here by then plays to its end',
    variant: texturePlatform,
    (tester) async {
      final answer = Completer<bool>();
      finds = () => answer.future;
      await open(tester);
      final end = engine.current.duration;
      final from = (end - const Duration(seconds: 26)).inSeconds.toDouble();
      await runsLow(tester, from: from);
      expect(measured, hasLength(1));
      answer.complete(true);
      for (var left = 16; left > 0; left--) {
        await report(
          tester,
          engine,
          position: end - Duration(seconds: left),
          buffered: end,
        );
        await playFor(tester, const Duration(seconds: 1));
      }
      expect(hosts.knows(_source), isFalse);
      expect(opens(engine), hasLength(1));
      await leave(tester);
    },
  );

  testWidgets(
    'a film that has recovered by then goes on as it was; when it runs dry '
    'later its server is measured anew',
    variant: texturePlatform,
    (tester) async {
      final answer = Completer<bool>();
      finds = () => answer.future;
      await open(tester);
      await runsLow(tester);
      expect(measured, hasLength(1));
      await play(tester, 4, from: 609.25, ahead: 4.2, rate: 6);
      answer.complete(true);
      await play(tester, 60, from: 613.5, ahead: 20, rate: 1);
      expect(opens(engine), hasLength(1));
      expect(hosts.knows(_source), isFalse);

      await runsLow(tester, from: 673.75);
      await play(tester, 1, from: 683, ahead: 4.2);
      expect(measured, hasLength(2));
      expect(opens(engine), hasLength(2));
      await leave(tester);
    },
  );

  testWidgets(
    'a film whose load gets faster is let be, however little is there',
    variant: texturePlatform,
    (tester) async {
      await open(tester);
      await play(tester, 1.25, ahead: 1.5, rate: 0);
      // It stands, and each second brings twice as much as the one before.
      const there = Duration(milliseconds: 601500);
      var reach = 601.5;
      for (var second = 0; second < 7; second++) {
        for (var part = 0; part < 4; part++) {
          reach += 0.01 * (1 << second);
          await report(
            tester,
            engine,
            state: PlaybackState.buffering,
            position: there,
            buffered: _seconds(reach),
          );
          await playFor(tester, const Duration(milliseconds: 250));
        }
      }
      expect(reach - 601.5, lessThan(6));
      expect(measured, isEmpty);
      await leave(tester);
    },
  );

  testWidgets(
    'with little ahead it is measured before the film stands, where that is '
    'only a matter of seconds',
    variant: texturePlatform,
    (tester) async {
      await open(tester);
      // After four seconds little more than three are ahead, which last for
      // about six, as something still comes.
      await play(tester, 5.5, ahead: 6);
      expect(measured, hasLength(1));
      expect(limits.single, greaterThan(const Duration(seconds: 4)));
      expect(limits.single, lessThan(const Duration(milliseconds: 5500)));
      await leave(tester);
    },
  );

  testWidgets(
    'a jump loads first, however slowly: that says nothing',
    variant: texturePlatform,
    (tester) async {
      await open(tester);
      await play(tester, 3, ahead: 20, rate: 1);
      const there = Duration(seconds: 1200);
      await playerHooks(tester).debugSession.playback.seekTo(there);
      for (var time = 0.0; time < 8; time += 0.25) {
        await report(
          tester,
          engine,
          state: PlaybackState.buffering,
          position: there,
          buffered: there + _seconds(time * 0.3),
        );
        await playFor(tester, const Duration(milliseconds: 250));
      }
      expect(measured, isEmpty);
      await leave(tester);
    },
  );

  testWidgets(
    'with next to nothing ahead it is measured only once the film stands, '
    'where it may be long until then',
    variant: texturePlatform,
    (tester) async {
      await open(tester);
      // By the time that it counts as running dry little more than two seconds
      // are left, and they would last for some more.
      await play(tester, 5, ahead: 3.25, rate: 0.82);
      expect(measured, isEmpty);
      await report(
        tester,
        engine,
        state: PlaybackState.buffering,
        position: _seconds(605.25),
        buffered: _seconds(605.25),
      );
      await playFor(tester, const Duration(seconds: 2));
      expect(measured, hasLength(1));
      await leave(tester);
    },
  );

  testWidgets('paused, it opens only once it plays on and runs dry', (
    tester,
  ) async {
    final answer = Completer<bool>();
    finds = () => answer.future;
    await open(tester);
    await runsLow(tester);
    expect(measured, hasLength(1));
    await report(
      tester,
      engine,
      paused: true,
      position: _seconds(609.25),
      buffered: _seconds(613.25),
    );
    answer.complete(true);
    await playFor(tester, const Duration(seconds: 2));
    expect(hosts.knows(_source), isFalse);
    expect(opens(engine), hasLength(1));

    await play(tester, 6, from: 609.25, ahead: 4);
    expect(measured, hasLength(1));
    expect(opens(engine), hasLength(2));
    await leave(tester);
  }, variant: texturePlatform);

  testWidgets(
    'it plays on until the proxy is ready, and a jump and a pause by then hold',
    variant: texturePlatform,
    (tester) async {
      final wakelock = FakeWakelock.install();
      final slow = _SlowGateway();
      gateway = slow;
      await open(tester);
      await runsLow(tester);
      expect(hosts.knows(_source), isTrue);
      expect(opens(engine), hasLength(1), reason: 'the proxy is not ready');
      expect(wakelock.held, isTrue);

      final playback = playerHooks(tester).debugSession.playback;
      await playback.seekTo(const Duration(seconds: 700));
      await playback.pause();
      await report(
        tester,
        engine,
        paused: true,
        position: const Duration(seconds: 700),
        buffered: const Duration(seconds: 700),
      );
      slow.ready.complete();
      await settle(tester);
      expect(opens(engine).last, '${_openWrapped(1)}@700000:paused');
      expect(wakelock.held, isFalse);
      await leave(tester);
    },
  );

  testWidgets(
    'a jump back until the proxy is ready is the place that is kept',
    variant: texturePlatform,
    (tester) async {
      final slow = _SlowGateway();
      gateway = slow;
      final history = RecordingWatchHistory(engine.calls);
      await open(tester, const [_film], history);
      await runsLow(tester);
      expect(hosts.knows(_source), isTrue);

      const there = Duration(seconds: 300);
      final session = playerHooks(tester).debugSession;
      await session.playback.seekTo(there);
      await report(
        tester,
        engine,
        state: PlaybackState.buffering,
        position: there,
        buffered: there,
      );
      await playFor(tester, const Duration(seconds: 2));
      slow.ready.complete();
      await settle(tester);
      expect(opens(engine).last, '${_openWrapped(1)}@300000');
      expect(session.history.resumePosition, there);

      await play(tester, 12, from: 300);
      await report(
        tester,
        engine,
        paused: true,
        position: const Duration(seconds: 312),
      );
      expect(history.writes.last.position, 312000);
      await leave(tester);
    },
  );

  testWidgets(
    'the wait for another sound track isn\'t the server\'s',
    variant: texturePlatform,
    (tester) async {
      List<TrackInfo> sound(String playing) => [
        for (final id in ['1', '2'])
          TrackInfo(
            ref: TrackRef(TrackType.audio, id),
            label: id,
            language: '',
            selected: id == playing,
          ),
      ];
      await open(tester);
      engine.setTracks(sound('1'));
      await play(tester, 3);
      engine.setTracks(sound('2'));
      const there = Duration(seconds: 603);
      await report(
        tester,
        engine,
        state: PlaybackState.buffering,
        position: there,
        buffered: there,
      );
      await playFor(tester, const Duration(seconds: 3));
      expect(measured, isEmpty);
      await leave(tester);
    },
  );

  testWidgets(
    'without the proxy it opens directly, and only once more',
    variant: texturePlatform,
    (tester) async {
      gateway = RecordingGateway(serves: false);
      await open(tester);
      await runsLow(tester);
      expect(opens(engine), hasLength(2));
      expect(opens(engine).last, startsWith(_direct));
      await play(tester, 12, from: 609.25, ahead: 7);
      expect(opens(engine), hasLength(2));
      expect(measured, hasLength(1));
      await leave(tester);
    },
  );

  testWidgets(
    'the next film from there goes over several at once; a playlist and a '
    'channel from there play as ever',
    variant: texturePlatform,
    (tester) async {
      await hosts.ask(
        _source,
        at: 0,
        lasts: const Duration(hours: 1),
        downloadRests: ValueNotifier(false),
      );
      expect(hosts.takes(_source), isTrue);
      measured.clear();
      for (final (source, first) in [
        (_film, '${_openWrapped(1)}@0'),
        (_list, 'open:${_list.url}@0'),
        (_channel, 'open:${_channel.url}@0'),
      ]) {
        engine = FakePlayerEngine();
        gateway = RecordingGateway();
        await open(tester, [source]);
        expect(opens(engine), [first]);
        // This engine calls the channel a film, and then it is one.
        if (source != _channel) await runsLow(tester);
        expect(opens(engine), [first]);
        expect(measured, isEmpty);
        await leave(tester);
      }
    },
  );

  testWidgets('a playlist is never measured', variant: texturePlatform, (
    tester,
  ) async {
    await open(tester, const [_list]);
    await runsLow(tester);
    expect(measured, isEmpty);
    expect(opens(engine), hasLength(1));
    await leave(tester);
  });

  testWidgets(
    'behind other apps nothing is measured or opened',
    variant: texturePlatform,
    (tester) async {
      await open(tester);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await runsLow(tester);
      expect(measured, isEmpty);
      expect(opens(engine), hasLength(1));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await leave(tester);
    },
  );

  testWidgets(
    'an answer that comes when the player is gone opens nothing, and says '
    'nothing of the next film',
    variant: texturePlatform,
    (tester) async {
      final answer = Completer<bool>();
      finds = () => answer.future;
      await open(tester);
      await runsLow(tester);
      expect(measured, hasLength(1));
      await leave(tester);
      answer.complete(true);
      await tester.pump(const Duration(seconds: 1));
      expect(opens(engine), hasLength(1));
      expect(hosts.knows(_source), isFalse);
    },
  );
}

Duration _seconds(double seconds) =>
    Duration(microseconds: (seconds * 1e6).round());
