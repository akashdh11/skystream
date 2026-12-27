/// The streams fan-out and an add-on's own links (plan 2G-6), which
/// `StremioRuntime.streams`, `ownLinks`, `describingAddon` and
/// `ownStreamAddon` delegate to: v2's `AddonStreamService.resolve` and
/// `addon_own_links.dart`, without debrid, which stays with the player
/// (Ruling 2G-10).
///
/// - **A fan-out** asks every enabled add-on that serves `stream`, each in one
///   walk: one call on the scheduler's `http` lane, so a low device's four
///   slots bound it (Ruling 2G-7). One walk gate per runtime lets at most
///   `max(1, limit - 1)` walks, of every fan-out and every add-on's own
///   links together, hold slots at once, so a slot stays for on-screen work
///   (the final review's I4).
/// - **A walk** asks its add-on by each of the title's ids in turn, until one
///   has links, within a budget of 55 s. Its requests run inside it, with no
///   slot of their own (`StremioFetcher.inside`).
/// - **Links** are deduplicated across add-ons, and every snapshot is ranked
///   (`rankStremioStreams`).
/// - **A cancel**, of the caller's scope or of the subscription, reaches every
///   walk and request.
///
/// A manifest address can hold the person's key. An add-on is named by its
/// `ExtensionId`, whose label is its host. The fetcher logs a failed request
/// by label; a walk whose stored address won't parse sends nothing for it to
/// log, and logs that here, once, by label (Ruling 2G-28).
library;

import 'dart:async';

import 'package:clock/clock.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId;

import '../logging/extension_log.dart';
import '../model/extension_failure.dart';
import '../scheduler/call.dart';
import '../scheduler/call_scope.dart';
import '../scheduler/extension_scheduler.dart';
import '../scheduler/lane_gate.dart';
import '../scheduler/lanes.dart';
import 'stremio_address.dart';
import 'stremio_addon.dart';
import 'stremio_cache.dart';
import 'stremio_fetch.dart';
import 'stremio_ids.dart';
import 'stremio_ranking.dart';
import 'stremio_stream.dart';

/// How one add-on's part of a streams fan-out went.
enum StremioQueryOutcome {
  /// Not over yet.
  pending,

  /// It gave links that no add-on had given before it.
  links,

  /// It gave none: it had none for the title, or only links already given.
  empty,

  /// It was asked nothing: it has no links for titles of this type, or takes
  /// none of the title's ids.
  unsupported,

  /// It gave none, and failed on the way: [StremioAddonStatus.failure] says
  /// why.
  failed,
}

/// One add-on's part of a streams fan-out.
final class StremioAddonStatus {
  const StremioAddonStatus({
    required this.addon,
    required this.addonName,
    required this.outcome,
    this.linkCount = 0,
    this.failure,
  });

  /// The add-on asked: statuses are told apart by it, so two installs with
  /// one name stay apart (Ruling 2G-14).
  final ExtensionId addon;

  /// The add-on's name, to show.
  final String addonName;

  final StremioQueryOutcome outcome;

  /// How many of its links no add-on had given before it.
  final int linkCount;

  /// Why it failed, for [StremioQueryOutcome.failed]; null otherwise.
  final ExtensionFailure? failure;
}

/// Why a streams fan-out gave no links.
enum StremioStreamsGap {
  /// No enabled add-on serves streams.
  noStreamAddons,

  /// The title has no id add-ons can be asked by.
  noIdCandidates,

  /// Every add-on was asked, and none gave a link.
  noLinks,
}

/// Where a streams fan-out stands: the links so far, and each add-on's part.
final class StremioStreamsProgress {
  const StremioStreamsProgress({
    this.streams = const [],
    this.statuses = const [],
    this.ids = const [],
    this.completedCount = 0,
    this.totalCount = 0,
    this.isLoading = false,
    this.gap,
  });

  /// Every link so far, best first.
  final List<StremioStream> streams;

  /// Each add-on asked, in the add-ons' order.
  final List<StremioAddonStatus> statuses;

  /// The ids the title is asked for by, in order: the request's own, and the
  /// IMDb id once its lookup has found one. An id can be an add-on's own and
  /// hold an address, so it is redacted before it is shown.
  final List<String> ids;

  /// How many add-ons are over.
  final int completedCount;

  /// How many add-ons are asked.
  final int totalCount;

  /// Whether more is to come.
  final bool isLoading;

  /// Why there are no links, when there are none and none will come.
  final StremioStreamsGap? gap;

  /// The share of the add-ons that are over, from 0 to 1.
  double get progress =>
      totalCount == 0 ? 0 : (completedCount / totalCount).clamp(0.0, 1.0);
}

/// The streams fan-out and an add-on's own links, over the runtime's
/// scheduler, fetcher, enabled add-ons, IMDb lookup and log.
final class StremioStreamResolver {
  /// A resolver whose walks run on [scheduler] and fetch through [fetcher],
  /// the runtime's own. [enabledAddons] gives the add-ons registered and
  /// active, in order, read when a fan-out starts; [resolveImdbId] is the
  /// runtime's IMDb lookup, and [isClosed] whether the runtime is closed. A
  /// walk reads its budget's time from [clock], the real one unless given,
  /// and warns [log], by label, of an address that won't parse.
  StremioStreamResolver({
    required this._scheduler,
    required this._fetcher,
    required this._enabledAddons,
    required this._resolveImdbId,
    required this._isClosed,
    this._log,
    Clock? clock,
  }) : _clock = clock ?? const Clock();

  final ExtensionScheduler _scheduler;
  final StremioFetcher _fetcher;
  final List<StremioAddon> Function() _enabledAddons;
  final Future<String?> Function(
    String title,
    String type, {
    int? year,
    required CallScope scope,
    CallPriority priority,
  })
  _resolveImdbId;
  final bool Function() _isClosed;
  final ExtensionLog? _log;
  final Clock _clock;

  /// An add-on's budget in a fan-out: its walk's timeout, counted from the
  /// walk's start (Ruling 2G-7).
  static const _walkBudget = Duration(seconds: 55);

  /// The most a walk's request may take, when the budget has that much left.
  static const _requestTimeout = Duration(seconds: 45);

  /// The runtime's one walk gate, which every fan-out's walks and every
  /// own-links walk go through, over the scheduler's `http` limit as it is
  /// at each start (the final review's I4).
  late final LaneGate _gate = LaneGate(_scheduler, ExtensionLane.http);

  /// The links to [request]'s title from every enabled add-on that serves
  /// streams, in their order, narrowed to [only] when it is given (the
  /// add-ons to ask again once a check one met is cleared, say).
  ///
  /// It starts when it is listened to, and gives, in order:
  /// 1. when no add-on serves streams, one event,
  ///    [StremioStreamsGap.noStreamAddons];
  /// 2. when the title has no id to ask by, and no IMDb lookup will run to
  ///    find one, one event, [StremioStreamsGap.noIdCandidates];
  /// 3. otherwise a first snapshot, every add-on
  ///    [StremioQueryOutcome.pending]; one as each add-on's walk ends; and a
  ///    last one, not loading, with [StremioStreamsGap.noLinks] when no
  ///    add-on gave a link.
  ///
  /// Then the stream closes.
  ///
  /// **The IMDb lookup** runs after the first snapshot when [request] has no
  /// IMDb id, an opaque id and a title: the runtime's own, in its 12 s, at
  /// [priority]. An id it finds is every walk's (scraper tokens often answer
  /// nothing); a failure is passed over. When the title still has no id to
  /// ask by, a last event follows, [StremioStreamsGap.noIdCandidates].
  ///
  /// **Each add-on is one walk**: one call on the `http` lane, at [priority],
  /// in 55 s (see [_walk]), once the runtime's walk gate lets it through: at
  /// most `max(1, limit - 1)` walks hold the lane's slots at once, and a walk
  /// waiting at the gate holds none. A person waits on its requests unless
  /// [priority] is background, and with [forceRefresh] they skip the kept
  /// answers.
  ///
  /// **Links** are deduplicated by [StremioStream.dedupeKey], the first to
  /// come kept, so two installs of one add-on fold their equal links. An
  /// add-on's status counts only its links that are new: one that gave only
  /// links already given is [StremioQueryOutcome.empty]. Every snapshot ranks
  /// the links by [rankStremioStreams], with the title and the year, and
  /// names the ids the title is asked for by ([StremioStreamsProgress.ids]).
  ///
  /// **Cancels.** Cancelling the subscription, or [scope], cancels every walk
  /// and request, and takes the walks waiting at the gate out of it at once.
  /// A cancel of [scope] also closes the stream: no snapshot is
  /// made after it, though one made before it and not yet delivered may still
  /// arrive. A cancel from elsewhere, during the IMDb lookup or a walk, as
  /// when the runtime closes, ends it so too, and no walk starts after it.
  /// Once the runtime is closed, the stream closes with no event.
  Stream<StremioStreamsProgress> streams(
    StremioStreamRequest request, {
    required CallScope scope,
    CallPriority priority = CallPriority.sources,
    Set<ExtensionId>? only,
    bool forceRefresh = false,
  }) => _FanOut(
    this,
    request,
    scope: scope,
    priority: priority,
    only: only,
    forceRefresh: forceRefresh,
  ).stream;

  /// [addon]'s own playable links for [request], best first: direct links
  /// and torrents, not what only opens elsewhere (v2's `ownPlayableLinks`,
  /// without debrid).
  ///
  /// - It is asked by the ids it published: [request]'s type, content id,
  ///   video id, season and episode, with no IMDb or TMDB id, title or year,
  ///   so nothing is looked up by name, which could land on another show.
  /// - Playable links end it, as does a walk that failed, giving no link.
  /// - Otherwise, when [request] has an IMDb or a TMDB id, it is asked once
  ///   more, by them, still with no title.
  /// - Each ask is one walk ([streams]'), at [priority], through the same
  ///   walk gate, its links deduplicated as a fan-out's are, skipping the
  ///   kept answers with [forceRefresh]. The links are ranked with [request]'s
  ///   title and year.
  ///
  /// A failure gives none, and [onFailed] says that this is why; a cancel ends
  /// it as [ExtensionCancelled], as does the runtime's close. An add-on not active, or serving no streams, gives
  /// none, and is asked nothing.
  Future<List<StremioStream>> ownLinks(
    StremioAddon addon,
    StremioStreamRequest request, {
    required CallScope scope,
    CallPriority priority = CallPriority.sources,
    bool forceRefresh = false,
    void Function()? onFailed,
  }) async {
    if (_isClosed()) throw ExtensionCancelled(addon.id);
    final manifest = addon.manifest;
    if (!addon.enabled || manifest == null || !manifest.hasResource('stream')) {
      return const [];
    }
    List<StremioStream> ranked(List<StremioStream> links) =>
        rankStremioStreams(links, title: request.title, year: request.year);

    try {
      final published = await _askAlone(
        addon,
        StremioStreamRequest(
          type: request.type,
          contentId: request.contentId,
          videoId: request.videoId,
          season: request.season,
          episode: request.episode,
        ),
        scope: scope,
        priority: priority,
        forceRefresh: forceRefresh,
      );
      if (published.links.isNotEmpty || published.failed) {
        if (published.links.isEmpty) onFailed?.call();
        return ranked(published.links);
      }
      final imdbId = request.imdbId?.trim();
      final hasImdb = imdbId != null && imdbId.isNotEmpty;
      if (!hasImdb && request.tmdbId == null) return const [];
      final universal = await _askAlone(
        addon,
        StremioStreamRequest(
          type: request.type,
          contentId: request.contentId,
          videoId: request.videoId,
          season: request.season,
          episode: request.episode,
          imdbId: hasImdb ? imdbId : null,
          tmdbId: request.tmdbId,
        ),
        scope: scope,
        priority: priority,
        forceRefresh: forceRefresh,
      );
      if (universal.links.isEmpty && universal.failed) onFailed?.call();
      return ranked(universal.links);
    } on ExtensionCancelled {
      rethrow;
    } on ExtensionFailure {
      onFailed?.call();
      return const [];
    }
  }

  /// The enabled install that described a title, by its add-on's id
  /// [addonId] (v2's `describingAddon`): of two installs of one add-on (one
  /// manifest id, two configurations), the one at [addonUrl], normalised,
  /// whose catalog listed the title, when it is one of them; else the first.
  /// Null when no enabled install is that add-on.
  ///
  /// An add-on's id is its manifest's, or its address when the manifest has
  /// none, as v2's was: so an empty [addonId] is no add-on.
  StremioAddon? describingAddon({required String addonId, String? addonUrl}) {
    final listedBy = addonUrl == null
        ? null
        : StremioAddress.normalize(addonUrl);
    StremioAddon? describer;
    for (final addon in _enabledAddons()) {
      if (_idOf(addon) != addonId) continue;
      if (addon.manifestUrl == listedBy) return addon;
      describer ??= addon;
    }
    return describer;
  }

  /// [describing], when it serves the streams of the title [id] of [type]
  /// (the meta's stream type), as v2's `ownStreamAddon`: it declares
  /// `stream`, takes [id], and has a type to ask [type] by. Null otherwise.
  StremioAddon? ownStreamAddon(
    StremioAddon? describing, {
    required String type,
    required String id,
  }) {
    final manifest = describing?.manifest;
    if (manifest == null || !manifest.hasResource('stream')) return null;
    if (!manifest.supportsId('stream', id)) return null;
    if (manifest.requestTypesFor('stream', type).isEmpty) return null;
    return describing;
  }

  /// [addon] asked alone for [request], in one walk: its playable links,
  /// deduplicated as a fan-out's are, and whether the walk failed, giving no
  /// link at all. A title with no id asks nothing.
  Future<({List<StremioStream> links, bool failed})> _askAlone(
    StremioAddon addon,
    StremioStreamRequest request, {
    required CallScope scope,
    required CallPriority priority,
    required bool forceRefresh,
  }) async {
    final ids = request.idCandidates;
    if (ids.isEmpty) return (links: const <StremioStream>[], failed: false);
    final walked = await _gatedWalk(
      addon,
      request,
      ids,
      scope: scope,
      priority: priority,
      forceRefresh: forceRefresh,
    );
    final seen = <String>{};
    return (
      links: [
        for (final stream in walked.streams)
          if (seen.add(stream.dedupeKey) && stream.isPlayable) stream,
      ],
      failed: walked.streams.isEmpty && walked.failure != null,
    );
  }

  /// [addon]'s walk for [request] by [ids] ([_walk]), as one call on the
  /// `http` lane at [priority], under [scope], with forced refreshes when
  /// [forceRefresh], once the walk gate lets it through (the final review's
  /// I4).
  ///
  /// It waits at the gate holding no slot, and a cancel of [scope] takes it
  /// out at once, failing [ExtensionCancelled]. Its place is given back when
  /// its run returns, which is when the scheduler gives its slot back, or
  /// when its call ends without its run having started (cancelled in the
  /// queue, or refused).
  Future<_Walked> _gatedWalk(
    StremioAddon addon,
    StremioStreamRequest request,
    List<String> ids, {
    required CallScope scope,
    required CallPriority priority,
    required bool forceRefresh,
  }) {
    Future<_Walked> submit() {
      var started = false;
      var left = false;
      void leave() {
        if (left) return;
        left = true;
        _gate.leave();
      }

      final walked = _scheduler.run(
        ExtensionCall<_Walked>(
          extension: addon.id,
          lane: ExtensionLane.http,
          priority: priority,
          timeout: _walkBudget,
          scope: scope,
          run: (context) {
            started = true;
            return _walk(
              addon,
              request,
              ids,
              context,
              priority: priority,
              forceRefresh: forceRefresh,
              onEnd: leave,
            );
          },
        ),
      );
      unawaited(
        walked.then<void>((_) {}, onError: (Object _) {}).whenComplete(() {
          if (!started) leave();
        }),
      );
      return walked;
    }

    final wait = _gate.enter(addon.id, priority, scope);
    return wait == null ? submit() : wait.then((_) => submit());
  }

  /// One add-on's walk, inside its call, whose [context] it is given: the
  /// add-on asked for [request] by each of [ids] in turn (v2's `runOne` and
  /// `typesForId`).
  ///
  /// - An id the add-on does not take is skipped, and an add-on with no type
  ///   to ask [request]'s type by asks nothing. One that asked nothing by any
  ///   id is told apart from one that found nothing.
  /// - The first type is asked alone, so a healthy add-on costs one request.
  ///   A failure there ends the id: no other type is asked of a host that
  ///   failed.
  /// - When it answers none, the other types race, all at once: the first to
  ///   answer some wins, and the others are cancelled. When they all answer
  ///   none and one failed, the last failure ends the id.
  /// - The first id with links ends the walk.
  ///
  /// **The budget** is 55 s from the walk's start, its call's timeout, which
  /// cancels every request still waiting when it ends. Each request is given
  /// 45 s, or what is left; once nothing is left the walk stops, timed out.
  ///
  /// The walk waits on each first type's request to its end, so the only
  /// requests it ever stops waiting on are a race's losers. They wait under
  /// the race's own scope, cancelled once the race is decided, before the
  /// walk goes on or returns (Ruling 2G-24): a request left waiting would run
  /// on outside any slot, since a call that returns only detaches its scope.
  ///
  /// An address that won't parse fails each request it was to build, typed,
  /// sending nothing (Ruling 2G-19). It is logged once per walk, by label,
  /// since no request reaches the fetcher to log it (Ruling 2G-28).
  ///
  /// It gives the links of the first id that had any, and the last failure
  /// it met on the way. A cancel ends it as [ExtensionCancelled], and so does
  /// a start after the runtime's close, even for an add-on that would ask
  /// nothing (Ruling 2G-31). [onEnd] is called as it ends, however it ends:
  /// the walk gate's place is given back then.
  Future<_Walked> _walk(
    StremioAddon addon,
    StremioStreamRequest request,
    List<String> ids,
    CallContext context, {
    required CallPriority priority,
    required bool forceRefresh,
    void Function()? onEnd,
  }) async {
    try {
      return await _walkIds(
        addon,
        request,
        ids,
        context,
        priority: priority,
        forceRefresh: forceRefresh,
      );
    } finally {
      onEnd?.call();
    }
  }

  /// [_walk]'s body.
  Future<_Walked> _walkIds(
    StremioAddon addon,
    StremioStreamRequest request,
    List<String> ids,
    CallContext context, {
    required CallPriority priority,
    required bool forceRefresh,
  }) async {
    // A walk queued behind other work when the runtime closed starts after
    // the close: it ends cancelled, as every call after the close does, even
    // when its add-on would ask nothing (Ruling 2G-31).
    if (_isClosed()) throw ExtensionCancelled(addon.id);
    final manifest = addon.manifest!;
    final types = manifest.requestTypesFor('stream', request.type);
    if (types.isEmpty) return const _Walked.unasked();
    final parse = stremioStreamsParser(
      addon.id,
      addon.name,
      manifestId: manifest.id,
    );
    final watch = _clock.stopwatch()..start();

    // What the next request may take: 45 s, or what is left of the budget;
    // null once nothing is left.
    Duration? nextTimeout() {
      final left = _walkBudget - watch.elapsed;
      if (left <= Duration.zero) return null;
      return left < _requestTimeout ? left : _requestTimeout;
    }

    // The address for [type] and [id]. One that won't parse fails for every
    // id, so it is logged once, the first time.
    var addressLogged = false;
    Uri address(String type, String id) {
      try {
        return stremioResourceUrl(
          addon,
          resource: 'stream',
          type: type,
          id: id,
          log: addressLogged ? null : _log,
        );
      } on ExtensionFailed {
        addressLogged = true;
        rethrow;
      }
    }

    Future<List<StremioStream>> ask(
      String type,
      String id,
      Duration timeout, {
      CallScope? scope,
    }) async {
      final answer = await _fetcher.inside(
        StremioRequest(
          addon: addon.id,
          kind: StremioAnswerKind.stream,
          url: address(type, id),
          timeout: timeout,
          parse: parse,
          personWaiting: priority != CallPriority.background,
          forceRefresh: forceRefresh,
        ),
        context: context,
        scope: scope,
      );
      return switch (answer) {
        StremioFound(:final value) => value,
        StremioAbsent() => const [],
      };
    }

    // [types] raced for [id]: see the doc above.
    Future<List<StremioStream>> race(
      List<String> types,
      String id,
      Duration timeout,
    ) {
      final racing = CallScope(parent: context.scope);
      final won = Completer<List<StremioStream>>();
      var running = types.length;
      ExtensionFailure? lastFailure;
      void ended() {
        if (--running > 0 || won.isCompleted) return;
        if (lastFailure case final failure?) {
          won.completeError(failure);
        } else {
          won.complete(const []);
        }
      }

      for (final type in types) {
        unawaited(
          ask(type, id, timeout, scope: racing).then<void>(
            (streams) {
              if (streams.isNotEmpty && !won.isCompleted) won.complete(streams);
              ended();
            },
            onError: (Object error) {
              if (error is ExtensionCancelled) {
                // The walk's own cancel: a loser's comes only once the race
                // is decided.
                if (!won.isCompleted) won.completeError(error);
              } else {
                lastFailure = error is ExtensionFailure
                    ? error
                    : ExtensionFailed(addon.id, '$error', isOurs: true);
              }
              ended();
            },
          ),
        );
      }
      return won.future.whenComplete(racing.cancel);
    }

    ExtensionFailure? last;
    var asked = false;
    for (final id in ids) {
      if (!manifest.supportsId('stream', id)) continue;
      asked = true;
      try {
        final first = nextTimeout();
        if (first == null) return _Walked.spent(addon.id);
        final found = await ask(types.first, id, first);
        if (found.isNotEmpty) return _Walked(found, last);
        if (types.length == 1) continue;
        final rest = nextTimeout();
        if (rest == null) return _Walked.spent(addon.id);
        final raced = await race(types.sublist(1), id, rest);
        if (raced.isNotEmpty) return _Walked(raced, last);
      } on ExtensionCancelled {
        rethrow;
      } on ExtensionFailure catch (failure) {
        last = failure;
      }
    }
    return asked ? _Walked(const [], last) : const _Walked.unasked();
  }

  /// [addon]'s id as v2 had it: its manifest's id, or its address when the
  /// manifest has none.
  static String _idOf(StremioAddon addon) {
    final id = addon.manifest?.id ?? '';
    return id.isNotEmpty ? id : addon.manifestUrl;
  }
}

/// What one walk found: the links of the first id that had any (none when
/// no id had), the last failure it met on the way, and whether it asked its
/// add-on at all.
final class _Walked {
  const _Walked(this.streams, this.failure) : asked = true;

  /// A walk whose budget ran out before it found a link.
  _Walked.spent(ExtensionId addon)
    : streams = const [],
      failure = ExtensionTimedOut(addon, StremioStreamResolver._walkBudget),
      asked = true;

  /// A walk whose add-on has nothing of the title's type, or takes none of
  /// its ids.
  const _Walked.unasked() : streams = const [], failure = null, asked = false;

  final List<StremioStream> streams;
  final ExtensionFailure? failure;
  final bool asked;
}

/// One fan-out ([StremioStreamResolver.streams]): its stream, what it has
/// found, and the scope its walks run under.
final class _FanOut {
  _FanOut(
    this._resolver,
    this._request, {
    required this._scope,
    required this.priority,
    required this.only,
    required this.forceRefresh,
  }) {
    _out = StreamController(onListen: _start, onCancel: _cancel);
  }

  final StremioStreamResolver _resolver;
  final StremioStreamRequest _request;
  final CallScope _scope;
  final CallPriority priority;
  final Set<ExtensionId>? only;
  final bool forceRefresh;

  late final StreamController<StremioStreamsProgress> _out;

  Stream<StremioStreamsProgress> get stream => _out.stream;

  /// What every walk, and the IMDb lookup, runs under: a child of the
  /// caller's scope, made on listen, detached when the fan-out ends.
  CallScope? _asking;
  bool _ended = false;

  /// Each add-on's status, by id, in the add-ons' order.
  final _statuses = <ExtensionId, StremioAddonStatus>{};

  /// The ids the title is asked for by.
  late List<String> _ids = _request.idCandidates;

  /// Every link so far, in the order they came, and their keys.
  final _streams = <StremioStream>[];
  final _seen = <String>{};
  var _completed = 0;

  /// Whether nothing more is given: the fan-out has ended, or its scope has
  /// been cancelled, which ends it.
  bool get _over => _ended || (_asking?.isCancelled ?? false);

  void _start() {
    if (_resolver._isClosed()) {
      _end();
      return;
    }
    final asking = _asking = CallScope(parent: _scope);
    if (asking.isCancelled) {
      _end();
      return;
    }
    // A cancel ends the fan-out with no further event.
    unawaited(asking.whenCancelled.then((_) => _end()));

    // One walk, and one status, per add-on.
    final ids = <ExtensionId>{};
    final addons = [
      for (final addon in _resolver._enabledAddons())
        if (addon.manifest!.hasResource('stream') &&
            (only?.contains(addon.id) ?? true) &&
            ids.add(addon.id))
          addon,
    ];
    if (addons.isEmpty) {
      _out.add(
        const StremioStreamsProgress(gap: StremioStreamsGap.noStreamAddons),
      );
      _end();
      return;
    }
    final lookup = _looksUp(_request);
    if (!lookup && _ids.isEmpty) {
      _out.add(
        const StremioStreamsProgress(gap: StremioStreamsGap.noIdCandidates),
      );
      _end();
      return;
    }
    for (final addon in addons) {
      _statuses[addon.id] = StremioAddonStatus(
        addon: addon.id,
        addonName: addon.name,
        outcome: StremioQueryOutcome.pending,
      );
    }
    _out.add(_snapshot(loading: true));
    unawaited(_run(addons, asking, lookup: lookup));
  }

  /// The IMDb lookup when [lookup] says so, then every add-on's walk.
  Future<void> _run(
    List<StremioAddon> addons,
    CallScope asking, {
    required bool lookup,
  }) async {
    var request = _request;
    if (lookup) {
      try {
        final found = await _resolver._resolveImdbId(
          request.title!,
          request.type,
          year: request.year,
          scope: asking,
          priority: priority,
        );
        if (found != null && found.isNotEmpty) {
          request = request.copyWith(imdbId: found);
          _ids = request.idCandidates;
        }
      } on ExtensionCancelled {
        // The caller's cancel has ended the fan-out already. Any other, as
        // the runtime's close or the scheduler's, ends it here: no further
        // event, and no walk.
        if (!_over) asking.cancel();
        return;
      } on ExtensionFailure {
        // Passed over: the walks go on by the ids there are.
      }
      if (_over) return;
      // The runtime closed as the lookup answered: no further event, and no
      // walk to refuse.
      if (_resolver._isClosed()) {
        asking.cancel();
        return;
      }
      if (_ids.isEmpty) {
        _out.add(
          _snapshot(loading: false, gap: StremioStreamsGap.noIdCandidates),
        );
        _end();
        return;
      }
    }
    for (final addon in addons) {
      unawaited(
        _resolver
            ._gatedWalk(
              addon,
              request,
              _ids,
              scope: asking,
              priority: priority,
              forceRefresh: forceRefresh,
            )
            .then<void>(
              (walked) => _landed(addon, walked),
              onError: (Object error) => _failed(addon, error),
            ),
      );
    }
  }

  /// [addon]'s walk ended with [walked]: its new links kept, its status set.
  void _landed(StremioAddon addon, _Walked walked) {
    if (_over) return;
    var added = 0;
    for (final stream in walked.streams) {
      if (_seen.add(stream.dedupeKey)) {
        _streams.add(stream);
        added++;
      }
    }
    final failure = added == 0 ? walked.failure : null;
    _statuses[addon.id] = StremioAddonStatus(
      addon: addon.id,
      addonName: addon.name,
      outcome: added > 0
          ? StremioQueryOutcome.links
          : failure != null
          ? StremioQueryOutcome.failed
          : walked.asked
          ? StremioQueryOutcome.empty
          : StremioQueryOutcome.unsupported,
      linkCount: added,
      failure: failure,
    );
    _finished();
  }

  /// [addon]'s walk ended with [error]: its call's timeout, say. A cancel
  /// from elsewhere, as when the runtime closes, ends the fan-out.
  void _failed(StremioAddon addon, Object error) {
    // No test can see this guard (the review's MX5). Once the fan-out is
    // over, the only failure a walk's call can still give is the cancel its
    // end set off: cancelling the fan-out's scope cancels each call's own,
    // and the scheduler fails the call as cancelled, and drops its timeout,
    // before any timer can fire. The lines below pass that cancel over, guard
    // or none. The guard keeps a status from ever being set after the end.
    if (_over) return;
    if (error is ExtensionCancelled) {
      _asking!.cancel();
      return;
    }
    _statuses[addon.id] = StremioAddonStatus(
      addon: addon.id,
      addonName: addon.name,
      outcome: StremioQueryOutcome.failed,
      failure: error is ExtensionFailure
          ? error
          : ExtensionFailed(addon.id, '$error', isOurs: true),
    );
    _finished();
  }

  /// One more add-on is over: a snapshot, and the last one when it was the
  /// last.
  void _finished() {
    _completed++;
    _out.add(_snapshot(loading: true));
    if (_completed < _statuses.length) return;
    _out.add(
      _snapshot(
        loading: false,
        gap: _streams.isEmpty ? StremioStreamsGap.noLinks : null,
      ),
    );
    _end();
  }

  /// Where the fan-out stands, its links ranked.
  StremioStreamsProgress _snapshot({
    required bool loading,
    StremioStreamsGap? gap,
  }) => StremioStreamsProgress(
    streams: rankStremioStreams(
      _streams,
      title: _request.title,
      year: _request.year,
    ),
    statuses: [..._statuses.values],
    ids: _ids,
    completedCount: _completed,
    totalCount: _statuses.length,
    isLoading: loading,
    gap: gap,
  );

  /// Ends the fan-out: the caller's scope keeps nothing of it, and the
  /// stream closes. Ending again does nothing.
  void _end() {
    if (_ended) return;
    _ended = true;
    _asking?.detach();
    unawaited(_out.close());
  }

  void _cancel() => _asking?.cancel();

  /// Whether the IMDb lookup runs for [request]: it has no IMDb id, an
  /// opaque id, and a title.
  static bool _looksUp(StremioStreamRequest request) {
    final imdbId = request.imdbId?.trim() ?? '';
    final title = request.title?.trim() ?? '';
    return imdbId.isEmpty && request.hasOpaqueContentId && title.isNotEmpty;
  }
}
