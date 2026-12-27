/// The Nuvio streams fan-out (plan 2E-6), which `NuvioRuntime.streams`
/// delegates to: v2's `NuvioStreamService.resolve`
/// (`nuvio_stream_service.dart:161-329`, facts-v2 §2.7) on the pool.
///
/// - **The targets** are the active scrapers that answer the title's type,
///   narrowed to the ones asked for.
/// - **The id** is v2's, normalised; an IMDb id goes through the runtime's
///   TMDB lookup first (Ruling 2E-13).
/// - **Each target** is answered from the result cache unless the fan-out is
///   `fresh` (Ruling 2E-12), or else run: its code, the runtime's gate (one
///   run of a scraper at a time), then a fresh slot, its load, its call and
///   the slot's close (Rulings 2E-1, 2E-8, 2E-50, 2E-60 and 2E-64).
/// - **Streams** are stamped with their scraper, deduplicated per scraper by
///   address (the first kept), and listed in v2's order: each scraper's in
///   its own order, as its run ends. Across entries a link is listed once by
///   its scraper id and address, as v2 listed it
///   (`nuvio_stream_service.dart:220-243`): two repositories' copies of one
///   scraper show a link they share once, with the first entry's stamp, and
///   each keeps a status of its own (the final review's M4).
/// - **A cancel**, of the caller's scope or of the subscription, closes the
///   running slots and starts no queued run, and a cancelled run keeps
///   nothing (Ruling 2E-9).
library;

import 'dart:async';

import 'package:meta/meta.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId;

import '../model/extension_failure.dart';
import '../scheduler/call.dart';
import '../scheduler/call_scope.dart';
import 'nuvio_cache.dart';
import 'nuvio_models.dart';
import 'nuvio_results.dart';

/// The title a fan-out asks every scraper for: v2's `resolve` arguments.
@immutable
final class NuvioStreamRequest {
  const NuvioStreamRequest({
    required this.tmdbId,
    required this.mediaType,
    this.season,
    this.episode,
  });

  /// The title's id as the caller has it: a TMDB id, `tmdb:<id>`, an IMDb
  /// id, or Stremio's `tt…:<season>:<episode>`.
  final String tmdbId;

  /// `movie`, `tv`, or one of their aliases.
  final String mediaType;

  final int? season;
  final int? episode;

  /// [tmdbId] as v2 normalised it (`nuvio_stream_service.dart:136-159`):
  /// trimmed; a `tmdb:` prefix dropped, then a `tmdb/` one; cut at its first
  /// `/`; then cut from a `:` that is not its first character. An IMDb id
  /// stays one: the runtime's lookup turns it into a TMDB id.
  String get normalizedId {
    var id = tmdbId.trim();
    if (id.isEmpty) return id;
    if (id.startsWith('tmdb:')) id = id.substring(5);
    if (id.startsWith('tmdb/')) id = id.substring(5);
    id = id.split('/').first;
    final colon = id.indexOf(':');
    if (colon > 0) id = id.substring(0, colon);
    return id;
  }

  /// [mediaType] as Nuvio says it ([normalizeNuvioType], v2's
  /// `normalizeType`).
  String get type => normalizeNuvioType(mediaType);

  @override
  String toString() =>
      'NuvioStreamRequest($type $normalizedId'
      '${season == null ? '' : ' s$season'}'
      '${episode == null ? '' : ' e$episode'})';
}

/// How one scraper's part of a fan-out went.
enum NuvioRunOutcome {
  /// Not started: waiting for its code, a place at the gate, or the title's
  /// id.
  pending,

  /// Its run is past the gate.
  running,

  /// It gave links: [NuvioScraperStatus.count] of them.
  links,

  /// It answered, with no link.
  empty,

  /// It failed: [NuvioScraperStatus.failure] says why.
  failed,
}

/// One scraper's part of a fan-out.
@immutable
final class NuvioScraperStatus {
  const NuvioScraperStatus({
    required this.scraper,
    required this.name,
    required this.outcome,
    this.count = 0,
    this.failure,
  });

  /// The scraper asked: statuses are told apart by it.
  final ExtensionId scraper;

  /// The scraper's name, to show.
  final String name;

  final NuvioRunOutcome outcome;

  /// How many links it gave, for [NuvioRunOutcome.links]: those it added to
  /// the fan-out's, a link another entry of its scraper id gave first not
  /// counted (v2's).
  final int count;

  /// Why it failed, for [NuvioRunOutcome.failed]; null otherwise. Its
  /// message is redacted, and holds neither the TMDB key nor a setting.
  final ExtensionFailure? failure;
}

/// Where a fan-out stands: its links so far, and each scraper's part.
@immutable
final class NuvioStreamsProgress {
  const NuvioStreamsProgress({
    this.streams = const [],
    this.statuses = const [],
    this.isLoading = false,
  });

  /// Every link so far, each stamped with its scraper, in v2's order: each
  /// scraper's in its own order, as its run ended.
  final List<NuvioStream> streams;

  /// Each scraper asked, in the scrapers' order.
  final List<NuvioScraperStatus> statuses;

  /// Whether more is to come.
  final bool isLoading;
}

/// One run of a scraper for a fan-out, as the runtime runs it: through its
/// gate, in a fresh slot, with [args] and, when the scraper takes them,
/// [settings], at [priority], under [scope]. [onStart] is told when the run
/// is past the gate. It answers the run's answer, or throws its
/// [ExtensionFailure], the scraper's own `{error}` among them.
typedef NuvioStreamRun = Future<NuvioRunAnswer> Function(
  NuvioScraper scraper, {
  required List<Object?> args,
  required Map<String, Object?>? settings,
  required CallPriority priority,
  required CallScope scope,
  void Function()? onStart,
});

/// The streams fan-out, over the runtime's active scrapers, its TMDB lookup,
/// its settings, its runs and its result cache.
final class NuvioStreamResolver {
  /// A resolver over the runtime's parts:
  /// - [activeScrapers], read when a fan-out starts;
  /// - [resolveId], the title's id normalised and, for an IMDb id, looked up;
  ///   it throws only [ExtensionCancelled];
  /// - [settingsOf], the saved settings of a scraper that takes them; it
  ///   never throws;
  /// - [run], one run of a scraper;
  /// - [cache], the result cache;
  /// - [isClosed], whether the runtime is closed;
  /// - [live], the scopes the runtime's close cancels: a fan-out's own scope
  ///   is in it while the fan-out lasts.
  NuvioStreamResolver({
    required this._activeScrapers,
    required this._resolveId,
    required this._settingsOf,
    required this._run,
    required this._cache,
    required this._isClosed,
    required this._live,
  });

  final List<NuvioScraper> Function() _activeScrapers;
  final Future<String> Function(
    NuvioStreamRequest request, {
    required CallScope scope,
    required CallPriority priority,
  })
  _resolveId;
  final Future<Map<String, Object?>> Function(NuvioScraper scraper) _settingsOf;
  final NuvioStreamRun _run;
  final NuvioResultCache _cache;
  final bool Function() _isClosed;
  final Set<CallScope> _live;

  /// The links to [request]'s title from every active scraper that answers
  /// its type, narrowed to [only] when it is given (the scrapers to ask
  /// again once a check one met is cleared, say).
  ///
  /// It starts when it is listened to, and gives:
  /// 1. when the title's id is empty, or no scraper is a target, one
  ///    snapshot, not loading, and nothing more (v2's);
  /// 2. otherwise a first snapshot, every target
  ///    [NuvioRunOutcome.pending]; one as each target's status changes; and
  ///    a last one, not loading.
  ///
  /// Then the stream closes.
  ///
  /// **The id.** After the first snapshot, an IMDb id goes through the
  /// runtime's TMDB lookup, at [priority]: an id it finds is every run's,
  /// and a failure keeps the IMDb id (v2's).
  ///
  /// **Each target** is answered from the result cache unless [fresh], or
  /// else runs at [priority], [NuvioRunOutcome.running] once it is past the
  /// runtime's gate. Its answer, stamped and deduplicated by address, is
  /// kept, an empty one too; a failure is not (Ruling 2E-12). Nor is an empty
  /// answer that nobody waited for (`CallPriority.background`, task 4B-10): a
  /// site's check stays shut to it, and many a scraper answers none for the
  /// page it was refused, so a person's fan-out asks again. A link an earlier
  /// entry of the same scraper id gave is not shown again.
  ///
  /// **Cancels.** Cancelling the subscription, or [scope], cancels every
  /// run: the running ones close their slots, which ends their requests, and
  /// the ones fetching their code, or waiting at the gate, stop without
  /// starting. Nothing they found is shown or kept. No snapshot is made
  /// after the cancel, though one made before it and not yet delivered may
  /// still arrive. The runtime's close ends it so too; once the runtime is
  /// closed, the stream closes with no event.
  Stream<NuvioStreamsProgress> streams(
    NuvioStreamRequest request, {
    required CallScope scope,
    CallPriority priority = CallPriority.sources,
    Set<ExtensionId>? only,
    bool fresh = false,
  }) => _FanOut(
    this,
    request,
    scope: scope,
    priority: priority,
    only: only,
    fresh: fresh,
  ).stream;
}

/// One fan-out ([NuvioStreamResolver.streams]): its stream, what it has
/// found, and the scope its runs run under.
final class _FanOut {
  _FanOut(
    this._resolver,
    this._request, {
    required this._scope,
    required this.priority,
    required this.only,
    required this.fresh,
  }) {
    _out = StreamController(onListen: _start, onCancel: _cancel);
  }

  final NuvioStreamResolver _resolver;
  final NuvioStreamRequest _request;
  final CallScope _scope;
  final CallPriority priority;
  final Set<ExtensionId>? only;
  final bool fresh;

  late final StreamController<NuvioStreamsProgress> _out;

  Stream<NuvioStreamsProgress> get stream => _out.stream;

  /// What every run, and the lookup, runs under: a child of the caller's
  /// scope, made on listen, detached when the fan-out ends.
  CallScope? _asking;
  bool _ended = false;

  /// Each target's status, in the targets' order.
  final _statuses = <ExtensionId, NuvioScraperStatus>{};

  /// Every link so far, in the order they came.
  final _streams = <NuvioStream>[];

  /// The scraper id and address of every link so far: another entry of the
  /// same scraper id, as a second repository's copy, adds none of them again
  /// (v2's dedupe, the final review's M4).
  final _seen = <(String, String)>{};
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
    _resolver._live.add(asking);
    // A cancel ends the fan-out with no further event.
    unawaited(asking.whenCancelled.then((_) => _end()));

    final type = _request.type;
    final targets = [
      for (final scraper in _resolver._activeScrapers())
        if (scraper.supportsType(type) && (only?.contains(scraper.id) ?? true))
          scraper,
    ];
    if (_request.normalizedId.isEmpty || targets.isEmpty) {
      _out.add(const NuvioStreamsProgress());
      _end();
      return;
    }
    for (final scraper in targets) {
      _statuses[scraper.id] = NuvioScraperStatus(
        scraper: scraper.id,
        name: scraper.name,
        outcome: NuvioRunOutcome.pending,
      );
    }
    _out.add(_snapshot(loading: true));
    unawaited(_run(targets, asking));
  }

  /// The title's id, looked up when it is an IMDb one, then every target.
  Future<void> _run(List<NuvioScraper> targets, CallScope asking) async {
    final String id;
    try {
      id = await _resolver._resolveId(
        _request,
        scope: asking,
        priority: priority,
      );
    } on Object {
      // Only a cancel gets here: the caller's has ended the fan-out already,
      // and any other, as the runtime's close, ends it now.
      if (!_over) asking.cancel();
      return;
    }
    if (_over) return;
    for (final scraper in targets) {
      unawaited(_one(scraper, id, asking));
    }
  }

  /// [scraper]'s part: its answer from the cache, or its run.
  Future<void> _one(NuvioScraper scraper, String id, CallScope asking) async {
    try {
      final settings = scraper.hasSettings
          ? await _resolver._settingsOf(scraper)
          : null;
      if (_over) return;
      final key = nuvioResultKey(
        scraper,
        id: id,
        type: _request.type,
        season: _request.season,
        episode: _request.episode,
        settings: settings ?? const {},
      );
      if (!fresh) {
        final kept = _resolver._cache.lookup(key);
        if (kept != null) {
          _landed(scraper, kept);
          return;
        }
      }
      final answer = await _resolver._run(
        scraper,
        args: [id, _request.type, _request.season, _request.episode],
        settings: settings,
        priority: priority,
        scope: asking,
        onStart: () => _running(scraper),
      );
      // A run that ended as the fan-out did keeps nothing.
      if (_over) return;
      final found = switch (answer) {
        NuvioStreamsAnswer(:final streams) => _stamped(scraper, streams),
        _ => const <NuvioStream>[],
      };
      if (found.isNotEmpty || priority != CallPriority.background) {
        _resolver._cache.store(key, found);
      }
      _landed(scraper, found);
    } on ExtensionCancelled {
      // The caller's cancel has ended the fan-out already. Any other, as the
      // runtime's close or the pool's, ends it now.
      if (!_over) asking.cancel();
    } on ExtensionFailure catch (failure) {
      _failed(scraper, failure);
    } on Object catch (error) {
      _failed(
        scraper,
        ExtensionFailed(
          scraper.id,
          'the run failed (${error.runtimeType})',
          isOurs: true,
        ),
      );
    }
  }

  /// [streams] stamped with [scraper], the first of each address kept.
  static List<NuvioStream> _stamped(
    NuvioScraper scraper,
    List<NuvioStream> streams,
  ) {
    final seen = <String>{};
    return List.unmodifiable([
      for (final stream in streams)
        if (seen.add(stream.url)) stream.foundBy(scraper),
    ]);
  }

  /// [scraper]'s run is past the gate.
  void _running(NuvioScraper scraper) {
    if (_over) return;
    _statuses[scraper.id] = NuvioScraperStatus(
      scraper: scraper.id,
      name: scraper.name,
      outcome: NuvioRunOutcome.running,
    );
    _out.add(_snapshot(loading: true));
  }

  /// [scraper] answered [found]: each link not yet given by an entry of its
  /// scraper id is added, and its status counts those.
  void _landed(NuvioScraper scraper, List<NuvioStream> found) {
    if (_over) return;
    var added = 0;
    for (final stream in found) {
      if (!_seen.add((scraper.scraperId, stream.url))) continue;
      _streams.add(stream);
      added++;
    }
    _statuses[scraper.id] = NuvioScraperStatus(
      scraper: scraper.id,
      name: scraper.name,
      outcome: added == 0 ? NuvioRunOutcome.empty : NuvioRunOutcome.links,
      count: added,
    );
    _finished();
  }

  /// [scraper] failed with [failure].
  void _failed(NuvioScraper scraper, ExtensionFailure failure) {
    if (_over) return;
    _statuses[scraper.id] = NuvioScraperStatus(
      scraper: scraper.id,
      name: scraper.name,
      outcome: NuvioRunOutcome.failed,
      failure: failure,
    );
    _finished();
  }

  /// One more target is over: a snapshot, and the last one when it was the
  /// last.
  void _finished() {
    _completed++;
    _out.add(_snapshot(loading: true));
    if (_completed < _statuses.length) return;
    _out.add(_snapshot(loading: false));
    _end();
  }

  NuvioStreamsProgress _snapshot({required bool loading}) =>
      NuvioStreamsProgress(
        streams: List.unmodifiable(_streams),
        statuses: List.unmodifiable(_statuses.values),
        isLoading: loading,
      );

  /// Ends the fan-out: the caller's scope and the runtime keep nothing of
  /// it, and the stream closes. Ending again does nothing.
  void _end() {
    if (_ended) return;
    _ended = true;
    final asking = _asking;
    if (asking != null) {
      asking.detach();
      _resolver._live.remove(asking);
    }
    unawaited(_out.close());
  }

  void _cancel() => _asking?.cancel();
}
