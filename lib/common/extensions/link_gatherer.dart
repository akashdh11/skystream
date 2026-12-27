/// The links to one title from Stremio's add-ons and Nuvio's scrapers, with
/// what became of each of them (phase 4, 4A-5): what a sources panel is made
/// from, and where the player's other links come from.
library;

import 'dart:async';

import 'package:collection/collection.dart' show groupBy;
import 'package:flutter/foundation.dart' show immutable;
import 'package:sky_core/sky_core.dart'
    show
        Episode,
        ExtensionId,
        ExtensionSystem,
        MultimediaContentType,
        MultimediaItem,
        TmdbKind,
        parseTmdbKey,
        redactAddresses;
import 'package:sky_data/sky_data.dart' show ExtensionIds;
import 'package:sky_extensions/sky_extensions.dart'
    show
        CallPriority,
        CallScope,
        ExtensionFailure,
        NuvioRunOutcome,
        NuvioScraperStatus,
        NuvioStream,
        NuvioStreamRequest,
        NuvioStreamsProgress,
        StremioAddonStatus,
        StremioMeta,
        StremioQueryOutcome,
        StremioStream,
        StremioStreamRequest,
        StremioStreamsGap,
        StremioStreamsProgress,
        stremioHasNumber,
        stremioNameIsATitles;
import 'package:skystream/common/extensions/failure_reason.dart';
import 'package:skystream/common/extensions/sources_calls.dart';
import 'package:skystream/common/extensions/title_kind.dart' show playedEntryOf;
import 'package:skystream/common/extensions/title_service.dart';
import 'package:skystream/common/sources/source_link.dart';

/// What Stremio's add-ons are asked for the links of [title], or of its
/// [episode]; null for a title that holds no id of theirs: a provider's, and
/// an AniList one shown from its own details (Ruling 3K-10).
///
/// - A Stremio title is asked for by its meta and the episode's video id, as
///   the type its add-on published it as, else the meta's.
///   One thing to play is asked for with no [episode] named: a show with one
///   entry by that one, and a film or a live channel by the video that stands for
///   it, where it has one ([_ownVideoIdOf]).
///   A live one, and one whose name is a channel's ([stremioNameIsATitles]), go
///   without the title's name and year: with an opaque id those are looked up in
///   Cinemeta.
///   A show's only entry without a number of its own is asked for by its id and
///   the title's: no season has an episode 0 to ask for.
/// - A TMDB title is asked for by its kind and its ids
///   ([tmdbStremioRequestOf]).
StremioStreamRequest? stremioRequestOf(LoadedTitle title, Episode? episode) {
  final item = title.item;
  switch (title.origin) {
    case StremioOrigin(:final meta):
      final type = item.addonType ?? meta.type;
      final isLive = item.contentType == MultimediaContentType.livestream;
      final entry = playedEntryOf(item, episode, type: type);
      final hasPlace = episode != null || _isNumbered(entry);
      final hasName =
          !isLive &&
          stremioNameIsATitles(
            type,
            hasNumber: stremioHasNumber(entry?.season, entry?.episode),
          );
      return StremioStreamRequest(
        type: type,
        contentId: meta.id,
        videoId: entry?.url ?? _ownVideoIdOf(meta, isLive: isLive),
        season: hasPlace ? entry?.season : null,
        episode: hasPlace ? entry?.episode : null,
        imdbId: item.imdbId,
        tmdbId: item.tmdbId,
        title: hasName ? item.title : null,
        year: hasName ? item.year : null,
      );
    case TmdbOrigin(:final kind):
      return tmdbStremioRequestOf(item, episode, kind: kind);
    case ProviderOrigin() || AniListOrigin() || SavedOrigin():
      return null;
  }
}

/// Whether an add-on that is asked for [entry] by its season and number can find
/// it. One without a number has 0.
bool _isNumbered(Episode? entry) => entry != null && entry.episode > 0;

/// The id of the video that a title without entries is asked for by: the one that
/// [meta] says stands for it, else a film's only one. A live channel's can be a
/// programme of its guide, which no link is asked for by, also where the add-on
/// names the one that is on.
String? _ownVideoIdOf(StremioMeta meta, {required bool isLive}) {
  final named = meta.defaultVideoId;
  final isProgramme =
      isLive &&
      meta.videos.any(
        (video) =>
            video.id == named && (meta.hasScheduledVideos || video.isBroadcast),
      );
  if (named != null && !isProgramme) return named;
  return switch (meta.videos) {
    [final only] when !isLive => only.id,
    _ => null,
  };
}

/// What Stremio's add-ons are asked for the links of [item], a TMDB title of
/// [kind], or of its [episode]; null for one with neither an IMDb nor a TMDB id.
/// The sources panel and the player's next episode both ask by this.
///
/// It is asked for as a movie or a series by its kind, by its IMDb id, else by
/// `tmdb:<id>` alone. An empty content id is opaque, and with no title the
/// fan-out looks nothing up by name; `tmdb:<id>` as the content id would make an
/// episode's second id `tmdb:<season>:<episode>`, another title. It has no video
/// id: an episode's address is the history's key, which no add-on reads.
StremioStreamRequest? tmdbStremioRequestOf(
  MultimediaItem item,
  Episode? episode, {
  required TmdbKind kind,
}) {
  final imdbId = item.imdbId?.trim() ?? '';
  final byImdb = imdbId.isNotEmpty;
  if (!byImdb && item.tmdbId == null) return null;
  return StremioStreamRequest(
    type: switch (kind) {
      TmdbKind.movie => 'movie',
      TmdbKind.tv => 'series',
    },
    contentId: imdbId,
    season: episode?.season,
    episode: episode?.episode,
    imdbId: byImdb ? imdbId : null,
    tmdbId: item.tmdbId,
    title: byImdb ? item.title : null,
    year: byImdb ? item.year : null,
  );
}

/// The kind of [item], a TMDB title without its page's origin, as the player
/// has it: its history key's, else what its type says. TMDB knows films and
/// shows alone, so whatever isn't a film is a show.
TmdbKind tmdbKindOf(MultimediaItem item) =>
    parseTmdbKey(item.url)?.kind ??
    (item.contentType == MultimediaContentType.movie
        ? TmdbKind.movie
        : TmdbKind.tv);

/// What Nuvio's scrapers are asked for the links of [item], or of its
/// [episode]: by its TMDB id, else by its IMDb id, which a run looks up with
/// the TMDB key. Null when it has neither, or an IMDb id alone and there is no
/// key ([hasTmdbKey]; Ruling 2J-16).
///
/// A show with one episode so far is asked for by that one, also with no
/// [episode] named: TMDB counts films and shows apart, and a film with the show's
/// number is another title. Null when that one has no number to ask by.
NuvioStreamRequest? nuvioRequestOf(
  MultimediaItem item,
  Episode? episode, {
  required bool hasTmdbKey,
}) {
  final tmdbId = item.tmdbId;
  final imdbId = item.imdbId?.trim() ?? '';
  if (tmdbId == null && (imdbId.isEmpty || !hasTmdbKey)) return null;
  if (nuvioGapOf(item, episode) == LinkGap.notHandled) return null;
  final played = scrapedEpisodeOf(item, episode);
  return NuvioStreamRequest(
    tmdbId: tmdbId == null ? imdbId : '$tmdbId',
    mediaType: played == null ? 'movie' : 'tv',
    season: played?.season,
    episode: played?.episode,
  );
}

/// The episode of [item] that scrapers are asked for, by its season and its
/// number: [episode], or of a show with one entry so far that one. Null for a
/// film, and for a show's only video without a number.
Episode? scrapedEpisodeOf(MultimediaItem item, Episode? episode) {
  final played = playedEntryOf(item, episode, type: item.addonType);
  return episode ?? (_isNumbered(played) ? played : null);
}

/// Why [nuvioRequestOf] has nothing to ask for: scrapers find an episode by its
/// season and its number alone, and what is played has none; else the title has
/// no id for them, or no key to look it up with.
LinkGap nuvioGapOf(MultimediaItem item, Episode? episode) =>
    scrapedEpisodeOf(item, episode) == null &&
        playedEntryOf(item, episode, type: item.addonType) != null
    ? LinkGap.notHandled
    : LinkGap.noId;

/// Where one finder stands.
enum LinkFinderState {
  /// Asked, and not answered yet.
  waiting,

  /// It is over, and didn't fail: it gave links, it had none, or it was asked
  /// nothing because it has none for such titles
  /// ([ExtensionProblem.notHandled]).
  answered,

  /// It failed, or stopped before it answered: [LinkFinder.problem] says why.
  failed,
}

/// One add-on or scraper that was asked for links: a line of the panel's
/// Details.
@immutable
final class LinkFinder {
  const LinkFinder({
    required this.id,
    required this.name,
    required this.state,
    this.linkCount = 0,
    this.problem,
  });

  /// The add-on or the scraper, as [SourceLink.finder] names it.
  final ExtensionId id;

  /// Its name; two finders can share one, and a scraper can have none.
  final String name;

  final LinkFinderState state;

  /// How many of the list's links are its own. One that was asked again and
  /// failed, or found nothing, still has those of its last answer.
  final int linkCount;

  /// Why it failed; or [ExtensionProblem.notHandled], which is no failure.
  final ExtensionProblem? problem;

  /// Its system: Stremio's for an add-on, Nuvio's for a scraper.
  ExtensionSystem get system => id.system;

  /// Whether it failed, and so has a Retry ([LinkGatherer.retry]).
  bool get canRetry => state == LinkFinderState.failed;

  @override
  String toString() => redactAddresses(
    'LinkFinder($id, ${state.name}, $linkCount links'
    '${problem == null ? '' : ', $problem'})',
  );
}

/// Why nobody of a system was asked.
enum LinkGap {
  /// No add-on that has links, or no scraper, is switched on:
  /// [LinkGatherer.retry] looks again.
  noneOn,

  /// The title has no id the system can be asked by.
  noId,

  /// Scrapers are on, and none has links for titles of this kind, or for one
  /// that they can't be asked for ([nuvioGapOf]).
  notHandled,

  /// It stopped before it named anyone: [LinkGatherer.retry] asks it again.
  stopped,
}

/// A list of links as it stands: what [LinkGatherer] has gathered.
@immutable
final class GatheredLinks {
  const GatheredLinks({
    required this.links,
    required this.finders,
    this.ids = const [],
    this.gaps = const {},
    this.isGathering = false,
  });

  /// Every link so far, finder by finder, each one's in its own order: the
  /// same whoever answered first, but for their numbers. `rankLinks` puts them
  /// best first.
  ///
  /// Links that open another app are among them ([SourceLink.opensApp]).
  final List<SourceLink> links;

  /// Everyone who was asked: Stremio's add-ons, then Nuvio's scrapers, each in
  /// their system's order.
  final List<LinkFinder> finders;

  /// The ids the title was asked for by, each once, with no address in them.
  final List<String> ids;

  /// Why a system asked nobody, for each that did not.
  final Map<ExtensionSystem, LinkGap> gaps;

  /// Whether an answer is still to come: from a system that is still starting
  /// too, which has no gap and named nobody.
  final bool isGathering;

  /// How many finders were asked.
  int get asked => finders.length;

  /// How many of them are over.
  int get answered =>
      finders.where((finder) => finder.state != LinkFinderState.waiting).length;

  /// Its counts: never an address.
  @override
  String toString() =>
      'GatheredLinks(${links.length} links, $answered/$asked'
      '${isGathering ? ', gathering' : ''})';
}

/// Gathers the links to one title, for a list a person looks at or for the
/// player's next episode: every Stremio add-on and every Nuvio scraper asked at
/// once, and what became of each.
///
/// **A link's number** ([SourceLink.id]) is the one it got when it came, never
/// given twice (4A-R5). A finder that is asked again gives a new answer, which
/// replaces its last one as it comes, not before; a failed or an empty one
/// replaces nothing. The new answer's links that are the same as the last
/// one's keep their numbers: those at one address, and then those whose address
/// alone changed, as a signed one's does, where one link of its text, size and
/// height is left on either side. So what a person has focused, or opened,
/// stays.
///
/// **What it tells.** [_onChange] is told that something changed, once, and
/// not again until [snapshot] is read: a list that looks once a frame hears of
/// ten answers once (4A-R3). Nothing is told while it is made.
///
/// **Each answer** is taken as it comes, so the work of a big list is never
/// done in one go: its streams become links once, and no text is read, since a
/// stream's was read in its worker.
///
/// **A system that is still starting**, as just after the app did, doesn't
/// know who is on ([SourcesCalls.untilReady]), which is not to have nobody on.
/// It counts as being asked, and is asked as soon as it knows; at the latest
/// after [startLimit], as things stand then: the rows it is told from can fail
/// to be read, and then nobody tells it.
///
/// It ends with the scope it is given: every call ends, and nothing is told
/// after.
final class LinkGatherer {
  /// Asks Stremio's add-ons for [stremio] and Nuvio's scrapers for [nuvio] at
  /// once, through [calls], under [scope]. A null request is a title that has
  /// no id for that system ([LinkGap.noId]), or what [nuvioGap] says.
  ///
  /// Every ask, a [retry]'s too, runs at [priority]. With [again] the first
  /// list is asked past every kept answer, as [refresh] asks for the next.
  LinkGatherer({
    required SourcesCalls calls,
    required StremioStreamRequest? stremio,
    required NuvioStreamRequest? nuvio,
    LinkGap nuvioGap = LinkGap.noId,
    required CallScope scope,
    required void Function() onChange,
    CallPriority priority = CallPriority.sources,
    bool again = false,
  }) : _calls = calls,
       _stremio = stremio,
       _nuvio = nuvio,
       _nuvioGap = nuvioGap,
       _scope = scope,
       _priority = priority,
       _onChange = onChange {
    _startList(again: again);
    _told = false;
  }

  /// The most a system that is still starting is waited for.
  static const Duration startLimit = Duration(seconds: 10);

  final SourcesCalls _calls;
  final StremioStreamRequest? _stremio;

  /// What Nuvio's scrapers are asked for: [repoint] gives them another.
  NuvioStreamRequest? _nuvio;

  /// Why there is no [_nuvio], where there is none.
  final LinkGap _nuvioGap;
  final CallScope _scope;
  final CallPriority _priority;
  final void Function() _onChange;

  /// The list's own scope, a child of [_scope]: [refresh] ends it.
  late CallScope _list;

  /// The list's systems, in their order.
  var _systems = const <_System>[];

  /// The last number given to a link.
  var _lastNumber = 0;

  /// Whether [_onChange] was told since [snapshot] was last read.
  bool _told = true;
  GatheredLinks? _snapshot;

  /// The list as it stands.
  GatheredLinks get snapshot {
    _told = false;
    return _snapshot ??= _make();
  }

  /// Asks [finders] again, past their kept answers; with none given, every one
  /// that failed, and a system that stopped before it named anyone, or had
  /// nobody on. One that is still out goes on.
  void retry([Set<ExtensionId>? finders]) {
    if (_scope.isCancelled) return;
    for (final system in _systems) {
      if (finders == null &&
          (system.gap == LinkGap.stopped || system.gap == LinkGap.noneOn)) {
        _ask(system, again: true);
        continue;
      }
      final again = {
        for (final finder in system.finders.values)
          if (finders == null
              ? finder.state == LinkFinderState.failed
              : finders.contains(finder.id) &&
                    finder.state != LinkFinderState.waiting)
            finder.id,
      };
      if (again.isNotEmpty) _ask(system, only: again, again: true);
    }
  }

  /// Whether Nuvio's scrapers have something to be asked for: [repoint] can give
  /// it to them later.
  bool get canAskNuvio => _nuvio != null;

  /// Asks Nuvio's scrapers for [nuvio] from now on, another title than the
  /// list's own or that one again: a person says which one it is (plan 4D,
  /// 4D-R14). Their links and what they said go at once, and what was still
  /// asked of them ends. Stremio's part goes on as it is, its links and their
  /// numbers too. A [refresh] and a [retry] ask for the same.
  void repoint(NuvioStreamRequest? nuvio) {
    if (_scope.isCancelled) return;
    _nuvio = nuvio;
    final at = _systems.indexWhere(
      (system) => system.id == ExtensionSystem.nuvio,
    );
    _systems[at].scope.cancel();
    _systems[at] = _System(ExtensionSystem.nuvio, CallScope(parent: _list));
    _ask(_systems[at], again: false);
  }

  /// Asks whoever was switched on since the others were asked: under a page of
  /// Settings, or by an install that ends while the list is open. Nobody else is
  /// asked with them: a scraper that is still out would run a second time, and
  /// the check of a site that kept one from answering would open by itself. What
  /// is there stays, and where nobody is new nothing happens.
  ///
  /// A system that has nobody in the list is asked as at first, and one whose
  /// first ask has named nobody yet has them in that.
  void askNewcomers() {
    if (_scope.isCancelled) return;
    for (final system in _systems) {
      if (system.unnamed != null) continue;
      final newcomers = {
        for (final id in _calls.idsOn(system.id))
          if (!system.finders.containsKey(id) && system.known.add(id)) id,
      };
      if (newcomers.isEmpty) continue;
      final isFirst = system.finders.isEmpty;
      _ask(system, only: isFirst ? null : newcomers, again: false);
    }
  }

  /// Starts a new, empty list: everyone asked anew, past every kept answer.
  void refresh() {
    if (_scope.isCancelled) return;
    _list.cancel();
    _startList(again: true);
  }

  void _startList({required bool again}) {
    _list = CallScope(parent: _scope);
    _systems = [
      _System(ExtensionSystem.stremio, CallScope(parent: _list)),
      _System(ExtensionSystem.nuvio, CallScope(parent: _list)),
    ];
    for (final system in _systems) {
      _ask(system, again: again);
    }
  }

  /// Asks [only] some of [system], or everyone, once it knows who that is.
  void _ask(_System system, {Set<ExtensionId>? only, required bool again}) {
    final ask = _Ask(system.scope, only);
    if (only != null) {
      for (final id in only) {
        system.finders[id]?.askAgain(ask);
      }
      return _send(system, ask, again: again);
    }
    system
      ..gap = null
      ..unnamed = ask;
    if (_calls.untilReady(system.id) == null) {
      return _send(system, ask, again: again);
    }
    unawaited(
      _untilReady(system.id, ask.scope).then((_) {
        if (!ask.scope.isCancelled) _send(system, ask, again: again);
      }),
    );
    _changed();
  }

  /// Until [system] knows who is on, [startLimit] is over, or [scope] ends.
  Future<void> _untilReady(ExtensionSystem system, CallScope scope) async {
    final over = Completer<void>();
    void end() {
      if (!over.isCompleted) over.complete();
    }

    final limit = Timer(startLimit, end);
    unawaited(scope.whenCancelled.then((_) => end()));
    // A runtime that is built again ends the wait for the one before it, which
    // happens once or twice at a start. The bound is for one that says each
    // time that it is done, and never is.
    for (var looks = 0; looks < 10 && !over.isCompleted; looks++) {
      final ready = _calls.untilReady(system);
      if (ready == null) break;
      await Future.any([ready, over.future]);
    }
    limit.cancel();
  }

  /// Sends [ask] to [system], and hears whom it asks to the end.
  void _send(_System system, _Ask ask, {required bool again}) {
    if (ask.only == null) {
      system.known.addAll(_calls.idsOn(system.id));
      system.gap = _gapOf(system.id);
      if (system.gap != null) {
        system.unnamed = null;
        return _changed();
      }
    }
    try {
      final subscription = _newsOf(system.id, ask, again: again).listen(
        (news) => _hear(system, ask, news),
        onError: (Object error) => _end(system, ask, extensionProblemOf(error)),
        onDone: () => _end(system, ask, ExtensionProblem.cutShort),
      );
      unawaited(ask.scope.whenCancelled.then((_) => subscription.cancel()));
    } on Object catch (error) {
      _end(system, ask, extensionProblemOf(error));
    }
    _changed();
  }

  /// Why [system] can't be asked for this title, or null when it can.
  LinkGap? _gapOf(ExtensionSystem system) {
    final isNuvio = system == ExtensionSystem.nuvio;
    if (isNuvio && !_calls.nuvioActive) return LinkGap.noneOn;
    if (isNuvio) return _nuvio == null ? _nuvioGap : null;
    return _stremio == null ? LinkGap.noId : null;
  }

  Stream<_News> _newsOf(
    ExtensionSystem system,
    _Ask ask, {
    required bool again,
  }) {
    if (system == ExtensionSystem.nuvio) {
      final request = _nuvio!;
      return _calls
          .nuvioStreams(
            request,
            scope: ask.scope,
            only: ask.only,
            priority: _priority,
            fresh: again,
          )
          .map((progress) => _News.nuvio(progress, request));
    }
    return _calls
        .stremioStreams(
          _stremio!,
          scope: ask.scope,
          only: ask.only,
          priority: _priority,
          forceRefresh: again,
        )
        .map(_News.stremio);
  }

  /// Takes up [news] of [ask]: whoever has just answered, with its links.
  void _hear(_System system, _Ask ask, _News news) {
    if (ask.scope.isCancelled) return;
    ask.isHeard = true;
    if (system.unnamed == ask) system.unnamed = null;
    if (news.ids.isNotEmpty) system.ids = news.ids;
    if (news.gap != null && ask.only == null) {
      // Whoever it had named was not asked: no id was found to ask them by.
      system.gap = news.gap;
      system.finders.clear();
      return _changed();
    }
    for (final heard in news.finders) {
      final finder = system.finders[heard.id] ??= _Finder(heard, ask);
      if (!finder.isOutWith(ask) || heard.state == LinkFinderState.waiting) {
        continue;
      }
      finder
        ..state = heard.state
        ..problem = heard.problem;
      final links = news.linksOf(heard.id, () => ++_lastNumber);
      if (links.isNotEmpty) {
        finder.links = _keepNumbers(links, of: finder.links);
      }
    }
    _changed();
  }

  /// [ask] is over: who has not answered it by now never will, for [problem],
  /// and when it named nobody, its whole system stopped. Newcomers that it said
  /// nothing of are new still.
  void _end(_System system, _Ask ask, ExtensionProblem problem) {
    if (ask.scope.isCancelled) return;
    if (ask.only case final only? when !ask.isHeard) {
      system.known.removeAll(only);
    }
    if (system.unnamed == ask) {
      system
        ..unnamed = null
        ..gap = LinkGap.stopped;
      _changed();
    }
    for (final finder in system.finders.values) {
      if (!finder.isOutWith(ask)) continue;
      finder
        ..state = LinkFinderState.failed
        ..problem = problem;
      _changed();
    }
  }

  void _changed() {
    _snapshot = null;
    if (_told) return;
    _told = true;
    _onChange();
  }

  GatheredLinks _make() {
    final links = <SourceLink>[];
    final finders = <LinkFinder>[];
    for (final system in _systems) {
      final (:shown, :counts) = system.list();
      links.addAll(shown);
      for (final finder in system.finders.values) {
        finders.add(
          LinkFinder(
            id: finder.id,
            name: finder.name,
            state: finder.state,
            linkCount: counts[finder.id] ?? 0,
            problem: finder.problem,
          ),
        );
      }
    }
    return GatheredLinks(
      links: List.unmodifiable(links),
      finders: List.unmodifiable(finders),
      ids: List.unmodifiable({
        for (final system in _systems)
          for (final id in system.ids) redactAddresses(id),
      }),
      gaps: Map.unmodifiable({
        for (final system in _systems) system.id: ?system.gap,
      }),
      isGathering:
          _systems.any((system) => system.unnamed != null) ||
          finders.any((finder) => finder.state == LinkFinderState.waiting),
    );
  }
}

/// One system's part of a list.
final class _System {
  _System(this.id, this.scope);

  final ExtensionSystem id;

  /// What it is asked under: the list's, or less where only this one is asked
  /// anew ([LinkGatherer.repoint]).
  final CallScope scope;

  /// Its finders, in the order they were first named.
  final finders = <ExtensionId, _Finder>{};

  /// Who was on when it was asked: also those that have nothing for such a
  /// title, whom no ask names.
  final known = <ExtensionId>{};

  /// The ids it asks by, as they are.
  var ids = const <String>[];

  /// Why it asked nobody.
  LinkGap? gap;

  /// The ask of everyone that has not named them yet.
  _Ask? unnamed;

  /// Its links, finder by finder, and how many are each one's.
  ///
  /// A link two finders gave, as two installs of one add-on do, is there once.
  /// A fan-out sees to that among the finders it asks. One asked again, or since
  /// the others, is asked without them, so here the link with the lowest number
  /// stays, the one a person may have in hand.
  ({List<SourceLink> shown, Map<ExtensionId, int> counts}) list() {
    var shown = [for (final finder in finders.values) ...finder.links];
    if (finders.values.any((finder) => finder.ask.only != null)) {
      final first = <Object, SourceLink>{};
      for (final link in shown) {
        final same = _samenessOf(link);
        final other = first[same];
        if (other == null || link.id < other.id) first[same] = link;
      }
      shown = shown.where(first.values.toSet().contains).toList();
    }
    final counts = <ExtensionId, int>{};
    for (final link in shown) {
      counts.update(link.finder, (count) => count + 1, ifAbsent: () => 1);
    }
    return (shown: shown, counts: counts);
  }
}

/// One finder, as the gatherer keeps it.
final class _Finder {
  _Finder(LinkFinder heard, this.ask) : id = heard.id, name = heard.name;

  final ExtensionId id;
  final String name;

  /// The last ask it is part of: what an earlier one says of it is over.
  _Ask ask;
  LinkFinderState state = LinkFinderState.waiting;
  ExtensionProblem? problem;

  /// Its last answer that had links.
  List<SourceLink> links = const [];

  /// Whether its answer to [asked] is still to come: no later ask has it.
  bool isOutWith(_Ask asked) =>
      ask == asked && state == LinkFinderState.waiting;

  void askAgain(_Ask again) {
    ask = again;
    state = LinkFinderState.waiting;
    problem = null;
  }
}

/// One ask of a system, under its [scope]: of everyone, or of [only] some.
final class _Ask {
  _Ask(this.scope, this.only);

  final CallScope scope;
  final Set<ExtensionId>? only;

  /// Whether it has said anything yet.
  bool isHeard = false;
}

/// What one event of a fan-out says, whichever system it is from.
final class _News {
  /// What Stremio's fan-out says.
  _News.stremio(StremioStreamsProgress progress)
    : finders = [for (final status in progress.statuses) _addonOf(status)],
      ids = progress.ids,
      gap = switch (progress.gap) {
        StremioStreamsGap.noStreamAddons => LinkGap.noneOn,
        StremioStreamsGap.noIdCandidates => LinkGap.noId,
        // Everyone was asked: their lines say it.
        StremioStreamsGap.noLinks || null => null,
      },
      _stremio = progress.streams,
      _nuvio = const [];

  /// What Nuvio's fan-out for [request] says. One that names nobody has no
  /// scraper for such titles.
  _News.nuvio(NuvioStreamsProgress progress, NuvioStreamRequest request)
    : finders = [for (final status in progress.statuses) _scraperOf(status)],
      ids = [if (progress.statuses.isNotEmpty) _nuvioIdOf(request)],
      gap = progress.statuses.isEmpty ? LinkGap.notHandled : null,
      _stremio = const [],
      _nuvio = progress.streams;

  /// Everyone asked, with no count: the list counts what it shows.
  final List<LinkFinder> finders;
  final List<String> ids;
  final LinkGap? gap;
  final List<StremioStream> _stremio;
  final List<NuvioStream> _nuvio;

  /// The links of [finder], in its own order, each with its [number].
  List<SourceLink> linksOf(ExtensionId finder, int Function() number) => [
    for (final stream in _stremio)
      if (stream.addon == finder) SourceLink.stremio(number(), stream),
    for (final stream in _nuvio)
      if (stream.scraper == finder) SourceLink.nuvio(number(), stream),
  ];

  static LinkFinder _addonOf(StremioAddonStatus status) => LinkFinder(
    id: status.addon,
    name: status.addonName,
    state: switch (status.outcome) {
      StremioQueryOutcome.pending => LinkFinderState.waiting,
      StremioQueryOutcome.failed => LinkFinderState.failed,
      StremioQueryOutcome.links ||
      StremioQueryOutcome.empty ||
      StremioQueryOutcome.unsupported => LinkFinderState.answered,
    },
    problem: switch (status.outcome) {
      StremioQueryOutcome.unsupported => ExtensionProblem.notHandled,
      StremioQueryOutcome.failed => _problemOf(status.failure),
      _ => null,
    },
  );

  static LinkFinder _scraperOf(NuvioScraperStatus status) => LinkFinder(
    id: status.scraper,
    name: status.name,
    state: switch (status.outcome) {
      NuvioRunOutcome.pending ||
      NuvioRunOutcome.running => LinkFinderState.waiting,
      NuvioRunOutcome.failed => LinkFinderState.failed,
      NuvioRunOutcome.links ||
      NuvioRunOutcome.empty => LinkFinderState.answered,
    },
    problem: status.outcome == NuvioRunOutcome.failed
        ? _problemOf(status.failure)
        : null,
  );

  static ExtensionProblem _problemOf(ExtensionFailure? failure) =>
      failure == null ? ExtensionProblem.other : extensionProblemOf(failure);
}

/// What makes the links of two finders one, as each system's fan-out has it.
Object _samenessOf(SourceLink link) => switch (link.stremio) {
  final stream? => stream.dedupeKey,
  null => (ExtensionIds.nuvioParts(link.finder).scraperId, link.nuvio!.url),
};

/// The id [request]'s title is asked for by, as Stremio writes one:
/// `tmdb:<id>:<season>:<episode>`.
String _nuvioIdOf(NuvioStreamRequest request) {
  final id = request.normalizedId;
  return [
    if (!id.startsWith('tt')) 'tmdb',
    id,
    ?request.season,
    ?request.episode,
  ].join(':');
}

/// [links], a finder's new answer, where those that are links [of] its last one
/// have the numbers they had there ([LinkGatherer]).
List<SourceLink> _keepNumbers(
  List<SourceLink> links, {
  required List<SourceLink> of,
}) {
  if (of.isEmpty) return links;
  final numbers = <SourceLink, int>{};

  // Pairs what is left of both by [key], in their order; or, [alone], only a
  // link that no other one of its answer has the key of.
  void pair(Object Function(SourceLink link) key, {bool alone = false}) {
    final taken = numbers.values.toSet();
    final before = groupBy(of.where((old) => !taken.contains(old.id)), key);
    final now = groupBy(links.where((link) => numbers[link] == null), key);
    for (final MapEntry(key: name, value: same) in now.entries) {
      final had = before[name] ?? const [];
      if (alone && (had.length != 1 || same.length != 1)) continue;
      for (final (i, old) in had.take(same.length).indexed) {
        numbers[same[i]] = old.id;
      }
    }
  }

  // Two links of an answer can share an address: the text tells them apart.
  pair((link) => (link.address, link.title, link.detail));
  pair((link) => link.address);
  pair(
    (link) => (link.title, link.detail, link.facts.bytes, link.facts.height),
    alone: true,
  );
  return [
    for (final link in links)
      if (numbers[link] case final number?) link.numbered(number) else link,
  ];
}
