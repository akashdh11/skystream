// Plan 2H-9: the update pass (Rulings 2H-8, 2H-9 and 2H-10). ExtensionUpdates
// runs the four systems' catalogs one at a time, in pass order, in the
// background from an idle run, which IdleScopeBridge ties to the pass's scope;
// and one system's at once when the person asks (plan 6C-3, R6). Who goes first
// of a check, a reading and the background pass is extension_pass_test.dart's.
//
// The catalogs are fakes that run a number of steps, each after the pass's
// beforeStep, and keep what they were given; the idle run's context is a fake
// whose yield returns at once, or waits until the app is idle or the run is
// cancelled, as the scheduler's does. The bridge's sleep while the pass waits
// for idle runs on the real scheduler. Every address and message here is
// synthetic.
//
// The last group runs the real SkyStream and CloudStream catalogs (Ruling
// 2H-76), over a faked HTTP port and an in-memory database, under the real
// scheduler on fake time.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show
        ExtensionId,
        ExtensionSystem,
        IdleContext,
        IdlePriority,
        SafeStartDecision;
import 'package:sky_data/sky_data.dart'
    show
        AppDatabase,
        ExtensionCatalogStore,
        ExtensionDataStore,
        ExtensionFailureStore,
        ExtensionPluginStore,
        ExtensionRepositoryStore;
import 'package:sky_extensions/sky_extensions.dart'
    show
        CallPriority,
        CallScope,
        CatalogFetcher,
        CatalogPass,
        CatalogShortcodes,
        CatalogSkip,
        CatalogSystemReport,
        CatalogUnexpected,
        CatalogUnreachable,
        CatalogUpdateReport,
        ClearanceAccess,
        CloudStreamCatalog,
        ExtensionCancelled,
        ExtensionCatalog,
        ExtensionHttp,
        ExtensionHttpException,
        ExtensionHttpRequest,
        ExtensionHttpResponse,
        LaneLimits,
        LaneScheduler,
        SkyStreamCatalog,
        debugExtensionWorkersOut,
        readCappedBody;
import 'package:skystream/app/background/idle_scheduler.dart'
    show AppIdleScheduler;
import 'package:skystream/app/background/recurring_idle_task.dart';
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show safeStartDecisionProvider;
import 'package:skystream/common/extensions/catalog_providers.dart'
    show extensionCatalogsProvider;
import 'package:skystream/common/extensions/extension_pass.dart'
    show ExtensionPassState;
import 'package:skystream/common/extensions/extension_providers.dart'
    show extensionLogProvider;
import 'package:skystream/common/extensions/extension_updates.dart';

const _sky = ExtensionSystem.skystream;
const _cs = ExtensionSystem.cloudstream;
const _nuvio = ExtensionSystem.nuvio;
const _stremio = ExtensionSystem.stremio;

/// The four systems, in pass order (Ruling 2H-8).
const _passOrder = [_sky, _cs, _nuvio, _stremio];

/// One system's catalog: its [update] runs [steps] steps, each after the
/// pass's `beforeStep`, and stops, reporting `stopped`, at the first that
/// answers false. It notes what it does in [journal], and keeps each pass it
/// is given in [passes].
final class _FakeCatalog extends Fake implements ExtensionCatalog {
  _FakeCatalog(this.system, this.journal, {this.steps = 1});

  @override
  final ExtensionSystem system;

  /// Where the catalogs of one test note what they do, in order.
  final List<String> journal;

  /// How many steps a pass runs.
  final int steps;

  /// The passes given, in order.
  final passes = <CatalogPass>[];

  /// What each step does, once its `beforeStep` has answered true: nothing,
  /// unless set.
  Future<void> Function(int step)? onStep;

  /// What [update] does in place of its steps, when set.
  Future<CatalogSystemReport> Function(CatalogPass pass)? instead;

  String get _name => system.name;

  @override
  Future<CatalogSystemReport> update(CatalogPass pass) async {
    passes.add(pass);
    final instead = this.instead;
    if (instead != null) return instead(pass);
    journal.add('$_name starts');
    try {
      for (var step = 0; step < steps; step++) {
        if (!await pass.beforeStep()) {
          journal.add('$_name stops');
          return CatalogSystemReport(system: system, stopped: true);
        }
        journal.add('$_name step $step');
        await onStep?.call(step);
      }
      return CatalogSystemReport(system: system);
    } finally {
      journal.add('$_name ends');
    }
  }
}

/// The four catalogs, in pass order, sharing [journal].
List<_FakeCatalog> _four(List<String> journal, {int steps = 1}) => [
  for (final system in _passOrder) _FakeCatalog(system, journal, steps: steps),
];

/// How many passes each of [catalogs] was given.
List<int> _passCounts(List<_FakeCatalog> catalogs) => [
  for (final catalog in catalogs) catalog.passes.length,
];

/// The context of an idle run, as the scheduler makes one: idle, so its yield
/// returns at once, unless it [holds], when its yield waits until the app is
/// idle again ([idle]) or the run is cancelled ([cancel]), whichever comes
/// first, as `IdleContext.yieldNow` promises. A test cancels it as the
/// scheduler gives the run up, or cancels its task. Each yield is counted,
/// and noted in [journal] when one is given; each read of [isCancelled] is
/// counted in [reads].
final class _Context implements IdleContext {
  _Context({this.journal});

  final List<String>? journal;
  bool holds = false;
  bool _cancelled = false;
  int yields = 0;
  int reads = 0;
  final _waits = <Completer<void>>[];

  @override
  bool get shouldYield => holds;

  @override
  bool get isCancelled {
    reads++;
    return _cancelled;
  }

  /// The scheduler gives the run up, or cancels it: a yield that waits ends.
  void cancel() {
    _cancelled = true;
    _endWaits();
  }

  /// The app is idle again: a yield that waits ends, and the next returns at
  /// once.
  void idle() {
    holds = false;
    _endWaits();
  }

  void _endWaits() {
    for (final wait in _waits) {
      wait.complete();
    }
    _waits.clear();
  }

  @override
  Future<void> yieldNow() {
    yields++;
    journal?.add('yield');
    if (!holds || _cancelled) return Future<void>.value();
    final wait = Completer<void>();
    _waits.add(wait);
    return wait.future;
  }
}

/// A real idle run's context, counting the reads of [isCancelled]: the pass
/// reads it before and after each wait for idle, and any other read is the
/// bridge's look.
final class _Counting implements IdleContext {
  _Counting(this._inner);

  final IdleContext _inner;
  int reads = 0;

  @override
  bool get shouldYield => _inner.shouldYield;

  @override
  bool get isCancelled {
    reads++;
    return _inner.isCancelled;
  }

  @override
  Future<void> yieldNow() => _inner.yieldNow();
}

/// A stopwatch a test sets by hand: [elapsed] is what the test says, and a
/// reset puts it back to zero.
final class _HandStopwatch extends Fake implements Stopwatch {
  @override
  Duration elapsed = Duration.zero;

  int resets = 0;

  @override
  void start() {}

  @override
  void reset() {
    resets++;
    elapsed = Duration.zero;
  }
}

/// The lines [log] was given: each with `warning: ` before it when it was a
/// warning.
final class _Lines {
  final lines = <String>[];

  void call(String line, {bool warning = false}) =>
      lines.add(warning ? 'warning: $line' : line);
}

/// The app's HTTP port, faked for the real catalogs: an address given an
/// answer is answered with its JSON, and any other with a 404; an address
/// held is never answered, its request ending only at its scope's cancel,
/// as a fetch's timeout cancels it. It keeps the held addresses whose
/// requests ended so, in order: each request to one ends so, once.
final class _Http implements ExtensionHttp {
  final _answers = <String, String>{};
  final _held = <String>{};

  /// The held addresses whose requests ended at their scope's cancel.
  final ended = <String>[];

  void answer(String url, Object? json) => _answers[url] = jsonEncode(json);

  void hold(String url) => _held.add(url);

  @override
  Future<ExtensionHttpResponse> send(
    ExtensionHttpRequest request, {
    required CallScope scope,
  }) async {
    final url = '${request.url}';
    if (_held.contains(url)) {
      await scope.whenCancelled;
      ended.add(url);
      throw const ExtensionHttpException('the request was cancelled');
    }
    final text = _answers[url];
    final capped = await readCappedBody(
      Stream.value(utf8.encode(text ?? '')),
      maxBytes: request.maxBytes,
      cut: request.cutAtCap,
    );
    return ExtensionHttpResponse(
      statusCode: text == null ? 404 : 200,
      headers: const {
        'content-type': ['application/json'],
      },
      finalUrl: request.url,
      body: capped.body,
      head: capped.head,
      truncated: capped.truncated,
    );
  }
}

/// The shared clearance, which no JSON answer asks for.
final class _NoClearance extends Fake implements ClearanceAccess {}

/// The real SkyStream and CloudStream catalogs, over an in-memory database's
/// stores, [_Http], a real lane scheduler and fetcher, and a temporary
/// folder. Made in [fake]'s zone, so its futures are that zone's; the test's
/// end closes it there.
final class _RealCatalogs {
  _RealCatalogs(this.fake) {
    addTearDown(() async {
      var closed = false;
      fake.run((_) {
        unawaited(
          scheduler.close().then((_) => db.close()).then((_) => closed = true),
        );
      });
      await _drive(fake, () => closed);
      if (folder.existsSync()) folder.deleteSync(recursive: true);
    });
  }

  final FakeAsync fake;
  final db = AppDatabase.memory();
  late final repositories = ExtensionRepositoryStore(db);
  late final plugins = ExtensionPluginStore(db);
  late final failures = ExtensionFailureStore(db);
  late final writes = ExtensionCatalogStore(db);
  final http = _Http();
  final scheduler = LaneScheduler(
    limits: const LaneLimits(js: 1, cloudstream: 1, http: 4),
  );
  late final fetcher = CatalogFetcher(
    http: http,
    scheduler: scheduler,
    clearance: _NoClearance(),
  );
  late final shortcodes = CatalogShortcodes(http: http, scheduler: scheduler);
  final folder = Directory.systemTemp.createTempSync('sky_updates_');

  SkyStreamCatalog skyStream() => SkyStreamCatalog(
    fetcher: fetcher,
    shortcodes: shortcodes,
    pluginRoot: () => Directory('${folder.path}/plugin'),
    repositories: () => repositories,
    plugins: () => plugins,
    failures: () => failures,
    data: () => ExtensionDataStore(db),
    writes: () => writes,
    githubProxy: () => false,
  );

  /// CloudStream's catalog, with no runtime: the utility step's read of the
  /// registered plugins fails, which it warns of and passes over, loading
  /// none.
  CloudStreamCatalog cloudStream() => CloudStreamCatalog(
    fetcher: fetcher,
    shortcodes: shortcodes,
    runtime: () => throw StateError('no runtime here'),
    root: () => Directory('${folder.path}/cloudstream'),
    repositories: () => repositories,
    plugins: () => plugins,
    failures: () => failures,
    writes: () => writes,
    enabled: () => true,
  );
}

/// Drives what runs in [fake]'s zone until [done]: its microtasks flushed,
/// the real event loop given turns (a catalog's folder is real I/O, and its
/// builds run on workers), and fake time moved on by [step], in turn, for
/// at most [limit] of fake time.
///
/// Fake time moves on only while none of sky_extensions' workers is out
/// ([debugExtensionWorkersOut], which counts every one it starts): a worker
/// runs on real time, however loaded the machine, and the scheduler's run
/// limit or a fetch's timeout must not end in fake time while it runs, a
/// failure the app could not have. So fake time can pass a worker's start by
/// less than one [step], never more.
Future<void> _drive(
  FakeAsync fake,
  bool Function() done, {
  Duration step = const Duration(seconds: 1),
  Duration limit = const Duration(minutes: 10),
}) async {
  var elapsed = Duration.zero;
  while (true) {
    fake.flushMicrotasks();
    await pumpEventQueue();
    fake.flushMicrotasks();
    if (done()) return;
    if (debugExtensionWorkersOut > 0) {
      // Real time, for the worker to answer.
      await Future<void>.delayed(const Duration(milliseconds: 1));
      continue;
    }
    if (elapsed >= limit) fail('it never ended, in $limit of fake time');
    fake.elapse(step);
    elapsed += step;
  }
}

/// A pass at once, as a check runs one: every step goes on.
CatalogPass _atOnce() => CatalogPass(
  scope: CallScope(),
  priority: CallPriority.onScreen,
  beforeStep: () async => true,
);

void main() {
  group('IdleScopeBridge', () {
    test(
      "a given-up run's calls are cancelled within 500 ms",
      () => fakeAsync((a) {
        final journal = <String>[];
        final catalogs = _four(journal);
        // SkyStream's step makes a call under the pass's scope, as a fetch
        // does, and the call waits until it is cancelled, as a fetch on a
        // network that went silent does.
        CallScope? call;
        catalogs.first.onStep = (_) async {
          final scope = call = CallScope(
            parent: catalogs.first.passes.single.scope,
          );
          await scope.whenCancelled;
          throw const ExtensionCancelled(ExtensionId(_sky, 'call'));
        };
        final updates = ExtensionUpdates(
          catalogs: catalogs,
          skipExtensions: false,
        );
        final context = _Context();
        CatalogUpdateReport? report;
        var ended = false;
        unawaited(
          updates.runInBackground(context).then((r) {
            report = r;
            ended = true;
          }),
        );
        a
          ..flushMicrotasks()
          ..elapse(const Duration(milliseconds: 1));
        expect(call, isNotNull, reason: 'the call is under way');
        context.cancel(); // the scheduler gives the run up
        a.elapse(const Duration(milliseconds: 498));
        expect(call!.isCancelled, isFalse, reason: 'no poll yet');
        a.elapse(const Duration(milliseconds: 1));
        expect(call!.isCancelled, isTrue, reason: "the first poll, at 500 ms");
        a.flushMicrotasks();
        expect(ended, isTrue);
        // A cancel ends the run as stopped, never as a failure.
        expect(
          [
            for (final system in report!.systems)
              (system.system, system.stopped, system.failures.length),
          ],
          [(_sky, true, 0)],
        );
        expect(_passCounts(catalogs), [1, 0, 0, 0]);
        expect(a.pendingTimers, isEmpty, reason: 'the bridge polls no more');
      }),
    );

    test(
      'a bridge polls only until it is closed, and never cancels after',
      () => fakeAsync((a) {
        final context = _Context();
        final bridge = IdleScopeBridge(context);
        a.elapse(const Duration(seconds: 5));
        expect(bridge.scope.isCancelled, isFalse, reason: 'not cancelled');
        bridge.close();
        expect(a.pendingTimers, isEmpty);
        context.cancel();
        a.elapse(const Duration(seconds: 5));
        expect(bridge.scope.isCancelled, isFalse);
      }),
    );
  });

  // Ruling 2H-58: while the pass waits for idle no call is in flight, the run
  // limit is stopped and a cancel ends the wait, so the bridge sleeps. A real
  // scheduler, and the task as start-up sets it up (Ruling 2H-8).
  group('the bridge while the pass waits for idle', () {
    /// Runs the pass's first run until it waits for idle after SkyStream's
    /// first step, where [away] takes the app out of idleness for an hour;
    /// then [back] brings it back, and the pass ends.
    void waitsAnHour({
      required void Function(
        ValueNotifier<bool> foreground,
        ValueNotifier<bool> player,
      )
      away,
      required void Function(
        ValueNotifier<bool> foreground,
        ValueNotifier<bool> player,
      )
      back,
    }) => fakeAsync((a) {
      final foreground = ValueNotifier<bool>(true);
      final player = ValueNotifier<bool>(false);
      final journal = <String>[];
      final catalogs = _four(journal, steps: 2);
      catalogs.first.onStep = (step) async {
        if (step == 0) away(foreground, player);
      };
      final updates = ExtensionUpdates(
        catalogs: catalogs,
        skipExtensions: false,
        newStopwatch: clock.stopwatch,
      );
      final scheduler = AppIdleScheduler(
        foreground: foreground,
        playerOnTop: player,
      );
      final contexts = <_Counting>[];
      final reports = <CatalogUpdateReport?>[];
      final task = RecurringIdleTask(
        scheduler: scheduler,
        foreground: foreground,
        id: 'extensions.update-pass',
        priority: IdlePriority.low,
        floor: const Duration(hours: 1),
        firstDelay: const Duration(seconds: 30),
        runLimit: const Duration(minutes: 3),
        run: (context) async {
          final counting = _Counting(context);
          contexts.add(counting);
          reports.add(await updates.runInBackground(counting));
        },
        newStopwatch: clock.stopwatch,
      )..start();
      a.elapse(const Duration(seconds: 33));
      expect(journal, ['skystream starts', 'skystream step 0']);
      expect(a.pendingTimers, isEmpty, reason: 'the bridge sleeps');
      final context = contexts.single;
      final before = context.reads;
      a.elapse(const Duration(hours: 1));
      expect(context.reads, before, reason: 'no look while it waits for idle');
      back(foreground, player);
      a.elapse(const Duration(seconds: 3));
      expect(reports.single!.completed, isTrue);
      final after = context.reads;
      a.elapse(const Duration(minutes: 10));
      expect(context.reads, after, reason: 'the bridge closed with its run');
      task.dispose();
      scheduler.dispose();
      foreground.dispose();
      player.dispose();
    });

    test(
      'no isCancelled read while the pass waits for idle in the background, '
      'and no timer',
      () => waitsAnHour(
        away: (foreground, _) => foreground.value = false,
        back: (foreground, _) => foreground.value = true,
      ),
    );

    test(
      'no isCancelled read while the pass waits for idle behind the player, '
      'and no timer',
      () => waitsAnHour(
        away: (_, player) => player.value = true,
        back: (_, player) => player.value = false,
      ),
    );
  });

  group('the background pass', () {
    test('the systems run one at a time, in order', () async {
      final journal = <String>[];
      final catalogs = _four(journal, steps: 2);
      for (final catalog in catalogs) {
        // A step that takes a while, as a fetch does.
        catalog.onStep = (_) =>
            Future<void>.delayed(const Duration(milliseconds: 5));
      }
      final updates = ExtensionUpdates(
        catalogs: catalogs,
        skipExtensions: false,
      );
      final report = await updates.runInBackground(_Context());
      expect(journal, [
        for (final system in _passOrder) ...[
          '${system.name} starts',
          '${system.name} step 0',
          '${system.name} step 1',
          '${system.name} ends',
        ],
      ]);
      expect([for (final system in report!.systems) system.system], _passOrder);
      expect(report.completed, isTrue);
      // Each system's step of the pass is in the background, with one scope
      // for every step's call, and no retry of failed installs.
      final scope = catalogs.first.passes.single.scope;
      expect(scope.isCancelled, isFalse);
      for (final catalog in catalogs) {
        final pass = catalog.passes.single;
        expect(
          [pass.priority, pass.retryFailed, identical(pass.scope, scope)],
          [CallPriority.background, false, true],
        );
      }
    });

    test('a switched-off system is skipped and said so', () async {
      final journal = <String>[];
      final catalogs = _four(journal);
      // Nuvio's catalog reads its switch at each pass, and finds it off.
      catalogs[2].instead = (_) async => const CatalogSystemReport(
        system: _nuvio,
        skipped: CatalogSkip.switchedOff,
      );
      final updates = ExtensionUpdates(
        catalogs: catalogs,
        skipExtensions: false,
      );
      final report = await updates.runInBackground(_Context());
      expect(
        [for (final system in report!.systems) (system.system, system.skipped)],
        [
          (_sky, null),
          (_cs, null),
          (_nuvio, CatalogSkip.switchedOff),
          (_stremio, null),
        ],
      );
      expect(report.completed, isTrue, reason: 'a skip is no stop');
      expect(_passCounts(catalogs), [1, 1, 1, 1]);
    });

    test('the pass yields between steps', () async {
      final journal = <String>[];
      final catalogs = _four(journal, steps: 2);
      final context = _Context(journal: journal);
      final updates = ExtensionUpdates(
        catalogs: catalogs,
        skipExtensions: false,
      );
      await updates.runInBackground(context);
      expect(context.yields, 8, reason: 'once before each of the 8 steps');
      expect(journal.take(6), [
        'skystream starts',
        'yield',
        'skystream step 0',
        'yield',
        'skystream step 1',
        'skystream ends',
      ]);
    });
  });

  // Review Focus 4.
  group('a check mid-pass', () {
    test(
      'a check stops a background pass and runs once, of its system alone; '
      'what the pass had not reached stays due',
      () => fakeAsync((a) {
        final journal = <String>[];
        final catalogs = _four(journal);
        final updates = ExtensionUpdates(
          catalogs: catalogs,
          skipExtensions: false,
        );
        // The app does not go idle again: a yield never returns.
        final context = _Context()..holds = true;
        CatalogUpdateReport? background;
        var backgroundEnded = false;
        unawaited(
          updates.runInBackground(context).then((r) {
            background = r;
            backgroundEnded = true;
          }),
        );
        a.elapse(const Duration(minutes: 10));
        expect(journal, ['skystream starts'], reason: 'it waits for idle');
        expect(backgroundEnded, isFalse);
        final check = updates.checkForUpdates(_cs);
        expect(
          identical(updates.checkForUpdates(_cs), check),
          isTrue,
          reason: 'a second press gets the first press\'s check',
        );
        a.flushMicrotasks();
        // The press cancelled the background pass's scope: its beforeStep
        // answered false at once, and the run ended before the check began.
        expect(backgroundEnded, isTrue);
        expect(
          [
            for (final system in background!.systems)
              (system.system, system.stopped),
          ],
          [(_sky, true)],
        );
        expect(catalogs.first.passes.first.scope.isCancelled, isTrue);
        CatalogSystemReport? report;
        unawaited(check.then((r) => report = r));
        a.flushMicrotasks();
        expect((report!.system, report!.stopped), (_cs, false));
        expect(_passCounts(catalogs), [
          1,
          1,
          0,
          0,
        ], reason: 'the check asked its own system alone, once');
        expect(journal, [
          'skystream starts',
          'skystream stops',
          'skystream ends',
          'cloudstream starts',
          'cloudstream step 0',
          'cloudstream ends',
        ]);
        final pass = catalogs[1].passes.single;
        expect(
          [pass.priority, pass.retryFailed, pass.scope.isCancelled],
          [CallPriority.onScreen, true, false],
        );
        expect(context.yields, 1, reason: 'the check waits for nothing');
        // A press once it has ended runs a check of its own.
        final later = updates.checkForUpdates(_cs);
        expect(identical(later, check), isFalse);
        a.flushMicrotasks();
        expect(_passCounts(catalogs), [1, 2, 0, 0]);
        // The next background run does what is due: all but CloudStream.
        unawaited(updates.runInBackground(_Context()));
        a.flushMicrotasks();
        expect(_passCounts(catalogs), [2, 2, 1, 1]);
      }),
    );

    test(
      'a background run while another has not ended, given up and left '
      'running, answers null at once, and runs nothing',
      () => fakeAsync((a) {
        final journal = <String>[];
        final catalogs = _four(journal);
        // SkyStream's step hangs, and hears no cancel. The scheduler gives a
        // run up only in a step (its limit is stopped while it waits for
        // idle), leaves it running, and may start the task again meanwhile.
        final stuck = Completer<void>();
        catalogs.first.onStep = (_) => stuck.future;
        final updates = ExtensionUpdates(
          catalogs: catalogs,
          skipExtensions: false,
        );
        final first = _Context();
        CatalogUpdateReport? firstReport;
        unawaited(updates.runInBackground(first).then((r) => firstReport = r));
        a.flushMicrotasks();
        expect(journal, ['skystream starts', 'skystream step 0']);
        first.cancel(); // given up at its limit
        a.elapse(const Duration(milliseconds: 500));
        expect(
          catalogs.first.passes.single.scope.isCancelled,
          isTrue,
          reason: 'the bridge saw it',
        );
        expect(firstReport, isNull, reason: 'its step has not ended');
        final second = _Context();
        CatalogUpdateReport? secondReport;
        var secondEnded = false;
        unawaited(
          updates.runInBackground(second).then((r) {
            secondReport = r;
            secondEnded = true;
          }),
        );
        a.flushMicrotasks();
        expect([secondEnded, secondReport], [true, null]);
        expect(second.yields, 0);
        expect(_passCounts(catalogs), [1, 0, 0, 0]);
        // The step ends at last, and the run asks no later catalog: its
        // scope was cancelled, so CloudStream reports stopped, unasked.
        stuck.complete();
        a.flushMicrotasks();
        expect(
          [
            for (final system in firstReport!.systems)
              (system.system, system.stopped),
          ],
          [(_sky, false), (_cs, true)],
        );
        expect(_passCounts(catalogs), [1, 0, 0, 0]);
        final third = _Context();
        CatalogUpdateReport? thirdReport;
        unawaited(updates.runInBackground(third).then((r) => thirdReport = r));
        a.flushMicrotasks();
        expect(thirdReport!.completed, isTrue);
        expect(_passCounts(catalogs), [
          1,
          1,
          1,
          1,
        ], reason: "SkyStream's check ended in the first run");
      }),
    );

    test('a background run while a check runs answers null at once, and runs '
        'nothing', () async {
      final journal = <String>[];
      final catalogs = _four(journal);
      final held = Completer<void>();
      catalogs[1].onStep = (_) => held.future;
      final updates = ExtensionUpdates(
        catalogs: catalogs,
        skipExtensions: false,
      );
      final check = updates.checkForUpdates(_cs);
      await Future<void>.delayed(Duration.zero);
      expect(journal.last, 'cloudstream step 0', reason: 'held there');
      final context = _Context();
      expect(await updates.runInBackground(context), isNull);
      expect(context.yields, 0);
      expect(_passCounts(catalogs), [0, 1, 0, 0]);
      held.complete();
      expect((await check).stopped, isFalse);
      expect(_passCounts(catalogs), [0, 1, 0, 0]);
    });
  });

  // Each system's cadence is its own (plan 6C-3, R6).
  group('the cadence', () {
    /// The updates over [catalogs], and each system's stopwatch, in the order
    /// the systems' first whole passes completed.
    (ExtensionUpdates, List<_HandStopwatch>) timed(
      List<_FakeCatalog> catalogs,
    ) {
      final watches = <_HandStopwatch>[];
      return (
        ExtensionUpdates(
          catalogs: catalogs,
          skipExtensions: false,
          newStopwatch: () {
            final watch = _HandStopwatch();
            watches.add(watch);
            return watch;
          },
        ),
        watches,
      );
    }

    void letPass(List<_HandStopwatch> watches, Duration time) {
      for (final watch in watches) {
        watch.elapsed = time;
      }
    }

    test('once a pass completes, the next background run within 6 h runs '
        'nothing', () async {
      final catalogs = _four([]);
      final (updates, watches) = timed(catalogs);
      expect(ExtensionUpdates.cadence, const Duration(hours: 6));
      final first = await updates.runInBackground(_Context());
      expect(first!.completed, isTrue);
      expect([for (final watch in watches) watch.resets], [1, 1, 1, 1]);
      letPass(watches, const Duration(hours: 5, minutes: 59));
      final context = _Context();
      expect(await updates.runInBackground(context), isNull);
      expect(_passCounts(catalogs), [1, 1, 1, 1]);
      expect(context.yields, 0);
      letPass(watches, ExtensionUpdates.cadence);
      final again = await updates.runInBackground(_Context());
      expect(again!.completed, isTrue);
      expect(_passCounts(catalogs), [2, 2, 2, 2]);
    });

    test("a check that completes starts its own system's cadence again, and "
        "no other's", () async {
      final catalogs = _four([]);
      final (updates, watches) = timed(catalogs);
      await updates.runInBackground(_Context());
      letPass(watches, ExtensionUpdates.cadence);
      expect((await updates.checkForUpdates(_nuvio)).stopped, isFalse);
      expect([for (final watch in watches) watch.resets], [1, 1, 2, 1]);
      final next = await updates.runInBackground(_Context());
      expect(
        [for (final system in next!.systems) system.system],
        [_sky, _cs, _stremio],
        reason: 'counted from the check, not from the first pass',
      );
      expect(_passCounts(catalogs), [2, 2, 2, 2]);
    });

    test('a check of one repository leaves the cadence as it is', () async {
      final catalogs = _four([]);
      final (updates, watches) = timed(catalogs);
      await updates.checkForUpdates(_sky, only: 'https://a.test/repo.json');
      expect(watches, isEmpty);
      await updates.runInBackground(_Context());
      expect(_passCounts(catalogs), [2, 1, 1, 1]);
    });

    test('a pass that stops short leaves what it did not complete due, and '
        'that alone', () async {
      final catalogs = _four([]);
      final (updates, watches) = timed(catalogs);
      // A pass completes, and the next one is due.
      await updates.runInBackground(_Context());
      letPass(watches, ExtensionUpdates.cadence);
      // The next is given up at its third system.
      catalogs[2].instead = (_) async =>
          const CatalogSystemReport(system: _nuvio, stopped: true);
      final short = await updates.runInBackground(_Context());
      expect(short!.completed, isFalse);
      expect([for (final watch in watches) watch.resets], [2, 2, 1, 1]);
      // So is a check of it.
      expect((await updates.checkForUpdates(_nuvio)).stopped, isTrue);
      expect(watches[2].resets, 1);
      catalogs[2].instead = null;
      final next = await updates.runInBackground(_Context());
      expect(
        [for (final system in next!.systems) system.system],
        [_nuvio, _stremio],
      );
      expect(_passCounts(catalogs), [2, 2, 4, 2]);
    });

    test('a system that is switched off stays due, and is looked at once it is '
        'on again', () async {
      final catalogs = _four([]);
      final (updates, _) = timed(catalogs);
      catalogs[1].instead = (_) async => const CatalogSystemReport(
        system: _cs,
        skipped: CatalogSkip.switchedOff,
      );
      await updates.runInBackground(_Context());
      expect(updates.stateOf(_sky).last, isNotNull);
      expect(
        updates.stateOf(_cs).last,
        isNull,
        reason: 'nobody looked: its page has a check to make up for',
      );
      catalogs[1].instead = null;
      final next = await updates.runInBackground(_Context());
      expect([for (final system in next!.systems) system.system], [_cs]);
      expect(next.systems.single.skipped, isNull);
      expect(await updates.runInBackground(_Context()), isNull);
    });
  });

  group('safe start', () {
    test('no catalog is asked, and a check and a reading say why', () async {
      final catalogs = _four([]);
      final updates = ExtensionUpdates(
        catalogs: catalogs,
        skipExtensions: true,
      );
      for (final system in _passOrder) {
        final checked = await updates.checkForUpdates(system);
        final read = await updates.readLists(system);
        for (final report in [checked, read]) {
          expect(
            (report.system, report.skipped),
            (system, CatalogSkip.safeStart),
          );
        }
        expect(updates.stateOf(system), const ExtensionPassState());
      }
      // Nor does the background half run anything.
      final context = _Context();
      expect(await updates.runInBackground(context), isNull);
      expect(context.yields, 0);
      expect(_passCounts(catalogs), [0, 0, 0, 0]);
    });
  });

  group('failures', () {
    test('a catalog that throws fails its system alone', () async {
      final journal = <String>[];
      final catalogs = _four(journal);
      final lines = _Lines();
      // An error and an exception, each holding what no log may show.
      catalogs[1].instead = (_) async =>
          throw StateError('k-123 for https://user:pw@repo.test/');
      catalogs[2].instead = (_) async =>
          throw const FormatException('k-456 at https://repo.test/');
      final updates = ExtensionUpdates(
        catalogs: catalogs,
        skipExtensions: false,
        log: lines.call,
      );
      final report = (await updates.runInBackground(_Context()))!;
      expect(_passCounts(catalogs), [1, 1, 1, 1], reason: 'the next runs');
      expect(report.completed, isTrue, reason: 'a failure is no stop');
      final failures = [
        for (final system in report.systems)
          for (final failure in system.failures)
            (system.system, failure.runtimeType, failure.kind, failure.message),
      ];
      expect(failures, [
        (_cs, CatalogUnexpected, 'unexpected', 'StateError'),
        (_nuvio, CatalogUnexpected, 'unexpected', 'FormatException'),
      ]);
      expect(
        [for (final system in report.systems) system.stopped],
        [false, false, false, false],
      );
      expect(lines.lines.where((line) => line.startsWith('warning: ')), [
        'warning: Extension updates: cloudstream failed (StateError)',
        'warning: Extension updates: nuvio failed (FormatException)',
      ]);
      expect(lines.lines.where((line) => !line.startsWith('warning: ')), [
        'Extension updates: the background pass completed; failed: '
            'cloudstream (unexpected), nuvio (unexpected)',
      ], reason: "the pass's line: system names and kinds alone");
      final all = lines.lines.join('\n');
      for (final secret in ['k-123', 'k-456', 'repo.test', 'user:pw']) {
        expect(all, isNot(contains(secret)));
      }
    });

    test('a throw that is a CatalogUnexpected already is the failure as it is, '
        'named by its cause\'s type', () async {
      final journal = <String>[];
      final catalogs = _four(journal);
      final lines = _Lines();
      // A commit that failed, as CloudStream's catalog reports one.
      const thrown = CatalogUnexpected(
        system: _stremio,
        subject: 'stremio',
        cause: FormatException('k-789 at https://addon.test/'),
      );
      catalogs.last.instead = (_) async => throw thrown;
      final updates = ExtensionUpdates(
        catalogs: catalogs,
        skipExtensions: false,
        log: lines.call,
      );
      final report = await updates.checkForUpdates(_stremio);
      expect(identical(report.failures.single, thrown), isTrue);
      expect(thrown.message, 'FormatException');
      expect(lines.lines, [
        'warning: Extension updates: stremio failed (FormatException)',
        'Extension updates: a check of stremio completed; failed: '
            'stremio (unexpected)',
      ]);
      expect(lines.lines.join('\n'), isNot(contains('k-789')));
    });
  });

  // Ruling 2H-58 (M4): the container goes (the error panel's Restart) while a
  // pass runs, on the real provider.
  group('teardown', () {
    /// A container over the app's provider of the pass, on [catalogs], with a
    /// normal start; its log goes to [log], nowhere unless given.
    ProviderContainer containerOver(
      List<_FakeCatalog> catalogs, {
      _Lines? log,
    }) => ProviderContainer(
      overrides: [
        extensionCatalogsProvider.overrideWithValue(
          List<ExtensionCatalog>.of(catalogs),
        ),
        safeStartDecisionProvider.overrideWithValue(SafeStartDecision.normal),
        extensionLogProvider.overrideWithValue(
          log?.call ?? (line, {warning = false}) {},
        ),
      ],
    );

    /// Has [catalog]'s step do work that is no call (a commit, a parse, a
    /// store read), which hears no cancel, until the work answered completes.
    Completer<void> workOf(_FakeCatalog catalog) {
      final work = Completer<void>();
      catalog.onStep = (_) => work.future;
      return work;
    }

    /// Has [catalog]'s step make a call under its pass's scope that waits
    /// until it is cancelled, as a fetch on a silent network does, and gives
    /// the call's scope once it is made.
    Future<CallScope> callOf(_FakeCatalog catalog) {
      final made = Completer<CallScope>();
      catalog.onStep = (_) async {
        final call = CallScope(parent: catalog.passes.last.scope);
        made.complete(call);
        await call.whenCancelled;
        throw ExtensionCancelled(ExtensionId(catalog.system, 'call'));
      };
      return made.future;
    }

    test("a container disposed mid-check ends the check's calls and those that "
        'wait, and nothing runs after it', () async {
      final journal = <String>[];
      final catalogs = _four(journal);
      final calling = callOf(catalogs[1]);
      final container = containerOver(catalogs);
      final updates = container.read(extensionUpdatesProvider);
      final check = updates.checkForUpdates(_cs);
      final waiting = updates.checkForUpdates(_nuvio);
      final reading = updates.readLists(_sky);
      final call = await calling;
      container.dispose();
      expect(call.isCancelled, isTrue);
      expect((await check).stopped, isTrue);
      expect((await waiting).stopped, isTrue);
      expect((await reading).stopped, isTrue);
      expect(_passCounts(catalogs), [0, 1, 0, 0]);
      final context = _Context();
      expect(await updates.runInBackground(context), isNull);
      expect(context.yields, 0);
      expect((await updates.checkForUpdates(_sky)).stopped, isTrue);
      expect((await updates.readLists(_sky)).stopped, isTrue);
      expect(_passCounts(catalogs), [0, 1, 0, 0], reason: 'none asked');
    });

    test(
      "a container disposed mid-run ends the background run's calls",
      () async {
        final journal = <String>[];
        final catalogs = _four(journal);
        final calling = callOf(catalogs[1]);
        final container = containerOver(catalogs);
        final updates = container.read(extensionUpdatesProvider);
        final run = updates.runInBackground(_Context());
        final call = await calling;
        container.dispose();
        expect(call.isCancelled, isTrue);
        final report = await run;
        expect(report!.systems.last.stopped, isTrue);
        expect(_passCounts(catalogs), [1, 1, 0, 0]);
      },
    );

    // Ruling 2H-66: a close that lands while a catalog is between calls.
    test('a container disposed while a catalog is between calls asks no later '
        'catalog: the next system reports stopped, unasked', () async {
      final journal = <String>[];
      final catalogs = _four(journal);
      final work = workOf(catalogs.first);
      final lines = _Lines();
      final container = containerOver(catalogs, log: lines);
      final updates = container.read(extensionUpdatesProvider);
      final run = updates.runInBackground(_Context());
      await Future<void>.delayed(Duration.zero);
      expect(journal, ['skystream starts', 'skystream step 0']);
      container.dispose(); // the error panel's Restart
      work.complete();
      final report = (await run)!;
      expect(
        [for (final system in report.systems) (system.system, system.stopped)],
        [(_sky, false), (_cs, true)],
      );
      expect(report.completed, isFalse);
      expect(_passCounts(catalogs), [
        1,
        0,
        0,
        0,
      ], reason: "no catalog's update runs after the close");
      expect(lines.lines, [
        'Extension updates: the background pass stopped at cloudstream',
      ], reason: 'the stop alone, and no false warning');
    });

    test('a press joined before the close gets the report of the check that '
        'ran, and one made after it a stopped one, at once', () async {
      final catalogs = _four([]);
      final work = workOf(catalogs.first);
      final container = containerOver(catalogs);
      final updates = container.read(extensionUpdatesProvider);
      final first = updates.checkForUpdates(_sky);
      final joined = updates.checkForUpdates(_sky);
      await Future<void>.delayed(Duration.zero);
      container.dispose();
      expect((await updates.checkForUpdates(_sky)).stopped, isTrue);
      expect(identical(joined, first), isTrue);
      work.complete();
      expect(await joined, same(await first));
      expect(_passCounts(catalogs), [1, 0, 0, 0]);
    });

    // Ruling 2H-66 (NB1): a close while a press waits for a background run.
    test(
      'a container disposed while a press waits for a background run to end: '
      'once the run ends, the press reports its system stopped, and asks no '
      'catalog',
      () async {
        final journal = <String>[];
        final catalogs = _four(journal);
        final work = workOf(catalogs.first);
        final container = containerOver(catalogs);
        final updates = container.read(extensionUpdatesProvider);
        final run = updates.runInBackground(_Context());
        await Future<void>.delayed(Duration.zero);
        expect(journal, ['skystream starts', 'skystream step 0']);
        // The press cancels the run, whose step hears no cancel: it waits.
        final check = updates.checkForUpdates(_cs);
        await Future<void>.delayed(Duration.zero);
        container.dispose();
        work.complete();
        final background = await run;
        expect(background!.completed, isFalse);
        expect((await check).stopped, isTrue);
        expect(_passCounts(catalogs), [
          1,
          0,
          0,
          0,
        ], reason: 'the background run asked SkyStream alone, the press none');
      },
    );
  });

  // Ruling 2H-76 (the final review's I2): each fetch of a repository's step
  // is a step of its own, so the scheduler's run limit, 3 min from each
  // step, bounds one fetch. A repository whose eight lists never answer
  // takes four minutes, each list ending at the fetcher's 30 s timeout, and
  // the background pass still reaches every later system. The real catalog
  // runs over [_RealCatalogs]; the other systems' catalogs are fakes that
  // note what they do. Everything runs in one FakeAsync zone, driven between
  // real turns, since a catalog's first pass reads its folder.
  group('a repository whose plugin lists never answer (Ruling 2H-76)', () {
    const repo = 'https://a.test/repo.json';
    final lists = [for (var i = 0; i < 8; i++) 'https://a.test/list-$i.json'];

    // The background pass, as 2H-9's tests build it on the real scheduler,
    // over [catalogs], driven in [fake]'s zone until it reports.
    Future<CatalogUpdateReport> backgroundPass(
      FakeAsync fake,
      List<ExtensionCatalog> catalogs,
    ) async {
      final reports = <CatalogUpdateReport?>[];
      late final void Function() dispose;
      fake.run((_) {
        final foreground = ValueNotifier<bool>(true);
        final player = ValueNotifier<bool>(false);
        final updates = ExtensionUpdates(
          catalogs: catalogs,
          skipExtensions: false,
          newStopwatch: clock.stopwatch,
        );
        final scheduler = AppIdleScheduler(
          foreground: foreground,
          playerOnTop: player,
        );
        final task = RecurringIdleTask(
          scheduler: scheduler,
          foreground: foreground,
          id: 'extensions.update-pass',
          priority: IdlePriority.low,
          floor: const Duration(hours: 1),
          firstDelay: const Duration(seconds: 30),
          runLimit: const Duration(minutes: 3),
          run: (context) async {
            reports.add(await updates.runInBackground(context));
          },
          newStopwatch: clock.stopwatch,
        )..start();
        dispose = () {
          task.dispose();
          scheduler.dispose();
          foreground.dispose();
          player.dispose();
        };
      });
      await _drive(fake, () => reports.isNotEmpty);
      fake.run((_) => dispose());
      return reports.single!;
    }

    // [catalog]'s first pass of a launch, which reconciles its folder, then
    // the repository added while its lists answer; then its lists held.
    Future<void> addRepository(
      FakeAsync fake,
      _RealCatalogs real,
      ExtensionCatalog catalog,
      Map<String, Object?> document,
    ) async {
      var added = false;
      fake.run((_) {
        real.http.answer(repo, document);
        for (final list in lists) {
          real.http.answer(list, <Object?>[]);
        }
        unawaited(() async {
          await catalog.update(_atOnce());
          await catalog.addRepository(repo, scope: CallScope());
          added = true;
        }());
      });
      await _drive(fake, () => added);
      lists.forEach(real.http.hold);
    }

    test(
      "SkyStream's: the background pass completes, reaching CloudStream, "
      'Nuvio and Stremio, and the hanging lists are its failed lists',
      () async {
        final fake = FakeAsync();
        final real = fake.run((_) => _RealCatalogs(fake));
        final skyStream = fake.run((_) => real.skyStream());
        await addRepository(fake, real, skyStream, {
          'name': 'Repo A',
          'packageName': 'repo.a.test',
          'pluginLists': lists,
        });
        final journal = <String>[];

        final report = await backgroundPass(fake, [
          skyStream,
          for (final system in [_cs, _nuvio, _stremio])
            _FakeCatalog(system, journal),
        ]);

        expect(report.completed, isTrue);
        expect(journal, [
          for (final system in [_cs, _nuvio, _stremio]) ...[
            '${system.name} starts',
            '${system.name} step 0',
            '${system.name} ends',
          ],
        ]);
        final sky = report.systems.first;
        expect(sky.system, _sky);
        expect(
          sky.failures.single,
          isA<CatalogUnreachable>().having(
            (e) => e.subject,
            'subject',
            'skystream:a.test',
          ),
          reason: 'every list failed: the first one is the repository\'s error',
        );
        expect(
          real.http.ended,
          lists,
          reason: 'each list sent once, ending at its timeout, in turn',
        );
      },
    );

    test("CloudStream's: the background pass completes, reaching Nuvio and "
        'Stremio, and the hanging lists are its failed lists', () async {
      final fake = FakeAsync();
      final real = fake.run((_) => _RealCatalogs(fake));
      final cloudStream = fake.run((_) => real.cloudStream());
      await addRepository(fake, real, cloudStream, {
        'name': 'Repo A',
        'pluginLists': lists,
      });
      final journal = <String>[];

      final report = await backgroundPass(fake, [
        _FakeCatalog(_sky, journal),
        cloudStream,
        _FakeCatalog(_nuvio, journal),
        _FakeCatalog(_stremio, journal),
      ]);

      expect(report.completed, isTrue);
      expect(journal, [
        for (final system in [_sky, _nuvio, _stremio]) ...[
          '${system.name} starts',
          '${system.name} step 0',
          '${system.name} ends',
        ],
      ]);
      final cs = report.systems[1];
      expect(cs.system, _cs);
      expect(
        cs.failures.single,
        isA<CatalogUnreachable>().having(
          (e) => e.subject,
          'subject',
          'cloudstream:a.test',
        ),
        reason: 'every list failed: the first one is the repository\'s error',
      );
      expect(
        real.http.ended,
        lists,
        reason: 'each list sent once, ending at its timeout, in turn',
      );
    });
  });
}
