/// The `EpisodeWatchRepository` group of the storage contract: the marks a
/// viewer sets on episodes, `isWatched` against the history at 90 percent, the
/// revision that tells the details screen a mark changed, and how a mark is
/// keyed.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:skystream/core/storage/episode_watch_repository.dart';
import 'package:skystream/core/storage/history_repository.dart';

import 'support.dart';

void episodeWatchContract(ContractBackend backend) {
  EpisodeWatchRepository marks() =>
      backend.container.read(episodeWatchRepositoryProvider);
  HistoryRepository history() =>
      backend.container.read(historyRepositoryProvider);
  final main = showUrl('600');

  group('EpisodeWatchRepository', () {
    test(
      'an episode has no mark until one is set, and a mark is kept',
      () async {
        final episode = sampleEpisode(main, 1, 3);
        expect(marks().getExplicitState(main, episode), isNull);
        expect(marks().isWatched(main, episode), isFalse);

        await marks().setWatched(main, episode, true);
        expect(marks().getExplicitState(main, episode), isTrue);
        expect(marks().isWatched(main, episode), isTrue);

        await marks().setWatched(main, episode, false);
        expect(
          marks().getExplicitState(main, episode),
          isFalse,
          reason: 'unwatched is a mark of its own, not no mark',
        );
        expect(marks().isWatched(main, episode), isFalse);
      },
    );

    test('the parts of a title that has no numbers are watched one by one, and '
        'each opens at its own place', () async {
      final film = sampleItem(main, type: MultimediaContentType.series);
      final parts = [
        for (final name in ['Part 1', 'Part 2'])
          Episode(name: name, url: '$main/$name'),
      ];
      Future<void> leave(Episode part, int position) => history().saveProgress(
        film,
        position,
        10000,
        lastEpisodeUrl: part.url,
        season: part.season,
        episode: part.episode,
      );
      int placeOf(Episode part) =>
          history().placeOfEpisode(main, part)?.positionMs ?? 0;

      await leave(parts.first, 9500);
      expect([for (final part in parts) placeOf(part)], [9500, 0]);
      expect(
        [for (final part in parts) marks().isWatched(main, part)],
        [true, false],
      );
      await leave(parts.last, 4000);
      expect([for (final part in parts) placeOf(part)], [9500, 4000]);
    });

    for (final (position, duration, watched) in [
      (8499, 10000, false),
      (8500, 10000, true),
      (8501, 10000, true),
      (10000, 10000, true),
      (12000, 10000, true),
      (0, 10000, false),
      (5000, 0, false),
      (0, 0, false),
    ]) {
      test('$position of $duration ms is '
          '${watched ? '' : 'not '}watched without a mark', () async {
        final show = sampleItem(main, type: MultimediaContentType.series);
        final episode = sampleEpisode(main, 1, 4);
        await history().saveProgress(
          show,
          position,
          duration,
          lastEpisodeUrl: episode.url,
          season: 1,
          episode: 4,
        );

        expect(marks().getExplicitState(main, episode), isNull);
        expect(marks().isWatched(main, episode), watched);
      });
    }

    test(
      'an episode with no row of its own is watched by the title row',
      () async {
        // Content that is not a series keeps no episode rows, so the title row
        // is the only record, reached by the season and episode.
        final title = sampleItem(main, type: MultimediaContentType.other);
        await history().saveProgress(title, 9500, 10000, season: 2, episode: 3);

        expect(marks().isWatched(main, sampleEpisode(main, 2, 3)), isTrue);
        expect(marks().isWatched(main, sampleEpisode(main, 2, 4)), isFalse);
        expect(marks().isWatched(main, sampleEpisode(main, 3, 3)), isFalse);
      },
    );

    test("a new entry isn't watched because the one before it was", () async {
      final show = sampleItem(main, type: MultimediaContentType.series);
      // A list without numbers, the newest first: each entry's is its place.
      Episode entry(String id, int place) => Episode(
        name: '',
        url: '$main/watch/$id',
        season: 1,
        episode: place,
        numberIsPlace: true,
      );
      await history().saveProgress(
        show,
        9500,
        10000,
        lastEpisodeUrl: entry('old', 1).url,
        season: 1,
        episode: 1,
      );
      expect(marks().isWatched(main, entry('old', 1)), isTrue);

      expect(marks().isWatched(main, entry('new', 1)), isFalse);
      expect(
        marks().isWatched(main, entry('old', 2)),
        isTrue,
        reason: 'it is known by its address',
      );
    });

    test('a mark beats the progress either way', () async {
      final show = sampleItem(main, type: MultimediaContentType.series);
      final finished = sampleEpisode(main, 1, 1);
      final barely = sampleEpisode(main, 1, 2);
      await history().saveProgress(
        show,
        9900,
        10000,
        lastEpisodeUrl: finished.url,
        season: 1,
        episode: 1,
      );
      await history().saveProgress(
        show,
        100,
        10000,
        lastEpisodeUrl: barely.url,
        season: 1,
        episode: 2,
      );
      expect(marks().isWatched(main, finished), isTrue);
      expect(marks().isWatched(main, barely), isFalse);

      await marks().setWatched(main, finished, false);
      await marks().setWatched(main, barely, true);

      expect(marks().isWatched(main, finished), isFalse);
      expect(marks().isWatched(main, barely), isTrue);
    });

    test('every write bumps the revision once', () async {
      final container = backend.container;
      expect(container.read(episodeWatchRevisionProvider), 0);

      await marks().setWatched(main, sampleEpisode(main, 1, 1), true);
      expect(container.read(episodeWatchRevisionProvider), 1);

      await marks().setWatched(main, sampleEpisode(main, 1, 1), false);
      expect(container.read(episodeWatchRevisionProvider), 2);

      expect(
        marks().getExplicitState(main, sampleEpisode(main, 1, 1)),
        isFalse,
      );
      expect(
        container.read(episodeWatchRevisionProvider),
        2,
        reason: 'reads do not bump',
      );
    });

    test('the revision is bumped after the mark can be read', () async {
      final storage = backend.storage;
      final episode = sampleEpisode(main, 1, 1);
      final seen = <bool?>[];
      final repository = EpisodeWatchRepository(
        storage,
        history(),
        // A repository of its own reads the stored marks, not this one's cache.
        () => seen.add(
          EpisodeWatchRepository(
            storage,
            history(),
            () {},
          ).getExplicitState(main, episode),
        ),
      );

      await repository.setWatched(main, episode, true);
      await repository.setWatched(main, episode, false);

      expect(seen, [true, false]);
    });

    test('marks are kept for the next repository', () async {
      final storage = backend.storage;
      final episode = sampleEpisode(main, 2, 7);
      await marks().setWatched(main, episode, true);

      final fresh = EpisodeWatchRepository(storage, history(), () {});
      expect(fresh.getExplicitState(main, episode), isTrue);
    });

    test('marks do not depend on the history', () async {
      final show = sampleItem(main, type: MultimediaContentType.series);
      final episode = sampleEpisode(main, 1, 1);
      await history().saveProgress(
        show,
        10,
        100,
        lastEpisodeUrl: episode.url,
        season: 1,
        episode: 1,
      );
      await marks().setWatched(main, episode, true);

      await history().removeFromHistory(main);
      await backend.storage.clearAllHistory();

      final fresh = EpisodeWatchRepository(backend.storage, history(), () {});
      expect(fresh.getExplicitState(main, episode), isTrue);
    });

    test('a numbered episode is marked by its numbers, not its URL', () async {
      final here = sampleEpisode(
        main,
        1,
        2,
        url: 'https://one.example.test/e2',
      );
      final there = sampleEpisode(
        main,
        1,
        2,
        url: 'https://two.example.test/e2',
        name: 'A different name',
      );
      await marks().setWatched(main, here, true);

      expect(marks().getExplicitState(main, there), isTrue);
      expect(marks().getExplicitState(main, sampleEpisode(main, 1, 3)), isNull);
      expect(
        marks().getExplicitState(main, sampleEpisode(main, 2, 2)),
        isNull,
        reason: 'the same number in another season',
      );
    });

    test('the dub and the sub of an episode are marked apart', () async {
      final dubbed = sampleEpisode(main, 1, 5, dub: DubStatus.dubbed);
      final subbed = sampleEpisode(main, 1, 5, dub: DubStatus.subbed);
      await marks().setWatched(main, dubbed, true);

      expect(marks().getExplicitState(main, dubbed), isTrue);
      expect(marks().getExplicitState(main, subbed), isNull);
      expect(marks().getExplicitState(main, sampleEpisode(main, 1, 5)), isNull);
    });

    test(
      'an episode without a number is marked by its URL, name and dub',
      () async {
        final special = Episode(name: 'Special', url: '$main/watch/special-1');
        await marks().setWatched(main, special, true);

        expect(marks().getExplicitState(main, special), isTrue);
        expect(
          marks().getExplicitState(
            main,
            Episode(name: 'Special', url: '$main/watch/special-1'),
          ),
          isTrue,
          reason: 'the same URL and name',
        );
        expect(
          marks().getExplicitState(
            main,
            Episode(name: 'Special', url: '$main/watch/special-2'),
          ),
          isNull,
          reason: 'another URL',
        );
        expect(
          marks().getExplicitState(
            main,
            Episode(name: 'Another', url: '$main/watch/special-1'),
          ),
          isNull,
          reason: 'another name',
        );
      },
    );

    test('a mark belongs to one title', () async {
      final episode = sampleEpisode(main, 1, 1);
      await marks().setWatched(main, episode, true);

      expect(marks().getExplicitState(showUrl('601'), episode), isNull);
      expect(marks().isWatched(showUrl('601'), episode), isFalse);
    });
  });
}
