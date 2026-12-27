/// The search fan-out (plan 2J-6; Rulings 2J-5, 2J-6 and 2J-22 (7); Ruling
/// 2J-23's I5, I6 and M16): one query asked of every searchable provider,
/// paced per lane, its answers coming into sections that keep their key and
/// their place, Nuvio's section by TMDB's search (Ruling 3G-5), its calls
/// under nested scopes and narrowed or widened to a [SearchScope] (Ruling
/// 3G-6). The search screen's controller drives it (Task 2J-7).
library;

import 'dart:async';

import 'package:flutter/foundation.dart'
    show immutable, listEquals, visibleForTesting;
import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;
import 'package:sky_data/sky_data.dart' show MetadataCancelled, TmdbOffline;
import 'package:sky_extensions/sky_extensions.dart'
    show
        CallError,
        CallPriority,
        CallResult,
        CallScope,
        CallValue,
        ExtensionCancelled,
        ExtensionFailure,
        ExtensionLane,
        ExtensionScheduler,
        FanOutPacer,
        StremioSearchBatch;
import 'package:skystream/common/browse/kept_place.dart' show titleIdOf;
import 'package:skystream/common/extensions/failure_reason.dart';
import 'package:skystream/common/extensions/search_sources.dart';
import 'package:skystream/common/extensions/searchable_providers.dart';
import 'package:skystream/common/search/search_order.dart'
    show AnsweredList, SearchedTitle, kOtherListsWait, nearestFirst;
import 'package:skystream/common/search/search_scope.dart';

/// The search feature's title words (Ruling 2J-22 (7), v2's rule): the
/// indices of the [titles] an answer keeps, in order. The search feature
/// makes it from its domain functions (Task 2J-7); with none, every title is
/// kept.
typedef SearchTitleFilter = Future<List<int>> Function(
  String query,
  List<String> titles,
);

/// Where a search section stands (Ruling 2J-5).
enum SearchSectionStatus {
  /// Asked and not answered yet: waiting at its lane, in flight, held while
  /// paused (Nuvio's request, or a Stremio add-on's ask: Ruling 3G-43), or
  /// waiting for its provider to load (its provider's state pending). Or
  /// held out of the scope: asked nothing until a widening asks it (Ruling
  /// 3G-6).
  searching,

  /// It answered titles.
  results,

  /// It answered none.
  none,

  /// It failed, for [SearchSection.failure]'s reason, or its provider could
  /// not load (its state failed), which is asked nothing.
  failed,

  /// It will not answer, though the query's own scope was not cancelled:
  /// - its call was cancelled, or its runtime closed, before it answered: an
  ///   add-on whose stream closed before every catalog it named answered,
  ///   say;
  /// - its provider left the view before its ask started, so nothing will
  ///   ask it: one still loading (Ruling 2J-43), one held out of the scope
  ///   or while paused (Ruling 3G-39), or one whose call, waiting for its
  ///   lane, was withdrawn (Ruling 3G-41);
  /// - its add-on left the view while Stremio's stream still owed it an
  ///   answer, and the stream was cut (Ruling 3G-43).
  cutShort,
}

/// One provider's section of a search: its provider, where it stands, and
/// its titles.
///
/// A hand-written value (Ruling 2J-11): equal by every field, its [hits] by
/// `listEquals`, so a widget's `select` sees an unchanged section as
/// unchanged (Ruling 2J-23, M16). Its [toString] holds its key and its state
/// alone.
@immutable
final class SearchSection {
  const SearchSection({
    required this.provider,
    required this.status,
    this.hits = const [],
    this.landed,
    this.failure,
  });

  /// The provider it is of. Its id is the section's stable key (Ruling
  /// 2J-6): no section is known by its index.
  final SearchableProvider provider;

  /// Where it stands.
  final SearchSectionStatus status;

  /// Its titles, at most [kSearchSectionMax]: in its provider's order, a
  /// Stremio add-on's as [nearestFirst] puts its catalogs'.
  final List<SearchHit> hits;

  /// Its number among the sections that have had titles in this query, in the
  /// order they came, or null for one that has none (plan 3I, decision 6): what
  /// the results are ordered by. It stays while the section stands, asked again
  /// or not, and goes as it ends without titles.
  final int? landed;

  /// Why it failed, when it did: a reason, never a message.
  final FailureReason? failure;

  @override
  bool operator ==(Object other) =>
      other is SearchSection &&
      other.provider == provider &&
      other.status == status &&
      listEquals(other.hits, hits) &&
      other.landed == landed &&
      other.failure == failure;

  @override
  int get hashCode =>
      Object.hash(provider, status, Object.hashAll(hits), landed, failure);

  @override
  String toString() =>
      'SearchSection(${provider.id}, ${status.name}, ${hits.length} hits'
      '${failure == null ? '' : ', ${failure!.name}'})';
}

/// One query's search across every provider of the searchable-providers
/// view (Rulings 2J-5 and 2J-6).
///
/// **Its sections** are the view's entries, in its order, each keyed by its
/// provider's id. A ready provider's section is searching from the start,
/// and asked. A pending one's is searching too, and waits until the view
/// says it is ready. A failed one's is failed (reason other), and is asked
/// nothing. [update] hands it each new view (Ruling 2J-23, I6):
/// - a pending entry now ready is asked in its place;
/// - a pending plugin's one section becomes its providers' sections in its
///   place;
/// - a provider that joins the view takes its place in the view's order, and
///   is asked;
/// - an entry that leaves the view keeps its section in its place until the
///   next query, and a [retry] of it asks nothing (Ruling 3G-42). An
///   answered section keeps what it holds, and a running call runs on and
///   lands. An ask that has not started is withdrawn, as a narrowing
///   withdraws one, and its section cut short: a SkyStream or CloudStream
///   call waiting for its lane, paused or not, and Nuvio's request or a
///   Stremio add-on's ask held while paused (Rulings 3G-39, 3G-41 and
///   3G-43). So is a section never asked, pending or held out of the scope,
///   so the query can finish (Ruling 2J-43). Should its entry come back,
///   such a section follows it again: asked in the scope, held out of it.
///   An add-on that Stremio's stream still owes an answer cuts the stream
///   (Ruling 3G-43; see Stremio's streams, below), and, cut short, follows
///   its entry again should it come back, as a withdrawn ask does (Ruling
///   3G-49);
/// - no other section changes its key or its place, and none moves when it
///   answers or is asked again.
///
/// **The order they land in** (plan 3I, decision 6). A section lands as it
/// first has titles: an answer with hits, or an add-on's catalogs once the
/// wait for them is over. It takes the next number then
/// ([SearchSection.landed]), which the search screen shows the answered
/// sections by. It keeps it as its titles grow, out of the scope and back, as
/// its provider leaves the view, and as a cut-short one with titles runs again.
/// It loses it as it ends without titles, and one that lands later, after a
/// retry or a cleared check, takes a new one, after all the others'.
///
/// **Its calls.** One [FanOutPacer] is the query's, and so is one
/// [CallScope], a child of the caller's `parent` when one is given (Ruling
/// 3G-6). Each system's scope is a child of the query's, made with its first
/// call. SkyStream's calls enter the pacer's `js` lane and CloudStream's its
/// `cloudstream` lane, each with its plugin as the owner and under a scope
/// of its own, a child of its system's, so a lane holds at most as many of
/// the query's calls as it has slots, and the rest wait at the pacer,
/// holding nothing (Review Focus 2). A section's last call's scope stays on
/// its system's until the section's next call starts, and is detached then
/// (Ruling 3G-44, m-1): the query's cancel still reaches it, and a system's
/// scope keeps one ended call's per section. Each call takes its own
/// scheduler slot, at the fan-out's `priority`: no `runAll`. Stremio's
/// add-ons are searched in one stream under Stremio's scope, whose catalog
/// requests enter the pacer's `http` lane; a retry, or an add-on newly
/// ready, in another, narrowed to it. The query's cancel, or its parent's,
/// reaches every scope.
///
/// **Stremio's streams** (Ruling 3G-43). While the fan-out is paused no
/// stream is opened: each add-on's ask is held, its section searching, as
/// Nuvio's request is, and at [resume] the add-ons held, those the view then
/// lists, are asked in one stream. A stream opened before a pause runs on,
/// its catalogs waiting at the paused pacer. Should an add-on that a stream
/// still owes an answer leave the view, Stremio's streams are cut whole, as
/// the runtime can't drop one add-on: Stremio's scope, which each runs
/// under, is cancelled, so every catalog request still open ends and gives
/// its lane place back once, and the next stream makes the scope anew. Each
/// add-on still owed has its ask's number moved on, so the cancel ends
/// nothing. The one that left is settled as an add-on whose stream closed
/// with answers owed: cut short, unless it holds hits or a catalog of it
/// failed; cut short, it follows its entry again should it come back. One
/// still in the view follows it again as one never asked, and is asked
/// again, all of them in one new stream: held while paused, and out of the
/// scope until a widening. An answered add-on keeps what it holds. A
/// narrowing never cuts a stream (Ruling 3G-6).
///
/// **Nuvio's section** is TMDB's search (Ruling 3G-5): one HTTP request,
/// [SearchSources.searchTmdb], under a scope of Nuvio's own, a child of the
/// query's, and outside the pacer: it runs on no runtime and takes no lane.
/// While the fan-out is paused it is held, its section searching, and sent
/// once at [resume], so nothing leaves while paused; should Nuvio's entry
/// leave the view first, it is cut short, and never sent (Ruling 3G-39).
/// Nuvio's entry has a section only while [SearchSources.canSearchTmdb] as
/// it comes into the view: read at the query's start, and again for an
/// entry that comes later (one that left and came back included), never
/// while it stays. Without a key it is in no section of the query.
///
/// **Its scope** (Ruling 3G-6): the sections it asks, All or Only one, from
/// `scope` and each [setScope]. A section out of it is held: searching, and
/// asked nothing until a widening brings it in. A narrowing withdraws each
/// ask out of it that has not started (a SkyStream or CloudStream call
/// waiting for its lane, by the call's own scope, and Nuvio's request or a
/// Stremio add-on's ask held while paused), and holds its section, not cut
/// short; a call already running, Stremio's stream and Nuvio's request sent
/// run on, and what they bring is kept. A withdrawn section follows the view
/// as one never asked: cut short should its provider leave, and following
/// it again should it come back (Ruling 3G-39). A widening asks every held
/// section now in it, once. While scoped, a provider that joins the view, or
/// becomes ready, out of the scope is held, and a [retry] out of it does
/// nothing.
///
/// **The cut is the fan-out's.** A SkyStream or CloudStream section holds
/// the hits of the first [kSearchSectionMax] indices that [keep], the title
/// words, gives for its answer's titles, or of its first ones with no
/// [keep]. The words are judged once the call has ended and left the pacer,
/// and again for a retry's answer. A Stremio add-on's section gathers its
/// catalogs' hits, up to [kSearchSectionMax], each title once, and leaves none
/// out by its words: add-ons match for themselves. TMDB's hits come cut by the
/// sources, and are never judged either.
///
/// **A Stremio add-on's hits have one order**, whichever of its catalogs
/// answered first ([nearestFirst]). So the first with hits waits for the
/// others: the section searches on until every catalog has answered, or its
/// stream has closed, at most [kOtherListsWait]. What comes later goes to the
/// end, so no title that shows moves.
///
/// **What a section comes to.** A SkyStream or CloudStream answer is results
/// or none. A failure is failed, with its reason ([failureReasonOf]), never
/// its message. An `ExtensionCancelled` while the query's scope is live (a
/// runtime closed, say) is cut short, but a withdrawn call's ends nothing.
/// A Stremio add-on with hits that show is results; else, once every catalog
/// it was named for has answered, failed when one failed, else none; and an
/// add-on whose stream closed, or was cut as it left the view, with answers
/// still owed is failed when one failed, else cut short. Nuvio's section is
/// results or none; `TmdbOffline` is failed, offline, any other failure
/// failed, other, and `MetadataCancelled` while the query's scope is live
/// cut short. Any other error (a source that throws something else, or a
/// title filter that fails) is failed, reason other; what [onChange] throws
/// is its own, and fails no section. A failed or cut-short section that was
/// asked, in the scope and in the view last taken up, re-runs alone on
/// [retry] (Ruling 3G-42). [askAgain], for a site whose bot check cleared,
/// re-runs an empty one too.
///
/// **What it tells.** [onChange] is given the sections each time they
/// change: after an answer, an [update], a [setScope], a [retry], an
/// [askAgain] or a [resume], once each. The sections it starts with are read
/// from [sections]. After [cancel], or its parent's cancel, nothing changes,
/// and [onChange] is never called again.
final class SearchFanOut {
  /// Searches [query] across [providers]' entries now: each provider's call
  /// on [scheduler]'s lanes, through [sources], with [keep] as the title
  /// words, and the sections in [scope] asked (Ruling 3G-6). The query's
  /// scope is a child of [parent] when one is given, whose cancel cancels
  /// the query. Each SkyStream and CloudStream call is asked at [priority].
  /// Made [paused], it asks nothing until [resume]: its pacer is paused, and
  /// Nuvio's request and Stremio's asks are held, before the first ask.
  SearchFanOut({
    required String query,
    required SearchableProviders providers,
    required SearchSources sources,
    required ExtensionScheduler scheduler,
    required void Function(List<SearchSection> sections) onChange,
    SearchTitleFilter? keep,
    SearchScope scope = const SearchScope.all(),
    CallScope? parent,
    CallPriority priority = CallPriority.onScreen,
    bool paused = false,
  }) : _query = query,
       _sources = sources,
       _onChange = onChange,
       _keep = keep,
       _priority = priority,
       _pacer = FanOutPacer(scheduler),
       _queryScope = CallScope(parent: parent),
       _scope = scope {
    // Before the first ask, so that nothing leaves while paused: neither the
    // calls the pacer would let in at once, nor Nuvio's request, nor
    // Stremio's stream.
    if (paused) pause();
    _hold(() => _merge(providers.providers), tell: false);
  }

  final String _query;

  /// The query as titles are held against it, for the order of an add-on's.
  late final _searched = SearchedTitle(_query);
  final SearchSources _sources;
  final void Function(List<SearchSection> sections) _onChange;
  final SearchTitleFilter? _keep;

  /// What each SkyStream and CloudStream call is asked at.
  final CallPriority _priority;

  final FanOutPacer _pacer;

  /// The query's scope, a child of the caller's parent when one was given:
  /// each system's scope is a child of it.
  final CallScope _queryScope;

  /// Each system's scope, a child of the query's, made with its first call:
  /// each SkyStream or CloudStream call runs under a child of its system's,
  /// Stremio's streams under Stremio's, and Nuvio's TMDB requests under
  /// Nuvio's, a retry's too. A cut cancels Stremio's, and its next stream
  /// makes it anew (Ruling 3G-43).
  final _systemScopes = <ExtensionSystem, CallScope>{};

  /// The sections asked: one out of it is held until a widening.
  SearchScope _scope;

  /// The sections' keys, in their order.
  final _order = <String>[];

  /// Each section's state, by its key.
  final _slots = <String, _Slot>{};

  /// The keys of the view last taken up: a [retry] of a section whose
  /// provider is not among them asks nothing (Ruling 3G-42).
  final _listed = <String>{};

  /// The Stremio searches not ended yet.
  final _stremioStreams = <_StremioStream>{};

  /// [sections], made once per change.
  List<SearchSection>? _sections;

  /// Whether the query is over: [cancel] cancelled its scope, or the caller's
  /// parent did.
  bool get _cancelled => _queryScope.isCancelled;

  /// Whether the fan-out is paused, from [pause] to [resume]: the pacer holds
  /// the calls, and the fan-out Nuvio's TMDB request and Stremio's asks.
  bool _paused = false;

  /// Nuvio's TMDB ask held while paused, its section's and its ask's number:
  /// sent once, at [resume].
  (_Slot, int)? _heldTmdb;

  /// The Stremio add-ons' asks held while paused, each section's ask's
  /// number by its section: asked in one stream at [resume] (Ruling 3G-43).
  final _heldStremio = <_Slot, int>{};

  /// Whether Nuvio's entry was in the view last taken up, and whether TMDB
  /// could be searched as it came into it.
  bool _nuvioListed = false;
  bool _tmdbKeyed = false;

  /// The number of the last section that landed ([SearchSection.landed]).
  int _landings = 0;

  /// How deep in [_hold] the fan-out is, and whether a section changed in it.
  int _holding = 0;
  bool _changedInHold = false;

  /// The sections, in their order.
  List<SearchSection> get sections => _sections ??= List.unmodifiable([
    for (final key in _order) _slots[key]!.value,
  ]);

  /// The sections asked: `scope`, then each [setScope]'s.
  SearchScope get scope => _scope;

  /// Those of [sections] in the scope that were asked, however they stand
  /// now: none whose provider is still to load, or couldn't, nor one whose
  /// ask was withdrawn. The bot checks its providers' requests met are read
  /// for these (plan 3I, decision 12).
  List<SearchSection> get askedSections => [
    for (final key in _order)
      if (_slots[key] case final slot?
          when slot.asked && _scope.includes(slot.provider))
        slot.value,
  ];

  /// Takes up the view [providers] (Ruling 2J-23, I6): see the class's doc.
  /// The fan-out never watches the view itself: its controller hands each
  /// value over, and with it the [scope] the view leads to, in one step: a
  /// provider that turns out to be of another sort as its plugin finishes
  /// loading isn't asked on the way (plan 3I, decision 2). After [cancel] it
  /// does nothing.
  void update(SearchableProviders providers, {SearchScope? scope}) {
    if (_cancelled) return;
    if (scope != null) _scope = scope;
    _hold(() => _merge(providers.providers));
  }

  /// Narrows or widens the query to [next] (Ruling 3G-6), every section
  /// keeping its key and its place:
  /// - a narrowing withdraws each SkyStream or CloudStream call out of
  ///   [next] that waits for its lane: from the pacer's `enter` until the
  ///   call goes on, the admission gap included. Its own scope is cancelled,
  ///   which takes it out of the lane's waiters; its ask's number moves on,
  ///   so its `ExtensionCancelled` ends nothing; and its section is held,
  ///   searching, not cut short. Nuvio's request and a Stremio add-on's ask
  ///   held while paused, not sent yet, are held the same way. A withdrawn
  ///   section follows the view as one never asked: cut short should its
  ///   provider leave (Ruling 3G-39). A call already running, Stremio's
  ///   stream and Nuvio's request sent run on, and what they bring is kept:
  ///   a narrowing never cuts a stream;
  /// - a widening asks every held section now in [next], once.
  ///
  /// The scope it has, or any after [cancel], changes nothing.
  void setScope(SearchScope next) {
    if (_cancelled || next == _scope) return;
    _scope = next;
    _hold(_settle);
  }

  /// Submits nothing new until [resume]: the calls in flight finish, and
  /// their answers land (Ruling 2J-5, the screen covered). Nuvio's TMDB
  /// request, which no pacer holds, is held too, its section searching
  /// (Ruling 3G-5), and so is each Stremio add-on's ask: no stream is opened
  /// (Ruling 3G-43). A stream open already runs on, its catalogs waiting at
  /// the paused pacer; an add-on's first answer waits for them as long, and not
  /// [kOtherListsWait] of a time in which they aren't asked.
  void pause() {
    if (_cancelled) return;
    _paused = true;
    _pacer.pause();
    for (final slot in _slots.values) {
      slot.endWait();
    }
  }

  /// Lets the calls waiting at the pacer go on, sends Nuvio's TMDB request
  /// held while paused, once, and asks the Stremio add-ons held, those the
  /// view lists now, in one stream (Ruling 3G-43). An add-on's answer that
  /// waited for its other catalogs has its wait anew.
  void resume() {
    if (_cancelled) return;
    _paused = false;
    _pacer.resume();
    for (final slot in _slots.values) {
      if (slot.lists.isNotEmpty) _settleStremio(slot, slot.run, closed: false);
    }
    final held = _heldTmdb;
    _heldTmdb = null;
    if (held case (final slot, final run) when _isCurrent(slot, run)) {
      unawaited(_searchTmdb(slot, run));
    }
    final addons = {
      for (final MapEntry(key: slot, value: run) in _heldStremio.entries)
        if (_isCurrent(slot, run)) slot: run,
    };
    _heldStremio.clear();
    if (addons.isNotEmpty) _hold(() => _searchStremio(addons));
  }

  /// Runs the section keyed [sectionId] again: SkyStream's or CloudStream's
  /// provider alone, under a new scope of its own, Stremio's add-on alone in
  /// a stream of its own, or Nuvio's TMDB request, the last two held while
  /// paused. Only a section in the scope that was asked and failed or was
  /// cut short runs again, and only while the view last taken up lists its
  /// provider: one whose provider left asks nothing, until its entry comes
  /// back (Ruling 3G-42). One whose provider could not load, or one cut
  /// short as its provider left the view still loading, or with its ask
  /// withdrawn (Rulings 3G-39 and 3G-41), is asked nothing.
  void retry(String sectionId) => _runAgain(sectionId, const {
    SearchSectionStatus.failed,
    SearchSectionStatus.cutShort,
  });

  /// Runs the section keyed [sectionId] again because a site it met cleared
  /// its bot check (plan 3I, decision 12): as [retry] does, and one that came
  /// back empty too, since a provider behind a check may simply find nothing.
  /// Whether it runs: a section with results, or one that still searches, is
  /// left as it is.
  bool askAgain(String sectionId) => _runAgain(sectionId, const {
    SearchSectionStatus.failed,
    SearchSectionStatus.cutShort,
    SearchSectionStatus.none,
  });

  /// Asks the section keyed [sectionId] once more, alone, should it have ended
  /// as one of [ended]: only one in the scope that was asked, and whose
  /// provider the view last taken up lists. Whether it runs.
  bool _runAgain(String sectionId, Set<SearchSectionStatus> ended) {
    if (_cancelled || !_listed.contains(sectionId)) return false;
    final slot = _slots[sectionId];
    if (slot == null ||
        !_scope.includes(slot.provider) ||
        !slot.asked ||
        !ended.contains(slot.status)) {
      return false;
    }
    _hold(() {
      slot.due = true;
      _askDue();
    });
    return true;
  }

  /// Cancels the query's scope, and so every system's and every call's,
  /// waiting or in flight. Nothing changes after, and [onChange] is not
  /// called again. The caller's parent scope is left alone. A second cancel,
  /// or one after the parent's, ends the Stremio searches still open, if
  /// any, and does nothing more.
  void cancel() {
    _heldTmdb = null;
    _heldStremio.clear();
    _queryScope.cancel();
    for (final stream in _stremioStreams) {
      unawaited(stream.subscription?.cancel());
    }
    _stremioStreams.clear();
    for (final slot in _slots.values) {
      slot.dropLists();
    }
  }

  /// The query's pacer, for tests.
  @visibleForTesting
  FanOutPacer get debugPacer => _pacer;

  /// [system]'s scope once its first call has made it, else null, for tests:
  /// Stremio's is gone from a cut until its next stream makes it anew (Ruling
  /// 3G-43).
  @visibleForTesting
  CallScope? debugSystemScope(ExtensionSystem system) => _systemScopes[system];

  // -- The sections ------------------------------------------------------------

  /// Takes up [view]'s entries in three steps, Nuvio's left out while it is
  /// to have no section, then asks those due.
  void _merge(List<SearchableProvider> view) {
    final entries = _searchable(view);
    final inView = {for (final entry in entries) entry.id: entry};
    _listed
      ..clear()
      ..addAll(inView.keys);
    // An entry the view still lists follows it until it is asked, one cut
    // short as it left the view included, should it come back. A withdrawn
    // ask never started: its section follows the view as one never asked
    // (Ruling 3G-39).
    for (final MapEntry(key: key, value: slot) in _slots.entries) {
      final entry = inView[key];
      if (entry == null) continue;
      if (slot.asked) {
        // What a loaded provider has is the view's to say after its ask too:
        // the scope reads it.
        if (entry.state == SearchableState.ready &&
            entry.liveOnly != slot.provider.liveOnly) {
          slot
            ..provider = entry
            ..touch();
          _changed();
        }
        continue;
      }
      if (slot.provider == entry && slot.status == _statusOf(entry)) continue;
      _follow(slot, entry);
      _changed();
    }
    // A pending plugin's one section, gone from the view while its
    // providers are in it: they take its place. Any other section the view
    // dropped keeps its place: answered, or with its call running, as it
    // was. An ask of it that has not started (a SkyStream or CloudStream
    // call waiting for its lane, the admission gap included, or Nuvio's
    // request or a Stremio add-on's ask held while paused) is withdrawn
    // first, as a narrowing withdraws one, and never searches (Rulings
    // 3G-39, 3G-41 and 3G-43). One never asked, pending or held out of the
    // scope, or withdrawn, is cut short: nothing will search it now, and the
    // query can finish (Ruling 2J-43). A plugin's one section goes even where
    // each of its providers has a section already, as after an update of the
    // plugin while its answers are held: it stood in for them alone.
    final order = <String>[];
    for (final key in _order) {
      final slot = _slots[key]!;
      final listed = inView.containsKey(key);
      if (!listed) _withdraw(slot);
      if (listed || slot.asked) {
        order.add(key);
        continue;
      }
      final providers = [
        if (slot.provider.provider == null)
          for (final entry in entries)
            if (entry.plugin == slot.provider.plugin) entry,
      ];
      if (providers.isEmpty) {
        if (slot.status == SearchSectionStatus.searching) {
          slot
            ..status = SearchSectionStatus.cutShort
            ..landed = null
            ..due = false
            ..touch();
          _changed();
        }
        order.add(key);
        continue;
      }
      _slots.remove(key);
      for (final entry in providers) {
        if (_slots.containsKey(entry.id)) continue;
        _slots[entry.id] = _follow(_Slot(entry), entry);
        order.add(entry.id);
      }
      _changed();
    }
    // An add-on that Stremio's stream still owes an answer, gone from the
    // view: the streams are cut whole, and asked again for the rest (Ruling
    // 3G-43).
    if (_owedAddonLeft()) _cutStremio(inView);
    // A provider new to the query: right after the nearest one before it in
    // the view that has a section, else right before the nearest one after
    // it.
    for (final (index, entry) in entries.indexed) {
      if (_slots.containsKey(entry.id)) continue;
      _slots[entry.id] = _follow(_Slot(entry), entry);
      order.insert(_placeOf(order, entries, index), entry.id);
      _changed();
    }
    _order
      ..clear()
      ..addAll(order);
    _settle();
  }

  /// [entries] without Nuvio's entry while it is to have no section (Ruling
  /// 3G-5): it has none yet, and TMDB couldn't be searched as it came into
  /// the view. That is read as it comes, at the query's start or later, and
  /// not again while it stays; one that leaves and comes back is read anew.
  List<SearchableProvider> _searchable(List<SearchableProvider> entries) {
    final listed = entries.any(_isNuvio);
    if (listed && !_nuvioListed) _tmdbKeyed = _sources.canSearchTmdb;
    _nuvioListed = listed;
    if (!listed || _tmdbKeyed) return entries;
    return [
      for (final entry in entries)
        if (!_isNuvio(entry) || _slots.containsKey(entry.id)) entry,
    ];
  }

  /// Whether [entry] is Nuvio's, whose section is TMDB's search.
  static bool _isNuvio(SearchableProvider entry) =>
      entry.system == ExtensionSystem.nuvio;

  /// Where in [order] the entry at [index] of [entries] goes.
  static int _placeOf(
    List<String> order,
    List<SearchableProvider> entries,
    int index,
  ) {
    for (var before = index - 1; before >= 0; before--) {
      final at = order.indexOf(entries[before].id);
      if (at >= 0) return at + 1;
    }
    for (var after = index + 1; after < entries.length; after++) {
      final at = order.indexOf(entries[after].id);
      if (at >= 0) return at;
    }
    return order.length;
  }

  /// Makes [slot], not asked yet, [entry]'s: searching and due when it is
  /// ready, searching when it is pending, failed when it is failed.
  _Slot _follow(_Slot slot, SearchableProvider entry) {
    slot
      ..provider = entry
      ..hits = const []
      ..dropLists()
      ..due = entry.state == SearchableState.ready
      ..status = _statusOf(entry)
      ..landed = entry.state == SearchableState.failed ? null : slot.landed
      ..failure = entry.state == SearchableState.failed
          ? FailureReason.other
          : null
      ..touch();
    return slot;
  }

  /// What a section not asked yet reads for [entry]: failed when it could
  /// not load, else searching.
  static SearchSectionStatus _statusOf(SearchableProvider entry) =>
      entry.state == SearchableState.failed
      ? SearchSectionStatus.failed
      : SearchSectionStatus.searching;

  /// Holds to the scope: withdraws what waits out of it, and asks what is due
  /// in it.
  void _settle() {
    for (final key in _order) {
      final slot = _slots[key]!;
      if (!_scope.includes(slot.provider)) _withdraw(slot);
    }
    _askDue();
  }

  /// Asks each section that is due and in the scope, in the sections' order:
  /// SkyStream's and CloudStream's one by one, Stremio's in one stream, and
  /// Nuvio's of TMDB, those two held while paused. One out of the scope
  /// stays due: held, until a widening. A query that is over asks nothing.
  void _askDue() {
    if (_cancelled) return;
    final addons = <_Slot, int>{};
    for (final key in _order) {
      final slot = _slots[key]!;
      if (!slot.due || !_scope.includes(slot.provider)) continue;
      slot.due = false;
      if (slot.provider.system == ExtensionSystem.stremio) {
        addons[slot] = _begin(slot);
      } else if (_isNuvio(slot.provider)) {
        _askTmdb(slot, _begin(slot));
      } else {
        unawaited(_search(slot, _begin(slot)));
      }
    }
    if (addons.isNotEmpty) _askStremio(addons);
  }

  /// Starts [slot]'s next ask: searching, with nothing yet. Gives the ask's
  /// number.
  int _begin(_Slot slot) {
    slot
      ..asked = true
      ..status = SearchSectionStatus.searching
      ..hits = const []
      ..dropLists()
      ..failure = null
      ..touch();
    _changed();
    return ++slot.run;
  }

  /// Whether [run] is [slot]'s ask still, and the query is live.
  bool _isCurrent(_Slot slot, int run) => !_cancelled && slot.run == run;

  /// Withdraws [slot]'s ask if it has not started: its SkyStream or
  /// CloudStream call waiting for its lane, or Nuvio's request or its
  /// Stremio add-on's ask held while paused. A narrowing withdraws it out of
  /// the scope, and [_merge] out of the view (Rulings 3G-41 and 3G-43). Its
  /// ask's number moves on first, so that whatever the withdrawn ask comes
  /// to ends nothing, and it is due again and not asked, as it was before
  /// its ask: held out of the scope until a widening asks it, and following
  /// the view as one never asked, so cut short should its entry leave
  /// (Ruling 3G-39). An ask that has started runs on.
  void _withdraw(_Slot slot) {
    final waiting = slot.waiting;
    final heldTmdb = _holdsTmdb(slot);
    final heldStremio = _heldStremio[slot] == slot.run;
    if (waiting == null && !heldTmdb && !heldStremio) return;
    slot
      ..asked = false
      ..run += 1
      ..due = true
      ..waiting = null;
    if (heldTmdb) _heldTmdb = null;
    if (heldStremio) _heldStremio.remove(slot);
    waiting?.cancel();
  }

  /// Whether [slot]'s ask is Nuvio's request held while paused, not sent.
  bool _holdsTmdb(_Slot slot) => switch (_heldTmdb) {
    (final heldSlot, final run) => identical(heldSlot, slot) && run == slot.run,
    null => false,
  };

  /// [system]'s scope, a child of the query's, made with its first call.
  CallScope _systemScopeOf(ExtensionSystem system) =>
      _systemScopes[system] ??= CallScope(parent: _queryScope);

  /// Ends [slot]'s ask [run] as [status], unless another ask, or the query's
  /// cancel, came first.
  void _end(
    _Slot slot,
    int run,
    SearchSectionStatus status, {
    List<SearchHit> hits = const [],
    FailureReason? failure,
  }) {
    if (!_isCurrent(slot, run)) return;
    slot
      ..status = status
      ..hits = List.unmodifiable(hits)
      ..landed = _landingOf(slot, hits)
      ..failure = failure
      ..waiting = null
      ..touch();
    _changed();
  }

  /// The number [slot] lands at with [hits], which it ends with or has so far:
  /// its own while it has one, else the next, and none without titles.
  int? _landingOf(_Slot slot, List<SearchHit> hits) =>
      hits.isEmpty ? null : slot.landed ?? ++_landings;

  /// Tells [onChange] the sections changed: now, or once [_hold] ends.
  void _changed() {
    if (_cancelled) return;
    _sections = null;
    if (_holding > 0) {
      _changedInHold = true;
      return;
    }
    _onChange(sections);
  }

  /// Runs [body], then tells [onChange] once of whatever it changed, unless
  /// [tell] is false: the sections a fan-out starts with are read.
  void _hold(void Function() body, {bool tell = true}) {
    _holding++;
    try {
      body();
    } finally {
      _holding--;
    }
    if (_holding > 0 || !_changedInHold) return;
    _changedInHold = false;
    if (tell && !_cancelled) _onChange(sections);
  }

  // -- SkyStream and CloudStream ----------------------------------------------

  /// [slot]'s ask [run]: its provider's call, under a scope of its own, a
  /// child of its system's, once the pacer lets it into its lane, then the
  /// title words, then the cut. Withdrawn while it waits, by a narrowing or
  /// as its provider leaves the view (Rulings 3G-6 and 3G-41), its own
  /// scope's cancel takes it out of the lane's waiters, and its
  /// `ExtensionCancelled` ends nothing; withdrawn as the pacer lets it in, it
  /// leaves the lane at once, and never searches. Its section's last call's
  /// scope, whose call has ended, is detached as it starts (Ruling 3G-44,
  /// m-1), so its system's scope keeps one call's per section, and the
  /// query's cancel still reaches the last.
  Future<void> _search(_Slot slot, int run) async {
    final provider = slot.provider;
    final lane = provider.system == ExtensionSystem.cloudstream
        ? ExtensionLane.cloudstream
        : ExtensionLane.js;
    final call = CallScope(parent: _systemScopeOf(provider.system));
    slot.lastCall?.detach();
    slot
      ..lastCall = call
      ..waiting = call;
    final ProviderAnswer answer;
    try {
      final entered = _pacer.enter(lane, provider.plugin, call);
      if (entered != null) await entered;
      // The admission gap: the pacer lets a waiter in before it goes on, so
      // a withdrawal, or the query's cancel, can land in between. Its run
      // moved on, it gives its place back at once, and searches nothing.
      if (!_isCurrent(slot, run)) {
        _pacer.leave(lane);
        return;
      }
      slot.waiting = null;
      try {
        answer = await _sources.search(
          provider,
          _query,
          scope: call,
          priority: _priority,
        );
      } finally {
        _pacer.leave(lane);
      }
    } on ExtensionCancelled {
      _end(slot, run, SearchSectionStatus.cutShort);
      return;
    } on ExtensionFailure catch (failure) {
      _end(
        slot,
        run,
        SearchSectionStatus.failed,
        failure: failureReasonOf(failure),
      );
      return;
    } on Object {
      _end(slot, run, SearchSectionStatus.failed, failure: FailureReason.other);
      return;
    }
    if (!_isCurrent(slot, run)) return;
    // The filter's and the cut's errors alone are the section's: what
    // [onChange] throws as [_end] tells it is the callback's, and no
    // provider's failure (Ruling 2J-44 (4)).
    final List<SearchHit> hits;
    try {
      final keep = _keep;
      final kept = keep == null ? null : await keep(_query, answer.titles);
      if (!_isCurrent(slot, run)) return;
      hits = _cut(answer, kept);
    } on Object {
      _end(slot, run, SearchSectionStatus.failed, failure: FailureReason.other);
      return;
    }
    _end(
      slot,
      run,
      hits.isEmpty ? SearchSectionStatus.none : SearchSectionStatus.results,
      hits: hits,
    );
  }

  /// [answer]'s hits: of the first [kSearchSectionMax] of the indices [kept]
  /// gives, or of its first titles when [kept] is null. An index that names
  /// no title is passed over.
  static List<SearchHit> _cut(ProviderAnswer answer, List<int>? kept) {
    final count = answer.titles.length;
    final hits = <SearchHit>[];
    if (kept == null) {
      for (var i = 0; i < count && hits.length < kSearchSectionMax; i++) {
        hits.add(answer.hitAt(i));
      }
      return hits;
    }
    for (final index in kept) {
      if (hits.length == kSearchSectionMax) break;
      if (index < 0 || index >= count) continue;
      hits.add(answer.hitAt(index));
    }
    return hits;
  }

  // -- Nuvio ------------------------------------------------------------------

  /// Sends [slot]'s TMDB ask [run], or holds it while the fan-out is paused,
  /// to be sent at [resume]: no pacer holds it.
  void _askTmdb(_Slot slot, int run) {
    if (_paused) {
      _heldTmdb = (slot, run);
      return;
    }
    unawaited(_searchTmdb(slot, run));
  }

  /// [slot]'s ask [run] of Nuvio's section: TMDB's search, one request under
  /// Nuvio's own scope, outside the pacer. Its hits are the sources' cut, and
  /// no title words judge them (Ruling 3G-5).
  Future<void> _searchTmdb(_Slot slot, int run) async {
    final List<SearchHit> hits;
    try {
      hits = await _sources.searchTmdb(
        _query,
        scope: _systemScopeOf(ExtensionSystem.nuvio),
      );
    } on MetadataCancelled {
      _end(slot, run, SearchSectionStatus.cutShort);
      return;
    } on TmdbOffline {
      _end(
        slot,
        run,
        SearchSectionStatus.failed,
        failure: FailureReason.offline,
      );
      return;
    } on Object {
      // Any other TMDB failure, or any other error.
      _end(slot, run, SearchSectionStatus.failed, failure: FailureReason.other);
      return;
    }
    _end(
      slot,
      run,
      hits.isEmpty ? SearchSectionStatus.none : SearchSectionStatus.results,
      hits: hits.take(kSearchSectionMax).toList(),
    );
  }

  // -- Stremio -----------------------------------------------------------------

  /// Asks the Stremio add-ons whose sections are [runs]' keys, each at its
  /// ask's number: in one stream, or, while paused, held until [resume]
  /// asks those the view then lists (Ruling 3G-43).
  void _askStremio(Map<_Slot, int> runs) {
    if (_paused) {
      _heldStremio.addAll(runs);
      return;
    }
    _searchStremio(runs);
  }

  /// Whether an add-on that a Stremio stream still owes an answer is gone
  /// from the view last taken up.
  bool _owedAddonLeft() {
    for (final stream in _stremioStreams) {
      for (final MapEntry(key: slot, value: run) in stream.runs.entries) {
        if (_owes(slot, run) && !_listed.contains(slot.key)) return true;
      }
    }
    return false;
  }

  /// Whether [run] is [slot]'s Stremio ask still, its stream owing it
  /// answers.
  bool _owes(_Slot slot, int run) => _isCurrent(slot, run) && slot.owed > 0;

  /// Cuts Stremio's streams whole, as an add-on one of them still owes has
  /// left the view, [inView] (Ruling 3G-43): the runtime can't drop one
  /// add-on from a stream. Stremio's scope, which each stream runs under, is
  /// cancelled, so every catalog request still open ends and gives its lane
  /// place back once, and the streams close; the next stream makes the scope
  /// anew. Each add-on still owed has its ask's number moved on before
  /// anything the cancel brings can land, so that the cancel ends nothing:
  /// - one gone from the view is settled as an add-on whose stream closed
  ///   with answers owed: cut short, unless it holds hits or a catalog of it
  ///   failed. Cut short, it is no longer asked, so it follows its entry
  ///   again should it come back, as a withdrawn ask does (Ruling 3G-49,
  ///   N-2);
  /// - one still in it follows its entry again as one never asked: due, and
  ///   so asked again by the merge's [_askDue], all of them in one new
  ///   stream, held while paused, or held out of the scope until a widening.
  ///
  /// An answered add-on keeps what it holds.
  void _cutStremio(Map<String, SearchableProvider> inView) {
    _systemScopes.remove(ExtensionSystem.stremio)?.cancel();
    for (final stream in _stremioStreams) {
      for (final MapEntry(key: slot, value: run) in stream.runs.entries) {
        if (!_owes(slot, run)) continue;
        final entry = inView[slot.key];
        if (entry == null) {
          _settleStremio(slot, run, closed: true);
          slot.run += 1;
          if (slot.status == SearchSectionStatus.cutShort) slot.asked = false;
        } else {
          slot
            ..asked = false
            ..run += 1;
          _follow(slot, entry);
          _changed();
        }
      }
    }
  }

  /// Asks the Stremio add-ons whose sections are [runs]' keys, each at its
  /// ask's number, in one stream narrowed to them, each gathering its
  /// catalogs' hits.
  void _searchStremio(Map<_Slot, int> runs) {
    final slots = runs.keys.toList();
    final byAddon = {for (final slot in slots) slot.provider.plugin: slot};
    final addons = byAddon.keys.toSet();
    final Stream<CallResult<StremioSearchBatch>> stream;
    try {
      final named = _sources.stremioCatalogs(addons);
      for (final slot in slots) {
        slot
          ..owed = [
            for (final addon in named)
              if (addon == slot.provider.plugin) addon,
          ].length
          ..catalogFailure = null;
      }
      stream = _sources.searchStremio(
        _query,
        addons: addons,
        scope: _systemScopeOf(ExtensionSystem.stremio),
        pacer: _pacer,
      );
    } on Object {
      for (final slot in slots) {
        _end(
          slot,
          runs[slot]!,
          SearchSectionStatus.failed,
          failure: FailureReason.other,
        );
      }
      return;
    }
    // An add-on named for no catalog is owed nothing: it is none at once.
    for (final slot in slots) {
      _settleStremio(slot, runs[slot]!, closed: false);
    }
    final open = _StremioStream(runs);
    open.subscription = stream.listen(
      (result) => _onStremio(byAddon, runs, result),
      onError: (Object _) {},
      onDone: () {
        _stremioStreams.remove(open);
        for (final slot in slots) {
          // The caller's scope may have ended the query, without [cancel].
          if (_cancelled) slot.dropLists();
          _settleStremio(slot, runs[slot]!, closed: true);
        }
      },
    );
    _stremioStreams.add(open);
  }

  /// One catalog's answer, [result], of the stream whose add-ons' sections
  /// are [byAddon] at their asks [runs].
  void _onStremio(
    Map<ExtensionId, _Slot> byAddon,
    Map<_Slot, int> runs,
    CallResult<StremioSearchBatch> result,
  ) {
    final slot = byAddon[result.extension];
    if (slot == null) return;
    final run = runs[slot]!;
    if (!_isCurrent(slot, run)) return;
    slot.owed--;
    switch (result) {
      case CallValue<StremioSearchBatch>(:final value):
        final hits = _sources.stremioHits(value);
        if (hits.isNotEmpty) {
          slot.lists.add(
            AnsweredList(
              _searched,
              place: value.place,
              titles: hits,
              nameOf: (hit) => hit.title,
              yearOf: (hit) => hit.year,
            ),
          );
        }
      case CallError<StremioSearchBatch>(:final failure):
        slot.catalogFailure ??= failureReasonOf(failure);
    }
    _settleStremio(slot, run, closed: false);
  }

  /// Settles [slot]'s Stremio ask [run] as far as it can be: results with
  /// hits, which wait for the catalogs still owed unless the stream has
  /// [closed], some show already or it has [waited]; with none, once nothing
  /// is owed or its stream has [closed], failed when a catalog failed, else
  /// none, or cut short when answers were still owed. Tells of the change.
  void _settleStremio(
    _Slot slot,
    int run, {
    required bool closed,
    bool waited = false,
  }) {
    if (!_isCurrent(slot, run)) return;
    final owed = slot.owed > 0;
    var grew = false;
    if (slot.lists.isNotEmpty) {
      if (owed && !closed && !waited && slot.hits.isEmpty) {
        if (_paused) return;
        slot.wait ??= Timer(
          kOtherListsWait,
          () => _settleStremio(slot, run, closed: false, waited: true),
        );
        return;
      }
      grew = _show(slot);
    }
    final SearchSectionStatus status;
    if (slot.hits.isNotEmpty) {
      status = SearchSectionStatus.results;
    } else if (owed && !closed) {
      return;
    } else if (slot.catalogFailure != null) {
      status = SearchSectionStatus.failed;
    } else {
      status = owed ? SearchSectionStatus.cutShort : SearchSectionStatus.none;
    }
    final failure = status == SearchSectionStatus.failed
        ? slot.catalogFailure
        : null;
    if (!grew && slot.status == status && slot.failure == failure) return;
    slot
      ..status = status
      ..landed = _landingOf(slot, slot.hits)
      ..failure = failure
      ..touch();
    _changed();
  }

  /// Puts what [slot]'s catalogs have answered behind the hits that show, in
  /// one order, each title once and up to [kSearchSectionMax] in all. Gives
  /// whether there was any.
  bool _show(_Slot slot) {
    final shown = {for (final hit in slot.hits) titleIdOf(hit.target)};
    final more = [
      for (final hit in nearestFirst(slot.lists))
        if (shown.add(titleIdOf(hit.target))) hit,
    ].take(kSearchSectionMax - slot.hits.length);
    slot.dropLists();
    if (more.isEmpty) return false;
    slot.hits = List.unmodifiable([...slot.hits, ...more]);
    return true;
  }
}

/// One section's state, as the fan-out keeps it.
final class _Slot {
  _Slot(this.provider);

  /// Its provider: the view's entry it was asked as, or the one it follows
  /// until it is asked.
  SearchableProvider provider;

  /// Its key: its provider's id, which no entry it follows changes.
  String get key => provider.id;

  SearchSectionStatus status = SearchSectionStatus.searching;
  List<SearchHit> hits = const [];
  FailureReason? failure;

  /// Its number among those that have landed ([SearchSection.landed]).
  int? landed;

  /// Whether it was asked in this query; until then it follows the view. A
  /// withdrawal undoes it: the withdrawn ask never started (Ruling 3G-39).
  bool asked = false;

  /// Whether it is to be asked once the change at hand is taken up, or, out
  /// of the scope, once a widening brings it in: held until then.
  bool due = false;

  /// Its asks' count: an answer of an earlier ask, or of a withdrawn one,
  /// changes nothing.
  int run = 0;

  /// Its SkyStream or CloudStream call's own scope while the call waits for
  /// its lane: from the pacer's `enter` until it goes on, or its ask ends.
  /// What a withdrawal cancels (Rulings 3G-6 and 3G-41).
  CallScope? waiting;

  /// Its last SkyStream or CloudStream call's own scope: detached from its
  /// system's as its next call starts (Ruling 3G-44, m-1).
  CallScope? lastCall;

  /// For a Stremio add-on's ask: the catalogs it was named for whose answers
  /// have not come, and the reason of its first catalog that failed.
  int owed = 0;
  FailureReason? catalogFailure;

  /// The answers of its catalogs that don't show yet, and the timer that ends
  /// their wait for the others.
  final List<AnsweredList<SearchHit>> lists = [];
  Timer? wait;

  /// Drops [lists], and ends their wait.
  void dropLists() {
    lists.clear();
    endWait();
  }

  void endWait() {
    wait?.cancel();
    wait = null;
  }

  SearchSection? _value;

  /// Its section, made once per change.
  SearchSection get value => _value ??= SearchSection(
    provider: provider,
    status: status,
    hits: hits,
    landed: landed,
    failure: failure,
  );

  /// Drops [value], once the slot has changed.
  void touch() => _value = null;
}

/// One Stremio search the fan-out opened, until it ends: its subscription,
/// and each of its add-ons' sections at its ask's number.
final class _StremioStream {
  _StremioStream(this.runs);

  final Map<_Slot, int> runs;
  StreamSubscription<CallResult<StremioSearchBatch>>? subscription;
}
