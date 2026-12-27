// The player's start page and its options panel at the largest text size. Nothing
// overflows, no control is out of reach and no essential word is cut, down to the
// end of each list.
//
// A TV has no text size of its own, so it isn't here.
import 'dart:async' show unawaited;
import 'dart:convert' show utf8;
import 'dart:math' as math;

import 'package:dio/dio.dart' show CancelToken;
import 'package:flutter/foundation.dart' show FlutterExceptionHandler;
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show InputDecorator;
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        NfArtworkScope,
        NfButton,
        NfInteractive,
        PassThroughArtworkUrlResolver;
import 'package:sky_core/sky_core.dart' show DubStatus, Episode, StreamResult;
import 'package:sky_player_mpv/osd.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, focusedStopId, press;
import 'package:skystream/common/net/net_providers.dart' show clearanceProvider;
import 'package:skystream/core/network/clearance/clearance.dart' show Clearance;
import 'package:skystream/features/player/application/player_notice.dart';
import 'package:skystream/features/player/application/player_track_actions.dart';
import 'package:skystream/features/player/application/second_subtitle.dart';
import 'package:skystream/features/player/application/subtitle_search_provider.dart';
import 'package:skystream/features/player/data/player_platform_service.dart'
    show PlayerFormFactor;
import 'package:skystream/features/player/domain/entity/subtitle_model.dart'
    show OnlineSubtitle, SubtitleProvider;
import 'package:skystream/features/player/domain/side_car_subtitles.dart';
import 'package:skystream/features/player/domain/source_row_status.dart';
import 'package:skystream/features/player/domain/stream_resolver.dart'
    show ProbeOutcome;
import 'package:skystream/features/player/domain/subtitle_search_target.dart';
import 'package:skystream/features/player/domain/torrent_files.dart';
import 'package:skystream/features/player/presentation/osd/osd_look.dart';
import 'package:skystream/features/player/presentation/osd/panel/osd_panel.dart';
import 'package:skystream/features/player/presentation/player_form_factor_scope.dart';
import 'package:skystream/features/player/presentation/player_keys.dart';
import 'package:skystream/features/player/presentation/screen/panel/episode_tile.dart';
import 'package:skystream/features/player/presentation/screen/panel/panel_host.dart'
    show PanelParts;
import 'package:skystream/features/player/presentation/screen/player_bar_button.dart';
import 'package:skystream/features/player/presentation/screen/startup_rows.dart'
    show StartupRows;
import 'package:skystream/features/player/presentation/screen/startup_title.dart'
    show StartupTitle;
import 'package:skystream/features/player/presentation/screen/startup_view.dart';
import 'package:skystream/features/player/presentation/view_models/player_metrics.dart'
    show PlayerMetrics;
import 'package:skystream/features/player/presentation/view_models/player_panel_model.dart'
    show PanelMemory;
import 'package:skystream/features/player/presentation/view_models/startup_model.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../../support/app_golden.dart' show loadAppTestFonts, pumpAppScreen;
import '../../../support/readable.dart';
import '../../../support/silent_cache_manager.dart';
import '../support/osd_panel_app.dart';
import 'panel_tab_stage.dart';

const _presets = [
  FormFactorPreset.phonePortrait,
  FormFactorPreset.phoneLandscape,
  FormFactorPreset.tabletLandscape,
  FormFactorPreset.desktop,
];

typedef _MayCut = bool Function(Widget above, String text);

/// What is wrong on a page: what is cut, what overflows, and what is out of
/// reach.
final class _Look {
  _Look(this.tester, {this.mayCut});

  final WidgetTester tester;
  final _MayCut? mayCut;
  final _cut = <String>{};
  final _whole = <String>{};
  final _other = <String>{};

  /// What is wrong. Without one of the words the page [says] it isn't the page
  /// that was meant, and nothing it shows proves anything.
  Set<String> wrong({required List<String> says}) => {
    for (final text in says)
      if (!_cut.contains(text) && !_whole.contains(text)) 'not there: $text',
    ..._other,
    // A name may be cut in one place where another says it whole.
    for (final text in _cut.difference(_whole)) 'cut: $text',
  };

  /// Looks at the page [open] opens, and at each list in it down to its end.
  Future<void> at(Future<void> Function() open) async {
    final FlutterExceptionHandler? before = FlutterError.onError;
    FlutterError.onError = (error) =>
        _other.add('broken: ${error.exceptionAsString().split('\n').first}');
    try {
      await open();
      look();
      await _downEach(tester, look);
    } finally {
      FlutterError.onError = before;
    }
  }

  void look() {
    final seen = textsOn(tester, mayCut: mayCut);
    _cut.addAll(seen.cut);
    _whole.addAll(seen.whole);
    _other
      ..addAll(_outOfReach(tester))
      ..addAll(_tooLow(tester));
  }
}

/// Goes down each list on the page from its top to its end, and looks after each
/// step. A list may have opened on a row in its middle.
Future<void> _downEach(WidgetTester tester, void Function() look) async {
  final lists = [
    for (final list in tester.stateList<ScrollableState>(
      find.byType(Scrollable),
    ))
      if (list.widget.axis == Axis.vertical) list,
  ];
  for (final list in lists) {
    if (!list.mounted) continue;
    if (list.position.extentBefore > 0) {
      list.position.jumpTo(list.position.minScrollExtent);
      await tester.pump(const Duration(milliseconds: 300));
      look();
    }
    for (var stop = 0; stop < 30 && list.mounted; stop++) {
      final at = list.position;
      if (at.pixels >= at.maxScrollExtent) break;
      at.jumpTo(
        math.min(at.maxScrollExtent, at.pixels + at.viewportDimension * .8),
      );
      await tester.pump(const Duration(milliseconds: 300));
      look();
    }
  }
}

Rect _rectOf(Element element) {
  final box = element.renderObject! as RenderBox;
  return box.localToGlobal(Offset.zero) & box.size;
}

/// The controls that nobody can get to: they reach out of the window, and no
/// list brings them into it.
Iterable<String> _outOfReach(WidgetTester tester) sync* {
  final window =
      Offset.zero & tester.view.physicalSize / tester.view.devicePixelRatio;
  final controls = find.byWidgetPredicate(
    (widget) => widget is NfInteractive || widget is PlayerBarButton,
  );
  for (final element in controls.evaluate()) {
    final list = element.findAncestorStateOfType<ScrollableState>();
    final at = _rectOf(element);
    final room = list == null ? window : _rectOf(list.context as Element);
    final fits = switch (list?.widget.axis) {
      null =>
        room.inflate(.5).contains(at.topLeft) &&
            room.inflate(.5).contains(at.bottomRight),
      Axis.vertical => at.left >= room.left - .5 && at.right <= room.right + .5,
      Axis.horizontal =>
        at.top >= room.top - .5 && at.bottom <= room.bottom + .5,
    };
    if (!fits) yield 'out of reach: ${_nameOf(element.widget)}';
  }
}

String _nameOf(Widget control) => switch (control) {
  NfInteractive(:final semanticLabel?) => semanticLabel,
  NfInteractive(:final stopId) => '$stopId',
  PlayerBarButton(:final label) => label,
  _ => '$control',
};

/// The texts in a list that is lower than one line of them: they can be scrolled
/// and still not be read.
Iterable<String> _tooLow(WidgetTester tester) sync* {
  for (final element in find.byType(RichText).evaluate()) {
    final drawn = element.renderObject;
    if (drawn is! RenderParagraph || !drawn.hasSize) continue;
    final list = element.findAncestorStateOfType<ScrollableState>();
    if (list == null || list.widget.axis != Axis.vertical) continue;
    final line = drawn.getFullHeightForCaret(const TextPosition(offset: 0));
    final room = list.position.viewportDimension;
    if (room < line - .5) {
      yield 'too low (${room.round()} of ${line.round()}): '
          '${drawn.text.toPlainText()}';
    }
  }
}

/// That the text below [within] is twice as large as it is written.
void _expectTwice(WidgetTester tester, Finder within) =>
    expect(MediaQuery.textScalerOf(tester.element(within.first)).scale(10), 20);

/// That [look] finds nothing wrong on any preset.
Future<void> _expectRight(
  Future<Set<String>> Function(FormFactorPreset preset) look,
) async {
  expect({
    for (final preset in _presets)
      for (final fault in await look(preset)) '${preset.name}: $fault',
  }, isEmpty);
}

// ------------------------------------------------------------- the start page

const _film = 'The Long Way Round the Lighthouse at Glass Harbor';
const _episode = 'S1 E3 · The Night the Ferry Did Not Come';

/// Links as sources name them.
const _links = [
  'Nimbus · 2160p WEB-DL HDR',
  'Orbit · 1080p BluRay',
  'Lumen · 1080p WEB-DL',
  'Drift · 720p',
  'Halo · 480p',
];

/// The videos of a torrent.
const _videoOne = 'Glass.Harbor.S01E01.The.Ferry.1080p.WEB-DL.mkv';
const _videoTwo = 'Glass.Harbor.S01E02.Low.Tide.1080p.WEB-DL.mkv';

/// What the player says of a link that failed, in its own words.
const _whyEach = [
  'the link has expired and couldn\'t be renewed',
  'this kind of source doesn\'t play on this device',
  'this device can\'t play this video format',
  'no answer from the link',
  'the source stopped responding',
];

List<StartupRow> _rows({int? opening, bool failed = false}) => [
  for (final (i, name) in _links.indexed)
    StartupRow(
      label: name,
      reachability: const [
        SourceReachability.reachable,
        SourceReachability.unseekable,
        SourceReachability.notVideo,
        SourceReachability.notChecked,
        SourceReachability.checking,
      ][i],
      playState: i == opening
          ? SourcePlayState.opening
          : failed || i < (opening ?? 0)
          ? SourcePlayState.failed
          : SourcePlayState.untried,
      wrong: failed || i < (opening ?? 0) ? _whyEach[i] : null,
    ),
];

const _peers = '12/40 peers · 1.4 MB/s · 24 MB loaded';
const _longName = 'Nimbus Extended Collection · 2160p WEB-DL HDR10 Atmos';

typedef _Start = ({StartupFacts facts, List<String> says});

/// Whose words may be cut on the start page: the film's name and the episode's,
/// as over the film. Whoever is here pressed Play beside them, and Back brings
/// them again. All else there is to say stands whole.
bool _titleMayCut(Widget above, String text) => above is StartupTitle;

final _starts = <String, _Start>{
  'loading': (facts: const StartupFacts(), says: ['Loading…']),
  'a site wants to see a person': (
    facts: const StartupFacts(
      check: StartupCheck(
        'nimbus.example needs a quick check',
        needsPerson: true,
      ),
    ),
    says: ['nimbus.example needs a quick check', 'Verify'],
  ),
  'trying a source after another': (
    facts: StartupFacts(
      rows: _rows(opening: 2),
      currentIndex: 2,
      sourceName: _links[2],
      attempt: (index: 3, total: 5),
    ),
    // The list's heading gives way to its rows.
    says: [
      _links[2],
      _links.first,
      "The link has expired and couldn't be renewed",
    ],
  ),
  'trying a source with a long name': (
    facts: const StartupFacts(
      rows: [
        StartupRow(
          label: _longName,
          reachability: SourceReachability.reachable,
          playState: SourcePlayState.opening,
        ),
      ],
      currentIndex: 0,
      sourceName: _longName,
    ),
    says: [_longName],
  ),
  'a torrent finds its peers': (
    facts: StartupFacts(
      rows: _rows(opening: 0),
      currentIndex: 0,
      sourceName: _links[0],
      detail: _peers,
    ),
    says: [_peers, _links.first],
  ),
  'the source before plays again': (
    facts: StartupFacts(
      rows: _rows(opening: 0),
      currentIndex: 0,
      sourceName: _links[0],
      notice: const SourceRestoredNotice(),
    ),
    says: ['That source would not play. Restored the previous one.'],
  ),
  'nothing plays, with the list of the sources': (
    facts: StartupFacts(
      rows: _rows(failed: true),
      failed: true,
      failure: const NoSourcesPlayableFailure(
        5,
        reason: LinkGoneFailure('', notRenewed: true),
      ),
    ),
    says: [_links.last, 'The source stopped responding', 'Try again'],
  ),
  'the only source is protected': (
    facts: StartupFacts(
      rows: [
        StartupRow(
          label: _links.first,
          reachability: SourceReachability.reachable,
          playState: SourcePlayState.failed,
        ),
      ],
      failed: true,
      failure: const NoSourcesPlayableFailure(
        1,
        reason: UnsupportedByEngineFailure(UnplayableReason.widevine),
      ),
    ),
    says: ['Try again', _links.first],
  ),
  'another player may have it': (
    facts: StartupFacts(
      rows: _rows(failed: true).take(2).toList(),
      failed: true,
      failure: const UnsupportedSourceFailure('no extractor'),
      players: const [
        StartupPlayer(
          id: 'mx',
          name: 'MX Player',
          lostHeaders: ['Referer', 'User-Agent'],
          goesOn: false,
        ),
      ],
    ),
    says: ['Open in MX Player', 'Try again'],
  ),
  'a torrent asks which video': (
    facts: const StartupFacts(
      files: [
        TorrentFile(index: 3, name: _videoOne, sizeBytes: 1288490189),
        TorrentFile(index: 5, name: _videoTwo, sizeBytes: 1395864371),
      ],
    ),
    says: ['Choose a file', '2 files'],
  ),
  'between two episodes': (
    facts: StartupFacts(
      rows: _rows(opening: 2),
      currentIndex: 2,
      sourceName: _links[2],
      overPicture: true,
    ),
    says: ['Trying ${_links[2]}'],
  ),
};

Future<void> _openStart(
  WidgetTester tester,
  FormFactorPreset preset,
  StartupFacts facts,
) => pumpAppScreen(
  tester,
  PlayerFormFactorScope(
    form: switch (preset.device) {
      DeviceClass.phone => PlayerFormFactor.phone,
      DeviceClass.tablet => PlayerFormFactor.tablet,
      DeviceClass.desktop => PlayerFormFactor.desktop,
      DeviceClass.tv => PlayerFormFactor.tv,
    },
    child: PlayerStartupView(
      title: _film,
      episodeLine: _episode,
      sourceName: facts.sourceName,
      detail: facts.detail,
      notice: facts.notice,
      attempt: facts.attempt,
      rows: facts.rows,
      currentIndex: facts.currentIndex,
      failed: facts.failed,
      failure: facts.failure,
      players: facts.players,
      check: facts.check,
      files: facts.files,
      overPicture: facts.overPicture,
      onPick: (_) {},
      onBack: () {},
      onRetry: () {},
      onVerify: () {},
      onFile: (_) {},
      onElsewhere: (_) async => false,
    ),
  ),
  preset: preset,
  around: (navigator) => NfArtworkScope(
    resolver: const PassThroughArtworkUrlResolver(),
    cacheManager: SilentCacheManager(),
    child: navigator,
  ),
);

// ----------------------------------------------------------------- the panel

/// A page of the panel: its tab, the rows that lead on from there, and what stands
/// on it.
typedef _Page = ({
  PanelTabStage Function() stage,
  PlayerPanelTab tab,
  List<String> rows,
  Future<void> Function(WidgetTester tester, PanelTabStage stage)? then,
  List<String> says,

  /// Whether the panel that mpv draws has anything more to show here than another
  /// page has.
  bool drawn,
});

/// Whose words may be cut in the panel. An episode's name stands whole on the
/// title page, one step behind the player, and its number comes first in its
/// row. The field's hint says again what a screen reader hears whole.
bool _panelMayCut(Widget above, String text) => switch (above) {
  EpisodeTile(:final row) => text == row.title,
  InputDecorator() => true,
  _ => false,
};

const _sources = [
  'Glass Harbor 2160p WEB-DL HDR 12.4 GB',
  'Glass Harbor 1080p BluRay Dual Audio 6.1 GB 45 seeders',
  'Glass Harbor 1080p WEB-DL 2.9 GB',
  'Glass Harbor 720p',
  'Server 2',
];

const _provider = 'Nimbus for Films and Series';

/// A site that has let the app in after a check that asked for a person.
class _LetIn extends Fake implements Clearance {
  @override
  ({Map<String, String> cookies, String agent})? forUri(Uri uri) =>
      (cookies: const {}, agent: 'an agent');
}

PanelTabStage _withSources() =>
    PanelTabStage(
        PanelData(
          sources: [
            for (final (i, name) in _sources.indexed)
              StreamResult(
                url: 'https://a.test/$i',
                source: name,
                providerName: _provider,
              ),
          ],
          currentSourceIndex: 0,
          probes: const {
            0: ProbeOutcome.healthy,
            1: ProbeOutcome.unseekable,
            2: ProbeOutcome.notVideo,
            3: ProbeOutcome.trying,
          },
          failedSources: const {4},
          qualityFilteredFallback: true,
        ),
      )
      ..overrides = [clearanceProvider.overrideWithValue(_LetIn())]
      ..engine.statsNow = const PlaybackStats(hardwareVideo: false);

/// The film's first picture is there.
Future<void> _plays(WidgetTester tester, PanelTabStage stage) async {
  await stage.engine.open(
    RemoteSource(
      uri: Uri.parse('https://a.test/film'),
      mediaType: MediaType.progressive,
    ),
    budget: BufferBudget.test,
  );
  stage.engine.becomeReady(duration: const Duration(hours: 2));
}

TrackInfo _track(
  TrackType type,
  String id,
  String label, {
  bool on = false,
  Set<TrackFlag> flags = const {},
  String? codec,
  int? channels,
  int? bitrate,
}) => TrackInfo(
  ref: TrackRef(type, id),
  label: label,
  flags: flags,
  codec: codec,
  channels: channels,
  bitrate: bitrate,
  selected: on,
);

PanelTabStage _withSound() => PanelTabStage(PanelData.empty)
  ..playback
  ..engine.setTracks([
    _track(
      TrackType.audio,
      '1',
      'English',
      on: true,
      codec: 'eac3',
      channels: 6,
      bitrate: 640000,
    ),
    _track(
      TrackType.audio,
      '2',
      'English with the director and the cast',
      flags: {TrackFlag.commentary},
      codec: 'aac',
      channels: 2,
      bitrate: 192000,
    ),
    _track(TrackType.audio, '3', 'Portuguese (Brazil)', codec: 'opus'),
  ]);

/// A place to look for subtitles, which answers with [_answer].
class _Source extends SubtitleProvider {
  _Source(this._answer);

  final Future<List<OnlineSubtitle>> Function() _answer;

  @override
  String get name => 'OpenSubtitles';

  @override
  String get idPrefix => 'one';

  @override
  Future<List<OnlineSubtitle>> search({
    required String query,
    String? imdbId,
    int? tmdbId,
    int? season,
    int? episode,
    bool? isFilm,
    String? language,
    CancelToken? cancelToken,
  }) => _answer();

  @override
  Future<String?> getDownloadUrl(OnlineSubtitle subtitle) async => null;
}

const _found = [
  'Glass.Harbor.S02E05.The.Night.the.Ferry.1080p.WEB-DL.srt',
  'Glass.Harbor.S02E05.720p.srt',
];

/// The same for the show that is on: those are of another one.
const _foundOfItsOwn = [
  'The.Long.Way.Round.the.Lighthouse.S02E04.The.Night.the.Ferry.1080p.srt',
  'The.Long.Way.Round.the.Lighthouse.S02.720p.srt',
];

/// The film's own subtitles, a file that can't be had, and a search that finds
/// [names], for the whole season alone where [ofSeason] says so.
PanelTabStage _withSubtitles({
  List<String> names = const [],
  bool ofSeason = false,
}) {
  var asked = 0;
  SubtitleSearch.debugProviders = [
    _Source(() async {
      asked++;
      return [
        // The last thing it is asked for is the season.
        if (!ofSeason || asked > 2)
          for (final (i, name) in names.indexed)
            OnlineSubtitle(
              id: '$i',
              name: name,
              language: 'en',
              source: 'OpenSubtitles',
              downloadUrl: 'https://a.test/$i',
              isHearingImpaired: i == 0,
            ),
      ];
    }),
  ];
  addTearDown(() => SubtitleSearch.debugProviders = null);
  final stage = PanelTabStage(
    const PanelData(
      subtitleTarget: SubtitleSearchTarget(
        title: 'The Long Way Round the Lighthouse',
        imdbId: 'tt0000001',
        season: 2,
        episode: 5,
      ),
    ),
    capabilities: FakePlayerEngine.everything.copyWith(
      externalSubtitles: false,
    ),
  );
  final files =
      SideCarSubtitles(
        fetch: (url, _) async => url.path.contains('gone')
            ? null
            : utf8.encode('1\n00:00:01,000 --> 00:00:02,000\nA\n'),
        askAgainAfter: const [],
      )..replaceSourceTracks([
        for (final (path, label) in [
          ('gone.srt', 'Portuguese (Brazil), from the source'),
          ('ta.srt', 'Tamil'),
        ])
          (
            url: Uri.parse('https://a.test/$path'),
            label: label,
            language: null,
            headersFor: null,
          ),
      ]);
  addTearDown(files.dispose);
  final second = SecondSubtitle(stage.playback);
  addTearDown(second.dispose);
  return stage
    ..sideCars = files
    ..secondSubtitle = second
    ..actions = EngineTrackActions(stage.playback, sideCars: files)
    // An old TV or a phone without a file manager.
    ..pickSubtitleFile = ((_, {required title}) =>
        throw Exception('no app for it'))
    ..engine.setTracks([
      _track(TrackType.text, '1', 'English', on: true, codec: 'subrip'),
      _track(
        TrackType.text,
        '2',
        'English for the hard of hearing',
        flags: {TrackFlag.hearingImpaired, TrackFlag.forced},
        codec: 'hdmv_pgs_subtitle',
      ),
      _track(TrackType.text, '3', 'Portuguese (Brazil)', codec: 'webvtt'),
    ]);
}

PanelTabStage _withEpisodes() {
  final episodes = [
    for (final season in [1, 2])
      for (final (i, name) in [
        'Pilot',
        'The Night the Ferry Did Not Come',
        'Low Tide',
        'Whiteout',
        'The Keeper',
      ].indexed)
        Episode(
          name: name,
          url: 'https://a.test/$season/$i',
          season: season,
          episode: i + 1,
          airDate: '2024-09-${20 + i}',
          runtime: 48 + i,
          dubStatus: DubStatus.subbed,
        ),
  ];
  return PanelTabStage(
      PanelData(episodes: episodes, currentEpisode: episodes[1]),
    )
    ..episodeProgress = (episode) => switch (episode.episode) {
      1 => const EpisodeProgress(watched: true),
      3 => const EpisodeProgress(fraction: .4),
      _ => EpisodeProgress.none,
    };
}

final _pages = <String, _Page>{
  'Sources': (
    stage: _withSources,
    tab: PlayerPanelTab.sources,
    rows: [],
    then: _plays,
    says: [
      'Sources',
      'Glass Harbor 2160p WEB-DL HDR',
      'Nothing matched your quality preference, so every source is listed.',
    ],
    drawn: true,
  ),
  'Quality': (
    stage: () => PanelTabStage(
      const PanelData(qualityLadder: [2160, 1440, 1080, 720, 480, 360]),
    ),
    tab: PlayerPanelTab.quality,
    rows: [],
    then: null,
    says: ['Auto', '360p'],
    drawn: true,
  ),
  'Audio': (
    stage: _withSound,
    tab: PlayerPanelTab.audio,
    rows: [],
    then: null,
    says: ['English', 'Audio delay'],
    drawn: true,
  ),
  'Audio, where there is none': (
    stage: () => PanelTabStage(PanelData.empty),
    tab: PlayerPanelTab.audio,
    rows: [],
    then: null,
    says: ['No audio tracks reported', 'Retry'],
    drawn: true,
  ),
  'Subtitles': (
    stage: _withSubtitles,
    tab: PlayerPanelTab.subtitles,
    // The file that can't be had, and then the row for one of the device.
    rows: ['file.1', 'load'],
    then: null,
    says: [
      "Couldn't load · Try again",
      'This device has no app to choose files with',
      'Subtitle delay',
      'Subtitle style',
    ],
    drawn: true,
  ),
  'the search, with what it found': (
    stage: () => _withSubtitles(names: _found),
    tab: PlayerPanelTab.subtitles,
    rows: ['search'],
    then: null,
    says: ['Search online', _found.last],
    drawn: true,
  ),
  'the search, which found the season alone': (
    stage: () => _withSubtitles(names: _foundOfItsOwn, ofSeason: true),
    tab: PlayerPanelTab.subtitles,
    rows: ['search'],
    then: null,
    says: [
      'Search online',
      'No subtitles for this episode. These are for the whole season, so check '
          'the episode number in the file name.',
    ],
    drawn: true,
  ),
  'the search, which found another title alone': (
    stage: () => _withSubtitles(names: _found, ofSeason: true),
    tab: PlayerPanelTab.subtitles,
    rows: ['search'],
    then: null,
    says: [
      'Search online',
      'No results for “The Long Way Round the Lighthouse”',
      _found.last,
    ],
    drawn: true,
  ),
  'the search, which found nothing': (
    stage: _withSubtitles,
    tab: PlayerPanelTab.subtitles,
    rows: ['search'],
    then: null,
    says: [
      'No subtitles found. Try another title or language, or check the '
          'connection.',
    ],
    drawn: true,
  ),
  'the languages of the search': (
    stage: () => _withSubtitles(names: _found),
    tab: PlayerPanelTab.subtitles,
    rows: ['search'],
    then: (tester, stage) async {
      final all = find.text('All languages');
      await tester.ensureVisible(all);
      await tester.pump();
      await tester.tap(all);
    },
    says: ['Search online', 'Tamil'],
    drawn: false,
  ),
  'the style of the subtitles': (
    stage: _withSubtitles,
    tab: PlayerPanelTab.subtitles,
    rows: ['style'],
    then: null,
    says: ['Subtitle style', 'Font', 'Bold'],
    drawn: true,
  ),
  'the second subtitle': (
    stage: _withSubtitles,
    tab: PlayerPanelTab.subtitles,
    rows: ['second'],
    then: null,
    says: ['Second subtitle', 'None', 'Portuguese (Brazil)'],
    drawn: true,
  ),
  'Episodes': (
    stage: _withEpisodes,
    tab: PlayerPanelTab.episodes,
    rows: [],
    then: null,
    says: ['Episodes', '4. Whiteout'],
    drawn: true,
  ),
  'Files': (
    stage: () => PanelTabStage(
      const PanelData(
        files: [
          TorrentFile(index: 0, name: _videoOne, sizeBytes: 1288490189),
          TorrentFile(index: 1, name: _videoTwo, sizeBytes: 1395864371),
        ],
        currentFileIndex: 1,
      ),
    ),
    tab: PlayerPanelTab.files,
    rows: [],
    then: null,
    says: ['Files'],
    drawn: true,
  ),
};

/// Never until all is still: a spinner turns.
Future<void> _wait(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Goes to the row [id] of the tab with the keys, and presses it.
Future<void> _pressRow(WidgetTester tester, String id) async {
  for (var i = 0; !(focusedStopId()?.endsWith('.$id') ?? false); i++) {
    expect(i, lessThan(20), reason: '$id is within reach');
    await press(tester, 'D');
    await tester.pump(const Duration(milliseconds: 300));
  }
  await press(tester, 'O');
  await _wait(tester);
}

/// Opens [page] in the panel as the app has it.
Future<void> _openPage(
  WidgetTester tester,
  FormFactorPreset preset,
  _Page page,
) async {
  final stage = page.stage();
  await stage.pump(tester, preset, tab: page.tab, text: 2, settle: false);
  await _wait(tester);
  for (final row in page.rows) {
    await _pressRow(tester, row);
  }
  if (page.then case final then?) {
    await then(tester, stage);
    await _wait(tester);
  }
}

// ------------------------------------------------- the panel on mpv's screen

/// The same panel as mpv draws it, on Windows and on Linux: no widgets, but a
/// scene of texts, each of which the app has measured itself. The app's own is
/// on the screen of [tester], with the same tab, and lends it what it is made
/// with.
OsdPanel _openDrawn(WidgetTester tester, PanelTabStage stage, _Page page) {
  final context = tester.element(find.byKey(PlayerKeys.panel));
  final drawn = OsdPanel(
    l10n: () => AppLocalizations.of(context)!,
    back: () => 'Back',
    onFilmKey: (_, _, _) {},
    memory: PanelMemory(),
  );
  unawaited(
    drawn.open(
      PanelParts(
        playback: stage.playback,
        actions: stage.actions,
        data: stage.data,
        episodeProgress: stage.episodeProgress,
        sideCars: stage.sideCars,
        secondSubtitle: stage.secondSubtitle,
        pickSubtitleFile: (kinds, {required title}) =>
            stage.pickSubtitleFile(kinds, title: title),
      ),
      app: panelAppOf(ProviderScope.containerOf(context, listen: false)),
      device: DeviceClass.desktop,
      tab: page.tab,
      byKey: true,
    ),
  );
  return drawn;
}

/// Goes to the row [id] of [drawn] with the keys, and presses it.
Future<void> _pressDrawn(WidgetTester tester, OsdPanel drawn, String id) async {
  void key(String name) {
    for (final phase in [OsdKeyPhase.down, OsdKeyPhase.up]) {
      drawn.on(OsdKeyEvent(OsdKey(name, phase)));
    }
  }

  for (var i = 0; drawn.focus != 'panel.row.$id'; i++) {
    expect(i, lessThan(20), reason: '$id is within reach');
    key('DOWN');
  }
  key('ENTER');
  await _wait(tester);
}

/// A text of a scene: what it says, where it stands, and what of that no frame
/// round it takes away.
typedef _Drawn = ({OsdText text, String says, Rect place, Rect seen});

List<_Drawn> _drawnIn(OsdScene scene, OsdTextMeasurer measure) {
  final all = <_Drawn>[];
  void look(List<OsdPart> parts, Offset by, Rect frame) {
    for (final part in parts) {
      switch (part) {
        case OsdGroup(:final children, :final clip, :final offset):
          look(
            children,
            by + offset,
            clip == null ? frame : frame.intersect(clip.shift(by)),
          );
        case OsdText(:final at, :final align):
          final lines = linesOf(part, measure);
          final width = widthOf(part, measure);
          final place = Rect.fromLTWH(
            at.dx -
                switch (align) {
                  OsdAlign.left => 0,
                  OsdAlign.center => width / 2,
                  OsdAlign.right => width,
                },
            at.dy,
            width,
            lines.length * (part.lineHeight ?? part.size * 1.22),
          ).shift(by);
          all.add((
            text: part,
            says: withoutMarks(
              [part.text, for (final span in part.more) span.text].join(),
            ),
            place: place,
            seen: place.intersect(frame),
          ));
        default:
      }
    }
  }

  look(scene.children, Offset.zero, Rect.largest);
  return all;
}

/// Where the panel itself is in [scene]: its surface.
Rect _sheetOf(OsdScene scene) => scene.children
    .whereType<OsdBox>()
    .firstWhere((box) => box.id == 'panel.ground')
    .rect;

/// What is wrong in [scene]: what is cut, what stands over something else, and
/// what is out of the panel, which is [sheet].
Set<String> _wrongIn(OsdScene scene, OsdTextMeasurer measure, Rect sheet) {
  // As much as two texts may touch, since a line is higher than its letters.
  const least = 3.0;
  final texts = [
    for (final drawn in _drawnIn(scene, measure))
      if (drawn.seen.width > least && drawn.seen.height > least) drawn,
  ];
  return {
    for (final (i, (:text, :says, :place, :seen)) in texts.indexed) ...{
      if (!says.endsWith('…') &&
          linesOf(
            text,
            measure,
          ).last.map((run) => run.text).join().endsWith('…'))
        'cut: $says',
      if (seen == place && !sheet.inflate(1).contains(place.bottomRight) ||
          seen == place && !sheet.inflate(1).contains(place.topLeft))
        'out of the panel: $says',
      for (final other in texts.skip(i + 1))
        if (seen.intersect(other.seen) case Rect(:final width, :final height)
            when width > least && height > least)
          'over each other: $says / ${other.says}',
    },
  };
}

/// A page with one fault of each kind, so that what the tests above don't find
/// isn't there.
const _faulty = Stack(
  children: [
    Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 120,
          child: NfButton(
            label: 'Open in another player',
            onPressed: null,
            stopId: 'cut',
          ),
        ),
        SizedBox(
          width: 60,
          child: Row(children: [SizedBox(width: 100, height: 20)]),
        ),
        SizedBox(
          height: 20,
          child: SingleChildScrollView(child: Text('Nothing plays')),
        ),
      ],
    ),
    Positioned(
      left: -30,
      top: 200,
      child: NfButton(label: 'Back', onPressed: null, stopId: 'out'),
    ),
  ],
);

/// A scene with one fault of each kind, for the same reason. The panel is the
/// left half of it.
const _faultyScene = OsdScene([
  OsdText(
    'Open in another player',
    at: Offset(10, 10),
    size: 20,
    color: Color(0xFFFFFFFF),
    width: 120,
  ),
  OsdText('Sources', at: Offset(10, 60), size: 20, color: Color(0xFFFFFFFF)),
  OsdText('Audio', at: Offset(20, 65), size: 20, color: Color(0xFFFFFFFF)),
  OsdText('Files', at: Offset(480, 200), size: 20, color: Color(0xFFFFFFFF)),
]);

void main() {
  // The letters of the test font are twice as wide as the app's.
  setUpAll(() async {
    await loadAppTestFonts();
    await OsdTextMeasurer.load();
  });

  void large(WidgetTester tester) {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  }

  testWidgets('a page that is wrong is found to be', (tester) async {
    large(tester);
    final look = _Look(tester);
    await look.at(() => pumpAppScreen(tester, _faulty));
    expect(look.wrong(says: ['Nowhere']), {
      'not there: Nowhere',
      'cut: Open in another player',
      'broken: A RenderFlex overflowed by 40 pixels on the right.',
      startsWith('too low (20 of '),
      'out of reach: out',
    });
  });

  test('a scene that is wrong is found to be', () {
    expect(
      _wrongIn(
        _faultyScene,
        OsdTextMeasurer.loaded!,
        const Rect.fromLTWH(0, 0, 500, 500),
      ),
      {
        'cut: Open in another player',
        'over each other: Sources / Audio',
        'out of the panel: Files',
      },
    );
  });

  group('the start page:', () {
    for (final MapEntry(key: name, value: (:facts, :says)) in _starts.entries) {
      testWidgets(name, (tester) async {
        large(tester);
        await _expectRight((preset) async {
          final look = _Look(tester, mayCut: _titleMayCut);
          await look.at(() => _openStart(tester, preset, facts));
          _expectTwice(tester, find.byType(PlayerStartupView));
          await tester.pumpWidget(const SizedBox());
          return look.wrong(says: says);
        });
      });
    }
  });

  testWidgets(
    'the list of sources is as high as its rows, in bold letters too',
    (tester) async {
      large(tester);
      final platform = tester.platformDispatcher;
      addTearDown(platform.clearAccessibilityFeaturesTestValue);
      final low = <String>{};
      for (final bold in [false, true]) {
        platform.accessibilityFeaturesTestValue = FakeAccessibilityFeatures(
          boldText: bold,
        );
        for (final preset in _presets) {
          for (final name in const [
            'Orbit · 1080p',
            'Lumen · 1080p WEB-DL',
            'Nimbus · 2160p WEB-DL',
            'Nimbus · 2160p WEB-DL HDR',
            'Nimbus Extra · 2160p WEB-DL HDR',
            'Nimbus Collection · 2160p WEB-DL HDR',
          ]) {
            for (final state in [
              SourcePlayState.untried,
              SourcePlayState.opening,
            ]) {
              await _openStart(
                tester,
                preset,
                StartupFacts(
                  rows: [
                    StartupRow(
                      label: name,
                      reachability: SourceReachability.reachable,
                      playState: state,
                    ),
                  ],
                ),
              );
              final list = tester.state<ScrollableState>(
                find.descendant(
                  of: find.byType(StartupRows),
                  matching: find.byType(Scrollable),
                ),
              );
              if (list.position.maxScrollExtent > 0) {
                low.add('$name, ${state.name}, ${preset.name}, bold: $bold');
              }
            }
          }
        }
      }
      expect(low, isEmpty);
    },
  );

  group('the panel:', () {
    for (final MapEntry(key: name, value: page) in _pages.entries) {
      testWidgets(name, (tester) async {
        await _expectRight((preset) async {
          final look = _Look(tester, mayCut: _panelMayCut);
          await look.at(() => _openPage(tester, preset, page));
          _expectTwice(tester, find.byKey(PlayerKeys.panel));
          await tester.pumpWidget(const SizedBox());
          await tester.pump(const Duration(seconds: 1));
          return look.wrong(says: page.says);
        });
      });
    }
  });

  group("the panel on mpv's screen:", () {
    for (final MapEntry(key: name, value: page) in _pages.entries) {
      if (!page.drawn) continue;
      testWidgets(name, (tester) async {
        const preset = FormFactorPreset.desktop;
        final stage = page.stage();
        await stage.pump(tester, preset, tab: page.tab, text: 2, settle: false);
        await _wait(tester);
        final drawn = _openDrawn(tester, stage, page);
        addTearDown(drawn.dispose);
        for (final row in page.rows) {
          await _pressDrawn(tester, drawn, row);
        }
        await page.then?.call(tester, stage);
        await _wait(tester);

        final context = tester.element(find.byKey(PlayerKeys.panel));
        final scaler = MediaQuery.textScalerOf(context);
        expect(scaler.scale(10), 20);
        final measure = OsdTextMeasurer.loaded!;
        final look = OsdLook(
          PlayerMetrics(
            device: DeviceClass.desktop,
            window: preset.logicalSize,
            textScaler: scaler,
          ),
          scale: 1,
          measure: measure,
          direction: TextDirection.ltr,
        );
        final sheet = _sheetOf(drawn.scene(look)!);
        final wrong = <String>{};
        final said = <String>{};
        // Down to its end, where a step of the wheel changes nothing more.
        for (var stop = 0, last = ''; stop < 60; stop++) {
          final scene = drawn.scene(look)!;
          wrong.addAll(_wrongIn(scene, measure, sheet));
          final texts = _drawnIn(scene, measure);
          said.addAll([for (final text in texts) text.says]);
          final now = '${[for (final text in texts) text.place]}';
          if (now == last) break;
          last = now;
          final at = Offset(sheet.center.dx, sheet.bottom - 100);
          drawn.on(OsdWheel(null, at, null, 'WHEEL_DOWN'));
          await _wait(tester);
        }
        // Some words stand in capitals in one of the two alone.
        final heard = said.join('\n').toLowerCase();
        expect({
          for (final text in page.says)
            if (!heard.contains(text.toLowerCase())) 'not there: $text',
          ...wrong,
        }, isEmpty);
      });
    }
  });
}
