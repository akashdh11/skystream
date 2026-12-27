// A TMDB series' title lands on its page, frame by frame (plan 4D, 4D-R3; Task
// 4D-2b), with its first season here before it, long after it, or never. What
// stands in one frame stands in every later one, at the same place: the name,
// the facts and the text, Play, the season chips, and then the episodes, which
// come where still grey shapes were.
import 'package:flutter/widgets.dart' show Rect;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfButton;
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart' show TmdbOffline;
import 'package:sky_test/sky_test.dart' show FormFactorPreset, findStop;
import 'package:skystream/common/extensions/title_facts.dart';
import 'package:skystream/common/extensions/title_service.dart';
import 'package:skystream/features/title/presentation/episode_list.dart';
import 'package:skystream/features/title/presentation/title_airing.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../support/app_golden.dart' show loadAppTestFonts;
import 'support/page_support.dart';
import 'support/page_view_support.dart';
import 'support/sources_fakes.dart';
import 'support/watch_fakes.dart';

final _l10n = AppLocalizationsEn();

final _loaded = _with('A made-up series, served to tests.');

/// More than its place holds before it is here: a text that is cut, and more
/// tags than a phone has room for in one line.
final _long = _with(
  'A made-up series, served to tests. ' * 12,
  tags: const ['Action & Adventure', 'Sci-Fi & Fantasy', 'Drama', 'Mystery'],
);

/// One whose next episode airs in a few days, which only its details say.
final _airing = _with(
  'A made-up series, served to tests.',
  next: NextAiring(
    season: 1,
    episode: 4,
    unixTime:
        DateTime.now().add(const Duration(days: 3)).millisecondsSinceEpoch ~/
        1000,
  ),
);

LoadedTitle _with(String text, {List<String>? tags, NextAiring? next}) {
  final bare = tmdbSeries(seasons: const [1, 2, 0]);
  return LoadedTitle(
    bare.item.copyWith(
      description: text,
      tags: tags,
      year: 2019,
      score: 8.4,
      nextAiring: next,
    ),
    bare.origin,
    facts: const TitleFacts(
      source: TmdbSource(),
      seasons: [
        SeasonFacts(1, episodeCount: 3),
        SeasonFacts(2, episodeCount: 3),
        SeasonFacts(0, episodeCount: 1),
      ],
    ),
  );
}

enum _Season { first, late, never }

void main() {
  setUpAll(loadAppTestFonts);

  for (final (preset, loaded) in [
    (FormFactorPreset.phonePortrait, _loaded),
    (FormFactorPreset.phonePortrait, _long),
    (FormFactorPreset.tabletPortrait, _loaded),
    (FormFactorPreset.desktop, _loaded),
    (FormFactorPreset.tv, _loaded),
    (FormFactorPreset.phonePortrait, _airing),
    (FormFactorPreset.tabletPortrait, _airing),
    (FormFactorPreset.tabletLandscape, _airing),
    (FormFactorPreset.desktop, _airing),
    (FormFactorPreset.tv, _airing),
  ]) {
    final special = identical(loaded, _long)
        ? ', a long text'
        : identical(loaded, _airing)
        ? ', an episode to come'
        : '';
    for (final season in [
      if (special != ', an episode to come') ...[_Season.first, _Season.never],
      _Season.late,
    ]) {
      testWidgets('${preset.name}$special: '
          'the season comes ${season.name}', (tester) async {
        final page = await openTitle(
          tester,
          loaded,
          preset: preset,
          seed: seedOf(loaded, type: MultimediaContentType.series, year: 2019),
          // Play stands on a title that was begun, while someone finds links
          // for it: this one from the start of its first episode.
          history: FakeHistory(
            row: rowOf(
              loaded.item.url,
              tmdbEpisodesAt(1001, 1, 3).first,
              at: 0,
              movedOn: true,
            ),
          ),
          prepare: (page) => page.calls.switchOn(scrapers: 1),
        );
        makeRoomForSources(tester);
        await tester.pump();
        final service = page.service;
        expect(service.episodeLoads.single.season, 1);

        // Play's words grow where nothing keeps their room: its place counts.
        final hasRoom =
            preset != FormFactorPreset.desktop && preset != FormFactorPreset.tv;
        const play = 'button title-play';
        // The heading says how many there are once it is known.
        const heading = 'text Episodes';
        // With no episode there is nothing to sort and to select.
        final mayGo = {
          if (season == _Season.never) ...[
            'button title-order',
            'button title-select',
          ],
        };
        // A TV says "Loading…" where the others show grey shapes, and like
        // them it stands for what isn't known.
        Map<String, Rect> known() => standing(tester)..remove('text Loading…');
        var before = known();
        final words = <String>{};
        final seen = <String>[];
        Future<void> frames(int count, String when) async {
          for (var frame = 1; frame <= count; frame++) {
            await tester.pump(const Duration(milliseconds: 16));
            final now = known();
            for (final MapEntry(key: what, value: place) in before.entries) {
              if (now[what] == null && mayGo.contains(what)) continue;
              if (what == heading || what == play && !hasRoom) {
                expect(now[what]?.topLeft, place.topLeft, reason: when);
              } else {
                expect(now[what], place, reason: '$what, $when, frame $frame');
              }
            }
            before = now;
            if (findStop('title-play').evaluate().isNotEmpty) {
              words.add(
                tester
                    .widget<NfButton>(
                      find.ancestor(
                        of: findStop('title-play'),
                        matching: find.byType(NfButton),
                      ),
                    )
                    .label,
              );
            }
            if (find.byType(EpisodeList).evaluate().isNotEmpty) {
              final list = tester.widget<EpisodeList>(find.byType(EpisodeList));
              final state = list.loading
                  ? 'loading'
                  : list.failure != null
                  ? 'failed'
                  : 'episodes';
              if (seen.lastOrNull != state) seen.add(state);
              expect(list.season, 1, reason: '$when, frame $frame');
            }
          }
        }

        void seasonLands() => season == _Season.never
            ? service.episodeLoads.single.fail(const TmdbOffline())
            : service.episodeLoads.single.answer(tmdbEpisodesAt(1001, 1, 3));

        if (season == _Season.first) {
          seasonLands();
          await frames(6, 'the season is here');
          expect(find.byType(EpisodeList), findsNothing);
        }
        service.loads.single.answer(loaded);
        await frames(20, 'the title lands');
        expect(
          before.keys,
          contains(startsWith('text A made-up series, served to tests.')),
        );
        expect(before.keys, contains(play));
        expect(before.keys, contains('text ${_l10n.availableSources}'));
        if (loaded.item.nextAiring != null) {
          // It has come too: in sight on a narrow page, and on a wide one under
          // the window's foot.
          final isNarrow =
              preset == FormFactorPreset.phonePortrait ||
              preset == FormFactorPreset.tabletPortrait;
          expect(
            find.byType(TitleAiring, skipOffstage: isNarrow),
            findsOneWidget,
          );
        }
        if (season != _Season.first) {
          expect(seen, ['loading']);
          expect(words, {'Play'});
          seasonLands();
          await frames(20, 'the season lands');
        }
        expect(seen, [
          if (season != _Season.first) 'loading',
          season == _Season.never ? 'failed' : 'episodes',
        ]);
        expect(words.last, season == _Season.never ? 'Play' : 'Play S1 E1');
        expect(service.episodeLoads, hasLength(1));
        expect(tester.takeException(), isNull);
      });
    }
  }
}
