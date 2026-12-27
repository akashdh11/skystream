import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

void main() {
  const five = Duration(seconds: 5);
  const ready = PlayerSnapshot(state: PlaybackState.ready, volume: 0.4);
  const hindi = TrackInfo(ref: TrackRef(TrackType.audio, 'a1'), label: 'Hindi');

  test('what is shown is current, and reaches the listeners', () async {
    final reports = EngineReports();
    final snapshots = <PlayerSnapshot>[];
    final events = <PlayerEvent>[];
    reports.snapshots.listen(snapshots.add);
    reports.events.listen(events.add);
    expect(reports.current, PlayerSnapshot.idle);
    reports
      ..show(ready)
      ..send(const TracksChanged([hindi]));
    expect(reports.current, ready);
    expect(reports.tracks, [hindi]);
    await pumpEventQueue();
    expect(snapshots, [ready]);
    expect(events, [
      const TracksChanged([hindi]),
    ]);
  });

  test('an open counts, shows at once, and has no tracks yet', () {
    final reports = EngineReports()
      ..show(ready)
      ..send(const TracksChanged([hindi]));
    expect(reports.opening(start: five, autoPlay: false), 1);
    expect(reports.openId, 1);
    expect(reports.current.state, PlaybackState.opening);
    expect(reports.current.paused, isTrue);
    expect(reports.current.clock.anchor, five);
    expect(reports.current.volume, 0.4);
    expect(reports.tracks, isEmpty);
    expect(reports.opening(), 2);
  });

  test('nothing is left of the tracks once nothing is open', () {
    final reports = EngineReports()
      ..send(const TracksChanged([hindi]))
      ..show(PlayerSnapshot.idle);
    expect(reports.tracks, isEmpty);
  });

  test('what still waits in a stream is dropped once another source opens, but '
      'for what is about the player', () async {
    final reports = EngineReports();
    final said = <String>[];
    // Opens the next source as soon as it hears of the failure. The second
    // listener, and the event right behind, would still tell of the old one.
    for (final name in ['first', 'second']) {
      reports.snapshots.listen((snapshot) {
        said.add('$name ${snapshot.state.name}');
        if (snapshot.state == PlaybackState.failed) reports.opening();
      });
    }
    reports.events.listen((event) => said.add('${event.runtimeType}'));
    reports
      ..show(ready.copyWith(state: PlaybackState.failed))
      ..show(ready)
      ..send(const Failed(kind: FailureKind.network, message: 'gone'))
      ..send(const PipChanged(true));
    await pumpEventQueue();
    expect(said, [
      'first failed',
      'PipChanged',
      'first opening',
      'second opening',
    ]);
  });

  test('both streams keep the order things were told in, and Ended comes once '
      'for each end', () async {
    final reports = EngineReports();
    final said = <String>[];
    reports.events.listen((event) => said.add('${event.runtimeType}'));
    reports.snapshots.listen((snapshot) => said.add(snapshot.state.name));
    final ended = ready.copyWith(state: PlaybackState.ended);
    reports
      ..show(ready)
      ..show(ended)
      ..show(ended.copyWith(volume: 1))
      ..send(const PipChanged(true))
      ..show(ready)
      ..show(ended);
    await pumpEventQueue();
    expect(said, [
      'ready',
      'ended',
      'Ended',
      'ended',
      'PipChanged',
      'ready',
      'ended',
      'Ended',
    ]);
    expect(() => reports.send(const Ended()), throwsAssertionError);
  });

  test('nothing is said once it is closed', () async {
    final reports = EngineReports();
    var done = 0;
    reports.snapshots.listen((_) => fail('too late'), onDone: () => done++);
    reports.events.listen((_) => fail('too late'), onDone: () => done++);
    expect(reports.isClosed, isFalse);
    reports.close();
    expect(reports.isClosed, isTrue);
    reports
      ..show(ready)
      ..send(const PipChanged(true));
    expect(reports.current, PlayerSnapshot.idle);
    await pumpEventQueue();
    expect(done, 2);
  });
}
