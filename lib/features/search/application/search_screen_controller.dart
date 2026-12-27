/// Search's controller (plan 3G, Ruling 3G-9, with Rulings 3G-10, 3G-37,
/// 3G-38, 3G-48, 3G-52 and 3G-56; over plan 2J's, Rulings 2J-5 and 2J-6): the
/// Search tab's view state, made of the search's holder, the
/// searchable-providers view, the history and the field's text's
/// suggestions, and what a person does on Search.
library;

import 'dart:async' show scheduleMicrotask, unawaited;

import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderSubscription;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart' show ExtensionSystem, SearchSectionGrid;
import 'package:skystream/common/extensions/search_fan_out.dart'
    show SearchSection, SearchSectionStatus;
import 'package:skystream/common/extensions/search_sources.dart'
    show searchSourcesProvider;
import 'package:skystream/common/extensions/searchable_providers.dart';
import 'package:skystream/common/metadata/search_suggestions.dart'
    show searchSuggestionsProvider;
import 'package:skystream/common/navigation/app_navigator_provider.dart'
    show appNavigatorProvider;
import 'package:skystream/common/net/offline_probe.dart';
import 'package:skystream/common/search/search_checks.dart'
    show searchSectionsAtCheck, searchSectionsUnderCheck;
import 'package:skystream/common/search/search_history.dart';
import 'package:skystream/common/search/search_results.dart';
import 'package:skystream/common/search/search_choice.dart';
import 'package:skystream/common/search/search_scope.dart';
import 'package:skystream/common/search/search_summary.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/features/search/application/search_view_state.dart';

part 'search_screen_controller.g.dart';

/// The Search tab's state, and what a person does there (plan 3G, Ruling
/// 3G-9).
///
/// ## What it hears
///
/// It listens, with `fireImmediately`, to the search's holder
/// (`searchResultsProvider`, Ruling 3G-7), the searchable-providers view and
/// the history, and keeps each last value. It watches nothing (Ruling 2J-23,
/// I4), so nothing builds it again while it lives, and it never reads its own
/// state, which would flush what it listens to. A value heard during [build]
/// is only kept, and [build] makes the view of them; one heard after it is
/// shown once the microtasks queued then have run, the values of one turn in
/// one view, as Home's controller shows its own (`home_controller.dart`). A
/// listener may be told during a frame's build, as a covered screen's watch
/// resumes or a rotation builds it again, where no provider may change its
/// state; a microtask never runs inside a build.
///
/// A view built again passes through `AsyncLoading` with its last value,
/// which is kept (Ruling 2J-39 (5)): no section is dropped, and "no
/// extensions" never flashes. Before the view's first value the tab is at
/// rest.
///
/// It listens as well to the suggestions of the text the person types
/// (`searchSuggestionsProvider`, Ruling 3G-10), from [setText] on: a member
/// a text, so it closes the last text's subscription as the text changes,
/// which disposes that member, its wait and its request, and typing fast
/// asks TMDB once, for the last text. It listens only while it is watched: a
/// provider that listens while its own listener is paused makes an active
/// listen, which would start the member's wait under a covering page, so a
/// text told then is listened to at the controller's return ([_back]). The
/// suggestions heard are shown as the other values are, a microtask on. The
/// kept query [restore] hands over is the panel's text, for its recents, and
/// never a suggestion's: neither a tab's return nor a later pop asks TMDB
/// for a text the person didn't type (3G's final review, lens A's M1).
/// [endEdit] ends an edit with the typed text `''`, as [clear] does (Ruling
/// 3T-48), so neither it nor a later pop follows the query it gives back.
///
/// ## The view it makes
///
/// - **`providers`,** the entries a scope can name: the view's, in source
///   order, Nuvio's left out while TMDB has no key, read as each view is made
///   (`SearchSources.canSearchTmdb`, Rulings 3G-5, 3G-37 and 3G-38). The bar
///   and the picker read them as they are.
/// - **The scope's own:** the holder's sections in its scope (`sections`),
///   those that stand (`shown`: searching, with results, or cut short with
///   hits), their summary, and the check rows, which are the scope's already
///   (Ruling 3G-52).
/// - **What waits on a site's check** (plan 3I, decisions 9 and 12): a section
///   that ended without titles reads as searching while the check of a site
///   that names it is under way, so its place, its chip, the summary and the
///   phase all wait for it; once the check has ended without clearing, it
///   reads as it ended. `atCheck` holds those, and those whose site needs the
///   person.
/// - **The choice** (plan 3I, decisions 2 to 4): what the person chose last,
///   kept beyond a drop ([SearchLastChoice], listened to), or what is left of
///   it among the view's providers (Rulings 3G-118, amended, and 3G-127). So
///   from a return's first frame after a drop the bar draws what the restored
///   run asks, and the results' key, the generation and the choice, changes
///   only by its generation as that run comes. It is offered while providers of
///   both sorts are listed (`offersLive`), and then through a load or an
///   update, until every provider is known again.
/// - **The phase:** [SearchPhase.safeStart] under safe start;
///   [SearchPhase.noExtensions] once the view is known while `providers` are
///   none and the query has no section, and [SearchPhase.allOff] in its place
///   when the view lists nothing and the person switched off what it would
///   list; [SearchPhase.idle] with no query;
///   [SearchPhase.failed] while the view has failed before it gave any value,
///   so nothing can be searched (Ruling 3G-56: never searching);
///   [SearchPhase.searching] while the view isn't known yet or a section in
///   scope searches; then [SearchPhase.done] with any results, a section cut
///   short with hits among them (Ruling 3G-57), [SearchPhase.none] when every
///   section in scope answered none, or when none is in scope, so nothing was
///   asked (Ruling 3G-55: never searching, but under Live TV while a provider
///   still loads, which may turn out to be one), and [SearchPhase.failed]
///   otherwise: a mix with none, or a section cut short with no hits. Once
///   every section in scope has ended and none stands, the device is asked
///   whether it has a connection (plan 3I, decision 22), once for a query, a
///   scope and a Retry: it searches until the answer is here, and with no
///   connection it is [SearchPhase.offline], whatever the sections say.
/// - **The panel:** the field's text as the screen last told it, typed or
///   restored, the recents that match it (`matchingSearchHistory`, 10 for an
///   empty field, 4 while typing), and the typed text's member's last
///   suggestions, none a shown recent's repeat (`withoutDuplicatedHistory`):
///   none while the text's member waits, none for a text under 2 characters
///   or while TMDB has no key, and none for a restored text.
///
/// ## A query
///
/// [submit] and [pick] are the holder's submit and the history's add; a blank
/// one does neither. [restore] hands over the field's kept query, which runs
/// through the holder's submit, with no history, over a holder that holds no
/// query, and answers whether it ran. The field is the screen's: nothing here
/// writes it. Each sets the field's query the controller keeps, which a drop
/// runs again. [clear], Back's on a TV (plan 3T, Ruling 3T-10), is the
/// holder's clear with no history: it keeps a blank query, which no drop
/// runs, and empties the panel's text and suggestions. [endEdit], Back's
/// rung 1 there (Rulings 3T-45 and 3T-48), makes the panel's text the held
/// query again and the typed text `''`, so it follows no suggestion, nor
/// does a later pop: it searches nothing and writes no history.
///
/// ## A drop (Rulings 3G-9 and 3G-48)
///
/// The holder's drop state reads as not known yet: the view stays as it was,
/// as Home's controller reads its feed's. The empty state the holder is built
/// again with (`dropped: false`, `query: ''`) owes one run of the kept query,
/// through the holder's submit, with no history, decided a microtask on: it
/// runs then only if the controller is watched, Home's predicate read live
/// (`built.mounted && !built.isPaused`), never a flag that an event sets;
/// Riverpod reads `isPaused` false inside a build, so the microtask decides.
/// Under a covering page the holder can be built again (a covered screen's
/// rebuild, as at a rotation, flushes the controller and the holder with it,
/// Ruling 3G-45), and the run then waits for the controller's own return:
/// `ref.onResume` only schedules a microtask, since a lifecycle callback may
/// read, set or invalidate nothing (`ref.dart:231-243`), and that microtask,
/// if the controller is still watched and still the current build's, runs
/// the owed query and makes the view again, the TMDB key as it stands then.
/// A tab's return reaches a dropped holder through [restore] instead: the new
/// controller hears the empty state in its build, which owes nothing.
///
/// ## Its life
///
/// Auto-dispose: the screen's unmount, as a switch of tabs makes it go, ends
/// it, and the holder keeps the query. A page covering Search pauses the
/// screen's watch, which deactivates the controller's listens: the holder,
/// unwatched, pauses its fan-out (Ruling 3G-7), and the text's member stops
/// its wait, made again at the pop, so nothing is asked under the cover.
@riverpod
class SearchScreenController extends _$SearchScreenController {
  /// The view as last heard, or null before its first value.
  SearchableProviders? _view;

  /// Whether the view failed before it gave any value (Ruling 3G-56): a
  /// query then reads failed, never searching, until a value comes.
  bool _viewFailed = false;

  /// The holder's state as last taken up: never its drop's, nor the empty
  /// state it is built again with while a run of the kept query is owed.
  SearchResultsState _held = const SearchResultsState();

  /// What the person chose, as last heard ([SearchLastChoice]).
  SearchChoice _choice = const SearchChoice();

  /// Whether the view last made offered Live TV.
  bool _offersLive = false;

  /// Whether the device is offline, asked once nothing was found ([_phaseNow]).
  late OfflineAsk _offline;

  /// The history as last heard, newest first: none before its first value.
  List<String> _history = const [];

  /// The field's text, as the screen last told it: the person's, through
  /// [setText], the kept query [restore] handed over, or the held query
  /// [endEdit] gave back. The panel's recents are those that match it.
  String _text = '';

  /// The text the person typed, as [setText] last told it, `''` once [clear]
  /// or [endEdit] ends the edit (Ruling 3T-48): the text the suggestions
  /// follow ([_follow]), at the controller's return too ([_back]). Neither a
  /// kept query [restore] handed over nor the held query [endEdit] gives back
  /// is one, so a return asks TMDB nothing for either (3G's final review,
  /// lens A's M1).
  String _typed = '';

  /// The field's query, trimmed, as [submit], [pick] and [restore] last set
  /// it: the query a drop runs again.
  String _kept = '';

  /// Whether the holder's drop was heard, and not yet the state it is built
  /// again with.
  bool _dropped = false;

  /// Whether a run of [_kept] is owed: the holder was built again empty after
  /// a drop, and the run waits until the controller is watched.
  bool _owed = false;

  /// The subscription to the suggestions of [_suggestionText], or null while
  /// none is open: before the first text, or while a text told under a
  /// covering page waits for the controller's return.
  ProviderSubscription<AsyncValue<List<String>>>? _suggestion;

  /// The text [_suggestion] listens to the member of: the typed text,
  /// trimmed (Ruling 3G-58).
  String? _suggestionText;

  /// The suggestions last heard for [_suggestionText], as its member gave
  /// them: none while it waits.
  List<String> _suggested = const [];

  /// Whether [_follow] is listening, so a value told at once is only kept:
  /// the view is made right after.
  bool _following = false;

  /// Whether a showing of what was heard is due, in a microtask.
  bool _due = false;

  /// Whether the controller is watched, by this build's own `ref`, read live.
  bool Function() _watched = _never;

  @override
  SearchViewState build() {
    final built = ref;
    // Watched: still this build's, with an active listener (Ruling 3G-48).
    _watched = () => built.mounted && !built.isPaused;
    _dropped = false;
    _owed = false;
    _offline = OfflineAsk(
      () => ref.read(offlineProbeProvider),
      onAnswer: _showSoon,
    );
    // A build's listens are its own: Riverpod closes the last build's as
    // this one ends.
    _suggestion = null;
    _suggestionText = null;
    _suggested = const [];
    var building = true;
    ref
      ..listen<AsyncValue<SearchableProviders>>(
        searchableProvidersProvider,
        (_, next) => _heardView(next, building: building),
        fireImmediately: true,
      )
      ..listen<SearchResultsState>(
        searchResultsProvider,
        (_, next) => _heardHeld(next, building: building),
        fireImmediately: true,
      )
      ..listen<SearchChoice>(
        searchLastChoiceProvider,
        (_, next) => _heardChoice(next, building: building),
        fireImmediately: true,
      )
      ..listen<AsyncValue<List<String>>>(
        searchHistoryProvider,
        (_, next) => _heardHistory(next, building: building),
        fireImmediately: true,
      )
      // The return: a microtask on, never in the callback itself.
      ..onResume(() => scheduleMicrotask(_back));
    building = false;
    return _made();
  }

  /// Runs [text], trimmed, as the query: the holder's submit, which cancels
  /// the last query, and the history's add. A blank one does neither.
  void submit(String text) {
    final query = text.trim();
    if (query.isEmpty) return;
    _keep(query);
    ref.read(searchResultsProvider.notifier).submit(query);
    unawaited(_write((history) => history.add(query)));
  }

  /// Submits [query], a recent or a suggestion the panel picked, as [submit]
  /// does: the holder's query and the history's add. The screen writes the
  /// field first.
  void pick(String query) => submit(query);

  /// Takes the field's kept query (`search-query`), as the screen hands it
  /// over once its first frame is drawn (Ruling 3G-19): the panel's text, so
  /// its recents are those that match it, which are local and ask nothing,
  /// and no suggestion's, which follow only what the person types (3G's
  /// final review, lens A's M1); trimmed, kept as the field's query, and run
  /// through the holder's submit, with no history, when the holder holds no
  /// query, as after a drop while Search was away. Over a holder that holds
  /// a query it runs nothing, and a blank one does nothing.
  ///
  /// Answers whether it ran the query: the screen's one source for whether a
  /// new run comes (3G-15a's re-review 2).
  bool restore(String query) {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return false;
    _text = query;
    _showSoon();
    // Kept before the holder is read: a read that builds a dropped holder
    // again tells its empty state as any other, owing no run.
    _keep(trimmed);
    if (ref.read(searchResultsProvider).query.isNotEmpty) return false;
    ref.read(searchResultsProvider.notifier).submit(trimmed);
    return true;
  }

  /// Tells the field's [text], as the person types or a fill writes it: the
  /// panel's recents are those that match it, made now, and the suggestions
  /// are its member's (Ruling 3G-10), listened to now, the last text's
  /// subscription closed first; while the controller is covered, at its
  /// return. It searches nothing and writes nothing.
  void setText(String text) {
    _text = text;
    _typed = text;
    _follow();
    state = _made();
  }

  /// Ends the person's edit at [query], the held query, which the screen
  /// has written back into the field: Back's rung 1 on a TV, with the panel
  /// over held results (plan 3T, Rulings 3T-10, 3T-45 and 3T-48). The panel's
  /// text is [query] and the typed text `''`, and the view is made again at
  /// once, so the panel's text, back at the query, ends the screen's `typing`
  /// (Ruling 3T-9).
  ///
  /// It follows no suggestion, now or at a later return. Back's rung 1 ends
  /// the edit, so nothing typed is left to follow; and a TV never shows
  /// suggestions over held results, `typing` having ended, so the query's
  /// would only ask TMDB for rows never shown, as any ask would once its
  /// client's memo is emptied, as a critical warning empties it (Ruling
  /// 3A-11). So the typed text's subscription is closed, which disposes its
  /// member, its wait and its request with it, and its suggestions go; none
  /// is opened for [query], and one that follows it already stays till the
  /// next text or return. With the typed text `''`, as after a [clear], the
  /// controller's return from under a covering page ([_back]) follows only
  /// the blank text, which asks nothing; 3G's [restore] follows none. It
  /// searches nothing and writes no history.
  void endEdit(String query) {
    _text = query;
    _typed = '';
    if (_suggestionText != query.trim()) {
      _suggestion?.close();
      _suggestion = null;
      _suggestionText = null;
      _suggested = const [];
    }
    state = _made();
  }

  /// Clears the search (plan 3T, Ruling 3T-10's rung 2, Back's on a TV), the
  /// screen having emptied the field first:
  /// - the field's text, typed or restored, blank, so the panel's recents
  ///   are an empty field's;
  /// - the suggestions' subscription closed, which disposes the last text's
  ///   member, its wait and its request with it, and its suggestions gone;
  ///   none is opened for the blank text;
  /// - `''` kept as the field's query ([_keep]), so a drop after it owes no
  ///   run;
  /// - the holder cleared ([SearchResults.clear]): its fan-out cancelled
  ///   with every scope, its sections and check rows gone.
  ///
  /// The view is made again at once. It writes no history and asks nothing.
  void clear() {
    _text = '';
    _typed = '';
    _suggestion?.close();
    _suggestion = null;
    _suggestionText = null;
    _suggested = const [];
    _keep('');
    ref.read(searchResultsProvider.notifier).clear();
    state = _made();
  }

  /// Asks for live channels, or for films and shows: the holder's. The one
  /// provider chosen stays.
  void chooseLive({required bool live}) => ref
      .read(searchResultsProvider.notifier)
      .choose(_choice.withLive(live: live));

  /// Asks [provider] alone, or every provider again for null: the holder's.
  void chooseProvider(SearchableProvider? provider) => ref
      .read(searchResultsProvider.notifier)
      .choose(_choice.withOnly(provider));

  /// Runs the section keyed [sectionId] again, alone, under the query: the
  /// holder's.
  void retry(String sectionId) =>
      ref.read(searchResultsProvider.notifier).retry(sectionId);

  /// Runs every failed or cut-short section in scope again: the holder's.
  void retryFailed() => ref.read(searchResultsProvider.notifier).retryFailed();

  /// Shows [host]'s check to the person, who waits, and says whether it
  /// cleared: the holder's, which runs the host's sections again when it did.
  Future<bool> verify(String host) =>
      ref.read(searchResultsProvider.notifier).verify(host);

  /// Shows each check that needs the person, one at a time, while the screen
  /// [stands]: the holder's.
  Future<void> verifyAll({required Future<bool> Function() stands}) =>
      ref.read(searchResultsProvider.notifier).verifyAll(stands: stands);

  /// Takes back the person's "Don't open this automatically" for [host]: the
  /// holder's.
  void unsilence(String host) =>
      ref.read(searchResultsProvider.notifier).unsilence(host);

  /// Opens the check rows, or closes them: the holder's.
  void setChecksOpen({required bool open}) =>
      ref.read(searchResultsProvider.notifier).setChecksOpen(open: open);

  /// Opens the section keyed [sectionId] whole, its View all (Rulings 3G-9
  /// and 3G-11): `SearchSectionGrid(query, sectionId, name:)` pushed through
  /// `AppNavigator.openGrid`, of the holder's query, whose results show, and
  /// named for the section's provider. With no query it opens nothing.
  Future<void> viewAll(String sectionId) {
    final held = _held;
    if (held.query.isEmpty) return Future<void>.value();
    String? name;
    for (final section in held.sections) {
      if (section.provider.id == sectionId) name = section.provider.name;
    }
    return ref
        .read(appNavigatorProvider)
        .openGrid(SearchSectionGrid(held.query, sectionId, name: name));
  }

  /// Removes the recent [query], whatever its casing: the history's.
  Future<void> removeRecent(String query) =>
      _write((history) => history.remove(query));

  /// Removes every recent: the history's.
  Future<void> clearRecents() => _write((history) => history.clear());

  /// Keeps [query] as the field's query, a run of it decided here: the owed
  /// run and the drop's mark go, so the holder's next state is taken up as
  /// any other.
  void _keep(String query) {
    _kept = query;
    _dropped = false;
    _owed = false;
  }

  /// Takes up [next], a value of the view: kept, and, outside [build], shown
  /// a microtask on. One that has not come yet changes nothing. An error with
  /// no value before it is noted, and shown so: a query then reads failed
  /// (Ruling 3G-56), as nothing can be searched, until a value comes.
  void _heardView(
    AsyncValue<SearchableProviders> next, {
    required bool building,
  }) {
    final view = next.value;
    if (view == null) {
      if (!next.hasError || _viewFailed) return;
      _viewFailed = true;
      if (!building) _showSoon();
      return;
    }
    _view = view;
    _viewFailed = false;
    if (!building) _showSoon();
  }

  /// Takes up [next], the history's list: kept, and, outside [build], shown a
  /// microtask on. One that has not come yet, or an error with no list before
  /// it, changes nothing: the panel shows the last list it had, or none.
  void _heardHistory(AsyncValue<List<String>> next, {required bool building}) {
    final history = next.value;
    if (history == null) return;
    _history = history;
    if (!building) _showSoon();
  }

  /// Takes up [next], what the person chose last ([SearchLastChoice]).
  void _heardChoice(SearchChoice next, {required bool building}) {
    _choice = next;
    if (!building) _showSoon();
  }

  /// Listens to the suggestions of the text the person typed ([_typed],
  /// Ruling 3G-10), never a restored one, trimmed (Ruling 3G-58): the text
  /// TMDB's client asks with and keys its memo by, so a space before or after
  /// it keeps its member and its suggestions, while the panel keeps the text
  /// as told. The subscription open for it stays; any other is closed first,
  /// and its suggestions go with it. A new one is opened only while the
  /// controller is watched, so no member's wait starts under a covering page:
  /// then the controller's return opens it ([_back]).
  void _follow() {
    final text = _typed.trim();
    if (_suggestion != null && _suggestionText == text) return;
    _suggestion?.close();
    _suggestion = null;
    _suggestionText = null;
    _suggested = const [];
    if (!_watched()) return;
    _following = true;
    try {
      _suggestion = ref.listen<AsyncValue<List<String>>>(
        searchSuggestionsProvider(text),
        (_, next) => _heardSuggestions(next),
        fireImmediately: true,
      );
      _suggestionText = text;
    } finally {
      _following = false;
    }
  }

  /// Takes up [next], the text's member's suggestions: kept, and, unless told
  /// as [_follow] listens, shown a microtask on. One that has not come yet
  /// changes nothing.
  void _heardSuggestions(AsyncValue<List<String>> next) {
    final suggested = next.value;
    if (suggested == null) return;
    _suggested = suggested;
    if (!_following) _showSoon();
  }

  /// Takes up [next], the holder's state (Rulings 3G-9 and 3G-48):
  /// - its drop's state reads as not known yet: the view stays as it was;
  /// - the empty state it is built again with after a drop, while a query is
  ///   kept, owes a run of it, decided a microtask on ([_runOwed]), the view
  ///   staying as it was meanwhile;
  /// - any other is kept, and, outside [build], shown a microtask on.
  ///
  /// It may be told during a frame's build, or as the holder is built again:
  /// it reads nothing and sets nothing.
  void _heardHeld(SearchResultsState next, {required bool building}) {
    if (next.dropped) {
      _dropped = true;
      return;
    }
    if (_dropped) {
      _dropped = false;
      if (next.query.isEmpty && _kept.isNotEmpty) {
        _owed = true;
        scheduleMicrotask(_runOwed);
        return;
      }
    }
    _held = next;
    if (!building) _showSoon();
  }

  /// Runs the kept query, owed since a drop, once, through the holder's
  /// submit, with no history: only while the controller is watched (Ruling
  /// 3G-48). Unwatched, as under a covering page, the run stays owed, and
  /// the controller's return runs it ([_back]).
  void _runOwed() {
    if (!_owed || !_watched()) return;
    _owed = false;
    // Should the holder have dropped again since, the read builds it again,
    // and its empty state owes nothing more.
    _dropped = false;
    ref.read(searchResultsProvider.notifier).submit(_kept);
  }

  /// The controller's return, a microtask after `ref.onResume`: while it is
  /// still watched and still the current build's, it runs the owed query, if
  /// any, listens to the suggestions of a text told under the cover, and
  /// makes its view again, the TMDB key as it stands now.
  void _back() {
    if (!_watched()) return;
    _runOwed();
    _follow();
    _showSoon();
  }

  /// Shows what was heard once the microtasks queued now have run: one view
  /// of the values of this turn, never inside a frame's build.
  void _showSoon() {
    if (_due) return;
    _due = true;
    scheduleMicrotask(() {
      _due = false;
      if (ref.mounted) state = _made();
    });
  }

  /// Runs [write] on the history, and logs its failure by its type alone,
  /// never the query: Search goes on without it.
  Future<void> _write(Future<void> Function(SearchHistory history) write) {
    final history = ref.read(searchHistoryProvider.notifier);
    return Future<void>.sync(() => write(history)).catchError((Object error) {
      talker.warning(
        'Search: the history was not written (${error.runtimeType})',
      );
    });
  }

  /// The view of what was heard last (Ruling 3G-9), the TMDB key read now.
  SearchViewState _made() {
    final view = _view;
    final held = _held;
    final providers = _providersOf(view);
    final choice = _choice.within(view);
    final loads = providers.any(
      (entry) => entry.state == SearchableState.pending,
    );
    _offersLive =
        hasBothSorts(providers) || loads && (_offersLive || choice.live);
    final inScope = _inScope(held);
    final atCheck = _atCheckOf(held, inScope);
    // What loads may turn out to be a live provider, and so in scope.
    final mayTurnUp = loads && held.scope is SearchScopeLive;
    final text = _text;
    final recents = matchingSearchHistory(
      _history,
      text,
      limit: text.trim().isEmpty
          ? kSearchHistoryEmptyFieldLimit
          : kSearchHistoryTypingLimit,
    );
    return SearchViewState(
      query: held.query,
      phase: _phaseNow(
        _phaseOf(
          view,
          providers,
          held,
          inScope,
          viewFailed: _viewFailed,
          mayTurnUp: mayTurnUp,
        ),
        // Nothing was asked with no section in scope, or no view.
        ended: view != null && inScope.isNotEmpty,
      ),
      sections: inScope,
      away: _awayOf(inScope, view),
      choice: choice,
      offersLive: _offersLive,
      generation: held.generation,
      shown: _shownOf(inScope),
      summary: searchSummaryOf(inScope, atCheck: atCheck, more: mayTurnUp),
      checks: held.checks,
      checksOpen: held.checksOpen,
      atCheck: atCheck,
      panel: SearchPanelState(
        text: text,
        recents: recents,
        suggestions: withoutDuplicatedHistory(_suggested, recents),
      ),
      providers: providers,
    );
  }

  /// [phase] once the device was asked (plan 3I, decision 22): a query that
  /// [ended], its every section in scope, with nothing found searches until the
  /// device has said whether it has a connection, and is offline when it has
  /// none. An extension hides that it couldn't connect, or fails as at any
  /// error.
  SearchPhase _phaseNow(SearchPhase phase, {required bool ended}) {
    final empty =
        ended && (phase == SearchPhase.none || phase == SearchPhase.failed);
    final offline = _offline.of(
      empty ? (_held.query, _held.generation, _held.scope) : null,
    );
    if (!empty) return phase;
    return switch (offline) {
      null => SearchPhase.searching,
      true => SearchPhase.offline,
      false => phase,
    };
  }

  /// The entries a scope can name: [view]'s, in source order, Nuvio's left
  /// out while TMDB has no key, read now (Rulings 3G-9 and 3G-37).
  List<SearchableProvider> _providersOf(SearchableProviders? view) {
    final entries = view?.providers ?? const <SearchableProvider>[];
    if (!entries.any(_isNuvio) ||
        ref.read(searchSourcesProvider).canSearchTmdb) {
      return entries;
    }
    return List.unmodifiable([
      for (final entry in entries)
        if (!_isNuvio(entry)) entry,
    ]);
  }

  /// The phase of [held] in [inScope], its sections in scope, by the view
  /// [view] and its entries a scope can name, [providers], and whether the
  /// view failed before it gave any value, [viewFailed]. A provider that may
  /// turn out to be in scope still loads where [mayTurnUp].
  static SearchPhase _phaseOf(
    SearchableProviders? view,
    List<SearchableProvider> providers,
    SearchResultsState held,
    List<SearchSection> inScope, {
    required bool viewFailed,
    required bool mayTurnUp,
  }) {
    if (view != null && view.safeStart) return SearchPhase.safeStart;
    if (view != null && providers.isEmpty && held.sections.isEmpty) {
      return view.isEmpty && view.offIn.isNotEmpty
          ? SearchPhase.allOff
          : SearchPhase.noExtensions;
    }
    if (held.query.isEmpty) return SearchPhase.idle;
    // No view, and none to come until the view gives one: nothing can be
    // searched, so the query has failed, never searching (Ruling 3G-56).
    if (view == null && viewFailed) return SearchPhase.failed;
    if (view == null ||
        inScope.any(
          (section) => section.status == SearchSectionStatus.searching,
        )) {
      return SearchPhase.searching;
    }
    // Results, a section cut short with hits among them (Ruling 3G-57): with
    // none searching, the sections that stand.
    if (inScope.any(_stands)) return SearchPhase.done;
    if (mayTurnUp) return SearchPhase.searching;
    if (inScope.every(
      (section) => section.status == SearchSectionStatus.none,
    )) {
      return SearchPhase.none;
    }
    return SearchPhase.failed;
  }

  /// [held]'s sections in its scope, in source order, one that ended without
  /// titles still searching while a site of its is being checked (plan 3I,
  /// decision 9): the check may clear, and the section is asked again then. It
  /// keeps its place meanwhile.
  ///
  /// The one provider chosen has one section: its own, or, while its plugin
  /// loads and the provider has nothing to show, the one that stands in for it.
  static List<SearchSection> _inScope(SearchResultsState held) {
    final scope = held.scope;
    final checked = searchSectionsUnderCheck(held.checks);
    if (scope is SearchScopeAll && checked.isEmpty) return held.sections;
    final sections = [
      for (final section in held.sections)
        if (scope.includes(section.provider)) section,
    ];
    if (scope is SearchScopeOnly && sections.length > 1) {
      final cutShort = sections.any(
        (section) =>
            section.provider.id == scope.sectionId &&
            section.status == SearchSectionStatus.cutShort &&
            section.hits.isEmpty,
      );
      sections.removeWhere(
        (section) => scope.standsIn(section.provider) != cutShort,
      );
    }
    return List.unmodifiable([
      for (final section in sections)
        if (section.hits.isEmpty && checked.contains(section.provider.id))
          SearchSection(
            provider: section.provider,
            status: SearchSectionStatus.searching,
            landed: section.landed,
          )
        else
          section,
    ]);
  }

  /// The ids of [inScope]'s sections without titles whose site is being
  /// checked, or needs the person, by [held]'s check rows.
  static Set<String> _atCheckOf(
    SearchResultsState held,
    List<SearchSection> inScope,
  ) {
    if (held.checks.isEmpty) return const {};
    final named = searchSectionsAtCheck(held.checks);
    return Set.unmodifiable({
      for (final section in inScope)
        if (section.hits.isEmpty && named.contains(section.provider.id))
          section.provider.id,
    });
  }

  /// The sections of [inScope] that stand, in the order the results show them
  /// (plan 3I, decision 6): those that have landed, in the order they did
  /// ([SearchSection.landed]), then the others, which still search, in source
  /// order. So an answer comes in under those that came before it, and one that
  /// is here never moves for another.
  static List<SearchSection> _shownOf(List<SearchSection> inScope) {
    final landed = <SearchSection>[];
    final others = <SearchSection>[];
    for (final section in inScope) {
      if (_stands(section)) {
        (section.landed == null ? others : landed).add(section);
      }
    }
    landed.sort((a, b) => a.landed!.compareTo(b.landed!));
    return List.unmodifiable([...landed, ...others]);
  }

  /// Whether [section] stands (R3-3): searching, with results, or cut short
  /// with hits.
  static bool _stands(SearchSection section) => switch (section.status) {
    SearchSectionStatus.searching || SearchSectionStatus.results => true,
    SearchSectionStatus.cutShort => section.hits.isNotEmpty,
    SearchSectionStatus.none || SearchSectionStatus.failed => false,
  };

  /// The ids of [inScope]'s sections failed or cut short whose provider is
  /// away (Ruling 3G-62): still loading (a pending section that left the
  /// view), or, by [view], gone from it, or not ready in it (loading again,
  /// or failed to load). A retry would ask nothing (the fan-out's `retry`
  /// runs a listed provider's section alone), so their chips offer none.
  static Set<String> _awayOf(
    List<SearchSection> inScope,
    SearchableProviders? view,
  ) {
    final states = {
      for (final entry in view?.providers ?? const <SearchableProvider>[])
        entry.id: entry.state,
    };
    return Set.unmodifiable({
      for (final section in inScope)
        if ((section.status == SearchSectionStatus.failed ||
                section.status == SearchSectionStatus.cutShort) &&
            (section.provider.state == SearchableState.pending ||
                states[section.provider.id] != SearchableState.ready))
          section.provider.id,
    });
  }

  /// Whether [entry] is Nuvio's, TMDB's section.
  static bool _isNuvio(SearchableProvider entry) =>
      entry.system == ExtensionSystem.nuvio;

  /// Never watched: the predicate before the first build.
  static bool _never() => false;
}
