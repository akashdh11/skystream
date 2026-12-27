import 'dart:async' show unawaited;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:nightfall/nightfall.dart' show DeviceClass;
import 'package:sky_core/sky_core.dart';

import '../../../../../common/l10n/season_text.dart';
import '../../../../../common/net/net_providers.dart' show clearanceProvider;
import '../../../../../common/sources/source_filter_strip.dart'
    show SourceFilter;
import '../../../../../common/sources/source_labels.dart';
import '../../../../../common/sources/source_row.dart'
    show SourceRow, SourceTier;
import '../../../application/panel_data.dart' show EpisodeProgress;
import '../../../application/playback_notifier.dart';
import '../../../application/track_list_model.dart';
import '../../../domain/track_memory.dart' show withTrackLanguage;
import '../../view_models/player_audio.dart';
import '../../view_models/player_delay.dart' show delayAfter;
import '../../view_models/player_episodes.dart';
import '../../view_models/player_files.dart';
import '../../view_models/player_panel_model.dart';
import '../../view_models/player_quality.dart';
import '../../view_models/player_sources.dart';
import '../osd_news.dart' show Selection;
import 'panel_face.dart';
import 'panel_pane.dart';

/// The Sources tab: every link there is, under the qualities they can be narrowed
/// to.
final class SourcesPane extends PanelPane {
  SourcesPane(super.desk) {
    follow(desk.parts.data);
    _playback.addListener(_ask);
    desk.parts.data.addListener(_ask);
    _ask();
  }

  late final PlaybackNotifier _playback = desk.parts.playback;
  PanelData get _data => desk.parts.data.value;

  /// The quality whose chip is on, also while it has no link.
  SourceTier? _wanted;

  /// Whether the link that plays is decoded by the processor, and the moment of
  /// the film that this was asked at last.
  bool _isInSoftware = false;
  (int, bool, int)? _askedAt;

  /// Asks the engine who decodes: once for each link, again as its picture comes
  /// and as its tracks change, which is when a decoder is made.
  void _ask() {
    final value = _playback.value;
    final now = (_data.currentSourceIndex, value.pictured, value.trackRevision);
    if (now == _askedAt) return;
    // Said of another link it would be wrong.
    if (now.$1 != _askedAt?.$1 && _isInSoftware) {
      _isInSoftware = false;
      changed();
    }
    _askedAt = now;
    if (value.pictured && _playback.capabilities.stats) unawaited(_read(now));
  }

  Future<void> _read((int, bool, int) asked) async {
    final bool isInSoftware;
    try {
      isInSoftware = (await _playback.engine.stats()).hardwareVideo == false;
    } on Object {
      // A note less.
      return;
    }
    if (isDisposed || asked != _askedAt) return;
    if (isInSoftware == _isInSoftware) return;
    _isInSoftware = isInSoftware;
    changed();
  }

  /// Whether the link that plays is on a site that has let the app in.
  bool get _hasPassedCheck {
    final PanelData(:sources, currentSourceIndex: at) = _data;
    if (at < 0 || at >= sources.length) return false;
    final address = Uri.tryParse(sources[at].url);
    return address != null &&
        desk.app.read(clearanceProvider).forUri(address) != null;
  }

  PlayerSources get _now {
    rows;
    return _sources;
  }

  late PlayerSources _sources;

  @override
  bool get isSingle => true;

  @override
  List<SourceFilter> get filters => _now.filters(l10n);

  @override
  void toggle(SourceFilter filter) {
    _wanted = PlayerSources.wantedBy(filter);
    changed();
  }

  @override
  Object? get list => _now.tier;

  @override
  PaneRows build() {
    final PlayerSources(:rows, :note) = _sources = PlayerSources.of(
      _data,
      wanted: _wanted,
      playing: PlayingFacts(
        inSoftware: _isInSoftware,
        passedCheck: _hasPassedCheck,
      ),
      l10n: l10n,
    );
    final labels = SourceLabels(l10n);
    return PaneRows(
      [
        for (final (index, row) in rows.indexed)
          PaneRow(
            '${row.id}',
            WordsFace.source(row, labels),
            over: [if (index == 0) ?note],
            isFirst: index == 0,
          ),
      ],
      alone: [if (rows.isEmpty) ?note],
      entry: '${_data.currentSourceIndex}',
    );
  }

  /// Closes first: the pick takes the picture away, and people want to see
  /// whether the new one plays.
  @override
  void press(String id) {
    final SourceRow? row = _now.rows
        .where((row) => '${row.id}' == id)
        .firstOrNull;
    if (row == null) return;
    final parts = desk.parts;
    desk.close();
    parts.onPickSource?.call(row.id);
  }

  @override
  void dispose() {
    _playback.removeListener(_ask);
    desk.parts.data.removeListener(_ask);
    super.dispose();
  }
}

/// The Quality tab: the heights a stream comes in.
final class QualityPane extends ContentPane<PickQuality> {
  QualityPane(super.desk) {
    follow(desk.parts.data);
    follow(_height);
  }

  late final _height = Selection(
    desk.parts.playback,
    () => desk.parts.playback.value.videoSize?.height,
  );

  @override
  PanelContent<PickQuality> content() => qualityContent(
    desk.parts.data.value,
    videoHeight: _height.value,
    l10n: l10n,
  );

  /// Closes first: the stream may open again, which is to be seen.
  @override
  void ask(PickQuality does) {
    final parts = desk.parts;
    desk.close();
    parts.onPickQuality?.call(does.height);
  }
}

/// The Files tab: the videos of a torrent that has several.
final class FilesPane extends ContentPane<PickFile> {
  FilesPane(super.desk) {
    follow(desk.parts.data);
  }

  @override
  PanelContent<PickFile> content() {
    final PanelData(:files, :currentFileIndex) = desk.parts.data.value;
    return filesContent(files, playing: currentFileIndex, l10n: l10n);
  }

  @override
  void ask(PickFile does) {
    final parts = desk.parts;
    desk.close();
    if (!does.playing) parts.onPickFile?.call(does.file);
  }
}

/// The Episodes tab: a season's episodes, under the seasons where there are
/// several.
final class EpisodesPane extends ContentPane<PickEpisode> {
  EpisodesPane(super.desk) {
    follow(Selection(desk.parts.data, () => (_listed, _data.currentEpisode)));
  }

  PanelData get _data => desk.parts.data.value;

  /// The episodes, as the same list for as long as it holds the same: the player
  /// tells its panel something new with each source it has checked, and a season
  /// can have a thousand rows.
  List<Episode> get _listed {
    final now = _data.episodes;
    return listEquals(now, _episodes) ? _episodes : _episodes = now;
  }

  List<Episode> _episodes = const [];

  /// The one that is shown. It stays when the film goes on into the next: a
  /// person may be reading here.
  late int _season = _toOpen;

  int get _toOpen => seasonToOpen(
    _data.episodes,
    _data.currentEpisode,
    hasSpecials: _data.hasSpecials,
  );

  List<int> get _seasons =>
      seasonsOf(_data.episodes, hasSpecials: _data.hasSpecials);

  int get _shown => _seasons.contains(_season) ? _season : _season = _toOpen;

  @override
  bool get isSingle => true;

  @override
  List<SourceFilter> get filters {
    final seasons = _seasons;
    final shown = _shown;
    return [
      if (seasons.length > 1)
        for (final season in seasons)
          SourceFilter(
            name: '$season',
            label: seasonTextOf(season, l10n, sent: _data.seasonNames),
            selected: season == shown,
          ),
    ];
  }

  @override
  void toggle(SourceFilter filter) {
    _season = int.parse(filter.name);
    changed();
  }

  @override
  Object? get list => _shown;

  @override
  PanelContent<PickEpisode> content() => episodesContent(
    _data.episodes,
    season: _shown,
    hasSpecials: _data.hasSpecials,
    playing: _data.currentEpisode,
    l10n: l10n,
  );

  /// How far it was seen is asked as the row is first drawn, and again when it
  /// says something else: when it begins to play, or ends.
  @override
  RowFace faceOf(PanelRow<PickEpisode> row) {
    final now = desk.parts.playback.value;
    return row is PanelEpisode<PickEpisode>
        ? LateFace(
            () => WordsFace.episode(
              seenEpisode(
                row,
                desk.parts.episodeProgress?.call(row.does!.episode) ??
                    EpisodeProgress.none,
                l10n,
                now: (position: now.position, duration: now.duration),
              ),
            ),
          )
        : super.faceOf(row);
  }

  @override
  void ask(PickEpisode does) {
    final parts = desk.parts;
    desk.close();
    if (!does.playing) parts.onPickEpisode?.call(does.episode);
  }
}

/// The Audio tab: the sound there is to choose from, and its delay.
///
/// It stays open after a pick, so that people hear what they chose.
final class AudioPane extends ContentPane<AudioAsk> {
  AudioPane(super.desk) {
    follow(_tracks);
    follow(_now);
    unawaited(_read());
  }

  PlaybackNotifier get _playback => desk.parts.playback;
  late final _tracks = TrackListModel(_playback);
  late final _now = Selection(
    _playback,
    () => (
      active: _playback.value.activeAudioId,
      delay: _playback.capabilities.audioDelay
          ? _playback.value.audioDelay
          : null,
      // Another route inside the engine can go less far.
      delayMost: _playback.capabilities.audioDelayMost,
    ),
  );
  bool _hasFailed = false;

  Future<void> _read() async {
    var hasFailed = false;
    try {
      await _tracks.reload();
    } on Object {
      // The rows there are stay: they were right a moment ago.
      hasFailed = _tracks.value == null;
    }
    if (isDisposed || hasFailed == _hasFailed) return;
    _hasFailed = hasFailed;
    changed();
  }

  @override
  PanelContent<AudioAsk> content() {
    final (:active, :delay, :delayMost) = _now.value;
    return audioContent(
      AudioFacts(
        tracks: _tracks.value?.audio,
        // Those that come later by themselves are as good.
        failed: _hasFailed && _tracks.value == null,
        active: active,
        delay: delay,
        delayMost: delayMost,
      ),
      television: desk.device == DeviceClass.tv,
      l10n: l10n,
    );
  }

  @override
  void ask(AudioAsk does) {
    switch (does) {
      case final PickAudio pick:
        unawaited(_pick(pick));
      case ReadAudioAgain():
        unawaited(_read());
      case OpenAudioDelay():
        desk.openPage(_AudioDelayPane(desk));
      case ResetAudioDelay():
        _setDelay(desk, Duration.zero);
    }
  }

  Future<void> _pick(PickAudio pick) async {
    try {
      await desk.parts.actions.selectAudio(withTrackLanguage(pick.track));
    } on Object {
      // The list was out of date, or the engine wouldn't have offered it.
      if (!isDisposed) await _read();
    }
  }

  @override
  void step(String id, PanelStep step, {required bool held}) =>
      _stepDelay(desk, step, held: held);

  @override
  void dispose() {
    super.dispose();
    _tracks.dispose();
  }
}

/// The delay on its own, on a TV, with the way back to none.
final class _AudioDelayPane extends ContentPane<AudioAsk> {
  _AudioDelayPane(super.desk) {
    follow(_delay);
  }

  late final _delay = Selection(
    desk.parts.playback,
    () => (
      now: desk.parts.playback.value.audioDelay,
      most: desk.parts.playback.capabilities.audioDelayMost,
    ),
  );

  @override
  String get title => l10n.audioDelay;

  @override
  PanelContent<AudioAsk> content() =>
      audioDelayContent(_delay.value.now, l10n, most: _delay.value.most);

  @override
  void ask(AudioAsk does) => _setDelay(desk, Duration.zero);

  @override
  void step(String id, PanelStep step, {required bool held}) =>
      _stepDelay(desk, step, held: held);
}

void _stepDelay(PanelDesk desk, PanelStep step, {required bool held}) =>
    _setDelay(
      desk,
      delayAfter(
        desk.parts.playback.value.audioDelay,
        step,
        held: held,
        most: desk.parts.playback.capabilities.audioDelayMost,
      ),
    );

void _setDelay(PanelDesk desk, Duration delay) => unawaited(
  // Refused only by an engine that has just lost it, and then the row goes.
  desk.parts.actions.setAudioDelay(delay).onError((_, _) {}),
);
