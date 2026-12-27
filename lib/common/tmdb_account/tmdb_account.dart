/// Somebody's own account at TMDB (batch 2, part B): their watchlist and their ratings
/// there. The sign-in is a [TrackerSession] as the trackers' are; TMDB keeps no
/// progress, so nothing of a play goes there but that a film was watched to its end.
library;

import 'dart:async';
import 'dart:convert' show jsonDecode, jsonEncode;

import 'package:dio/dio.dart' show CancelToken;
import 'package:flutter/foundation.dart' show immutable;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart' show TmdbKind;
import 'package:sky_data/sky_data.dart'
    show
        TmdbAccountClient,
        TmdbFailure,
        TmdbListItem,
        TmdbOffline,
        TmdbPage,
        TmdbRateLimited,
        TmdbRef,
        TmdbTitleState,
        TrackerFailure,
        TrackerNotFound,
        TrackerRefused,
        TrackerSyncStore,
        TrackerUnreadable;
import 'package:skystream/common/data/data_providers.dart'
    show trackerSyncStoreProvider;
import 'package:skystream/common/metadata/metadata_providers.dart'
    show tmdbClientProvider;
import 'package:skystream/common/tracking/tracker.dart';
import 'package:skystream/common/tracking/tracker_clients.dart'
    show tmdbAccountClientProvider;
import 'package:skystream/common/tracking/tracker_sessions.dart'
    show trackerAccountProvider, trackerSessionProvider;
import 'package:skystream/core/logger/app_logger.dart' show talker;

part 'tmdb_account.g.dart';

/// Gives the title of TMDB's that has an IMDb id, one of `prefer`'s kind first.
typedef TmdbFind = Future<TmdbRef?> Function(
  String imdbId, {
  required TmdbKind prefer,
  CancelToken? cancelToken,
});

/// What the app has changed at TMDB, once TMDB has taken it.
@immutable
final class TmdbAccountChange {
  /// [title] is on the watchlist now, or isn't any more.
  const TmdbAccountChange.listed(this.title, {required bool this.isListed})
    : rating = null,
      _isRating = false;

  /// [title] has [rating] now, or none. Whether it has left the watchlist with that is
  /// a change of its own ([TmdbAccount.rate]).
  const TmdbAccountChange.rated(this.title, {required this.rating})
    : isListed = null,
      _isRating = true;

  final TmdbRef title;
  final bool? isListed;
  final double? rating;
  final bool _isRating;

  /// What [before] has become.
  TmdbTitleState on(TmdbTitleState before) => TmdbTitleState(
    isListed: isListed ?? before.isListed,
    rating: _isRating ? rating : before.rating,
  );
}

/// The watchlist and the ratings of whoever is signed in at TMDB, for one sign-in: once
/// somebody has signed out, or somebody else in, nothing goes out through it any more
/// ([TrackerRefused]), and [tmdbAccountProvider] has another one.
///
/// What a method throws is a `TrackerFailure`, or `MetadataCancelled` after a cancel.
/// Changes go out one after another, in the order they were asked for.
///
/// ## A film watched to its end
///
/// It leaves the watchlist ([filmWatched]). Without a network that waits, by the film's
/// number alone and under the id of the account it was watched for: nobody else's list
/// loses it. It is told before the list is read next, or with the next film.
final class TmdbAccount {
  /// The account whose sign-in is [_session]. [_find] gives the title of an IMDb id, and
  /// what waits is kept in [_store].
  TmdbAccount({
    required this._session,
    required this._client,
    required this._find,
    required this._store,
  }) : _signIn = _session.signIn;

  final TrackerSession _session;

  /// The sign-in that this is the account of.
  final int _signIn;
  final TmdbAccountClient Function() _client;
  final TmdbFind _find;
  final TrackerSyncStore _store;

  /// Beside what waits for the trackers, so that it goes where that goes: with Reset
  /// Data, and into no backup.
  static const _waitingKey = 'tmdb-watched-films';

  /// How many films wait at most, the newest.
  static const _mostWaiting = 50;

  /// How long a look at the list waits for them. Each that goes later says so itself
  /// ([changes]).
  static const _patience = Duration(seconds: 3);

  /// When the app looks whether a rated title has left the list, each time after the
  /// last.
  static const _looks = [Duration(seconds: 2), Duration(seconds: 8)];

  final _changes = StreamController<TmdbAccountChange>.broadcast();
  Future<void> _last = Future.value();

  /// What the app changes there, from now on.
  Stream<TmdbAccountChange> get changes => _changes.stream;

  /// The next look at each title that was rated a moment ago.
  final _looking = <TmdbRef, Timer>{};

  /// Nobody hears of a change any more. What is on its way goes on.
  void close() {
    for (final look in _looking.values) {
      look.cancel();
    }
    _looking.clear();
    unawaited(_changes.close());
  }

  // -- Reading -----------------------------------------------------------------

  /// Page [page] of the watchlist, its films and its series, each as they were added,
  /// the newest first. Null for a kind that isn't [wanted].
  Future<Map<TmdbKind, TmdbPage<TmdbListItem>>> watchlist({
    int page = 1,
    Set<TmdbKind> wanted = const {TmdbKind.movie, TmdbKind.tv},
    CancelToken? cancelToken,
  }) async {
    if (_waiting().isNotEmpty) {
      await _inTurn(_tellWaiting).timeout(_patience, onTimeout: () {});
    }
    return _asked((session, account) async {
      final pages = await Future.wait([
        for (final kind in wanted)
          _client()
              .watchlist(
                kind,
                session: session,
                account: account,
                page: page,
                cancelToken: cancelToken,
              )
              .then((page) => MapEntry(kind, page)),
      ]);
      return Map.fromEntries(pages);
    }, cancelToken: cancelToken);
  }

  /// Which title of TMDB's has the IMDb id [imdbId], one of [prefer]'s kind if several
  /// have, or null when TMDB knows none. It fails with a `TmdbFailure`.
  Future<TmdbRef?> titleOf(
    String imdbId, {
    required TmdbKind prefer,
    CancelToken? cancelToken,
  }) => _find(imdbId, prefer: prefer, cancelToken: cancelToken);

  /// What they say of [title].
  Future<TmdbTitleState> stateOf(TmdbRef title, {CancelToken? cancelToken}) =>
      _call(
        (access) => _client().stateOf(
          title,
          session: access.token,
          cancelToken: cancelToken,
        ),
        cancelToken: cancelToken,
      );

  /// Learns whose the sign-in is.
  Future<void> learnOwner() => _session.learnOwner(
    (access) => _client().accountId(session: access.token),
    // What waits has its owner's id beside it.
    claim: (_) async => true,
  );

  // -- Changing ----------------------------------------------------------------

  /// Puts [title] on the watchlist, or takes it off.
  Future<void> setListed(TmdbRef title, {required bool isListed}) =>
      _inTurn(() async {
        // One that was watched before and still waits must not go after this.
        if (isListed) await _tellWaiting();
        await _putOn(title, isListed: isListed);
      });

  /// Rates [title] with [stars], from 1 to 10.
  ///
  /// TMDB then takes it off the watchlist, unless somebody has turned that off there, but
  /// only up to a second after it has answered (seen in December 2026). So the app looks a
  /// little later, and tells it then.
  Future<void> rate(TmdbRef title, int stars) => _inTurn(() async {
    await _call(
      (access) => _client().rate(title, stars, session: access.token),
    );
    _say(TmdbAccountChange.rated(title, rating: stars.toDouble()));
    _lookLater(title);
  });

  /// Looks after a while whether [title] has left the watchlist, and once more if it
  /// hasn't.
  void _lookLater(TmdbRef title, [int look = 0]) {
    _looking.remove(title)?.cancel();
    if (_changes.isClosed || look == _looks.length) return;
    _looking[title] = Timer(_looks[look], () {
      _looking.remove(title);
      unawaited(
        _inTurn(() async {
          if (_changes.isClosed) return;
          try {
            if (!(await stateOf(title)).isListed) {
              return _say(TmdbAccountChange.listed(title, isListed: false));
            }
          } on TrackerFailure {
            // The next look may bring it.
          }
          _lookLater(title, look + 1);
        }),
      );
    });
  }

  /// Takes the rating of [title] back.
  Future<void> removeRating(TmdbRef title) => _inTurn(() async {
    await _call(
      (access) => _client().removeRating(title, session: access.token),
    );
    _say(TmdbAccountChange.rated(title, rating: null));
  });

  Future<void> _putOn(TmdbRef title, {required bool isListed}) async {
    // What somebody says now is newer than what became of a rating.
    _looking.remove(title)?.cancel();
    await _asked(
      (session, account) => _client().setListed(
        title,
        isListed: isListed,
        session: session,
        account: account,
      ),
    );
    _say(TmdbAccountChange.listed(title, isListed: isListed));
  }

  // -- A film watched to its end -----------------------------------------------

  /// Takes a film that was watched to its end off the watchlist: [film] is its number at
  /// TMDB, or its IMDb id. It never throws, and nobody has to wait for it.
  Future<void> filmWatched(String film) => _inTurn(() async {
    if (!_isSignedIn) return;
    await _keepWaiting({..._waiting()..remove(film), film});
    await _tellWaiting(film);
  });

  /// Forgets what waits, when somebody signs out.
  Future<void> forgetWaiting() =>
      _inTurn(() => _store.write(_service, _waitingKey, null));

  static const String _service = TrackerSyncStore.outboxService;

  /// Whether the sign-in that this was made for is still the one in force.
  bool get _isCurrent => _session.signIn == _signIn;

  bool get _isSignedIn => switch (_session.account) {
    TrackerAccount.connected || TrackerAccount.stuck => _isCurrent,
    TrackerAccount.unknown ||
    TrackerAccount.notConnected ||
    TrackerAccount.ended => false,
  };

  /// The films that wait for whoever is signed in.
  Set<String> _waiting() {
    final owner = _session.owner;
    if (owner == null || !_isCurrent || !_store.isWarm) return {};
    try {
      return switch (jsonDecode(_store.peek(_service, _waitingKey) ?? '{}')) {
        {'owner': final String whose, 'films': final List<Object?> films}
            when whose == owner =>
          films.whereType<String>().toSet(),
        _ => {},
      };
    } on FormatException {
      return {};
    }
  }

  /// Keeps [films] for the next time. While nobody knows whose the sign-in is, they
  /// are kept for nobody.
  Future<void> _keepWaiting(Set<String> films) async {
    final owner = _session.owner;
    if (owner == null || !_isSignedIn) return;
    final newest = films.skip(
      films.length > _mostWaiting ? films.length - _mostWaiting : 0,
    );
    try {
      await _store.write(
        _service,
        _waitingKey,
        films.isEmpty
            ? null
            : jsonEncode({'owner': owner, 'films': newest.toList()}),
      );
    } on Object catch (error) {
      talker.warning(
        '${TitleAccount.tmdb.title}: a watched film could not be kept '
        '(${error.runtimeType})',
      );
    }
  }

  /// Takes the films that wait, and [film], off the watchlist, as far as TMDB answers.
  Future<void> _tellWaiting([String? film]) async {
    final waiting = {..._waiting(), ?film};
    if (waiting.isEmpty) return;
    final left = {...waiting};
    try {
      for (final each in waiting) {
        await _takeOff(each);
        left.remove(each);
      }
    } on Object catch (error) {
      if (error is! TrackerFailure && error is! TmdbFailure) {
        talker.warning(
          '${TitleAccount.tmdb.title}: a watched film could not be taken off '
          '(${error.runtimeType})',
        );
      }
    }
    if (_waiting().isNotEmpty) await _keepWaiting(left);
  }

  /// Takes [film] off the watchlist. One that TMDB doesn't know, or that is no film
  /// there, is done.
  Future<void> _takeOff(String film) async {
    var id = int.tryParse(film);
    if (id == null) {
      try {
        final found = await _find(film, prefer: TmdbKind.movie);
        if (found?.kind == TmdbKind.movie) id = found!.id;
      } on TmdbFailure catch (failure) {
        if (failure is TmdbOffline || failure is TmdbRateLimited) rethrow;
        // No key, or an answer nobody can read: it stays on the list.
      }
      if (id == null) return;
    }
    try {
      await _putOn(TmdbRef(TmdbKind.movie, id), isListed: false);
    } on TrackerUnreadable {
      // The client has logged its kind.
    } on TrackerNotFound {
      // As above.
    }
  }

  // -- Support -----------------------------------------------------------------

  /// Runs [send] with the session, under the sign-in that this is of and no other.
  Future<T> _call<T>(
    Future<T> Function(TrackerAccess access) send, {
    CancelToken? cancelToken,
  }) async {
    if (!_isCurrent) throw const TrackerRefused();
    return _session.call(send, cancelToken: cancelToken);
  }

  /// Runs [send] with the session and the account's id, which TMDB wants in the address
  /// of the watchlist.
  Future<T> _asked<T>(
    Future<T> Function(String session, String account) send, {
    CancelToken? cancelToken,
  }) => _call((access) async {
    final account =
        _session.owner ??
        await _client().accountId(
          session: access.token,
          cancelToken: cancelToken,
        );
    return send(access.token, account);
  }, cancelToken: cancelToken);

  void _say(TmdbAccountChange change) {
    if (!_changes.isClosed) _changes.add(change);
  }

  /// Runs [job] once every one before it is over, whatever became of it.
  Future<void> _inTurn(Future<void> Function() job) {
    final done = _last.then((_) => job());
    _last = done.then<void>((_) {}, onError: (_) {});
    return done;
  }
}

/// The number of the sign-in at TMDB that is in force ([TrackerSession.signIn]).
@Riverpod(keepAlive: true)
int tmdbSignIn(Ref ref) {
  final session = ref.watch(trackerSessionProvider(TitleAccount.tmdb));
  ref.onDispose(session.listen(ref.invalidateSelf));
  return session.signIn;
}

/// The account of whoever is signed in at TMDB, another one for each sign-in. So whoever
/// watches it lets go of what it read for the last one, also when nobody looked while one
/// person signed out and another in.
@Riverpod(keepAlive: true)
TmdbAccount tmdbAccount(Ref ref) {
  ref.watch(tmdbSignInProvider);
  final account = TmdbAccount(
    session: ref.watch(trackerSessionProvider(TitleAccount.tmdb)),
    client: () => ref.read(tmdbAccountClientProvider),
    find: (imdbId, {required prefer, cancelToken}) => ref
        .read(tmdbClientProvider)
        .find(imdbId, prefer: prefer, cancelToken: cancelToken),
    store: ref.watch(trackerSyncStoreProvider),
  );
  ref.onDispose(account.close);
  return account;
}

/// [tmdbAccountProvider]'s while somebody is signed in, else null: with nobody there the
/// app shows nothing of it, and asks TMDB nothing.
@Riverpod(keepAlive: true)
TmdbAccount? signedInTmdbAccount(Ref ref) =>
    switch (ref.watch(trackerAccountProvider(TitleAccount.tmdb))) {
      TrackerAccount.connected ||
      TrackerAccount.stuck => ref.watch(tmdbAccountProvider),
      TrackerAccount.unknown ||
      TrackerAccount.notConnected ||
      TrackerAccount.ended => null,
    };
