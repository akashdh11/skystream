import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:skystream/features/player/domain/episode_navigator.dart';

void main() {
  Episode ep(
    int season,
    int number, {
    DubStatus dub = DubStatus.none,
    String? url,
  }) => Episode(
    name: 'S${season}E$number',
    url: url ?? 's${season}e$number-${dub.name}',
    season: season,
    episode: number,
    dubStatus: dub,
  );

  MultimediaItem show(
    List<Episode> episodes, {
    MultimediaContentType type = MultimediaContentType.series,
  }) => MultimediaItem(
    title: 'Show',
    url: 'https://example.com/show',
    posterUrl: '',
    contentType: type,
    episodes: episodes,
  );

  group('nextEpisodeFor', () {
    test('advances within a season', () {
      final episodes = [ep(1, 1), ep(1, 2), ep(1, 3)];
      final r = nextEpisodeFor(
        item: show(episodes),
        current: episodes[0],
        videoUrl: '',
      );
      expect(r.next?.episode, 2);
      expect(r.currentFound, isTrue);
      expect(r.isFinalEpisode, isFalse);
    });

    test('crosses a season boundary in list order', () {
      final episodes = [ep(1, 1), ep(1, 2), ep(2, 1)];
      final r = nextEpisodeFor(
        item: show(episodes),
        current: episodes[1],
        videoUrl: '',
      );
      expect(r.next?.season, 2);
      expect(r.next?.episode, 1);
    });

    test('the last episode is final, not unknown', () {
      final episodes = [ep(1, 1), ep(1, 2)];
      final r = nextEpisodeFor(
        item: show(episodes),
        current: episodes[1],
        videoUrl: '',
      );
      expect(r.next, isNull);
      expect(r.isFinalEpisode, isTrue);
    });

    test('with more episodes to come, the end of the list is unknown', () {
      final episodes = [ep(1, 1), ep(1, 2)];
      NextEpisodeLookup after(Episode current) => nextEpisodeFor(
        item: show(episodes),
        current: current,
        videoUrl: '',
        moreEpisodes: true,
      );

      expect(after(episodes[0]).next, episodes[1]);
      final last = after(episodes[1]);
      expect(last.next, isNull);
      expect(last.currentFound, isFalse);
      expect(last.isFinalEpisode, isFalse, reason: 'the series goes on');
      expect(last.isUnknown, isTrue);
      expect(after(episodes[0]).isUnknown, isFalse);
    });

    test('goes past what is to be passed, and says how many that were', () {
      final episodes = [for (var n = 1; n <= 6; n++) ep(1, n), ep(2, 1)];
      NextEpisodeLookup after(int number, {required Set<int> passed}) =>
          nextEpisodeFor(
            item: show(episodes),
            current: episodes[number - 1],
            videoUrl: '',
            passes: (episode) =>
                episode.season == 1 && passed.contains(episode.episode),
          );
      final far = after(2, passed: {3, 4});
      expect((far.next?.episode, far.passed), (5, 2));
      final near = after(2, passed: {1, 2, 4});
      expect((near.next?.episode, near.passed), (3, 0));
      final over = after(4, passed: {5, 6});
      expect((over.next?.season, over.passed), (2, 2));
    });

    test('goes on to the very next where nothing but passed ones are left', () {
      final episodes = [for (var n = 1; n <= 4; n++) ep(1, n)];
      final r = nextEpisodeFor(
        item: show(episodes),
        current: episodes[1],
        videoUrl: '',
        passes: (episode) => episode.episode > 2,
      );
      expect((r.next?.episode, r.passed), (3, 0));
      expect(r.isFinalEpisode, isFalse, reason: 'the series is not over');
    });

    // The distinction the old path collapsed: it returned null for both, and
    // its caller deleted the whole series from history on null.
    test('an unlocatable current episode is unknown, NOT final', () {
      final r = nextEpisodeFor(
        item: show([ep(1, 1), ep(1, 2)]),
        current: ep(9, 9, url: 'nowhere'),
        videoUrl: 'also-nowhere',
      );
      expect(r.next, isNull);
      expect(r.currentFound, isFalse);
      expect(r.isFinalEpisode, isFalse);
      expect(r.isUnknown, isTrue);
    });

    test('falls back to the route token when no episode was passed', () {
      final episodes = [ep(1, 1), ep(1, 2)];
      final r = nextEpisodeFor(
        item: show(episodes),
        current: null,
        videoUrl: episodes[0].url,
      );
      expect(r.next?.episode, 2);
    });

    test(
      'falls back to season/episode numbers when the url does not match',
      () {
        final episodes = [ep(1, 1), ep(1, 2), ep(1, 3)];
        final r = nextEpisodeFor(
          item: show(episodes),
          current: Episode(
            name: 'other copy',
            url: 'a-different-url',
            season: 1,
            episode: 2,
          ),
          videoUrl: '',
        );
        expect(r.next?.episode, 3);
      },
    );

    test('a movie has no next episode and is never final', () {
      final r = nextEpisodeFor(
        item: show(const [], type: MultimediaContentType.movie),
        current: null,
        videoUrl: '',
      );
      expect(r.next, isNull);
      expect(r.isFinalEpisode, isFalse);
      expect(r.isUnknown, isFalse, reason: 'its end is the end');
    });

    test('an item with no episode list is unknown, not final', () {
      final r = nextEpisodeFor(
        item: show(const []),
        current: null,
        videoUrl: '',
      );
      expect(r.isFinalEpisode, isFalse);
      expect(r.isUnknown, isTrue);
    });
  });

  group('mixed sub/dub lists', () {
    // Episodes sort by (season, episode) only, so both copies of episode 1 sit
    // adjacent. A naive index+1 would advance subbed 1 -> dubbed 1: the same
    // episode in the wrong language.
    final mixed = [
      ep(1, 1, dub: DubStatus.subbed),
      ep(1, 1, dub: DubStatus.dubbed),
      ep(1, 2, dub: DubStatus.subbed),
      ep(1, 2, dub: DubStatus.dubbed),
    ];

    test('stays on the subbed track', () {
      final r = nextEpisodeFor(
        item: show(mixed),
        current: mixed[0],
        videoUrl: '',
      );
      expect(r.next?.episode, 2);
      expect(r.next?.dubStatus, DubStatus.subbed);
    });

    test('stays on the dubbed track', () {
      final r = nextEpisodeFor(
        item: show(mixed),
        current: mixed[1],
        videoUrl: '',
      );
      expect(r.next?.episode, 2);
      expect(r.next?.dubStatus, DubStatus.dubbed);
    });

    test('the last of a track is final, not a jump to the other track', () {
      final r = nextEpisodeFor(
        item: show(mixed),
        current: mixed[3],
        videoUrl: '',
      );
      expect(r.isFinalEpisode, isTrue);
    });

    test('an unclassified current episode keeps the whole list', () {
      expect(effectiveEpisodes(show(mixed), ep(1, 1)), hasLength(4));
    });

    test('a single-track list is never filtered', () {
      final subbedOnly = [
        ep(1, 1, dub: DubStatus.subbed),
        ep(1, 2, dub: DubStatus.subbed),
      ];
      expect(effectiveEpisodes(show(subbedOnly), subbedOnly[0]), hasLength(2));
    });
  });

  group('previousEpisodeFor', () {
    final season = [ep(1, 1), ep(1, 2), ep(1, 3)];

    test('steps back within a season', () {
      expect(
        previousEpisodeFor(
          item: show(season),
          current: season[2],
          videoUrl: '',
        )?.episode,
        2,
      );
    });

    test('the first episode has nothing behind it', () {
      expect(
        previousEpisodeFor(
          item: show(season),
          current: season.first,
          videoUrl: '',
        ),
        isNull,
      );
    });

    test('a film has no previous episode', () {
      expect(
        previousEpisodeFor(
          item: show(season, type: MultimediaContentType.movie),
          current: season[1],
          videoUrl: '',
        ),
        isNull,
      );
    });

    test(
      'an episode that cannot be located answers null, not the last one',
      () {
        // The honest answer, and the one that renders no button: guessing here
        // would hand the viewer an episode they were not watching near.
        expect(
          previousEpisodeFor(
            item: show(season),
            current: ep(9, 9),
            videoUrl: 'nothing-like-it',
          ),
          isNull,
        );
      },
    );

    test('it crosses a season boundary backwards', () {
      final two = [ep(1, 1), ep(1, 2), ep(2, 1)];
      final previous = previousEpisodeFor(
        item: show(two),
        current: two[2],
        videoUrl: '',
      );
      expect(previous?.season, 1);
      expect(previous?.episode, 2);
    });

    test('it walks one dub track, like the advance does', () {
      // The reason the filter is not optional: subbed and dubbed copies of the
      // same episode sit adjacent, so a naive index - 1 steps sideways into
      // the other language rather than back an episode.
      final mixed = [
        ep(1, 1, dub: DubStatus.subbed),
        ep(1, 1, dub: DubStatus.dubbed),
        ep(1, 2, dub: DubStatus.subbed),
        ep(1, 2, dub: DubStatus.dubbed),
      ];
      final previous = previousEpisodeFor(
        item: show(mixed),
        current: mixed[3],
        videoUrl: '',
      );
      expect(previous?.episode, 1);
      expect(previous?.dubStatus, DubStatus.dubbed);
    });

    test('it locates the current episode by numbering when the url moved', () {
      // Same fallback the advance uses, through the same helper: a plugin that
      // hands back a different url for the same episode must not make the
      // button vanish.
      final previous = previousEpisodeFor(
        item: show(season),
        current: ep(1, 3, url: 'a-different-url-for-the-same-episode'),
        videoUrl: '',
      );
      expect(previous?.episode, 2);
    });
  });
}
