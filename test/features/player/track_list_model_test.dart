/// The lists of tracks the panel shows, read from the engine.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/features/player/application/playback_notifier.dart';
import 'package:skystream/features/player/application/track_list_model.dart';

void main() {
  List<String> ids(List<TrackInfo> tracks) => [
    for (final track in tracks) track.ref.id,
  ];

  test('the lists are ready, and the engine is asked nothing', () {
    final engine = FakePlayerEngine();
    final playback = PlaybackNotifier(engine);
    addTearDown(playback.dispose);
    final model = TrackListModel(playback);
    addTearDown(model.dispose);
    var told = 0;
    model.addListener(() => told++);
    engine.calls.clear();

    expect(model.reload(), isA<SynchronousFuture<TrackLists>>());
    expect(model.value!.audio, isEmpty);
    told = 0;

    return Future(() async {
      engine.setTracks(const [
        TrackInfo(
          ref: TrackRef(TrackType.audio, 'a1'),
          label: 'English',
          selected: true,
        ),
        TrackInfo(ref: TrackRef(TrackType.text, 't1'), label: 'French'),
      ]);
      await pumpEventQueue();
      expect(ids(model.value!.audio), ['a1']);
      expect(ids(model.value!.subtitle), ['t1']);
      expect(told, 1);

      // Another track is on, and the lists are the same.
      engine.setTracks([
        for (final track in engine.tracks) track.withSelected(!track.selected),
      ]);
      await pumpEventQueue();
      expect(told, 1);
      expect(engine.calls, isEmpty);
    });
  });
}
