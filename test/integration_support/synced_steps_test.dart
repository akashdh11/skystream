// The synced row's perf support (integration_test/perf/support/
// synced_steps.dart; plan 3H, Task 3H-8; Ruling 3H-15), on the host: what a
// device run shows only by failing there, or by measuring a Home with no row.
// - serve starts Trakt's stand-in, TMDB's stand-in and a poster server of its
//   own, and its overrides put the app on them: a secure store in memory
//   holding the stand-in's token, its client id and its endpoints, and a TMDB
//   client over skyDioProvider's client with the stand-in's made-up key, its
//   art on the poster server's TMDB route.
// - playbackRequests counts the GETs of the list alone: neither an entry's
//   DELETE nor another method on an entry's route (Ruling 3H-41).
// - signed in, the feed's first sync lands the row; signedIn false leaves the
//   stores empty, and signIn signs in through the app's own session, which the
//   feed hears, so the next sync waives the floor. It never writes to a store
//   that isn't the steps' own.
// - untilShown waits for the row bounded, and names what it waited for when
//   it runs out. It listens weakly (M4): it builds no feed, keeps none active
//   and makes no hidden Home read as shown, and its listen is closed once it
//   completes or times out.
// - remove notes the hint false through the container, then closes the
//   servers, and never throws; with no container it closes them alone (M6).
// - deletes gives the DELETEs of a playback id the stand-in answered, in
//   order, each with whether it bore the stand-in's token as a bearer, which
//   it compares inside and never gives (Ruling 3H-40).
//
// The servers are real, on the loopback; the clients are the app's own, as
// metadataContainer builds them, and the synced feed is the app's or the
// screen tests' fixed one. The stand-ins' token, client id and TMDB key are
// made-up values, compared only as truth values: no check prints one.
@Timeout(Duration(seconds: 60))
library;

import 'dart:async';
import 'dart:collection' show ListBase;
import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show TmdbKind;
import 'package:sky_data/sky_data.dart'
    show SecureKeys, TmdbOffline, TrackerNotFound, TrackerRefused;
import 'package:skystream/common/background/idle_scheduler_provider.dart'
    show idleSchedulerProvider;
import 'package:skystream/common/data/data_providers.dart'
    show dataReadyProvider, secureStoreProvider, trackerSyncStoreProvider;
import 'package:skystream/common/metadata/metadata_providers.dart'
    show tmdbClientProvider;
import 'package:skystream/common/tracking/synced_item.dart';
import 'package:skystream/common/tracking/synced_progress_feed.dart';
import 'package:skystream/common/tracking/trakt_providers.dart'
    show traktClientIdProvider, traktClientProvider, traktEndpointsProvider;
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/features/home/application/home_synced_hint.dart';

import '../../integration_test/perf/support/synced_steps.dart';
import '../features/home/support/home_screen_fakes.dart'
    show FixedSyncedProgress, syncedItem;
import '../support/first_profile.dart';
import '../support/loopback_only.dart';
import '../support/memory_secure_store.dart';
import '../support/metadata_container.dart';
import '../support/recording_clearance_hook.dart';
import '../support/recording_idle_scheduler.dart';

/// When each row of the cases was fetched.
final _fetched = DateTime.utc(2026, 12, 3, 10);

/// Steps served for a case, signed in unless [signedIn] is false, their
/// servers closed when it ends.
Future<SyncedSteps> _served({bool signedIn = true}) async {
  final steps = await SyncedSteps.serve(signedIn: signedIn);
  addTearDown(steps.close);
  return steps;
}

/// The app's providers over [steps]' overrides, then [more], with [hook] as
/// the clearance: metadataContainer's, disposed when the case ends.
ProviderContainer _containerOf(
  SyncedSteps steps, {
  List<Override> more = const [],
  RecordingClearanceHook? hook,
}) => metadataContainer(
  hook: hook ?? RecordingClearanceHook(),
  overrides: [firstProfileOpen, ...steps.overrides, ...more],
);

/// The status and the media type of a GET of [url].
Future<({int status, String? type})> _get(String url) async {
  final client = HttpClient();
  try {
    final response = await (await client.getUrl(Uri.parse(url))).close();
    await response.drain<void>();
    return (
      status: response.statusCode,
      type: response.headers.contentType?.mimeType,
    );
  } finally {
    client.close(force: true);
  }
}

/// The status of a [method] request to [url] with [headers], sent raw, as the
/// app's client never sends one.
Future<int> _statusOf(
  String method,
  String url,
  Map<String, String> headers,
) async {
  final client = HttpClient();
  try {
    final request = await client.openUrl(method, Uri.parse(url));
    for (final MapEntry(:key, :value) in headers.entries) {
      request.headers.set(key, value);
    }
    final response = await request.close();
    await response.drain<void>();
    return response.statusCode;
  } finally {
    client.close(force: true);
  }
}

/// Whether a server takes a connection at [at]'s host and port now.
Future<bool> _takesConnections(Uri at) async {
  try {
    final socket = await Socket.connect(
      at.host,
      at.port,
      timeout: const Duration(seconds: 2),
    );
    socket.destroy();
    return true;
  } on SocketException {
    return false;
  }
}

/// Home's synced-row hint held at true, the row shown at the last launch:
/// each note is kept, with whether Trakt's stand-in at [_trakt] still took a
/// connection as it was made; or each note throws, when [_fails].
final class _ProbedHint extends HomeSyncedRowHint {
  _ProbedHint(this._notes, this._trakt, {bool fails = false}) : _fails = fails;

  final List<({bool shown, bool serversUp})> _notes;
  final Uri Function() _trakt;
  final bool _fails;

  @override
  bool build() => true;

  @override
  Future<void> note(bool shown) async {
    if (_fails) throw StateError('the preferences are gone');
    state = shown;
    _notes.add((shown: shown, serversUp: await _takesConnections(_trakt())));
  }
}

/// Cards whose reads are counted: what a listener reads of a state it hears,
/// through `isEmpty`, `isNotEmpty`, a pattern on the list or an index.
final class _ReadCounted extends ListBase<SyncedItem> {
  _ReadCounted(this._items);

  final List<SyncedItem> _items;

  /// How many times its length or an item was read.
  int reads = 0;

  @override
  int get length {
    reads++;
    return _items.length;
  }

  @override
  set length(int _) => throw UnsupportedError('fixed');

  @override
  SyncedItem operator [](int index) {
    reads++;
    return _items[index];
  }

  @override
  void operator []=(int index, SyncedItem value) =>
      throw UnsupportedError('fixed');
}

/// Every node of type [T] in [root]'s tree, [root] among them, in the order
/// they come in the source.
List<T> _nodesIn<T extends AstNode>(AstNode root) {
  final nodes = _Nodes<T>();
  root.accept(nodes);
  return nodes.found;
}

/// Gathers every node of type [T] it visits.
class _Nodes<T extends AstNode> extends UnifyingAstVisitor<void> {
  final found = <T>[];

  @override
  void visitNode(AstNode node) {
    if (node is T) found.add(node);
    super.visitNode(node);
  }
}

/// Fails unless `untilShown`'s source listens once, weakly, keeps that
/// listen, and closes it as a statement of the `finally` of a try whose body
/// awaits the wait, the listen made before that try: so the listen is closed
/// once the wait completes, fails or times out, whatever its listener does.
void _expectListenClosedInFinally() {
  const path = 'integration_test/perf/support/synced_steps.dart';
  final unit = parseString(content: File(path).readAsStringSync()).unit;
  final untilShown = _nodesIn<MethodDeclaration>(unit).singleWhere(
    (method) => method.name.lexeme == 'untilShown',
    orElse: () => fail('$path declares no untilShown'),
  );
  final listens = [
    for (final call in _nodesIn<MethodInvocation>(untilShown))
      if (call.methodName.name == 'listen') call,
  ];
  expect(listens, hasLength(1), reason: 'untilShown listens once');
  final listen = listens.single;
  expect(
    [
      for (final argument in listen.argumentList.arguments)
        if (argument case NamedArgument(:final name, :final argumentExpression)
            when name.lexeme == 'weak')
          argumentExpression.toSource(),
    ],
    ['true'],
    reason: 'weakly (M4)',
  );
  final kept = listen.thisOrAncestorOfType<VariableDeclaration>();
  expect(kept, isNotNull, reason: 'its listen is kept, to be closed');
  final name = kept!.name.lexeme;
  expect(
    [
      for (final attempt in _nodesIn<TryStatement>(untilShown))
        if (attempt.offset > listen.end &&
            _nodesIn<AwaitExpression>(attempt.body).isNotEmpty &&
            (attempt.finallyBlock?.statements.any(
                  (statement) => statement.toSource() == '$name.close();',
                ) ??
                false))
          attempt,
    ],
    hasLength(1),
    reason:
        'its listen is closed in the finally of the try that awaits the '
        'wait, whether it completes, fails or times out',
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    // A failure the clients log goes to talker, which prints through
    // debugPrint: kept out of the test's output.
    final printing = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {};
    addTearDown(() => debugPrint = printing);
    talker.cleanHistory();
    addTearDown(talker.cleanHistory);
    holdSocketsToLoopback();
  });

  test("its overrides hold a store in memory with the stand-in's token, its "
      'client id and endpoints, and a TMDB client on the TMDB stand-in with '
      "its made-up key and the poster server's TMDB art", () async {
    final steps = await _served();
    final hook = RecordingClearanceHook();
    final container = _containerOf(steps, hook: hook);
    // Five providers, none of which bootstrap()'s root overrides.
    expect(
      {for (final override in steps.overrides) override.origin},
      {
        secureStoreProvider,
        trackerSyncStoreProvider,
        traktClientIdProvider,
        traktEndpointsProvider,
        tmdbClientProvider,
      },
    );
    // The store: in memory, holding a token as Trakt's.
    final store = container.read(secureStoreProvider);
    expect(store, isA<MemorySecureStore>());
    final token = await store.read(SecureKeys.traktAccessToken);
    expect(
      token != null && token.isNotEmpty,
      isTrue,
      reason: 'signed in: the store holds a token',
    );
    // The client id, and the endpoints, on the loopback.
    expect(container.read(traktClientIdProvider).trim().isNotEmpty, isTrue);
    final api = Uri.parse(container.read(traktEndpointsProvider).api);
    expect((api.scheme, api.host, api.path), ('http', '127.0.0.1', ''));
    // Trakt's stand-in answers the store's token with that client id, the
    // only ones it takes: its list of 25 entries, 23 titles.
    final list = await container
        .read(traktClientProvider)
        .playback(token: token!);
    expect(list, hasLength(25));
    expect(steps.playbackRequests, 1, reason: 'one GET of the list');
    // Only a GET of the list counts: neither an entry's DELETE, as the device
    // suite's Remove sends before it reads the count, nor another method on
    // an entry's route, which the stand-in answers 405 and records (Ruling
    // 3H-41).
    final entry = '${container.read(traktEndpointsProvider).api}/sync/playback';
    await container.read(traktClientProvider).removePlayback(100, token: token);
    expect(steps.deletes, [(id: 100, bearsToken: true)], reason: 'answered');
    final signed = {
      'trakt-api-version': '2',
      'trakt-api-key': container.read(traktClientIdProvider),
      'authorization': 'Bearer $token',
    };
    expect(await _statusOf('GET', '$entry/101', signed), 405);
    expect(
      steps.playbackRequests,
      1,
      reason: "an entry's DELETE and GET are not GETs of the list",
    );
    // TMDB's stand-in answers its made-up key, the only one it takes,
    // through skyDioProvider's client, whose clearance notes each request;
    // and each title's art is on the poster server's TMDB route, which
    // serves it.
    final tmdb = container.read(tmdbClientProvider);
    final sent = hook.extras.length;
    final film = await tmdb.details(TmdbKind.movie, 3);
    expect(hook.extras.length, sent + 1, reason: "on skyDioProvider's client");
    final series = await tmdb.details(TmdbKind.tv, 1004);
    expect(
      (film.title, series.title),
      ('Stand-in Film 3', 'Stand-in Series 1004'),
    );
    final posters = [Uri.parse(film.posterUrl!), Uri.parse(series.posterUrl!)];
    expect(
      [for (final poster in posters) (poster.scheme, poster.host, poster.path)],
      [
        ('http', '127.0.0.1', '/tmdb/w500/poster/m3.png'),
        ('http', '127.0.0.1', '/tmdb/w500/poster/t1004.png'),
      ],
    );
    expect(posters.first.port, posters.last.port, reason: 'one server of art');
    for (final poster in posters) {
      expect(await _get('$poster'), (status: 200, type: 'image/png'));
    }
  });

  // Ruling 3H-40: the device suite's Remove step reads the stand-in's
  // DELETEs through the steps, whose stand-in is their own. Whether each bore
  // the token is compared inside, so neither the read nor a failing check
  // holds it.
  test('deletes gives the DELETEs of a playback id the stand-in answered, in '
      "order, each with whether it bore the stand-in's token as a bearer, and "
      'never the token', () async {
    final steps = await _served();
    final container = _containerOf(steps);
    expect(steps.deletes, isEmpty, reason: 'none sent yet');
    final token = (container.read(
      secureStoreProvider,
    ) as MemorySecureStore).entries[SecureKeys.traktAccessToken]!;
    final trakt = container.read(traktClientProvider);
    // Trakt's headers but the token, for the requests sent raw.
    final traktHeaders = {
      'trakt-api-version': '2',
      'trakt-api-key': container.read(traktClientIdProvider),
    };
    final entry = '${container.read(traktEndpointsProvider).api}/sync/playback';

    // The app's client, with the token: two entries removed, then one of
    // them again, gone already (404), with the token all the same.
    await trakt.removePlayback(101, token: token);
    await trakt.removePlayback(100, token: token);
    await expectLater(
      trakt.removePlayback(101, token: token),
      throwsA(isA<TrackerNotFound>()),
    );
    // A token that only starts as the stand-in's: refused (401).
    await expectLater(
      trakt.removePlayback(102, token: '$token-not'),
      throwsA(isA<TrackerRefused>()),
    );
    // No Authorization at all, Trakt's other headers right: refused.
    expect(await _statusOf('DELETE', '$entry/103', traktHeaders), 401);
    // Neither a DELETE of the list itself, nor another method on an entry's
    // route, nor the list's GET, is a DELETE of a playback id.
    final signed = {...traktHeaders, 'authorization': 'Bearer $token'};
    expect(await _statusOf('DELETE', entry, signed), 405);
    expect(await _statusOf('GET', '$entry/104', signed), 405);
    await trakt.playback(token: token);

    final deletes = steps.deletes;
    expect(deletes, [
      (id: 101, bearsToken: true),
      (id: 100, bearsToken: true),
      (id: 101, bearsToken: true),
      (id: 102, bearsToken: false),
      (id: 103, bearsToken: false),
    ]);
    expect(
      '$deletes'.contains(token),
      isFalse,
      reason: 'the read holds no token',
    );
  });

  /// The app over [steps], its data layer ready, with [scheduler] to run the
  /// feed's syncs by hand.
  ProviderContainer readyOver(
    SyncedSteps steps,
    RecordingIdleScheduler scheduler,
  ) => _containerOf(
    steps,
    more: [
      idleSchedulerProvider.overrideWithValue(scheduler),
      dataReadyProvider.overrideWith(
        (ref) => ref.read(trackerSyncStoreProvider).warm(),
      ),
    ],
  );

  test(
    "signed in, as Home's suites start, the first sync lands the row",
    () async {
      final steps = await _served();
      final scheduler = RecordingIdleScheduler();
      final container = readyOver(steps, scheduler);
      final home = container.listen(syncedProgressFeedProvider, (_, _) {});
      addTearDown(home.close);
      await pumpEventQueue();
      await scheduler.run(kSyncedTaskId);
      expect(steps.playbackRequests, 1);
      expect(home.read(), isA<SyncedShown>());
    },
  );

  test('signedIn false leaves the stores empty, and signIn signs in through the '
      "app's session, which the feed hears", () async {
    final steps = await _served(signedIn: false);
    final scheduler = RecordingIdleScheduler();
    final container = readyOver(steps, scheduler);
    final store = container.read(secureStoreProvider);
    expect(store, isA<MemorySecureStore>());
    final memory = store as MemorySecureStore;
    expect(
      memory.entries.isEmpty,
      isTrue,
      reason: 'signed out: the store holds nothing',
    );
    // Home shows: the feed's first sync finds nobody signed in, so it shows no
    // row and asks Trakt nothing, and its next sync waits for the floor.
    final home = container.listen(syncedProgressFeedProvider, (_, _) {});
    addTearDown(home.close);
    await pumpEventQueue();
    await scheduler.run(kSyncedTaskId);
    expect(home.read(), const SyncedSignedOut());
    expect(steps.playbackRequests, 0);
    expect(
      scheduler.pending(kSyncedTaskId)?.notBefore,
      isNotNull,
      reason: 'the next sync waits for the floor',
    );

    await steps.signIn(container);
    await pumpEventQueue();

    final token = memory.entries[SecureKeys.traktAccessToken];
    expect(
      token != null && token.isNotEmpty,
      isTrue,
      reason: 'signed in: the store holds a token',
    );
    final soon = scheduler.pending(kSyncedTaskId);
    expect(soon, isNotNull, reason: 'a sync is pending');
    expect(
      soon!.notBefore,
      isNull,
      reason: 'the sign-in waived the floor: a sync at the next idle moment',
    );
    // And it lands the row: the token is the one Trakt's stand-in takes.
    await scheduler.run(kSyncedTaskId);
    expect(steps.playbackRequests, 1);
    final shown = home.read();
    expect(shown, isA<SyncedShown>());
    expect(
      (shown as SyncedShown).items,
      hasLength(kSyncedMaxItems),
      reason: '23 titles, of which the feed keeps 20',
    );
  });

  test(
    "signIn refuses an app that isn't on the steps' secure store, and writes "
    'to none',
    () async {
      final steps = await _served(signedIn: false);
      final elsewhere = MemorySecureStore();
      final container = metadataContainer(
        hook: RecordingClearanceHook(),
        overrides: [secureStoreProvider.overrideWithValue(elsewhere)],
      );
      await expectLater(steps.signIn(container), throwsStateError);
      expect((elsewhere.writes, elsewhere.deletes), (0, 0));
    },
  );

  test('remove notes the hint false through the container, then closes the '
      'servers; with no container it closes them alone', () async {
    final steps = await _served();
    final notes = <({bool shown, bool serversUp})>[];
    late final Uri trakt;
    final container = _containerOf(
      steps,
      more: [
        homeSyncedRowHintProvider.overrideWith(
          () => _ProbedHint(notes, () => trakt),
        ),
      ],
    );
    trakt = Uri.parse(container.read(traktEndpointsProvider).api);
    final poster = Uri.parse(
      (await container.read(tmdbClientProvider).details(TmdbKind.movie, 3))
          .posterUrl!,
    );
    expect(container.read(homeSyncedRowHintProvider), isTrue);
    expect(
      [await _takesConnections(trakt), await _takesConnections(poster)],
      [true, true],
    );
    final lines = <String>[];
    final printing = ZoneSpecification(
      print: (_, _, _, line) => lines.add(line),
    );

    await runZoned(() => steps.remove(container), zoneSpecification: printing);

    expect(notes, [
      (shown: false, serversUp: true),
    ], reason: 'the hint noted false through the container, the servers up');
    expect(container.read(homeSyncedRowHintProvider), isFalse);
    expect(
      [await _takesConnections(trakt), await _takesConnections(poster)],
      [false, false],
      reason: "Trakt's stand-in and the art, closed",
    );
    await expectLater(
      container.read(tmdbClientProvider).details(TmdbKind.movie, 4),
      throwsA(isA<TmdbOffline>()),
      reason: "TMDB's stand-in, closed",
    );
    // Again, as the suite's tear-down closes them: nothing to stop, nothing
    // said.
    await runZoned(steps.close, zoneSpecification: printing);
    expect(lines, isEmpty, reason: 'nothing failed');

    // With no container, as a suite whose start failed: the servers alone.
    final alone = await _served();
    final untouched = <({bool shown, bool serversUp})>[];
    late final Uri aloneTrakt;
    final app = _containerOf(
      alone,
      more: [
        homeSyncedRowHintProvider.overrideWith(
          () => _ProbedHint(untouched, () => aloneTrakt),
        ),
      ],
    );
    aloneTrakt = Uri.parse(app.read(traktEndpointsProvider).api);
    expect(await _takesConnections(aloneTrakt), isTrue);
    await runZoned(() => alone.remove(null), zoneSpecification: printing);
    expect(await _takesConnections(aloneTrakt), isFalse);
    expect(untouched, isEmpty, reason: 'no hint is noted');
    expect(lines, isEmpty);

    // A note that fails is a line, never a throw, and the servers close all
    // the same: a suite calls remove in a finally.
    final failing = await _served();
    late final Uri failingTrakt;
    final broken = _containerOf(
      failing,
      more: [
        homeSyncedRowHintProvider.overrideWith(
          () => _ProbedHint([], () => failingTrakt, fails: true),
        ),
      ],
    );
    failingTrakt = Uri.parse(broken.read(traktEndpointsProvider).api);
    await runZoned(() => failing.remove(broken), zoneSpecification: printing);
    expect(await _takesConnections(failingTrakt), isFalse);
    expect(lines, [
      'PERF_SYNCED could not note the synced row unshown (StateError)',
    ]);
  });

  test('untilShown fails naming what it waited for', () async {
    final steps = await _served();
    final feed = FixedSyncedProgress(const SyncedSignedOut());
    final container = _containerOf(
      steps,
      more: [syncedProgressFeedProvider.overrideWith(() => feed)],
    );
    final messages = <String>[];
    Future<String> failureOf() async {
      try {
        await steps.untilShown(
          container,
          within: const Duration(milliseconds: 100),
        );
      } on TestFailure catch (failure) {
        messages.add(failure.message ?? '');
        return messages.last;
      }
      fail('untilShown met a feed that shows no row');
    }

    // Home never shown: no feed built, nor one by the wait.
    expect(
      await failureOf(),
      allOf(
        contains('0.1 s'),
        contains('the synced row'),
        contains('SyncedShown'),
        contains('never built'),
      ),
    );
    expect(feed.builds, 0);
    // Home shows, signed out: the feed's state is named.
    final home = container.listen(syncedProgressFeedProvider, (_, _) {});
    addTearDown(home.close);
    expect(
      await failureOf(),
      allOf(
        contains('0.1 s'),
        contains('the synced row'),
        contains('SyncedShown'),
        contains('SyncedSignedOut()'),
      ),
    );
    // A list of no items is no row.
    feed.give(SyncedShown(items: const [], fetchedAt: _fetched));
    expect(await failureOf(), contains('SyncedShown([], fetched'));
    // None of them holds the token or the client id.
    final token = (container.read(
      secureStoreProvider,
    ) as MemorySecureStore).entries[SecureKeys.traktAccessToken]!;
    final clientId = container.read(traktClientIdProvider);
    expect(
      messages.any(
        (message) => message.contains(token) || message.contains(clientId),
      ),
      isFalse,
      reason: 'no secret in a failure',
    );
  });

  // M4: the feed reads "Home shows" as "the feed has an active listener"
  // (Ruling 3H-6), so a wait that listened strongly would build a feed Home
  // never showed, or keep one Home left syncing as if shown.
  test('untilShown listens weakly: it neither builds the feed nor keeps it '
      'active, and its listen is closed once it completes or times '
      'out', () async {
    final steps = await _served();
    final feed = FixedSyncedProgress(const SyncedSignedOut());
    final container = _containerOf(
      steps,
      more: [syncedProgressFeedProvider.overrideWith(() => feed)],
    );

    // Before Home shows: the wait builds no feed.
    final waiting = steps.untilShown(
      container,
      within: const Duration(seconds: 30),
    );
    await pumpEventQueue();
    expect(feed.builds, 0, reason: 'the wait builds no feed');

    // Home shows, then is left: the wait's listen keeps the feed active no
    // more, so the feed reads Home as hidden.
    final home = container.listen(syncedProgressFeedProvider, (_, _) {});
    expect(feed.builds, 1, reason: "Home's listen builds it");
    home.close();
    expect(feed.life, ['cancel'], reason: 'Home left: the feed is paused');

    // A row lands: the wait hears it, though Home is hidden.
    final row = SyncedShown(items: [syncedItem()], fetchedAt: _fetched);
    feed.give(row);
    expect(await waiting, same(row));

    // Completed, its listen is closed: the next row is not heard. A state
    // of no row comes between, so that nothing but a listener reads the
    // cards (a row's equality reads them).
    feed.give(const SyncedFailed());
    final afterCompleted = _ReadCounted([syncedItem(id: 2)]);
    feed.give(SyncedShown(items: afterCompleted, fetchedAt: _fetched));
    expect(afterCompleted.reads, 0, reason: 'closed once it completed');

    // A wait that times out: it read the hidden feed's state, building and
    // resuming nothing, and its listen is closed.
    feed.give(const SyncedFailed());
    await expectLater(
      steps.untilShown(container, within: const Duration(milliseconds: 100)),
      throwsA(isA<TestFailure>()),
    );
    expect(feed.builds, 1, reason: 'its read built the feed no more');
    expect(feed.life, ['cancel'], reason: 'nor resumed it');
    final afterTimedOut = _ReadCounted([syncedItem(id: 3)]);
    feed.give(SyncedShown(items: afterTimedOut, fetchedAt: _fetched));
    expect(afterTimedOut.reads, 0, reason: 'closed once it timed out');

    // A row that landed before the wait, while Home shows, as a suite's
    // landed during its install: given at once, from the feed's state.
    final again = container.listen(syncedProgressFeedProvider, (_, _) {});
    addTearDown(again.close);
    final landed = SyncedShown(items: [syncedItem(id: 4)], fetchedAt: _fetched);
    feed.give(landed);
    expect(
      await steps.untilShown(container, within: const Duration(seconds: 1)),
      same(landed),
    );
    expect(feed.builds, 1, reason: 'the read built it no more');
    expect(feed.life, ['cancel', 'resume'], reason: 'nor resumed it more');

    // Whatever its listener does, the listen is closed in a finally.
    _expectListenClosedInFinally();
  });

  // Ruling 3G-23: the override moved out of SyncedSteps into
  // tmdb_override.dart, which search60 and SearchSteps use too, so that one
  // copy builds the app's TMDB client on a stand-in.
  test("SyncedSteps' TMDB override is tmdbClientOverrideOf's", () {
    const path = 'integration_test/perf/support/synced_steps.dart';
    final unit = parseString(content: File(path).readAsStringSync()).unit;
    final overrides = _nodesIn<VariableDeclaration>(unit).singleWhere(
      (declaration) => declaration.name.lexeme == 'overrides',
      orElse: () => fail('$path declares no overrides'),
    );
    expect(
      [
        for (final call in _nodesIn<MethodInvocation>(overrides))
          if (call.methodName.name == 'tmdbClientOverrideOf') call.toSource(),
      ],
      ['tmdbClientOverrideOf(_tmdb, art: _art)'],
      reason: 'its overrides give the shared override, on its stand-in and art',
    );
    // No copy of it: no TMDB client built here, and no override of the
    // provider of its own.
    expect(
      [
        for (final node in _nodesIn<AstNode>(unit))
          if (node
              case MethodInvocation(
                    methodName: SimpleIdentifier(name: 'TmdbClient'),
                  ) ||
                  InstanceCreationExpression(
                    constructorName: ConstructorName(type: NamedType()),
                  )
              when node.toSource().startsWith(
                RegExp(r'(new |const )?TmdbClient\('),
              ))
            node.toSource(),
      ],
      isEmpty,
      reason: '$path builds no TMDB client of its own',
    );
    expect(
      [
        for (final call in _nodesIn<MethodInvocation>(unit))
          if (call.target?.toSource() == 'tmdbClientProvider') call.toSource(),
      ],
      isEmpty,
      reason: '$path overrides tmdbClientProvider only through the shared one',
    );
    expect(
      [
        for (final directive in unit.directives)
          if (directive case ImportDirective(:final uri)) uri.stringValue ?? '',
      ],
      contains('tmdb_override.dart'),
      reason: 'it imports the shared override',
    );
  });
}
