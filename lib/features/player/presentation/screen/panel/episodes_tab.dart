import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/widgets.dart';
import 'package:sky_core/sky_core.dart';

import '../../../../../common/l10n/season_text.dart';
import '../../../../../common/sources/source_filter_strip.dart'
    show SourceFilter, SourceFilterStrip;
import '../../../../../common/widgets/held_list.dart' show HeldHandles;
import '../../../../../l10n/generated/app_localizations.dart';
import '../../view_models/player_episodes.dart';
import '../../view_models/player_panel_model.dart';
import 'episode_tile.dart';
import 'panel_host.dart';
import 'panel_rows.dart';
import 'strip_over_rows.dart';

/// The Episodes tab: a season's episodes, under the seasons where there are
/// several.
Widget episodesTab(BuildContext context, PanelHost panel, PanelData data) =>
    _EpisodesTab(
      panel: panel,
      episodes: data.episodes,
      seasonNames: data.seasonNames,
      hasSpecials: data.hasSpecials,
      playing: data.currentEpisode,
    );

class _EpisodesTab extends StatefulWidget {
  const _EpisodesTab({
    required this.panel,
    required this.episodes,
    required this.seasonNames,
    required this.hasSpecials,
    required this.playing,
  });

  final PanelHost panel;
  final List<Episode> episodes;
  final List<SeasonName> seasonNames;
  final bool hasSpecials;
  final Episode? playing;

  @override
  State<_EpisodesTab> createState() => _EpisodesTabState();
}

class _EpisodesTabState extends State<_EpisodesTab> {
  /// The one that is shown. It stays when the film goes on into the next: a
  /// person may be reading here.
  late int _season = _toOpen;

  int get _toOpen => seasonToOpen(
    widget.episodes,
    widget.playing,
    hasSpecials: widget.hasSpecials,
  );

  /// What was made last, and of what: the player tells its panel something new
  /// with each source it has checked, and a season can have a thousand rows.
  PanelContent<PickEpisode>? _content;
  (List<Episode>, int, Episode?, AppLocalizations)? _madeOf;

  PanelContent<PickEpisode> _contentIn(AppLocalizations l10n) {
    final _EpisodesTab(:episodes, :playing) = widget;
    if (_madeOf case (final of, final season, final played, final words)
        when season == _season &&
            played == playing &&
            words == l10n &&
            listEquals(of, episodes)) {
      return _content!;
    }
    _madeOf = (episodes, _season, playing, l10n);
    return _content = episodesContent(
      episodes,
      season: _season,
      hasSpecials: widget.hasSpecials,
      playing: playing,
      l10n: l10n,
    );
  }

  void _press(PickEpisode pick) {
    final panel = widget.panel..close();
    if (!pick.playing) panel.parts.onPickEpisode?.call(pick.episode);
  }

  Widget _draw(PanelEpisode<PickEpisode> row, HeldHandles handles) =>
      EpisodeTile(
        row,
        handles,
        progress: widget.panel.parts.episodeProgress,
        playback: widget.panel.parts.playback,
      );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final _EpisodesTab(:panel, :episodes, :seasonNames, :hasSpecials) = widget;
    final seasons = seasonsOf(episodes, hasSpecials: hasSpecials);
    if (!seasons.contains(_season)) _season = _toOpen;
    return StripOverRows(
      panel: panel,
      id: 'player.panel.episodes',
      strip: seasons.length < 2
          ? null
          : SourceFilterStrip(
              id: 'player.panel.seasons',
              single: true,
              filled: true,
              filters: [
                for (final season in seasons)
                  SourceFilter(
                    name: '$season',
                    label: seasonTextOf(season, l10n, sent: seasonNames),
                    selected: season == _season,
                  ),
              ],
              onToggle: (season) =>
                  setState(() => _season = int.parse(season.name)),
            ),
      rows: PanelRows<PickEpisode>(
        // Another season is another list, which opens on its own row.
        key: ValueKey(_season),
        panel: panel,
        id: 'episodes',
        content: _contentIn(l10n),
        onPress: _press,
        draw: _draw,
      ),
    );
  }
}
