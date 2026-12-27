import '../../../../l10n/generated/app_localizations.dart';
import '../../application/player_view_state.dart';
import '../../domain/source_row_status.dart'
    show SourceReachability, sourceRowLabel;
import 'player_labels.dart' show torrentPeersLine;
import 'startup_model.dart';

/// What the player knows between two videos, for the one line that stands over
/// the picture then. [check] is the site's check that the links wait for.
StartupFacts factsBetween(
  PlayerViewState view,
  AppLocalizations l10n, {
  StartupCheck? check,
}) {
  final PlayerViewState(:startup, :torrentFileLabel) = view;
  final sources = startup.sources;
  final current = switch (startup.currentIndex) {
    final index? when index < sources.length => sources[index],
    _ => null,
  };
  final failed = view.stage == PlayerStage.failed;
  return StartupFacts(
    sourceName:
        torrentFileLabel ?? (current == null ? null : sourceRowLabel(current)),
    status: switch (startup.pluginName) {
      final plugin? when sources.isEmpty => l10n.playerGettingLinks(plugin),
      _ => null,
    },
    notice: view.notice,
    detail: torrentPeersLine(
      l10n,
      status: view.torrentStatus,
      attemptIsTorrent: startup.isTorrent,
      pictureUp: view.pictureUp,
      failed: failed,
    ),
    // Only whether there are any counts for the line.
    rows: [
      for (final source in sources)
        StartupRow(
          label: sourceRowLabel(source),
          reachability: SourceReachability.notChecked,
        ),
    ],
    failed: failed,
    failure: view.failure,
    check: check,
    signInWanted: view.signInWanted,
    files: startup.files,
    overPicture: true,
  );
}
