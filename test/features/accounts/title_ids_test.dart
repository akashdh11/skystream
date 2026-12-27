/// Looking up a title's ids at Simkl, for the lists that know a title by their
/// own alone (Rulings 6E-R14 and 6E-R15).
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show MultimediaContentType, MultimediaItem;
import 'package:sky_data/sky_data.dart'
    show SimklIds, TrackerOffline, TrackerRateLimited, TrackerTitle;
import 'package:skystream/common/tracking/tracker.dart';
import 'package:skystream/features/accounts/application/title_ids.dart';

import 'support/anime_lists_stand_in.dart' hide HeldCall;
import 'support/reports_rig.dart';

MultimediaItem _title({
  String? imdbId,
  int? tmdbId,
  MultimediaContentType kind = MultimediaContentType.series,
}) => MultimediaItem(
  title: 'Title',
  url: 'title',
  posterUrl: '',
  contentType: kind,
  imdbId: imdbId,
  tmdbId: tmdbId,
);

void main() {
  /// What Simkl answers a title, by its kind, its IMDb id and its TMDB number.
  late Map<(bool, String?, int?), SimklIds?> known;
  late List<TrackerTitle> asked;
  Object? failure;
  late TitleIds ids;

  setUp(() {
    known = {};
    asked = [];
    failure = null;
    ids = TitleIds((title) async {
      asked.add(title);
      if (failure case final failure?) throw failure;
      return known[(title.isFilm, title.imdbId, title.tmdbId)];
    });
  });

  test('is asked once for a title, and again for the film that has the '
      "series' TMDB number", () async {
    known[(false, null, 603)] = const SimklIds(simkl: '9', mal: '1');
    known[(true, null, 603)] = const SimklIds(simkl: '8', mal: '7');
    final series = _title(tmdbId: 603);
    expect(await ids.of(series), {'simkl': '9', 'mal': '1'});
    expect(await ids.of(series), {'simkl': '9', 'mal': '1'});
    expect(ids.known(series), {'simkl': '9', 'mal': '1'});
    expect(asked, hasLength(1));

    final film = _title(tmdbId: 603, kind: MultimediaContentType.movie);
    expect(ids.known(film), isNull);
    expect(await ids.of(film), {'simkl': '8', 'mal': '7'});
  });

  test("an answer is kept for its own title alone", () async {
    // Each has one id the title before it has, or none of them.
    for (final (index, (imdbId, tmdbId)) in [
      (null, 1),
      (null, 2),
      ('tt1', 2),
      ('tt2', 2),
      ('tt2', null),
    ].indexed) {
      known[(false, imdbId, tmdbId)] = SimklIds(simkl: '$index');
      expect(await ids.of(_title(imdbId: imdbId, tmdbId: tmdbId)), {
        'simkl': '$index',
      }, reason: '$imdbId, $tmdbId');
    }
  });

  test('a title Simkl does not know is asked for again', () async {
    expect(await ids.of(_title(tmdbId: 1)), isEmpty);
    known[(false, null, 1)] = const SimklIds(simkl: '9');
    expect(await ids.of(_title(tmdbId: 1)), {'simkl': '9'});
  });

  test('two who ask at once share one lookup, and its failure', () async {
    known[(false, null, 1)] = const SimklIds(simkl: '9');
    expect(
      await Future.wait([ids.of(_title(tmdbId: 1)), ids.of(_title(tmdbId: 1))]),
      [
        {'simkl': '9'},
        {'simkl': '9'},
      ],
    );
    expect(asked, hasLength(1));

    failure = const TrackerOffline();
    final both = [ids.of(_title(tmdbId: 2)), ids.of(_title(tmdbId: 2))];
    for (final one in both) {
      await expectLater(one, throwsA(isA<TitleLookupFailed>()));
    }
    expect(asked, hasLength(2));
    expect(ids.pace.next, isNotNull);

    // The next one asks anew.
    failure = null;
    known[(false, null, 2)] = const SimklIds(simkl: '8');
    expect(await ids.of(_title(tmdbId: 2)), {'simkl': '8'});
    expect(ids.pace.next, isNull);
  });

  test('a title without an id to ask by asks nothing', () async {
    expect(TitleIds.canLookUp(_title()), isFalse);
    expect(await ids.of(_title()), isEmpty);
    expect(asked, isEmpty);
  });

  test('a failure names its kind and nothing else', () async {
    failure = const TrackerRateLimited(retryAfter: Duration(minutes: 5));
    final failed = await ids
        .of(_title(imdbId: 'tt1'))
        .then<Object?>((_) => null, onError: (Object error) => error);
    expect('$failed', 'TitleLookupFailed(rateLimited)');
    expect(ids.pace.isQuiet, isTrue);
  });

  // The old app's id ends in about April 2027.
  for (final status in [412, 401]) {
    reportsTest(
      'is asked in the name of whoever is signed in at Simkl, once it '
      "refuses the old app's with a $status",
      (rig) {
        rig.signIn([Tracker.myAnimeList]);
        rig.services.lists.add((aniList: 2, mal: 1), episodes: 25);
        rig.services
          ..oldAppOver = true
          ..oldAppStatus = status;
        rig.watched(showOf(), episodeAt(1, 4));
        expect(rig.waiting, [
          'watched tt9 s1e4: mal',
        ], reason: 'nobody can ask');

        rig
          ..signIn([Tracker.simkl])
          ..wait(const Duration(minutes: 1));
        expect(rig.waiting, isEmpty);
        expect(rig.services.lists.entriesOf((aniList: 2, mal: 1)).last, (
          Standing.watching,
          4,
        ));
      },
    );
  }

  reportsTest("is not asked in the name of a sign-in of Simkl's old app, which "
      'the refusal would end', (rig) {
    rig.signIn([Tracker.myAnimeList, Tracker.simkl]);
    rig.sessions[Tracker.simkl]!.old = true;
    rig.services.oldAppOver = true;
    rig.watched(showOf(), episodeAt(1, 4));
    expect(rig.waiting, ['watched tt9 s1e4: mal']);
    expect(rig.sessions[Tracker.simkl]!.account, TrackerAccount.connected);
  });
}
