/// What feeds the card and the page of somebody's watchlist at TMDB (batch 2, part B).
library;

import 'dart:async' show Completer, StreamSubscription, Timer, unawaited;
import 'dart:math' as math;

import 'package:clock/clock.dart' show clock;
import 'package:dio/dio.dart' show CancelToken;
import 'package:flutter/foundation.dart' show immutable;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart' show MemoryPressureLevel, TmdbKind;
import 'package:sky_data/sky_data.dart'
    show MetadataCancelled, TmdbListItem, TmdbRef, TrackerFailure;
import 'package:skystream/common/diagnostics/startup_timeline.dart'
    show startupTimelineProvider;
import 'package:skystream/common/lifecycle/memory_pressure.dart'
    show memoryPressureBusProvider;
import 'package:skystream/common/net/ref_cancel_token.dart';
import 'package:skystream/common/riverpod/never_retry.dart';
import 'package:skystream/common/tmdb_account/tmdb_account.dart';

part 'tmdb_watchlist.g.dart';

/// Somebody's watchlist at TMDB, as far as it was read.
@immutable
final class TmdbWatchlist {
  const TmdbWatchlist({
    required this.rows,
    required this.count,
    required this.hasMore,
    this.failure,
  });

  /// The titles, the newest first.
  ///
  /// TMDB has a list of films and one of series, and says of neither when a title was
  /// added. So the two are dealt out in turn, a page of each at a time.
  final List<TmdbListItem> rows;

  /// How many titles are on it.
  final int count;

  /// Whether there are titles behind [rows].
  final bool hasMore;

  /// Why those couldn't be read, or null while nothing went wrong.
  final TrackerFailure? failure;
}

/// The watchlist of whoever is signed in at TMDB, or null while nobody is. A failure
/// is a `TrackerFailure`.
///
/// It is read when it is first looked at, but for the card alone not while the app
/// starts. It follows what the app changes there, and is read again quietly when
/// somebody opens its page ([TmdbWatchlistRows.pageOpened]).
/// It is forgotten a few minutes after nobody looks at it any more, so that the page
/// is as it was after a look at another tab, and earlier when memory runs critically low.
@Riverpod(retry: neverRetry)
class TmdbWatchlistRows extends _$TmdbWatchlistRows {
  /// How long after the app's start the card asks for nothing: a slow device has other
  /// things to do.
  static const Duration _startLasts = Duration(seconds: 10);

  /// How long what was read counts as new.
  static const Duration _fresh = Duration(seconds: 30);

  /// How long an answer of TMDB's may still have what was taken off here. After that
  /// it has the last word: somebody may have put the title back on its own site.
  static const Duration _lags = Duration(minutes: 1);

  /// How long it is kept while nobody looks at it.
  static const Duration _kept = Duration(minutes: 5);

  /// What has been read, or null while nothing has.
  _Reading? _reading;

  /// What was taken off here, and when: an older answer of TMDB's may still have it.
  final _gone = <TmdbRef, DateTime>{};

  /// Whether titles were taken off since [_reading], so that TMDB's pages have moved up.
  bool _hasMoved = false;

  DateTime _readAt = DateTime.fromMillisecondsSinceEpoch(0);
  TrackerFailure? _failure;
  late CancelToken _cancel;

  /// Ends the wait for the start, while there is one.
  Completer<void>? _starting;

  /// Ends that the list is kept while nobody looks at it.
  void Function()? _letGo;
  Future<void> _last = Future.value();

  @override
  Future<TmdbWatchlist?> build() async {
    final account = ref.watch(signedInTmdbAccountProvider);
    _reading = null;
    _gone.clear();
    _failure = null;
    if (account == null) return null;
    final cancel = _cancel = ref.cancelToken();
    final StreamSubscription<TmdbAccountChange> changes;
    changes = account.changes.listen(_heard);
    Timer? forgetting;
    ref
      ..onDispose(changes.cancel)
      ..onDispose(
        ref.read(memoryPressureBusProvider).register((level) {
          // While somebody looks at it, it stays until they leave.
          if (level == MemoryPressureLevel.critical) _letGo?.call();
        }),
      )
      ..onCancel(() => forgetting = Timer(_kept, () => _letGo?.call()))
      ..onResume(() => forgetting?.cancel())
      ..onDispose(() => forgetting?.cancel());
    await _untilStarted();
    // Nobody looks at it any more, or somebody else is signed in.
    if (cancel.isCancelled) throw const MetadataCancelled();
    final letGo = _letGo = ref.keepAlive().close;
    try {
      await _inTurn(() => _readAnew(account, 1));
    } on Object {
      // The next look at it asks again.
      letGo();
      rethrow;
    }
    return _shown();
  }

  /// Waits until the app's start is over, or somebody opens the page.
  Future<void> _untilStarted() async {
    final Duration sinceStart;
    try {
      sinceStart = ref.read(startupTimelineProvider).elapsed;
    } on Object {
      // Nobody measures a start: a test.
      return;
    }
    if (sinceStart >= _startLasts) return;
    final starting = _starting = Completer<void>();
    void end() {
      if (!starting.isCompleted) starting.complete();
    }

    final timer = Timer(_startLasts - sinceStart, end);
    ref.onDispose(end);
    await starting.future;
    timer.cancel();
  }

  /// Reads the next page of each kind, once somebody comes near the end.
  Future<void> more() => _whileThere((account) async {
    final reading = _reading;
    if (reading == null || !reading.hasMore) return;
    final had = _shown().rows.length;
    try {
      if (_hasMoved) {
        // The next page would leave out as many titles as have gone.
        await _readAnew(account, reading.pages + 1);
      }
      // A page may bring nothing that isn't there yet.
      while (_reading!.hasMore && _shown().rows.length <= had) {
        await _reading!.next(account, _cancel);
      }
      _failure = null;
    } on TrackerFailure catch (failure) {
      _failure = failure;
    }
  });

  /// Somebody has opened the list's page. It is read again if it was read more than a
  /// moment ago, or couldn't be. What shows stays until the answer comes, and also when
  /// none does.
  Future<void> pageOpened() async {
    if (_starting case final starting? when !starting.isCompleted) {
      starting.complete();
    }
    if (_reading == null) {
      if (state is AsyncError && !state.isLoading) ref.invalidateSelf();
      return;
    }
    if (clock.now().difference(_readAt) < _fresh) return;
    await _refresh();
  }

  Future<void> _refresh() => _whileThere((account) async {
    final reading = _reading;
    if (reading == null) return;
    try {
      await _readAnew(account, reading.pages);
      _failure = null;
    } on TrackerFailure {
      // The next look at it asks again.
    }
  });

  void _heard(TmdbAccountChange change) {
    switch (change.isListed) {
      case true:
        final wasGone = _gone.remove(change.title) != null;
        // It stands in front now, and nobody but TMDB can say what its card shows.
        if (wasGone || !(_reading?.titles.containsKey(change.title) ?? false)) {
          unawaited(_refresh());
        }
      case false:
        final wasGone = _gone.containsKey(change.title);
        _gone[change.title] = clock.now();
        if (wasGone) return;
        _hasMoved = true;
        if (_reading != null) state = AsyncData(_shown());
      case null:
        break;
    }
  }

  Future<void> _readAnew(TmdbAccount account, int pages) async {
    _hasMoved = false;
    final since = clock.now();
    final reading = _Reading();
    do {
      await reading.next(account, _cancel);
    } while (reading.hasMore && reading.pages < pages);
    _reading = reading;
    _readAt = clock.now();
    _gone.removeWhere((_, at) => since.difference(at) > _lags);
  }

  TmdbWatchlist _shown() {
    final reading = _reading!;
    final gone = _gone.keys.where(reading.titles.containsKey).length;
    final rows = [
      for (final MapEntry(:key, :value) in reading.titles.entries)
        if (!_gone.containsKey(key)) value,
    ];
    return TmdbWatchlist(
      rows: List.unmodifiable(rows),
      // TMDB counts titles that it then leaves out of its pages.
      count: reading.hasMore
          ? math.max(reading.total - gone, rows.length)
          : rows.length,
      hasMore: reading.hasMore,
      failure: _failure,
    );
  }

  /// Runs [read] after what is being read, and shows what came of it, unless the list
  /// has been let go of by then.
  Future<void> _whileThere(Future<void> Function(TmdbAccount account) read) =>
      _inTurn(() async {
        if (!ref.mounted) return;
        final account = ref.read(signedInTmdbAccountProvider);
        if (account == null) return;
        try {
          await read(account);
        } on MetadataCancelled {
          return;
        }
        if (ref.mounted && _reading != null) state = AsyncData(_shown());
      });

  Future<void> _inTurn(Future<void> Function() job) {
    final done = _last.then((_) => job());
    _last = done.then<void>((_) {}, onError: (_) {});
    return done;
  }
}

/// What TMDB has said of a watchlist, page by page.
final class _Reading {
  /// The titles in the order they are shown in.
  final titles = <TmdbRef, TmdbListItem>{};
  final _totals = <TmdbKind, int>{};
  Set<TmdbKind> _further = {TmdbKind.movie, TmdbKind.tv};

  /// How many pages of each kind have been read.
  int pages = 0;

  bool get hasMore => _further.isNotEmpty;

  /// How many titles there are, as TMDB counts them.
  int get total => _totals.values.fold(0, (all, kind) => all + kind);

  Future<void> next(TmdbAccount account, CancelToken cancel) async {
    final got = await account.watchlist(
      page: pages + 1,
      wanted: _further,
      cancelToken: cancel,
    );
    // Somebody else may be signed in by now, and the list be theirs.
    if (cancel.isCancelled) throw const MetadataCancelled();
    pages++;
    final lists = [for (final page in got.values) page.items];
    final longest = lists.fold(0, (most, list) => math.max(most, list.length));
    for (var place = 0; place < longest; place++) {
      for (final list in lists) {
        if (place >= list.length) continue;
        final item = list[place];
        titles.putIfAbsent(TmdbRef(item.kind, item.id), () => item);
      }
    }
    for (final MapEntry(key: kind, value: page) in got.entries) {
      _totals[kind] = page.totalResults;
    }
    _further = {
      for (final MapEntry(key: kind, value: page) in got.entries)
        if (page.hasMore) kind,
    };
  }
}
