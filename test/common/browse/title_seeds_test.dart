// Plan 4A (Task 4A-1c; contract 4): TitleSeeds, what the card that opened a
// title page showed, handed to that page. One seed at a time, given once and
// only to its own title, whose target the page reads from its location. Every
// address is synthetic.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart' show HistoryEntry;
import 'package:skystream/app/router/title_links.dart' show titleLocation;
import 'package:skystream/common/browse/browse_item.dart';
import 'package:skystream/common/browse/title_seeds.dart';
import 'package:skystream/common/tracking/synced_item.dart';

const _plugin = ExtensionId(ExtensionSystem.skystream, 'com.example.plugin');
const _dune = ProviderTitle(
  _plugin,
  'https://site.test/title/dune?key=abc123',
  name: 'Dune',
);
const _heat = TmdbTitle(TmdbKind.movie, 949, name: 'Heat');

BrowseItem _card(TitleTarget target) => BrowseItem(
  title: 'A card',
  target: target,
  posterUrl: 'https://img.test/poster.jpg?sig=p0ster',
);

/// The target a page reads, once [target] has been through its location.
TitleTarget? _onThePage(TitleTarget target) =>
    TitleTarget.fromQuery(Uri.parse(titleLocation(target)).queryParameters);

HistoryEntry _row({
  String posterUrl = 'https://img.test/poster.jpg',
  String? bannerUrl = 'https://img.test/banner.jpg',
  String contentType = 'anime',
  String? imdbId = 'tt1160419',
}) => HistoryEntry(
  titleUrl: 'https://site.test/title/dune?key=abc123',
  title: 'Dune',
  posterUrl: posterUrl,
  bannerUrl: bannerUrl,
  contentType: contentType,
  tmdbId: 438631,
  imdbId: imdbId,
  season: 2,
  episode: 5,
  positionMs: 600000,
  durationMs: 6000000,
  updatedAtMs: 1,
);

SyncedItem _synced(TmdbKind kind, {int? season, int? episode}) => SyncedItem(
  target: TmdbTitle(kind, 1399, name: 'A series'),
  title: 'A series',
  playbackIds: const [7],
  posterUrl: 'https://img.test/poster.jpg',
  progress: 0.4,
  season: season,
  episode: episode,
  imdbId: 'tt0944947',
  pausedAt: DateTime.utc(2026),
);

void main() {
  group('the seeds', () {
    test('a seed is given once, to the title it was put for', () {
      final seed = TitleSeed(_card(_dune));
      final seeds = TitleSeeds()..put(seed);
      expect(seeds.take(_dune), same(seed));
      expect(seeds.take(_dune), isNull);
    });

    test('another title gets none, and the seed waits for its own', () {
      final seed = TitleSeed(_card(_dune));
      final seeds = TitleSeeds()..put(seed);
      expect(seeds.take(_heat), isNull);
      expect(seeds.take(_dune), same(seed));
    });

    test('one at a time: the last put replaces the one before', () {
      final seeds = TitleSeeds()
        ..put(TitleSeed(_card(_dune)))
        ..put(TitleSeed(_card(_heat)));
      expect(seeds.take(_dune), isNull);
      expect(seeds.take(_heat)?.item.target, _heat);
    });

    // A location drops a blank name, a blank provider and an add-on's ref that
    // is none, so the page's target differs from the card's.
    for (final (what, target) in [
      ('a provider title', _dune),
      (
        'a provider title with a blank name and provider',
        const ProviderTitle(_plugin, 'a b/ü?x=1&y', provider: '  ', name: ''),
      ),
      (
        'a Stremio title with a ref that is none',
        const StremioTitle('series', 'tt1', addonRef: 'none', name: ' '),
      ),
      ('a TMDB title without a name', const TmdbTitle(TmdbKind.tv, 1399)),
      ('an AniList title', const AniListTitle(21, name: 'ワンピース & more')),
    ]) {
      test('is found by the target of the page: $what', () {
        final seed = TitleSeed(_card(target));
        final seeds = TitleSeeds()..put(seed);
        expect(seeds.take(_onThePage(target)!), same(seed));
      });
    }

    test('a target no location carries opens no page, and gives no seed', () {
      const target = TmdbTitle(TmdbKind.tv, 0);
      expect(_onThePage(target), isNull);
      final seeds = TitleSeeds()..put(TitleSeed(_card(target)));
      expect(seeds.take(target), isNull);
    });

    test('are the app’s, one for the session', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final seeds = container.read(titleSeedsProvider);
      seeds.put(TitleSeed(_card(_dune)));
      expect(container.read(titleSeedsProvider), same(seeds));
      expect(container.read(titleSeedsProvider).take(_dune), isNotNull);
    });
  });

  group('a seed', () {
    test('of a history row: its art, its type and its ids', () {
      final seed = TitleSeed.ofHistory(_row(), _dune);
      expect(
        seed.item,
        const BrowseItem(
          title: 'Dune',
          target: _dune,
          posterUrl: 'https://img.test/poster.jpg',
          backdropUrl: 'https://img.test/banner.jpg',
          type: MultimediaContentType.anime,
        ),
      );
      expect(seed.tmdbId, 438631);
      expect(seed.imdbId, 'tt1160419');
      // The page reads the history itself, which may have moved on since.
      expect(seed.episode, isNull);
    });

    test('of a history row with blank addresses and a type of its own', () {
      final item = TitleSeed.ofHistory(
        _row(posterUrl: ' ', bannerUrl: '', contentType: 'podcast'),
        _dune,
      ).item;
      expect(item.posterUrl, isNull);
      expect(item.backdropUrl, isNull);
      expect(item.type, isNull);
    });

    test('of a history row with a blank IMDb id, as v2 could store one: it '
        'has none', () {
      for (final blank in ['', ' ']) {
        final seed = TitleSeed.ofHistory(_row(imdbId: blank), _dune);
        expect(seed.imdbId, isNull);
        expect(seed.tmdbId, 438631);
      }
    });

    test('of a synced series: its poster and the episode Trakt holds', () {
      final synced = _synced(TmdbKind.tv, season: 2, episode: 5);
      final seed = TitleSeed.ofSynced(synced);
      expect(
        seed.item,
        BrowseItem(
          title: 'A series',
          target: synced.target,
          posterUrl: 'https://img.test/poster.jpg',
          type: MultimediaContentType.series,
        ),
      );
      expect(seed.episode, (season: 2, episode: 5));
      expect(seed.tmdbId, 1399);
      expect(seed.imdbId, 'tt0944947');
    });

    test('of a synced film, or an entry with half an episode: no episode', () {
      final film = TitleSeed.ofSynced(_synced(TmdbKind.movie));
      expect(film.item.type, MultimediaContentType.movie);
      expect(film.episode, isNull);
      final half = TitleSeed.ofSynced(_synced(TmdbKind.tv, season: 2));
      expect(half.episode, isNull);
    });

    test('is a value, and names no address or id in a log', () {
      TitleSeed seed({int episode = 5}) => TitleSeed(
        _card(_dune),
        episode: (season: 2, episode: episode),
        tmdbId: 438631,
        imdbId: 'tt1160419',
      );
      expect(seed(), seed());
      expect(seed().hashCode, seed().hashCode);
      expect(seed(), isNot(seed(episode: 6)));
      expect(seed(), isNot(TitleSeed(_card(_dune))));
      expect('${seed()}', isNot(contains('p0ster')));
      expect('${seed()}', isNot(contains('abc123')));
    });
  });
}
