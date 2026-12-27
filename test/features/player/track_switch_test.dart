@Tags(['player-layout'])
library;

import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/player/application/panel_data.dart'
    show PlayerPanelTab;
import 'package:skystream/features/player/application/playback_notifier.dart';
import 'package:skystream/features/player/application/player_track_actions.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import 'support/played_film.dart';
import 'support/engine_driver.dart';
import 'support/open_panel.dart';
import 'support/panel_finders.dart';

/// A track switch only selects (spec 1.4).
///
/// It used to seek back to where playback was, so the new track would start
/// at once rather than one caching interval later. With the interval at a
/// second that bought little, and it cost a rebuffer, about 70 MB of
/// re-download per MKV session, and a seek that could land on top of one of
/// the viewer's.
void main() => onEveryEngine(_cases);

void _cases() {
  Future<PlaybackNotifier> attach(PlayedFilm film) async {
    film.install();
    addTearDown(film.dispose);
    return openPlayback(film);
  }

  Future<void> openTab(
    WidgetTester tester,
    PlayerPanelTab tab,
    PlaybackNotifier playback,
  ) => openPanelOn(
    tester,
    tab,
    playback: playback,
    actions: EngineTrackActions(playback),
  );

  /// A player a minute into a seekable film, with two audio languages and
  /// two subtitles, none of them on.
  PlayedFilm playingEngine() => PlayedFilm()
    ..audio = <Map<String, Object?>>[
      <String, Object?>{'id': 1, 'name': 'English', 'language': 'eng'},
      <String, Object?>{'id': 3, 'name': 'French', 'language': 'fra'},
    ]
    ..activeAudioId = 1
    ..subtitle = <Map<String, Object?>>[
      <String, Object?>{'id': 5, 'name': 'English', 'language': 'eng'},
      <String, Object?>{'id': 6, 'name': 'Spanish', 'language': 'spa'},
    ];

  testWidgets('choosing an audio track selects it, and nothing seeks', (
    tester,
  ) async {
    final film = playingEngine();
    final playback = await attach(film);
    await film.emit(<String, Object?>{'position': 60000, 'duration': 600000});
    await tester.pump(const Duration(milliseconds: 400));

    await openTab(tester, PlayerPanelTab.audio, playback);
    await tester.tap(panelRow('French'));
    await tester.pumpAndSettle();

    expect(audioAsked(), [3]);
    expect(placesSought(), isEmpty);

    closePlayback(playback);
  });

  testWidgets("a switch leaves the viewer's own seek alone", (tester) async {
    // The re-seat seeked again after every switch; one made right after the
    // viewer's seek could overwrite it.
    final film = playingEngine();
    final playback = await attach(film);
    await film.emit(<String, Object?>{
      'state': 'paused',
      'position': 60000,
      'duration': 600000,
    });
    await playback.seekTo(const Duration(seconds: 90));
    await tester.pump(const Duration(milliseconds: 500));

    await openTab(tester, PlayerPanelTab.audio, playback);
    await tester.tap(panelRow('French'));
    await tester.pumpAndSettle();

    expect(audioAsked(), [3]);
    expect(placesSought(), [
      90000,
    ], reason: "the viewer's seek, and nothing after it");

    closePlayback(playback);
  });

  testWidgets('choosing a subtitle track selects it, and nothing seeks', (
    tester,
  ) async {
    final film = playingEngine();
    final playback = await attach(film);
    await film.emit(<String, Object?>{'position': 60000, 'duration': 600000});
    await tester.pump(const Duration(milliseconds: 400));

    await openTab(tester, PlayerPanelTab.subtitles, playback);
    await tester.tap(panelRow('Spanish'));
    await tester.pumpAndSettle();

    expect(subtitlesAsked(), [6]);
    expect(placesSought(), isEmpty);

    closePlayback(playback);
  });

  testWidgets('turning subtitles off is a selection too', (tester) async {
    final film = playingEngine()..activeSubtitleId = 5;
    final playback = await attach(film);
    await film.emit(<String, Object?>{'position': 60000, 'duration': 600000});
    await tester.pump(const Duration(milliseconds: 400));

    await openTab(tester, PlayerPanelTab.subtitles, playback);
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    await tester.tap(panelRow(l10n.off));
    await tester.pumpAndSettle();

    expect(subtitlesAsked(), [-1]);
    expect(placesSought(), isEmpty);

    closePlayback(playback);
  });
}
