@Tags(['player-layout'])
library;

import 'package:flutter/foundation.dart' show ValueChanged;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:skystream/features/player/application/panel_data.dart'
    show PlayerPanelTab;
import 'package:skystream/features/player/application/playback_notifier.dart';
import 'package:skystream/features/player/application/player_track_actions.dart';

import 'support/played_film.dart';
import 'support/engine_driver.dart';
import 'support/open_panel.dart';
import 'support/panel_finders.dart';

/// The Audio tab tells the screen which track the viewer picked.
///
/// The engine selects audio too - as media opens, on a reopen, for the audio
/// language setting - and only the screen can tell those from the viewer's own
/// choice, which outranks them all for the rest of the content. A row tap is
/// the one thing that is the viewer's, so it is the one thing reported.
void main() => onEveryEngine(_cases);

void _cases() {
  Future<PlaybackNotifier> attach(PlayedFilm film) async {
    film.install();
    addTearDown(film.dispose);
    return openPlayback(film);
  }

  /// The second track's row.
  Finder tamil() => panelRow('Tamil');

  PlayedFilm filmWithTracks() => PlayedFilm()
    ..audio = const <Map<String, Object?>>[
      <String, Object?>{'id': 1, 'name': 'Track 1', 'language': 'en'},
      <String, Object?>{'id': 2, 'name': 'Track 2', 'language': 'ta'},
    ]
    ..subtitle = <Map<String, Object?>>[
      <String, Object?>{'id': 5, 'name': 'Track 3 - [English]'},
    ]
    ..activeAudioId = 1;

  Future<void> openTab(
    WidgetTester tester,
    PlayerPanelTab tab, {
    required PlayedFilm film,
    required PlaybackNotifier playback,
    required ValueChanged<TrackInfo> onAudioPicked,
  }) async {
    await film.emit();
    await tester.pump(const Duration(milliseconds: 400));
    await openPanelOn(
      tester,
      tab,
      playback: playback,
      actions: EngineTrackActions(playback, onAudioPicked: onAudioPicked),
    );
  }

  testWidgets('a picked row reports its track, in the language it is listed '
      'in', (tester) async {
    final film = filmWithTracks();
    final playback = await attach(film);
    final picked = <TrackInfo>[];

    await openTab(
      tester,
      PlayerPanelTab.audio,
      film: film,
      playback: playback,
      onAudioPicked: picked.add,
    );
    await tester.tap(tamil());
    await tester.pumpAndSettle();

    expect(film.activeAudioId, 2);
    expect(picked.map((track) => track.ref.id), <String>['2']);
    expect(picked.single.language, 'ta');

    closePlayback(playback);
  });

  testWidgets('a pick is reported before the engine is asked for it', (
    tester,
  ) async {
    // Reported after, a look of the screen's already past its last check
    // could send its own track after the viewer's, and the engine would play
    // the look's.
    final film = filmWithTracks();
    final playback = await attach(film);
    final setsWhenReported = <int>[];

    await openTab(
      tester,
      PlayerPanelTab.audio,
      film: film,
      playback: playback,
      onAudioPicked: (_) => setsWhenReported.add(audioAsked().length),
    );
    await tester.tap(tamil());
    await tester.pumpAndSettle();

    expect(setsWhenReported, <int>[0]);
    expect(film.activeAudioId, 2);

    closePlayback(playback);
  });

  testWidgets('a pick the engine refuses is the viewer\'s all the same', (
    tester,
  ) async {
    // It was reported before the engine answered. What the viewer asked for
    // is still what they want, and a reopen puts it back where it can.
    final film = filmWithTracks()..keepsItsAudio = true;
    final playback = await attach(film);
    final picked = <TrackInfo>[];

    await openTab(
      tester,
      PlayerPanelTab.audio,
      film: film,
      playback: playback,
      onAudioPicked: picked.add,
    );
    await tester.tap(tamil());
    await tester.pumpAndSettle();

    expect(picked.map((track) => track.ref.id), <String>['2']);
    expect(film.activeAudioId, 1, reason: 'refused');

    closePlayback(playback);
  });

  testWidgets('a subtitle row is no audio pick', (tester) async {
    final film = filmWithTracks();
    final playback = await attach(film);
    final picked = <TrackInfo>[];

    await openTab(
      tester,
      PlayerPanelTab.subtitles,
      film: film,
      playback: playback,
      onAudioPicked: picked.add,
    );
    await tester.tap(panelRow(trackRow('Track 3 - [English]')));
    await tester.pumpAndSettle();

    expect(film.activeSubtitleId, 5);
    expect(picked, isEmpty);

    closePlayback(playback);
  });
}
