/// The add-ons' search as a grid (plan 3S, decision 28): Explore's search over
/// the Stremio add-ons.
library;

import 'dart:async' show Completer, StreamSubscription, Timer;

import 'package:riverpod_annotation/riverpod_annotation.dart' show Ref;
import 'package:sky_core/sky_core.dart'
    show ExploreSearchGrid, ExtensionId, StremioTitle, TitleTarget;
import 'package:sky_extensions/sky_extensions.dart'
    show
        CallError,
        CallResult,
        CallScope,
        CallValue,
        ExtensionNeedsPerson,
        StremioMetaPreview,
        StremioRuntime,
        StremioSearchBatch;
import 'package:skystream/common/browse/browse_item.dart';
import 'package:skystream/common/browse/grid_source.dart';
import 'package:skystream/common/extensions/browsable_catalogs.dart'
    show BrowsableCatalogs, BrowsableCatalogsListed, browsableCatalogsProvider;
import 'package:skystream/common/extensions/failure_reason.dart';
import 'package:skystream/common/extensions/host_checks.dart';
import 'package:skystream/common/extensions/stremio_addon_ref.dart';
import 'package:skystream/common/extensions/stremio_browse_items.dart'
    show stremioBrowseItemOf;
import 'package:skystream/common/extensions/stremio_providers.dart'
    show stremioRuntimeProvider;
import 'package:skystream/common/search/search_order.dart';

/// The source of [target]'s grid over the add-ons: a [StremioSearchGridSource]
/// whose search runs under a scope this case makes, and ends with it, since a
/// source has no end of its own.
///
/// The add-ons' comings and goings build it again only where it found none to
/// ask, once there is one: titles that show stay.
GridSource stremioSearchGridSourceOf(Ref ref, ExploreSearchGrid target) {
  final scope = CallScope();
  ref.onDispose(scope.cancel);
  // The container, not this build's ref, which is gone once the source is.
  final container = ref.container;
  final source = StremioSearchGridSource(
    query: target.query,
    runtime: () => container.read(stremioRuntimeProvider),
    checks: ref.read(hostChecksProvider),
    noAddons: () => _anyOn(container.read(browsableCatalogsProvider)) == false,
    scope: scope,
  );
  ref.listen(browsableCatalogsProvider, (_, next) {
    if (source._foundNone && (_anyOn(next) ?? false)) ref.invalidateSelf();
  });
  return source;
}

/// Whether an add-on is switched on, as Explore reads it from [catalogs], or
/// null while that isn't known, as one still registers.
bool? _anyOn(BrowsableCatalogs catalogs) => switch (catalogs) {
  BrowsableCatalogsListed(:final hasAddons) => hasAddons,
  _ => null,
};

/// The titles the add-ons have for a query (plan 3S, decision 28).
///
/// - **One search.** The add-ons are asked once, all together
///   (`StremioRuntime.search`), and answer one by one. The first answer with
///   titles waits for the others, at most [kOtherListsWait], and they become
///   one page in one order, whoever was first ([nearestFirst]). After it a page
///   is the next answer that brings something new, in that order too, and goes
///   to the end: nothing that shows moves. The pager asks on while less than a
///   screen is left.
/// - **Page 0** always starts a new search and ends the one before, so its
///   Retry asks again.
/// - **A later page** goes on with the search that runs, and starts one when
///   none does, as over a list that a tab switch kept.
/// - **A title that two add-ons have** is there once, and opens from the one
///   it stands first for: a later answer leaves out what the list has already,
///   from any add-on.
/// - **The end** is when every add-on has answered. A search that all of them
///   failed is a failure; one that some failed is not. It is a site's check,
///   with the host, where one of them waits for one that a person can pass: the
///   first of them.
/// - **With no add-on switched on** nobody is asked. Page 0 is
///   [GridUnavailable], and the page says so; a list that shows keeps its
///   titles, as a later page ends it and a background one fails.
/// - **Posters alone:** the answers of many catalogs come together, so an
///   item's own shape doesn't count here ([BrowseItem.asPoster]).
///
/// The search outlives the page that started it, so it isn't a page's scope it
/// runs under, but [scope], which whoever made the source ends. A page that is
/// no longer wanted stops waiting, and what comes is the next one's.
///
/// Equal only to itself: it holds the search that runs.
final class StremioSearchGridSource implements EveryAddonGridSource {
  StremioSearchGridSource({
    required this._query,
    required this._runtime,
    required this._checks,
    required this._noAddons,
    required this._scope,
  });

  final String _query;

  final StremioRuntime Function() _runtime;

  final HostChecks _checks;

  /// Whether no add-on is switched on now.
  final bool Function() _noAddons;

  final CallScope _scope;

  /// Whether the page was last told that there is no add-on to ask.
  bool _foundNone = false;

  /// The search that runs, or the last one until its end has been said.
  _Search? _search;

  @override
  String? get title => null;

  @override
  String? get subtitle => null;

  @override
  List<GridFilter> get filters => const [];

  @override
  String? get initialFilter => null;

  /// Two caption lines: a card's years under its title.
  @override
  int get captionLines => 2;

  @override
  Future<GridBatch> fetch(GridRequest request) async {
    if (request.page == 0) {
      _end();
      final none = _noAddons();
      if (none && request.background) {
        throw const GridFetchFailed(FailureReason.other);
      }
      _foundNone = none;
      if (none) throw const GridUnavailable();
    }
    final search = _search ??= _Search(_runtime(), _query, _scope);
    while (true) {
      final items = search.take(request.holds);
      if (items.isNotEmpty) {
        return GridBatch(items: items, more: !search.isOver);
      }
      if (search.isOver) {
        if (identical(_search, search)) _search = null;
        final failure = search.failure;
        if (failure != null) {
          final host = search.hostToVerify(_checks);
          throw GridFetchFailed(
            host == null ? failure : FailureReason.needsCheck,
            host: host,
          );
        }
        return const GridBatch(items: [], more: false);
      }
      await Future.any([search.changed, request.scope.whenCancelled]);
      // Nobody waits for the page: what comes is the next one's.
      if (request.scope.isCancelled) {
        return const GridBatch(items: [], more: true);
      }
    }
  }

  /// Ends the search that runs, if any.
  void _end() {
    _search?.end();
    _search = null;
  }

  /// Never the query.
  @override
  String toString() => 'StremioSearchGridSource(${_query.length} characters)';
}

/// A title an add-on found, and its card.
typedef _Found = (StremioMetaPreview, BrowseItem);

/// One search of the add-ons: what has come and no page has taken yet.
final class _Search {
  _Search(StremioRuntime runtime, String query, CallScope scope)
    : _searched = SearchedTitle(query),
      _asked = {
        for (final (addon, _) in runtime.searchCatalogs)
          stremioAddonRef(addon.id),
      } {
    _answers = runtime.search(query, scope: scope).listen(_hear, onDone: _over);
  }

  final SearchedTitle _searched;

  /// The add-ons that are asked, by their refs.
  final Set<String> _asked;

  late final StreamSubscription<CallResult<StremioSearchBatch>> _answers;

  /// The answers no page has taken yet.
  final List<AnsweredList<_Found>> _waiting = [];

  /// Ends the first answer's wait for the others.
  Timer? _wait;

  /// Whether that wait is over: [take] gives nothing before.
  bool _waited = false;

  /// Whether some catalog has answered, with titles or none.
  bool _answered = false;

  FailureReason? _failure;

  /// The add-ons that failed on a site's check, in the order they did.
  final Set<ExtensionId> _checked = {};

  Completer<void> _change = Completer<void>();

  /// Whether every add-on has answered.
  bool isOver = false;

  /// Completes at the next answer, or at the end.
  Future<void> get changed => _change.future;

  /// Why the search failed, or null while some add-on answered or none was
  /// asked: the reason they share, else [FailureReason.other].
  FailureReason? get failure => _answered ? null : _failure;

  /// The host of the first add-on that failed on its site's check and still
  /// waits for it, as [checks] stand now, or null for none.
  String? hostToVerify(HostChecks checks) {
    for (final addon in _checked) {
      if (checks.hostToVerify(addon, null) case final host?) return host;
    }
    return null;
  }

  /// The titles that wait and that the list doesn't have, as [held] says, each
  /// once and the nearest first; none while the first answer waits for the
  /// others. A title is the same whichever add-on lists it, by its type and its
  /// id, while [held] knows it by its add-on too: so it is asked for each.
  List<BrowseItem> take(bool Function(TitleTarget title) held) {
    if (!_waited) return const [];
    final taken = <(String, String)>{};
    final items = <BrowseItem>[];
    for (final (title, item) in nearestFirst(_waiting)) {
      if (!taken.add((title.type, title.id))) continue;
      final has = _asked.any(
        (ref) => held(StremioTitle(title.type, title.id, addonRef: ref)),
      );
      if (!has) items.add(item);
    }
    _waiting.clear();
    return List.unmodifiable(items);
  }

  void end() {
    _answers.cancel();
    _over();
  }

  void _hear(CallResult<StremioSearchBatch> answer) {
    switch (answer) {
      case CallValue(value: final batch):
        _answered = true;
        final addonRef = stremioAddonRef(batch.addon.id);
        if (batch.items.isNotEmpty) {
          _waiting.add(
            AnsweredList(
              _searched,
              place: batch.place,
              titles: [
                for (final preview in batch.items)
                  (
                    preview,
                    stremioBrowseItemOf(preview, addonRef: addonRef).asPoster(),
                  ),
              ],
              nameOf: (found) => found.$2.title,
              yearOf: (found) => found.$2.year,
            ),
          );
          if (!_waited) _wait ??= Timer(kOtherListsWait, _endWait);
        }
      case CallError(failure: final failure):
        if (failure is ExtensionNeedsPerson) _checked.add(failure.extension);
        final reason = failureReasonOf(failure);
        final before = _failure;
        _failure = before == null || before == reason
            ? reason
            : FailureReason.other;
    }
    _tell();
  }

  void _over() {
    if (isOver) return;
    isOver = true;
    _endWait();
  }

  void _endWait() {
    _wait?.cancel();
    _waited = true;
    _tell();
  }

  void _tell() {
    final change = _change;
    _change = Completer<void>();
    change.complete();
  }
}
