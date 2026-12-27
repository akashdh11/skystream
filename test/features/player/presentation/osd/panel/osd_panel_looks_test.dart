// The options panel on mpv's screen stands beside the app's own: the same tabs
// with the same rows, each drawn both ways from the same models.
import 'dart:async';
import 'dart:convert' show utf8;

import 'package:dio/dio.dart' show CancelToken;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show DeviceClass, NfIcons;
import 'package:sky_core/sky_core.dart';
import 'package:sky_player_mpv/osd.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, focusedStopId, press, tabTo;
import 'package:skystream/common/accounts/service_check.dart';
import 'package:skystream/features/player/application/player_track_actions.dart';
import 'package:skystream/features/player/application/second_subtitle.dart';
import 'package:skystream/features/player/application/subtitle_search_provider.dart';
import 'package:skystream/features/player/domain/entity/subtitle_model.dart';
import 'package:skystream/features/player/domain/side_car_subtitles.dart';
import 'package:skystream/features/player/domain/subtitle_search_target.dart';
import 'package:skystream/features/player/domain/subtitle_source_fault.dart';
import 'package:skystream/features/player/domain/torrent_files.dart';
import 'package:skystream/features/player/presentation/osd/osd_look.dart';
import 'package:skystream/features/player/presentation/osd/panel/osd_panel.dart';
import 'package:skystream/features/player/presentation/osd/panel/panel_pane.dart';
import 'package:skystream/features/player/presentation/screen/panel/panel_rows.dart';
import 'package:skystream/features/player/presentation/screen/panel/player_panel.dart';
import 'package:skystream/features/player/presentation/view_models/player_episodes.dart'
    show PickEpisode;
import 'package:skystream/features/player/presentation/view_models/player_metrics.dart'
    show PlayerMetrics;
import 'package:skystream/features/player/presentation/view_models/player_panel_model.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../../../../support/app_golden.dart' show loadAppTestFonts;
import '../../../support/osd_panel_app.dart';
import '../../../support/osd_scene_painter.dart';
import '../../panel_tab_stage.dart' show PanelTabStage;
import '../../player_panel_stage.dart' show PanelStage, linksOf, links, panel;
import 'osd_panel_picture.dart';

const _locales = [Locale('en'), Locale('ar'), Locale('hi')];

/// The app's panel is on the screen of [tester]: this is mpv's, as it opens with
/// the same.
OsdPanel openAlike(
  WidgetTester tester,
  PanelParts parts, {
  required DeviceClass device,
  required PlayerPanelTab tab,
  Map<PlayerPanelTab, PanelPaneMaker> panes = osdPanelPanes,
}) {
  final context = tester.element(panel);
  final drawn = OsdPanel(
    l10n: () => AppLocalizations.of(context)!,
    back: () => 'Back',
    onFilmKey: (_, _, _) {},
    memory: PanelMemory(),
    panes: panes,
  );
  addTearDown(drawn.dispose);
  unawaited(
    drawn.open(
      parts,
      app: panelAppOf(ProviderScope.containerOf(context, listen: false)),
      device: device,
      tab: tab,
      byKey: true,
    ),
  );
  return drawn;
}

PanelParts partsOfTab(PanelTabStage stage) => PanelParts(
  playback: stage.playback,
  actions: stage.actions,
  data: stage.data,
  episodeProgress: stage.episodeProgress,
  sideCars: stage.sideCars,
  secondSubtitle: stage.secondSubtitle,
);

OsdLook lookOf(WidgetTester tester, DeviceClass device) {
  final context = tester.element(panel);
  return OsdLook(
    PlayerMetrics(
      device: device,
      window: MediaQuery.sizeOf(context),
      textScaler: MediaQuery.textScalerOf(context),
    ),
    scale: 1,
    measure: OsdTextMeasurer.loaded!,
    direction: Directionality.of(context),
  );
}

/// The end side of the screen, where the panel is.
Rect _sideOf(OsdLook look) {
  final Size(:width, :height) = look.metrics.window;
  return Rect.fromLTWH(look.mirrored ? 0 : width - 520, 0, 520, height);
}

Future<void> _wait(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

/// Goes in both to the row [id] of the tab, and opens it.
Future<void> _goTo(WidgetTester tester, OsdPanel drawn, String id) async {
  void key(String name) {
    for (final phase in [OsdKeyPhase.down, OsdKeyPhase.up]) {
      drawn.on(OsdKeyEvent(OsdKey(name, phase)));
    }
  }

  for (var i = 0; drawn.focus != 'panel.row.$id'; i++) {
    expect(i, lessThan(12), reason: 'the row is within reach');
    key('DOWN');
  }
  key('ENTER');
  for (var i = 0; !(focusedStopId()?.endsWith('.$id') ?? false); i++) {
    expect(i, lessThan(12), reason: "the app's row is within reach");
    await press(tester, 'D');
    await tester.pump(const Duration(milliseconds: 300));
  }
  await press(tester, 'O');
}

void main() {
  setUpAll(() async {
    await loadAppTestFonts();
    await OsdTextMeasurer.load();
  });

  /// Shows both, on each kind of device and in three languages, and holds one
  /// against the other.
  void alike(
    String name,
    PanelTabStage Function() stage, {
    required PlayerPanelTab tab,
    Map<PlayerPanelTab, PanelPaneMaker> panes = osdPanelPanes,
    double text = 1,
    List<Locale> locales = _locales,
    // Only the tabs and the chips: the rows under them are of another height.
    bool aboveRows = false,
    // The width of a word differs by half a point, and a strip has many.
    double by = 2.5,
    List<DeviceClass> devices = const [DeviceClass.desktop, DeviceClass.tv],
    String? page,
  }) {
    for (final device in devices) {
      for (final locale in locales) {
        testWidgets('$name: ${device.name}, ${locale.languageCode}', (
          tester,
        ) async {
          final there = stage();
          await there.pump(
            tester,
            FormFactorPreset.desktop,
            // "Full screen mode": a TV's look, but with a × and a page's Back for
            // the mouse.
            looksLikeTv: device == DeviceClass.tv,
            tab: tab,
            locale: locale,
            text: text,
            settle: false,
          );
          await _wait(tester);
          final drawn = openAlike(
            tester,
            partsOfTab(there),
            device: device,
            tab: tab,
            panes: panes,
          );
          if (page != null) {
            await _goTo(tester, drawn, page);
            await _wait(tester);
          }
          await tester.pump();
          final look = lookOf(tester, device);
          final scenes = [drawn.scene(look)!, ?drawn.waits.scene(look)];
          await savePictures(
            tester,
            '$name ${device.name} ${locale.languageCode}',
            scenes,
            of: _sideOf(look),
          );
          expectDrawnAs(
            tester,
            panel,
            scenes,
            look.measure,
            by: by,
            downTo: aboveRows
                ? tester.getTopLeft(find.byType(PanelRows<PickEpisode>)).dy
                : double.infinity,
          );
        });
      }
    }
  }

  alike(
    'links',
    () => PanelTabStage(
      linksOf(
        [
          'Film 1080p WEB-DL 6.4 GB',
          'Film 2160p HDR 24 GB',
          'A film whose name is so long that it goes on in a second line, and '
              'then on, 720p 1.2 GB',
          ...links(12),
        ],
        playing: 1,
        heights: [2160, 1080, 720],
        height: 1080,
      ),
    ),
    tab: PlayerPanelTab.sources,
  );

  alike(
    'a badge in Turkish capitals',
    () => PanelTabStage(linksOf(links(3), playing: 1)),
    tab: PlayerPanelTab.sources,
    devices: const [DeviceClass.desktop],
    locales: const [Locale('tr')],
  );

  alike(
    'heights',
    () => PanelTabStage(
      linksOf(links(3), heights: [2160, 1080, 720], height: 1080),
    ),
    tab: PlayerPanelTab.quality,
  );

  alike(
    'sound',
    () => PanelTabStage(linksOf(links(3)))
      ..engine.setTracks([
        _track(TrackType.audio, '1', 'English', codec: 'eac3', channels: 6),
        _track(TrackType.audio, '2', 'Hindi', on: true),
        _track(TrackType.audio, '3', 'Tamil'),
      ]),
    tab: PlayerPanelTab.audio,
  );

  alike('subtitles', _withSubtitles, tab: PlayerPanelTab.subtitles);

  alike(
    'style',
    _withSubtitles,
    tab: PlayerPanelTab.subtitles,
    page: 'style',
    // mpv has the font's own digits, each in the room of the widest, so a button
    // stands further from a value of three.
    by: 3,
  );

  group('the search', () {
    void search(String name, _Source source, {String title = 'The Show'}) =>
        alike(
          name,
          () {
            SubtitleSearch.debugProviders = [source];
            addTearDown(() => SubtitleSearch.debugProviders = null);
            return _withSubtitles(
              PanelData(
                subtitleTarget: SubtitleSearchTarget(
                  title: title,
                  imdbId: title.isEmpty ? null : 'tt0903747',
                  season: 2,
                  episode: 5,
                ),
              ),
            );
          },
          tab: PlayerPanelTab.subtitles,
          page: 'search',
          // On a TV a chip grows in the app's own window as it takes the focus.
          by: 3,
        );

    search(
      'with what it found',
      _Source(
        () async => [
          for (final (id, name) in [
            ('1', 'The.Show.S02E05.1080p.WEB'),
            ('2', 'The.Show.S02E05.720p'),
            ('3', 'The.Show.S02E05.A.name.so.long.that.it.goes.on.in.a.second'),
          ])
            OnlineSubtitle(
              id: id,
              name: '$name.srt',
              language: 'en',
              source: 'One',
              downloadUrl: 'https://a.test/$id',
            ),
        ],
      ),
    );
    search('that found nothing', _Source(() async => []));
    search(
      'that was refused',
      _Source(
        () async => throw const SubtitleSourceFault(
          'One',
          ServiceRefused(ServiceRefusal.key),
        ),
      ),
    );
    search('without a title', _Source(() async => []), title: '');
    search('that goes on', _Source(() => Completer<Never>().future));
  });

  group('one of everything:', () {
    for (final device in [DeviceClass.desktop, DeviceClass.tv]) {
      for (final (locale, text, content) in [
        (const Locale('en'), 1.0, _mixed),
        (const Locale('ar'), 1.0, _mixed),
        (const Locale('en'), 1.6, _mixed),
        (const Locale('en'), 1.0, _none),
        (const Locale('en'), 1.0, _reads),
      ]) {
        final name =
            '${device.name} ${locale.languageCode} $text '
            '${content.rows.isEmpty ? content.sections.first.blank?.text ?? 'reads' : ''}';
        testWidgets(name, (tester) async {
          final stage = PanelStage(data: linksOf(links(3)))
            ..instead = {
              PlayerPanelTab.sources: (context, panel, data) =>
                  PanelRows<String>(
                    panel: panel,
                    id: 'mixed',
                    content: content,
                    onPress: (_) {},
                    onStep: (_, _, {required held}) {},
                  ),
            };
          await stage.pump(
            tester,
            FormFactorPreset.desktop,
            looksLikeTv: device == DeviceClass.tv,
            locale: locale,
            text: text,
          );
          await tabTo(tester, PanelStage.opener);
          await press(tester, 'O');
          await _wait(tester);
          final drawn = openAlike(
            tester,
            PanelParts(
              playback: stage.playback,
              actions: EngineTrackActions(stage.playback),
              data: stage.data,
            ),
            device: device,
            tab: PlayerPanelTab.sources,
            panes: {PlayerPanelTab.sources: (desk) => _SamePane(desk, content)},
          );
          final look = lookOf(tester, device);
          final scenes = [drawn.scene(look)!, ?drawn.waits.scene(look)];
          await savePictures(tester, 'mixed $name', scenes, of: _sideOf(look));
          expectDrawnAs(
            tester,
            panel,
            scenes,
            look.measure,
            // What is measured in letters differs by more in large ones.
            by: 2.5 * text,
          );
        });
      }
    }
  });

  alike(
    'episodes',
    () {
      final all = _season(1, 30);
      return PanelTabStage(
          PanelData(
            episodes: [...all, ..._season(2, 8)],
            currentEpisode: all[14],
          ),
        )
        ..episodeProgress = (episode) => switch (episode.episode) {
          < 15 => const EpisodeProgress(watched: true),
          15 => const EpisodeProgress(fraction: 0.4),
          _ => EpisodeProgress.none,
        };
      // The app's rows have a still and are as high as that, which mpv's screen can't
      // show: what stands in its rows is in `osd_panel_test.dart`.
    },
    tab: PlayerPanelTab.episodes,
    aboveRows: true,
  );

  alike(
    'files',
    () => PanelTabStage(
      const PanelData(
        files: [
          TorrentFile(
            index: 0,
            name: 'Hollow.Peak.S01E01.mkv',
            sizeBytes: 1 << 31,
          ),
          TorrentFile(
            index: 1,
            name: 'Hollow.Peak.S01E02.mkv',
            sizeBytes: 1 << 30,
          ),
        ],
        currentFileIndex: 1,
      ),
    ),
    tab: PlayerPanelTab.files,
  );
}

/// A place to look for subtitles, which answers with [_answer].
class _Source extends SubtitleProvider {
  _Source(this._answer);

  final Future<List<OnlineSubtitle>> Function() _answer;

  @override
  String get name => 'One';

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

/// Lists what it is given.
final class _SamePane extends ContentPane<String> {
  _SamePane(super.desk, this._same);

  final PanelContent<String> _same;

  @override
  PanelContent<String> content() => _same;

  @override
  void ask(String does) {}
}

const _none = PanelContent<String>([
  PanelSection(blank: PanelBlank.empty('No subtitles', icon: NfIcons.info)),
]);

const _reads = PanelContent<String>([
  PanelSection(blank: PanelBlank.reading()),
]);

/// One of everything, as in the panel's pictures.
const _mixed = PanelContent<String>([
  PanelSection(
    caption: 'Tracks',
    notes: [PanelNote('This source has no Hindi track. The first one is on.')],
    rows: [
      PanelOption(
        id: 'en',
        does: 'en',
        title: 'English',
        line: 'Dolby Digital Plus · 5.1 · 640 kbps',
        chosen: true,
      ),
      PanelOption(
        id: 'ta',
        does: 'ta',
        title: 'Tamil',
        line: 'AAC · Stereo',
        chosen: false,
        busy: true,
      ),
      PanelOption(
        id: 'te',
        does: 'te',
        title: 'Telugu, with a name so long that it goes on in a second line',
        line: "It couldn't be loaded",
        failed: true,
        chosen: false,
        tags: [
          PanelTag('1080p', tone: PanelTagTone.strong),
          PanelTag('6.4 GB'),
          PanelTag('Now', tone: PanelTagTone.now),
          PanelTag("Won't play", tone: PanelTagTone.bad),
        ],
      ),
    ],
  ),
  PanelSection(
    caption: 'Timing',
    rows: [
      PanelStepper(
        id: 'delay',
        does: 'delay',
        title: 'Audio delay',
        value: '+150 ms',
        less: '+100 ms',
        more: '+200 ms',
        widest: ['−10000 ms'],
        canReset: true,
      ),
      PanelOption(
        id: 'style',
        does: 'style',
        title: 'Subtitle style',
        opens: true,
      ),
    ],
  ),
]);

TrackInfo _track(
  TrackType type,
  String id,
  String label, {
  bool on = false,
  String? codec,
  int? channels,
}) => TrackInfo(
  ref: TrackRef(type, id),
  label: label,
  codec: codec,
  channels: channels,
  selected: on,
);

PanelTabStage _withSubtitles([PanelData data = PanelData.empty]) {
  final stage = PanelTabStage(
    data,
    capabilities: FakePlayerEngine.everything.copyWith(
      externalSubtitles: false,
    ),
  );
  final files =
      SideCarSubtitles(
        fetch: (_, _) async =>
            utf8.encode('1\n00:00:01,000 --> 00:00:02,000\nA\n'),
      )..replaceSourceTracks([
        (
          url: Uri.parse('https://a.test/ta.srt'),
          label: 'Tamil file',
          language: null,
          headersFor: null,
        ),
      ]);
  addTearDown(files.dispose);
  final second = SecondSubtitle(stage.playback);
  addTearDown(second.dispose);
  stage
    ..sideCars = files
    ..secondSubtitle = second
    ..actions = EngineTrackActions(stage.playback, sideCars: files);
  stage.engine.setTracks([
    _track(TrackType.text, '1', 'English', on: true),
    _track(TrackType.text, '2', 'Hindi'),
    _track(TrackType.text, '3', 'Tamil'),
  ]);
  return stage;
}

const _names = ['Thin Air', 'Whiteout', 'The Hollow', 'Cairn', 'Lanterns'];

List<Episode> _season(int season, int count) => [
  for (var i = 1; i <= count; i++)
    Episode(
      name: _names[(i - 1) % _names.length],
      url: 'https://a.test/$season/$i',
      season: season,
      episode: i,
      airDate: '2024-03-${(i % 28 + 1).toString().padLeft(2, '0')}',
      runtime: 48 + i % 5,
      dubStatus: DubStatus.subbed,
    ),
];
