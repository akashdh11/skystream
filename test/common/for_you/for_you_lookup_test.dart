// Which title of TMDB's a seed of "For you" is (batch 2, part E): not sure means
// nothing. Every title is made up.
import 'package:dio/dio.dart' show CancelToken;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show AniListTitle, ExtensionId, ExtensionSystem, ProviderTitle, TitleTarget;
import 'package:sky_core/sky_core.dart' show TmdbKind, TmdbTitle;
import 'package:sky_data/sky_data.dart'
    show Bookmark, HistoryEntry, TmdbFailure, TmdbRelated;
import 'package:skystream/common/for_you/for_you_lookup.dart';
import 'package:skystream/common/for_you/for_you_seeds.dart';

import 'support/for_you_fakes.dart';

const _site = ExtensionId(
  ExtensionSystem.skystream,
  'dev.skystream.test.films',
);

void main() {
  late MetadataWorld world;
  setUp(() => world = MetadataWorld());

  Future<TmdbRelated?> lookUp({
    HistoryEntry? row,
    Bookmark? bookmark,
    TitleTarget? target,
  }) {
    final seed = forYouSeedsOf(
      finished: [?row],
      begun: const [],
      bookmarks: [?bookmark],
      now: forYouNow,
    ).single;
    return relatedToSeed(
      seed,
      target ?? ProviderTitle(_site, seed.saved.key, name: seed.saved.title),
      tmdb: world.tmdb,
      aniList: world.aniList,
      ask: <T>(request) => request(CancelToken()),
    );
  }

  test('a title of TMDB is itself', () async {
    world.film(7, after: [8]);
    final found = await lookUp(
      row: filmRow(7),
      target: const TmdbTitle(TmdbKind.movie, 7),
    );
    expect(found?.titles.single.item.id, 8);
    expect(world.asked, ['/3/movie/7']);
  });

  test(
    'one with an id of IMDb is what TMDB finds by it, if it is of its kind',
    () async {
      world
        ..find('tt0000001', film: 7)
        ..find('tt0000002', series: 9)
        ..film(7);
      expect((await lookUp(row: siteRow('tt0000001')))?.id, 7);
      expect(await lookUp(row: siteRow('tt0000002')), isNull);
    },
  );

  test('an id of TMDB that an extension sends has to have its name', () async {
    world.film(7, title: 'Right');
    HistoryEntry row(String title) =>
        siteRow('https://films.test/1', title: title, tmdbId: 7);
    expect((await lookUp(row: row('Right')))?.id, 7);
    expect(await lookUp(row: row('Wrong')), isNull);
  });

  test(
    'a bookmark without ids goes by its name, when one title has it',
    () async {
      world
        ..search('Right', [
          MetadataWorld.filmJson(7, title: 'Right'),
          MetadataWorld.filmJson(8, title: 'Right Turn'),
        ])
        ..search('Common', [
          MetadataWorld.filmJson(7, title: 'Common'),
          MetadataWorld.filmJson(8, title: 'Common'),
        ])
        ..film(7);
      Bookmark named(String title) =>
          siteBookmark('https://films.test/1', title: title);
      expect((await lookUp(bookmark: named('Right')))?.id, 7);
      expect(await lookUp(bookmark: named('Common')), isNull);
    },
  );

  test('a row of the history without ids is not looked for', () async {
    expect(await lookUp(row: siteRow('https://films.test/1')), isNull);
    expect(world.asked, isEmpty);
  });

  test("AniList's goes by the id of IMDb that ani.zip has for it", () async {
    world
      ..answers['/mappings'] = {
        'mappings': {'imdb_id': 'tt0000001'},
      }
      ..find('tt0000001', film: 7)
      ..film(7);
    final anime = siteRow('anilist:5', contentType: 'anime');
    expect(
      (await lookUp(row: anime, target: const AniListTitle(5)))?.id,
      7,
      reason: 'an anime can be a film',
    );
  });

  test('one that ani.zip has no id for is none', () async {
    world.answers['/mappings'] = {'mappings': <String, Object?>{}};
    final anime = siteRow('anilist:5', contentType: 'anime');
    expect(await lookUp(row: anime, target: const AniListTitle(5)), isNull);
    expect(world.asked, ['/mappings']);
  });

  test(
    'one that TMDB marks as for adults is none, and so is one it lacks',
    () async {
      world.film(7, adult: true, after: [8]);
      Future<TmdbRelated?> film(int id) =>
          lookUp(row: filmRow(id), target: TmdbTitle(TmdbKind.movie, id));
      expect(await film(7), isNull);
      expect(await film(404), isNull);
    },
  );

  test('a failure of TMDB is thrown', () async {
    world.before = (_) async => throw StateError('no network');
    await expectLater(
      lookUp(row: filmRow(7), target: const TmdbTitle(TmdbKind.movie, 7)),
      throwsA(isA<TmdbFailure>()),
    );
  });
}
