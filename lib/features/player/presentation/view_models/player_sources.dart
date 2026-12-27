import 'package:flutter/foundation.dart' show immutable, listEquals;
import 'package:sky_core/sky_core.dart';

import '../../../../common/sources/source_filter.dart';
import '../../../../common/sources/source_row.dart';
import '../../../../l10n/generated/app_localizations.dart';
import '../../application/panel_data.dart' show PanelData;
import '../../domain/source_facts.dart' show sourceFactsOf;
import '../../domain/source_row_status.dart';
import 'player_panel_model.dart' show PanelNote;

/// What is only known of a link once it plays.
@immutable
final class PlayingFacts {
  const PlayingFacts({this.inSoftware = false, this.passedCheck = false});

  /// Whether the processor decodes the picture, as the device's decoder can't.
  final bool inSoftware;

  /// Whether the link's site let the app in after a check that asks for a
  /// person.
  final bool passedCheck;

  @override
  bool operator ==(Object other) =>
      other is PlayingFacts &&
      other.inSoftware == inSoftware &&
      other.passedCheck == passedCheck;

  @override
  int get hashCode => Object.hash(inSoftware, passedCheck);
}

/// What the Sources tab shows.
@immutable
final class PlayerSources {
  const PlayerSources({
    required this.rows,
    required this.tiers,
    this.tier,
    this.note,
  });

  /// The links of [data], those of the tier that was [wanted] alone.
  ///
  /// A tier that has gone is no filter: its chip has gone with it, so nothing
  /// would undo it. It is one again when it comes back.
  factory PlayerSources.of(
    PanelData data, {
    SourceTier? wanted,
    PlayingFacts playing = const PlayingFacts(),
    required AppLocalizations l10n,
  }) {
    final all = [
      for (final (index, stream) in data.sources.indexed)
        _rowOf(index, stream, data, playing, l10n),
    ];
    final tiers = tiersOf(all);
    final tier = tiers.contains(wanted) ? wanted : null;
    return PlayerSources(
      rows: rowsOfTier(all, tier),
      // One is no choice, and would look like a filter that is on.
      tiers: tiers.length > 1 ? tiers : const [],
      tier: tier,
      note: data.qualityFilteredFallback && tier == null && all.isNotEmpty
          ? PanelNote(l10n.playerQualityFilterDropped)
          : null,
    );
  }

  /// Each is known by its place in [PanelData.sources], filtered or not: a pick
  /// is told by it, and so is what the player found out about a link.
  final List<SourceRow> rows;

  /// The qualities there are to choose from, best first.
  final List<SourceTier> tiers;

  /// The one that the rows are narrowed to.
  final SourceTier? tier;

  /// Why links are here that the person's quality setting leaves out.
  final PanelNote? note;

  /// The [SourceFilter.name] of the chip for all of them. No tier is called so.
  static const String all = 'all';

  /// The chips over the links, of which always one is on: all of them, and then
  /// each quality. None where there is nothing to choose.
  List<SourceFilter> filters(AppLocalizations l10n) => tiers.isEmpty
      ? const []
      : [
          SourceFilter(name: all, label: l10n.all, selected: tier == null),
          for (final each in tiers)
            SourceFilter(
              name: each.name,
              label: each.label,
              selected: each == tier,
            ),
        ];

  /// What is wanted once [chip] was pressed. The one that is on goes back to all.
  static SourceTier? wantedBy(SourceFilter chip) =>
      chip.name == all || chip.selected
      ? null
      : SourceTier.values.byName(chip.name);

  @override
  bool operator ==(Object other) =>
      other is PlayerSources &&
      listEquals(other.rows, rows) &&
      listEquals(other.tiers, tiers) &&
      other.tier == tier &&
      other.note == note;

  @override
  int get hashCode =>
      Object.hash(Object.hashAll(rows), Object.hashAll(tiers), tier, note);
}

/// The heights of the qualities that a link's own words name.
const Map<String, int> _heights = {
  '4K': 2160,
  '2K': 1440,
  '1080p': 1080,
  '720p': 720,
  '480p': 480,
  '360p': 360,
};

/// What a link says of itself.
typedef LinkFacts = ({
  String title,
  String? provider,
  String? detail,
  int? height,
  int? bytes,
  int? seeders,
});

/// What a row says of [stream], in the panel and while its film opens: its file's
/// name, or else its label without what people choose by, which stands under it.
LinkFacts linkFactsOf(StreamResult stream) {
  final facts = sourceFactsOf(stream);
  final beside = facts.beside;
  return (
    title: stream.fileName ?? facts.title,
    provider: sourceProvider(stream),
    // The badges say its quality.
    detail: stream.fileName == null || beside.isEmpty || beside == 'Auto'
        ? null
        : beside,
    height: _heights[facts.quality],
    bytes: facts.bytes,
    seeders: facts.seeders,
  );
}

SourceRow _rowOf(
  int index,
  StreamResult stream,
  PanelData data,
  PlayingFacts playing,
  AppLocalizations l10n,
) {
  final facts = linkFactsOf(stream);
  final isOn = index == data.currentSourceIndex;
  // What playing it found out counts before what the check says.
  final reach = sourceReachabilityOf(
    stream,
    data.probes[index],
    hasPlayed: data.playedSources.contains(index),
  );
  final note = [
    if (isOn && playing.inSoftware) l10n.playerPanelSourceSoftware,
    if (isOn && playing.passedCheck) l10n.playerPanelSourceChecked,
  ].join(' · ');
  return SourceRow(
    id: index,
    title: facts.title,
    provider: facts.provider,
    detail: facts.detail,
    height: facts.height,
    bytes: facts.bytes,
    seeders: facts.seeders,
    reach: switch (reach) {
      SourceReachability.notChecked => SourceReach.notChecked,
      SourceReachability.checking => SourceReach.checking,
      SourceReachability.reachable => SourceReach.reachable,
      SourceReachability.unseekable => SourceReach.unseekable,
      SourceReachability.unreachable ||
      SourceReachability.gone => SourceReach.unreachable,
      SourceReachability.notVideo => SourceReach.notVideo,
    },
    // The one that is being tried all the same has yet to show what it does.
    reason: reach == SourceReachability.gone && !isOn
        ? l10n.libraryReasonLink
        : null,
    note: note.isEmpty ? null : note,
    playing: isOn,
    unplayable: data.failedSources.contains(index),
  );
}
