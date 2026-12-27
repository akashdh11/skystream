/// The Search-section grid's source (plan 3G, Ruling 3G-11): one section of
/// a query, all of it, as its View all opens it: the search's kept hits, or
/// the section searched alone.
library;

import 'dart:async'
    show Completer, StreamTransformer, scheduleMicrotask, unawaited;
import 'dart:ui' show Locale;

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart'
    show ExtensionId, ExtensionSystem, SearchSectionGrid, redactAddresses;
import 'package:sky_extensions/sky_extensions.dart'
    show
        CallPriority,
        CallResult,
        CallScope,
        ExtensionCancelled,
        ExtensionScheduler,
        FanOutPacer,
        StremioSearchBatch;
import 'package:skystream/common/browse/browse_item.dart';
import 'package:skystream/common/browse/grid_source.dart';
import 'package:skystream/common/extensions/extension_providers.dart'
    show extensionSchedulerProvider;
import 'package:skystream/common/extensions/failure_reason.dart'
    show FailureReason;
import 'package:skystream/common/extensions/host_checks.dart';
import 'package:skystream/common/extensions/search_fan_out.dart';
import 'package:skystream/common/extensions/search_sources.dart';
import 'package:skystream/common/extensions/searchable_providers.dart';
import 'package:skystream/common/home/home_providers.dart'
    show homeProviderOriginOf;
import 'package:skystream/common/l10n/app_locale.dart' show appLocaleProvider;
import 'package:skystream/common/l10n/app_texts.dart' show textsIn;
import 'package:skystream/common/search/search_results.dart'
    show SearchResultsState, searchResultsProvider;
import 'package:skystream/common/search/search_scope.dart';
import 'package:skystream/common/search/search_title_filter.dart'
    show keptTitlesOf;

/// [hit] as a grid's item (Ruling 3G-11): its title and target, its poster
/// with its headers, its type and its year.
BrowseItem browseItemOfHit(SearchHit hit) => BrowseItem(
  title: hit.title,
  target: hit.target,
  posterUrl: hit.posterUrl,
  artHeaders: hit.posterHeaders,
  type: hit.type,
  year: hit.year,
);

/// The source of [target]'s grid, `gridSourceProvider`'s case for a
/// [SearchSectionGrid] (Rulings 3G-11 and 3G-69). It goes by the section's
/// place in the searchable-providers view, listened to, as
/// `HomeProviders.resolve` places a Home provider:
/// - **the view has no value yet:** a [SearchSectionGridSource] with no
///   entry, whose page waits;
/// - **the view lists the section's entry,** ready or failed: a
///   [SearchSectionGridSource] over it. A failed one's section fails at once,
///   and so does its page;
/// - **the view lists it pending:** the same wait, as `resolve` places an
///   entry only once it is ready (lens A's Q2). Its slot would be searching
///   and never due, so nothing would be asked over it;
/// - **else, while the section's plugin registers,** unless the person switched
///   the section's provider off: the same wait. The
///   view then lists the plugin's one plugin-wide entry, pending, and none
///   of its providers yet. The wait is equal to the first, so a page that
///   waited for the view goes on waiting, and doesn't restart, when the
///   view's first value finds the plugin registering;
/// - **else** [UnavailableGridSource]: the provider was removed or switched
///   off, its plugin failed or no longer serves it, the add-on was removed,
///   or safe start lists nothing. The grid page's controller reads no kept
///   list over it (Ruling 3E-31).
///
/// The plugin is `homeProviderOriginOf`'s, which reads a SkyStream and a
/// CloudStream section's id. Neither a Stremio add-on's id nor Nuvio's names
/// a plugin, so neither waits: Nuvio's section is unavailable until its
/// scrapers are active.
///
/// It is built again, by `ref.invalidateSelf`, only when that place changes:
/// the section's own entry comes, goes or changes, its plugin starts or ends
/// registering, or the view's first value places it other than waiting.
/// Another entry's change builds nothing, since a new source restarts its
/// grid from page 0 (3E's rule, Ruling 3B-33).
///
/// The source reads the holder as a page asks, and the app's language as its
/// subtitle is read, both through the container: nothing in it listens to
/// either. The sources and the scheduler the search asks through are read
/// here, both the app's for its life.
GridSource searchSectionGridSourceOf(Ref ref, SearchSectionGrid target) {
  late final _Place place;
  final view = ref.listen<AsyncValue<SearchableProviders>>(
    searchableProvidersProvider,
    (_, next) {
      if (_placeOf(next, target) != place) ref.invalidateSelf();
    },
  );
  place = _placeOf(view.read(), target);
  return switch (place) {
    _Listed(:final entry) => _searchSourceOf(ref, target, entry),
    _Waiting() => _searchSourceOf(ref, target, null),
    _Gone() => const UnavailableGridSource(),
  };
}

/// [target]'s [SearchSectionGridSource] over [entry], or with none while its
/// place isn't known.
SearchSectionGridSource _searchSourceOf(
  Ref ref,
  SearchSectionGrid target,
  SearchableProvider? entry,
) {
  // The container, not this build's ref: a page asked of a source a moment
  // before it is built again still reads the holder, and the page reads the
  // subtitle of the source it shows.
  final container = ref.container;
  return SearchSectionGridSource(
    target: target,
    entry: entry,
    locale: () => container.read(appLocaleProvider),
    held: () => container.read(searchResultsProvider),
    sources: ref.read(searchSourcesProvider),
    scheduler: ref.read(extensionSchedulerProvider),
    checks: ref.read(hostChecksProvider),
  );
}

/// Where a Search section stands in the searchable-providers view (Ruling
/// 3G-69): what its grid's source is built over, compared at each change of
/// the view.
sealed class _Place {
  const _Place();
}

/// The view lists the section's [entry], ready or failed.
final class _Listed extends _Place {
  const _Listed(this.entry);

  final SearchableProvider entry;

  @override
  bool operator ==(Object other) => other is _Listed && other.entry == entry;

  @override
  int get hashCode => Object.hash(_Listed, entry);
}

/// The section's place isn't known yet: the view has no value, the
/// section's entry is pending, or its plugin registers.
final class _Waiting extends _Place {
  const _Waiting();
}

/// The view has no place for the section.
final class _Gone extends _Place {
  const _Gone();
}

/// [target]'s place in [view]: its entry, ready or failed; else a wait while
/// the view has no value, its entry is pending, or the section's plugin has a
/// pending plugin-wide entry and its provider isn't switched off (the tests
/// `HomeProviders.resolve` makes); else none.
_Place _placeOf(
  AsyncValue<SearchableProviders> view,
  SearchSectionGrid target,
) {
  final known = view.value;
  if (known == null) return const _Waiting();
  for (final entry in known.providers) {
    if (entry.id == target.section) {
      return entry.state == SearchableState.pending
          ? const _Waiting()
          : _Listed(entry);
    }
  }
  final origin = homeProviderOriginOf(target.section);
  if (origin != null && !known.isOff(origin.plugin, origin.provider)) {
    for (final entry in known.providers) {
      if (entry.plugin == origin.plugin &&
          entry.provider == null &&
          entry.state == SearchableState.pending) {
        return const _Waiting();
      }
    }
  }
  return const _Gone();
}

/// The source of a Search section's grid (Rulings 3G-11 and 3G-69):
/// [target]'s section of its query, whole, in one page.
///
/// - **Its layout** is known before any page: the title [target]'s name,
///   else its [entry]'s, else none, so the page gives its own; the
///   [subtitle], "Results for “query”", in the app's language as it is read
///   (Ruling 3G-70); no filter; and two caption lines, a card's year under
///   its title (R3-25).
/// - **Page 0** is the holder's kept hits (`searchResultsProvider`) when its
///   query is the target's and its section has hits: at once, a
///   `SynchronousFuture`, with no more. The holder is read as the page asks,
///   once: a momentary listen that resumes and cancels it within the one
///   call, so its return, a microtask on, finds it unwatched, and the read
///   starts none of the query's waiting calls while the grid covers Search
///   (Ruling 3G-7's return). A read that builds a dropped holder again gets
///   its empty state, whose priming a microtask on asks nothing either
///   (Ruling 3G-45).
/// - **Else the section is searched alone:** a [SearchFanOut] over its
///   [entry] alone, scoped to it (`SearchScope.only`), with the holder's
///   title words, its query's scope a child of the page's, and its calls at
///   `CallPriority.background` for a background page, else at
///   `CallPriority.onScreen` (M9). Its hits are the page, as items
///   ([browseItemOfHit]), with no more: a search answers one page (SRCH-13).
///   A Stremio add-on's section answers once its stream has closed, every
///   catalog's hits gathered, so no call of the page runs on after its
///   answer.
/// - **What else it comes to:** a failed section is [GridFetchFailed] with
///   its reason, and one cut short, as when its runtime closed, with
///   [FailureReason.other]; none is an empty page. Any of the three is
///   [FailureReason.needsCheck] with the host when the search met a check of
///   its provider's site that a person can pass. Nuvio's section, which
///   the fan-out gives none while TMDB has no key, is [GridUnavailable],
///   asking nothing.
/// - **With no [entry]** its place isn't known: the view has no value yet,
///   the section's entry is pending, or its plugin registers. Page 0 is
///   still the holder's kept hits when it has them (Ruling 3G-75), else its
///   page waits, and the source built again over the entry cancels it and
///   asks again. A section the view has no place for has no source of this
///   kind: its grid's is [UnavailableGridSource]
///   (`searchSectionGridSourceOf`).
/// - **The page's scope** is the search's parent, so its cancel ends every
///   call of the search at once. The fan-out tells nothing after its
///   parent's cancel, so the page ends on the cancel itself, with an
///   `ExtensionCancelled` the page drops. The source never cancels that
///   scope, nor the search: an answered page's calls have ended, and its
///   scope ends what is left as its next page settles, or as it goes.
/// - **A later page,** which no page asks for after one with no more, is
///   an empty one with no more, asking nothing.
///
/// It is equal by [target] and [entry], so a source built again over the
/// same entry, or a wait built again, is the same one to its page; the
/// subtitle, formatted as it is read, is no part of it. Its [toString] names
/// its target and its entry, never the query.
final class SearchSectionGridSource implements GridSource {
  /// [target]'s source over [entry], the view's for its section, with the
  /// app's language read through [locale], the holder through [held], and
  /// the search asking [sources] on [scheduler]'s lanes, and the host of a
  /// check in its way read from [checks].
  SearchSectionGridSource({
    required this.target,
    required this.entry,
    required Locale Function() locale,
    required SearchResultsState Function() held,
    required SearchSources sources,
    required ExtensionScheduler scheduler,
    required HostChecks checks,
  }) : _locale = locale,
       _held = held,
       _sources = sources,
       _scheduler = scheduler,
       _checks = checks;

  /// The grid's target: its query, its section and its name.
  final SearchSectionGrid target;

  /// The section's entry in the view, ready or failed, or null while its
  /// place isn't known: the view has no value yet, the entry is pending, or
  /// the section's plugin registers.
  final SearchableProvider? entry;

  final Locale Function() _locale;
  final SearchResultsState Function() _held;
  final SearchSources _sources;
  final ExtensionScheduler _scheduler;
  final HostChecks _checks;

  /// The target's name, else its entry's.
  @override
  String? get title => target.name ?? entry?.name;

  /// "Results for “query”", in the app's language as it is read
  /// (`appLocaleProvider`, kept alive, so the read makes nothing): a
  /// language change reaches a page that stays mounted, with no new source
  /// (Ruling 3G-70).
  @override
  String get subtitle => textsIn(_locale()).searchResultsFor(target.query);

  /// No filter: a section is one list.
  @override
  List<GridFilter> get filters => const [];

  @override
  String? get initialFilter => null;

  /// Two caption lines: a card's year under its title, as the row shows it.
  @override
  int get captionLines => 2;

  @override
  Future<GridBatch> fetch(GridRequest request) {
    if (request.page > 0) {
      return SynchronousFuture(const GridBatch(items: [], more: false));
    }
    final kept = _kept();
    if (kept != null) {
      return SynchronousFuture(GridBatch(items: kept, more: false));
    }
    final entry = this.entry;
    if (entry != null) return _search(entry, request);
    // No place yet: the page waits, and the source built again over the
    // section's entry cancels this page and asks again.
    return Completer<GridBatch>().future;
  }

  /// The holder's kept hits of the section, as items, when its query is the
  /// target's and the section has some; else null. The holder is read once,
  /// a momentary listen.
  List<BrowseItem>? _kept() {
    final held = _held();
    if (held.query != target.query) return null;
    for (final section in held.sections) {
      if (section.provider.id != target.section) continue;
      return section.hits.isEmpty ? null : _itemsOf(section.hits);
    }
    return null;
  }

  /// The section searched alone, through a fan-out over [entry] under
  /// [request]'s scope, at its priority: its answer once it is final.
  Future<GridBatch> _search(SearchableProvider entry, GridRequest request) {
    final answer = Completer<GridBatch>();
    final began = clock.now();
    final stremio = entry.system == ExtensionSystem.stremio;
    var streamClosed = false;
    late final SearchFanOut fanOut;

    // Without titles, for [reason], or null where nothing failed. A check of
    // the provider's site that a person can pass comes first: few runtimes say
    // so themselves, and a search that met one may end with nothing at all.
    void endEmpty(FailureReason? reason) {
      final host = _checks.hostToVerify(
        entry.plugin,
        entry.provider,
        began: reason == FailureReason.needsCheck ? null : began,
      );
      if (host != null) {
        answer.completeError(
          GridFetchFailed(FailureReason.needsCheck, host: host),
        );
      } else if (reason != null) {
        answer.completeError(GridFetchFailed(reason));
      } else {
        answer.complete(const GridBatch(items: [], more: false));
      }
    }

    // What the section came to, once it is final: a Stremio add-on's results
    // once its stream has closed.
    void settle(List<SearchSection> sections) {
      if (answer.isCompleted) return;
      SearchSection? section;
      for (final each in sections) {
        if (each.provider.id == target.section) section = each;
      }
      switch (section) {
        case null:
          answer.completeError(const GridUnavailable());
        case SearchSection(status: SearchSectionStatus.searching):
          return;
        case SearchSection(status: SearchSectionStatus.results, :final hits):
          if (stremio && !streamClosed) return;
          answer.complete(GridBatch(items: _itemsOf(hits), more: false));
        case SearchSection(status: SearchSectionStatus.none):
          endEmpty(null);
        case SearchSection(status: SearchSectionStatus.failed, :final failure):
          endEmpty(failure ?? FailureReason.other);
        case SearchSection(status: SearchSectionStatus.cutShort):
          endEmpty(FailureReason.other);
      }
    }

    fanOut = SearchFanOut(
      query: target.query,
      providers: SearchableProviders([entry]),
      sources: _StremioCloseSources(_sources, () {
        streamClosed = true;
        settle(fanOut.sections);
      }),
      scheduler: _scheduler,
      onChange: settle,
      keep: keptTitlesOf,
      scope: SearchScope.only(target.section),
      parent: request.scope,
      priority: request.background
          ? CallPriority.background
          : CallPriority.onScreen,
    );
    // The section as the fan-out made it, which it tells nobody: failed at
    // once for an entry that couldn't load, or none at all for Nuvio's while
    // TMDB has no key.
    settle(fanOut.sections);
    // The fan-out tells nothing after its parent's cancel, so the page ends
    // on the cancel itself.
    unawaited(
      request.scope.whenCancelled.then((_) {
        if (!answer.isCompleted) {
          answer.completeError(ExtensionCancelled(entry.plugin));
        }
      }),
    );
    return answer.future;
  }

  @override
  bool operator ==(Object other) =>
      other is SearchSectionGridSource &&
      other.target == target &&
      other.entry == entry;

  @override
  int get hashCode => Object.hash(SearchSectionGridSource, target, entry);

  @override
  String toString() => redactAddresses(
    'SearchSectionGridSource($target, ${entry?.id ?? 'waiting'})',
  );
}

/// [hits] as items, in order.
List<BrowseItem> _itemsOf(List<SearchHit> hits) =>
    List.unmodifiable(hits.map(browseItemOfHit));

/// [SearchSources] as they are, but that tell [_closed] once a Stremio
/// search's stream has closed: a microtask after the close has reached the
/// fan-out, which settles the add-on's section then with no change to tell
/// when it holds hits.
final class _StremioCloseSources implements SearchSources {
  _StremioCloseSources(this._sources, this._closed);

  final SearchSources _sources;
  final void Function() _closed;

  @override
  Future<ProviderAnswer> search(
    SearchableProvider provider,
    String query, {
    required CallScope scope,
    CallPriority priority = CallPriority.onScreen,
  }) => _sources.search(provider, query, scope: scope, priority: priority);

  @override
  List<ExtensionId> stremioCatalogs(Set<ExtensionId> addons) =>
      _sources.stremioCatalogs(addons);

  @override
  Stream<CallResult<StremioSearchBatch>> searchStremio(
    String query, {
    required Set<ExtensionId> addons,
    required CallScope scope,
    required FanOutPacer pacer,
  }) => _sources
      .searchStremio(query, addons: addons, scope: scope, pacer: pacer)
      .transform(
        StreamTransformer<
          CallResult<StremioSearchBatch>,
          CallResult<StremioSearchBatch>
        >.fromHandlers(
          handleDone: (sink) {
            sink.close();
            scheduleMicrotask(_closed);
          },
        ),
      );

  @override
  List<SearchHit> stremioHits(StremioSearchBatch batch) =>
      _sources.stremioHits(batch);

  @override
  bool get canSearchTmdb => _sources.canSearchTmdb;

  @override
  Future<List<SearchHit>> searchTmdb(
    String query, {
    required CallScope scope,
  }) => _sources.searchTmdb(query, scope: scope);
}
