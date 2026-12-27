/// What AniList and MyAnimeList show after an episode was started and watched
/// in the app (plan 3F-19, Ruling 6E-R14): the app's reports and clients as they
/// are, on two sites that keep the account's list.
///
/// Both keep a season as an entry of its own, both overwrite, and nothing can be
/// undone from the app. So a case says what the account shows afterwards,
/// AniList's entry and then MyAnimeList's. Which episodes a looked-up id names
/// is in `sync_ids_test.dart`, what an entry takes in `sky_data`'s
/// `anime_list_entry_test.dart`, and what a session does when a token is refused
/// in `tracker_sessions_test.dart`.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show Episode, MultimediaItem, kTmdbItemSource;
import 'package:skystream/common/tracking/tracker.dart';

import 'support/anime_lists_stand_in.dart' hide HeldCall;
import 'support/reports_rig.dart';

/// The entries Simkl's lookup gives for the series: its first season's.
const AnimeIds _first = (aniList: 2, mal: 1);

/// The entries a title names itself.
const AnimeIds _own = (aniList: 182255, mal: 59978);
const Map<String, String> _ownIds = {'mal': '59978', 'anilist': '182255'};

final _tmdbShow = showOf(source: kTmdbItemSource);

/// Season 1 of 25 episodes and season 2 from 1 again.
final _startsOver = [...seasonOf(1, 1, 25), ...seasonOf(2, 1, 12)];

/// An entry as both sites show it.
List<Entry?> _both(Entry? entry) => [entry, entry];

/// A case with somebody signed in to both lists.
void _listsTest(String description, void Function(ReportsRig rig) body) =>
    reportsTest(description, (rig) {
      rig.signIn([Tracker.aniList, Tracker.myAnimeList]);
      body(rig);
    });

extension on ReportsRig {
  AnimeListsStandIn get lists => services.lists;

  /// The entries of [ids], [entry] of [episodes] episodes before, once [episode]
  /// of [item] was started and then watched to its end.
  List<Entry?> shownAfter(
    MultimediaItem item,
    Episode? episode, {
    required Entry? entry,
    int? episodes = 25,
    AnimeIds ids = _first,
  }) {
    lists
      ..add(ids, episodes: episodes, entry: entry)
      ..calls.clear();
    started(item, episode);
    watched(item, episode);
    expect(waiting, isEmpty);
    return lists.entriesOf(ids);
  }
}

void main() {
  group("nothing is written, a start neither, by a looked-up id that isn't the "
      "episode's:", () {
    for (final (name, item, episode) in [
      (
        'season 2 of a list that starts over',
        showOf(episodes: _startsOver),
        episodeAt(2, 4),
      ),
      (
        'season 2 of a TMDB title that starts over',
        _tmdbShow,
        episodeAt(2, 4, seasonStart: 1),
      ),
      ("a TMDB title's special", _tmdbShow, episodeAt(0, 4)),
      (
        'a special of a list with seasons',
        showOf(episodes: [...seasonOf(0, 1, 6), ..._startsOver]),
        episodeAt(0, 4),
      ),
    ]) {
      _listsTest(name, (rig) {
        for (final Entry? entry in [
          (Standing.finished, 25),
          (Standing.watching, 2),
          (Standing.dropped, 2),
          null,
        ]) {
          expect(rig.shownAfter(item, episode, entry: entry), _both(entry));
          expect(rig.lists.calls, isEmpty, reason: 'nothing to ask about');
        }
      });
    }
  });

  group("by a looked-up id that is the episode's,", () {
    _listsTest('season 1 is set to "watching", then counted, for one read more '
        'each', (rig) {
      rig.lists.add(_first, episodes: 25);
      const oneEach = {
        Call.aniListRead: 1,
        Call.aniListWrite: 1,
        Call.malRead: 1,
        Call.malWrite: 1,
      };
      Map<Call, int> asked() => {
        for (final call in rig.lists.calls)
          call: rig.lists.calls.where((other) => other == call).length,
      };

      rig.started(showOf(), episodeAt(1, 4));
      expect(rig.lists.entriesOf(_first), _both((Standing.watching, 0)));
      expect(asked(), oneEach);

      rig.lists.calls.clear();
      rig.watched(showOf(), episodeAt(1, 4));
      expect(rig.lists.entriesOf(_first), _both((Standing.watching, 4)));
      expect(asked(), oneEach);
    });

    _listsTest('season 1 is counted after a season 2 that was not', (rig) {
      final item = showOf(episodes: _startsOver);
      rig.watched(item, episodeAt(2, 4));
      expect(
        rig.shownAfter(item, episodeAt(1, 5), entry: null),
        _both((Standing.watching, 5)),
      );
    });

    _listsTest('a list without seasons is counted', (rig) {
      final item = showOf(episodes: seasonOf(0, 1, 25));
      expect(
        rig.shownAfter(item, episodeAt(0, 4), entry: null),
        _both((Standing.watching, 4)),
      );
    });

    _listsTest(
      "One Piece's season 2 is counted on from season 1, by a list and "
      'by where TMDB starts it',
      (rig) {
        for (final (item, episode) in [
          (
            showOf(episodes: [...seasonOf(1, 1, 61), ...seasonOf(2, 62, 77)]),
            episodeAt(2, 62),
          ),
          (_tmdbShow, episodeAt(2, 62, seasonStart: 62)),
        ]) {
          expect(
            rig.shownAfter(
              item,
              episode,
              entry: (Standing.watching, 61),
              episodes: null,
            ),
            _both((Standing.watching, 62)),
          );
        }
      },
    );

    _listsTest(
      'episode 26 of Attack on Titan, whose first entry has 25, writes '
      'nothing, its start neither',
      (rig) {
        for (final (item, episode) in [
          (
            showOf(episodes: [...seasonOf(1, 1, 25), ...seasonOf(2, 26, 37)]),
            episodeAt(2, 26),
          ),
          (_tmdbShow, episodeAt(2, 26, seasonStart: 26)),
        ]) {
          for (final Entry? entry in [
            (Standing.finished, 25),
            (Standing.watching, 24),
            (Standing.planned, 0),
            null,
          ]) {
            expect(rig.shownAfter(item, episode, entry: entry), _both(entry));
            expect(
              rig.lists.calls,
              unorderedEquals([
                for (var i = 0; i < 2; i++) ...[Call.aniListRead, Call.malRead],
              ]),
            );
          }
        }
      },
    );
  });

  group('what the entry says decides:', () {
    _listsTest('an episode seen again leaves a finished entry, and one that is '
        'further on', (rig) {
      for (final Entry entry in [
        (Standing.finished, 25),
        (Standing.finished, 0),
        (Standing.watching, 12),
        (Standing.watching, 4),
      ]) {
        expect(
          rig.shownAfter(showOf(), episodeAt(1, 4), entry: entry),
          _both(entry),
        );
      }
    });

    _listsTest('a finished entry that is watched again is counted, and stays '
        'so', (rig) {
      expect(
        rig.shownAfter(
          showOf(),
          episodeAt(1, 4),
          entry: (Standing.watchingAgain, 3),
        ),
        _both((Standing.watchingAgain, 4)),
      );
    });

    const setAside = [Standing.planned, Standing.onHold, Standing.dropped];

    _listsTest('a start takes up an entry that was planned, put on hold or '
        'dropped', (rig) {
      for (final standing in setAside) {
        rig.lists.add(_first, episodes: 25, entry: (standing, 3));
        rig.started(showOf(), episodeAt(1, 4));
        expect(rig.lists.entriesOf(_first), _both((Standing.watching, 3)));
      }
    });

    _listsTest('a mark by itself counts, and leaves where the entry stands', (
      rig,
    ) {
      for (final standing in setAside) {
        rig.lists.add(_first, episodes: 25, entry: (standing, 3));
        rig.watched(showOf(), episodeAt(1, 4));
        expect(rig.lists.entriesOf(_first), _both((standing, 4)));
      }
    });

    _listsTest('a film is started, then finished; a finished one stays', (rig) {
      rig.lists.add(_first, episodes: 1);
      rig.started(filmOf(), null);
      expect(rig.lists.entriesOf(_first), _both((Standing.watching, 0)));
      rig.watched(filmOf(), null);
      expect(rig.lists.entriesOf(_first), _both((Standing.finished, 0)));

      rig.lists.calls.clear();
      rig
        ..started(filmOf(), null)
        ..watched(filmOf(), null);
      expect(rig.lists.entriesOf(_first), _both((Standing.finished, 0)));
      expect(rig.lists.calls, isNot(contains(Call.aniListWrite)));
      expect(rig.lists.calls, isNot(contains(Call.malWrite)));
    });

    _listsTest("one episode of a series that its source calls a film doesn't "
        'finish the series', (rig) {
      for (final episodes in [12, null]) {
        rig.lists.add(
          _first,
          episodes: episodes,
          entry: (Standing.watching, 4),
        );
        rig.watched(filmOf(), null);
        expect(rig.lists.entriesOf(_first), _both((Standing.watching, 4)));

        rig.lists.add(_first, episodes: episodes);
        rig
          ..started(filmOf(), null)
          ..watched(filmOf(), null);
        expect(rig.lists.entriesOf(_first), _both((Standing.watching, 0)));
      }
    });

    _listsTest('an episode without a number is done, and asks nothing', (rig) {
      for (final episode in [episodeAt(1, 0), null]) {
        rig.watched(showOf(), episode);
      }
      expect(rig.waiting, isEmpty);
      expect(rig.services.asked, isEmpty);
    });
  });

  // A film resumed near its end is marked a moment after it was started, and
  // nobody waits for a start.
  group('a mark waits for the start before it, which would undo it, at', () {
    for (final (tracker, asked, at) in [
      (Tracker.aniList, Asked.aniList, 0),
      (Tracker.myAnimeList, Asked.mal, 1),
    ]) {
      reportsTest(tracker.title, (rig) {
        rig
          ..signIn([tracker])
          ..lists.add(_first, episodes: 1);
        final read = rig.services.hold(asked);
        final write = rig.services.hold(asked);
        rig.tracker.scrobbleStart(filmOf(), null, 0.95).ignore();
        rig.settle();
        read.letGo();
        rig.settle();
        expect(write.hasArrived, isTrue);

        rig.watched(filmOf(), null);
        expect(rig.services.count(asked), 2, reason: 'the mark waits');
        write.letGo();
        rig.settle();
        expect(rig.lists.entriesOf(_first)[at], (Standing.finished, 0));
      });
    }

    reportsTest('either, when the start still looks its id up', (rig) {
      rig
        ..signIn([Tracker.myAnimeList])
        ..lists.add(_first, episodes: 1);
      final lookup = rig.services.hold(Asked.lookup);
      rig.tracker.scrobbleStart(filmOf(), null, 0.95).ignore();
      rig.watched(filmOf(), null);
      lookup.letGo();
      rig.settle();
      expect(rig.lists.entriesOf(_first).last, (Standing.finished, 0));
      expect(rig.services.count(Asked.lookup), 2, reason: 'one for both');
    });
  });

  group("a title's own ids", () {
    _listsTest('name its season 2, and the first is left alone', (rig) {
      rig.lists.add(_first, episodes: 25, entry: (Standing.finished, 25));
      expect(
        rig.shownAfter(
          showOf(episodes: _startsOver, ids: _ownIds),
          episodeAt(2, 4),
          entry: null,
          episodes: 12,
          ids: _own,
        ),
        _both((Standing.watching, 4)),
      );
      expect(rig.lists.entriesOf(_first), _both((Standing.finished, 25)));
      expect(rig.services.count(Asked.lookup), 0, reason: 'nobody needs one');
    });

    _listsTest('take a start whatever the number says, and no number above the '
        'count', (rig) {
      expect(
        rig.shownAfter(
          showOf(ids: _ownIds),
          episodeAt(2, 26),
          entry: (Standing.planned, 0),
          episodes: 12,
          ids: _own,
        ),
        _both((Standing.watching, 0)),
      );
    });

    _listsTest('are not left behind for an opening that brings none', (rig) {
      rig.lists
        ..add(_own, episodes: 25)
        ..add(_first, episodes: 25);
      rig.watched(showOf(ids: _ownIds), episodeAt(1, 4));
      expect(rig.lists.entriesOf(_own), _both((Standing.watching, 4)));
      expect(rig.lists.entriesOf(_first), _both(null));

      // The other way round, too: a lookup's don't stand before them.
      rig
        ..watched(showOf(), episodeAt(1, 5))
        ..watched(showOf(ids: _ownIds), episodeAt(1, 6));
      expect(rig.lists.entriesOf(_first), _both((Standing.watching, 5)));
      expect(rig.lists.entriesOf(_own), _both((Standing.watching, 6)));
    });
  });

  group('a read that fails writes nothing, and the mark waits:', () {
    for (final (name, call, status, body) in <(String, Call, int, Object?)>[
      ('AniList, down', Call.aniListRead, 500, null),
      ('AniList, with nothing', Call.aniListRead, 200, <String, Object?>{}),
      (
        'AniList, with an error beside its data',
        Call.aniListRead,
        200,
        {
          'errors': [
            {'message': 'Internal Server Error', 'status': 500},
          ],
          'data': {
            'Media': {'episodes': 25, 'mediaListEntry': null},
          },
        },
      ),
      (
        'AniList, without a word of the entry',
        Call.aniListRead,
        200,
        {
          'data': {
            'Media': {'episodes': 25},
          },
        },
      ),
      (
        'AniList, with a standing nobody knows',
        Call.aniListRead,
        200,
        {
          'data': {
            'Media': {
              'episodes': 25,
              'mediaListEntry': {'status': 'SHELVED', 'progress': 3},
            },
          },
        },
      ),
      ('MyAnimeList, down', Call.malRead, 500, null),
      ('MyAnimeList, with nothing', Call.malRead, 200, <String, Object?>{}),
      (
        'MyAnimeList, with a standing nobody knows',
        Call.malRead,
        200,
        {
          'num_episodes': 25,
          'my_list_status': {
            'status': 'shelved',
            'num_episodes_watched': 3,
            'is_rewatching': false,
          },
        },
      ),
      (
        'MyAnimeList, without the number',
        Call.malRead,
        200,
        {
          'num_episodes': 25,
          'my_list_status': {'status': 'watching'},
        },
      ),
    ]) {
      reportsTest(name, (rig) {
        final tracker = call == Call.aniListRead
            ? Tracker.aniList
            : Tracker.myAnimeList;
        rig
          ..signIn([tracker])
          ..lists.add(_first, episodes: 25, entry: (Standing.finished, 25))
          ..lists.refuse(call, status: status, body: body)
          ..started(showOf(), episodeAt(1, 4));
        expect(rig.lists.calls, [call]);

        // Whatever the start came to, the mark asks anew once it may.
        rig
          ..lists.refuse(call, status: status, body: body)
          ..watched(showOf(), episodeAt(1, 4))
          ..wait(const Duration(minutes: 5));
        expect(rig.lists.calls, everyElement(call), reason: 'no write');
        expect(rig.lists.entriesOf(_first), _both((Standing.finished, 25)));
        expect(rig.waiting, isEmpty, reason: 'read in the end');
      });
    }
  });

  group('a mark that comes late', () {
    /// Queues season 1's episode 4 while neither site answers.
    void queue(ReportsRig rig, {Entry? entry = (Standing.watching, 2)}) {
      rig.lists.add(_first, episodes: 25, entry: entry);
      rig.services.down.addAll([Asked.aniList, Asked.mal]);
      rig.watched(showOf(), episodeAt(1, 4));
      expect(rig.lists.entriesOf(_first), _both(entry));
      expect(rig.waiting, ['watched tt9 s1e4: mal anilist']);
      rig.services.down.clear();
    }

    _listsTest('is written', (rig) {
      queue(rig);
      rig.wait(const Duration(minutes: 5));
      expect(rig.lists.entriesOf(_first), _both((Standing.watching, 4)));
      expect(rig.waiting, isEmpty);
    });

    // As after watching offline: a start is never queued.
    _listsTest('and without its start makes a new entry "watching"', (rig) {
      queue(rig, entry: null);
      rig.wait(const Duration(minutes: 5));
      expect(rig.lists.entriesOf(_first), _both((Standing.watching, 4)));
    });

    _listsTest('leaves what the account has since', (rig) {
      for (final Entry entry in [
        (Standing.watching, 9),
        (Standing.finished, 25),
      ]) {
        queue(rig);
        // On another device, meanwhile.
        rig.lists.add(_first, episodes: 25, entry: entry);
        rig.wait(const Duration(hours: 5));
        expect(rig.lists.entriesOf(_first), _both(entry));
        expect(
          rig.waiting,
          isEmpty,
          reason: 'with nothing to write it is done',
        );
      }
    });
  });

  reportsTest('Simkl and Trakt are told of every episode, whatever is written '
      'to the two', (rig) {
    rig.signIn(Tracker.values);
    for (final (item, episode) in [
      (showOf(), episodeAt(1, 4)),
      (showOf(episodes: _startsOver), episodeAt(2, 4)),
      (_tmdbShow, episodeAt(0, 4)),
      (_tmdbShow, episodeAt(2, 26, seasonStart: 26)),
    ]) {
      rig.shownAfter(item, episode, entry: (Standing.finished, 25));
    }
    expect(rig.services.told.where((told) => told.startsWith('trakt')), [
      for (final episode in ['s1e4', 's2e4', 's0e4', 's2e26']) ...[
        'trakt start 1 tt9 $episode',
        'trakt stop 100 tt9 $episode',
      ],
    ]);
    // By its own id, but for a season that starts over: that is another title
    // there, and only the mark finds it. TMDB's numbers don't say which it is.
    expect(rig.services.told.where((told) => told.startsWith('simkl')), [
      'simkl watching #9',
      'simkl watched #9 s1e4',
      'simkl watched tt9 s2e4 by tvdb',
      'simkl watched #9 s0e4',
      'simkl watched #9 s2e26',
    ]);
  });
}
