// What the catalog tests share (plan 2H-2; 2H-3 to 2H-8 build on it):
// - an in-memory database with the four extension stores, and a second one
//   under a catalog store, which a test can close so that a commit fails at
//   its write;
// - a fake of the app's HTTP port that answers by full address, holds what a
//   test holds, and keeps every request it is sent;
// - a real LaneScheduler that keeps every call it is given;
// - a fake clearance that keeps every page check it is asked;
// - a temporary folder, deleted after the test.
//
// The fake port reads every body with the real readCappedBody, as the app's
// port does, cut at its cap when the request says so, so its head, its cut
// and its refusal past a cap are the app's. Hosts are synthetic (`*.test`).

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_extensions/src/catalog/catalog_build_gate.dart';

/// The headers of a JSON answer.
const jsonHeaders = {
  'content-type': ['application/json; charset=utf-8'],
};

/// The headers of an HTML page.
const htmlHeaders = {
  'content-type': ['text/html; charset=utf-8'],
};

/// The text the app's port fails a cancelled request with
/// (`AppExtensionHttp`), which the fake port uses too.
const cancelledText = 'the request was cancelled';

/// A rig, closed after the test ([CatalogRig.close]). The `http` lane runs
/// [laneLimit] calls at once. Its stores are over [db] when it is given,
/// another rig's, so a test has one database; else over one of its own.
CatalogRig catalogRig({int laneLimit = 4, AppDatabase? db}) {
  final rig = CatalogRig(laneLimit: laneLimit, db: db);
  addTearDown(rig.close);
  return rig;
}

/// The stores, fakes and folder a catalog test runs over, and a fetcher over
/// them.
final class CatalogRig {
  /// A rig whose stores are over [db] when it is given, which its giver
  /// closes, else over a database of its own, which [close] closes.
  ///
  /// [db] is had before [otherDb] is opened: a database opened while
  /// another is open is warned of, unless it is opened beside it
  /// ([_beside]), as [otherDb] is.
  CatalogRig({int laneLimit = 4, AppDatabase? db})
    : scheduler = RecordingScheduler(laneLimit: laneLimit),
      db = db ?? AppDatabase.memory(),
      _ownsDb = db == null,
      otherDb = _beside(AppDatabase.memory);

  /// The database the stores are over.
  final AppDatabase db;

  /// Whether [db] is the rig's own, for [close] to close.
  final bool _ownsDb;

  late final ExtensionRepositoryStore repositories = ExtensionRepositoryStore(
    db,
  );
  late final ExtensionPluginStore plugins = ExtensionPluginStore(db);
  late final ExtensionFailureStore failures = ExtensionFailureStore(db);
  late final ExtensionCatalogStore writes = ExtensionCatalogStore(db);

  /// A second database, for a write that fails: [otherWrites] writes to it,
  /// and [closeOther] closes it.
  final AppDatabase otherDb;

  /// A catalog store over [otherDb].
  late final ExtensionCatalogStore otherWrites = ExtensionCatalogStore(otherDb);

  /// The app's HTTP port, faked.
  final FakeCatalogHttp http = FakeCatalogHttp();

  /// The scheduler, keeping every call it is given.
  final RecordingScheduler scheduler;

  /// The shared clearance, faked.
  final FakeCatalogClearance clearance = FakeCatalogClearance();

  /// The temporary folder, deleted after the test.
  final Directory root = Directory.systemTemp.createTempSync('sky_catalog_');

  /// A fetcher over the fakes.
  late final CatalogFetcher fetcher = CatalogFetcher(
    http: http,
    scheduler: scheduler,
    clearance: clearance,
  );

  /// Closes [otherDb], so that every write to it fails from then on.
  ///
  /// It is read once first: drift's close of a database that was never
  /// opened does nothing, and the next use would then open it.
  Future<void> closeOther() async {
    await ExtensionRepositoryStore(otherDb).list(ExtensionSystem.skystream);
    await otherDb.close();
  }

  /// The folder at [path] under [root], made with [files] in it, each by its
  /// name and text.
  Directory folder(String path, [Map<String, String> files = const {}]) {
    final made = Directory('${root.path}/$path')..createSync(recursive: true);
    for (final MapEntry(key: name, value: text) in files.entries) {
      File('${made.path}/$name').writeAsStringSync(text);
    }
    return made;
  }

  /// The file at [path] under [root], made with [text], its folder too.
  File file(String path, String text) => File('${root.path}/$path')
    ..parent.createSync(recursive: true)
    ..writeAsStringSync(text);

  /// Closes the scheduler and both databases, [db] only when it is the rig's
  /// own, and deletes [root]. Closing again does no harm.
  Future<void> close() async {
    await scheduler.close();
    if (_ownsDb) await db.close();
    await otherDb.close();
    if (root.existsSync()) root.deleteSync(recursive: true);
  }
}

/// The files under [folder], each by its path from [folder] and its text;
/// empty when [folder] is not there.
Map<String, String> filesIn(Directory folder) {
  if (!folder.existsSync()) return const {};
  final start = folder.path.length + 1;
  return {
    for (final entity in folder.listSync(recursive: true))
      if (entity is File)
        entity.path.substring(start).replaceAll(r'\', '/'): entity
            .readAsStringSync(),
  };
}

/// The names of what is in [folder], sorted.
List<String> namesIn(Directory folder) => [
  for (final entity in folder.listSync())
    entity.uri.pathSegments.lastWhere((segment) => segment.isNotEmpty),
]..sort();

/// [open]'s database, opened beside another without drift's warning. A test
/// of sky_data switches the warning off with drift's own option, which this
/// package, having no drift dependency, cannot name: so the warning, which
/// drift prints while the database is made, is let go of here.
AppDatabase _beside(AppDatabase Function() open) => runZoned(
  open,
  zoneSpecification: ZoneSpecification(print: (_, _, _, _) {}),
);

/// What [FakeCatalogHttp] answers one request with: a status, headers and a
/// body.
final class FakeAnswer {
  FakeAnswer({
    this.status = 200,
    this.headers = const {},
    List<int> body = const [],
    this.finalUrl,
    this.declaredLength,
  }) : body = body is Uint8List ? body : Uint8List.fromList(body);

  /// [text] as UTF-8, with [headers] as given: none by default.
  factory FakeAnswer.text(
    String text, {
    int status = 200,
    Map<String, List<String>> headers = const {},
    Uri? finalUrl,
  }) => FakeAnswer(
    status: status,
    headers: headers,
    body: utf8.encode(text),
    finalUrl: finalUrl,
  );

  /// [json] encoded as JSON, with a JSON content type unless [headers] say
  /// otherwise.
  factory FakeAnswer.json(
    Object? json, {
    int status = 200,
    Map<String, List<String>> headers = jsonHeaders,
  }) => FakeAnswer.text(jsonEncode(json), status: status, headers: headers);

  final int status;

  /// Every value of each header, by name.
  final Map<String, List<String>> headers;

  /// The body's bytes, all of them: the port reads them under the request's
  /// cap.
  final Uint8List body;

  /// Where the request ended, after its redirects: the request's own address
  /// when null.
  final Uri? finalUrl;

  /// The body's length as the answer declares it (`Content-Length`), or null.
  final int? declaredLength;
}

/// One request [FakeCatalogHttp] was sent, and what became of it.
final class FakeSent {
  FakeSent(this.request, this.scope);

  /// The request as the code under test sent it.
  final ExtensionHttpRequest request;

  /// The scope it was sent with.
  final CallScope scope;

  /// Whether its scope was cancelled before its answer came, or when it was
  /// sent.
  bool cancelled = false;

  /// Whether its body was cut at its cap, the request ended there as the
  /// app's port ends it.
  bool cut = false;

  /// Whether it was answered with a response.
  bool answered = false;
}

/// How [FakeCatalogHttp] answers a request to one address: at once, or with
/// a future. A throw is the port's failure.
typedef FakeRoute = FutureOr<FakeAnswer> Function(ExtensionHttpRequest request);

/// A request to an address held until [release] completes, and whether one
/// has reached it.
final class FakeHold {
  /// Completing it answers the held requests.
  final Completer<FakeAnswer> release = Completer<FakeAnswer>();

  final Completer<void> _reached = Completer<void>();

  /// Completes when the first request reaches the hold.
  Future<void> get reached => _reached.future;
}

/// The app's HTTP port, faked.
///
/// - It answers by a request's full address, query included. An address with
///   no route answers 404 with no body.
/// - It reads each body with the real [readCappedBody], under the request's
///   `maxBytes`, cut there when the request is `cutAtCap`.
/// - A request whose scope is cancelled before its answer comes fails as the
///   app's does on its cancel ([cancelledText]).
/// - It keeps every request it is sent ([sent]).
final class FakeCatalogHttp implements ExtensionHttp {
  /// Every request sent, in order.
  final sent = <FakeSent>[];

  final _routes = <String, FakeRoute>{};

  /// The requests sent, in order.
  List<ExtensionHttpRequest> get requests => [
    for (final one in sent) one.request,
  ];

  /// The requests sent to [url], in order.
  List<FakeSent> sentTo(Uri url) => [
    for (final one in sent)
      if (one.request.url == url) one,
  ];

  /// Answers every request to [url] with what [route] gives it.
  void route(Uri url, FakeRoute route) => _routes['$url'] = route;

  /// Answers every request to [url] with [answer].
  void answer(Uri url, FakeAnswer answer) => route(url, (_) => answer);

  /// Holds every request to [url] until the hold is released.
  FakeHold hold(Uri url) {
    final hold = FakeHold();
    route(url, (_) {
      if (!hold._reached.isCompleted) hold._reached.complete();
      return hold.release.future;
    });
    return hold;
  }

  @override
  Future<ExtensionHttpResponse> send(
    ExtensionHttpRequest request, {
    required CallScope scope,
  }) async {
    final one = FakeSent(request, scope);
    sent.add(one);
    if (scope.isCancelled) {
      one.cancelled = true;
      throw const ExtensionHttpException(cancelledText);
    }
    final route = _routes['${request.url}'];
    final pending = Future<FakeAnswer>.sync(
      () => route == null ? FakeAnswer(status: 404) : route(request),
    );
    // A scope for this request alone, as the app's port makes one.
    final watch = CallScope(parent: scope);
    final FakeAnswer? answer;
    try {
      answer = await Future.any<FakeAnswer?>([
        pending,
        watch.whenCancelled.then((_) => null),
      ]);
    } finally {
      watch.detach();
    }
    if (answer == null || scope.isCancelled) {
      one.cancelled = true;
      throw const ExtensionHttpException(cancelledText);
    }
    const chunk = 64 * 1024;
    final body = answer.body;
    final capped = await readCappedBody(
      Stream.fromIterable([
        for (var at = 0; at < body.length; at += chunk)
          Uint8List.sublistView(body, at, min(at + chunk, body.length)),
      ]),
      maxBytes: request.maxBytes,
      declaredLength: answer.declaredLength,
      cut: request.cutAtCap,
    );
    one
      ..answered = true
      ..cut = capped.truncated;
    return ExtensionHttpResponse(
      statusCode: answer.status,
      headers: answer.headers,
      finalUrl: answer.finalUrl ?? request.url,
      body: capped.body,
      head: capped.head,
      truncated: capped.truncated,
    );
  }
}

/// One page check [FakeCatalogClearance] was asked.
typedef FakePageCheck = ({
  Uri url,
  int statusCode,
  String body,
  Map<String, List<String>> headers,
  bool personWaiting,
  bool Function()? stillWaiting,
  String? checkSource,
});

/// The shared clearance, faked: it holds no cookies, solves no captcha, and
/// answers each page check with [clears], or, while [hold] is set, when the
/// test completes it.
final class FakeCatalogClearance implements ClearanceAccess {
  /// What [clearPageCheck] answers: false unless a test sets it.
  bool clears = false;

  /// When set, [clearPageCheck] answers what this completes with.
  Completer<bool>? hold;

  /// Every page check asked, in order.
  final pageChecks = <FakePageCheck>[];

  final Completer<void> _asked = Completer<void>();

  /// Completes when the first page check is asked.
  Future<void> get asked => _asked.future;

  @override
  Map<String, String> withClearance(Uri url, Map<String, String> headers) =>
      headers;

  @override
  Future<bool> clearPageCheck(
    Uri url,
    int statusCode,
    String body, {
    Map<String, List<String>> headers = const {},
    bool personWaiting = false,
    bool Function()? stillWaiting,
    String? checkSource,
  }) async {
    pageChecks.add((
      url: url,
      statusCode: statusCode,
      body: body,
      headers: headers,
      personWaiting: personWaiting,
      stillWaiting: stillWaiting,
      checkSource: checkSource,
    ));
    if (!_asked.isCompleted) _asked.complete();
    final hold = this.hold;
    return hold == null ? clears : hold.future;
  }

  @override
  Future<String?> solveCaptcha(
    String siteKey,
    Uri page, {
    required bool personWaiting,
    bool Function()? stillWaiting,
    String? checkSource,
  }) async => null;

  @override
  Future<SiteClearance?> solveSite(
    Uri url, {
    required bool personWaiting,
    bool Function()? stillWaiting,
    String? checkSource,
  }) async => null;
}

/// A [LaneScheduler] that keeps every call it is given. Its `http` lane runs
/// [laneLimit] calls at once; the other lanes, 1.
final class RecordingScheduler implements ExtensionScheduler {
  RecordingScheduler({int laneLimit = 4})
    : _inner = LaneScheduler(
        limits: LaneLimits(js: 1, cloudstream: 1, http: laneLimit),
      );

  final LaneScheduler _inner;

  /// Every call given, in order.
  final calls = <ExtensionCall<Object?>>[];

  @override
  Future<T> run<T>(ExtensionCall<T> call) {
    calls.add(call);
    return _inner.run(call);
  }

  @override
  Stream<CallResult<T>> runAll<T>(Iterable<ExtensionCall<T>> calls) {
    final all = calls.toList();
    this.calls.addAll(all);
    return _inner.runAll(all);
  }

  @override
  void resize(LaneLimits limits) => _inner.resize(limits);

  @override
  SchedulerStats get stats => _inner.stats;

  @override
  void pause() => _inner.pause();

  @override
  void resume() => _inner.resume();

  /// Closes the scheduler underneath. Closing again does no harm.
  Future<void> close() => _inner.close();
}

/// Runs [build] while another build holds the app's one gate, and expects it
/// to wait there, with no worker of its own out; then opens the gate, and
/// answers what [build] did. Its first wait for the gate is the one watched.
Future<T> expectBuiltInsideGate<T>(Future<T> Function() build) async {
  final hold = Completer<void>();
  void open() {
    if (!hold.isCompleted) hold.complete();
  }

  addTearDown(open);
  final held = catalogBuildGate.run(() => hold.future);
  var ended = false;
  final built = build().whenComplete(() => ended = true);
  for (var i = 0; i < 2000 && !ended && catalogBuildGate.waiting == 0; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
  expect(ended, isFalse, reason: 'it never asked for the gate');
  expect(catalogBuildGate.waiting, 1);
  expect(debugExtensionWorkersOut, 0);
  open();
  await held;
  return built;
}

/// A repository store that watches how the listings are read: [read] holds
/// the address of each row read with its listing, in order, and [mistakes]
/// every way two texts could be in memory at once: all read together, one
/// read while another is on its way, or one read before the last was decoded
/// or, with [onlyMeasured], let go.
final class WatchedRepositories extends ExtensionRepositoryStore {
  /// [decodedOn] is the catalog's note of the isolate its last listing was
  /// decoded on, and [forget] clears it.
  WatchedRepositories(
    super.db, {
    required this.decodedOn,
    required this.forget,
  });

  final String? Function() decodedOn;
  final void Function() forget;

  final read = <String>[];
  final mistakes = <String>[];

  /// Whether a listing may be read for its length alone, and not decoded.
  bool onlyMeasured = false;

  /// Runs before a row is read with its listing.
  Future<void> Function(String url)? before;

  bool _reading = false;
  String? _undecoded;

  @override
  Future<List<({ExtensionRepository row, String? listingJson})>> withListings(
    ExtensionSystem system,
  ) {
    mistakes.add('every listing at once');
    return super.withListings(system);
  }

  @override
  Future<({ExtensionRepository row, String? listingJson})?> withListing(
    ExtensionSystem system,
    String url,
  ) async {
    if (_reading) mistakes.add('$url while another was read');
    if (_undecoded != null && !onlyMeasured && decodedOn() == null) {
      mistakes.add('$url before $_undecoded was decoded');
    }
    _reading = true;
    try {
      await before?.call(url);
      final stored = await super.withListing(system, url);
      read.add(url);
      _undecoded = stored?.listingJson == null ? null : url;
      forget();
      return stored;
    } finally {
      _reading = false;
    }
  }
}
