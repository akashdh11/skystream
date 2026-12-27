import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart'
    show
        ArtworkKind,
        NfArtwork,
        NfContext,
        NfIcons,
        NfInteractionKind,
        NfInteractive,
        NfProgressBar;

import '../../../../../common/widgets/held_list.dart' show HeldHandles;
import '../../../../../common/widgets/quiet_row.dart';
import '../../../../../l10n/generated/app_localizations.dart';
import '../../../application/panel_data.dart'
    show EpisodeProgress, EpisodeProgressLookup;
import '../../../application/playback_notifier.dart';
import '../../view_models/player_episodes.dart';
import '../../view_models/player_panel_model.dart';
import 'panel_row_tile.dart';

/// A row of the Episodes tab: a picture of the episode with how far it was seen,
/// what it is called, and in one line how long it is and when it aired.
///
/// [progress] is asked as the row is first drawn, and again when it says
/// something else: when it begins to play, or ends. The one that plays goes by
/// [playback], as it was then: a bar that moved would cost a weak TV frames of the
/// film beside it.
class EpisodeTile extends StatelessWidget {
  const EpisodeTile(
    this.row,
    this.handles, {
    super.key,
    this.progress,
    this.playback,
  });

  final PanelEpisode<PickEpisode> row;
  final HeldHandles handles;
  final EpisodeProgressLookup? progress;
  final PlaybackNotifier? playback;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final look = PanelRowLook(context.nf, l10n);
    final now = playback?.value;
    final row = seenEpisode(
      this.row,
      progress?.call(this.row.does!.episode) ?? EpisodeProgress.none,
      l10n,
      now: now == null
          ? null
          : (position: now.position, duration: now.duration),
    );
    final PanelEpisode(progress: begun) = row;
    // Built once, and not with each step of the focus.
    final still = Padding(
      padding: EdgeInsetsDirectional.only(end: look.beforeMark),
      child: _Still(row),
    );
    return NfInteractive(
      kind: NfInteractionKind.row,
      shape: look.shape,
      stopId: handles.stopId,
      focusNode: handles.node,
      autofocus: handles.autofocus,
      onTap: handles.onPress,
      selected: row.playing,
      semanticLabel: [
        row.title,
        ?row.line,
        for (final tag in row.tags) tag.text,
        ?row.aired,
        if (begun != null) l10n.percentWatched((begun * 100).round()),
      ].join(', '),
      builder: (context, state) => ExcludeSemantics(
        child: QuietRowFace(
          look: look,
          state: state,
          title: row.title,
          line: row.quiet(),
          start: (_, _) => still,
          isOn: row.playing,
          end: row.playing ? QuietRowEnd.chosen : QuietRowEnd.nothing,
        ),
      ),
    );
  }
}

/// The picture of an episode: dimmed once it was seen, with a bar along its foot
/// that shows how far.
class _Still extends StatelessWidget {
  const _Still(this.row);

  final PanelEpisode<PickEpisode> row;

  /// 16:9, on every device.
  static const Size _size = Size(104, 58.5);

  @override
  Widget build(BuildContext context) {
    final PanelEpisode(:watched, :progress) = row;
    return ClipRRect(
      borderRadius: const BorderRadius.all(Radius.circular(8)),
      child: SizedBox.fromSize(
        size: _size,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (row.still case final still?)
              NfArtwork(
                url: still,
                kind: ArtworkKind.still,
                width: _size.width,
                height: _size.height,
              )
            else
              // As on the title's page.
              ColoredBox(
                color: context.nf.colors.surface3,
                child: Icon(
                  NfIcons.film,
                  size: 20,
                  color: context.nf.colors.text2,
                ),
              ),
            if (watched) const ColoredBox(color: Color(0x47000000)),
            if (watched || progress != null)
              Align(
                alignment: Alignment.bottomCenter,
                child: NfProgressBar(
                  value: watched ? 1 : progress!,
                  onArt: true,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
