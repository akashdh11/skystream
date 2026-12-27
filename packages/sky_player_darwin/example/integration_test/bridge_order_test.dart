// In which order do native messages reach Dart? No message may get lost or
// overtake another, however fast the calls come.
//
// Serve the media from the repository's root:
//   python3 tool/qoe/server.py tool/qoe/media $QOE_PORT --bind 127.0.0.1
// and here, in example/:
//   flutter test integration_test/bridge_order_test.dart -d macos --dart-define=QOE_PORT=$QOE_PORT
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/pigeon.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'support/harness.dart';

const _times = 20;

/// Writes down what arrives, in its order.
final class _Recorder implements SkyPlayerEventApi {
  final openIds = <int>[];
  final snapshots = <SnapshotMessage>[];

  /// Each `failed` snapshot, and the event that tells of it.
  final failures = <(String what, int openId)>[];

  @override
  Future<void> onEvent(int playerId, EventMessage event) async {
    openIds.add(event.openId);
    if (event.kind == EventKindMessage.failed) {
      failures.add(('event', event.openId));
    }
  }

  @override
  Future<void> onSnapshot(int playerId, SnapshotMessage snapshot) async {
    openIds.add(snapshot.openId);
    snapshots.add(snapshot);
    if (snapshot.state == PlaybackStateMessage.failed) {
      failures.add(('snapshot', snapshot.openId));
    }
  }
}

// What no player opens fails at once.
final _unknown = Uri.parse('ftp://media.test/film.mp4');

OpenRequest _request(int openId, {Uri? uri}) => OpenRequest(
  openId: openId,
  source: sourceToMessage(
    RemoteSource(uri: uri ?? _unknown, mediaType: MediaType.progressive),
  ),
  autoPlay: false,
  budget: budgetToMessage(BufferBudget.test),
  preferences: preferencesToMessage(const TrackPreferences()),
  keepPicture: false,
);

void main() {
  startDeviceTests();

  testWidgets('twenty opens in one breath each tell of their failure', (
    tester,
  ) async {
    final api = SkyPlayerHostApi();
    final recorder = _Recorder();
    SkyPlayerEventApi.setUp(recorder);
    final player = await api.create();

    await Future.wait([
      for (var i = 1; i <= _times; i++) api.open(player, _request(i)),
    ]);
    await waitUntil(
      'the last one has failed',
      () => recorder.failures.contains(('event', _times)),
      seen: () => '${recorder.failures}',
    );
    // One more round trip, for whatever could still come.
    await api.capabilities(player);
    await api.dispose(player);

    expect(recorder.failures, [
      for (var i = 1; i <= _times; i++) ...[('snapshot', i), ('event', i)],
    ]);
    expect(recorder.openIds, [...recorder.openIds]..sort());
  });

  testWidgets('twenty seeks in one breath are each taken, in their order', (
    tester,
  ) async {
    final origin = await Origin.start('order');
    final api = SkyPlayerHostApi();
    final recorder = _Recorder();
    SkyPlayerEventApi.setUp(recorder);
    final player = await api.create();
    await api.open(player, _request(1, uri: origin.media('prog.mp4')));
    SnapshotMessage? last() => recorder.snapshots.lastOrNull;
    await waitUntil(
      'the film is there',
      () => last()?.state == PlaybackStateMessage.ready,
      seen: () => '${last()?.state}',
    );

    await Future.wait([
      for (var i = 1; i <= _times; i++) api.seekTo(player, i, i * 20000, false),
    ]);
    await waitUntil(
      'the last one has landed',
      () =>
          last()!.seekId == _times &&
          last()!.state == PlaybackStateMessage.ready,
      seen: () => '${last()!.state}, seek ${last()!.seekId}',
    );
    expect(last()!.positionMs, closeTo(_times * 20000, 1000));
    await api.dispose(player);

    final seeks = [for (final it in recorder.snapshots) it.seekId];
    expect(seeks, [...seeks]..sort());
    // From a seek on nothing tells of a place before it.
    for (final it in recorder.snapshots.where((it) => it.seekId > 0)) {
      expect(it.positionMs, greaterThanOrEqualTo(it.seekId * 20000 - 1000));
    }
  });
}
