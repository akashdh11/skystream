// A film watched to its end leaves the watchlist at TMDB (batch 2, part B): which films,
// for whom, and that nothing of it ever throws. How it is told is tmdb_account_test's.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show MultimediaContentType, MultimediaItem;
import 'package:skystream/common/extensions/adult_plugins.dart'
    show adultCheckProvider;
import 'package:skystream/common/extensions/searchable_providers.dart'
    show SearchableProviders, searchableProvidersProvider;
import 'package:skystream/common/tracking/tracker.dart' show TrackerAccount;
import 'package:skystream/features/accounts/application/film_watched.dart';

import '../../support/tmdb_account_stand_in.dart';

MultimediaItem _item({
  int? tmdbId = 7,
  String? imdbId,
  MultimediaContentType type = MultimediaContentType.movie,
  bool isAdult = false,
}) => MultimediaItem(
  title: 'A film',
  url: 'https://films.example/1',
  posterUrl: '',
  provider: 'dev.example.alpha',
  tmdbId: tmdbId,
  imdbId: imdbId,
  contentType: type,
  isAdult: isAdult,
);

/// Tells of [item], and gives what is on the list afterwards.
Future<List<Object>> _told(
  StandInTmdb tmdb,
  MultimediaItem item, {
  Future<bool?> Function()? says,
}) async {
  final app = ProviderContainer(
    overrides: [
      ...tmdb.overrides,
      adultCheckProvider.overrideWithValue(
        (_) => (says ?? () async => false)(),
      ),
      searchableProvidersProvider.overrideWith(
        (ref) => Stream.value(const SearchableProviders([])),
      ),
    ],
  );
  addTearDown(app.dispose);
  await app.read(filmWatchedProvider)(item);
  return tmdb.listed;
}

void main() {
  test('a film goes by its id at TMDB, or by its IMDb id', () async {
    expect(await _told(StandInTmdb(listed: [film(7), film(8)]), _item()), [
      film(8),
    ]);
    final tmdb = StandInTmdb(listed: [film(7), film(8)])
      ..found['tt0900001'] = film(8);
    expect(await _told(tmdb, _item(tmdbId: null, imdbId: 'tt0900001')), [
      film(7),
    ]);
    // Some extensions send a 0 where they have none.
    tmdb.listed.add(film(8));
    expect(await _told(tmdb, _item(tmdbId: 0, imdbId: 'tt0900001')), [film(7)]);
  });

  test('nothing else is told: an episode, a film without an id, one for '
      'adults, one of an extension that has not said that it is for everybody', () async {
    final tmdb = StandInTmdb(listed: [film(7), show(7)]);
    for (final item in [
      _item(type: MultimediaContentType.series),
      _item(type: MultimediaContentType.anime),
      _item(type: MultimediaContentType.livestream),
      _item(tmdbId: null),
      _item(tmdbId: 0),
      // An IMDb id without its letters would be another film's number at TMDB.
      _item(tmdbId: null, imdbId: '7'),
      _item(tmdbId: null, imdbId: 'tt7x'),
      _item(isAdult: true),
    ]) {
      await _told(tmdb, item);
    }
    await _told(tmdb, _item(), says: () async => true);
    await _told(tmdb, _item(), says: () async => null);
    expect(tmdb.asked, isEmpty);
    expect(tmdb.listed, hasLength(2));
  });

  test('nobody signed in, nothing asked', () async {
    final tmdb = StandInTmdb(account: TrackerAccount.notConnected);
    await _told(tmdb, _item());
    expect(tmdb.asked, isEmpty);
  });

  test('it never throws', () async {
    final tmdb = StandInTmdb(listed: [film(7)]);
    await _told(tmdb, _item(), says: () => throw StateError('no manifest'));
    expect(tmdb.asked, isEmpty);
    tmdb.status = 500;
    expect(await _told(tmdb, _item()), [film(7)]);
  });
}
