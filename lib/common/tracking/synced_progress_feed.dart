/// The synced feed (plan 3H; Rulings 3H-3, 3H-5, 3H-6, 3H-7 and 3H-8's map):
/// what Trakt holds paused for the person whose token v2 stored, one card a
/// title, each mapped to its TMDB title with its poster, for Home's "Synced
/// from Trakt" row, synced on the idle scheduler while Home shows; and Remove
/// from Trakt.
library;

import 'dart:async';

import 'package:clock/clock.dart';
import 'package:dio/dio.dart' show CancelToken;
import 'package:flutter/foundation.dart'
    show immutable, listEquals, visibleForTesting;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart'
    show
        IdleContext,
        IdlePriority,
        IdleScheduler,
        IdleTask,
        MemoryPressureLevel,
        TmdbKind,
        TmdbTitle,
        titleKeyOf;
import 'package:sky_data/sky_data.dart'
    show
        MetadataCancelled,
        TmdbClient,
        TmdbFailure,
        TmdbRef,
        TrackerEnded,
        TrackerFailure,
        TrackerNotFound,
        TrackerRefused,
        TrackerWrongApp,
        TraktClient,
        TraktPlaybackItem,
        TraktPlaybackKind;
import 'package:skystream/common/background/idle_scheduler_provider.dart'
    show idleSchedulerProvider;
import 'package:skystream/common/data/data_providers.dart'
    show dataReadyProvider;
import 'package:skystream/common/lifecycle/pressure_drop.dart'
    show PressureDrop, PressureDropHolder;
import 'package:skystream/common/metadata/metadata_providers.dart'
    show tmdbClientProvider;
import 'package:skystream/common/tracking/synced_item.dart';
import 'package:skystream/common/tracking/tracker.dart'
    show Tracker, TrackerAccount, TrackerSession;
import 'package:skystream/common/tracking/tracker_sessions.dart'
    show trackerSessionProvider;
import 'package:skystream/common/tracking/trakt_providers.dart'
    show traktClientIdProvider, traktClientProvider;

part 'synced_progress_feed.g.dart';

/// The most cards the feed shows (Ruling 3H-5): the newest titles that map to
/// a TMDB title.
const int kSyncedMaxItems = 20;

/// How long after an attempt ends the next sync waits (Ruling 3H-6): 15
/// minutes, by package:clock. While Home shows, an attempt's end schedules the
/// next at it; a return before it schedules one at the last attempt's end
/// plus it.
const Duration kSyncedFloor = Duration(minutes: 15);

/// The id of the feed's sync on the idle scheduler.
const String kSyncedTaskId = 'tracking.synced-progress';

/// What the synced feed holds (Ruling 3H-5), told apart by type.
///
/// Hand-written values (Ruling 2J-11): equal by kind and every field. No
/// text holds a title, a token, a client id or an address.
@immutable
sealed class SyncedProgressState {
  const SyncedProgressState();
}

/// The data layer isn't ready, or no sync has asked Trakt's session yet.
final class SyncedNotKnown extends SyncedProgressState {
  const SyncedNotKnown();

  @override
  bool operator ==(Object other) => other is SyncedNotKnown;

  @override
  int get hashCode => (SyncedNotKnown).hashCode;

  @override
  String toString() => 'SyncedNotKnown()';
}

/// No row: the build has no client id, nobody is signed in at Trakt, the
/// sign-in has ended, or Trakt refused the last sync.
final class SyncedSignedOut extends SyncedProgressState {
  const SyncedSignedOut();

  @override
  bool operator ==(Object other) => other is SyncedSignedOut;

  @override
  int get hashCode => (SyncedSignedOut).hashCode;

  @override
  String toString() => 'SyncedSignedOut()';
}

/// A token was read, and neither has a list landed nor an attempt failed
/// since the feed was built or last signed out: a reserved row waits.
final class SyncedWaiting extends SyncedProgressState {
  const SyncedWaiting();

  @override
  bool operator ==(Object other) => other is SyncedWaiting;

  @override
  int get hashCode => (SyncedWaiting).hashCode;

  @override
  String toString() => 'SyncedWaiting()';
}

/// The list that landed: [items], newest paused first, at most
/// [kSyncedMaxItems], fetched at [fetchedAt]. It may hold none.
final class SyncedShown extends SyncedProgressState {
  const SyncedShown({required this.items, required this.fetchedAt});

  /// One card a title, newest paused first.
  final List<SyncedItem> items;

  /// When the sync that landed them ended, by package:clock.
  final DateTime fetchedAt;

  @override
  bool operator ==(Object other) =>
      other is SyncedShown &&
      listEquals(other.items, items) &&
      other.fetchedAt == fetchedAt;

  @override
  int get hashCode => Object.hash(Object.hashAll(items), fetchedAt);

  @override
  String toString() =>
      'SyncedShown([${items.join(', ')}], '
      'fetched ${fetchedAt.toIso8601String()})';
}

/// No list has landed, and the last attempt failed: no row. A retry stays
/// here until its list lands.
final class SyncedFailed extends SyncedProgressState {
  const SyncedFailed();

  @override
  bool operator ==(Object other) => other is SyncedFailed;

  @override
  int get hashCode => (SyncedFailed).hashCode;

  @override
  String toString() => 'SyncedFailed()';
}

/// The drop's own state at a critical memory warning (Ruling 3H-6), which
/// `build()` never returns.
final class SyncedDropped extends SyncedProgressState {
  const SyncedDropped();

  @override
  bool operator ==(Object other) => other is SyncedDropped;

  @override
  int get hashCode => (SyncedDropped).hashCode;

  @override
  String toString() => 'SyncedDropped()';
}

/// The synced feed (Rulings 3H-3, 3H-5, 3H-6 and 3H-7): Trakt's playback
/// list for whoever is signed in there, as Home's synced row shows it. The
/// app's, for the session (keep-alive).
///
/// - **No client id** (`TRAKT_CLIENT_ID` empty): [SyncedSignedOut], and
///   nothing more: no session asked, no idle scheduler read, nothing scheduled.
/// - **Before the data layer** (watched): [SyncedNotKnown], reading nothing.
///   Once it is ready, still [SyncedNotKnown], and while Home shows, decided
///   a microtask on, the first sync is scheduled for the first idle moment,
///   at `IdlePriority.normal`, on any link: it is a few kilobytes of Trakt's,
///   and TMDB's answers come mostly from drift (M21). The idle scheduler is
///   read when the feed first schedules.
/// - **Whose list it is** (Ruling 6E-R1): Trakt's [TrackerSession] has the
///   token, renews it and says when it is over. The feed asks it for each
///   request and keeps nothing of it, and hears its changes, whether Home shows
///   or not:
///   - **signed out, or ended:** [signedOut];
///   - **signed in, or standing again:** [syncSoon]. Another sign-in starts
///     with no list: nothing of the last one's stays.
/// - **Its life** (Ruling 3H-6), by Home's feed's pattern (Ruling 3D-16):
///   - **Home shows** while the feed has an active listener, the build's
///     `mounted && !isPaused`: Home's controller's listen alone, so a tab
///     switch, and a page covering Home, leave it.
///   - **The floor:** an attempt is a run that ends of itself: a list
///     landed, a failure, nobody signed in or a refusal, or a run the
///     scheduler gave up at its limit (its context cancelled while Home shows
///     and the feed cut nothing), which is a failure. While Home shows, an
///     attempt's end schedules the next at [kSyncedFloor] from then.
///   - **Leaving** (`ref.onCancel`): the pending sync cancelled and the
///     running one cut, its requests cancelled. A cut sync is no attempt
///     (I4): the floor's clock stays where the last attempt left it, and a
///     [SyncedWaiting] it set stays until a sync lands. What landed stays.
///   - **Coming back** (`ref.onResume`), decided a microtask on, so a read's
///     momentary listen decides nothing: the floor passed since the last
///     attempt, or none made, schedules a sync for the next idle moment;
///     else one at the last attempt's end plus the floor. A signed-out feed
///     comes back the same way, its sync's first step the session's answer.
///   - **Low memory:** at [MemoryPressureLevel.critical] the feed drops now
///     while Home doesn't show it, else once Home is left: [SyncedDropped],
///     then its list, its task and its requests let go, then
///     `ref.invalidateSelf()`. Whatever reaches it next builds it again: no
///     list, and its first sync at the next idle moment once Home shows. A
///     read, or a covered Home's rebuild, builds it while Home is hidden,
///     and Home's return schedules that sync ([PressureDrop]'s priming).
///     `background` keeps it.
///   - **[syncSoon]** waives the floor once.
/// - **A sync**, the idle task's run (Ruling 3H-5):
///   1. it stops, landing nothing, once Home isn't shown, its context reads
///      cancelled or its build is gone, checked before each step;
///   2. it asks Trakt's session for a token: nobody signed in, a sign-in that
///      has ended, or one Trakt refuses is [SyncedSignedOut]; a store that
///      won't hand out the token is a failure; else [SyncedWaiting], unless a
///      list shows or the last attempt failed;
///   3. it asks Trakt's playback list, under a cancel token of its own, which
///      ends its waiting for a token too, but never a renewal;
///   4. one title a film's TMDB id, else its IMDb id, an episode's series'
///      TMDB id, else its series' IMDb id, else its own: newest paused
///      first, each with its newest entry, and every entry's playback id,
///      leaving out the ids this build removed (M11); an entry with no id
///      has no card;
///   5. each title's TMDB title, newest first, until [kSyncedMaxItems]
///      cards are made or twice that many titles looked at (M12): a TMDB id
///      gives its kind's title; else `/find` of the film's or series' IMDb
///      id, then of an episode's own, preferring its kind; none found (an
///      id no `TmdbTitle` holds is none), or a find that fails, no card. A
///      title that comes to a target a newer one holds merges into it;
///   6. each card's poster from TMDB's details, null when that fails;
///   7. [SyncedShown], fetched now, each entry removed meanwhile left out.
///
///   It yields to the app before each TMDB call, and each takes the sync's
///   cancel token, never Trakt's own; a failure keeps a list that shows, else
///   is [SyncedFailed]; a cancel lands nothing. Each failure is logged by its
///   client alone.
/// - **[remove]**, Remove from Trakt (Ruling 3H-7).
/// - **A write after an await** lands only while its build is current and
///   mounted: a build's state lives in a holder the build makes, closed when
///   the build is disposed or dropped, which cancels its requests.
@Riverpod(keepAlive: true)
class SyncedProgressFeed extends _$SyncedProgressFeed
    with PressureDrop<_Feed, SyncedProgressState, SyncedProgressState> {
  /// The current build's feed: none with no client id, or before the data
  /// layer is ready.
  _Feed? get _feed => holder;

  @override
  SyncedProgressState build() {
    holdNone();
    if (ref.watch(traktClientIdProvider).trim().isEmpty) {
      // No client id: nobody can be signed in, and nothing is asked.
      return const SyncedSignedOut();
    }
    final ready = ref.watch(dataReadyProvider);
    if (ready is! AsyncData<void> || ready.isLoading) {
      // The data layer is not ready: nothing is read yet.
      return const SyncedNotKnown();
    }
    final built = ref;
    final session = ref.watch(trackerSessionProvider(Tracker.trakt));
    final feed = _Feed(
      session: session,
      trakt: () => built.read(traktClientProvider),
      tmdb: () => built.read(tmdbClientProvider),
      scheduler: () => built.read(idleSchedulerProvider),
      // Home shows while the feed has an active listener (Ruling 3H-6).
      shown: () => built.mounted && !built.isPaused,
      emit: (next) {
        if (built.mounted) state = next;
      },
    );
    ref.onDispose(feed.close);
    ref.onDispose(session.listen(feed.heard));
    // The low-memory drop: the feed held as this build's, registered on the
    // memory-pressure bus, and its leave at `ref.onCancel` (Ruling 3H-6); its
    // return primed, should this build be made unwatched (Ruling 3G-119).
    holdForDrop(
      feed,
      listenOnce: () => built.container
          .listen<SyncedProgressState>(syncedProgressFeedProvider, (_, _) {})
          .close(),
    );
    ref.onResume(feed.back);
    // Home's first showing is decided as each return is, a microtask on,
    // outside the build, whose frame reads as active: so a read's build alone
    // schedules nothing.
    feed.back();
    return const SyncedNotKnown();
  }

  /// Remove from Trakt (Ruling 3H-7): the person's press on [item]'s card,
  /// confirmed, sent at once.
  ///
  /// It deletes each of the title's playback ids in turn, all of them under one
  /// sign-in and a cancel token of its own, which the build's disposal, a
  /// sign-out and the drop cancel: leaving Home cuts no removal the person
  /// confirmed. The title's ids are those of the item that shows for it as the
  /// deletes begin, newest first, as a sync may have landed a newer paused entry
  /// of it since the card's menu opened, then any of [item]'s own not among them
  /// (Ruling 3H-43). A 2xx, or Trakt's 404 for an entry gone already, is
  /// removed. Once every id is, the title leaves the list that shows, its
  /// `fetchedAt` kept, and it answers true. With nobody signed in, or a sign-in
  /// Trakt refuses, the feed is signed out and it answers false; any other
  /// failure answers false and leaves the title as it was. A second press on a
  /// title being removed answers the first's future. Before the data layer is
  /// ready, or with no client id, it answers false.
  Future<bool> remove(SyncedItem item) =>
      _feed?.remove(item) ?? Future<bool>.value(false);

  /// The floor waived, once (Ruling 3H-6): a sync at the next idle moment
  /// while Home shows, decided a microtask on, else at Home's return. The
  /// waiver stands until an attempt that began after it ends. Before the
  /// data layer is ready, or with no client id, it does nothing. A sign-in at
  /// Trakt needs no call: the feed hears of it.
  void syncSoon() => _feed?.syncSoon();

  /// Nobody is signed in at Trakt any more: [SyncedSignedOut] at once, whatever
  /// is on its way, and nothing of the list that showed is kept.
  /// [SyncedNotKnown] would leave a skeleton in the row's place. The feed hears
  /// of a sign-out by itself.
  void signedOut() => _feed?.signedOut();

  /// The cards the feed holds for its build: none once it has dropped
  /// (Ruling 3H-6), as Home's feed's `debugHeldSections`. For tests only.
  @visibleForTesting
  int get debugHeldItems => _feed?.heldItems ?? 0;

  /// The drop's own state (Ruling 3H-6), which [PressureDrop] sets at a
  /// critical warning: at once while Home doesn't show the feed, else once
  /// Home is left, when [_Feed.leave] has cut its sync; `background`, no sign
  /// the process goes, keeps it. The drop, in 3D's three steps:
  /// 1. the drop's own state, [SyncedDropped], which `build()` never returns;
  /// 2. the feed's references let go: its list, its task, and the requests of
  ///    its syncs and removes, cancelled;
  /// 3. `ref.invalidateSelf()`, which on a paused provider runs its disposers
  ///    and schedules no rebuild, so the element keeps only that state until
  ///    something builds it again: a watcher's return, a read, or a covered
  ///    Home's rebuild, the last two while nothing watches it, which
  ///    [PressureDrop]'s priming covers.
  @override
  SyncedProgressState get droppedState => const SyncedDropped();
}

/// The feed of one build of [SyncedProgressFeed], from the build that found
/// the data layer ready until it is disposed ([close]).
///
/// It reads each provider it needs through what the build gave it, at its
/// use and only while open, so it keeps no client; whether Home shows it reads
/// through `shown`; each state it makes goes out through `emit`, which lands
/// only while its build is current and mounted. Its life (Ruling 3H-6): [back],
/// [leave], [syncSoon], [heard] and [drop]; its low-memory drop is
/// [PressureDrop]'s.
final class _Feed extends PressureDropHolder {
  _Feed({
    required TrackerSession session,
    required TraktClient Function() trakt,
    required TmdbClient Function() tmdb,
    required IdleScheduler Function() scheduler,
    required bool Function() shown,
    required void Function(SyncedProgressState next) emit,
  }) : _session = session,
       _signIn = session.signIn,
       _trakt = trakt,
       _tmdb = tmdb,
       _readScheduler = scheduler,
       _isShown = shown,
       _emitted = emit;

  /// Trakt's sign-in, and the number of the one the feed last heard of.
  final TrackerSession _session;
  int _signIn;
  final TraktClient Function() _trakt;
  final TmdbClient Function() _tmdb;
  final IdleScheduler Function() _readScheduler;
  final bool Function() _isShown;
  final void Function(SyncedProgressState next) _emitted;

  /// The idle scheduler, read when the feed first schedules (Ruling 3H-6).
  IdleScheduler? _scheduler;

  /// What the feed shows: what it last gave.
  SyncedProgressState _state = const SyncedNotKnown();

  /// Every playback id this build's removes deleted or found gone (Ruling
  /// 3H-7; M11): a landing leaves their entries out.
  final Set<int> _removed = {};

  /// The removes that run, by their title's target.
  final Map<String, Future<bool>> _removing = {};

  /// The syncs that run, and the cancel tokens of the removes that run.
  final Set<_Run> _runs = {};
  final Set<CancelToken> _removes = {};

  /// When the last attempt ended (Ruling 3H-6): null before the first. A
  /// sync cut by leaving Home is no attempt, and leaves it.
  DateTime? _lastEnded;

  /// [syncSoon]'s calls, and the most of them any attempt that ended had
  /// seen when it began: while more were asked, the floor is waived.
  int _soonAsked = 0;
  int _soonAnswered = 0;

  /// One more at each return, so that a return a later one overtook decides
  /// nothing.
  int _returns = 0;

  bool _closed = false;

  /// Whether it is closed: its build disposed, or the feed dropped.
  @override
  bool get closed => _closed;

  /// Whether Home shows this open feed.
  bool get shown => !_closed && _isShown();

  /// Whether something watches the feed, for the drop: Home shows it
  /// ([shown]).
  @override
  bool get watched => shown;

  /// The cards of the list it shows: none when no list shows.
  int get heldItems => switch (_state) {
    SyncedShown(:final items) => items.length,
    _ => 0,
  };

  bool get _soon => _soonAsked > _soonAnswered;

  /// Ends with its build: the requests of its syncs and removes cancelled,
  /// and nothing it makes lands after.
  void close() {
    _closed = true;
    for (final run in _runs) {
      run.cancel.cancel();
    }
    for (final cancel in _removes) {
      cancel.cancel();
    }
    _removes.clear();
  }

  // -- Its life (Ruling 3H-6) ------------------------------------------------

  /// Home shows, at its first showing after the build or at a return
  /// (`ref.onResume`, at a pop's start or the tab's return): decided a
  /// microtask on, so that a read, whose momentary listen resumes and cancels
  /// the feed within one call, decides nothing, and a later return overtakes
  /// it. It touches neither `ref` nor `state`.
  void back() {
    if (_closed) return;
    final at = ++_returns;
    scheduleMicrotask(() {
      if (at == _returns && shown) _resume();
    });
  }

  /// Home's return, or first showing: the floor passed since the last
  /// attempt ended, none ended, or the floor waived, a sync at the next idle
  /// moment; else one at the last attempt's end plus the floor.
  void _resume() {
    final last = _lastEnded;
    if (_soon ||
        last == null ||
        !clock.now().isBefore(last.add(kSyncedFloor))) {
      _schedule(null);
    } else {
      _schedule(last.add(kSyncedFloor));
    }
  }

  /// Home was left (`ref.onCancel`): the pending sync cancelled and the
  /// running one cut, its requests cancelled, so nothing of the feed's holds
  /// the scheduler or the network while another screen shows. A cut sync is
  /// no attempt (I4). What landed stays, and a remove the person confirmed
  /// runs on (Ruling 3H-7). It touches neither `ref` nor `state`.
  @override
  void leave() => _cut();

  void _cut() {
    _scheduler?.cancel(kSyncedTaskId);
    for (final run in _runs) {
      run
        ..cut = true
        ..cancel.cancel();
    }
  }

  /// [SyncedProgressFeed.syncSoon]: the floor waived until an attempt that
  /// began after it ends, and while Home shows a sync at the next idle
  /// moment, decided a microtask on as a return is.
  void syncSoon() {
    if (_closed) return;
    _soonAsked++;
    back();
  }

  /// Trakt's sign-in has changed (Ruling 6E-R1): over, and the row goes; there,
  /// and it is asked, unless a sync that asks is on its way or a list of this
  /// very sign-in shows. It touches no `ref`.
  void heard() {
    if (_closed) return;
    final another = _session.signIn != _signIn;
    _signIn = _session.signIn;
    final account = _session.account;
    if (another ||
        account == TrackerAccount.notConnected ||
        account == TrackerAccount.ended) {
      signedOut();
    }
    if (account == TrackerAccount.connected &&
        _state is! SyncedShown &&
        _runs.every((run) => run.cut)) {
      syncSoon();
    }
  }

  /// [SyncedProgressFeed.signedOut]: what is on its way is cut, a removal too,
  /// and lands nothing; no row, and the floor's clock set to now, as at an
  /// attempt's end.
  void signedOut() {
    if (_closed) return;
    _cut();
    for (final cancel in _removes) {
      cancel.cancel();
    }
    _removed.clear();
    _emit(const SyncedSignedOut());
    _next();
  }

  /// The drop's second step (Ruling 3H-6): closed, its requests cancelled
  /// and its task cancelled, and its own references let go: the list it
  /// shows, the ids its removes deleted and the floor's clock.
  @override
  void drop() {
    close();
    _scheduler?.cancel(kSyncedTaskId);
    _state = const SyncedNotKnown();
    _removed.clear();
    _removing.clear();
    _runs.clear();
    _lastEnded = null;
  }

  void _schedule(DateTime? notBefore) {
    (_scheduler ??= _readScheduler()).schedule(
      IdleTask(
        id: kSyncedTaskId,
        run: _sync,
        priority: IdlePriority.normal,
        notBefore: notBefore,
      ),
    );
  }

  /// [run]'s end as an attempt (Ruling 3H-6): the floor's clock set to now,
  /// a waiver asked before [run] began answered, and while Home shows the
  /// next sync at [kSyncedFloor] from now, or at the next idle moment while a
  /// later waiver stands.
  void _ended(_Run run) {
    if (run.soonAsked > _soonAnswered) _soonAnswered = run.soonAsked;
    _next();
  }

  /// The floor's clock set to now, and while Home shows the next sync at
  /// [kSyncedFloor] from now, or at the next idle moment while a waiver stands.
  void _next() {
    final now = _lastEnded = clock.now();
    if (shown) _schedule(_soon ? null : now.add(kSyncedFloor));
  }

  /// Whether [run]'s end is an attempt's: its build open, Home shown, and
  /// the feed having cut nothing. A run that stops so, its context
  /// cancelled, is one the scheduler gave up (I4).
  bool _counts(_Run run) => !_closed && !run.cut && _isShown();

  /// [run] stopped, landing nothing: a failed attempt when it [_counts],
  /// else none.
  void _stopped(_Run run) {
    if (_counts(run)) _failed(run);
  }

  /// A failed attempt: a list that shows kept, else [SyncedFailed].
  void _failed(_Run run) {
    if (_state is! SyncedShown) _emit(const SyncedFailed());
    _ended(run);
  }

  void _emit(SyncedProgressState next) {
    if (_closed) return;
    _state = next;
    _emitted(next);
  }

  /// No row, and the attempt ended.
  void _signedOut(_Run run) {
    _emit(const SyncedSignedOut());
    _ended(run);
  }

  // -- A sync (Ruling 3H-5) --------------------------------------------------

  /// One sync, the idle task's run, as the class says. It goes on while its
  /// build is open, Home shows, leaving Home hasn't cut it and its context
  /// isn't cancelled; once it may not, it stops at its next step, landing
  /// nothing, a failed attempt only when the scheduler gave it up ([_counts]).
  Future<void> _sync(IdleContext context) async {
    final run = _Run(soonAsked: _soonAsked);
    _runs.add(run);
    bool goOn() => !_closed && !run.cut && _isShown() && !context.isCancelled;
    try {
      if (!goOn()) return _stopped(run);
      try {
        final entries = await _session.call((access) async {
          if (!goOn()) throw const _Stopped();
          if (_state is! SyncedShown && _state is! SyncedFailed) {
            _emit(const SyncedWaiting());
          }
          return _trakt().playback(
            token: access.token,
            cancelToken: run.cancel,
          );
        }, cancelToken: run.cancel);
        if (!goOn()) return _stopped(run);
        final cards = await _cardsOf(
          _titlesOf(entries),
          context,
          run.cancel,
          goOn,
        );
        for (final card in cards) {
          await _step(context, goOn);
          try {
            final details = await _tmdb().details(
              card.target.kind,
              card.target.id,
              cancelToken: run.cancel,
            );
            card.posterUrl = details.posterUrl;
          } on TmdbFailure {
            // No poster: the card stays.
          }
          if (!goOn()) return _stopped(run);
        }
        _emit(SyncedShown(items: _itemsOf(cards), fetchedAt: clock.now()));
        _ended(run);
      } on _Stopped {
        // Home was left, the build is gone, or the run's context reads
        // cancelled: a failed attempt only when the scheduler gave it up.
        _stopped(run);
      } on MetadataCancelled {
        // Cut while it waited for the token or for an answer.
        _stopped(run);
      } on TrackerFailure catch (failure) {
        if (!_counts(run)) return;
        switch (failure) {
          case TrackerRefused() || TrackerEnded() || TrackerWrongApp():
            _signedOut(run);
          default:
            _failed(run);
        }
      }
    } finally {
      _runs.remove(run);
    }
  }

  /// Lets the app go first before a TMDB call, then stops the sync when it
  /// may not go on.
  Future<void> _step(IdleContext context, bool Function() goOn) async {
    await context.yieldNow();
    if (!goOn()) throw const _Stopped();
  }

  /// Step 4: [entries] as titles, newest paused first, each with its
  /// entries newest first; an entry this build removed, or with no id, left
  /// out. Entries paused at one time keep Trakt's order.
  List<_Title> _titlesOf(List<TraktPlaybackItem> entries) {
    final titles = <String, _Title>{};
    for (final entry in _newestFirst([
      for (final entry in entries)
        if (!_removed.contains(entry.playbackId)) entry,
    ])) {
      final key = _titleKeyOf(entry);
      if (key != null) (titles[key] ??= _Title()).entries.add(entry);
    }
    return titles.values.toList();
  }

  /// Step 5: the titles' cards, newest first, until [kSyncedMaxItems] are
  /// made or twice that many titles have been looked at (M12), so a title
  /// with no TMDB title, or one that merges, leaves no gap an older title
  /// could fill.
  Future<List<_Card>> _cardsOf(
    List<_Title> titles,
    IdleContext context,
    CancelToken cancel,
    bool Function() goOn,
  ) async {
    final cards = <String, _Card>{};
    var looked = 0;
    for (final title in titles) {
      if (cards.length >= kSyncedMaxItems || looked >= 2 * kSyncedMaxItems) {
        break;
      }
      looked++;
      final target = await _targetOf(title, context, cancel, goOn);
      if (target == null) continue;
      final card = cards[_keyOf(target)];
      if (card == null) {
        cards[_keyOf(target)] = _Card(
          target,
          title.newest.title,
          title.entries,
        );
      } else {
        // A newer title holds this target: one card, the newer's.
        card.entries.addAll(title.entries);
      }
    }
    return cards.values.toList();
  }

  /// [title]'s TMDB title: of its TMDB id, else of `/find`'s answer for its
  /// film's or series' IMDb id, then for an episode's own, preferring its
  /// kind. Null when it has neither, `/find` places none, or a find fails.
  /// An id `/find` names that no `TmdbTitle` holds, as no page or history
  /// key does (`titleKeyOf`), places nothing.
  Future<TmdbTitle?> _targetOf(
    _Title title,
    IdleContext context,
    CancelToken cancel,
    bool Function() goOn,
  ) async {
    final entry = title.newest;
    final film = entry.kind == TraktPlaybackKind.movie;
    final kind = film ? TmdbKind.movie : TmdbKind.tv;
    if (entry.tmdbId case final id?) {
      return TmdbTitle(kind, id, name: entry.title);
    }
    for (final imdbId in [entry.imdbId, if (!film) entry.episodeImdbId]) {
      if (imdbId == null) continue;
      await _step(context, goOn);
      final TmdbRef? found;
      try {
        found = await _tmdb().find(imdbId, prefer: kind, cancelToken: cancel);
      } on TmdbFailure {
        return null;
      }
      if (!goOn()) throw const _Stopped();
      if (found != null) {
        final target = TmdbTitle(found.kind, found.id, name: entry.title);
        if (titleKeyOf(target) != null) return target;
      }
    }
    return null;
  }

  /// Step 7: [cards] as items, newest paused first, each entry removed since
  /// its list was read left out, and a card left with none dropped.
  List<SyncedItem> _itemsOf(List<_Card> cards) {
    final items = <SyncedItem>[];
    for (final card in cards) {
      final entries = _newestFirst([
        for (final entry in card.entries)
          if (!_removed.contains(entry.playbackId)) entry,
      ]);
      if (entries.isEmpty) continue;
      final newest = entries.first;
      items.add(
        SyncedItem(
          target: card.target,
          title: card.title,
          playbackIds: List.unmodifiable([
            for (final entry in entries) entry.playbackId,
          ]),
          posterUrl: card.posterUrl,
          progress: newest.progress / 100,
          season: newest.season,
          episode: newest.episode,
          imdbId: newest.imdbId,
          pausedAt: newest.pausedAt,
        ),
      );
    }
    final order = [for (var i = 0; i < items.length; i++) i]
      ..sort((a, b) {
        final newer = items[b].pausedAt.compareTo(items[a].pausedAt);
        return newer != 0 ? newer : a.compareTo(b);
      });
    return List.unmodifiable([for (final i in order) items[i]]);
  }

  // -- Remove from Trakt (Ruling 3H-7) ---------------------------------------

  /// [SyncedProgressFeed.remove]: a second press on a title being removed
  /// answers the first's future.
  Future<bool> remove(SyncedItem item) {
    final key = _keyOf(item.target);
    final running = _removing[key];
    if (running != null) return running;
    final removing = _removeAll(item);
    _removing[key] = removing;
    removing.whenComplete(() {
      if (identical(_removing[key], removing)) _removing.remove(key);
    }).ignore();
    return removing;
  }

  Future<bool> _removeAll(SyncedItem item) async {
    if (_closed) return false;
    final cancel = CancelToken();
    _removes.add(cancel);
    // The entries gone by now: a second round, with a renewed token, goes on
    // where the first was refused.
    final gone = <int>{};
    try {
      final removed = await _session.call(
        (access) => _removeWith(access.token, item, cancel, gone),
        cancelToken: cancel,
      );
      if (removed) _takeOut(item);
      return removed;
    } on TrackerFailure catch (failure) {
      // Not when it was cancelled: another sign-in's list may show by now.
      if (!cancel.isCancelled &&
          (failure is TrackerRefused || failure is TrackerEnded)) {
        _emit(const SyncedSignedOut());
      }
      return false;
    } on MetadataCancelled {
      return false;
    } finally {
      _removes.remove(cancel);
    }
  }

  /// Deletes [item]'s title's ids (Ruling 3H-43; the final review's m1): the
  /// shown item's for it, newest first, as a sync may have landed a newer paused
  /// entry of it since the card's menu opened; then the card's own not among
  /// them. Those that are [gone] by now are left out, each it deletes among them
  /// afterwards.
  Future<bool> _removeWith(
    String token,
    SyncedItem item,
    CancelToken cancel,
    Set<int> gone,
  ) async {
    final key = _keyOf(item.target);
    final shown = <int>[
      if (_state case SyncedShown(:final items))
        for (final other in items)
          if (_keyOf(other.target) == key) ...other.playbackIds,
    ];
    final ids = [
      ...shown,
      for (final id in item.playbackIds)
        if (!shown.contains(id)) id,
    ];
    for (final id in ids) {
      if (gone.contains(id)) continue;
      if (_closed) return false;
      try {
        await _trakt().removePlayback(id, token: token, cancelToken: cancel);
      } on TrackerNotFound {
        // Gone already, from another device: removed all the same.
      }
      gone.add(id);
      _removed.add(id);
    }
    return true;
  }

  /// [item]'s title leaves the list that shows.
  void _takeOut(SyncedItem item) {
    if (_state case SyncedShown(:final items, :final fetchedAt)) {
      final key = _keyOf(item.target);
      final left = [
        for (final shown in items)
          if (_keyOf(shown.target) != key) shown,
      ];
      if (left.length != items.length) {
        _emit(
          SyncedShown(items: List.unmodifiable(left), fetchedAt: fetchedAt),
        );
      }
    }
  }
}

/// One title of a sync's list (Ruling 3H-5, step 4): its entries, newest
/// paused first.
final class _Title {
  final List<TraktPlaybackItem> entries = [];

  TraktPlaybackItem get newest => entries.first;
}

/// One card a sync makes (steps 5 and 6): its TMDB title, Trakt's title for
/// it, every entry of the titles that came to it, and its poster.
final class _Card {
  _Card(this.target, this.title, List<TraktPlaybackItem> entries)
    : entries = [...entries];

  final TmdbTitle target;
  final String title;
  final List<TraktPlaybackItem> entries;
  String? posterUrl;
}

/// One sync's run (Ruling 3H-6): the [syncSoon] calls asked before it began,
/// its own cancel token, and whether leaving Home cut it.
final class _Run {
  _Run({required this.soonAsked});

  /// [_Feed.syncSoon]'s calls before it began: its end answers them.
  final int soonAsked;

  /// Its requests' token, which leaving Home, the build's disposal and the
  /// drop cancel.
  final CancelToken cancel = CancelToken();

  /// Whether leaving Home cut it: its end is no attempt then (I4).
  bool cut = false;
}

/// A sync that may not go on (Ruling 3H-5, step 1): it lands nothing.
final class _Stopped implements Exception {
  const _Stopped();
}

/// [entry]'s title (Ruling 3H-5, step 4): a film by its TMDB id, else its
/// IMDb id; an episode by its series' TMDB id, else its series' IMDb id,
/// else its own IMDb id. Null when it has none of these.
String? _titleKeyOf(TraktPlaybackItem entry) {
  final kind = entry.kind.name;
  if (entry.tmdbId case final id?) return '$kind:tmdb:$id';
  if (entry.imdbId case final id?) return '$kind:imdb:$id';
  if (entry.kind == TraktPlaybackKind.episode) {
    if (entry.episodeImdbId case final id?) return 'episode-own:imdb:$id';
  }
  return null;
}

/// A target's key, its name aside: its history key, `tmdb:<kind>:<id>`, as
/// Continue watching keys its rows; or, for an id no key holds, which no
/// card's target has, its kind and id.
String _keyOf(TmdbTitle target) =>
    titleKeyOf(target) ?? '${target.kind.name}:${target.id}';

/// [entries], newest paused first: those paused at one time in the order
/// given. A new list.
List<TraktPlaybackItem> _newestFirst(List<TraktPlaybackItem> entries) {
  final order = [for (var i = 0; i < entries.length; i++) i]
    ..sort((a, b) {
      final newer = entries[b].pausedAt.compareTo(entries[a].pausedAt);
      return newer != 0 ? newer : a.compareTo(b);
    });
  return [for (final i in order) entries[i]];
}
