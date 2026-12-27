/// What becomes of a subtitle file that the engine takes its time over.
library;

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/features/player/application/playback_notifier.dart';
import 'package:skystream/features/player/application/player_track_actions.dart';

void main() {
  test('a file is the pick, unless something else was picked until the engine '
      'had it', () async {
    for (final late in [false, true]) {
      final engine = FakePlayerEngine();
      final playback = PlaybackNotifier(engine);
      addTearDown(playback.dispose);
      addTearDown(engine.dispose);
      engine.setTracks(const [
        TrackInfo(ref: TrackRef(TrackType.text, 'dutch'), label: 'Dutch'),
      ]);
      final dutch = engine.tracks.single;
      final taken = <(String?, bool)>[];
      final actions = EngineTrackActions(
        playback,
        onAddingFile: () =>
            (file, {required track, required isPicked}) =>
                taken.add((track?.label, isPicked)),
      );
      final gate = Completer<void>();
      engine.onAddSubtitle = () => gate.future;

      final added = actions.addSubtitleFile(
        Uri.parse('file:///mine.srt'),
        label: 'mine',
      );
      if (late) await actions.selectSubtitle(dutch);
      gate.complete();
      expect(await added, isTrue);
      expect(taken, [('mine', !late)]);
    }
  });
}
