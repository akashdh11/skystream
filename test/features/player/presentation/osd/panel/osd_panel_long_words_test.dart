// The options panel on mpv's screen with titles of about 120 characters, in
// English and in Arabic, in small and in wide windows: every row stays in the
// panel, nothing lies on anything else, and each text reads as in the app's own
// panel.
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
import 'package:skystream/features/player/application/player_track_actions.dart';
import 'package:skystream/features/player/application/second_subtitle.dart';
import 'package:skystream/features/player/application/subtitle_search_provider.dart';
import 'package:skystream/features/player/domain/entity/subtitle_model.dart';
import 'package:skystream/features/player/domain/side_car_subtitles.dart';
import 'package:skystream/features/player/domain/subtitle_search_target.dart';
import 'package:skystream/features/player/domain/torrent_files.dart';
import 'package:skystream/features/player/presentation/osd/osd_look.dart';
import 'package:skystream/features/player/presentation/osd/panel/osd_panel.dart';
import 'package:skystream/features/player/presentation/osd/panel/panel_pane.dart';
import 'package:skystream/features/player/presentation/screen/panel/panel_rows.dart';
import 'package:skystream/features/player/presentation/screen/panel/player_panel.dart';
import 'package:skystream/features/player/presentation/view_models/player_metrics.dart'
    show PlayerMetrics;
import 'package:skystream/features/player/presentation/view_models/player_panel_metrics.dart'
    show PanelMetrics;
import 'package:skystream/features/player/presentation/view_models/player_panel_model.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../../../../support/app_golden.dart' show loadAppTestFonts;
import '../../../support/osd_panel_app.dart';
import '../../panel_tab_stage.dart' show PanelTabStage;
import '../../player_panel_stage.dart' show PanelStage, linksOf, links, panel;
import '../osd_long_words.dart';

/// The panel of the app that is on the screen, and mpv's as it opens with the
/// same.
OsdPanel _openAlike(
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

void _key(OsdPanel drawn, String name) {
  for (final phase in [OsdKeyPhase.down, OsdKeyPhase.up]) {
    drawn.on(OsdKeyEvent(OsdKey(name, phase)));
  }
}

Future<void> _wait(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

/// Goes in both to the row [id] of the tab, and opens it.
Future<void> _goTo(WidgetTester tester, OsdPanel drawn, String id) async {
  for (var i = 0; drawn.focus != 'panel.row.$id'; i++) {
    expect(i, lessThan(12), reason: 'the row is within reach');
    _key(drawn, 'DOWN');
  }
  _key(drawn, 'ENTER');
  for (var i = 0; !(focusedStopId()?.endsWith('.$id') ?? false); i++) {
    expect(i, lessThan(12), reason: "the app's row is within reach");
    await press(tester, 'D');
    await tester.pump(const Duration(milliseconds: 300));
  }
  await press(tester, 'O');
}

/// A place to look for subtitles, which finds what are called [names].
class _Finds extends SubtitleProvider {
  _Finds(this.names);

  final List<String> names;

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
  }) async => [
    for (final (index, name) in names.indexed)
      OnlineSubtitle(
        id: '$index',
        name: name,
        language: 'en',
        source: 'One',
        downloadUrl: 'https://a.test/$index',
      ),
  ];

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

PanelTabStage _withSubtitles(String title) {
  final stage = PanelTabStage(
    PanelData(
      subtitleTarget: SubtitleSearchTarget(
        title: title,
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
        fetch: (_, _) async =>
            utf8.encode('1\n00:00:01,000 --> 00:00:02,000\nA\n'),
      )..replaceSourceTracks([
        (
          url: Uri.parse('https://a.test/ta.srt'),
          label: title,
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
    TrackInfo(ref: const TrackRef(TrackType.text, '1'), label: title),
    const TrackInfo(ref: TrackRef(TrackType.text, '2'), label: 'Hindi'),
  ]);
  return stage;
}

/// The tabs and pages with a title in them, or what stands for one.
final _tabs =
    <String, (PlayerPanelTab, String?, PanelTabStage Function(String))>{
      'links': (
        PlayerPanelTab.sources,
        null,
        (title) => PanelTabStage(
          linksOf(
            ['$title 1080p WEB 6.4 GB', title, '2160p $title', ...links(3)],
            playing: 1,
            heights: [2160, 1080],
            height: 1080,
          ),
        ),
      ),
      'episodes': (
        PlayerPanelTab.episodes,
        null,
        (title) {
          final all = [
            for (var i = 1; i < 6; i++)
              Episode(
                name: title,
                url: 'https://a.test/$i',
                season: 1,
                episode: i,
                airDate: '2024-03-0$i',
                runtime: 48,
                dubStatus: DubStatus.subbed,
              ),
          ];
          return PanelTabStage(
            PanelData(episodes: all, currentEpisode: all[1]),
          );
        },
      ),
      'files': (
        PlayerPanelTab.files,
        null,
        (title) => PanelTabStage(
          PanelData(
            files: [
              for (var i = 0; i < 3; i++)
                TorrentFile(
                  index: i,
                  name: '$title E0$i.mkv',
                  sizeBytes: 1 << 30,
                ),
            ],
            currentFileIndex: 1,
          ),
        ),
      ),
      'sound': (
        PlayerPanelTab.audio,
        null,
        (title) => PanelTabStage(linksOf(links(3)))
          ..engine.setTracks([
            TrackInfo(
              ref: const TrackRef(TrackType.audio, '1'),
              label: title,
              codec: 'eac3',
              channels: 6,
            ),
            const TrackInfo(
              ref: TrackRef(TrackType.audio, '2'),
              label: 'Hindi',
            ),
          ]),
      ),
      'subtitles': (PlayerPanelTab.subtitles, null, _withSubtitles),
      'the search': (
        PlayerPanelTab.subtitles,
        'search',
        (title) {
          SubtitleSearch.debugProviders = [
            _Finds(['$title S02E05 1080p', title]),
          ];
          addTearDown(() => SubtitleSearch.debugProviders = null);
          return _withSubtitles(title);
        },
      ),
      'style': (PlayerPanelTab.subtitles, 'style', _withSubtitles),
    };

/// One of everything the panel can say, all of it called [title].
PanelContent<String> _mixed(String title) => PanelContent<String>([
  PanelSection(
    caption: title,
    notes: [PanelNote(title)],
    rows: [
      PanelOption(
        id: 'en',
        does: 'en',
        title: title,
        line: title,
        failed: true,
        chosen: false,
        tags: const [
          PanelTag('1080p', tone: PanelTagTone.strong),
          // Held together, as the list of files has it.
          PanelTag('\u20666.4 GB\u2069'),
          PanelTag('Now', tone: PanelTagTone.now),
          PanelTag("Won't play", tone: PanelTagTone.bad),
        ],
      ),
      PanelStepper(
        id: 'delay',
        does: 'delay',
        title: title,
        line: title,
        value: '+150 ms',
        less: '+100 ms',
        more: '+200 ms',
        widest: const ['−10000 ms'],
        canReset: true,
      ),
      PanelOption(
        id: 'on',
        does: 'on',
        title: title,
        line: title,
        toggled: true,
      ),
      PanelOption(id: 'style', does: 'style', title: title, opens: true),
    ],
  ),
  PanelSection(
    caption: title,
    blank: PanelBlank.empty(title, icon: NfIcons.info),
  ),
]);

PanelContent<String> _none(String title) => PanelContent<String>([
  PanelSection(blank: PanelBlank.empty(title, icon: NfIcons.info)),
]);

void main() {
  setUpAll(() async {
    await loadAppTestFonts();
    await loadArabicForPictures();
    await OsdTextMeasurer.load();
  });

  const windows = [
    (Size(1440, 810), DeviceClass.desktop, 1.0),
    (small, DeviceClass.desktop, 1.0),
    (Size(420, 640), DeviceClass.desktop, 1.0),
    (wide, DeviceClass.desktop, 1.0),
    (small, DeviceClass.desktop, 2.0),
    (Size(960, 540), DeviceClass.tv, 1.0),
  ];

  /// Makes the app's window [size] dp large.
  Future<void> pull(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size * tester.view.devicePixelRatio;
    await _wait(tester);
  }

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

  Rect sheetOf(OsdLook look) {
    final metrics = PanelMetrics(
      device: look.metrics.device,
      window: look.metrics.window,
      rtl: look.mirrored,
    );
    final Size(:width, :height) = look.metrics.window;
    return metrics.fromBelow
        ? Rect.fromLTWH(0, height - metrics.size.height, width, height)
        : Rect.fromLTWH(
            look.mirrored ? 0 : width - metrics.size.width,
            0,
            metrics.size.width,
            height,
          );
  }

  /// What is wrong with [drawn], and in what it reads otherwise than the app's.
  /// Both are gone through from the top to the end, a row at a time.
  Future<List<String>> compared(
    WidgetTester tester,
    OsdPanel drawn,
    DeviceClass device, {
    required String picture,
  }) async {
    final look = lookOf(tester, device);
    final scenes = [drawn.scene(look)!];
    if (look.mirrored) {
      await savePair(
        tester,
        picture,
        scenes,
        look,
        of: sheetOf(look).intersect(Offset.zero & look.metrics.window),
      );
    }
    return [
      ...faultsOf(scenes, look, scrolls: true),
      ...missesOf(scenes.first, look),
      ...readsOtherwise(panel, scenes, look),
    ];
  }

  for (final (window, device, text) in windows) {
    for (final language in const ['en', 'ar']) {
      final where = '${window.width.toInt()}, ${device.name}, $language, $text';
      for (final MapEntry(key: name, value: (tab, page, stage))
          in _tabs.entries) {
        testWidgets('$name ($where)', (tester) async {
          final faults = <String>[];
          for (final words in const [
            Words.usual,
            Words.latin,
            Words.arabic,
            Words.latinFirst,
            Words.oneWord,
          ]) {
            final there = stage(words.title);
            await there.pump(
              tester,
              FormFactorPreset.desktop,
              looksLikeTv: device == DeviceClass.tv,
              tab: tab,
              locale: Locale(language),
              text: text,
              settle: false,
            );
            await pull(tester, window);
            final drawn = _openAlike(
              tester,
              PanelParts(
                playback: there.playback,
                actions: there.actions,
                data: there.data,
                sideCars: there.sideCars,
                secondSubtitle: there.secondSubtitle,
              ),
              device: device,
              tab: tab,
            );
            drawn.scene(lookOf(tester, device));
            if (page != null) {
              await _goTo(tester, drawn, page);
              await _wait(tester);
            }
            await tester.pump();
            for (final fault in await compared(
              tester,
              drawn,
              device,
              picture: 'panel $name ${words.name} $where',
            )) {
              faults.add('${words.name}: $fault');
            }
            await tester.pumpWidget(const SizedBox());
            await tester.pump(const Duration(seconds: 1));
          }
          expect(faults.join('\n'), isEmpty);
        });
      }

      testWidgets('one of everything ($where)', (tester) async {
        final faults = <String>[];
        for (final words in Words.values) {
          for (final (name, content) in [
            ('mixed', _mixed(words.title)),
            ('none', _none(words.title)),
          ]) {
            final stage = PanelStage(data: linksOf(links(3)))
              ..instead = {
                PlayerPanelTab.sources: (context, panel, data) =>
                    PanelRows<String>(
                      panel: panel,
                      id: name,
                      content: content,
                      onPress: (_) {},
                      onStep: (_, _, {required held}) {},
                    ),
              };
            await stage.pump(
              tester,
              FormFactorPreset.desktop,
              looksLikeTv: device == DeviceClass.tv,
              locale: Locale(language),
              text: text,
            );
            await tabTo(tester, PanelStage.opener);
            await press(tester, 'O');
            await pull(tester, window);
            final drawn = _openAlike(
              tester,
              PanelParts(
                playback: stage.playback,
                actions: EngineTrackActions(stage.playback),
                data: stage.data,
              ),
              device: device,
              tab: PlayerPanelTab.sources,
              panes: {
                PlayerPanelTab.sources: (desk) => _SamePane(desk, content),
              },
            );
            for (final fault in await compared(
              tester,
              drawn,
              device,
              picture: 'panel $name ${words.name} $where',
            )) {
              faults.add('${words.name} $name: $fault');
            }
            await tester.pumpWidget(const SizedBox());
            await tester.pump(const Duration(seconds: 1));
          }
        }
        expect(faults.join('\n'), isEmpty);
      });
    }
  }

  // Nothing here has a widget beside it: the panel is as wide as the window, and
  // the window as small as any that shows it.
  testWidgets('it stays in the smallest window, and is mirrored in Arabic', (
    tester,
  ) async {
    final faults = <String>[];
    final stage = PanelStage(data: linksOf(links(3)));
    await stage.pump(
      tester,
      FormFactorPreset.desktop,
      locale: const Locale('ar'),
    );
    await tabTo(tester, PanelStage.opener);
    await press(tester, 'O');
    await _wait(tester);
    for (final (window, device) in const [
      (least, DeviceClass.desktop),
      (small, DeviceClass.desktop),
      (wide, DeviceClass.desktop),
      (wide, DeviceClass.tv),
    ]) {
      for (final words in Words.values) {
        final scenes = <OsdScene>[];
        for (final direction in TextDirection.values.reversed) {
          final drawn = _openAlike(
            tester,
            PanelParts(
              playback: stage.playback,
              actions: EngineTrackActions(stage.playback),
              data: stage.data,
            ),
            device: device,
            tab: PlayerPanelTab.sources,
            panes: {
              PlayerPanelTab.sources: (desk) =>
                  _SamePane(desk, _mixed(words.title)),
            },
          );
          final look = lookFor(window, device: device, direction: direction);
          // The second time all of them have been measured.
          drawn.scene(look);
          final scene = drawn.scene(look)!;
          scenes.add(scene);
          faults.addAll([
            for (final fault in [
              ...faultsOf([scene], look, scrolls: true),
              ...missesOf(scene, look),
            ])
              '${window.width.toInt()} ${device.name} ${direction.name} '
                  '${words.name}: $fault',
          ]);
          drawn.close();
        }
        final look = lookFor(window, device: device);
        faults.addAll([
          for (final fault in unmirrored([scenes.first], [scenes.last], look))
            '${window.width.toInt()} ${device.name} ${words.name}: $fault',
        ]);
      }
    }
    expect(faults.join('\n'), isEmpty);
  });
}
