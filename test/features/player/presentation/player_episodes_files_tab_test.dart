// The Episodes and the Files tab of the options panel: what is built and
// asked for, the focus among seasons and rows, and what a press does.
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show
        ArtworkKind,
        NfArtwork,
        NfArtworkScope,
        NfIcons,
        NfProgressBar,
        PassThroughArtworkUrlResolver;
import 'package:sky_core/sky_core.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, skipGoldens, stopNode;
import 'package:skystream/common/widgets/quiet_row.dart' show nameInParts;
import 'package:skystream/features/player/domain/torrent_files.dart';
import 'package:skystream/features/player/presentation/screen/panel/episode_tile.dart';
import 'package:skystream/features/player/presentation/screen/panel/panel_row_tile.dart'
    show PanelOptionTile;

import '../../../support/app_golden.dart' show loadAppTestFonts;
import '../../../support/silent_cache_manager.dart';
import 'panel_tab_stage.dart';

const _tv = FormFactorPreset.tv;
const _phone = FormFactorPreset.phoneLandscape;
const _desktop = FormFactorPreset.desktop;

const _names = ['Thin Air', 'Whiteout', 'The Hollow', 'Cairn', 'Lanterns'];

/// [count] episodes of [season], each with a name, a day and a length.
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

/// The panel over [data], and what it asked of the episodes.
class _Stage extends PanelTabStage {
  _Stage(super.data) {
    episodeProgress = (episode) {
      asked.add(episode.episode);
      return known[episode.episode] ?? EpisodeProgress.none;
    };
  }

  /// The episodes whose progress was asked for, and what is known of some.
  final List<int> asked = [];
  Map<int, EpisodeProgress> known = const {};
}

String _row(String id) => 'player.panel.episodes.$id';
String _chip(int season) => 'player.panel.seasons.$season';
final Finder _tiles = find.byType(EpisodeTile);

/// An app whose pictures never come.
Widget _withPictures(Widget app) => NfArtworkScope(
  resolver: const PassThroughArtworkUrlResolver(),
  cacheManager: SilentCacheManager(),
  child: app,
);

/// How many episodes have been drawn as playing.
Iterable<String> _playing(WidgetTester tester) => tester
    .widgetList<EpisodeTile>(_tiles)
    .where((tile) => tile.row.playing)
    .map((tile) => tile.row.id);

void main() {
  group('Episodes:', () {
    testWidgets('of 500, those in view are built, the playing one on the '
        'first frame', (tester) async {
      final all = _season(1, 500);
      final stage = _Stage(PanelData(episodes: all, currentEpisode: all[249]));
      await stage.pump(
        tester,
        _phone,
        tab: PlayerPanelTab.episodes,
        settle: false,
      );
      expect(find.text('250. Lanterns'), findsOneWidget);
      expect(tester.widgetList(_tiles).length, lessThan(14));
      expect(stage.asked.toSet(), hasLength(lessThan(14)));
      expect(stage.asked, contains(250));
      await tester.pumpAndSettle();
      expectFocus(_row('1-250'));
      expect(stopNode(_chip(1)), isNull, reason: 'one season is no choice');
    });

    testWidgets('a press closes the panel, then plays it', (tester) async {
      final all = _season(1, 6);
      final stage = _Stage(PanelData(episodes: all, currentEpisode: all[1]));
      await stage.pump(tester, _tv, tab: PlayerPanelTab.episodes);
      await pressAndSettle(tester, 'D O');
      expect(stage.told.toSet(), {'closed', 'episode 1-3'});
      expect(stage.openAtPick, [false]);
      expect(_tiles, findsNothing);
    });

    testWidgets('a picture is dimmed once it was seen, but not the one of what '
        'plays: that has a tick at the end of its row', (tester) async {
      final all = _season(1, 3);
      final stage = _Stage(PanelData(episodes: all, currentEpisode: all[1]))
        ..known = const {
          1: EpisodeProgress(watched: true),
          2: EpisodeProgress(watched: true),
        };
      await stage.pump(tester, _phone, tab: PlayerPanelTab.episodes);
      Finder tile(int episode) => find.byWidgetPredicate(
        (tile) => tile is EpisodeTile && tile.row.id == '1-$episode',
      );
      List<bool> has(Finder what) => [
        for (var i = 1; i <= 3; i++)
          find.descendant(of: tile(i), matching: what).evaluate().isNotEmpty,
      ];
      expect(
        has(
          find.byWidgetPredicate(
            (box) => box is ColoredBox && box.color.a > 0 && box.color.a < 1,
          ),
        ),
        [true, false, false],
      );
      expect(has(find.byIcon(NfIcons.check)), [false, true, false]);
      expect(has(find.byIcon(NfIcons.play)), [false, false, false]);
    });

    testWidgets('one without a picture has the sign that it has on its title '
        'page', (tester) async {
      final [plain, _] = _season(1, 2);
      final all = [
        plain,
        Episode(
          name: 'Whiteout',
          url: 'https://a.test/1/2',
          season: 1,
          episode: 2,
          posterUrl: 'https://a.test/2.jpg',
        ),
      ];
      final stage = _Stage(PanelData(episodes: all, currentEpisode: all[1]))
        ..around = _withPictures;
      await stage.pump(tester, _phone, tab: PlayerPanelTab.episodes);
      expect(
        find.descendant(of: _tiles.first, matching: find.byIcon(NfIcons.film)),
        findsOneWidget,
      );
      expect(
        find.descendant(of: _tiles.first, matching: find.byType(NfArtwork)),
        findsNothing,
      );
      expect(
        find.descendant(of: _tiles.last, matching: find.byType(NfArtwork)),
        findsOneWidget,
      );
    });

    testWidgets('a press on the one that plays only closes it', (tester) async {
      final all = _season(1, 6);
      final stage = _Stage(PanelData(episodes: all, currentEpisode: all[1]));
      await stage.pump(tester, _tv, tab: PlayerPanelTab.episodes);
      await pressAndSettle(tester, 'O');
      expect(stage.told, ['closed']);
    });

    testWidgets('a remote goes from the rows to the seasons and back', (
      tester,
    ) async {
      final all = [for (var s = 1; s <= 12; s++) ..._season(s, 5)];
      final playing = all.firstWhere((e) => e.season == 9 && e.episode == 2);
      final stage = _Stage(PanelData(episodes: all, currentEpisode: playing));
      await stage.pump(tester, _tv, tab: PlayerPanelTab.episodes);
      expectFocus(_row('9-2'));
      await pressAndSettle(tester, 'U U');
      expectFocus(_chip(9));
      expect(
        tester.getRect(find.text('Season 9')).right,
        lessThanOrEqualTo(960),
        reason: 'the season it opened on is in view',
      );
      await pressAndSettle(tester, 'R');
      expectFocus(_chip(10));
      expect(stopNode(_row('9-1')), isNotNull, reason: 'no OK yet');
      await pressAndSettle(tester, 'O');
      expect(stopNode(_row('9-1')), isNull);
      expect(stopNode(_row('10-1')), isNotNull);
      expectFocus(_chip(10));
      await pressAndSettle(tester, 'D');
      expectFocus(_row('10-1'));
      await pressAndSettle(tester, 'U L O D');
      expectFocus(_row('9-2'));
      // Up from the seasons is the strip of tabs.
      await pressAndSettle(tester, 'U U U');
      expectFocus('player.panel.tabs.episodes');
      // And back to the row that had the focus last.
      await pressAndSettle(tester, 'D');
      expectFocus(_row('9-1'));
    });

    testWidgets("a season goes by its provider's own name", (tester) async {
      final all = [for (var s = 1; s <= 3; s++) ..._season(s, 5)];
      final stage = _Stage(
        PanelData(
          episodes: all,
          seasonNames: const [
            SeasonName(season: 1, name: 'The Valley'),
            SeasonName(season: 2, name: 'The Ridge', displaySeason: 2),
          ],
          currentEpisode: all.first,
        ),
      );
      await stage.pump(tester, _tv, tab: PlayerPanelTab.episodes);
      expect(find.text('The Valley'), findsOneWidget);
      expect(find.text('Season 2: The Ridge'), findsOneWidget);
      expect(find.text('Season 3'), findsOneWidget);
      // An episode keeps its number, as on the title's page.
      expect(find.text('1. Thin Air'), findsOneWidget);
    });

    testWidgets('specials stand behind the seasons, by that name', (
      tester,
    ) async {
      final all = [for (var s = 0; s <= 2; s++) ..._season(s, 2)];
      final stage = _Stage(
        PanelData(episodes: all, hasSpecials: true, currentEpisode: all.first),
      );
      await stage.pump(tester, _tv, tab: PlayerPanelTab.episodes);
      final names = [
        for (final name in const ['Season 1', 'Season 2', 'Specials'])
          tester.getTopLeft(find.text(name)).dx,
      ];
      expect(names, orderedEquals([...names]..sort()));
      // The one that plays is a special, so they are what is open.
      expect(stopNode(_row('0-1')), isNotNull);
      expect(stopNode(_row('1-1')), isNull);
      expect(find.text('1. Thin Air'), findsOneWidget);
    });

    testWidgets('from any row the start direction goes to the seasons', (
      tester,
    ) async {
      final all = [for (var s = 1; s <= 3; s++) ..._season(s, 150)];
      final playing = all.firstWhere((e) => e.season == 2 && e.episode == 120);
      for (final (locale, start, end) in [
        (null, 'L', 'R'),
        (const Locale('ar'), 'R', 'L'),
      ]) {
        final stage = _Stage(PanelData(episodes: all, currentEpisode: playing));
        await stage.pump(
          tester,
          _tv,
          tab: PlayerPanelTab.episodes,
          locale: locale,
        );
        expectFocus(_row('2-120'));
        await pressAndSettle(tester, end);
        expectFocus(_row('2-120'));
        await pressAndSettle(tester, start);
        expectFocus(_chip(2));
        await pressAndSettle(tester, '$start $start');
        expectFocus(_chip(1));
        await pressAndSettle(tester, 'D');
        expectFocus(_row('2-120'));
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
      }
    });

    testWidgets('news of something else makes no row again', (tester) async {
      final all = _season(1, 6);
      final stage = _Stage(PanelData(episodes: all, currentEpisode: all[1]));
      await stage.pump(tester, _tv, tab: PlayerPanelTab.episodes);
      List<Object> rows() => [
        for (final tile in tester.widgetList<EpisodeTile>(_tiles)) tile.row,
      ];
      final before = rows();
      stage.data.value = PanelData(
        episodes: [...all],
        currentEpisode: all[1],
        currentFileIndex: 4,
      );
      await tester.pumpAndSettle();
      expect(rows(), hasLength(before.length));
      for (final (at, row) in rows().indexed) {
        expect(row, same(before[at]));
      }
    });

    testWidgets('the next one starting moves the tick and nothing else', (
      tester,
    ) async {
      final all = [..._season(1, 4), ..._season(2, 4)];
      final stage = _Stage(PanelData(episodes: all, currentEpisode: all[2]));
      await stage.pump(tester, _tv, tab: PlayerPanelTab.episodes);
      await pressAndSettle(tester, 'U');
      expectFocus(_row('1-2'));
      final at = tester.getRect(find.text('2. Whiteout'));
      stage.asked.clear();

      stage.data.value = PanelData(
        episodes: [..._season(1, 4), ..._season(2, 4)],
        currentEpisode: all[3],
      );
      await tester.pumpAndSettle();
      expect(_playing(tester), ['1-4']);
      expectFocus(_row('1-2'));
      expect(tester.getRect(find.text('2. Whiteout')), at);
      expect(stage.asked.toSet(), {3, 4}, reason: 'the two that changed');

      stage.data.value = PanelData(episodes: all, currentEpisode: all[4]);
      await tester.pumpAndSettle();
      expect(_playing(tester), isEmpty, reason: 'it is in the next season');
      expectFocus(_row('1-2'));
    });

    testWidgets('a season that goes gives way to the one that plays', (
      tester,
    ) async {
      final all = [..._season(1, 3), ..._season(2, 3)];
      final stage = _Stage(PanelData(episodes: all, currentEpisode: all[4]));
      await stage.pump(tester, _desktop, tab: PlayerPanelTab.episodes);
      await tester.tap(find.text('Season 1'));
      await tester.pumpAndSettle();
      expect(stopNode(_row('1-1')), isNotNull);
      stage.data.value = PanelData(
        episodes: _season(2, 3),
        currentEpisode: all[4],
      );
      await tester.pumpAndSettle();
      expect(stopNode(_row('1-1')), isNull);
      expect(stopNode(_row('2-1')), isNotNull);
    });

    testWidgets('a picture is asked for at its own size, and shows how far', (
      tester,
    ) async {
      final all = [
        for (final episode in _season(1, 4))
          Episode(
            name: episode.name,
            url: episode.url,
            season: 1,
            episode: episode.episode,
            posterUrl: 'https://a.test/${episode.episode}.jpg',
          ),
      ];
      final stage = _Stage(PanelData(episodes: all, currentEpisode: all[0]))
        ..around = _withPictures
        ..known = const {
          1: EpisodeProgress(fraction: .5),
          2: EpisodeProgress(watched: true),
          3: EpisodeProgress(fraction: .5),
        };
      for (final preset in [_tv, _phone, _desktop]) {
        await stage.pump(tester, preset, tab: PlayerPanelTab.episodes);
        final stills = tester.widgetList<NfArtwork>(
          find.descendant(of: _tiles, matching: find.byType(NfArtwork)),
        );
        expect(stills, isNotEmpty);
        for (final still in stills) {
          expect((still.width, still.height), (104, 58.5));
          expect(still.kind, ArtworkKind.still);
        }
        expect(
          [
            for (final bar in tester.widgetList<NfProgressBar>(
              find.descendant(of: _tiles, matching: find.byType(NfProgressBar)),
            ))
              bar.value,
          ],
          [1, .5],
          reason: 'the second is seen; the first has only just begun to play',
        );
        // Along the picture's own foot.
        final bar = tester.getRect(find.byType(NfProgressBar).first);
        final row = find.byWidgetPredicate(
          (tile) => tile is EpisodeTile && tile.row.id == '1-2',
        );
        final still = tester.getRect(
          find.descendant(of: row, matching: find.byType(NfArtwork)),
        );
        expect(
          (bar.left, bar.right, bar.bottom),
          (still.left, still.right, still.bottom),
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
      }
    });

    testWidgets('the one that plays has its bar and its minutes from where the '
        'film is as the panel opens, and they rest', (tester) async {
      final all = _season(1, 3);
      final stage = _Stage(PanelData(episodes: all, currentEpisode: all[1]))
        ..known = const {2: EpisodeProgress(fraction: .9)};
      await stage.engine.open(
        RemoteSource(
          uri: Uri.parse('https://a.test/film'),
          mediaType: MediaType.progressive,
        ),
        budget: BufferBudget.test,
      );
      stage.engine.becomeReady(duration: const Duration(minutes: 50));
      await stage.playback.seekTo(const Duration(minutes: 20));
      await stage.pump(tester, _phone, tab: PlayerPanelTab.episodes);
      double? bar() => tester
          .widgetList<NfProgressBar>(find.byType(NfProgressBar))
          .singleOrNull
          ?.value;
      expect(bar(), moreOrLessEquals(.4));
      expect(find.textContaining('30 min left'), findsOneWidget);
      await stage.playback.seekTo(const Duration(minutes: 40));
      await tester.pumpAndSettle();
      expect(bar(), moreOrLessEquals(.4), reason: 'a frame of the film each');
    });

    testWidgets('without anybody to ask how far they were seen they are all '
        'there, and none is marked', (tester) async {
      final all = _season(1, 3);
      final stage = _Stage(PanelData(episodes: all, currentEpisode: all[0]))
        ..known = const {
          2: EpisodeProgress(watched: true),
          3: EpisodeProgress(fraction: .5),
        };
      for (final asks in [true, false]) {
        if (!asks) stage.episodeProgress = null;
        await stage.pump(tester, _phone, tab: PlayerPanelTab.episodes);
        expect(_tiles, findsNWidgets(3));
        expect(find.byType(NfProgressBar), findsNWidgets(asks ? 2 : 0));
        expect(find.textContaining('min left'), findsNWidgets(asks ? 1 : 0));
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
      }
    });

    testWidgets('a screen reader hears all of a row, once', (tester) async {
      final handle = tester.ensureSemantics();
      final all = _season(1, 3);
      final stage = _Stage(PanelData(episodes: all, currentEpisode: all[0]))
        ..known = const {
          2: EpisodeProgress(fraction: .5),
          3: EpisodeProgress(watched: true),
        };
      await stage.pump(tester, _phone, tab: PlayerPanelTab.episodes);
      expect(
        find.bySemanticsLabel(
          '2. Whiteout, 25 min left, Sub, Mar 3, 2024, 50% watched',
        ),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel(
          '3. The Hollow, 51 min, Sub, Watched, Mar 4, 2024',
        ),
        findsOneWidget,
        reason: 'a bar says it to the eye alone',
      );
      expect(find.bySemanticsLabel('Sub'), findsNothing);
      handle.dispose();
    });
  });

  group('Files:', () {
    const files = [
      TorrentFile(index: 4, name: 'E12.mkv', sizeBytes: 1200000000),
      TorrentFile(index: 2, name: 'E13.mkv', sizeBytes: 1100000000),
      TorrentFile(index: 9, name: 'Opening.mkv', sizeBytes: 88000000),
    ];

    testWidgets('a press closes the panel, then plays it', (tester) async {
      final stage = _Stage(const PanelData(files: files, currentFileIndex: 2));
      await stage.pump(tester, _tv, tab: PlayerPanelTab.files);
      expectFocus('player.panel.files.2');
      await pressAndSettle(tester, 'D O');
      expect(stage.told.toSet(), {'closed', 'file 9'});
      expect(stage.openAtPick, [false]);
    });

    testWidgets('more of them come below as the torrent lists them, and the '
        'tick and the focus stay', (tester) async {
      final stage = _Stage(
        PanelData(files: files.sublist(0, 2), currentFileIndex: 2),
      );
      await stage.pump(tester, _tv, tab: PlayerPanelTab.files);
      expect(find.byType(PanelOptionTile), findsNWidgets(2));
      stage.data.value = const PanelData(files: files, currentFileIndex: 2);
      await tester.pumpAndSettle();
      final rows = tester.widgetList<PanelOptionTile>(
        find.byType(PanelOptionTile),
      );
      expect(
        [for (final tile in rows) (tile.row.title, tile.row.isChosen)],
        [('E12.mkv', false), ('E13.mkv', true), ('Opening.mkv', false)],
      );
      expectFocus('player.panel.files.2');
    });

    testWidgets('a press on the one that plays only closes it', (tester) async {
      final stage = _Stage(const PanelData(files: files, currentFileIndex: 2));
      await stage.pump(tester, _desktop, tab: PlayerPanelTab.files);
      await tester.tap(find.text(nameInParts('E13.mkv')));
      await tester.pumpAndSettle();
      expect(stage.told, ['closed']);
    });

    testWidgets(
      "a file's name keeps its own direction in a page of the other",
      (tester) async {
        const name = '[Group] Film (2023).mkv';
        final stage = _Stage(
          PanelData(
            files: [
              const TorrentFile(index: 1, name: name),
              files.first,
            ],
          ),
        );
        for (final (language, shown) in [
          ('en', name),
          ('ar', '\u2068$name\u2069'),
        ]) {
          await stage.pump(
            tester,
            _desktop,
            tab: PlayerPanelTab.files,
            locale: Locale(language),
          );
          expect(
            find.text(nameInParts(shown)),
            findsOneWidget,
            reason: language,
          );
          await tester.pumpWidget(const SizedBox());
        }
      },
    );
  });

  group('Pictures of', () {
    setUpAll(loadAppTestFonts);

    final all = [..._season(1, 5), ..._season(2, 5), ..._season(3, 5)];
    for (final (name, preset, locale, text) in [
      ('tv', _tv, null, 1.0),
      ('phone', _phone, null, 1.0),
      ('phone_upright', FormFactorPreset.phonePortrait, null, 1.0),
      ('tablet', FormFactorPreset.tabletLandscape, null, 1.0),
      ('desktop', _desktop, null, 1.0),
      ('desktop_large', _desktop, null, 1.3),
      ('phone_ar', _phone, const Locale('ar'), 1.0),
      ('tv_kn', _tv, const Locale('kn'), 1.0),
    ]) {
      testWidgets('golden: episodes, $name', skip: skipGoldens, (tester) async {
        final stage = _Stage(PanelData(episodes: all, currentEpisode: all[7]))
          ..known = const {
            1: EpisodeProgress(watched: true),
            2: EpisodeProgress(watched: true),
            4: EpisodeProgress(fraction: .3),
          };
        await stage.pump(
          tester,
          preset,
          tab: PlayerPanelTab.episodes,
          locale: locale,
          text: text,
        );
        await expectLater(
          find.byType(WidgetsApp),
          matchesGoldenFile('goldens/player_panel_episodes_$name.png'),
        );
      });
    }

    for (final (name, preset) in [('tv', _tv), ('phone', _phone)]) {
      testWidgets('golden: files, $name', skip: skipGoldens, (tester) async {
        final stage = _Stage(
          const PanelData(
            files: [
              TorrentFile(
                index: 1,
                name: 'Neon.Ronin.E12.Rainline.mkv',
                sizeBytes: 1200000000,
              ),
              TorrentFile(
                index: 2,
                name: 'Neon.Ronin.E13.Glass.Teeth.1080p.WEB-DL.DUAL.x265.mkv',
                sizeBytes: 1100000000,
              ),
              TorrentFile(index: 3, name: 'Opening.mkv', sizeBytes: 88000000),
            ],
            currentFileIndex: 1,
          ),
        );
        await stage.pump(tester, preset, tab: PlayerPanelTab.files);
        await expectLater(
          find.byType(WidgetsApp),
          matchesGoldenFile('goldens/player_panel_files_$name.png'),
        );
      });
    }
  });
}
