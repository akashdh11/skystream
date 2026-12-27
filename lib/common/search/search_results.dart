/// One query's sections, kept (plan 3G, Ruling 3G-7): [SearchResults], a
/// keep-alive holder of the search's [SearchResultsState], across a tab
/// switch and a covering page.
///
/// - **Its fan-out pauses while nothing watches it** (Ruling 3G-7's life): a
///   tab switch disposes the search screen's controller, and a covering page
///   pauses the screen's watch, which deactivates the controller's listen.
///   The holder, inactive, pauses its fan-out at `ref.onCancel`, so no waiting
///   call starts while Search is away or covered; a running call lands and is
///   kept. A listener's return resumes it a microtask on, after a build made
///   while nothing watched the holder too, which [PressureDrop]'s priming
///   covers (Rulings 3G-45 and 3G-119).
/// - **It keeps the searchable view active itself** (Ruling 3G-46), and hears
///   every change of it while Search is away.
/// - **It drops at a critical memory warning** by 3H's [PressureDrop]: at once
///   while nothing watches it, else once its last watcher goes.
/// - **What the person chose outlives a drop** (Ruling 3G-118):
///   [SearchLastChoice], a second keep-alive beside it that the drop leaves
///   alone, keeps it, so the run after a drop asks the providers the person
///   last chose. The scope of a query follows from it and from the view
///   ([SearchChoice.scopeIn]; plan 3I, decision 2).
/// - **Nothing refreshes it in the background:** a search is an answer to a
///   question asked at a time; a submit runs it again.
/// - **A clear empties it** (plan 3T, Ruling 3T-10): Back's on a TV, through
///   Search's controller. The query is cancelled with every scope and its
///   checks ended; the choice stays.
/// - **It owns the query's bot checks** (Ruling 3G-8; plan 3I, decisions 12
///   to 14): a [SearchChecks] a query, which follows the sites its providers
///   met a check of while Search shows, and never while it's away. The state
///   holds its rows, and whether they are open.
library;

import 'dart:async' show scheduleMicrotask;

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart'
    show immutable, listEquals, visibleForTesting;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart'
    show AniListTitle, ProviderTitle, StremioTitle, TitleTarget, TmdbTitle;
import 'package:sky_extensions/sky_extensions.dart' show CallPriority;
import 'package:skystream/common/extensions/extension_providers.dart'
    show extensionSchedulerProvider;
import 'package:skystream/common/extensions/host_checks.dart'
    show HostChecks, hostChecksProvider;
import 'package:skystream/common/extensions/search_fan_out.dart';
import 'package:skystream/common/extensions/search_sources.dart'
    show searchSourcesProvider;
import 'package:skystream/common/extensions/searchable_providers.dart'
    show SearchableProviders, searchableProvidersProvider;
import 'package:skystream/common/lifecycle/pressure_drop.dart';
import 'package:skystream/common/search/search_checks.dart';
import 'package:skystream/common/search/search_choice.dart';
import 'package:skystream/common/search/search_scope.dart';
import 'package:skystream/common/search/search_title_filter.dart'
    show keptTitlesOf;

part 'search_results.g.dart';

/// The last query's generation, or the last clear's (plan 3T, Ruling 3T-10):
/// a counter of the app's that only grows, one for every holder and every
/// build, never reset by a drop or a rebuild (Ruling 3G-7).
int _lastGeneration = 0;

/// What the person chose last (plan 3I, decision 4; Ruling 3G-118), kept for
/// the session beyond [SearchResults]' drop, which leaves it alone: in memory
/// only, never stored.
///
/// [SearchResults] keeps in it each choice it is given, and what is left of one
/// as the providers change ([SearchChoice.within]). A submit reads it, so the
/// run after a drop asks what the person last chose, never every provider.
/// Search's controller listens to it, and shows it whether a query is held or
/// not (Rulings 3G-118, amended, and 3G-127). It is a provider, not a top-level
/// variable, so that each container keeps its own, and tests that share an
/// isolate share none.
@Riverpod(keepAlive: true)
final class SearchLastChoice extends _$SearchLastChoice {
  @override
  SearchChoice build() => const SearchChoice();

  /// Keeps [choice] as the last one.
  void keep(SearchChoice choice) => state = choice;
}

/// One query's sections, kept for the session (Ruling 3G-7).
///
/// **`build()`:** the empty state, and one holder, [_Results], held for the
/// drop. The build hears the searchable-providers view through a listen of
/// the container's, closed at the build's disposal, handing each value to
/// the running fan-out's `update` (Ruling 3G-46). A `ref.listen` of its own
/// would be deactivated while nothing watches the holder (riverpod 3.4.3's
/// `element.dart:1008-1012`), which leaves the view inactive, its stream
/// paused, whenever nothing else listens to it: a critical warning can drop
/// Home's feed while Home is away. So the holder keeps the view active itself
/// while its build lives, and hears every change while Search is away: a
/// provider that leaves the view meanwhile has its waiting or held ask
/// withdrawn then, never sent at the return (Rulings 3G-41 and 3G-43). The
/// paused fan-out sends nothing meanwhile: a joining SkyStream or CloudStream
/// entry waits at the pacer, and Nuvio's request and a Stremio add-on's ask
/// are held (Rulings 3G-5 and 3G-43).
///
/// **The return** (`ref.onResume`): the callback only schedules a microtask,
/// since a lifecycle callback may not read, set state or invalidate
/// (`ref.dart:231-243`). The microtask, if the holder is still watched and
/// still the current build's, reads the view, hands it to `update`, resumes
/// the fan-out, and follows the query's bot checks again
/// ([SearchChecks.follow]; Ruling 3G-8). So a read of the holder, a
/// momentary listen that resumes and cancels it within one call
/// (`provider_container.dart:1067-1075`), asks nothing and listens to
/// nothing: its microtask finds the holder unwatched.
///
/// **The query's bot checks** (Ruling 3G-8; plan 3I, decisions 12 to 14) are
/// a [SearchChecks] of its own, given the sections the fan-out asked in the
/// scope and its `askAgain`: which sites have a row, Verify and which
/// sections run again once a site cleared are its to know. The holder tells
/// it when the sections or the scope change, follows it from the submit while
/// something watches the holder, leaves it at `ref.onCancel`, which touches
/// neither `ref` nor `state`, and follows it again only in the return's
/// microtask, never in the callback. Its rows, and whether they are open, are
/// the state's. A new query, a clear, a drop and a disposal end it; a Verify
/// that runs goes on to the next query's.
///
/// **The priming** (Ruling 3G-45) is [PressureDrop]'s, shared with Home's
/// holders (Ruling 3G-119): after a drop under a covering page, the covered
/// screen's rebuild builds the holder with no listener coming or going, as
/// its paused watch flushes the controller's listen, and the pop would bring
/// no `onResume`: a fan-out made paused before it would never resume. The
/// build hands `holdForDrop` its momentary listen of the holder through the
/// container, which the drop's protocol takes once, a microtask on, while
/// the build is still the current one, open and unwatched.
///
/// **Watched** is Home's predicate, read live: `built.mounted &&
/// !built.isPaused` of the build's own `ref`. It is no flag that events set.
/// After a drop, whatever reaches the holder first builds it again: a
/// listener that comes back by reactivation (a pushed page popped) builds it
/// under an active listen, with no `onResume` and no new listener (Ruling
/// 3G-31's N2); a read, or a covered screen's rebuild, builds it while
/// nothing watches it ([PressureDrop]'s priming).
@Riverpod(keepAlive: true)
final class SearchResults extends _$SearchResults
    with PressureDrop<_Results, SearchResultsState, SearchResultsState> {
  @override
  SearchResultsState build() {
    holdNone();
    final built = ref;
    final results = _Results(
      // The build is still the holder's current one.
      current: () => built.mounted,
      // Something watches the holder: an active listener (Ruling 3G-7).
      active: () => !built.isPaused,
      hostChecks: ref.read(hostChecksProvider),
    );
    ref.onDispose(results.close);
    // Held as this build's, registered on the memory-pressure bus, its leave
    // at `ref.onCancel`, which pauses the fan-out, and its return primed with
    // a momentary listen of the holder (Rulings 3G-45 and 3G-119).
    holdForDrop(
      results,
      listenOnce: () => built.container
          .listen<SearchResultsState>(searchResultsProvider, (_, _) {})
          .close(),
    );
    // The view, from the build on, listened to from the container, which
    // keeps it active while Search is away (Ruling 3G-46). The value the
    // listen fires with as it starts is only kept: no query runs yet, and
    // the state is the empty state's, scoped to All.
    var building = true;
    final viewListen = ref.container.listen<AsyncValue<SearchableProviders>>(
      searchableProvidersProvider,
      (_, next) {
        final view = next.value;
        if (view == null) return;
        if (building) {
          results.view = view;
        } else {
          _heard(results, view);
        }
      },
      fireImmediately: true,
    );
    ref.onDispose(viewListen.close);
    building = false;
    ref.onResume(() => results.back(() => _comeBack(results)));
    return const SearchResultsState();
  }

  /// Runs [query], trimmed, across the view: a blank one is ignored, and the
  /// query running before is cancelled first, every scope of it with it.
  ///
  /// The new query takes a new generation, the time by package:clock, and the
  /// scope of what the person chose last ([SearchLastChoice]), kept beyond a
  /// drop too (Ruling 3G-118). A [choice] that is given goes before it, and is
  /// the last one from then on. Its fan-out asks at `onScreen`, with the title
  /// words as its keep, and is made paused while nothing watches the holder: it
  /// then asks nothing until a listener's return.
  ///
  /// It does nothing while the holder holds no open build: once it has
  /// dropped, or its build was disposed, until something builds it again (a
  /// watcher's return, a read, or a covered screen's rebuild).
  void submit(String query, {SearchChoice? choice}) {
    final results = holder;
    if (results == null || results.closed) return;
    final trimmed = query.trim();
    if (trimmed.isEmpty) return;
    results.endQuery();
    final scope = _settle(
      choice ?? ref.read(searchLastChoiceProvider),
      results.view,
    );
    final generation = ++_lastGeneration;
    // Before the first request: one may meet a site's check, or be refused
    // by one it knows, as it is asked.
    final submittedAt = clock.now();
    late final SearchFanOut fanOut;
    late final SearchChecks checks;
    fanOut = SearchFanOut(
      query: trimmed,
      providers: results.view ?? const SearchableProviders([]),
      sources: ref.read(searchSourcesProvider),
      scheduler: ref.read(extensionSchedulerProvider),
      onChange: (sections) {
        if (results.closed || !identical(results.fanOut, fanOut)) return;
        state = state._with(sections: sections);
        checks.sectionsChanged();
      },
      keep: keptTitlesOf,
      scope: scope,
      priority: CallPriority.onScreen,
      paused: !results.watched,
    );
    checks = SearchChecks(
      checks: results.hostChecks,
      since: submittedAt,
      sections: () => fanOut.askedSections,
      askAgain: fanOut.askAgain,
      onChange: () =>
          state = state._with(checks: checks.rows, checksOpen: checks.open),
      after: results.checks,
    );
    results
      ..fanOut = fanOut
      ..checks = checks;
    state = SearchResultsState(
      query: trimmed,
      scope: scope,
      generation: generation,
      submittedAt: submittedAt,
      sections: fanOut.sections,
    );
    if (results.watched) checks.follow();
  }

  /// Clears the search (plan 3T, Ruling 3T-10's rung 2, Back's on a TV
  /// through Search's controller): [submit]'s start with no new run.
  ///
  /// - **The query running** is cancelled, every scope of it with it, and
  ///   let go, so none of its late answers is taken up.
  /// - **Its bot checks** end with it, their rows gone.
  /// - **The state** becomes the empty one, its query blank, under a new
  ///   generation, as a new query takes one: what is keyed by the last
  ///   query's starts anew.
  ///
  /// [SearchLastChoice] is left alone, so the next submit asks as the last
  /// query did, and Search shows so meanwhile. It
  /// asks nothing and writes nothing, and a Verify running goes on, as at a
  /// new query. It does nothing while the holder holds no open build: once
  /// it has dropped, or its build was disposed.
  void clear() {
    final results = holder;
    if (results == null || results.closed) return;
    results.endQuery();
    state = SearchResultsState(generation: ++_lastGeneration);
  }

  /// Takes up [choice], what the person chose, or what is left of it among the
  /// view's providers: kept beyond a drop ([SearchLastChoice]), and the running
  /// query narrowed or widened to its scope (Ruling 3G-6), the fan-out's own
  /// `setScope`. It does nothing while the holder holds no open build.
  void choose(SearchChoice choice) {
    final results = holder;
    if (results == null || results.closed) return;
    final scope = _settle(choice, results.view);
    _showScope(scope);
    results.fanOut?.setScope(scope);
    results.checks?.sectionsChanged();
  }

  /// Runs the section keyed [sectionId] again, as the fan-out's `retry`
  /// does: only a section in the scope that was asked, and failed or was
  /// cut short.
  void retry(String sectionId) {
    final results = holder;
    if (results == null || results.closed) return;
    results.fanOut?.retry(sectionId);
  }

  /// Runs every failed or cut-short section in the scope again, and nothing
  /// else.
  void retryFailed() {
    final results = holder;
    if (results == null || results.closed) return;
    final fanOut = results.fanOut;
    if (fanOut == null) return;
    final sections = fanOut.sections;
    for (final section in sections) {
      if (!fanOut.scope.includes(section.provider)) continue;
      if (section.status == SearchSectionStatus.failed ||
          section.status == SearchSectionStatus.cutShort) {
        fanOut.retry(section.provider.id);
      }
    }
  }

  /// Shows [host]'s check to a person (Verify): whether the host cleared
  /// ([SearchChecks.verify]). It does nothing while the holder holds no open
  /// build.
  Future<bool> verify(String host) =>
      holder?.checks?.verify(host) ?? Future.value(false);

  /// Shows each check that needs the person, one after the other
  /// ([SearchChecks.verifyAll]), while the page that asks [stands].
  Future<void> verifyAll({required Future<bool> Function() stands}) async =>
      holder?.checks?.verifyAll(stands: stands);

  /// Takes back the person's "Don't open this automatically" for [host]
  /// ([SearchChecks.unsilence]).
  void unsilence(String host) => holder?.checks?.unsilence(host);

  /// Opens the query's check rows, or closes them: closed at first, and with
  /// a new query ([SearchChecks.open]).
  void setChecksOpen({required bool open}) => holder?.checks?.open = open;

  /// The running query's fan-out, for tests: none before a query, and none
  /// once the holder has dropped.
  @visibleForTesting
  SearchFanOut? get debugFanOut => holder?.fanOut;

  /// The drop's own state (Ruling 3G-7), which [PressureDrop] sets at a
  /// critical warning: at once while nothing watches the holder, else once
  /// its last watcher goes; `background` keeps it. The drop, in this order:
  /// 1. [SearchResultsState.droppedState], which `build()` never returns;
  /// 2. the fan-out cancelled, every hit and the view let go;
  /// 3. `ref.invalidateSelf()`, which on a paused provider runs its disposers
  ///    and schedules no rebuild, so the holder keeps only the dropped state
  ///    until something builds it again: a watcher's return, a read, or a
  ///    covered screen's rebuild, the last two while nothing watches it.
  @override
  SearchResultsState get droppedState => SearchResultsState.droppedState;

  /// The view [view], heard by [results]'s build after it started: kept, and
  /// handed to the running fan-out in one step with the scope it leads to; what
  /// is left of the person's choice in it is the choice from here on.
  void _heard(_Results results, SearchableProviders view) {
    if (results.closed) return;
    results.view = view;
    final scope = _settle(ref.read(searchLastChoiceProvider), view);
    _showScope(scope);
    results.fanOut?.update(view, scope: scope);
    results.checks?.sectionsChanged();
  }

  /// The return, a microtask after the listener came back, once [results] is
  /// found still watched, which holds it the current build's: the view as it
  /// stands, which the build's own listen has heard already (Ruling 3G-46),
  /// handed to the fan-out again, which then resumes; then the bot checks
  /// followed again (Ruling 3G-8).
  void _comeBack(_Results results) {
    if (ref.read(searchableProvidersProvider).value case final view?) {
      _heard(results, view);
    }
    results.fanOut?.resume();
    results.checks?.follow();
  }

  /// The state's scope made [scope], while it holds a query.
  void _showScope(SearchScope scope) {
    if (state.query.isEmpty || state.scope == scope) return;
    state = state._with(scope: scope);
  }

  /// Keeps what is left of [choice] in [view] as the person's last, and
  /// answers the scope a query runs under for it.
  SearchScope _settle(SearchChoice choice, SearchableProviders? view) {
    final left = choice.within(view);
    if (left != ref.read(searchLastChoiceProvider)) {
      ref.read(searchLastChoiceProvider.notifier).keep(left);
    }
    return left.scopeIn(
      view,
      tmdb: ref.read(searchSourcesProvider).canSearchTmdb,
    );
  }
}

/// One query's sections, as [SearchResults] keeps them (Ruling 3G-7), and
/// its check rows (Ruling 3G-8).
///
/// A hand-written value (Ruling 2J-11): equal by every field, its [sections]
/// and [checks] by `listEquals`. Its [toString] holds counts alone: no
/// query, title, host or address.
@immutable
final class SearchResultsState {
  const SearchResultsState({
    this.query = '',
    this.scope = const SearchScope.all(),
    this.generation = 0,
    this.submittedAt,
    this.sections = const [],
    this.checks = const [],
    this.checksOpen = false,
    this.dropped = false,
  });

  /// The drop's own state, which `build()` never returns: dropped, nothing
  /// known yet. Whatever builds the holder again, a watcher's return, a read
  /// or a covered screen's rebuild, builds the empty state.
  static const SearchResultsState droppedState = SearchResultsState(
    dropped: true,
  );

  /// The query, trimmed: empty before the first.
  final String query;

  /// The sections it asks: All, or Only one whose provider is in the view.
  final SearchScope scope;

  /// The query's number, from a counter that only grows: 0 before the first
  /// query of a build. A clear takes one too, its query blank
  /// ([SearchResults.clear]).
  final int generation;

  /// When it was submitted, by package:clock: null before the first.
  final DateTime? submittedAt;

  /// Its sections, in the view's order, each of `kSearchSectionMax` (100) hits
  /// at most.
  final List<SearchSection> sections;

  /// Its check rows ([SearchChecks.rows]): a row a site whose bot check its
  /// providers met, in the order they are shown; none while none did.
  final List<SearchCheck> checks;

  /// Whether the check rows are open ([SearchChecks.open]).
  final bool checksOpen;

  /// Whether the holder dropped at a critical memory warning: nothing is
  /// known until something builds it again.
  final bool dropped;

  /// This state with [scope], [sections], [checks] or [checksOpen] in place
  /// of its own.
  SearchResultsState _with({
    SearchScope? scope,
    List<SearchSection>? sections,
    List<SearchCheck>? checks,
    bool? checksOpen,
  }) => SearchResultsState(
    query: query,
    scope: scope ?? this.scope,
    generation: generation,
    submittedAt: submittedAt,
    sections: sections ?? this.sections,
    checks: checks ?? this.checks,
    checksOpen: checksOpen ?? this.checksOpen,
    dropped: dropped,
  );

  @override
  bool operator ==(Object other) =>
      other is SearchResultsState &&
      other.query == query &&
      other.scope == scope &&
      other.generation == generation &&
      other.submittedAt == submittedAt &&
      listEquals(other.sections, sections) &&
      listEquals(other.checks, checks) &&
      other.checksOpen == checksOpen &&
      other.dropped == dropped;

  @override
  int get hashCode => Object.hash(
    query,
    scope,
    generation,
    submittedAt,
    Object.hashAll(sections),
    Object.hashAll(checks),
    checksOpen,
    dropped,
  );

  @override
  String toString() {
    var hits = 0;
    for (final section in sections) {
      hits += section.hits.length;
    }
    return 'SearchResultsState(generation: $generation, scope: ${scope.kind}, '
        'sections: ${sections.length}, hits: $hits, checks: ${checks.length})';
  }
}

/// An estimate of the memory [state] holds, in bytes (Ruling 3G-7's bounds),
/// which the memory suite reports as `search_kept_kb`: 2 bytes per UTF-16
/// unit of every string it holds, 64 bytes a hit, and 256 a section.
///
/// The strings are the query, an Only scope's section id, each section's
/// provider's id, plugin, provider and name, and each hit's title, poster
/// address, poster headers' names and values, and every address and word
/// its target holds.
int searchResultsBytesOf(SearchResultsState state) {
  var units = state.query.length;
  var objects = 0;
  if (state.scope case SearchScopeOnly(:final sectionId)) {
    units += sectionId.length;
  }
  for (final section in state.sections) {
    final provider = section.provider;
    units +=
        provider.id.length +
        provider.plugin.id.length +
        (provider.provider?.length ?? 0) +
        provider.name.length;
    objects += 256;
    for (final hit in section.hits) {
      units += hit.title.length + (hit.posterUrl?.length ?? 0);
      for (final MapEntry(:key, :value)
          in hit.posterHeaders?.entries ?? const <MapEntry<String, String>>[]) {
        units += key.length + value.length;
      }
      units += _unitsOf(hit.target);
      objects += 64;
    }
  }
  return 2 * units + objects;
}

/// The UTF-16 units of every address and word [target] holds: a provider
/// title's plugin id, address, provider and name; a Stremio title's type,
/// id, add-on ref and name; a TMDB or an AniList title's name.
int _unitsOf(TitleTarget target) => switch (target) {
  ProviderTitle(:final plugin, :final address, :final provider, :final name) =>
    plugin.id.length +
        address.length +
        (provider?.length ?? 0) +
        (name?.length ?? 0),
  StremioTitle(:final type, :final id, :final addonRef, :final name) =>
    type.length + id.length + (addonRef?.length ?? 0) + (name?.length ?? 0),
  TmdbTitle(:final name) || AniListTitle(:final name) => name?.length ?? 0,
};

/// One build of [SearchResults], from its build to its close: the view as
/// last heard, the running query's fan-out and its bot checks, and the
/// return's microtask. Its low-memory drop is [PressureDrop]'s. It touches
/// neither `ref` nor `state`: whether its build is still the current one
/// ([_current]) and whether a listener is active ([_active]) are its build's
/// to read.
final class _Results extends PressureDropHolder {
  _Results({
    required bool Function() current,
    required bool Function() active,
    required this.hostChecks,
  }) : _current = current,
       _active = active;

  final bool Function() _current;
  final bool Function() _active;

  /// The app's host checks, as the build read them (Ruling 3G-8).
  final HostChecks hostChecks;

  /// The view as last heard: null until the view has given one, and once
  /// closed.
  SearchableProviders? view;

  /// The running query's fan-out: none before a query, and none once
  /// closed.
  SearchFanOut? fanOut;

  /// The running query's bot checks: none before a query, and none once
  /// closed. A query that has ended leaves its own here, ended, for the next
  /// one's to take its running Verifies over.
  SearchChecks? checks;

  /// The returns so far: a microtask runs only the latest.
  int _returns = 0;

  bool _closed = false;

  @override
  bool get closed => _closed;

  /// Whether something watches the holder now: an active listener of this
  /// build, which is still the current one, and open.
  @override
  bool get watched => !_closed && _current() && _active();

  /// Search went (`ref.onCancel`): the fan-out pauses, so no waiting call
  /// starts while Search is away or covered; a running call lands and is
  /// kept. The bot checks are followed no more, their rows as they stand.
  @override
  void leave() {
    fanOut?.pause();
    checks?.leave();
  }

  /// The running query is over: its fan-out cancelled, every scope with it,
  /// and its bot checks ended.
  void endQuery() {
    fanOut?.cancel();
    fanOut = null;
    checks?.end();
  }

  /// A listener came back (`ref.onResume`): [comeBack] runs a microtask on,
  /// and only if the holder is then watched. So a read, whose momentary
  /// listen resumes and cancels the holder within one call, asks nothing.
  void back(void Function() comeBack) {
    if (_closed) return;
    final at = ++_returns;
    scheduleMicrotask(() {
      if (at == _returns && watched) comeBack();
    });
  }

  /// The drop's second step: closed, the fan-out cancelled, every hit and
  /// the view let go.
  @override
  void drop() => close();

  /// Closes it, at its build's disposal or its drop: its query over, and
  /// nothing held.
  void close() {
    if (_closed) return;
    _closed = true;
    endQuery();
    checks = null;
    view = null;
  }
}
