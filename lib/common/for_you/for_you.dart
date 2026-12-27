/// "For you" (batch 2, part E): the titles that a profile is suggested, for Home's
/// row and the page of its "View all", reckoned on the device from what it has
/// watched and bookmarked.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:clock/clock.dart';
import 'package:dio/dio.dart' show CancelToken;
import 'package:flutter/foundation.dart' show listEquals;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart'
    show
        AniListTitle,
        IdleContext,
        IdlePriority,
        IdleScheduler,
        IdleTask,
        ProviderTitle,
        StremioTitle,
        TitleTarget,
        TmdbTitle;
import 'package:sky_data/sky_data.dart'
    show
        AppDatabase,
        ForYouList,
        ForYouStore,
        ForYouTitle,
        HistoryEntry,
        MetadataCancelled,
        PrefKeys,
        TmdbRelated;
import 'package:skystream/common/background/idle_scheduler_provider.dart'
    show idleSchedulerProvider;
import 'package:skystream/common/browse/saved_title_target.dart'
    show savedTitleTarget;
import 'package:skystream/common/data/data_providers.dart';
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show safeStartDecisionProvider;
import 'package:skystream/common/extensions/adult_plugins.dart'
    show adultCheckProvider;
import 'package:skystream/common/extensions/searchable_providers.dart'
    show SearchableProviders, SearchableState, searchableProvidersProvider;
import 'package:skystream/common/extensions/stremio_addon_place.dart'
    show stremioAddonByRef;
import 'package:skystream/common/extensions/stremio_providers.dart'
    show stremioRuntimeProvider;
import 'package:skystream/common/extensions/titles_for_all.dart'
    show addonBringsAdultTitles;
import 'package:skystream/common/for_you/for_you_lookup.dart';
import 'package:skystream/common/for_you/for_you_ranking.dart';
import 'package:skystream/common/for_you/for_you_seeds.dart';
import 'package:skystream/common/lifecycle/pressure_drop.dart'
    show PressureDrop, PressureDropHolder;
import 'package:skystream/common/metadata/metadata_providers.dart'
    show aniListClientProvider, tmdbClientProvider;
import 'package:skystream/common/metadata/tmdb_key.dart' show onTmdbKeyChange;
import 'package:skystream/common/settings/setting_value.dart' show PrefValue;
import 'package:skystream/core/logger/app_logger.dart' show talker;

part 'for_you.g.dart';

/// The reckoning's name on the idle scheduler.
const String kForYouTask = 'for-you.reckon';

/// How long Home has to have been still. The scheduler sees to the first two
/// seconds of it, and the run to the rest.
const int kForYouStillSeconds = 10;
const int _stillAtStart = 2;

/// It is reckoned anew after a day, or once so many of the titles that it is
/// reckoned from are others.
const Duration kForYouDay = Duration(days: 1);
const int kForYouChanges = 3;

/// How long after a look at the profile's titles the next one comes, and how long
/// after a failure TMDB is asked again.
const Duration kForYouLookEvery = Duration(minutes: 15);
const Duration kForYouAfterFailure = Duration(hours: 1);

/// Between two requests, so that a page that somebody opens finds TMDB free.
const Duration _pause = Duration(milliseconds: 250);

/// The most titles that TMDB is asked about, as not every one is found there.
const int _mostLooked = 30;

/// Among how many finished titles, the newest, those are looked for, and how many
/// are left out of what is suggested.
const int _finishedLookedAt = 100;
const int _finishedLeftOut = 5000;

/// Among how many finished titles, the newest, those are looked for that were
/// watched since a list was reckoned.
const int _finishedSince = 50;

/// How long the extensions are waited for, which know what an older title is.
const int _waitForExtensions = 30;

/// The most titles that "Not interested" is kept for.
const int kForYouNotMax = 200;

const PrefValue<bool> forYouShown = PrefValue(PrefKeys.forYou);
const PrefValue<List<String>> forYouNot = PrefValue(PrefKeys.forYouNot);

/// Where the open profile's list is kept.
@Riverpod(keepAlive: true)
ForYouStore forYouStore(Ref ref) =>
    ForYouStore(ref.watch(profileDatabaseProvider));

/// The store of a profile that has a database of its own, for "Clear cache": the
/// first one's list goes with the web's answers, which its database holds.
@Riverpod(keepAlive: true)
ForYouStore? ownForYouStore(Ref ref) {
  final AppDatabase own = ref.watch(profileDatabaseProvider);
  return identical(own, ref.watch(appDatabaseProvider))
      ? null
      : ref.watch(forYouStoreProvider);
}

/// What the open profile is suggested, the best first: null while nobody knows
/// yet, and empty where there is no row. That is so with [forYouShown] off,
/// without a key for TMDB, and for a profile that has watched too little.
///
/// - **It shows what was kept,** without "Not interested"'s titles and, from
///   Home's next return on, without what has been watched or bookmarked since. It
///   is held for the session as Continue watching holds its rows, until memory runs
///   low.
/// - **While Home shows** (its controller is the one that listens) it is reckoned
///   anew when that is due, once Home has been still for [kForYouStillSeconds] and
///   nothing plays. The new list waits until Home has gone ([homeGone]), so that no
///   row comes in or changes under somebody's eyes.
/// - **A reckoning** asks TMDB for one title after the other. Home's leaving ends
///   it, and so does the first failure, and the list stays as it was.
/// - **Titles for adults** (4G-R1): one of an extension that brings them, or hasn't
///   said that it doesn't, is never looked up.
/// - **Once the history is cleared,** a list that came from it is gone at once.
@Riverpod(keepAlive: true)
class ForYou extends _$ForYou
    with PressureDrop<_Row, List<ForYouTitle>?, List<ForYouTitle>?> {
  @override
  List<ForYouTitle>? build() {
    holdNone();
    final ready = ref.watch(dataReadyProvider);
    if (ready is! AsyncData<void> || ready.isLoading) return null;
    if (!ref.watch(forYouShown.current)) return const [];
    onTmdbKeyChange(ref, ref.invalidateSelf);
    if (!ref.read(tmdbClientProvider).hasKey) return const [];

    final built = ref;
    final row = _Row(
      store: ref.watch(forYouStoreProvider),
      watched: () => built.mounted && !built.isPaused,
      scheduler: () => built.read(idleSchedulerProvider),
      // A launch without extensions can't ask them what they bring.
      isOff: () => built.read(safeStartDecisionProvider).skipExtensions,
      look: _back,
      reckon: _run,
    );
    // Heard also while nobody looks, and so not by `ref.listen`.
    final not = ref.container.listen(forYouNot.current, (_, _) => _show(row));
    final emptied = ref
        .watch(historyStoreProvider)
        .watchIsEmpty()
        .listen((isEmpty) => isEmpty ? _forget(row) : null, onError: (_) {});
    ref
      ..onDispose(row.close)
      ..onDispose(not.close)
      ..onDispose(emptied.cancel)
      ..onResume(row.back);
    holdForDrop(
      row,
      listenOnce: () =>
          built.container.listen(forYouProvider, (_, _) {}).close(),
    );
    row.back();
    unawaited(_read(row));
    return null;
  }

  @override
  List<ForYouTitle>? get droppedState => null;

  /// The list, once it is known.
  Future<List<ForYouTitle>> known() async {
    await ref.read(dataReadyProvider.future);
    // Reading it builds it anew first, if it has to be.
    if (state case final known?) return known;
    await holder?.read.future;
    return state ?? const [];
  }

  /// Leaves [title] out from now on, on every device of the profile.
  Future<void> notInterested(TmdbTitle title) {
    final key = ForYouTitle.keyOf(title.kind, title.id);
    return forYouNot.save(
      ref.read,
      [key, ..._not.where((it) => it != key)].take(kForYouNotMax).toList(),
    );
  }

  /// Takes [notInterested] back.
  Future<void> interestedAgain(TmdbTitle title) {
    final key = ForYouTitle.keyOf(title.kind, title.id);
    return forYouNot.save(ref.read, [..._not.where((it) => it != key)]);
  }

  /// Home has gone, and not only out of sight: what was reckoned meanwhile is
  /// there when it comes back.
  void homeGone() {
    final row = holder;
    if (row == null || row.closed || row.next == null) return;
    row
      ..list = row.next
      ..next = null;
    _show(row);
  }

  List<String> get _not => ref.read(forYouNot.current);

  Future<void> _read(_Row row) async {
    try {
      row.list = await row.store.read(now: clock.now());
      await _look(row);
    } on Object catch (error) {
      talker.warning(
        'For you: the list could not be read (${error.runtimeType})',
      );
    }
    row.read.complete();
    _show(row);
  }

  /// Home shows again.
  Future<void> _back(_Row row) async {
    if (!row.read.isCompleted) return;
    try {
      await _look(row);
      _show(row);
    } on Object catch (error) {
      talker.warning(
        'For you: the history could not be read (${error.runtimeType})',
      );
    }
  }

  /// Notes what has been watched and bookmarked since [row]'s list was reckoned,
  /// which left out all that was before.
  Future<void> _look(_Row row) async {
    final list = row.list;
    if (row.closed || list == null || list.titles.isEmpty) return;
    final since = list.reckonedAt.millisecondsSinceEpoch;
    final history = ref.read(historyStoreProvider);
    final finished = await history.finished(limit: _finishedSince);
    if (row.closed) return;
    final seen = ForYouSeen();
    [
      ...finished,
      ...history.peekNewestFirst(),
    ].where((it) => it.updatedAtMs >= since).forEach(seen.addRow);
    ref
        .read(bookmarkStoreProvider)
        .peekAllInLegacyOrder()
        .where((it) => it.addedAtMs >= since)
        .forEach(seen.addBookmark);
    row.seenSince = seen;
  }

  void _show(_Row row) {
    if (row.closed || !row.read.isCompleted || !ref.mounted) return;
    final not = _not.toSet();
    final seen = row.seenSince;
    final titles = List<ForYouTitle>.unmodifiable([
      for (final title in row.list?.titles ?? const <ForYouTitle>[])
        if (!not.contains(title.key) &&
            !(seen?.knows(title.kind, title.id, [title.name]) ?? false))
          title,
    ]);
    if (!listEquals(titles, state)) state = titles;
  }

  /// The history has been cleared: nothing that came from it stays.
  Future<void> _forget(_Row row) async {
    await row.read.future;
    if (row.closed || !((row.next ?? row.list)?.fromHistory ?? false)) return;
    final none = ForYouList(reckonedAt: clock.now(), seeds: const {});
    row
      ..cut()
      ..next = null
      ..list = none
      ..nextLook = null;
    _show(row);
    await _keep(row, none);
    row.back();
  }

  Future<void> _keep(_Row row, ForYouList list) async {
    try {
      await row.store.write(list);
    } on Object catch (error) {
      talker.warning(
        'For you: the list could not be kept (${error.runtimeType})',
      );
    }
  }

  Future<void> _run(_Row row, _Run run) async {
    var again = kForYouAfterFailure;
    try {
      await run.stillness();
      final list = await _reckoned(row, run);
      run.check();
      again = kForYouLookEvery;
      if (list == null) return;
      row.next = list;
      await _keep(row, list);
    } on MetadataCancelled {
      // Home has gone, or it took too long: the next one goes on from the
      // answers that TMDB's client keeps.
    } on Object catch (error) {
      // TMDB's client has said what failed.
      talker.debug('For you: not reckoned (${error.runtimeType})');
    } finally {
      if (!run.isCut) row.nextLook = clock.now().add(again);
    }
  }

  /// A new list, or null while the one that is there will do.
  Future<ForYouList?> _reckoned(_Row row, _Run run) async {
    final history = ref.read(historyStoreProvider);
    final records = ref
        .read(preferencesProvider)
        .peek(PrefKeys.watchHistoryEnabled);
    Future<List<HistoryEntry>> finishedUpTo(int limit) async {
      if (!records) return const [];
      final rows = await history.finished(limit: limit);
      run.check();
      return rows;
    }

    final finished = await finishedUpTo(_finishedLookedAt);
    final begun = records ? history.peekNewestFirst() : const <HistoryEntry>[];
    final bookmarks = ref.read(bookmarkStoreProvider).peekAllInLegacyOrder();
    final now = clock.now();
    final seeds = forYouSeedsOf(
      finished: finished,
      begun: begun,
      bookmarks: bookmarks,
      now: now,
    );
    final marks = {for (final seed in seeds.take(kForYouSeeds)) seed.mark};
    final kept = row.next ?? row.list;
    if (kept != null && !isForYouDue(kept, marks, now)) return null;

    final open = await _openSeeds(seeds, run);
    final titles = open.length < kForYouLeastSeeds
        ? const <({ForYouSeed seed, TmdbRelated title})>[]
        : await _lookUp(open, run);
    ForYouList of(List<ForYouTitle> found) => ForYouList(
      reckonedAt: now,
      seeds: marks,
      fromHistory: titles.any((it) => it.seed.fromHistory),
      titles: found,
    );
    if (titles.length < kForYouLeastSeeds) return of(const []);

    final seen = ForYouSeen()..addKeys(_not);
    await run.each(await finishedUpTo(_finishedLeftOut), seen.addRow);
    await run.each(begun, seen.addRow);
    await run.each(bookmarks, seen.addBookmark);
    return of(
      forYouTitlesOf(
        [
          for (final (:seed, :title) in titles)
            (title: title, weight: seed.weight),
        ],
        isLeftOut: (it) =>
            seen.knows(it.kind, it.id, [it.title, ?it.originalTitle]),
        now: now,
      ),
    );
  }

  /// Those of [seeds] that may be looked up, each with what it opens as.
  Future<List<(ForYouSeed, TitleTarget)>> _openSeeds(
    List<ForYouSeed> seeds,
    _Run run,
  ) async {
    final view = await _extensions(run);
    final asked = <Object, bool>{};
    final open = <(ForYouSeed, TitleTarget)>[];
    for (final seed in seeds) {
      if (open.length == _mostLooked) break;
      final target = savedTitleTarget(seed.saved, view: view);
      if (target == null) continue;
      final isFine = switch (target) {
        TmdbTitle() || AniListTitle() => true,
        ProviderTitle(:final plugin) =>
          asked[plugin] ??= await _bringsNoAdultTitles(target),
        StremioTitle(:final addonRef) =>
          asked[addonRef ?? ''] ??= await _bringsNoAdultTitles(target),
      };
      run.check();
      if (isFine) open.add((seed, target));
    }
    return open;
  }

  /// The extensions, once all of them have loaded, or after a while without those
  /// that haven't: until then nobody knows what some of v2's titles are.
  Future<SearchableProviders?> _extensions(_Run run) async {
    SearchableProviders? view() => ref.read(searchableProvidersProvider).value;
    for (var second = 0; second < _waitForExtensions; second++) {
      final now = view();
      if (now != null &&
          !now.stremioPending &&
          now.providers.every((it) => it.state != SearchableState.pending)) {
        return now;
      }
      await run.wait(const Duration(seconds: 1));
    }
    return view();
  }

  /// Whether what [target] is from has said that it brings no titles for adults.
  /// An add-on that isn't there any more says nothing.
  Future<bool> _bringsNoAdultTitles(TitleTarget target) async {
    try {
      switch (target) {
        case ProviderTitle(:final plugin):
          return await ref.read(adultCheckProvider)(plugin) == false;
        case StremioTitle(:final addonRef?):
          final addon = stremioAddonByRef(
            ref.read(stremioRuntimeProvider).enabledAddons,
            addonRef,
          );
          return addon?.manifest != null && !addonBringsAdultTitles(addon);
        case _:
          return false;
      }
    } on Object {
      return false;
    }
  }

  Future<List<({ForYouSeed seed, TmdbRelated title})>> _lookUp(
    List<(ForYouSeed, TitleTarget)> open,
    _Run run,
  ) async {
    final tmdb = ref.read(tmdbClientProvider);
    final aniList = ref.read(aniListClientProvider);
    final found = <String, ({ForYouSeed seed, TmdbRelated title})>{};
    for (final (seed, target) in open) {
      if (found.length == kForYouSeeds) break;
      final title = await relatedToSeed(
        seed,
        target,
        tmdb: tmdb,
        aniList: aniList,
        ask: run.ask,
      );
      if (title == null) continue;
      // One title from two places counts once: the heavier comes first.
      found.putIfAbsent(
        ForYouTitle.keyOf(title.kind, title.id),
        () => (seed: seed, title: title),
      );
    }
    return found.values.toList();
  }
}

/// Whether [kept] is to be reckoned anew at [now], where [marks] are the titles it
/// would be reckoned from.
bool isForYouDue(ForYouList kept, Set<String> marks, DateTime now) =>
    now.isBefore(kept.reckonedAt) ||
    now.difference(kept.reckonedAt) >= kForYouDay ||
    math.max(
          marks.difference(kept.seeds).length,
          kept.seeds.difference(marks).length,
        ) >=
        kForYouChanges;

/// What one build of [ForYou] holds: the list, the one that is to follow it, and
/// when the next look is due.
final class _Row extends PressureDropHolder {
  _Row({
    required this.store,
    required bool Function() watched,
    required IdleScheduler Function() scheduler,
    required bool Function() isOff,
    required Future<void> Function(_Row row) look,
    required Future<void> Function(_Row row, _Run run) reckon,
  }) : _isWatched = watched,
       _readScheduler = scheduler,
       _isOff = isOff,
       _look = look,
       _reckon = reckon;

  final ForYouStore store;
  final bool Function() _isWatched;
  final IdleScheduler Function() _readScheduler;
  final bool Function() _isOff;
  final Future<void> Function(_Row row) _look;
  final Future<void> Function(_Row row, _Run run) _reckon;

  /// Ends once [list] is what was kept.
  final Completer<void> read = Completer();
  ForYouList? list;

  /// What was reckoned while Home shows [list].
  ForYouList? next;

  /// What has been watched and bookmarked since [list] was reckoned.
  ForYouSeen? seenSince;

  /// When the profile's titles are looked at next, or null for as soon as may be.
  DateTime? nextLook;

  _Run? _run;

  /// Read as the first look is scheduled: leaving may read nothing.
  IdleScheduler? _scheduler;

  @override
  bool closed = false;

  @override
  bool get watched => _isWatched();

  /// Home shows, or shows again. It is decided a moment on, so that nobody who
  /// only reads the list starts anything.
  void back() => scheduleMicrotask(() {
    if (closed || !watched) return;
    unawaited(_look(this));
    _schedule();
  });

  void _schedule() {
    if (_run != null || _isOff()) return;
    final soonest = clock.now().add(
      const Duration(seconds: kForYouStillSeconds),
    );
    final due = nextLook;
    (_scheduler ??= _readScheduler()).schedule(
      IdleTask(
        id: kForYouTask,
        priority: IdlePriority.low,
        notBefore: due != null && due.isAfter(soonest) ? due : soonest,
        run: _go,
      ),
    );
  }

  Future<void> _go(IdleContext context) async {
    if (closed || !watched) return;
    final run = _run = _Run(context);
    await _reckon(this, run);
    if (!identical(_run, run)) return;
    _run = null;
    if (!closed && watched) _schedule();
  }

  @override
  void leave() => cut();

  /// Ends what is under way, its request too.
  void cut() {
    _scheduler?.cancel(kForYouTask);
    _run?.cut();
    _run = null;
  }

  /// The build has gone.
  void close() {
    if (closed) return;
    closed = true;
    _run?.cut();
    _run = null;
  }

  @override
  void drop() {
    cut();
    close();
    list = null;
    next = null;
    seenSince = null;
  }
}

/// One reckoning: it steps aside for whoever uses the app, and ends when Home goes.
final class _Run {
  _Run(this._context);

  final IdleContext _context;
  CancelToken? _request;

  /// Whether Home has gone.
  bool isCut = false;

  void cut() {
    isCut = true;
    _request?.cancel();
  }

  /// Ends the run, if it is to.
  void check() {
    if (isCut || _context.isCancelled) throw const MetadataCancelled();
  }

  Future<void> wait(Duration time) async {
    await Future<void>.delayed(time);
    check();
  }

  /// Ends once nobody has touched the app for [kForYouStillSeconds].
  Future<void> stillness() async {
    check();
    for (var still = _stillAtStart; still < kForYouStillSeconds; still++) {
      await wait(const Duration(seconds: 1));
      if (!_context.shouldYield) continue;
      await _context.yieldNow();
      check();
      still = _stillAtStart;
    }
  }

  /// Sends [request] when nobody uses the app, a while after the one before.
  Future<T> ask<T>(Future<T> Function(CancelToken token) request) async {
    await wait(_pause);
    await _context.yieldNow();
    check();
    final token = _request = CancelToken();
    try {
      final answer = await request(token);
      check();
      return answer;
    } finally {
      _request = null;
    }
  }

  /// Hands [all] to [take], a few at a time, so that no frame waits for it.
  Future<void> each<T>(List<T> all, void Function(T) take) async {
    for (final (at, it) in all.indexed) {
      if (at % 100 == 0) {
        await _context.yieldNow();
        check();
      }
      take(it);
    }
  }
}
