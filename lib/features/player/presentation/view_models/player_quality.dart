import 'package:flutter/foundation.dart' show immutable;

import '../../../../core/network/link_probe_service.dart'
    show resolutionLabelFor;
import '../../../../l10n/generated/app_localizations.dart';
import '../../domain/hls_quality.dart';
import 'player_panel_model.dart';

/// What a row of the Quality tab asks for: a picture no higher than [height], or
/// with null whatever the player finds best.
@immutable
final class PickQuality {
  const PickQuality(this.height);

  final int? height;

  @override
  bool operator ==(Object other) =>
      other is PickQuality && other.height == height;

  @override
  int get hashCode => height.hashCode;
}

/// Auto, with the height that plays now, then each height there is, tallest
/// first.
///
/// The tick is on the pick. One can ask for a height that this film doesn't
/// have, since it holds for the next film too: then it is on the one that plays
/// for it.
PanelContent<PickQuality> qualityContent(
  PanelData data, {
  required double? videoHeight,
  required AppLocalizations l10n,
}) {
  final PanelData(qualityLadder: ladder, qualityPick: pick) = data;
  final ticked = pick == null ? null : heightUnderCap(pick, ladder);
  final now = pick == null ? nearestLadderHeight(videoHeight, ladder) : null;
  return PanelContent([
    PanelSection(
      rows: [
        PanelOption(
          id: 'auto',
          does: const PickQuality(null),
          title: now == null
              ? l10n.playerQualityAuto
              : l10n.playerQualityAutoPlaying(resolutionLabelFor(now)),
          chosen: pick == null,
        ),
        for (final height in ladder)
          PanelOption(
            id: '$height',
            does: PickQuality(height),
            title: resolutionLabelFor(height),
            chosen: height == ticked,
          ),
      ],
    ),
  ]);
}
