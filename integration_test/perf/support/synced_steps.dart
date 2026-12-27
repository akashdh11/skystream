/// The synced row's perf steps (plan 3H, Task 3H-8; Ruling 3H-15): Trakt's
/// stand-in holding a playback list, TMDB's stand-in with a made-up key and a
/// poster server of its own, served from the suite's own process, and the
/// overrides that put the app on them, so Home's synced row, "Synced from
/// Trakt", shows over them ([SyncedSteps]). `home_idle_test` and
/// `home_dpad_hold_test` start signed in and wait for the row before they
/// measure; `memory_home_test` starts signed out, and signs in after its
/// `home` step.
///
/// Every value comes by overrides, through `startApp(overrides:)`, so
/// `memory_tour.sh`'s drive, which passes no define, needs no change (HF§4).
/// The stand-ins' token, client id and TMDB key are made-up values, plainly
/// named so: nothing here prints one, and no suite reads the Keychain.
///
/// It waits in real time (`perf_report.dart`), and nothing here pumps,
/// unlike `ExploreSteps.landRows` and Search's focus landing
/// (`SearchSteps._untilFocused`).
// What could not be noted, or stopped, is printed.
// ignore_for_file: avoid_print
library;

import 'dart:async';

import 'package:clock/clock.dart' show clock;
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart' show TestFailure;
import 'package:sky_data/sky_data.dart'
    show SecureKeys, TrackerTokens, TraktEndpoints;
import 'package:sky_test/sky_test.dart'
    show TmdbStandIn, TraktStandIn, TraktStandInEntry, traktStandInEntries;
import 'package:skystream/common/data/data_providers.dart'
    show secureStoreProvider, trackerSyncStoreProvider;
import 'package:skystream/common/tracking/synced_progress_feed.dart'
    show SyncedProgressState, SyncedShown, syncedProgressFeedProvider;
import 'package:skystream/common/tracking/tracker.dart' show Tracker;
import 'package:skystream/common/tracking/tracker_sessions.dart'
    show trackerSessionProvider;
import 'package:skystream/common/tracking/trakt_providers.dart'
    show traktClientIdProvider, traktEndpointsProvider;
import 'package:skystream/features/home/application/home_synced_hint.dart'
    show homeSyncedRowHintProvider;

import '../../support/memory_secure_store.dart';
import '../../support/memory_tracker_sync_store.dart';
import 'poster_server.dart';
import 'tmdb_override.dart';

/// What each line about the clean-up starts with: clear of the memory tour's
/// `PERF_TOUR ` lines, which memory_tour.sh reads, and of HomeSteps'
/// `PERF_HOME` ones.
const _undo = 'PERF_SYNCED';

/// Trakt's stand-in's client id: made up, never a real one.
const _clientId = 'fake-synced-steps-trakt-client';

/// Trakt's stand-in's token: made up, never a real one.
const _token = 'fake-synced-steps-trakt-token';

/// TMDB's stand-in's key: made up, never a real one.
const _tmdbKey = 'fake-synced-steps-tmdb-key';

/// The path of Trakt's playback list.
const _playbackPath = '/sync/playback';

/// The playback id [path] names as an entry of the list,
/// `/sync/playback/<id>`, or null when it names none: the list itself among
/// them.
int? _playbackIdOf(String path) {
  const entry = '$_playbackPath/';
  if (!path.startsWith(entry)) return null;
  final id = path.substring(entry.length);
  return RegExp(r'^[0-9]+$').hasMatch(id) ? int.parse(id) : null;
}

/// The synced row on the app, over servers of its own, for Home's suites
/// (Ruling 3H-15):
///
/// - [serve] starts Trakt's stand-in holding a playback list, TMDB's stand-in
///   with a made-up key and a [PosterServer] of its own; with them, a secure
///   store in memory, holding the stand-in's token unless signed out, and the
///   trackers' marks in memory, which say who is signed in;
/// - [overrides] put the app on them, for `startApp(overrides:)`: none names
///   a provider bootstrap()'s root overrides;
/// - [signIn] signs in through the app's own session, which the feed hears;
/// - [untilShown] waits, weakly, for the row to show (M4);
/// - [playbackRequests] counts the GETs of the list Trakt's stand-in answered;
/// - [deletes] gives the DELETEs of an entry it answered, each with whether
///   it bore the stand-in's token, compared inside (Ruling 3H-40);
/// - [remove] notes Home's synced-row hint false through the app's container,
///   then closes the servers: every suite that serves the steps calls it in
///   the `finally` that removes `HomeSteps`' package (M6);
/// - [close] stops the servers: a suite registers it as a tear-down as soon
///   as it has served them, before the app starts.
///
/// Each wait is bounded and names what it waited for: one that runs out fails
/// with a [TestFailure] that says so, with the feed's state, whose text names
/// no title, address or secret (Ruling 3H-9).
final class SyncedSteps {
  SyncedSteps._(this._trakt, this._tmdb, this._art, this._store, this._marks);

  /// Serves [entries] on Trakt's stand-in, by default
  /// `traktStandInEntries`' 12 films and 12 episodes, paused up to a day
  /// before now: 23 titles with a TMDB title, of which the feed keeps 20.
  /// Beside it, TMDB's stand-in, with its catalogue's films and series, and a
  /// [PosterServer] of the default 50 posters, the row's art on its TMDB
  /// route.
  ///
  /// Somebody is signed in, with the stand-in's token, unless [signedIn] is
  /// false: then the stores hold nothing, and the row shows once [signIn] is
  /// called.
  ///
  /// A server that fails to start fails it, with those already up stopped.
  static Future<SyncedSteps> serve({
    List<TraktStandInEntry>? entries,
    bool signedIn = true,
  }) async {
    TraktStandIn? trakt;
    TmdbStandIn? tmdb;
    try {
      trakt = await TraktStandIn.start(
        clientId: _clientId,
        token: _token,
        entries:
            entries ??
            traktStandInEntries(now: clock.now(), movies: 12, episodes: 12),
      );
      tmdb = await TmdbStandIn.start(key: _tmdbKey);
      final art = await PosterServer.start();
      return SyncedSteps._(
        trakt,
        tmdb,
        art,
        MemorySecureStore({
          if (signedIn) SecureKeys.traktAccessToken: trakt.token,
        }),
        MemoryTrackerSyncStore({
          if (signedIn) (Tracker.trakt.storedName, 'account'): 'connected',
        }),
      );
    } on Object {
      await tmdb?.close();
      await trakt?.close();
      rethrow;
    }
  }

  /// How long [untilShown] waits by default: the row's sync, at the next
  /// idle moment, then its TMDB answers, a title at a time.
  static const Duration shownBound = Duration(seconds: 60);

  /// How long [remove]'s note may take.
  static const Duration _undoBound = Duration(seconds: 10);

  final TraktStandIn _trakt;
  final TmdbStandIn _tmdb;
  final PosterServer _art;

  /// The secure store the app reads the token from: in memory, so no run
  /// reads or writes a keychain or a keystore.
  final MemorySecureStore _store;

  /// The marks the app knows a sign-in by, in memory too, so that no run leaves
  /// one in the app's database.
  final MemoryTrackerSyncStore _marks;

  /// The app's providers on the steps' servers, for `startApp(overrides:)`:
  ///
  /// - **`secureStoreProvider`** and **`trackerSyncStoreProvider`:** the stores
  ///   in memory;
  /// - **`traktClientIdProvider`:** Trakt's stand-in's client id;
  /// - **`traktEndpointsProvider`:** Trakt's stand-in, for the API and for the
  ///   sign-in's addresses alike, so that no request leaves the device;
  /// - **`tmdbClientProvider`:** [tmdbClientOverrideOf]'s, the suites' one
  ///   override of it (plan 3G, Ruling 3G-23): a TMDB client over
  ///   `skyDioProvider`'s client, as the app's, with TMDB's stand-in's
  ///   made-up key and API, and the poster server's
  ///   [PosterServer.tmdbImages] for its art, on the app's memory-pressure
  ///   bus while it lives.
  late final List<Override> overrides = List.unmodifiable([
    secureStoreProvider.overrideWithValue(_store),
    trackerSyncStoreProvider.overrideWithValue(_marks),
    traktClientIdProvider.overrideWithValue(_trakt.clientId),
    traktEndpointsProvider.overrideWithValue(
      TraktEndpoints(api: '${_trakt.api}', auth: '${_trakt.api}'),
    ),
    tmdbClientOverrideOf(_tmdb, art: _art),
  ]);

  /// How many GETs of the playback list Trakt's stand-in has answered, by
  /// its own record of each request it answered, whatever its status: one a
  /// sync that reached Trakt.
  int get playbackRequests => _trakt.requests
      .where(
        (request) => request.method == 'GET' && request.path == _playbackPath,
      )
      .length;

  /// The DELETEs of a playback id, `/sync/playback/<id>`, Trakt's stand-in
  /// has answered, in the order it answered them, whatever their status
  /// (Ruling 3H-40): each with its id, and whether its `authorization`
  /// header was exactly the stand-in's token as a bearer, `Bearer <token>`.
  ///
  /// The token is compared here, as a truth value: the read never holds it,
  /// so a check that fails on it prints none. A DELETE of the list itself,
  /// or another method on an entry's route, is none of them; nor is the
  /// DELETE of an id the stand-in never served, which its server answers
  /// unrecorded.
  List<({int id, bool bearsToken})> get deletes => List.unmodifiable([
    for (final request in _trakt.requests)
      if (request.method == 'DELETE')
        if (_playbackIdOf(request.path) case final id?)
          (
            id: id,
            bearsToken:
                request.headers['authorization'] == 'Bearer ${_trakt.token}',
          ),
  ]);

  /// Signs the app of [container] in, as the trackers' page will: the
  /// stand-in's token goes to Trakt's session, and the feed, which hears of it,
  /// waives the floor for its next sync, at the next idle moment while Home
  /// shows.
  ///
  /// It throws for an app started without [overrides]: the token goes into the
  /// steps' own store, and never into a keychain or a keystore.
  Future<void> signIn(ProviderContainer container) async {
    if (!identical(container.read(secureStoreProvider), _store)) {
      throw StateError("the app isn't on the steps' secure store");
    }
    await container
        .read(trackerSessionProvider(Tracker.trakt))
        .connected(TrackerTokens(access: _trakt.token));
  }

  /// Waits until the synced feed of [container] shows the row, a
  /// [SyncedShown] with items, and gives it: within [within], 60 s unless a
  /// host test shortens it. A row that landed before the wait, as a signed-in
  /// suite's lands while it installs, is given at once.
  ///
  /// It listens weakly (M4), as the shell's listener does
  /// (`current_tab_container.dart`): the feed reads "Home shows" as "the feed
  /// has an active listener" (Ruling 3H-6), and a weak listen is none, so the
  /// listen neither builds the feed nor keeps it active, and never makes a
  /// hidden Home read as shown. It is closed once the wait completes, fails
  /// or times out.
  ///
  /// Call it while Home shows, as each suite does: Home's controller has
  /// built the feed then, and the wait reads its state through the listen at
  /// once. It reads it when an element of the feed exists
  /// (`ProviderContainer.exists`), which is not to say the feed is built: an
  /// earlier weak listen, as a call made before Home showed, leaves an
  /// element it never built, and the read then builds the feed. The feed so
  /// built is not active, and a build alone schedules no sync: the row lands
  /// only once Home shows (Ruling 3H-41).
  ///
  /// At [within] it fails with a [TestFailure] that names the row it waited
  /// for, and the feed's last state, or that none was built.
  Future<SyncedShown> untilShown(
    ProviderContainer container, {
    Duration within = shownBound,
  }) async {
    final shown = Completer<SyncedShown>();
    SyncedProgressState? last;
    void hear(SyncedProgressState state) {
      last = state;
      if (state case SyncedShown(:final items) when items.isNotEmpty) {
        if (!shown.isCompleted) shown.complete(state);
      }
    }

    // Asked before the listen, which makes an element of the feed when none
    // exists. An element is not a built feed: one an earlier weak listen
    // made is built by the read below, which builds nothing only while Home
    // shows, its controller having built the feed (the precondition above).
    final hasElement = container.read(syncedProgressFeedProvider.exists);
    final listen = container.listen<SyncedProgressState>(
      syncedProgressFeedProvider,
      (_, next) => hear(next),
      weak: true,
    );
    try {
      if (hasElement) hear(listen.read());
      return await shown.future.timeout(
        within,
        onTimeout: () => throw TestFailure(
          'Timed out after ${within.inMilliseconds / 1000} s waiting for '
          'the synced row: the synced feed showing its items (SyncedShown '
          'with items). The feed: '
          '${last ?? 'never built, so Home never showed it'}.',
        ),
      );
    } finally {
      listen.close();
    }
  }

  /// Notes Home's synced-row hint false through [container]
  /// (`homeSyncedRowHintProvider`), a fresh install's value, so the next
  /// suite's Home starts with no slot reserved for the row, within 10 s;
  /// then stops the servers ([close]). A suite whose start failed passes no
  /// container: the servers are stopped alone.
  ///
  /// The note holds only until Home's controller next makes a view while the
  /// feed shows items: it notes the hint true again on any such view, and
  /// the feed stays signed in and showing, so a view made after the note
  /// writes true back, as one the uninstall of `HomeSteps.remove` ripples
  /// into would if it landed after this began (Ruling 3H-41). That leaves no
  /// figure wrong:
  /// - a suite without these steps builds the feed signed out at once, with
  ///   no client id, and so reserves nothing, whatever the hint;
  /// - the signed-in suites read their figures after [untilShown];
  /// - the memory check starts from a fresh install (M19).
  ///
  /// It never throws, since a suite calls it in a `finally`, where a throw
  /// would hide the suite's own failure: a note that fails is printed as a
  /// `PERF_SYNCED` line, by its type alone.
  Future<void> remove(ProviderContainer? container) async {
    if (container != null) {
      try {
        await container
            .read(homeSyncedRowHintProvider.notifier)
            .note(false)
            .timeout(_undoBound);
      } on Object catch (error) {
        print(
          '$_undo could not note the synced row unshown '
          '(${error.runtimeType})',
        );
      }
    }
    await close();
  }

  /// Stops the three servers, each whatever came of the others, which drops
  /// their connections and so cannot hang. A server stopped already stops
  /// again with nothing to do, so a suite's tear-down may call it after
  /// [remove]. It never throws: what could not be stopped is printed as a
  /// `PERF_SYNCED` line, by its type alone.
  Future<void> close() async {
    for (final (what, stop) in [
      ("Trakt's stand-in", _trakt.close),
      ("TMDB's stand-in", _tmdb.close),
      ('its art', _art.close),
    ]) {
      try {
        await stop();
      } on Object catch (error) {
        print('$_undo could not stop $what (${error.runtimeType})');
      }
    }
  }
}
