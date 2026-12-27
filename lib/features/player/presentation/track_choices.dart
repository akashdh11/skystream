import 'package:sky_player_platform_interface/sky_player_platform_interface.dart'
    show TrackInfo, TrackType;

import '../../../l10n/generated/app_localizations.dart';
import '../application/player_controller.dart';
import '../application/player_session.dart';
import '../domain/side_car_subtitles.dart' show SideCarTrack;
import 'view_models/player_subtitles.dart' show fileTitle;
import 'view_models/player_tracks.dart' show trackTitles;

/// One sound or one subtitle, by its name in the options panel. The [file] is
/// null for one of the film's own. The [id] counts for this film and this source.
typedef TrackChoice = ({
  String id,
  String name,
  bool on,
  SideCarTrack? file,
  Future<void> Function() select,
});

/// The sound and the subtitles that there are to choose from, as the options
/// panel lists them.
final class TrackChoices {
  const TrackChoices({
    required this.session,
    required this.controller,
    required this.l10n,
  });

  final PlayerSession session;
  final PlayerController controller;
  final AppLocalizations Function() l10n;

  List<TrackChoice> get audio => [
    for (final (name, track) in _of(TrackType.audio))
      (
        id: track.ref.id,
        name: name,
        on: track.ref.id == session.playback.value.activeAudioId,
        file: null,
        select: () => controller.selectAudio(track),
      ),
  ];

  /// The film's own first, then the files. While a file is on the engine's isn't,
  /// whatever it says.
  List<TrackChoice> get subtitles {
    final files = session.tracks.sideCars;
    final active = files.active == null
        ? session.playback.value.activeTextId
        : null;
    return [
      for (final (name, track) in _of(TrackType.text))
        (
          id: track.ref.id,
          name: name,
          on: track.ref.id == active,
          file: null,
          select: () => controller.selectSubtitle(track),
        ),
      for (final (index, file) in files.tracks.indexed)
        (
          id: 'file ${file.id}',
          name: fileTitle(file, index, l10n()),
          on: file == files.active,
          file: file,
          select: () => controller.selectSideCar(file),
        ),
    ];
  }

  /// The film's own tracks of [type] with their names: without the one that some
  /// engines have for "none", since one that has no name goes by its place.
  List<(String, TrackInfo)> _of(TrackType type) {
    final tracks = [
      for (final track in session.playback.engine.tracks)
        if (track.ref.type == type && !track.ref.isOff) track,
    ];
    final names = trackTitles(tracks, l10n());
    return [for (final (i, track) in tracks.indexed) (names[i], track)];
  }
}
