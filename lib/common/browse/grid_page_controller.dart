import 'dart:async' show StreamSubscription, unawaited;
import 'dart:math' as math;

import 'package:clock/clock.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart' show GridTarget, TitleTarget;
import 'package:sky_extensions/sky_extensions.dart'
    show CallScope, ExtensionFailure;
import 'package:skystream/common/browse/browse_item.dart';
import 'package:skystream/common/browse/grid_page_state.dart';
import 'package:skystream/common/browse/grid_source.dart';
import 'package:skystream/common/browse/grid_sources.dart';
import 'package:skystream/common/browse/kept_lists.dart';
import 'package:skystream/common/browse/kept_place.dart'
    show sameTitleOf, titleIdOf;
import 'package:skystream/common/extensions/failure_reason.dart';
import 'package:skystream/common/extensions/host_checks.dart';
import 'package:skystream/common/net/offline_probe.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;

part 'grid_page_controller.g.dart';

/// A grid page's state, and what the person does there (plan 3B, Ruling
/// 3B-10): [target]'s grid, a page at a time, from its source, for the one
/// page that [routeKey] names.
///
/// ## Each page owns its list
///
/// The family is keyed on the target and the page's route key,
/// `FocusMemory.routeKeyOf` of the page's context (Rulings 3B-48 and 3B-67).
/// That key is unique to each push, stays the same across a tab switch and a
/// restore, and is the route itself on a route with no page key. So two pages
/// of one target, a grid pushed on a grid of the same target or one target
/// open on two tabs, each keep a list of their own: a filter picked on one
/// leaves the other's filter, items and paging as they were. The source is
/// the target's, and both share it (`gridSourceProvider`).
///
/// ## The source
///
/// It watches `gridSourceProvider(target)`. A new source, as plan 3E's for a
/// provider that went, runs [build] again: the page in flight is cancelled,
/// and the grid starts again from page 0 under the new source's own filter.
/// Riverpod tells it only of a source that differs from the last (`==`), and
/// a source provider gives a new one only when its grid's own source goes or
/// changes (Ruling 3B-33, M15), so nothing else restarts a grid.
///
/// ## The pages
///
/// One page at a time, each under a `CallScope` of its own, which is
/// cancelled when the controller goes (`ref.onDispose`), when the filter
/// changes, and when page 0 is asked for again. What a page gives lands only
/// while its scope is the one in flight and not cancelled; a later answer is
/// dropped, as is one that settles in the turn its source changes. Every
/// answer lands after the turn that asked for it, one a `SynchronousFuture`
/// gives at once included (Ruling 3B-41, I1).
///
/// The last page that settled keeps its scope while the grid shows it. The
/// scope is cancelled when the next page settles, when the grid starts
/// again, and when the controller goes (Ruling 3B-41, M2). A source ends its
/// calls before it answers, so this only ends what one left running.
/// - Page 0 is asked for as the controller is built, under the source's
///   `initialFilter`, unless the grid comes back from its kept list (A tab
///   switch, below). With items it is [GridPhase.loaded], [GridPaging.more]
///   or [GridPaging.done] as the source says; with none and no more,
///   [GridPhase.empty]. With none but more it is loaded with nothing yet, and
///   the page's pager asks for the next page.
/// - [loadMore] asks for the next page, with how many items loaded before it,
///   only at [GridPhase.loaded] with [GridPaging.more]. Its items are
///   appended.
/// - Every page is asked with how many entries the source was sent for the
///   pages before it ([GridRequest.sent]), and can ask whether its list has a
///   title already ([GridRequest.holds]; plan 3S, decision 25).
/// - A later page with no items ends the list, whatever it says of more
///   (Ruling 3B-46): the paging is [GridPaging.done], and a list that has no
///   items then is [GridPhase.empty]. So a source that answers empty pages
///   with more is asked once, not after every frame.
/// - [selectFilter] to another filter empties the grid and asks for page 0
///   under it.
/// - [takeOut] takes one title out of the list, and asks for nothing.
/// - Each replacement of the list moves the state's
///   [GridPageState.generation] by one (plan 3E, I2): page 0's landing, from
///   a first load, a filter, a retry or a new source, a background refresh's
///   landing, and a title taken out or put back. A later page appended keeps it.
///
/// ## Failures
///
/// - `GridUnavailable` on page 0 is [GridPhase.unavailable].
/// - `GridFetchFailed` gives its reason, and an `ExtensionFailure` its
///   `failureReasonOf`. Anything else gives [FailureReason.other], and is
///   logged by its type alone (OV3 §2, rule 3).
/// - A failed page 0 is [GridPhase.failed]. A later page that fails keeps the
///   items, with [GridPaging.failed]. Either way [GridPageState.reason] says
///   why, and [retry] asks for that page again.
/// - A later page that fails over a list with no items, after an empty page 0
///   with more, is [GridPhase.failed] too, with that page's reason, and
///   [retry] asks for page 0 again (Ruling 3B-67).
/// - **With nothing to show, the device is asked first** (plan 3I, decision
///   22). A list that failed or ended with no items stays as it loads until
///   `OfflineProbe` answers, a second at the most. With no connection it has
///   failed, and says so ([GridPageState.offline]), also where its source
///   answered nothing, as many a source does then; a background refresh that
///   comes back with none leaves the list. A later page that came with no items
///   asks too: with no connection that is no end of the list, but a page that
///   failed.
/// - **A site's check in the way** (plan 3S, Task 3S-16). While the state shows
///   a failure with a host ([GridPageState.host]), [verify] shows that host's
///   check to a person, and the controller follows the app's host checks: once
///   the check has cleared, by [verify] or anywhere else in the app, it asks
///   again by itself, as [retry] does, once. A check that is closed or fails
///   changes nothing. Any other state follows none, so a clear that comes after
///   a [retry] asks nothing.
/// - An `ExtensionCancelled` the controller asked for, by a filter change, a
///   new source or going away, comes under a scope it cancelled, so it is
///   dropped and changes nothing. One it didn't ask for, as when a plugin's
///   slot closes in the middle of a call, is a failure like any
///   `ExtensionFailure`: [FailureReason.other] by `failureReasonOf`, with
///   Retry. 2J's title page reads it the same way (Ruling 3B-41, I2, amending
///   Ruling 3B-10).
///
/// ## A tab switch
///
/// The page unmounts with its tab and the controller goes with it, which ends
/// its load. What it showed stays in the app's `KeptLists` under [routeKey]
/// (plan 3E, Rulings 3E-2 and 3E-3; the owner's decision of 2026-11-25), and
/// the grid comes back from it with no fetch:
/// - **The write-through.** Every state the controller sets that is
///   [GridPhase.loaded] with items is kept (`listenSelf`, which hears an equal
///   state too): the items, the next page's number, how many entries the
///   source was sent, whether more may come, the filter, and when page 0 or
///   the last refresh landed. A later page loading or failed is kept as more,
///   so the pager asks again once shown. Any other state forgets the key's
///   list, so a filter change or a page 0 asked again, then a switch before it
///   lands, never brings the old list back.
/// - **The return.** Only an element's first build reads its kept list
///   (`Ref.isFirstBuild`, I1): a fresh element, as a tab return or a restore
///   builds. A list kept for the same target comes back loaded, more or done,
///   with no page asked, and [loadMore] asks for the page after it with the
///   kept count loaded. A list of another target, or none, starts at page 0.
///   So does a list whose source can't show the grid now
///   (`UnavailableGridSource`), as when its provider was removed, or Home set
///   to None, while the page was hidden: page 0 shows the grid unavailable,
///   as before kept lists, and its loading state forgets the list. A source
///   that can, as a provider registered again, gets the list back (Rulings
///   3E-30(b) and 3E-31). A build run again on the same element, for a new
///   source, reads nothing kept: page 0 is asked of the new source, and its
///   loading state forgets the old source's list.
/// - **A stale list,** one `kKeptListMaxAge` old or more, as 3D's feed is
///   stale at `kHomeFeedMaxAge` (Ruling 3E-30(a)), shows at once, and its
///   pages are asked again in the background, one at a time under one scope,
///   each with [GridRequest.background], and with the counts before it and
///   the titles of the new list, never of the one that shows. [loadMore] asks
///   nothing meanwhile, and its page is asked once the refresh ends (Ruling
///   3E-31). When the last lands, the new list replaces the old whole, stamped
///   then, the source's paging rules applying as they do to a person's pages.
///   When one fails, the old list and its stamp stay, so the next return tries
///   again, and the failure is logged by its type; but `GridUnavailable`, the
///   source saying the grid can't be shown, shows it unavailable, and the list
///   is forgotten (Ruling 3E-31). The refresh's scope is cancelled when the
///   controller goes, by a filter change or a page 0 asked again, and by a new
///   source, so a refresh never lands over the list that replaced its own.
///
/// A critical memory warning drops every kept list, and a page that ends
/// forgets its own (`TabPage`). Then, as for a list never kept, the grid loads
/// page 0 again on its return, from the source's own caches, under the
/// source's own filter (Ruling 3B-10). The page keeps its offset in its page
/// storage, and the focus engine its focused card, by the same key.
@riverpod
class GridPageController extends _$GridPageController {
  /// The source the last build watched.
  late GridSource _source;

  /// The app's kept lists, which the last build read.
  late KeptLists _lists;

  /// Asks the device whether it has a connection, read at each build.
  late OfflineProbe _probe;

  /// The app's host checks, read at each build.
  late HostChecks _checks;

  /// The controller's ear to their changes, only while the state has a host.
  StreamSubscription<void>? _checkWatch;

  /// The scope of the page in flight, or null while none is.
  CallScope? _scope;

  /// The scope of the last page that settled, kept while the grid shows it,
  /// or null before one has.
  CallScope? _settled;

  /// The scope of the background refresh in flight, or null while none is.
  CallScope? _refresh;

  /// Whether a [loadMore] came while the background refresh ran: the next
  /// page is asked once the refresh ends ([_askMoreDue]).
  bool _moreDue = false;

  /// How many pages have landed since page 0 was last asked for: the next
  /// page's number.
  int _pages = 0;

  /// How many entries the source was sent for those pages.
  int _sent = 0;

  /// The titles those pages gave.
  _ListTitles _titles = _ListTitles();

  /// When page 0 or the last background refresh landed, by package:clock, or
  /// null before either has.
  DateTime? _fetchedAt;

  /// The generation of the list shown: moved by one at each replacement.
  int _generation = 0;

  @override
  GridPageState build(GridTarget target, Object routeKey) {
    final source = _source = ref.watch(gridSourceProvider(target));
    final lists = _lists = ref.read(keptListsProvider);
    _probe = ref.read(offlineProbeProvider);
    _checks = ref.read(hostChecksProvider);
    ref
      ..onDispose(_cancel)
      ..onDispose(_unfollowCheck);
    // Registered at every build, as each build has a ref of its own.
    listenSelf((_, next) {
      _writeThrough(next);
      next.host == null ? _unfollowCheck() : _followCheck();
    });
    // A fresh element's first build alone (I1): a build run again for a new
    // source restarts the grid, as before kept lists. Nor over a source that
    // can't show the grid, as a provider removed while the page was hidden:
    // page 0 shows the grid unavailable, and its loading state forgets the
    // list (Ruling 3E-31).
    final kept = ref.isFirstBuild && source is! UnavailableGridSource
        ? lists.read(routeKey)
        : null;
    if (kept != null && kept.target == target) return _resume(kept);
    final filter = source.initialFilter;
    _fetchFirst(filter);
    return GridPageState(
      phase: GridPhase.loading,
      filter: filter,
      generation: _generation,
    );
  }

  /// Asks for the next page: only at [GridPhase.loaded] with
  /// [GridPaging.more]. It does nothing before page 0 lands, while a page
  /// loads, after a page failed, or after the last page.
  ///
  /// While a background refresh runs it asks nothing, and the next page is
  /// asked once, when the refresh ends, landed or failed, if the grid it ends
  /// on may page on (Ruling 3E-31). The page asks as it shows a list at its
  /// end, and a refresh that lands an equal list, or fails, tells it nothing
  /// to ask again on.
  void loadMore() {
    final shown = state;
    if (shown.phase != GridPhase.loaded || shown.paging != GridPaging.more) {
      return;
    }
    if (_refresh != null) {
      _moreDue = true;
      return;
    }
    _fetchNext(shown);
  }

  /// Asks again for the page that failed: page 0 at [GridPhase.failed], from
  /// [GridPhase.loading], or the later page at [GridPaging.failed], with the
  /// items kept; and for a list that came empty, whose source may only have been
  /// kept from the internet. It does nothing in any other state.
  void retry() {
    final shown = state;
    if (shown.phase == GridPhase.failed || shown.phase == GridPhase.empty) {
      _restart(shown.filter);
    } else if (shown.phase == GridPhase.loaded &&
        shown.paging == GridPaging.failed) {
      _fetchNext(shown);
    }
  }

  /// Shows the check the page that failed waits for to a person
  /// (`HostChecks.verify`): whether it cleared. Then the grid has asked again,
  /// or is about to, by itself. With no check to wait for it is false at once.
  /// A press while one is on its way, as its page loads, waits for that one,
  /// and opens no second page after it. None opens once the person has left the
  /// grid's page, or another covers it.
  Future<bool> verify() => switch (state.host) {
    final host? =>
      _verifying ??= _checks
          .verify(host, stillWanted: () => ref.mounted && !ref.isPaused)
          .whenComplete(() => _verifying = null),
    null => Future.value(false),
  };

  /// The person's check that is open or opens, or null.
  Future<bool>? _verifying;

  /// Hears each change of the host checks from now on.
  void _followCheck() =>
      _checkWatch ??= _checks.changes.listen((_) => _lookAtCheck());

  void _unfollowCheck() {
    unawaited(_checkWatch?.cancel());
    _checkWatch = null;
  }

  /// Asks again once the check that the state waits for has cleared.
  void _lookAtCheck() {
    final host = state.host;
    if (host != null && _checks.hasCleared(host)) retry();
  }

  /// Puts [filterId] in force, a `GridFilter.id` of the source's or null for
  /// All: the page in flight is cancelled, the grid emptied, and page 0 asked
  /// for under it. The filter in force already does nothing.
  void selectFilter(String? filterId) {
    if (filterId == state.filter) return;
    _restart(filterId);
  }

  /// Takes [title] out of the list that shows, as the person has said that it
  /// isn't for them, and gives what puts it back in its place. Its source leaves
  /// it out by itself from then on.
  void Function() takeOut(TitleTarget title) {
    final shown = state.items;
    final at = shown.indexWhere((item) => sameTitleOf(item.target, title));
    if (at < 0) return () {};
    _show([...shown]..removeAt(at));
    return () {
      if (!ref.mounted) return;
      final now = state.items;
      if (state.phase != GridPhase.loaded && state.phase != GridPhase.empty ||
          now.any((item) => sameTitleOf(item.target, title))) {
        return;
      }
      _show([...now]..insert(math.min(at, now.length), shown[at]));
    };
  }

  /// Shows [items] in place of the list that shows, whose paging stays.
  void _show(List<BrowseItem> items) {
    _generation++;
    state = GridPageState(
      phase: items.isEmpty ? GridPhase.empty : GridPhase.loaded,
      items: List.unmodifiable(items),
      paging: items.isEmpty ? GridPaging.done : state.paging,
      filter: state.filter,
      generation: _generation,
    );
  }

  /// The state [kept] comes back as, with no page asked: loaded, more or done
  /// as it was kept. One [kKeptListMaxAge] old or more is fetched again
  /// behind it (Ruling 3E-30(a)).
  GridPageState _resume(KeptList kept) {
    _pages = kept.pages;
    _sent = kept.sent;
    _fetchedAt = kept.fetchedAt;
    if (clock.now().difference(kept.fetchedAt) >= kKeptListMaxAge) {
      _refreshFrom(kept);
    }
    return GridPageState(
      phase: GridPhase.loaded,
      items: kept.items,
      paging: kept.more ? GridPaging.more : GridPaging.done,
      filter: kept.filter,
      generation: _generation,
    );
  }

  /// Cancels the page in flight and a background refresh, empties the grid,
  /// and asks for page 0 under [filter].
  void _restart(String? filter) {
    _cancel();
    _fetchFirst(filter);
    state = GridPageState(
      phase: GridPhase.loading,
      filter: filter,
      generation: _generation,
    );
  }

  /// Asks for page 0 under [filter]: a list that starts again, with nothing
  /// before it.
  void _fetchFirst(String? filter) {
    _pages = 0;
    _sent = 0;
    _titles = _ListTitles();
    _fetch(0, items: const [], filter: filter);
  }

  /// Asks for the page after [shown]'s items, which stay shown.
  void _fetchNext(GridPageState shown) {
    _fetch(_pages, items: shown.items, filter: shown.filter);
    state = GridPageState(
      phase: GridPhase.loaded,
      items: shown.items,
      paging: GridPaging.loading,
      filter: shown.filter,
      generation: _generation,
    );
  }

  /// Asks the source for [page], after [items], under a scope of its own,
  /// which becomes the one in flight. Each caller asks before it sets the
  /// state that shows the page loading, so a listener that acts on that state
  /// finds the page in flight, to cancel.
  void _fetch(
    int page, {
    required List<BrowseItem> items,
    required String? filter,
  }) {
    final scope = _scope = CallScope();
    final titles = _titles;
    unawaited(
      _run(
        _source,
        GridRequest(
          page: page,
          loaded: items.length,
          filter: filter,
          scope: scope,
          sent: _sent,
          holds: (title) => titles.holds(title, items),
        ),
      ),
    );
  }

  /// Cancels the page in flight, if any, the last that settled, and the
  /// background refresh, with the page asked while it ran.
  void _cancel() {
    _scope?.cancel();
    _scope = null;
    _settled?.cancel();
    _settled = null;
    _refresh?.cancel();
    _refresh = null;
    _moreDue = false;
  }

  /// Fetches [request] from [source], and shows what it gives while its scope
  /// is the one in flight and not cancelled.
  Future<void> _run(GridSource source, GridRequest request) async {
    final GridBatch batch;
    try {
      batch = await _fetchFrom(source, request);
    } on Object catch (failure) {
      // An ExtensionCancelled included (Ruling 3B-41, I2): one the controller
      // asked for comes under a cancelled scope, and goes no further than
      // [_landing]; one it didn't is a failure.
      final offline =
          request.loaded == 0 &&
          failure is! GridUnavailable &&
          await _isOffline(request.scope);
      final shown = _landing(request);
      if (shown != null) {
        _failed(shown, request.page, failure, offline: offline);
      }
      return;
    }
    final endsEmpty = batch.items.isEmpty && (request.page > 0 || !batch.more);
    final offline = endsEmpty && await _isOffline(request.scope);
    final shown = _landing(request);
    if (shown == null) return;
    offline
        ? _failed(shown, request.page, _noConnection, offline: true)
        : _landed(shown, request.page, batch);
  }

  /// What a list or a page that came back empty with no connection failed with.
  static const _noConnection = GridFetchFailed(FailureReason.offline);

  /// Whether the device has no connection, asked for what came under [scope]
  /// with nothing new (`OfflineProbe`); false once nobody wants it. The
  /// page is still in flight meanwhile.
  Future<bool> _isOffline(CallScope scope) async =>
      !scope.isCancelled && await _probe.isOffline();

  /// What [source] gives for [request], always after this turn, never within
  /// the build or the call that asked for it (Ruling 3B-41, I1): a fetch that
  /// throws at once, and one whose future answers at once, as a
  /// SynchronousFuture does. Future.value makes a foreign future a native
  /// one, and an await of a native future always resumes in a later
  /// microtask.
  static Future<GridBatch> _fetchFrom(GridSource source, GridRequest request) =>
      Future<GridBatch>.value(Future.sync(() => source.fetch(request)));

  /// The state what [request] gave lands on, or null when it may not land:
  /// its scope was cancelled, or is not the one in flight. Once it lands, no
  /// page is in flight, and its scope is the last that settled: the one
  /// before, which can give nothing more, is cancelled.
  ///
  /// The state is read before the scope in flight is compared. A source that
  /// changed in the turn the page settled has not built the controller again
  /// yet: reading the state builds it first, and that build cancels the page
  /// and puts the new source's page 0 in flight.
  GridPageState? _landing(GridRequest request) {
    final scope = request.scope;
    // The controller went, or the page is no longer wanted: nothing is read.
    if (scope.isCancelled) return null;
    final shown = state;
    if (!identical(scope, _scope)) return null;
    _scope = null;
    _settle(scope);
    return shown;
  }

  /// Makes [scope] the last that settled, and cancels the one before, which
  /// can give nothing more.
  void _settle(CallScope scope) {
    _settled?.cancel();
    _settled = scope;
  }

  /// Shows [batch], which [page] gave, over [shown].
  ///
  /// A page with no items ends the list: page 0 with no more, and a later
  /// page whatever it says of more (Ruling 3B-46). A list that has no items
  /// then is [GridPhase.empty]; one that has some keeps them as they are, the
  /// same list, so the grid builds no card again. Page 0 with no items but
  /// more is loaded with nothing yet, and the page's pager asks for page 1.
  ///
  /// Page 0 replaces the list: it is stamped now, and moves the generation.
  void _landed(GridPageState shown, int page, GridBatch batch) {
    _pages = page + 1;
    _sent += batch.sent;
    if (page == 0) {
      _fetchedAt = clock.now();
      _generation++;
    }
    if (batch.items.isEmpty && (page > 0 || !batch.more)) {
      // A page 0's [shown] is the loading state, which has no items.
      state = shown.items.isEmpty
          ? GridPageState(
              phase: GridPhase.empty,
              filter: shown.filter,
              generation: _generation,
            )
          : GridPageState(
              phase: GridPhase.loaded,
              items: shown.items,
              filter: shown.filter,
              generation: _generation,
            );
      return;
    }
    state = GridPageState(
      phase: GridPhase.loaded,
      items: List.unmodifiable([if (page > 0) ...shown.items, ...batch.items]),
      paging: batch.more ? GridPaging.more : GridPaging.done,
      filter: shown.filter,
      generation: _generation,
    );
  }

  /// Shows that [page] failed with [failure], over [shown]. A later page that
  /// fails over a list with no items, after an empty page 0 with more, shows
  /// as a failed page 0, with that page's reason: its Retry loads page 0
  /// again (Ruling 3B-67). [offline] is whether the device has no
  /// connection, false where it wasn't asked. With none no check can be passed.
  void _failed(
    GridPageState shown,
    int page,
    Object failure, {
    required bool offline,
  }) {
    if (page == 0 && failure is GridUnavailable) {
      state = GridPageState(
        phase: GridPhase.unavailable,
        filter: shown.filter,
        generation: _generation,
      );
      return;
    }
    final reason = _reasonOf(page, failure);
    final host = switch (failure) {
      GridFetchFailed(:final host) when !offline => host,
      _ => null,
    };
    state = shown.items.isEmpty
        ? GridPageState(
            phase: GridPhase.failed,
            reason: reason,
            host: host,
            offline: offline,
            filter: shown.filter,
            generation: _generation,
          )
        : GridPageState(
            phase: GridPhase.loaded,
            items: shown.items,
            paging: GridPaging.failed,
            reason: reason,
            host: host,
            filter: shown.filter,
            generation: _generation,
          );
    // The device was asked for its connection meanwhile: the check may have
    // cleared, with no change left to come.
    _lookAtCheck();
  }

  /// Why [page] failed with [failure], as the person is told it. A failure no
  /// source should throw is [FailureReason.other], and is logged by its type
  /// alone: its message may quote an address.
  FailureReason _reasonOf(int page, Object failure) {
    switch (failure) {
      case GridFetchFailed(:final reason):
        return reason;
      case ExtensionFailure():
        return failureReasonOf(failure);
    }
    talker.warning(
      'Grid page: page $page of a ${target.runtimeType} failed '
      '(${failure.runtimeType})',
    );
    return FailureReason.other;
  }

  /// Keeps [shown] under [routeKey] when it is loaded with items, and forgets
  /// the key's list for any other state (Ruling 3E-3): the write-through.
  void _writeThrough(GridPageState shown) {
    final fetchedAt = _fetchedAt;
    if (shown.phase != GridPhase.loaded ||
        shown.items.isEmpty ||
        fetchedAt == null) {
      _lists.forget(routeKey);
      return;
    }
    _lists.keep(
      routeKey,
      KeptList(
        target: target,
        items: shown.items,
        pages: _pages,
        more: shown.paging != GridPaging.done,
        filter: shown.filter,
        fetchedAt: fetchedAt,
        sent: _sent,
      ),
    );
  }

  /// Fetches [kept]'s pages again in the background, under a scope of its
  /// own, which becomes the refresh in flight.
  void _refreshFrom(KeptList kept) {
    final scope = _refresh = CallScope();
    unawaited(_runRefresh(_source, kept, scope));
  }

  /// Asks [source] for [kept]'s pages, from page 0, one at a time and each at
  /// background priority, while its [scope] is the refresh in flight. A page
  /// that ends the list ends the refresh early, as it would end a person's
  /// paging: no more, or a later page with no items (Ruling 3B-46).
  Future<void> _runRefresh(
    GridSource source,
    KeptList kept,
    CallScope scope,
  ) async {
    final items = <BrowseItem>[];
    final titles = _ListTitles();
    var sent = 0;
    var pages = 0;
    var more = true;
    do {
      final GridBatch batch;
      try {
        batch = await _fetchFrom(
          source,
          GridRequest(
            page: pages,
            loaded: items.length,
            filter: kept.filter,
            scope: scope,
            background: true,
            sent: sent,
            holds: (title) => titles.holds(title, items),
          ),
        );
      } on Object catch (failure) {
        final shown = _refreshing(scope);
        if (shown != null) _refreshFailed(shown, scope, pages, failure);
        return;
      }
      if (_refreshing(scope) == null) return;
      final ended = pages > 0 && batch.items.isEmpty;
      items.addAll(batch.items);
      sent += batch.sent;
      more = batch.more && !ended;
      pages++;
    } while (more && pages < kept.pages);
    final offline = items.isEmpty && !more && await _isOffline(scope);
    final shown = _refreshing(scope);
    if (shown == null) return;
    if (offline) {
      _refreshFailed(shown, scope, pages - 1, _noConnection);
      return;
    }
    _refreshed(
      shown,
      scope,
      items,
      titles: titles,
      sent: sent,
      pages: pages,
      more: more,
    );
  }

  /// The state the background refresh under [scope] lands on, or null when
  /// it may not: its scope was cancelled, or is not the refresh in flight.
  /// The state is read before the scope is compared, as [_landing] reads it,
  /// so a source that changed in this turn builds the controller first, and
  /// that build cancels the refresh.
  GridPageState? _refreshing(CallScope scope) {
    if (scope.isCancelled) return null;
    final shown = state;
    return identical(scope, _refresh) ? shown : null;
  }

  /// Replaces [shown]'s list whole with [items], the refresh's [pages]
  /// pages, with their [titles] and how many entries they were [sent],
  /// stamped now, more or done as its last page said, or [GridPhase.empty]
  /// with none and no more: the list a person's paging would have shown. A
  /// page asked while the refresh ran is asked now.
  void _refreshed(
    GridPageState shown,
    CallScope scope,
    List<BrowseItem> items, {
    required _ListTitles titles,
    required int sent,
    required int pages,
    required bool more,
  }) {
    _refresh = null;
    _settle(scope);
    _titles = titles;
    _sent = sent;
    _pages = pages;
    _fetchedAt = clock.now();
    _generation++;
    state = items.isEmpty && !more
        ? GridPageState(
            phase: GridPhase.empty,
            filter: shown.filter,
            generation: _generation,
          )
        : GridPageState(
            phase: GridPhase.loaded,
            items: List.unmodifiable(items),
            paging: more ? GridPaging.more : GridPaging.done,
            filter: shown.filter,
            generation: _generation,
          );
    _askMoreDue();
  }

  /// The background refresh under [scope] failed at [page] with [failure],
  /// over [shown].
  ///
  /// `GridUnavailable` is the source saying the grid can't be shown, not that
  /// it failed for now, as when the provider no longer lists the section: the
  /// grid shows it unavailable, as page 0 would, and the write-through
  /// forgets the list (Ruling 3E-31). Any other failure leaves the old list
  /// and its stamp, so the next return tries again, and a page asked while
  /// the refresh ran is asked now. It is logged by its type alone, whatever
  /// it is, since nothing shows it and its message may quote an address.
  void _refreshFailed(
    GridPageState shown,
    CallScope scope,
    int page,
    Object failure,
  ) {
    _refresh = null;
    _settle(scope);
    if (failure is GridUnavailable) {
      _moreDue = false;
      state = GridPageState(
        phase: GridPhase.unavailable,
        filter: shown.filter,
        generation: _generation,
      );
      return;
    }
    talker.warning(
      'Grid page: the background refresh of a ${target.runtimeType} failed '
      'at page $page (${failure.runtimeType})',
    );
    _askMoreDue();
  }

  /// Asks for the next page once a background refresh has ended, when a
  /// [loadMore] came while it ran and the grid it ended on may page on: a
  /// refresh that lands an equal list tells the page nothing (`generation` is
  /// outside the state's equality), and one that fails sets no state, so the
  /// page would never ask again (Ruling 3E-31).
  void _askMoreDue() {
    if (!_moreDue) return;
    _moreDue = false;
    final shown = state;
    if (shown.phase == GridPhase.loaded && shown.paging == GridPaging.more) {
      _fetchNext(shown);
    }
  }
}

/// The titles of one list, which only grows: what its requests' `holds` asks.
///
/// Each title is read once, when a source first asks after it came, so a
/// source that never asks costs nothing, and one that asks for every entry of
/// a page looks each up in a set.
final class _ListTitles {
  /// The titles read so far, by `titleIdOf`.
  final Set<String> _ids = {};

  /// How many of the list's items they are.
  int _read = 0;

  /// Whether [items], the list as far as it goes now, has [title].
  bool holds(TitleTarget title, List<BrowseItem> items) {
    for (; _read < items.length; _read++) {
      _ids.add(titleIdOf(items[_read].target));
    }
    return _ids.contains(titleIdOf(title));
  }
}
