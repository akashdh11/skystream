/// What is written to an anime's entry on MyAnimeList or AniList, by what the
/// entry says already (plan 3F-19): both sites overwrite, and nothing can be
/// undone from the app. Both services go by this one rule; what the lists show
/// after them is in `anime_lists_test.dart`.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart' show AnimeListEntry, ListState;

/// Wherever an entry can stand, null for not on the list.
const List<ListState?> _anywhere = [null, ...ListState.values];

/// An entry of [episodes] episodes, 25 unless the case is about the count.
AnimeListEntry _entry(
  ListState? state, {
  int watched = 0,
  int? episodes = 25,
}) => AnimeListEntry(episodes: episodes, state: state, watched: watched);

void main() {
  group('an episode watched', () {
    test('writes its number over a lower one, and leaves the state', () {
      for (final state in ListState.values) {
        if (state == ListState.finished) continue;
        expect(_entry(state, watched: 3).afterWatching(4), (
          state: null,
          watched: 4,
        ), reason: '$state');
      }
    });

    test('makes a new entry "watching", as its start would have', () {
      expect(_entry(null).afterWatching(4), (
        state: ListState.watching,
        watched: 4,
      ));
    });

    test('writes nothing over its own number, or a higher one', () {
      for (final state in _anywhere) {
        expect(
          _entry(state, watched: 4).afterWatching(4),
          isNull,
          reason: '$state',
        );
        expect(
          _entry(state, watched: 12).afterWatching(4),
          isNull,
          reason: '$state',
        );
      }
    });

    test('writes nothing above the count, when that is known', () {
      const watching = ListState.watching;
      expect(_entry(watching, watched: 24).afterWatching(25), (
        state: null,
        watched: 25,
      ));
      expect(_entry(watching, watched: 24).afterWatching(26), isNull);
      expect(_entry(null).afterWatching(26), isNull);
      expect(_entry(watching, watched: 24, episodes: null).afterWatching(26), (
        state: null,
        watched: 26,
      ));
    });

    test('leaves a finished entry as it is, whatever it counts', () {
      const finished = ListState.finished;
      expect(_entry(finished, watched: 25).afterWatching(4), isNull);
      expect(_entry(finished, watched: 3).afterWatching(4), isNull);
      expect(_entry(finished, episodes: null).afterWatching(4), isNull);
    });

    test('writes nothing without a number', () {
      for (final state in _anywhere) {
        expect(_entry(state).afterWatching(0), isNull, reason: '$state');
      }
    });
  });

  test('a film watched finishes an entry of one episode, unless it is '
      'already', () {
    for (final state in _anywhere) {
      expect(
        _entry(state, episodes: 1).afterWatching(null),
        state == ListState.finished
            ? isNull
            : (state: ListState.finished, watched: null),
        reason: '$state',
      );
    }
  });

  test('a film watched writes nothing to an entry of more episodes, or of an '
      'unknown number: its source may call a series a film', () {
    for (final state in _anywhere) {
      for (final episodes in [2, 12, null]) {
        expect(
          _entry(state, watched: 4, episodes: episodes).afterWatching(null),
          isNull,
          reason: '$state, episodes: $episodes',
        );
      }
    }
  });

  group('a start', () {
    const change = (state: ListState.watching, watched: null);

    test('sets "watching" when the entry is new or was left, only', () {
      for (final (state, set) in [
        (null, true),
        (ListState.planned, true),
        (ListState.onHold, true),
        (ListState.dropped, true),
        (ListState.watching, false),
        (ListState.finished, false),
      ]) {
        for (final ownId in [true, false]) {
          for (final number in [4, 0, null]) {
            expect(
              _entry(state, watched: 3).afterStarting(number, ownId: ownId),
              set ? change : isNull,
              reason: '$state, own id: $ownId, episode $number',
            );
          }
        }
      }
    });

    test('by a looked-up id sets nothing above the count, when known', () {
      expect(_entry(null).afterStarting(25, ownId: false), change);
      expect(_entry(null).afterStarting(26, ownId: false), isNull);
      expect(
        _entry(null, episodes: null).afterStarting(26, ownId: false),
        change,
      );
    });

    test("by the title's own id sets it whatever the number says", () {
      expect(_entry(null).afterStarting(26, ownId: true), change);
    });
  });
}
