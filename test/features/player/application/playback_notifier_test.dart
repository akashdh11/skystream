import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/features/player/application/playback_notifier.dart';
import 'package:skystream/features/player/domain/playback_value.dart';

PlayerSnapshot at(
  PlaybackState state, {
  bool paused = false,
  int seconds = 1,
}) => PlayerSnapshot(
  state: state,
  paused: paused,
  clock: PlaybackClock(
    anchor: Duration(seconds: seconds),
    anchorMicros: 0,
    playing: state == PlaybackState.ready && !paused,
  ),
  duration: const Duration(minutes: 5),
  isSeekable: true,
);

void main() {
  late FakePlayerEngine engine;
  late PlaybackNotifier playback;

  /// What the notifier reads as the time, where a test says so.
  DateTime? time;
  setUp(() {
    time = null;
    engine = FakePlayerEngine();
    playback = withClock(
      Clock(() => time ?? DateTime.now()),
      () => PlaybackNotifier(engine),
    );
  });
  tearDown(() async {
    playback.dispose();
    await engine.dispose();
  });

  test('it plays what it was made with', () {
    expect(playback.capabilities, FakePlayerEngine.everything);
    expect(playback.engine, same(engine));
  });

  test("the film's rate is that of the quality that plays, or else of the "
      'first that tells', () {
    void lists(List<(double?, bool)> videos) => engine.setTracks([
      const TrackInfo(
        ref: TrackRef(TrackType.audio, 'a'),
        label: 'Hindi',
        frameRate: 9,
      ),
      for (final (i, (rate, selected)) in videos.indexed)
        TrackInfo(
          ref: TrackRef(TrackType.video, '$i'),
          label: '$i',
          frameRate: rate,
          selected: selected,
        ),
    ]);

    expect(playback.filmFrameRate, isNull);
    lists([(null, true)]);
    expect(playback.filmFrameRate, isNull);
    lists([(25, false), (50, true)]);
    expect(playback.filmFrameRate, 50);
    lists([(null, true), (25, false), (50, false)]);
    expect(playback.filmFrameRate, 25);
  });

  test('each snapshot becomes one value and one notification', () async {
    var heard = 0;
    playback.addListener(() => heard++);
    engine.emit(at(PlaybackState.opening));
    engine.emit(at(PlaybackState.ready));
    await pumpEventQueue();
    expect(heard, 2);
    expect(playback.value.phase, PlaybackPhase.playing);
    expect(
      playback.cueClock.position,
      greaterThanOrEqualTo(const Duration(seconds: 1)),
    );
  });

  // `testWidgets` for its fake clock: the stall delay is a timer.
  testWidgets(
    'buffering is a stall once it has lasted a second after a picture',
    (tester) async {
      // Its own pair: a listener from setUp starts its timers outside the fake clock.
      final engine = FakePlayerEngine();
      final playback = PlaybackNotifier(engine);
      addTearDown(playback.dispose);
      engine.emit(at(PlaybackState.opening));
      engine.emit(at(PlaybackState.buffering));
      await tester.pump(const Duration(seconds: 5));
      expect(
        playback.value.stalled,
        isFalse,
        reason: 'the first fill is the start, not a stall',
      );
      expect(playback.value.pictured, isFalse);
      engine.emit(at(PlaybackState.ready));
      await tester.pump();
      expect(playback.value.pictured, isTrue);

      var heard = 0;
      playback.addListener(() => heard++);
      engine.emit(at(PlaybackState.buffering));
      await tester.pump(const Duration(milliseconds: 900));
      expect(
        [heard, playback.value.stalled],
        [1, false],
        reason: 'a short wait, a seek say, shows no spinner',
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect([heard, playback.value.stalled], [2, true]);
      engine.emit(at(PlaybackState.buffering, seconds: 2));
      await tester.pump();
      expect(
        playback.value.stalled,
        isTrue,
        reason: 'one stall until it plays again',
      );
      engine.emit(at(PlaybackState.ready, seconds: 2));
      await tester.pump();
      expect(playback.value.stalled, isFalse);

      engine.emit(at(PlaybackState.buffering, paused: true));
      await tester.pump(const Duration(seconds: 5));
      expect(
        playback.value.stalled,
        isFalse,
        reason: 'nobody waits for a paused film',
      );
      engine.emit(at(PlaybackState.opening));
      engine.emit(at(PlaybackState.buffering));
      await tester.pump(const Duration(seconds: 5));
      expect(
        [playback.value.stalled, playback.value.pictured],
        [false, false],
        reason: 'a new open starts over',
      );
    },
  );

  group('while it plays', () {
    late FakePlayerEngine engine;
    late PlaybackNotifier playback;
    late List<int> told;

    /// The pair, made inside the test for its fake clock, on a port's clock
    /// that stands until [pass] moves it.
    void make() {
      debugMonotonicMicros = 0;
      addTearDown(() => debugMonotonicMicros = null);
      engine = FakePlayerEngine();
      playback = PlaybackNotifier(engine);
      addTearDown(playback.dispose);
      told = [];
      playback.addListener(
        () => told.add(playback.value.position.inMilliseconds),
      );
    }

    /// [time] goes by on both clocks.
    Future<void> pass(WidgetTester tester, Duration time) async {
      const step = Duration(milliseconds: 10);
      for (var gone = Duration.zero; gone < time; gone += step) {
        debugMonotonicMicros = debugMonotonicMicros! + step.inMicroseconds;
        await tester.pump(step);
      }
    }

    Future<void> say(
      WidgetTester tester,
      int milliseconds, {
      PlaybackState state = PlaybackState.ready,
      bool paused = false,
      double rate = 1,
    }) async {
      engine.emit(
        PlayerSnapshot(
          state: state,
          paused: paused,
          clock: PlaybackClock(
            anchor: Duration(milliseconds: milliseconds),
            anchorMicros: skyMonotonicMicros(),
            playing: state == PlaybackState.ready && !paused,
            rate: rate,
          ),
          duration: const Duration(seconds: 100),
        ),
      );
      await tester.pump();
    }

    testWidgets(
      'the position is told as each second turns, also when the engine '
      'has nothing new to say',
      (tester) async {
        make();
        await say(tester, 1500);
        told.clear();
        await pass(tester, const Duration(milliseconds: 2900));
        expect([for (final at in told) at ~/ 1000], [2, 3, 4]);
        expect(told.first, lessThan(2050), reason: 'as it turns, not later');

        await say(tester, 4400, rate: 2);
        told.clear();
        await pass(tester, const Duration(milliseconds: 1000));
        expect([for (final at in told) at ~/ 1000], [5, 6]);

        for (final stands in [
          () => say(tester, 7000, paused: true),
          () => say(tester, 7000, state: PlaybackState.buffering),
          () => say(tester, 7000, state: PlaybackState.ended),
        ]) {
          await stands();
          await pass(tester, const Duration(milliseconds: 900));
          told.clear();
          await pass(tester, const Duration(seconds: 3));
          expect(
            told.toSet().difference({7000}),
            isEmpty,
            reason: '${playback.value.phase}',
          );
          expect(playback.value.position, const Duration(seconds: 7));
        }
      },
    );

    testWidgets('the position never passes the length', (tester) async {
      make();
      await say(tester, 98500);
      await pass(tester, const Duration(seconds: 4));
      expect(playback.value.position, const Duration(seconds: 100));
    });

    testWidgets('an engine that says it plays and stays where it is does not '
        'move', (tester) async {
      make();
      await say(tester, 60000, paused: true);
      await pass(tester, const Duration(minutes: 1));
      Future<void> stay(int times) async {
        for (var i = 0; i < times; i++) {
          await pass(tester, const Duration(milliseconds: 250));
          await say(tester, 60000);
        }
      }

      await say(tester, 60000);
      expect(playback.value.moving, isTrue, reason: 'it has just begun');
      await stay(3);
      expect(playback.value.moving, isTrue, reason: 'sound takes its time');
      await stay(1);
      expect(playback.value.moving, isFalse);
      told.clear();
      await stay(8);
      expect(told.toSet(), {60000});
      expect(playback.value.phase, PlaybackPhase.playing);

      await pass(tester, const Duration(milliseconds: 250));
      await say(tester, 60250);
      expect(playback.value.moving, isTrue);
    });
  });

  test(
    'a track change moves the revision and names the tracks that are on',
    () async {
      var heard = 0;
      playback.addListener(() => heard++);
      engine.setTracks(const [
        TrackInfo(
          ref: TrackRef(TrackType.audio, 'a1'),
          label: 'English',
          selected: true,
        ),
        TrackInfo(ref: TrackRef(TrackType.audio, 'a2'), label: 'Hindi'),
        TrackInfo(ref: TrackRef(TrackType.text, 't1'), label: 'English'),
      ]);
      await pumpEventQueue();
      expect(heard, 1);
      expect(playback.value.trackRevision, 1);
      expect(playback.value.activeAudioId, 'a1');
      expect(playback.value.activeTextId, isNull);
    },
  );

  test('pauses and seeks are counted, whoever asks for them', () async {
    engine.emit(at(PlaybackState.opening));
    engine.emit(at(PlaybackState.ready));
    await pumpEventQueue();
    // Readers only compare two readings, so what counts is whether it moved.
    Future<(bool, bool)> moved(FutureOr<void> Function() act) async {
      final before = (playback.pauseRequests, playback.seekRequests);
      await act();
      await pumpEventQueue();
      return (
        playback.pauseRequests != before.$1,
        playback.seekRequests != before.$2,
      );
    }

    expect(await moved(() => playback.pause()), (true, false));
    expect(await moved(() => playback.play()), (false, false));
    expect(await moved(() => playback.seekTo(const Duration(minutes: 1))), (
      false,
      true,
    ));
    expect(
      await moved(() => engine.emit(at(PlaybackState.ready, paused: true))),
      (true, false),
      reason: 'the system\'s controls paused it',
    );
    engine.emit(at(PlaybackState.ready));
    expect(
      await moved(
        () => engine.send(
          const RemoteCommand(RemoteAction.seekForward, handled: true),
        ),
      ),
      (false, true),
    );
    expect(
      await moved(() => engine.send(const RemoteCommand(RemoteAction.next))),
      (false, false),
    );
    expect(await moved(() => engine.stop()), (
      false,
      false,
    ), reason: 'the app lets a source go');
    expect(
      await moved(() => engine.emit(at(PlaybackState.opening, paused: true))),
      (false, false),
      reason: 'the app opened it paused',
    );
    engine.emit(at(PlaybackState.opening));
    expect(
      await moved(() => engine.emit(at(PlaybackState.opening, paused: true))),
      (true, false),
      reason: 'somebody paused it while it opens',
    );
  });

  test('one delay is set without losing the other', () async {
    await playback.setDelays(audio: const Duration(milliseconds: 150));
    await playback.setDelays(subtitles: const Duration(milliseconds: -80));
    expect(playback.value.audioDelay, const Duration(milliseconds: 150));
    expect(playback.value.subtitleDelay, const Duration(milliseconds: -80));
    // The engine hears both each time: the port sets both.
    expect(engine.calls.where((c) => c.startsWith('delays:')), [
      'delays:150:0',
      'delays:150:-80',
    ]);
  });

  test(
    'a new source forgets the tracks and the failure of the one before',
    () async {
      engine.setTracks(const [
        TrackInfo(
          ref: TrackRef(TrackType.audio, 'a1'),
          label: 'English',
          selected: true,
        ),
      ]);
      engine.send(
        const Failed(
          kind: FailureKind.network,
          message: 'HTTP 503',
          httpStatus: 503,
        ),
      );
      await pumpEventQueue();
      expect(
        [playback.value.activeAudioId, playback.value.errorDescription],
        ['a1', 'HTTP 503'],
      );
      final revision = playback.value.trackRevision;
      await engine.open(
        LocalSource(Uri.parse('file:///b.mkv')),
        budget: BufferBudget.test,
      );
      await pumpEventQueue();
      expect(
        [playback.value.activeAudioId, playback.value.errorDescription],
        [null, null],
      );
      expect(
        playback.value.trackRevision,
        revision,
        reason: 'the engine sent no list',
      );
    },
  );

  test(
    'a pause while a source opens keeps the tracks it has named by then',
    () async {
      await engine.open(
        LocalSource(Uri.parse('file:///a.mkv')),
        budget: BufferBudget.test,
      );
      engine.setTracks(const [
        TrackInfo(
          ref: TrackRef(TrackType.audio, 'a1'),
          label: 'English',
          selected: true,
        ),
      ]);
      await playback.pause();
      await pumpEventQueue();
      expect(
        [playback.value.phase, playback.value.paused],
        [PlaybackPhase.opening, true],
      );
      expect(playback.value.activeAudioId, 'a1');
    },
  );

  test('a track that is switched off is no longer on, nor any once the source is let go', () async {
    Future<List<String?>> active(void Function() change) async {
      change();
      await pumpEventQueue();
      return [playback.value.activeAudioId, playback.value.activeTextId];
    }

    TrackInfo track(TrackType type, String id, {bool selected = true}) =>
        TrackInfo(ref: TrackRef(type, id), label: id, selected: selected);
    final sound = track(TrackType.audio, 'a1'),
        text = track(TrackType.text, 't1');
    expect(await active(() => engine.setTracks([sound, text])), ['a1', 't1']);
    expect(
      await active(() => engine.setTracks([sound, text.withSelected(false)])),
      ['a1', null],
    );
    expect(
      await active(() => engine.setTracks([sound.withSelected(false), text])),
      [null, 't1'],
    );
    expect(await active(() => engine.stop()), [null, null]);
  });

  test('the delays outlive the source, as they do in the engine', () async {
    const audio = Duration(milliseconds: 150),
        subtitles = Duration(milliseconds: -80);
    await playback.setDelays(audio: audio, subtitles: subtitles);
    await engine.open(
      LocalSource(Uri.parse('file:///b.mkv')),
      budget: BufferBudget.test,
    );
    engine.becomeReady();
    await pumpEventQueue();
    expect(
      [playback.value.audioDelay, playback.value.subtitleDelay],
      [audio, subtitles],
    );
  });

  test(
    'of the system\'s commands only a seek the engine has made counts',
    () async {
      const seeks = {
        RemoteAction.seekTo,
        RemoteAction.seekForward,
        RemoteAction.seekBackward,
      };
      for (final action in RemoteAction.values) {
        final before = playback.seekRequests;
        engine.send(RemoteCommand(action));
        await pumpEventQueue();
        expect(
          playback.seekRequests,
          before,
          reason: '$action is left to the app',
        );
        engine.send(RemoteCommand(action, handled: true));
        await pumpEventQueue();
        expect(
          playback.seekRequests != before,
          seeks.contains(action),
          reason: '$action',
        );
      }
    },
  );

  test(
    'an engine that puts the film down for want of a viewer has not paused it',
    () async {
      final said = <(PlaybackPhase, bool, int)>[];
      Future<void> after(void Function() change) async {
        change();
        await pumpEventQueue();
        final PlaybackValue(:phase, :paused) = playback.value;
        said.add((phase, paused, playback.pauseRequests));
      }

      Future<void> open() => engine.open(
        TorrentSource(Uri.parse('http://127.0.0.1/film')),
        budget: BufferBudget.test,
      );
      await open();
      await after(engine.becomeReady);
      await after(engine.putDown);
      await after(() => unawaited(open()));
      await after(() => unawaited(playback.pause()));
      await after(engine.takeUp);
      await after(engine.putDown);
      expect(said, [
        (PlaybackPhase.playing, false, 0),
        (PlaybackPhase.paused, false, 0),
        (PlaybackPhase.opening, false, 0),
        (PlaybackPhase.opening, false, 1),
        (PlaybackPhase.opening, true, 2),
        (PlaybackPhase.opening, true, 2),
      ]);
    },
  );

  test(
    'a failure is told at once, also one the engine gets over by itself',
    () async {
      final heard = <(String?, bool)>[];
      playback.addListener(
        () => heard.add((
          playback.value.errorDescription,
          playback.value.hasError,
        )),
      );
      engine.fail(FailureKind.network, recoverable: true, httpStatus: 503);
      await pumpEventQueue();
      expect(heard, [('HTTP 503', false)]);
      engine.fail(FailureKind.source);
      await pumpEventQueue();
      expect(heard.last, ('source', true));
    },
  );

  test(
    'a delay the engine can no longer set does not hold up the other one',
    () async {
      await playback.setDelays(audio: const Duration(milliseconds: 150));
      engine.changeCapabilities(
        FakePlayerEngine.everything.copyWith(audioDelay: false),
      );
      await playback.setDelays(subtitles: const Duration(milliseconds: 50));
      expect(engine.calls.last, 'delays:0:50');
      expect(
        playback.value.audioDelay,
        Duration.zero,
        reason: 'what the engine was told',
      );
      engine.changeCapabilities(
        FakePlayerEngine.everything.copyWith(subtitleDelay: false),
      );
      await playback.setDelays(audio: const Duration(milliseconds: 70));
      expect(engine.calls.last, 'delays:70:0');
    },
  );

  test('going to the live edge is a seek', () async {
    final before = playback.seekRequests;
    await playback.seekToLiveEdge();
    expect(playback.seekRequests, isNot(before));
    expect(engine.calls.last, 'live-edge');
  });

  test('whoever follows the clock reads the new value', () async {
    PlaybackPhase? phase;
    playback.cueClock.addListener(() => phase = playback.value.phase);
    engine.emit(at(PlaybackState.ready));
    await pumpEventQueue();
    expect(phase, PlaybackPhase.playing);
  });

  testWidgets(
    'a long stall is told once, a pause ends it, and nothing is told after dispose',
    (tester) async {
      final engine = FakePlayerEngine();
      final playback = PlaybackNotifier(engine);
      engine.emit(at(PlaybackState.ready));
      engine.emit(at(PlaybackState.buffering));
      await tester.pump(const Duration(seconds: 1));
      var heard = 0;
      playback.addListener(() => heard++);
      engine.emit(at(PlaybackState.buffering, seconds: 2));
      await tester.pump(const Duration(seconds: 5));
      expect([heard, playback.value.stalled], [1, true]);

      engine.emit(at(PlaybackState.buffering, paused: true, seconds: 2));
      await tester.pump();
      expect(playback.value.stalled, isFalse);
      engine.emit(at(PlaybackState.buffering, seconds: 2));
      await tester.pump(const Duration(milliseconds: 900));
      expect(
        [heard, playback.value.stalled],
        [3, false],
        reason: 'the wait starts over',
      );

      playback.dispose();
      engine.emit(at(PlaybackState.ready, seconds: 2));
      await tester.pump(const Duration(seconds: 5));
      expect(heard, 3);
    },
  );

  group('what opens again under the bars', () {
    const place = Duration(seconds: 90), length = Duration(minutes: 5);

    /// The film stands at [place], and the app lets it go.
    Future<void> letGo({bool isLive = false, bool paused = false}) async {
      engine.emit(at(PlaybackState.ready, seconds: 90));
      await pumpEventQueue();
      playback.letGo(isLive: isLive, paused: paused);
      await engine.stop();
      await pumpEventQueue();
    }

    PlaybackSource film() => RemoteSource(
      uri: Uri.parse('https://a.test/film.mp4'),
      mediaType: MediaType.progressive,
    );

    Future<void> opens() async {
      final start = playback.value.position;
      playback.handsOver(startAt: start);
      await engine.open(film(), start: start, budget: BufferBudget.test);
      await pumpEventQueue();
    }

    test('keeps its place and its length until it has a picture', () async {
      await letGo();
      expect(engine.current.state, PlaybackState.idle);
      expect(playback.opensAgain, isTrue);
      expect(
        [playback.value.position, playback.value.duration],
        [place, length],
      );
      expect(playback.value.seekable, isTrue);

      await opens();
      expect(playback.opensAgain, isTrue);
      expect(
        [playback.value.position, playback.value.duration],
        [place, length],
      );

      engine.emit(at(PlaybackState.ready, seconds: 88));
      await pumpEventQueue();
      expect(playback.opensAgain, isFalse);
      expect(playback.value.position.inSeconds, 88);
    });

    test('goes where it is sent meanwhile: it opens there, or the engine goes '
        'there once it can', () async {
      await letGo();
      engine.calls.clear();
      final before = playback.seekRequests;
      expect(await playback.seekTo(const Duration(minutes: 2)), isTrue);
      expect(playback.seekRequests, isNot(before));
      expect(playback.value.position, const Duration(minutes: 2));
      expect(engine.calls, isEmpty);

      await opens();
      engine.emit(at(PlaybackState.buffering, seconds: 120));
      await pumpEventQueue();
      expect(engine.calls.where((call) => call.startsWith('seek')), isEmpty);
      engine.emit(
        at(PlaybackState.opening, seconds: 120).copyWith(isSeekable: false),
      );
      await playback.seekTo(const Duration(minutes: 3));
      await playback.seekTo(const Duration(minutes: 4));
      expect(playback.value.position, const Duration(minutes: 4));
      expect(engine.calls.where((call) => call.startsWith('seek')), isEmpty);

      engine.emit(at(PlaybackState.ready, seconds: 120));
      await pumpEventQueue();
      expect(engine.calls.last, 'seek:240000');
      expect(playback.value.position, const Duration(minutes: 4));
      engine.emit(at(PlaybackState.ready, seconds: 241));
      await pumpEventQueue();
      expect(
        engine.calls.where((call) => call.startsWith('seek')),
        hasLength(1),
      );
    });

    /// It shows its first picture, and the engine doesn't know yet whether it
    /// can seek. The app has asked for another place meanwhile.
    Future<void> knowsLater() async {
      await letGo();
      await opens();
      await playback.seekTo(const Duration(minutes: 4));
      engine
        ..calls.clear()
        ..emit(
          at(PlaybackState.ready, seconds: 90).copyWith(isSeekable: false),
        );
      await pumpEventQueue();
      playback.hasAgain();
      expect(playback.value.position, place);
      expect(engine.calls, isEmpty);
    }

    Iterable<String> seeks() =>
        engine.calls.where((call) => call.startsWith('seek'));

    test(
      'goes there also where the engine can only after its first picture',
      () async {
        await knowsLater();
        engine.emit(at(PlaybackState.ready, seconds: 91));
        await pumpEventQueue();
        engine.emit(at(PlaybackState.ready, seconds: 240));
        await pumpEventQueue();
        expect(seeks(), ['seek:240000']);
      },
    );

    test('unless it is late, fails, or has been sent elsewhere', () async {
      await knowsLater();
      time = DateTime.now().add(const Duration(seconds: 11));
      engine.emit(at(PlaybackState.ready, seconds: 101));
      await pumpEventQueue();
      expect(seeks(), isEmpty);
      time = null;

      await knowsLater();
      engine.fail(FailureKind.network);
      await pumpEventQueue();
      engine.emit(at(PlaybackState.ready, seconds: 91));
      await pumpEventQueue();
      expect(seeks(), isEmpty);

      await knowsLater();
      await playback.seekTo(const Duration(minutes: 1));
      engine.emit(at(PlaybackState.ready, seconds: 60));
      await pumpEventQueue();
      expect(seeks(), ['seek:60000']);
    });

    test('can still go anywhere where its source has failed', () async {
      engine.emit(at(PlaybackState.ready, seconds: 90));
      await pumpEventQueue();
      engine.fail(FailureKind.network);
      await pumpEventQueue();
      expect(engine.current.isSeekable, isFalse);
      expect(playback.value.seekable, isTrue);
      playback.letGo(isLive: false, paused: false);
      expect(playback.value.seekable, isTrue);
    });

    /// The engine gives up at [seconds], and says nothing of a place that it
    /// was on its way to.
    Future<void> givesUp({required int seconds}) async {
      engine.emit(
        at(PlaybackState.failed, seconds: seconds).copyWith(isSeekable: false),
      );
      await pumpEventQueue();
    }

    test('opens where it was sent last, also if the source fails on the way '
        'there', () async {
      engine.emit(at(PlaybackState.ready, seconds: 90));
      await pumpEventQueue();
      await playback.seekTo(const Duration(minutes: 2));
      engine.emit(at(PlaybackState.buffering, seconds: 120));
      await givesUp(seconds: 90);
      expect(playback.value.position, const Duration(minutes: 2));
      playback.letGo(isLive: false, paused: false);
      expect(playback.value.position, const Duration(minutes: 2));

      // It has arrived, and goes on from there.
      await opens();
      engine.calls.clear();
      engine.emit(at(PlaybackState.ready, seconds: 120));
      await pumpEventQueue();
      playback.hasAgain();
      await givesUp(seconds: 130);
      expect(playback.value.position, const Duration(seconds: 130));
      expect(seeks(), isEmpty);

      await knowsLater();
      engine.emit(at(PlaybackState.ready, seconds: 91));
      await pumpEventQueue();
      expect(seeks(), ['seek:240000']);
      await givesUp(seconds: 91);
      expect(playback.value.position, const Duration(minutes: 4));
    });

    test('goes where it is sent before the app lets the failed source '
        'go', () async {
      engine.emit(at(PlaybackState.ready, seconds: 90));
      await givesUp(seconds: 90);
      engine.calls.clear();
      expect(await playback.seekTo(const Duration(minutes: 3)), isTrue);
      expect(playback.value.position, const Duration(minutes: 3));
      expect(engine.calls, isEmpty);
      playback.letGo(isLive: false, paused: false);
      expect(playback.value.position, const Duration(minutes: 3));

      // The place it opens at was read before that.
      playback.handsOver(startAt: place);
      await engine.open(film(), start: place, budget: BufferBudget.test);
      engine.emit(at(PlaybackState.ready, seconds: 90));
      await pumpEventQueue();
      expect(seeks(), ['seek:180000']);
    });

    test('is paused and played by the app until the engine has it', () async {
      await letGo();
      expect(
        [playback.value.opensPlaying, playback.value.paused],
        [true, false],
      );
      engine.calls.clear();
      final before = playback.pauseRequests;
      await playback.pause();
      expect(playback.value.phase, PlaybackPhase.paused);
      expect(playback.pauseRequests, isNot(before));
      await playback.play();
      expect(playback.value.opensPlaying, isTrue);
      expect(engine.calls, isEmpty);

      await opens();
      await playback.pause();
      await pumpEventQueue();
      expect(engine.calls.last, 'pause');
      expect(playback.value.paused, isTrue);
    });

    test('is paused where it was let go so', () async {
      await letGo(paused: true);
      expect(playback.value.phase, PlaybackPhase.paused);
      playback.letGo(isLive: false, paused: false);
      expect(playback.value.opensPlaying, isTrue);
    });

    test(
      "is paused by the system's controls too, which reach the engine",
      () async {
        await letGo();
        final before = playback.pauseRequests;
        engine.emit(engine.current.copyWith(paused: true));
        await pumpEventQueue();
        expect(playback.value.phase, PlaybackPhase.paused);
        expect(playback.pauseRequests, before + 1);
      },
    );

    test('has no place of its own where it is live', () async {
      await letGo(isLive: true);
      expect(playback.opensAgain, isTrue);
      expect(playback.value.position, Duration.zero);
      expect(playback.value.duration, Duration.zero);
    });

    test('has nothing to tell once its picture is there', () async {
      await letGo();
      await opens();
      engine.emit(at(PlaybackState.ready, seconds: 120));
      await pumpEventQueue();
      expect(playback.opensAgain, isFalse);
      var told = 0;
      playback
        ..addListener(() => told++)
        ..hasAgain();
      expect(told, 0);
    });

    test('is as good as closed once something else opens', () async {
      await letGo();
      playback.hasAgain();
      expect(playback.opensAgain, isFalse);
      engine.emit(at(PlaybackState.opening, seconds: 0));
      await pumpEventQueue();
      expect(playback.value.position, Duration.zero);
    });
  });
}
