import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_android/sky_player_android.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';

import '../example/integration_test/support/harness.dart';

/// For a wait that is to fail.
const _soon = Duration(milliseconds: 50);
const _decoder = DecoderSelected(
  type: TrackType.video,
  name: 'c2.android.avc.decoder',
  hardware: false,
);
final _film = LocalSource(Uri.parse('file:///film.mp4'));

/// The harness of the device tests, with an engine that plays nothing. If it
/// takes an old event for a new one, a device test passes that should not, and
/// a failure that leaves out what came instead costs another run on a device.
void main() {
  late FakePlayerEngine engine;

  setUp(() {
    engine = FakePlayerEngine();
    SkyPlayerPlatform.factory = () => engine;
  });

  /// Runs [body] in real time, since the harness waits by the clock.
  void harnessTest(String what, Future<void> Function(Harness) body) =>
      testWidgets(what, (tester) async {
        final harness = await Harness.start(tester);
        await tester.runAsync(() => body(harness));
      });

  /// Has the engine say [events], and waits until they have arrived.
  Future<void> say(List<PlayerEvent> events) async {
    events.forEach(engine.send);
    await pumpEventQueue();
  }

  harnessTest('open hands on what it is given', (harness) async {
    await harness.open(_film);
    final budget = BufferBudget.test.copyWith(maxBytes: 2 << 20);
    const preferences = TrackPreferences(audioLanguages: ['de']);
    const metadata = MediaMetadata(title: 'Film');
    await harness.open(
      _film,
      start: const Duration(seconds: 90),
      autoPlay: false,
      budget: budget,
      preferences: preferences,
      metadata: metadata,
    );
    expect(engine.calls, [
      'open:file:///film.mp4@default',
      'open:file:///film.mp4@90000:paused',
    ]);
    expect(engine.lastBudget, budget);
    expect(engine.lastPreferences, preferences);
    expect(engine.lastMetadata, metadata);
  });

  harnessTest('an event from before the last open is no answer', (
    harness,
  ) async {
    await harness.open(_film);
    engine.send(_decoder);
    expect(await harness.event<DecoderSelected>(), _decoder);

    // This one never starts.
    await harness.open(_film);
    await pumpEventQueue();
    await expectLater(
      harness.event<DecoderSelected>(limit: _soon),
      _failsSaying([
        'no DecoderSelected.',
        'said last:',
        'opening',
      ], butNot: _decoder.name),
    );
    expect(await harness.event<DecoderSelected>(after: 0), _decoder);
  });

  harnessTest('an event from before a given moment is no answer', (
    harness,
  ) async {
    await harness.open(_film);
    await say([const VideoSizeChanged(640, 360)]);
    final after = harness.said.length;
    engine.send(const VideoSizeChanged(1920, 800));
    expect(
      await harness.event<VideoSizeChanged>(after: after),
      const VideoSizeChanged(1920, 800),
    );
  });

  harnessTest('a failure shows the events that did not fit', (harness) async {
    await harness.open(_film);
    // So many that the decoder isn't among what was said last.
    await say([
      _decoder,
      for (var width = 1; width <= 20; width++) VideoSizeChanged(width, 1),
    ]);
    await expectLater(
      harness.event<DecoderSelected>(where: (it) => it.hardware, limit: _soon),
      _failsSaying([
        'no DecoderSelected that fits',
        'c2.android.avc.decoder',
        'said last:',
        'VideoSizeChanged to 20 x 1',
      ]),
    );
  });

  harnessTest('a failure tells what is in an event of any kind', (
    harness,
  ) async {
    const track = TrackInfo(
      ref: TrackRef(TrackType.audio, '3'),
      label: 'Director',
      language: 'de',
      codec: 'mp4a.40.2',
      bitrate: 128000,
      channels: 6,
      flags: {TrackFlag.commentary},
      selected: true,
    );
    final told = <(PlayerEvent, List<String>)>[
      (const VideoSizeChanged(1920, 800), ['1920 x 800']),
      (_decoder, ['video', 'c2.android.avc.decoder', 'software']),
      (
        const TracksChanged([track]),
        [
          ...['audio:3', 'Director', 'de', 'mp4a.40.2', '128000', '6 channels'],
          ...['commentary', 'selected'],
        ],
      ),
      (
        const CuesChanged([
          TextCue([CueSpan('Good evening')], placement: CuePlacement.top),
        ]),
        ['top', 'Good evening'],
      ),
      (const SoundMissing(), []),
      (const PipChanged(true), ['true']),
      (
        const RemoteCommand(
          RemoteAction.seekTo,
          position: Duration(seconds: 90),
          handled: true,
        ),
        ['seekTo', '0:01:30', 'handled'],
      ),
      (const CapabilitiesChanged(kAndroidInitialCapabilities), ['media3']),
      (
        const Failed(
          kind: FailureKind.network,
          message: 'timeout',
          httpStatus: 503,
        ),
        ['network', '503', 'timeout'],
      ),
    ];
    for (final (event, content) in told) {
      await harness.open(_film);
      await say([event]);
      await expectLater(
        harness.event(where: (_) => false, limit: _soon),
        _failsSaying(['${event.runtimeType}', ...content, 'said last:']),
      );
    }
  });

  harnessTest('a failure tells the state the engine was in', (harness) async {
    Future<PlayerSnapshot> never() =>
        harness.until('ready', (_) => false, limit: _soon);

    await expectLater(never(), _failsSaying(['not ready', 'said nothing']));
    engine.emit(
      const PlayerSnapshot(
        state: PlaybackState.buffering,
        paused: true,
        clock: PlaybackClock(
          anchor: Duration(seconds: 90),
          anchorMicros: 0,
          rate: 1.5,
        ),
        duration: Duration(minutes: 3),
        buffered: Duration(minutes: 2),
        isSeekable: true,
        isLive: true,
        seekableStart: Duration(seconds: 30),
        seekableEnd: Duration(seconds: 100),
        atLiveEdge: true,
        liveOffset: Duration(seconds: 4),
        videoWidth: 1920,
        videoHeight: 800,
        volume: 0.5,
        route: 'media3',
      ),
    );
    await pumpEventQueue();
    await expectLater(
      never(),
      _failsSaying([
        ...['said last:', 'buffering', 'paused', '0:01:30', '0:03:00'],
        ...['0:02:00', '1920 x 800', 'rate 1.5', 'volume 0.5', 'seekable'],
        ...['0:00:30', '0:01:40', 'live', '0:00:04', 'at the edge', 'media3'],
      ]),
    );
  });
}

/// Fails as a test does, with [texts] in this order and without [butNot].
Matcher _failsSaying(List<String> texts, {String? butNot}) => throwsA(
  isA<TestFailure>().having(
    (failure) => failure.message,
    'message',
    allOf([
      stringContainsInOrder(texts),
      if (butNot != null) isNot(contains(butNot)),
    ]),
  ),
);
