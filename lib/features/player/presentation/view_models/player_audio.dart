import 'package:flutter/foundation.dart' show immutable;
import 'package:nightfall/nightfall.dart' show NfIcons;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart'
    show TrackInfo;

import '../../../../l10n/generated/app_localizations.dart';
import 'player_delay.dart';
import 'player_panel_model.dart';
import 'player_tracks.dart';

/// What the rows of the Audio tab ask for.
sealed class AudioAsk {
  const AudioAsk();
}

/// That [track] is on.
@immutable
final class PickAudio extends AudioAsk {
  const PickAudio(this.track);

  final TrackInfo track;

  @override
  bool operator ==(Object other) => other is PickAudio && other.track == track;

  @override
  int get hashCode => track.hashCode;
}

/// That the tracks are read again.
final class ReadAudioAgain extends AudioAsk {
  const ReadAudioAgain();
}

/// The page with the delay and the way back to none.
final class OpenAudioDelay extends AudioAsk {
  const OpenAudioDelay();
}

/// That the sound comes when it comes.
final class ResetAudioDelay extends AudioAsk {
  const ResetAudioDelay();
}

/// What the Audio tab shows of.
@immutable
final class AudioFacts {
  const AudioFacts({
    required this.tracks,
    this.failed = false,
    this.active,
    this.delay,
    this.delayMost,
  });

  /// In the engine's own order. Null while they are being read.
  final List<TrackInfo>? tracks;

  /// Whether they couldn't be read.
  final bool failed;

  /// The id of the one that is on, as the engine says it: the tick waits for
  /// that, and never goes where the engine refuses to.
  final String? active;

  /// How much later the sound comes. Null where the engine can't move it.
  final Duration? delay;

  /// How far it can, earlier or later. Null where it has no end of its own.
  final Duration? delayMost;
}

/// The id of the delay's row, which its page goes back to.
const String audioDelayRow = 'delay';

/// The sound there is to choose from, and how it lies against the picture.
///
/// [television] says that a row can't hold a button of its own, so that OK on
/// the delay opens a page.
PanelContent<AudioAsk> audioContent(
  AudioFacts facts, {
  required bool television,
  required AppLocalizations l10n,
}) {
  final AudioFacts(:failed, :active, :delay, :delayMost) = facts;
  final tracks = [
    for (final track in facts.tracks ?? const <TrackInfo>[])
      if (!track.ref.isOff) track,
  ];
  final titles = trackTitles(tracks, l10n);
  final ids = trackRows(titles);
  final none = tracks.isEmpty;
  return PanelContent([
    PanelSection(
      blank: failed
          ? PanelBlank.failed(l10n.playerPanelAudioUnread)
          : facts.tracks == null
          ? const PanelBlank.reading()
          : none
          ? PanelBlank.empty(l10n.noAudioTracksReported, icon: NfIcons.music)
          : null,
      rows: [
        if (!failed)
          for (final (i, track) in tracks.indexed)
            PanelOption(
              id: ids[i],
              does: PickAudio(track),
              title: titles[i],
              line: trackLine(track, l10n, title: titles[i]),
              chosen: track.ref.id == active,
            ),
        if (failed || none && facts.tracks != null)
          PanelOption(
            id: PanelRow.retry,
            does: const ReadAudioAgain(),
            title: l10n.retry,
            icon: NfIcons.refresh,
          ),
      ],
    ),
    if (delay != null)
      PanelSection(
        rows: [
          delayStepper(
            delay,
            id: audioDelayRow,
            title: l10n.audioDelay,
            line: l10n.playerPanelAudioDelayKept,
            does: television ? const OpenAudioDelay() : null,
            most: delayMost,
          ),
        ],
      ),
  ]);
}

/// A TV's page for the delay: the same row, and the way back to none.
PanelContent<AudioAsk> audioDelayContent(
  Duration delay,
  AppLocalizations l10n, {
  Duration? most,
}) => PanelContent([
  PanelSection(
    rows: [
      delayStepper(
        delay,
        id: audioDelayRow,
        title: l10n.audioDelay,
        line: l10n.playerPanelAudioDelayKept,
        most: most,
      ),
      PanelOption(
        id: 'reset',
        does: delay == Duration.zero ? null : const ResetAudioDelay(),
        title: l10n.resetDelay,
        icon: NfIcons.reset,
      ),
    ],
  ),
]);
