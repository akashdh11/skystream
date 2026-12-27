import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

void main() {
  setUp(() => debugMonotonicMicros = 5000000);
  tearDown(() => debugMonotonicMicros = null);

  const playing = PlayerSnapshot(
    state: PlaybackState.ready,
    clock: PlaybackClock(
      anchor: Duration(seconds: 10),
      anchorMicros: 1000000,
      rate: 1.5,
      playing: true,
    ),
    duration: Duration(minutes: 40),
    buffered: Duration(minutes: 2),
    bufferedFrom: Duration(seconds: 4),
    isSeekable: true,
    videoWidth: 1920,
    videoHeight: 1080,
    volume: 0.4,
    route: 'media3',
  );
  const five = Duration(seconds: 5);

  /// A clock at rest at [position], as of now.
  PlaybackClock restingAt(Duration position) =>
      PlaybackClock(anchor: position, anchorMicros: 5000000, rate: 1.5);

  test('the idle snapshot is empty', () {
    const s = PlayerSnapshot.idle;
    expect(s.state, PlaybackState.idle);
    expect(s.paused, isFalse);
    expect(s.duration, Duration.zero);
    expect(s.isSeekable, isFalse);
    expect(s.isLive, isFalse);
    expect(s.volume, 1.0);
    expect(s.route, '');
    expect(s.bufferedFrom, isNull);
    expect(s.isDormant, isFalse);
  });

  test('snapshots compare by content and copy', () {
    expect(playing.copyWith(), playing);
    expect(playing.copyWith().hashCode, playing.hashCode);
    expect(playing.copyWith(isLive: true), isNot(playing));
    expect(playing.copyWith(paused: true), isNot(playing));
    expect(playing.copyWith(isDormant: true), isNot(playing));
    expect(playing.copyWith(bufferedFrom: five), isNot(playing));
    expect(
      playing.copyWith(isLive: true).duration,
      const Duration(minutes: 40),
    );
  });

  test('opening keeps only the volume and the speed of the old source', () {
    expect(
      playing.opening(start: five),
      PlayerSnapshot(
        state: PlaybackState.opening,
        clock: restingAt(five),
        volume: 0.4,
      ),
    );
    final paused = playing.opening(autoPlay: false);
    expect(paused.paused, isTrue);
    expect(paused.clock, restingAt(Duration.zero));
  });

  test('what is opened, or sought, while nobody is there waits as well', () {
    final dormant = playing.copyWith(isDormant: true);
    expect(dormant.opening().isDormant, isTrue);
    expect(dormant.opening().paused, isTrue);
    expect(dormant.seeking(five).isDormant, isTrue);
    expect(dormant.stopped().isDormant, isFalse, reason: 'nothing waits');
  });

  test('a seek shows its target, at rest, until it has landed', () {
    for (final state in [
      PlaybackState.ready,
      PlaybackState.buffering,
      PlaybackState.ended,
    ]) {
      final before = playing.copyWith(state: state);
      expect(
        before.seeking(five),
        before.copyWith(state: PlaybackState.buffering, clock: restingAt(five)),
      );
    }
    final opening = playing.opening().copyWith(isSeekable: true);
    expect(
      opening.seeking(five),
      opening.copyWith(clock: restingAt(five)),
      reason: 'nothing has shown yet, so it goes on opening',
    );
  });

  test('behind a target that is not held nothing is held either', () {
    Duration? from(int seconds) =>
        playing.seeking(Duration(seconds: seconds)).bufferedFrom;
    const held = Duration(seconds: 4);
    expect([from(4), from(60), from(120)], [held, held, held]);
    expect(from(3), const Duration(seconds: 3));
    expect(from(121), const Duration(seconds: 121));
    const unknown = PlayerSnapshot(state: PlaybackState.ready);
    expect(unknown.seeking(five).bufferedFrom, isNull);
  });

  test("a seek in a live stream leaves the edge where it is", () {
    // Live is at 63 s.
    final at = playing.copyWith(
      isLive: true,
      clock: restingAt(const Duration(seconds: 60)),
      liveOffset: const Duration(seconds: 3),
      atLiveEdge: true,
    );
    (Duration?, bool) seeking(int seconds) {
      final to = at.seeking(Duration(seconds: seconds));
      return (to.liveOffset, to.atLiveEdge);
    }

    expect(seeking(53), (const Duration(seconds: 10), true));
    expect(seeking(20), (const Duration(seconds: 43), false));
    expect(seeking(70), (Duration.zero, true), reason: 'no farther than live');
    expect(
      at
          .seeking(const Duration(seconds: 20))
          .seeking(const Duration(seconds: 60))
          .liveOffset,
      const Duration(seconds: 3),
    );
    expect(playing.seeking(five).liveOffset, isNull, reason: 'a film has none');
  });

  test('there is nothing to seek in while nothing is open', () {
    for (final state in [PlaybackState.idle, PlaybackState.failed]) {
      final before = playing.copyWith(state: state);
      expect(before.seeking(five), same(before));
    }
  });

  test('stopping leaves only the volume and the speed', () {
    expect(
      playing.stopped(),
      const PlayerSnapshot(
        clock: PlaybackClock(anchor: Duration.zero, anchorMicros: 0, rate: 1.5),
        volume: 0.4,
      ),
    );
    expect(PlayerSnapshot.idle.opening().stopped(), PlayerSnapshot.idle);
  });
}
