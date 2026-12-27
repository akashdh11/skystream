/// The Stremio runtime (plans 2G-5 and 2G-6): the add-ons registered, the two
/// built-ins, and every call v2's client and screens made.
///
/// - **The registry** holds the add-on rows as the join hands them over
///   ([StremioRuntime.setAddons]), in their order, which is their priority.
///   The built-ins are never among them. Each hand-over fires
///   [StremioRuntime.registryChanged] (Ruling 2J-4).
/// - **The calls**: the manifest fetch, catalogs, search, the meta chain,
///   subtitles, the IMDb lookup and the community directory. Each request is
///   one call on the scheduler's `http` lane through the fetcher, with its
///   timeout and priority (Ruling 2G-7), a person waiting only on a manifest
///   or a meta asked in front of them (Ruling 2G-2).
/// - **Streams** (`stremio_streams.dart`): the fan-out over every add-on that
///   serves them, each add-on in one call on the lane, its walk, which its
///   requests run inside (Ruling 2G-7); and an add-on's own links. A person
///   waits on them unless they run in the background. One walk gate lets at
///   most `max(1, limit - 1)` walks hold the lane's slots at once, so a slot
///   stays for on-screen work (the final review's I4).
/// - **v2's fallback rules**, which v2's screens held, live here (Ruling
///   2G-8): Cinemeta at the end of the meta chain and as the search's
///   fallback, and OpenSubtitles v3 after the installed subtitle add-ons,
///   each while it helps ([StremioHelp], 6G-R7).
/// - **An add-on not active** (switched off, or with no manifest) is asked
///   nothing: its calls answer empty.
///
/// A manifest address can hold the person's key. Nothing here logs an
/// address or puts one in a failure's text: an add-on is named by its
/// `ExtensionId.label`.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:isolate';

import 'package:clock/clock.dart';
import 'package:meta/meta.dart' show immutable, visibleForTesting;
import 'package:sky_core/sky_core.dart'
    show ExtensionId, ExtensionSystem, MemoryPressureLevel, RamClass;
import 'package:sky_data/sky_data.dart' show ExtensionIds;

import '../catalog/catalog_fault.dart';
import '../catalog/which_system.dart' show systemOfJson;
import '../js/ports.dart';
import '../logging/extension_log.dart';
import '../model/answer_shape.dart';
import '../model/extension_failure.dart';
import '../runtime/extension_runtime.dart';
import '../runtime/registry_changes.dart';
import '../runtime/registry_start.dart';
import '../scheduler/call.dart';
import '../scheduler/call_scope.dart';
import '../scheduler/extension_scheduler.dart';
import '../scheduler/fan_out_pacer.dart';
import '../scheduler/lanes.dart' show ExtensionLane;
import 'stremio_address.dart';
import 'stremio_addon.dart';
import 'stremio_builtins.dart';
import 'stremio_cache.dart';
import 'stremio_directory.dart';
import 'stremio_fetch.dart';
import 'stremio_ids.dart' show StremioStreamRequest, pickImdbId;
import 'stremio_manifest.dart';
import 'stremio_meta.dart';
import 'stremio_stream.dart'
    show StremioStream, StremioSubtitle, stremioSubtitlesParser;
import 'stremio_streams.dart';

/// The message of the `ExtensionFailed` [StremioRuntime.fetchManifest] fails
/// with for an address that does not look like an add-on's: nothing was sent.
const String kStremioNotAnAddress = 'that is not an add-on address';

/// The message of the `ExtensionFailed` [StremioRuntime.fetchManifest] fails
/// with for a 404, or an answer that is no manifest.
const String kStremioNoManifest = 'no add-on manifest at that address';

/// The message of the `ExtensionFailed` an add-on's request fails with, a
/// manifest's included ([StremioRuntime.fetchManifest]), for a success whose
/// body is not JSON: a page, say, that no bot check stood behind, or one a
/// check stood behind that was not cleared.
const String kStremioNotJson = 'the add-on answered something that is not JSON';

/// The message of the `ExtensionFailed` an add-on's request fails with, a
/// manifest's included ([StremioRuntime.fetchManifest]), for a success whose
/// body opens as JSON and is not: malformed JSON, or malformed UTF-8.
const String kStremioMalformedJson = 'the add-on answered malformed JSON';

/// Which of the two built-in add-ons may help the ones installed (6G-R7): each
/// is asked for what no installed add-on gives, unless the person said no.
@immutable
final class StremioHelp {
  /// Both help, unless said otherwise.
  const StremioHelp({this.details = true, this.subtitles = true});

  /// Whether Cinemeta gives details where other add-ons have none, and titles
  /// to a search where no installed add-on can be searched.
  final bool details;

  /// Whether OpenSubtitles v3 is asked for subtitles after the add-ons
  /// installed.
  final bool subtitles;

  @override
  bool operator ==(Object other) =>
      other is StremioHelp &&
      other.details == details &&
      other.subtitles == subtitles;

  @override
  int get hashCode => Object.hash(details, subtitles);

  @override
  String toString() => 'StremioHelp(details: $details, subtitles: $subtitles)';
}

/// What [StremioRuntime.fetchManifest] found at an address.
final class StremioManifestAnswer {
  const StremioManifestAnswer({
    required this.manifestUrl,
    required this.manifest,
    required this.listingJson,
    this.otherSystem,
  });

  /// The address, normalised: the add-on's row's address, and its id's.
  final String manifestUrl;

  /// The manifest, read tolerantly.
  final StremioManifest manifest;

  /// The manifest object as the add-on served it, every field kept,
  /// re-encoded with `jsonEncode`: the listing a row stores (Ruling 2G-9).
  final String listingJson;

  /// The system whose repository it is, for a manifest that is one by its id
  /// alone and offers nothing (plan 6C-R4); null for every other.
  final ExtensionSystem? otherSystem;
}

/// One catalog's answer to a search ([StremioRuntime.search]).
final class StremioSearchBatch {
  const StremioSearchBatch({
    required this.addon,
    required this.catalog,
    required this.place,
    required this.items,
  });

  /// The add-on asked: a registered one, or the built-in Cinemeta.
  final StremioAddon addon;

  /// The catalog asked.
  final StremioCatalog catalog;

  /// The catalog's place among those the search asked, from 0: the same
  /// whichever answers first.
  final int place;

  /// What it found, each `type:id` once. Another catalog may give the same
  /// title, of this add-on too.
  final List<StremioMetaPreview> items;
}

/// The name of the isolate the last manifest answer was read and its listing
/// built on, for tests: `stremio parse`, the parse worker, whatever its size.
@visibleForTesting
String? debugStremioManifestReadOn;

/// Reads the answer [StremioRuntime.otherSystemAt] looks at, in the parse
/// worker.
ExtensionSystem? _otherSystemOf(Object? json) =>
    systemOfJson(json, except: ExtensionSystem.stremio);

/// Reads a manifest answer: the manifest, and its listing, the manifest
/// object as the add-on served it, re-encoded (Ruling 2G-9), with the
/// isolate it ran on; null for an answer that is no manifest. One that is none,
/// or that offers nothing, and is another system's repository names that
/// system ([systemOfJson], plan 6C-R4), its manifest null when it is none. It
/// runs in
/// the parse worker whatever the answer's size, so the encoding happens
/// there too ([StremioRequest.parseInWorker]; the construction rule, the
/// final review's Stage 3).
({
  StremioManifest? manifest,
  String listingJson,
  ExtensionSystem? otherSystem,
  String? isolate,
})?
parseStremioManifestAnswer(Object? json) {
  final manifest = StremioManifest.parse(json);
  final offers =
      manifest != null &&
      (manifest.resources.isNotEmpty || manifest.catalogs.isNotEmpty);
  final otherSystem = offers
      ? null
      : systemOfJson(json, except: ExtensionSystem.stremio);
  if (manifest == null && otherSystem == null) return null;
  return (
    manifest: manifest,
    listingJson: manifest == null ? '' : jsonEncode(json),
    otherSystem: otherSystem,
    isolate: Isolate.current.debugName,
  );
}

/// The Stremio add-ons the app runs: an [ExtensionRuntime] over the
/// scheduler's `http` lane.
///
/// **Requests** go through one [StremioFetcher]: each is a call on the `http`
/// lane at the caller's priority, read into an answer or a typed
/// [ExtensionFailure], kept for its kind's time, and shared while in flight.
/// A request's address that will not parse (a stored address with a port
/// that is no number, say) fails as the add-on's, typed, and nothing is sent
/// (Ruling 2G-19, by `stremioResourceUrl`, which a streams walk uses too).
/// Subtitles, which pass failures over, log it instead.
///
/// **Cancels.** A request its call's `scope` cancels ends the call as
/// [ExtensionCancelled], never as an empty answer, and after [close] every
/// call is refused so. A search or a streams fan-out closes instead: what it
/// sent before the cancel (a snapshot, a search's batch) may still arrive
/// after it, but nothing is made after it (Ruling 2G-31).
final class StremioRuntime
    with RegistryStart
    implements ExtensionRuntime, RegistryChanges {
  /// A runtime whose requests run on [scheduler], over the app's [http] and
  /// [clearance]. Its cache is bounded for [ramClass]. Failures go to [log],
  /// by label. [clock] is what the cache, the IMDb lookup's budget and each
  /// streams walk's budget read the time from: the real one unless given.
  StremioRuntime({
    required ExtensionScheduler scheduler,
    required ExtensionHttp http,
    required ClearanceAccess clearance,
    required RamClass ramClass,
    ExtensionLog? log,
    Clock? clock,
  }) : _scheduler = scheduler,
       _log = log,
       _clock = clock ?? const Clock(),
       _fetcher = StremioFetcher(
         scheduler: scheduler,
         http: http,
         clearance: clearance,
         limits: StremioCacheLimits.forRamClass(ramClass),
         log: log,
         clock: clock,
       );

  final ExtensionScheduler _scheduler;
  final StremioFetcher _fetcher;
  final ExtensionLog? _log;
  final Clock _clock;

  /// The streams fan-out and own links, over this runtime's scheduler,
  /// fetcher, enabled add-ons, IMDb lookup, close and log.
  late final StremioStreamResolver _resolver = StremioStreamResolver(
    scheduler: _scheduler,
    fetcher: _fetcher,
    enabledAddons: () => _enabled,
    resolveImdbId: resolveImdbId,
    isClosed: () => _closed,
    log: _log,
    clock: _clock,
  );

  /// Null until the first [setAddons].
  List<StremioAddon>? _addons;
  List<StremioAddon> _enabled = const [];

  /// Who helps, as the last [setAddons] said. Neither before the first: nobody
  /// has said yet that the person didn't switch one off.
  StremioHelp _help = _nobodyHelps;
  static const _nobodyHelps = StremioHelp(details: false, subtitles: false);
  bool _closed = false;

  /// What [registryChanged] gives.
  final _changes = StreamController<void>.broadcast();

  /// Whether the directory's last answer listed nothing: that answer is a
  /// failure, so the next ask skips the one kept for it (Ruling 2G-6:
  /// failures are never kept).
  bool _directoryEmpty = false;

  /// Each call's timeout (Ruling 2G-7).
  static const _manifestTimeout = Duration(seconds: 20);

  /// A manifest's with a person waiting, who adds the add-on, not counting
  /// the time that a bot check it meets is worked on, in a hidden page or by
  /// the person ([CallContext.holdTimeout]).
  static const _awaitedManifestTimeout = Duration(seconds: 40);

  /// The look at whose a file is ([otherSystemAt]): a hint for an add that has
  /// failed already, and the person waits for it.
  static const _otherSystemTimeout = Duration(seconds: 10);
  static const _catalogTimeout = Duration(seconds: 20);
  static const _searchTimeout = Duration(seconds: 12);
  static const _listingMetaTimeout = Duration(seconds: 40);
  static const _metaTimeout = Duration(seconds: 12);
  static const _subtitlesTimeout = Duration(seconds: 12);
  static const _imdbBudget = Duration(seconds: 12);
  static const _directoryTimeout = Duration(seconds: 20);

  /// Stremio's directory of community add-ons, the one Stremio's apps show
  /// (facts-v2 §8).
  static const _directoryUrl = 'https://api.strem.io/addonscollection.json';

  /// What the directory's requests and failures are named by: its address as
  /// it is (`ExtensionIds.stremio` would add `/manifest.json`).
  static const _directory = ExtensionId(ExtensionSystem.stremio, _directoryUrl);

  @override
  String get name => 'stremio';

  // -- The registry -----------------------------------------------------------

  /// Registers [addons], in the order given, which is their priority, and
  /// which of the two built-ins may [help] them. Nothing is fetched.
  ///
  /// An add-on registered before whose address is gone, or whose manifest's
  /// version changed, loses its kept answers ([invalidate]).
  ///
  /// Each call fires [registryChanged], one that hands over the add-ons
  /// registered already included: the join hands them over only when its
  /// rows or the help change. The first makes the registry ready
  /// ([isRegistryReady]).
  void setAddons(
    List<StremioAddon> addons, {
    StremioHelp help = const StremioHelp(),
  }) {
    final before = this.addons;
    _help = help;
    _addons = List.unmodifiable(addons);
    _enabled = List.unmodifiable([
      for (final addon in addons)
        if (addon.isActive) addon,
    ]);
    final now = {for (final addon in addons) addon.manifestUrl: addon};
    for (final old in before) {
      final current = now[old.manifestUrl];
      if (current == null ||
          current.manifest?.version != old.manifest?.version) {
        invalidate(old);
      }
    }
    registryIsReady();
    if (!_closed) _changes.add(null);
  }

  /// Registers what [previous] holds, the runtime this one is built in the
  /// place of (start-up's hand-on). One that was never told anything hands on
  /// nothing: its empty list would say that nobody is installed.
  void takeOverFrom(StremioRuntime previous) {
    if (previous._addons case final addons?) {
      setAddons(addons, help: previous._help);
    }
  }

  /// Fires after each [setAddons] (Ruling 2J-4): [addons], [enabledAddons],
  /// [help] and [searchCatalogs] hold what it registered. A broadcast stream,
  /// which ends at [close].
  @override
  Stream<void> get registryChanged => _changes.stream;

  /// Which of the two built-ins may help now, as [setAddons] was told: neither
  /// before the first. A runtime closed before it was told anything, as a safe
  /// start's is, says both: nobody switched one off, and it asks nothing.
  StremioHelp get help =>
      _closed && _addons == null ? const StremioHelp() : _help;

  /// Every add-on registered, in order. The built-ins are never among them.
  List<StremioAddon> get addons => _addons ?? const [];

  /// The add-ons registered that are active (switched on, with a manifest),
  /// in order.
  List<StremioAddon> get enabledAddons => _enabled;

  /// The add-on registered under [id], or null.
  StremioAddon? addon(ExtensionId id) {
    for (final addon in addons) {
      if (addon.id == id) return addon;
    }
    return null;
  }

  // -- The calls --------------------------------------------------------------

  /// The manifest at [address], which may be a bare host or a `stremio://`
  /// link: always fetched fresh, its body capped at 1 MiB. A person waits on
  /// it, for 40 s at most and as long as a site's check takes, unless
  /// [priority] is background (2H's update pass, which gives it 20 s).
  ///
  /// - An address that does not look like an add-on's (`localhost:11470`, a
  ///   dotless host) is refused as [kStremioNotAnAddress], and nothing is
  ///   sent.
  /// - A 404, or an answer that is no manifest, is [kStremioNoManifest], which
  ///   names the system whose repository it is, where that is sure.
  ///
  /// Its answer is read, and its listing built, in the parse worker,
  /// whatever its size ([parseStremioManifestAnswer]). Each failure names
  /// the address's id.
  Future<StremioManifestAnswer> fetchManifest(
    String address, {
    required CallScope scope,
    CallPriority priority = CallPriority.onScreen,
  }) async {
    final manifestUrl = StremioAddress.normalize(address);
    final id = ExtensionIds.stremio(manifestUrl);
    if (_closed) throw ExtensionCancelled(id);
    if (!StremioAddress.looksValid(manifestUrl)) {
      throw ExtensionFailed(id, kStremioNotAnAddress, isOurs: true);
    }
    final awaited = priority != CallPriority.background;
    final answer = await _fetcher.call(
      StremioRequest(
        addon: id,
        kind: StremioAnswerKind.manifest,
        // It parses: looksValid said so.
        url: Uri.parse(manifestUrl),
        timeout: awaited ? _awaitedManifestTimeout : _manifestTimeout,
        parse: parseStremioManifestAnswer,
        personWaiting: awaited,
        waitsOutChecks: awaited,
        forceRefresh: true,
        maxBytes: kStremioManifestMaxBytes,
        parseInWorker: true,
      ),
      scope: scope,
      priority: priority,
    );
    switch (answer) {
      case StremioFound(:final value):
        debugStremioManifestReadOn = value.isolate;
        final manifest = value.manifest;
        if (manifest == null) {
          throw ExtensionFailed(
            id,
            kStremioNoManifest,
            otherSystem: value.otherSystem,
            isOurs: true,
          );
        }
        return StremioManifestAnswer(
          manifestUrl: manifestUrl,
          manifest: manifest,
          listingJson: value.listingJson,
          otherSystem: value.otherSystem,
        );
      case StremioAbsent(:final notFound, :final empty):
        throw ExtensionFailed(
          id,
          kStremioNoManifest,
          status: notFound ? 404 : null,
          answered: empty ? ExtensionAnswerShape.empty : null,
          isOurs: true,
        );
    }
  }

  /// The other system whose file is at [url] (plan 6C-R4), for a person's add
  /// whose own address, [of]'s, had no add-on; null when it is nobody's, or
  /// Stremio's own, or none is to be had.
  ///
  /// It is asked once, for [_otherSystemTimeout] at most, and is looked at
  /// alone: it is kept nowhere, a line of the log names [of], and a bot check in
  /// its way is put to nobody. Only a cancel throws, as [ExtensionCancelled].
  Future<ExtensionSystem?> otherSystemAt(
    String url, {
    required ExtensionId of,
    required CallScope scope,
  }) async {
    if (_closed) throw ExtensionCancelled(of);
    try {
      final answer = await _fetcher.call(
        StremioRequest(
          addon: of,
          kind: StremioAnswerKind.manifest,
          url: Uri.parse(url),
          timeout: _otherSystemTimeout,
          parse: _otherSystemOf,
          forceRefresh: true,
          maxBytes: kStremioManifestMaxBytes,
          parseInWorker: true,
        ),
        scope: scope,
        priority: CallPriority.onScreen,
      );
      return switch (answer) {
        StremioFound(:final value) => value,
        StremioAbsent() => null,
      };
    } on ExtensionCancelled {
      rethrow;
    } on ExtensionFailure {
      return null;
    }
  }

  /// The items of [catalogPage]'s page.
  Future<List<StremioMetaPreview>> catalog(
    StremioAddon addon,
    StremioCatalog catalog, {
    Map<String, String> extra = const {},
    required CallScope scope,
    CallPriority priority = CallPriority.onScreen,
  }) async {
    final page = await catalogPage(
      addon,
      catalog,
      extra: extra,
      scope: scope,
      priority: priority,
    );
    return page.items;
  }

  /// [catalog]'s page at [addon], with [extra] (`skip`, `genre`): its items
  /// and how many entries the add-on sent, in 20 s, nobody waiting. Nothing
  /// there is an empty page, and so is an [addon] that is not active, which
  /// is asked nothing.
  Future<StremioCatalogPage> catalogPage(
    StremioAddon addon,
    StremioCatalog catalog, {
    Map<String, String> extra = const {},
    required CallScope scope,
    CallPriority priority = CallPriority.onScreen,
  }) async {
    if (_closed) throw ExtensionCancelled(addon.id);
    if (!addon.isActive) return const StremioCatalogPage();
    return _catalogPage(
      addon,
      catalog,
      extra,
      timeout: _catalogTimeout,
      scope: scope,
      priority: priority,
    );
  }

  /// The catalogs a search asks, each with its add-on (Ruling 2G-8, v2's
  /// global search):
  /// - the enabled add-ons' catalogs that take a search and no other extra
  ///   they require, at most [_searchCatalogsPerAddon] from one manifest,
  ///   taken round-robin: each add-on's first, in the add-ons' order, then
  ///   each one's second, and so on. So no add-on's catalogs go to the lane
  ///   all ahead of the next one's (the final review's M5);
  /// - when there are none, Cinemeta's, if it helps ([help]) and some enabled
  ///   add-on serves streams: links to play are worth finding titles for;
  /// - otherwise none.
  List<(StremioAddon, StremioCatalog)> get searchCatalogs {
    final found = _roundRobin([
      for (final addon in _enabled) (addon, _searchable(addon)),
    ]);
    if (found.isNotEmpty) return found;
    if (!_help.details ||
        !_enabled.any((addon) => addon.manifest!.hasResource('stream'))) {
      return const [];
    }
    final cinemeta = StremioBuiltIns.cinemeta;
    return [for (final catalog in _searchable(cinemeta)) (cinemeta, catalog)];
  }

  /// [searchCatalogs] narrowed to the add-ons [only] names, in their order,
  /// or all of them when [only] is null: what [search] asks for the same
  /// [only] (plan 2J-6). [only] may name Cinemeta's id
  /// (`StremioBuiltIns.cinemeta.id`): its catalogs are among
  /// [searchCatalogs] while they are the fallback.
  List<(StremioAddon, StremioCatalog)> searchCatalogsFor(
    Set<ExtensionId>? only,
  ) {
    final all = searchCatalogs;
    if (only == null) return all;
    return [
      for (final entry in all)
        if (only.contains(entry.$1.id)) entry,
    ];
  }

  /// [query], trimmed, asked of every catalog of [searchCatalogsFor] [only]
  /// (all of [searchCatalogs] when [only] is null), each as the `search`
  /// extra, in 12 s, on screen, nobody waiting. The search fan-out narrows a
  /// retry, or an add-on newly ready, with [only] (plan 2J-6).
  ///
  /// - The requests start when the stream is listened to, under a child of
  ///   [scope]. Cancelling the subscription cancels what is left; cancelling
  ///   [scope] does too.
  /// - With a [pacer], each catalog's request first enters it on the `http`
  ///   lane, its add-on's id the owner, and leaves it as it ends, so at most
  ///   the lane's slots of the search are asked at once (Ruling 2J-5). Those
  ///   it holds back wait outside the scheduler. One it lets in can still
  ///   wait in the scheduler's queue: behind other work on the lane (a
  ///   streams walk), or behind a cancelled or timed-out request whose slot
  ///   the scheduler keeps for its cancel grace, up to 10 s (Ruling 2J-44).
  ///   A cancel takes a waiter out, and gives no event either.
  /// - Each catalog's answer is a [CallValue] for its add-on, as it comes,
  ///   with the catalog's place among those asked and each `type:id` once.
  ///   Two catalogs may both give one title: whoever shows them together
  ///   takes it once, since only there all of them are known. An answer of
  ///   nothing is a batch of none.
  /// - A catalog's failure is its add-on's [CallError]. A cancel is never
  ///   given.
  /// - The stream closes when every catalog has ended.
  ///
  /// A blank [query] asks nothing, and the stream closes with no event, as it
  /// does once the runtime is closed.
  Stream<CallResult<StremioSearchBatch>> search(
    String query, {
    required CallScope scope,
    Set<ExtensionId>? only,
    FanOutPacer? pacer,
  }) {
    final text = query.trim();
    final catalogs = text.isEmpty
        ? const <(StremioAddon, StremioCatalog)>[]
        : searchCatalogsFor(only);
    late final StreamController<CallResult<StremioSearchBatch>> results;
    CallScope? asking;

    Future<void> ask(
      StremioAddon addon,
      StremioCatalog catalog,
      int place,
      CallScope under,
    ) async {
      try {
        final entered = pacer?.enter(ExtensionLane.http, addon.id, under);
        if (entered != null) await entered;
        final StremioCatalogPage page;
        try {
          page = await _catalogPage(
            addon,
            catalog,
            {'search': text},
            timeout: _searchTimeout,
            scope: under,
            priority: CallPriority.onScreen,
          );
        } finally {
          pacer?.leave(ExtensionLane.http);
        }
        final seen = <String>{};
        results.add(
          CallValue(
            addon.id,
            StremioSearchBatch(
              addon: addon,
              catalog: catalog,
              place: place,
              items: [
                for (final item in page.items)
                  if (seen.add('${item.type}:${item.id}')) item,
              ],
            ),
          ),
        );
      } on ExtensionCancelled {
        // Nobody waits on it.
      } on ExtensionFailure catch (failure) {
        results.add(CallError(addon.id, failure));
      }
    }

    results = StreamController(
      onListen: () {
        if (_closed || catalogs.isEmpty) {
          unawaited(results.close());
          return;
        }
        final child = asking = CallScope(parent: scope);
        unawaited(
          Future.wait([
            for (final (place, (addon, catalog)) in catalogs.indexed)
              ask(addon, catalog, place, child),
          ]).whenComplete(() {
            child.detach();
            unawaited(results.close());
          }),
        );
      },
      onCancel: () => asking?.cancel(),
    );
    return results.stream;
  }

  /// The meta of the title [id] of [type], from the first source that has it
  /// (Ruling 2G-8, v2's title page):
  /// 1. the enabled add-on at [addonUrl], normalised: the one that listed the
  ///    title, when it serves `meta` and takes the id;
  /// 2. every other enabled add-on that serves `meta` and takes the id, in
  ///    order;
  /// 3. Cinemeta, while it helps ([help]), for an id that starts with `tt`,
  ///    unless an enabled add-on that serves `meta` is Cinemeta, at its
  ///    address (Ruling 2G-27, v2's rule) or a copy at another (6G-R7): one
  ///    switched off, with no manifest, or serving no `meta` leaves the
  ///    built-in in.
  ///
  /// The source at [addonUrl] is given 40 s, since a bridge's meta is a
  /// scrape, and so is the built-in Cinemeta when it listed the title,
  /// though it still comes last; every other source is given 12 s.
  ///
  /// Each source is asked by each type it takes [type] by, in turn: an
  /// absent answer or a failure goes on to its next type, and a timeout to
  /// the next source, its other types skipped. A person waits on each request
  /// unless [priority] is background. While they work in a site's check that
  /// the last source met, its time stands still: nobody is left to ask instead.
  ///
  /// The first meta found is the answer, with the add-on that gave it: the
  /// registered add-on, or the built-in Cinemeta, `StremioBuiltIns.cinemeta`.
  /// A title page takes its describing add-on ([describingAddon]), its Play
  /// button's own streams ([ownStreamAddon]) and what Continue Watching keeps
  /// from that add-on, as v2's took them from its meta's add-on fields (the
  /// final review's I3). Null when every request answered absent; otherwise
  /// the first failure, in chain order. A cancel ends it at once.
  Future<({StremioMeta meta, StremioAddon addon})?> meta(
    String type,
    String id, {
    String? addonUrl,
    required CallScope scope,
    CallPriority priority = CallPriority.onScreen,
  }) async {
    final listedBy = addonUrl == null
        ? null
        : StremioAddress.normalize(addonUrl);
    final sources = metaSourcesOf(type, id, addonUrl: addonUrl);
    if (_closed) {
      throw ExtensionCancelled(
        sources.isEmpty ? StremioBuiltIns.cinemeta.id : sources.first.id,
      );
    }
    ExtensionFailure? first;
    for (final source in sources) {
      final timeout = source.manifestUrl == listedBy
          ? _listingMetaTimeout
          : _metaTimeout;
      for (final requestType in source.manifest!.requestTypesFor(
        'meta',
        type,
      )) {
        try {
          final answer = await _fetcher.call(
            StremioRequest(
              addon: source.id,
              kind: StremioAnswerKind.meta,
              url: stremioResourceUrl(
                source,
                resource: 'meta',
                type: requestType,
                id: id,
              ),
              timeout: timeout,
              parse: parseStremioMeta,
              personWaiting: priority != CallPriority.background,
              waitsOutChecks:
                  priority != CallPriority.background &&
                  identical(source, sources.last),
            ),
            scope: scope,
            priority: priority,
          );
          if (answer case StremioFound(:final value)) {
            return (meta: value, addon: source);
          }
        } on ExtensionCancelled {
          rethrow;
        } on ExtensionTimedOut catch (failure) {
          // A slow host, not a wrong type: its other types would only wait
          // as long again.
          first ??= failure;
          break;
        } on ExtensionFailure catch (failure) {
          first ??= failure;
        }
      }
    }
    if (first != null) throw first;
    return null;
  }

  /// Whom [meta] asks for the title [id] of [type], one after the other until
  /// one has it, for a title listed by the add-on at [addonUrl].
  List<StremioAddon> metaSourcesOf(
    String type,
    String id, {
    String? addonUrl,
  }) => List.unmodifiable([
    for (final addon in _metaSources(
      id,
      addonUrl == null ? null : StremioAddress.normalize(addonUrl),
    ))
      if (addon.manifest!.requestTypesFor('meta', type).isNotEmpty) addon,
  ]);

  /// The add-ons a subtitle search asks (Ruling 2G-8, v2's
  /// `AddonSubtitleService.sources`): [subtitleSourcesOf] over the enabled
  /// add-ons and [help].
  List<StremioAddon> get subtitleSources =>
      subtitleSourcesOf(_enabled, help: help);

  /// The add-ons a subtitle search asks of [enabled] (v2's sources rule; plan
  /// 2I's Ruling 2I-8): its active ones that serve `subtitles`, in order,
  /// then OpenSubtitles v3, while it may [help], unless one of them is it, by
  /// its address or by its manifest id.
  ///
  /// It reads nothing but what it is given, so a caller that holds the
  /// add-ons, the player's subtitle search, hands them over: the rule is
  /// written once.
  static List<StremioAddon> subtitleSourcesOf(
    List<StremioAddon> enabled, {
    StremioHelp help = const StremioHelp(),
  }) {
    final open = StremioBuiltIns.openSubtitles;
    final sources = [
      for (final addon in enabled)
        if (addon.isActive && addon.manifest!.hasResource('subtitles')) addon,
    ];
    final hasOpen = sources.any(
      (addon) => identical(StremioBuiltIns.of(addon), open),
    );
    return [...sources, if (help.subtitles && !hasOpen) open];
  }

  /// [addon]'s subtitles for [id] (`tt0133093`, or `tt0903747:2:5` for an
  /// episode), as v2's `AddonSubtitleService.ask` asked:
  /// - nothing is asked of an add-on not active, or for an id it does not
  ///   take;
  /// - each type it takes [type] by is asked in turn, in 12 s each, nobody
  ///   waiting, until one answers some;
  /// - a failure is passed over (the fetcher logged it) for the next type;
  /// - nothing at the end is empty.
  ///
  /// An address that will not parse is the add-on's for every type: it is
  /// logged once, by label, since no request reached the fetcher to log it,
  /// and gives nothing (Ruling 2G-26). A cancel ends it as cancelled.
  Future<List<StremioSubtitle>> subtitles(
    StremioAddon addon,
    String type,
    String id, {
    required CallScope scope,
    CallPriority priority = CallPriority.onScreen,
  }) async {
    if (_closed) throw ExtensionCancelled(addon.id);
    final manifest = addon.manifest;
    if (!addon.enabled ||
        manifest == null ||
        !manifest.supportsId('subtitles', id)) {
      return const [];
    }
    for (final requestType in manifest.requestTypesFor('subtitles', type)) {
      final Uri url;
      try {
        url = stremioResourceUrl(
          addon,
          resource: 'subtitles',
          type: requestType,
          id: id,
          log: _log,
        );
      } on ExtensionFailed {
        return const [];
      }
      try {
        final answer = await _fetcher.call(
          StremioRequest(
            addon: addon.id,
            kind: StremioAnswerKind.subtitles,
            url: url,
            timeout: _subtitlesTimeout,
            parse: stremioSubtitlesParser(addon.name),
          ),
          scope: scope,
          priority: priority,
        );
        if (answer case StremioFound(:final value) when value.isNotEmpty) {
          return value;
        }
      } on ExtensionCancelled {
        rethrow;
      } on ExtensionFailure {
        // The next type, if there is one.
      }
    }
    return const [];
  }

  /// The IMDb id of the title called [title], from Cinemeta's `top` catalogs
  /// searched by it, scored by [pickImdbId] with [year] (v2's
  /// `resolveImdbId`):
  /// - films first, then shows; shows first for a [type] of `series`, `tv`
  ///   or `show`;
  /// - a type whose best match is exact ends the search with its id;
  ///   otherwise the best score over the types asked wins, the earlier type
  ///   keeping a tie;
  /// - each type's answer is kept by its address for 12 h;
  /// - nobody waits on it, and it runs at [priority].
  ///
  /// It has 12 s in all, under one child of [scope]: each request is given
  /// what is left, and the end of the budget gives null. Absent answers give
  /// null, a blank title gives null with nothing asked, and a failure goes to
  /// the caller.
  Future<String?> resolveImdbId(
    String title,
    String type, {
    int? year,
    required CallScope scope,
    CallPriority priority = CallPriority.sources,
  }) async {
    final cinemeta = StremioBuiltIns.cinemeta;
    if (_closed) throw ExtensionCancelled(cinemeta.id);
    final cleaned = title.trim();
    if (cleaned.isEmpty) return null;
    final lower = type.toLowerCase();
    final types = lower == 'series' || lower == 'tv' || lower == 'show'
        ? const ['series', 'movie']
        : const ['movie', 'series'];

    final budget = CallScope(parent: scope);
    final watch = _clock.stopwatch()..start();
    var ended = false;
    final timer = Timer(_imdbBudget, () {
      ended = true;
      budget.cancel();
    });
    bool spent() => ended || watch.elapsed >= _imdbBudget;
    try {
      ({String imdbId, int score, bool exact})? best;
      for (final catalogType in types) {
        final left = _imdbBudget - watch.elapsed;
        if (left <= Duration.zero) return null;
        final answer = await _fetcher.call(
          StremioRequest(
            addon: cinemeta.id,
            kind: StremioAnswerKind.imdb,
            url: stremioResourceUrl(
              cinemeta,
              resource: 'catalog',
              type: catalogType,
              id: 'top',
              extra: {'search': cleaned},
            ),
            timeout: left,
            parse: parseStremioCatalog,
          ),
          scope: budget,
          priority: priority,
        );
        if (answer case StremioFound(value: final candidates)) {
          final pick = pickImdbId(candidates, title: cleaned, year: year);
          if (pick == null) continue;
          if (pick.exact) return pick.imdbId;
          if (best == null || pick.score > best.score) best = pick;
        }
      }
      return best?.imdbId;
    } on ExtensionCancelled {
      // The budget's own end, not the caller's cancel or the close.
      if (ended && !scope.isCancelled && !_closed) return null;
      rethrow;
    } on ExtensionTimedOut {
      // A request given what was left ran out with it.
      if (spent()) return null;
      rethrow;
    } finally {
      timer.cancel();
      budget.cancel();
    }
  }

  /// Stremio's directory of community add-ons, as its apps show it, with
  /// v2's copyright filter (`parseStremioDirectory`): in 20 s, on screen,
  /// nobody waiting, kept for 3 h. With [refresh] it is asked again before that;
  /// a load under way is asked for nothing twice, and answers both.
  ///
  /// It ends in one of the four ways of [StremioDirectory] (6G-R13), and throws
  /// for a cancel alone. Only a list is kept: after any other end the next call
  /// asks again, but a [refresh] that fails leaves the kept one for a call
  /// without it. [isOffline] is asked only when no host could be reached; without
  /// it that is a failure like any other.
  Future<StremioDirectory> communityAddons({
    required CallScope scope,
    bool refresh = false,
    Future<bool> Function()? isOffline,
  }) async {
    if (_closed) throw const ExtensionCancelled(_directory);
    final StremioAnswer<List<StremioCommunityAddon>> answer;
    try {
      answer = await _fetcher.call(
        StremioRequest(
          addon: _directory,
          kind: StremioAnswerKind.directory,
          url: Uri.parse(_directoryUrl),
          timeout: _directoryTimeout,
          parse: parseStremioDirectory,
          forceRefresh: refresh || _directoryEmpty,
        ),
        scope: scope,
        priority: CallPriority.onScreen,
      );
    } on ExtensionCancelled {
      rethrow;
    } on ExtensionFailure catch (failure) {
      final fault = _directoryFaultOf(failure);
      final isDevice =
          isOffline != null && isHostUnreached(fault) && await isOffline();
      return isDevice
          ? const StremioDirectoryOffline()
          : StremioDirectoryFailed(fault);
    }
    switch (answer) {
      case StremioAbsent():
        // Nothing there, or no list.
        return StremioDirectoryFailed(
          CatalogFault(
            kind: CatalogErrorKind.unreachable,
            code: CatalogFaultCode.unexpected,
          ),
        );
      case StremioFound(:final value):
        _directoryEmpty = value.isEmpty;
        return value.isEmpty
            ? const StremioDirectoryEmpty()
            : StremioDirectoryList(value);
    }
  }

  /// Why the directory didn't load, as an add-on's check would say it.
  static CatalogFault _directoryFaultOf(ExtensionFailure failure) {
    final host = Uri.parse(_directoryUrl).host;
    final (:code, :number, host: at) = switch (failure) {
      ExtensionFailed(:final ExtensionAnswerShape answered) => (
        code: catalogCodeOfShape(answered),
        number: null,
        host: host,
      ),
      ExtensionFailed(message: kStremioMalformedJson) => (
        code: CatalogFaultCode.broken,
        number: null,
        host: host,
      ),
      _ => catalogReasonOf(failure, host: host),
    };
    return CatalogFault(
      kind: CatalogErrorKind.unreachable,
      code: code,
      number: number,
      host: at,
    );
  }

  // -- Streams ----------------------------------------------------------------

  /// The links to [request]'s title from every enabled add-on that serves
  /// streams, in their order, narrowed to [only] when it is given (v2's
  /// `AddonStreamService.resolve`). It starts when it is listened to, and
  /// gives:
  /// - one event when no add-on serves streams
  ///   ([StremioStreamsGap.noStreamAddons]), or when the title has no id to
  ///   ask by ([StremioStreamsGap.noIdCandidates]);
  /// - otherwise a first snapshot, every add-on pending; one as each add-on
  ///   is over; and a last one, not loading, with
  ///   [StremioStreamsGap.noLinks] when no add-on gave a link.
  ///
  /// Then the stream closes.
  ///
  /// - **Each add-on is one walk:** one call on the `http` lane at
  ///   [priority], in a budget of 55 s, asking it by each of the title's ids
  ///   in turn until one has links; each request is given 45 s, or what is
  ///   left. At most `max(1, limit - 1)` walks, of every fan-out and every
  ///   add-on's own links together, hold the lane's slots at once, the
  ///   lane's limit read at each start; the others wait, holding none. A
  ///   person waits on its requests unless [priority] is background, and with
  ///   [forceRefresh] they skip the kept answers.
  /// - **The links** are deduplicated across add-ons, and every snapshot is
  ///   ranked with the title and year. An add-on's status counts its links
  ///   no add-on gave before it.
  /// - **For an opaque id with a title and no IMDb id**, the IMDb lookup
  ///   ([resolveImdbId]) runs after the first snapshot, at [priority], and an
  ///   id it finds is every walk's; its failure is passed over.
  /// - **Cancelling** the subscription, or [scope], cancels every walk and
  ///   request. A cancel of [scope] also closes the stream, as [close] does,
  ///   even during the IMDb lookup: no snapshot is made after it, though one
  ///   made before it and not yet delivered may still arrive, and no walk
  ///   starts after it. Once closed, the stream closes with no event.
  Stream<StremioStreamsProgress> streams(
    StremioStreamRequest request, {
    required CallScope scope,
    CallPriority priority = CallPriority.sources,
    Set<ExtensionId>? only,
    bool forceRefresh = false,
  }) => _resolver.streams(
    request,
    scope: scope,
    priority: priority,
    only: only,
    forceRefresh: forceRefresh,
  );

  /// [addon]'s own playable links for [request], best first (v2's
  /// `ownPlayableLinks`, without debrid, which stays with the player):
  /// - asked by the ids it published, with no IMDb or TMDB id, title or
  ///   year, so nothing is looked up by name;
  /// - then, when those give no playable link and the add-on did not fail,
  ///   by the IMDb or TMDB id [request] has, still with no title.
  ///
  /// Each ask is one walk, as [streams]' are, at [priority], and skips the
  /// kept answers with [forceRefresh]. A failure gives none, and [onFailed] is
  /// called then: an add-on that has none calls nothing. A cancel ends it as
  /// [ExtensionCancelled], as every call after [close] is. An add-on not
  /// active, or serving no streams, gives none, asked nothing.
  Future<List<StremioStream>> ownLinks(
    StremioAddon addon,
    StremioStreamRequest request, {
    required CallScope scope,
    CallPriority priority = CallPriority.sources,
    bool forceRefresh = false,
    void Function()? onFailed,
  }) => _resolver.ownLinks(
    addon,
    request,
    scope: scope,
    priority: priority,
    forceRefresh: forceRefresh,
    onFailed: onFailed,
  );

  /// The enabled install that described a title, by its add-on's id
  /// [addonId] (v2's `describingAddon`): of two installs of one add-on, the
  /// one at [addonUrl], normalised, whose catalog listed the title; else the
  /// first. An add-on whose manifest has no id goes by its address. Null when
  /// no enabled install is that add-on.
  StremioAddon? describingAddon({required String addonId, String? addonUrl}) =>
      _resolver.describingAddon(addonId: addonId, addonUrl: addonUrl);

  /// [describing], when it serves the streams of the title [id] of [type],
  /// the meta's stream type (v2's `ownStreamAddon`): it serves `stream`,
  /// takes [id], and has a type to ask [type] by. Null otherwise.
  StremioAddon? ownStreamAddon(
    StremioAddon? describing, {
    required String type,
    required String id,
  }) => _resolver.ownStreamAddon(describing, type: type, id: id);

  /// Drops [addon]'s kept catalogs, meta, streams and subtitles.
  void invalidate(StremioAddon addon) => _fetcher.invalidate(addon.manifestUrl);

  /// Drops every kept answer.
  void clearCache() => _fetcher.clear();

  // -- The runtime's hooks ----------------------------------------------------

  /// `critical` drops every kept answer; `background` frees nothing, as it
  /// is no sign the process is going (overview §2).
  @override
  void onMemoryPressure(MemoryPressureLevel level) {
    switch (level) {
      case MemoryPressureLevel.background:
        return;
      case MemoryPressureLevel.critical:
        _fetcher.clear();
    }
  }

  /// Holds nothing back: the scheduler's pause holds background calls.
  @override
  void pause() {}

  /// Nothing was held back.
  @override
  void resume() {}

  /// Closes the fetcher: every request in flight ends, its callers'
  /// [ExtensionCancelled], and the cache empties; a streams fan-out in flight
  /// closes, making no snapshot after it and starting no walk. Every later
  /// call is refused as [ExtensionCancelled], naming its add-on, and a later
  /// search or streams fan-out closes with no event. [registryChanged] ends.
  /// It returns at once; closing again does nothing.
  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    registryIsReady();
    // Its readers hear the end; the close waits for none of them.
    unawaited(_changes.close());
    _fetcher.close();
  }

  // -- Helpers ----------------------------------------------------------------

  /// [catalog]'s page at [addon], with [extra]: nothing there is empty. Every
  /// catalog request, a search's too, is read by the one parser, so that they
  /// share the answer kept for an address.
  Future<StremioCatalogPage> _catalogPage(
    StremioAddon addon,
    StremioCatalog catalog,
    Map<String, String> extra, {
    required Duration timeout,
    required CallScope scope,
    required CallPriority priority,
  }) async {
    final answer = await _fetcher.call(
      StremioRequest(
        addon: addon.id,
        kind: StremioAnswerKind.catalog,
        url: stremioResourceUrl(
          addon,
          resource: 'catalog',
          type: catalog.type,
          id: catalog.id,
          extra: extra,
        ),
        timeout: timeout,
        parse: parseStremioCatalogPage,
      ),
      scope: scope,
      priority: priority,
    );
    return switch (answer) {
      StremioFound(:final value) => value,
      StremioAbsent() => const StremioCatalogPage(),
    };
  }

  /// The sources of a meta for [id], the add-on at [listedBy] first (see
  /// [meta]).
  List<StremioAddon> _metaSources(String id, String? listedBy) {
    bool takes(StremioAddon addon) {
      final manifest = addon.manifest!;
      return manifest.hasResource('meta') && manifest.supportsId('meta', id);
    }

    return [
      for (final addon in _enabled)
        if (addon.manifestUrl == listedBy && takes(addon)) addon,
      for (final addon in _enabled)
        if (addon.manifestUrl != listedBy && takes(addon)) addon,
      if (_help.details &&
          id.startsWith('tt') &&
          !_enabled.any(
            (addon) =>
                identical(
                  StremioBuiltIns.of(addon),
                  StremioBuiltIns.cinemeta,
                ) &&
                addon.manifest!.hasResource('meta'),
          ))
        StremioBuiltIns.cinemeta,
    ];
  }

  /// The most searchable catalogs a search takes from one manifest (the
  /// final review's M5): a manifest can declare thousands within its 1 MiB.
  static const _searchCatalogsPerAddon = 32;

  /// [addon]'s catalogs that take a search and no other extra they require,
  /// when it serves catalogs: the first [_searchCatalogsPerAddon] of them.
  static List<StremioCatalog> _searchable(StremioAddon addon) {
    final manifest = addon.manifest;
    if (manifest == null || !manifest.hasResource('catalog')) return const [];
    final searchable = <StremioCatalog>[];
    for (final catalog in manifest.catalogs) {
      if (searchable.length >= _searchCatalogsPerAddon) break;
      if (catalog.supportsSearch && !catalog.requiresOtherExtra) {
        searchable.add(catalog);
      }
    }
    return searchable;
  }

  /// Each add-on's catalogs of [byAddon], taken round-robin: every add-on's
  /// first, in order, then every one's second, and so on.
  static List<(StremioAddon, StremioCatalog)> _roundRobin(
    List<(StremioAddon, List<StremioCatalog>)> byAddon,
  ) {
    final out = <(StremioAddon, StremioCatalog)>[];
    for (var round = 0; ; round++) {
      final before = out.length;
      for (final (addon, catalogs) in byAddon) {
        if (round < catalogs.length) out.add((addon, catalogs[round]));
      }
      if (out.length == before) return out;
    }
  }
}
