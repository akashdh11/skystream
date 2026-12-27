/// Nuvio's code store (plan 2E-3, Ruling 2E-11): each scraper's code, from
/// v2's folder and names, used in place, else fetched once and kept there.
///
/// - **Where:** `<support>/nuvio_plugins/<slug12>.<enc(id)>@<enc(version)>.js`
///   (Ruling 2C-8): one file per repository, scraper and version, so a stale
///   version never runs. The app hands the folder in.
/// - **Reads** happen off the UI isolate: a file that is there is read and
///   decoded in `Isolate.run`.
/// - **A miss** fetches the scraper's file on the `http` lane, capped at
///   [kNuvioMaxCodeBytes], and writes it to `<name>.tmp`, then renames it over
///   `<name>`, so a reader never sees half a file.
/// - **One fetch per file at a time:** callers share a fetch in flight.
/// - **A file made present without reading it** (`fetchIfMissing`,
///   Ruling 2E-64): a file that is there is left unread; a missing one is
///   fetched as a miss is, in the same flight.
/// - **Holds, prunes and removals** (Ruling 2H-16): a run holds its file
///   while it needs it on disk, and the catalog's prune and a repository's
///   removal delete files, never a held one or one being fetched. Names are
///   compared ignoring case, on every platform: two names that differ only
///   in case are one file where the disk ignores case, and files move
///   between disks.
/// - **A damaged file** is fetched again (`refetch`): deleted, then fetched,
///   in a flight of its own that a reader of the file joins.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:meta/meta.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId;
import 'package:sky_data/sky_data.dart' show ExtensionIds;
import 'package:sky_net/sky_net.dart' show isWebAddress;

import '../js/ports.dart';
import '../logging/extension_log.dart';
import '../model/extension_failure.dart';
import '../runtime/extension_worker.dart';
import '../scheduler/call.dart';
import '../scheduler/call_scope.dart';
import '../scheduler/extension_scheduler.dart';
import '../scheduler/lanes.dart';
import 'nuvio_models.dart';

/// The most a scraper's code file may hold: 4 MiB (Ruling 2E-7). The largest
/// bundle in All-in-One-Nuvio is about 1 MB; v2 had no cap.
const int kNuvioMaxCodeBytes = 4 * 1024 * 1024;

/// The name of the isolate the store last read or decoded a scraper's file
/// on, for tests: `nuvio code` when it was a worker.
@visibleForTesting
String? debugNuvioCodeDecodedOn;

/// v2's name for a scraper's code file (`NuvioCodeStore.fileNameFor`):
/// `<slug>.<enc(scraperId)>@<enc(version)>.js`, where [slug] is
/// `ExtensionIds.nuvioSlug` of the repository's address as its row stores it.
///
/// `enc` is v2's `_safeName`: `Uri.encodeComponent`, with `.` encoded as well,
/// so no path separator, query character, `@` or `..` survives into a name,
/// and no name starts with a dot.
///
/// It never throws. A lone surrogate is encoded as U+FFFD (`%EF%BF%BD`), as
/// v2's was, so ids that differ only there share a file, as they did in v2.
String nuvioCodeFileName(String slug, String scraperId, String version) =>
    '$slug.${_safeName(scraperId)}@${_safeName(version)}.js';

String _safeName(String value) =>
    Uri.encodeComponent(value).replaceAll('.', '%2E');

/// The name of [scraper]'s code file: [nuvioCodeFileName] of its id's slug
/// (`ExtensionIds.nuvioParts`, the address as its row stores it), its
/// scraper id and its version. Entries of one manifest that share an id and
/// a version share it, as variants for two platforms do (Ruling 2E-23).
///
/// It is the one rule a scraper's file is named by: the code store's files,
/// holds and prune, and `pickNuvioScrapers`' case clash all go by it
/// (Ruling 2H-16), so the three cannot drift apart.
String nuvioScraperFileName(NuvioScraper scraper) => nuvioCodeFileName(
  ExtensionIds.nuvioParts(scraper.id).slug,
  scraper.scraperId,
  scraper.version,
);

/// [name], a code file's, as Nuvio compares file names: in lower case, on
/// every platform (Ruling 2H-16). Two names that differ only in case are one
/// file where the disk ignores case, and files move between disks.
///
/// It is the one fold: the code store's holds, prune and removal, and
/// `pickNuvioScrapers`' case clash all compare names by it.
String nuvioCaselessName(String name) => name.toLowerCase();

/// The scrapers' code, on disk under [folder], fetched when missing.
final class NuvioCodeStore {
  /// A store over [folder] (`<support>/nuvio_plugins`), which is made on the
  /// first write. Fetches go through [http], as calls on [scheduler]'s `http`
  /// lane. A file that cannot be read or written is logged to [log], by the
  /// scraper's label.
  NuvioCodeStore(
    this.folder, {
    required this._http,
    required this._scheduler,
    this._log,
  });

  /// v2's folder, `<support>/nuvio_plugins`.
  final Directory folder;

  final ExtensionHttp _http;
  final ExtensionScheduler _scheduler;
  final ExtensionLog? _log;

  /// The flights in progress, by file name and priority.
  final Map<(String, CallPriority), _Flight> _flights = {};

  /// How many flights of each file are under way, by its name ignoring
  /// case ([nuvioCaselessName]): every one not ended, a flight whose place in
  /// [_flights] a refetch took among them.
  final Map<String, int> _flying = {};

  /// How many holds each file has, by its name ignoring case ([hold]).
  final Map<String, int> _holds = {};

  /// The name of [scraper]'s code file in [folder]: [nuvioScraperFileName],
  /// the one rule. Entries of one manifest that share an id and a version
  /// share it, as variants for two platforms do (Ruling 2E-23).
  String fileNameOf(NuvioScraper scraper) => nuvioScraperFileName(scraper);

  /// Holds [scraper]'s code file until the function answered is called:
  /// while held, [prune] and [deleteRepository] leave the file, and its
  /// temporary one, where they are (Ruling 2H-16). A run holds its file from
  /// before its fetch to after its read, so a pass that drops the scraper
  /// meanwhile cannot take the file from under it.
  ///
  /// Holds count per file, by its name ignoring case, so a hold of one
  /// spelling holds a file of another that a disk which ignores case keeps
  /// as the same. Each hold is let go of once: a second call of its function
  /// does nothing.
  void Function() hold(NuvioScraper scraper) {
    final name = nuvioCaselessName(fileNameOf(scraper));
    _holds[name] = (_holds[name] ?? 0) + 1;
    var held = true;
    return () {
      if (!held) return;
      held = false;
      _countDown(_holds, name);
    };
  }

  /// Deletes each code file, `*.js`, and each temporary file, `*.tmp`, in
  /// [folder] that no name in [keep] names, ignoring case, and answers how
  /// many went (Ruling 2H-16). A temporary file is a fetch's, named by the
  /// file it is written for, which [keep] never keeps: one is deleted
  /// unless its fetch is under way.
  ///
  /// It leaves a file alone, with its temporary file, while it is held
  /// ([hold]) or a fetch of it is under way, reading both just before each
  /// delete. It deletes nothing else: no other file, no folder, no link. It
  /// never throws: a folder that cannot be listed, or a file that cannot be
  /// deleted, is logged by the error's type and left for the next prune.
  Future<int> prune(Set<String> keep) {
    final kept = {for (final name in keep) nuvioCaselessName(name)};
    return _sweep(
      (name, {required temporary}) => temporary || !kept.contains(name),
    );
  }

  /// Deletes the files of the repository whose slug is [slug]: each code
  /// and temporary file in [folder] whose name starts with `<slug>.`,
  /// ignoring case, but one that is held or being fetched, as [prune] leaves
  /// them. A repository's removal calls it (Ruling 2H-11). It never throws.
  Future<void> deleteRepository(String slug) async {
    final prefix = nuvioCaselessName('$slug.');
    await _sweep((name, {required temporary}) => name.startsWith(prefix));
  }

  /// [scraper]'s code fetched again, for a file whose load failed
  /// (Ruling 2H-16): the file is deleted, then fetched as a miss is, one
  /// call on the `http` lane at [priority], and written as [codeFor] writes
  /// it.
  ///
  /// It runs in a flight of its own, which a [codeFor] of the file joins at
  /// its priority or a more urgent one, before any other flight, so no
  /// reader gets the file it replaces; and so do a second refetch, and a
  /// [fetchIfMissing] that finds the file gone. A refetch never joins a
  /// flight that is not a refetch: that one may be reading the old file. It
  /// fails as [codeFor] does, and [scope]'s cancel ends its wait at once as
  /// [ExtensionCancelled]; a scope cancelled already deletes nothing.
  Future<String> refetch(
    NuvioScraper scraper, {
    required CallScope scope,
    CallPriority priority = CallPriority.sources,
  }) async {
    final owner = scraper.id;
    if (scope.isCancelled) throw ExtensionCancelled(owner);
    final name = fileNameOf(scraper);
    final flight =
        _joinable(name, priority, afresh: true) ??
        _start(name, priority, scraper, afresh: true);
    return _join(flight, owner, scope);
  }

  /// [scraper]'s code: its file when it is there and not blank, else its
  /// [NuvioScraper.codeUrl] fetched.
  ///
  /// **The fetch** is one call on the `http` lane at [priority], with a 25 s
  /// timeout: a GET with no headers, read up to [kNuvioMaxCodeBytes]. A 200
  /// whose body, decoded as UTF-8 as v2's client decoded it (malformed bytes
  /// allowed), is not blank is the code: it is written to `<name>.tmp`, then
  /// renamed over the file, and answered. A write that fails is logged, and
  /// the code still answers.
  ///
  /// **Flights.** A caller joins the flight of its file at its own priority
  /// or a more urgent one, never a less urgent one: a person's run never
  /// waits behind a background fetch, or while the scheduler is paused
  /// (Ruling 2G-22). Every caller holds no slot of its own, and [scope] ends
  /// its own wait at once, as [ExtensionCancelled]. When the last caller has
  /// gone, the flight's own scope ends its call and its request. Flights of
  /// one file at two priorities take turns on the scheduler (an exclusive
  /// key), and the later one reads the file the first one wrote: one request
  /// per file.
  ///
  /// **Failures** are typed: a scraper whose code address is not http(s) is
  /// `ExtensionFailed('the scraper has no usable file name')`, before
  /// anything is sent; a failure of the port, its cap included, is
  /// [ExtensionNetworkFailed]; any status but 200 is
  /// [ExtensionHttpFailed], of the host it ended on;
  /// a blank body is `ExtensionFailed('the scraper file is empty')`. Each
  /// names [scraper]'s id.
  Future<String> codeFor(
    NuvioScraper scraper, {
    required CallScope scope,
    CallPriority priority = CallPriority.sources,
  }) async {
    final owner = scraper.id;
    if (scope.isCancelled) throw ExtensionCancelled(owner);
    final name = fileNameOf(scraper);
    final flight = _joinable(name, priority) ?? _start(name, priority, scraper);
    return _join(flight, owner, scope);
  }

  /// Makes sure [scraper]'s code file is kept, without reading it into
  /// memory (Ruling 2E-64): a file that is there, not empty, is left as it
  /// is, unread; one that is missing or empty is fetched as [codeFor] fetches
  /// it, joining the file's flight, and its text is not held. The runtime
  /// calls it before its gate, so that a slow code host holds no place and a
  /// fan-out's waiting runs hold no code, then [codeFor] past it.
  ///
  /// It fails as [codeFor] does, and [scope]'s cancel ends its wait at once
  /// as [ExtensionCancelled].
  Future<void> fetchIfMissing(
    NuvioScraper scraper, {
    required CallScope scope,
    CallPriority priority = CallPriority.sources,
  }) async {
    final owner = scraper.id;
    if (scope.isCancelled) throw ExtensionCancelled(owner);
    final name = fileNameOf(scraper);
    if (await _isKept('${folder.path}/$name')) return;
    if (scope.isCancelled) throw ExtensionCancelled(owner);
    final flight = _joinable(name, priority) ?? _start(name, priority, scraper);
    // The code comes back, and is let go of here.
    await _join(flight, owner, scope);
  }

  /// Whether the file at [path] is there and not empty: one look at it,
  /// reading none of it. It never throws.
  static Future<bool> _isKept(String path) async {
    try {
      final stat = await File(path).stat();
      return stat.type == FileSystemEntityType.file && stat.size > 0;
    } on Object {
      return false;
    }
  }

  /// The flight of [name] a caller at [priority] joins: one of its priority
  /// or a more urgent one, a refetch's before any other, the most urgent
  /// first. With [afresh], only a refetch's: any other may be reading the
  /// file a refetch replaces.
  _Flight? _joinable(
    String name,
    CallPriority priority, {
    bool afresh = false,
  }) {
    _Flight? found;
    for (final urgency in CallPriority.values) {
      if (urgency.index > priority.index) break;
      final flight = _flights[(name, urgency)];
      if (flight == null) continue;
      if (flight.afresh) return flight;
      if (!afresh) found ??= flight;
    }
    return found;
  }

  /// A flight that loads [scraper]'s file, [name], at [priority]; with
  /// [afresh], a refetch's, which deletes the file first and takes the
  /// place of a flight of the file at [priority], left to its callers.
  _Flight _start(
    String name,
    CallPriority priority,
    NuvioScraper scraper, {
    bool afresh = false,
  }) {
    final flight = _Flight((name, priority), afresh: afresh);
    _flights[flight.key] = flight;
    final caseless = nuvioCaselessName(name);
    _flying[caseless] = (_flying[caseless] ?? 0) + 1;
    unawaited(
      Future.sync(
        () => _load(name, priority, scraper, flight.scope, afresh: afresh),
      ).then(
        (code) => _land(flight, code),
        onError: (Object error) => _fail(flight, _failureOf(error, scraper.id)),
      ),
    );
    return flight;
  }

  /// [scraper]'s code: its file when it is there, else a call on the `http`
  /// lane that fetches it, under [scope], the flight's own. With [afresh] the
  /// file is deleted first, and fetched: a file the call finds when its turn
  /// comes was written since, by another flight of it, and is read instead,
  /// unless the delete failed.
  Future<String> _load(
    String name,
    CallPriority priority,
    NuvioScraper scraper,
    CallScope scope, {
    required bool afresh,
  }) async {
    final owner = scraper.id;
    final path = '${folder.path}/$name';
    // Whether a file at [path] is one written since the load began: then a
    // call that waited for its turn may read it.
    var reread = true;
    if (afresh) {
      reread = await _delete(File(path), owner);
    } else {
      final kept = await _read(path, owner);
      if (kept != null) return kept;
    }
    if (scope.isCancelled) throw ExtensionCancelled(owner);
    if (!isWebAddress(scraper.codeUrl)) {
      throw ExtensionFailed(owner, _noFileName, isOurs: true);
    }
    return _scheduler.run(
      ExtensionCall<String>(
        extension: owner,
        lane: ExtensionLane.http,
        priority: priority,
        timeout: _fetchTimeout,
        scope: scope,
        exclusiveKey: (_keyTag, name),
        run: (context) => _fetch(scraper, path, context.scope, reread: reread),
      ),
    );
  }

  /// The call's run: [scraper]'s file at [path] fetched and kept. With
  /// [reread], a file there is read instead.
  Future<String> _fetch(
    NuvioScraper scraper,
    String path,
    CallScope scope, {
    required bool reread,
  }) async {
    final owner = scraper.id;
    // A flight of this file at another priority may have written it while
    // this call waited for its turn.
    if (reread) {
      final kept = await _read(path, owner);
      if (kept != null) return kept;
    }
    if (scope.isCancelled) throw ExtensionCancelled(owner);
    final ExtensionHttpResponse response;
    try {
      response = await _http.send(
        ExtensionHttpRequest(
          method: 'GET',
          url: scraper.codeUrl,
          headers: const {},
          maxBytes: kNuvioMaxCodeBytes,
          timeout: _fetchTimeout,
        ),
        scope: scope,
      );
    } on ExtensionHttpException catch (error) {
      throw ExtensionNetworkFailed(owner, error.message);
    }
    // Nobody waits on it any more: it is read no further.
    if (scope.isCancelled) throw ExtensionCancelled(owner);
    final status = response.statusCode;
    if (status != 200) {
      throw ExtensionHttpFailed(owner, status, response.finalUrl.host);
    }
    final _Decoded stored;
    try {
      stored = await _storeAway(response.body, path);
    } on Object catch (error) {
      // The worker never ran, or its answer could not come back.
      throw ExtensionFailed(
        owner,
        'the scraper file could not be read (${error.runtimeType})',
        isOurs: true,
      );
    }
    debugNuvioCodeDecodedOn = stored.isolate;
    final code = stored.code;
    if (code == null) throw ExtensionFailed(owner, _empty, isOurs: true);
    if (stored.error case final error?) {
      _warn('${owner.label}: its code file could not be saved ($error)');
    }
    return code;
  }

  /// The code in the file at [path], or null when there is none, it is
  /// blank, or it cannot be read (logged). A file that is there is read and
  /// decoded in a worker.
  Future<String?> _read(String path, ExtensionId owner) async {
    try {
      if (!await File(path).exists()) return null;
      final read = await _readAway(path);
      debugNuvioCodeDecodedOn = read.isolate;
      if (read.error case final error?) {
        _warn('${owner.label}: its code file could not be read ($error)');
      }
      return read.code;
    } on Object catch (error) {
      _warn(
        '${owner.label}: its code file could not be read '
        '(${error.runtimeType})',
      );
      return null;
    }
  }

  /// Joins [flight] for a caller of [owner], whose wait [scope] ends.
  Future<String> _join(_Flight flight, ExtensionId owner, CallScope scope) {
    // The caller's own scope, detached once it is answered, so that [scope]
    // keeps nothing of a flight that is over.
    final joiner = _Joiner(owner, CallScope(parent: scope));
    flight.joiners.add(joiner);
    unawaited(joiner.scope.whenCancelled.then((_) => _leave(flight, joiner)));
    return joiner.done.future;
  }

  /// Ends [joiner]'s wait as cancelled. The last caller to go ends the
  /// flight, and its call.
  void _leave(_Flight flight, _Joiner joiner) {
    if (!flight.joiners.remove(joiner)) return;
    joiner.fail(ExtensionCancelled(joiner.owner));
    if (flight.joiners.isEmpty && !flight.ended) {
      _end(flight);
      flight.scope.cancel();
    }
  }

  /// Ends [flight] with [code], given to every caller.
  void _land(_Flight flight, String code) {
    if (flight.ended) return;
    _end(flight);
    for (final joiner in flight.takeJoiners()) {
      if (joiner.scope.isCancelled) {
        joiner.fail(ExtensionCancelled(joiner.owner));
      } else {
        joiner.answer(code);
      }
    }
  }

  /// Ends [flight] with [failure], given to every caller.
  void _fail(_Flight flight, ExtensionFailure failure) {
    if (flight.ended) return;
    _end(flight);
    for (final joiner in flight.takeJoiners()) {
      joiner.fail(
        joiner.scope.isCancelled ? ExtensionCancelled(joiner.owner) : failure,
      );
    }
  }

  /// Marks [flight] ended and takes it out of the flights, before any caller
  /// is answered: a caller from then on starts a flight of its own.
  void _end(_Flight flight) {
    flight.ended = true;
    if (identical(_flights[flight.key], flight)) _flights.remove(flight.key);
    _countDown(_flying, nuvioCaselessName(flight.key.$1));
  }

  /// Deletes the files in [folder] that [doomed] names, by their names
  /// ignoring case, a temporary one by the name of the file it is written
  /// for, and answers how many went: [prune]'s and [deleteRepository]'s
  /// sweep. A code file is a `*.js`, a temporary one a `*.tmp`; nothing else
  /// is touched. A file that is held, or being fetched, is left, read just
  /// before its delete: a hold taken while the folder was read keeps its
  /// file. It never throws.
  Future<int> _sweep(
    bool Function(String name, {required bool temporary}) doomed,
  ) async {
    final List<FileSystemEntity> entries;
    try {
      if (!await folder.exists()) return 0;
      entries = await folder.list(followLinks: false).toList();
    } on Object catch (error) {
      _warn('the code folder could not be read (${error.runtimeType})');
      return 0;
    }
    var deleted = 0;
    for (final entry in entries) {
      if (entry is! File) continue;
      final whole = nuvioCaselessName(entry.uri.pathSegments.last);
      final temporary = whole.endsWith(_temporarySuffix);
      if (!temporary && !whole.endsWith('.js')) continue;
      final name = temporary
          ? whole.substring(0, whole.length - _temporarySuffix.length)
          : whole;
      if (_holds.containsKey(name) || _flying.containsKey(name)) continue;
      if (!doomed(name, temporary: temporary)) continue;
      try {
        await entry.delete();
        deleted++;
      } on PathNotFoundException {
        // Gone already: nothing to do.
      } on Object catch (error) {
        _warn('a code file could not be deleted (${error.runtimeType})');
      }
    }
    return deleted;
  }

  /// Deletes [file], [owner]'s, and answers whether it is gone: deleted, or
  /// never there. A delete that fails is logged by the error's type, and
  /// answers false.
  Future<bool> _delete(File file, ExtensionId owner) async {
    try {
      await file.delete();
      return true;
    } on PathNotFoundException {
      return true;
    } on Object catch (error) {
      _warn(
        '${owner.label}: its code file could not be deleted '
        '(${error.runtimeType})',
      );
      return false;
    }
  }

  /// Takes one off [name]'s count in [counts], and the name out at none.
  static void _countDown(Map<String, int> counts, String name) {
    final left = (counts[name] ?? 0) - 1;
    if (left > 0) {
      counts[name] = left;
    } else {
      counts.remove(name);
    }
  }

  /// Writes [line] to the log as a warning. A log that throws does no harm.
  void _warn(String line) {
    try {
      _log?.call(line, warning: true);
    } on Object {
      // The code is answered all the same.
    }
  }

  /// [error] as a failure: itself when it is one, else its text, as the
  /// scheduler turns a call's other errors into one.
  static ExtensionFailure _failureOf(Object error, ExtensionId owner) {
    if (error is ExtensionFailure) return error;
    String text;
    try {
      text = '$error';
    } on Object {
      text = Error.safeToString(error);
    }
    return ExtensionFailed(owner, text, isOurs: true);
  }

  /// v2's receive timeout for a code download, for the call and the request.
  static const _fetchTimeout = Duration(seconds: 25);

  /// What the exclusive keys of this store's calls start with.
  static const _keyTag = 'nuvio code';
}

const _noFileName = 'the scraper has no usable file name';
const _empty = 'the scraper file is empty';

/// What a temporary file's name ends with, after the name of the file it is
/// written for.
const _temporarySuffix = '.tmp';

/// The name of the worker isolates that read and decode the files.
const _isolateName = 'nuvio code';

/// One shared load of a file, and the callers waiting on it.
final class _Flight {
  _Flight(this.key, {required this.afresh});

  final (String, CallPriority) key;

  /// Whether it is a refetch's: the file deleted first, and fetched.
  final bool afresh;

  /// The flight's own scope, never a caller's: cancelled when its last
  /// caller goes.
  final CallScope scope = CallScope();

  final Set<_Joiner> joiners = {};
  bool ended = false;

  /// Every caller, taken out of the flight.
  List<_Joiner> takeJoiners() {
    final all = [...joiners];
    joiners.clear();
    return all;
  }
}

/// One caller waiting on a flight.
final class _Joiner {
  _Joiner(this.owner, this.scope);

  final ExtensionId owner;

  /// The caller's own scope, a child of its scope.
  final CallScope scope;

  final Completer<String> done = Completer<String>();

  void answer(String code) {
    scope.detach();
    if (!done.isCompleted) done.complete(code);
  }

  void fail(ExtensionFailure failure) {
    scope.detach();
    if (!done.isCompleted) done.completeError(failure);
  }
}

/// What a worker made of a file: its code, null when blank; the error's type
/// when a read or a write failed; and the isolate it ran on. It crosses back
/// by `Isolate.exit`, so the code is not copied.
typedef _Decoded = ({String? code, String? error, String? isolate});

/// Reads and decodes the file at [path] in a worker. The closure captures
/// only [path]: one made inside a method can share its context with that
/// method's other closures, and then cannot be sent.
Future<_Decoded> _readAway(String path) =>
    runExtensionWorker(() => _readFile(path), debugName: _isolateName);

/// The code in the file at [path]. It never throws.
_Decoded _readFile(String path) {
  final isolate = Isolate.current.debugName;
  try {
    final code = utf8.decode(
      File(path).readAsBytesSync(),
      allowMalformed: true,
    );
    return (
      code: code.trim().isEmpty ? null : code,
      error: null,
      isolate: isolate,
    );
  } on Object catch (error) {
    return (code: null, error: '${error.runtimeType}', isolate: isolate);
  }
}

/// Decodes [body] and, when it is not blank, writes it as the file at [path],
/// in a worker. The body crosses as the port gave it, without a copy.
Future<_Decoded> _storeAway(TransferableTypedData body, String path) =>
    runExtensionWorker(() => _storeFile(body, path), debugName: _isolateName);

/// The code in [body], written as the file at [path] when it is not blank:
/// to `<path>.tmp`, flushed, then renamed over [path], making the folder
/// first. A write that fails takes its temporary file away, and answers the
/// code with the error's type.
_Decoded _storeFile(TransferableTypedData body, String path) {
  final isolate = Isolate.current.debugName;
  final bytes = body.materialize().asUint8List();
  final code = utf8.decode(bytes, allowMalformed: true);
  if (code.trim().isEmpty) return (code: null, error: null, isolate: isolate);
  final temporary = File('$path$_temporarySuffix');
  try {
    temporary.parent.createSync(recursive: true);
    temporary.writeAsBytesSync(bytes, flush: true);
    temporary.renameSync(path);
    return (code: code, error: null, isolate: isolate);
  } on Object catch (error) {
    try {
      // Only a file: a folder in the way is not the store's to delete.
      if (temporary.existsSync()) temporary.deleteSync();
    } on Object {
      // Nothing more to do: the next write replaces it.
    }
    return (code: code, error: '${error.runtimeType}', isolate: isolate);
  }
}
