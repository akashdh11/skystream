import 'package:flutter/foundation.dart' show immutable;
import 'package:nightfall/nightfall.dart' show NfIcons;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart'
    show EngineCapabilities, TrackFlag, TrackInfo;

import '../../../../l10n/generated/app_localizations.dart';
import '../../domain/side_car_subtitles.dart';
import '../../domain/track_language.dart' show languageNameForCode;
import 'player_delay.dart';
import 'player_panel_model.dart';
import 'player_tracks.dart';

/// What the rows of the Subtitles tab ask for.
sealed class SubtitleAsk {
  const SubtitleAsk();
}

/// That [track] of the film is on, or none.
@immutable
final class PickSubtitle extends SubtitleAsk {
  const PickSubtitle(this.track);

  final TrackInfo? track;

  @override
  bool operator ==(Object other) =>
      other is PickSubtitle && other.track == track;

  @override
  int get hashCode => track.hashCode;
}

/// That [file] is on, which is read first where it hasn't been, or again where
/// it couldn't be.
@immutable
final class PickSubtitleFile extends SubtitleAsk {
  const PickSubtitleFile(this.file);

  final SideCarTrack file;

  @override
  bool operator ==(Object other) =>
      other is PickSubtitleFile && other.file == file;

  @override
  int get hashCode => file.hashCode;
}

/// That [track] shows beside the one that is on, or none.
@immutable
final class PickSecondSubtitle extends SubtitleAsk {
  const PickSecondSubtitle(this.track);

  final TrackInfo? track;

  @override
  bool operator ==(Object other) =>
      other is PickSecondSubtitle && other.track == track;

  @override
  int get hashCode => track.hashCode;
}

/// What needs no more than its name.
enum SubtitleStep implements SubtitleAsk {
  /// The tracks are read again.
  readAgain,

  /// A file is chosen from this device.
  loadFile,

  /// The pages behind the rows.
  search,
  style,
  second,
  delay,

  /// The subtitles come when they come.
  resetDelay,
}

/// What the Subtitles tab shows of.
@immutable
final class SubtitleFacts {
  const SubtitleFacts({
    required this.tracks,
    this.failed = false,
    this.active,
    this.files = const [],
    this.activeFile,
    this.delay,
    this.style,
    this.hasSecond = false,
    this.second,
    this.noPicker = false,
  });

  /// The film's own, in the engine's order. Null while they are being read.
  final List<TrackInfo>? tracks;

  /// Whether they couldn't be read.
  final bool failed;

  /// The id of the one that is on, as the engine says it.
  final String? active;

  /// The files that the app draws itself, and how far each has come.
  final List<(SideCarTrack, SideCarStatus)> files;
  final SideCarTrack? activeFile;

  /// How much later the subtitles come. Null where nothing can move them.
  final Duration? delay;

  /// How they look, in words. Null where that can't be changed.
  final String? style;

  /// Whether the engine shows two at once, and which is the [second].
  final bool hasSecond;
  final TrackInfo? second;

  /// Whether this device turned out to have nothing to choose a file with.
  final bool noPicker;

  /// The film's own without the one that some engines have for "none".
  List<TrackInfo> get listed => [
    for (final track in tracks ?? const <TrackInfo>[])
      if (!track.ref.isOff) track,
  ];
}

/// Whether a delay moves the subtitle that is on, which some engines can't do to
/// one inside the film. With none on, it is for the next one.
bool movesSubtitles(
  EngineCapabilities can, {
  required Iterable<TrackInfo> tracks,
  required String? active,
  required bool fileIsOn,
}) {
  if (!can.subtitleDelay) return false;
  if (fileIsOn || can.embeddedSubtitleDelay) return true;
  for (final track in tracks) {
    if (track.ref.isOff || track.ref.id != active) continue;
    return track.flags.contains(TrackFlag.external);
  }
  return true;
}

/// The id of the row of [file].
String fileRow(SideCarTrack file) => 'file.${file.id}';

/// Off, the film's own subtitles and the files, and what can be done with them.
///
/// [television] says that a row can't hold a button of its own, so that OK on
/// the delay opens a page.
PanelContent<SubtitleAsk> subtitlesContent(
  SubtitleFacts facts, {
  required bool television,
  required AppLocalizations l10n,
}) {
  final SubtitleFacts(
    :failed,
    :active,
    :files,
    :activeFile,
    :delay,
    :style,
    :hasSecond,
    :second,
    :noPicker,
  ) = facts;
  final tracks = facts.listed;
  final titles = trackTitles(tracks, l10n);
  final ids = trackRows(titles);
  // The engine drops its own a moment after a file goes on, and the file is what
  // people see by then.
  final on = activeFile == null ? active : null;
  final isRead = facts.tracks != null || failed;
  final none = tracks.isEmpty && files.isEmpty;
  return PanelContent([
    PanelSection(
      rows: [
        PanelOption(
          id: 'off',
          does: const PickSubtitle(null),
          title: l10n.off,
          chosen: activeFile == null && on == null,
        ),
        for (final (i, track) in tracks.indexed)
          PanelOption(
            id: ids[i],
            does: PickSubtitle(track),
            title: titles[i],
            line: trackLine(track, l10n, title: titles[i]),
            chosen: track.ref.id == on,
          ),
        for (final (i, (file, status)) in files.indexed)
          PanelOption(
            id: fileRow(file),
            does: PickSubtitleFile(file),
            title: fileTitle(file, i, l10n),
            line: switch (status) {
              SideCarStatus.loading => l10n.loading,
              SideCarStatus.failed => l10n.playerPanelSubtitleFailed,
              SideCarStatus.idle || SideCarStatus.ready => null,
            },
            failed: status == SideCarStatus.failed,
            chosen: file == activeFile,
          ),
      ],
    ),
    if (failed || none)
      PanelSection(
        blank: failed
            ? PanelBlank.failed(l10n.playerPanelSubtitleUnread)
            : isRead
            ? PanelBlank.empty(l10n.noSubtitlesFound, icon: NfIcons.captions)
            : const PanelBlank.reading(),
        rows: [
          if (isRead)
            PanelOption(
              id: PanelRow.retry,
              does: SubtitleStep.readAgain,
              title: l10n.retry,
              icon: NfIcons.refresh,
            ),
        ],
      ),
    PanelSection(
      caption: l10n.options,
      rows: [
        PanelOption(
          id: 'load',
          does: SubtitleStep.loadFile,
          title: l10n.loadSubtitleFile,
          line: noPicker ? l10n.playerPanelSubtitleNoPicker : null,
          failed: noPicker,
          icon: NfIcons.add,
        ),
        PanelOption(
          id: 'search',
          does: SubtitleStep.search,
          title: l10n.searchSubtitlesOnline,
          icon: NfIcons.search,
          opens: true,
        ),
        // With one there is nothing to put beside it.
        if (hasSecond && (tracks.length > 1 || second != null))
          PanelOption(
            id: 'second',
            does: SubtitleStep.second,
            title: l10n.playerPanelSubtitleSecond,
            line: _titleOf(second, tracks, titles) ?? l10n.none,
            icon: NfIcons.layers,
            opens: true,
          ),
        if (delay != null)
          delayStepper(
            delay,
            id: 'delay',
            title: l10n.subtitleDelay,
            does: television ? SubtitleStep.delay : null,
          ),
        if (style != null)
          PanelOption(
            id: 'style',
            does: SubtitleStep.style,
            title: l10n.subtitleStyle,
            line: style,
            icon: NfIcons.textSize,
            opens: true,
          ),
      ],
    ),
  ]);
}

/// The page of the second subtitle: none, or any of the film's own but the one
/// that is on already.
PanelContent<SubtitleAsk> secondSubtitleContent(
  SubtitleFacts facts,
  AppLocalizations l10n,
) {
  final SubtitleFacts(:active, :second) = facts;
  final tracks = facts.listed;
  final titles = trackTitles(tracks, l10n);
  final ids = trackRows(titles);
  return PanelContent([
    PanelSection(
      rows: [
        PanelOption(
          id: 'none',
          does: const PickSecondSubtitle(null),
          title: l10n.none,
          chosen: second == null,
        ),
        for (final (i, track) in tracks.indexed)
          if (track.ref.id != active)
            PanelOption(
              id: ids[i],
              does: PickSecondSubtitle(track),
              title: titles[i],
              line: trackLine(track, l10n, title: titles[i]),
              chosen: track.ref == second?.ref,
            ),
      ],
    ),
  ]);
}

/// A TV's page for the delay: the same row, and the way back to none.
PanelContent<SubtitleAsk> subtitleDelayContent(
  Duration delay,
  AppLocalizations l10n,
) => PanelContent([
  PanelSection(
    rows: [
      delayStepper(delay, id: 'delay', title: l10n.subtitleDelay),
      PanelOption(
        id: 'reset',
        does: delay == Duration.zero ? null : SubtitleStep.resetDelay,
        title: l10n.resetDelay,
        icon: NfIcons.reset,
      ),
    ],
  ),
]);

String? _titleOf(
  TrackInfo? track,
  List<TrackInfo> tracks,
  List<String> titles,
) {
  if (track == null) return null;
  final at = tracks.indexWhere((each) => each.ref == track.ref);
  return at < 0 ? null : titles[at];
}

/// What a file is called: by its own name, else by its language, else by the
/// name in its address, else by its place.
String fileTitle(SideCarTrack file, int index, AppLocalizations l10n) {
  final label = file.label?.trim() ?? '';
  if (label.isNotEmpty) return label;
  final language = languageNameForCode(file.languageCode ?? '');
  if (language != null) return language;
  final name = _lastPartOf(file.url);
  return name.isEmpty ? l10n.playerTrackNumber(index + 1) : name;
}

String _lastPartOf(Uri address) {
  try {
    return address.pathSegments.lastOrNull ?? '';
  } on FormatException {
    // Written in letters that aren't UTF-8.
    return address.path.split('/').last;
  }
}
