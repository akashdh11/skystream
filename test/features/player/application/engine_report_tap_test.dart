import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/features/player/application/engine_report_tap.dart';
import 'package:skystream/features/player/application/playback_notifier.dart';

PlayerSnapshot _at(PlaybackState state, int ms, {bool paused = false}) =>
    PlayerSnapshot(
      state: state,
      paused: paused,
      clock: PlaybackClock(
        anchor: Duration(milliseconds: ms),
        anchorMicros: 0,
        playing: state == PlaybackState.ready && !paused,
      ),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<EngineReport> heard;
  setUp(() => heard = []);
  tearDown(() => debugEngineReportTap = null);

  late FakePlayerEngine engine;
  late PlaybackNotifier playback;
  setUp(() {
    engine = FakePlayerEngine();
    playback = PlaybackNotifier(engine);
  });
  tearDown(() async {
    playback.dispose();
    await engine.dispose();
  });

  test(
    'an engine is heard through its snapshots, and a wait is no play',
    () async {
      debugEngineReportTap = heard.add;
      engine
        ..emit(_at(PlaybackState.opening, 0))
        ..emit(_at(PlaybackState.buffering, 0))
        ..emit(_at(PlaybackState.ready, 0))
        ..emit(_at(PlaybackState.ready, 1000))
        // A seek: the target at once, and the picture only once it has landed.
        ..emit(_at(PlaybackState.buffering, 60000))
        ..emit(_at(PlaybackState.ready, 60000))
        ..emit(_at(PlaybackState.ready, 61000, paused: true))
        ..emit(_at(PlaybackState.buffering, 61000, paused: true))
        ..emit(_at(PlaybackState.ended, 90000))
        ..emit(_at(PlaybackState.failed, 90000))
        ..emit(_at(PlaybackState.idle, 0));
      await pumpEventQueue();
      expect(heard, [
        (state: 'opening', positionMs: 0),
        (state: 'buffering', positionMs: 0),
        (state: 'playing', positionMs: 0),
        (state: 'playing', positionMs: 1000),
        (state: 'buffering', positionMs: 60000),
        (state: 'playing', positionMs: 60000),
        (state: 'paused', positionMs: 61000),
        (state: 'paused', positionMs: 61000),
        (state: 'ended', positionMs: 90000),
        (state: 'error', positionMs: 90000),
        (state: 'idle', positionMs: 0),
      ]);
    },
  );

  test('an engine is heard from a tap set while it plays, and no more once it is gone', () async {
    engine.emit(_at(PlaybackState.opening, 0));
    await pumpEventQueue();
    debugEngineReportTap = heard.add;
    engine.emit(_at(PlaybackState.ready, 0));
    await pumpEventQueue();
    debugEngineReportTap = null;
    engine.emit(_at(PlaybackState.ready, 1000));
    await pumpEventQueue();
    expect(heard, [(state: 'playing', positionMs: 0)]);
    expect(playback.value.position, const Duration(seconds: 1));
  });
}
