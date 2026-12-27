// A Nuvio run's memory (Ruling 2E-81), end to end on real QuickJS (see
// nuvio_rig.dart): the rig's pool has the low class's policy on a 1 GB
// device, a 64 MB start and a 256 MB safe maximum, so a run's slot opens at
// v2's 96 MB. A run that runs out of memory goes again, whole, in a fresh
// slot at its scraper's raised limit, and fails ExtensionTooLarge past the
// safe maximum, with the pool's failure row. The final review's probes M1 to
// M5 are here, with the outcomes they now have.
@Timeout(Duration(seconds: 180))
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_extensions/sky_extensions.dart';

import 'nuvio_rig.dart';

void main() {
  group('the final review\'s probes (Ruling 2E-81)', () {
    test('M1: out of memory after an await climbs 96, 192 and 256 MB, then '
        'fails ExtensionTooLarge, with the failure row', () async {
      final rig = _rig();
      final [id] = rig.register([rig.scraper('oomasync', _m1)]);
      final last = (await rig.fanOut(movie('1'))).last;
      _expectTooLarge(statusOf(last, id));
      expect(_slotsOf(rig, id), 3, reason: 'at 96, 192 and 256 MB');
      await _expectFinalRow(rig, id);
      expect(rig.pool.debugStartMbOf(id, JsSlotKind.nuvio), 256);
    });

    test('M2: out of memory with no await, likewise', () async {
      final rig = _rig();
      final [id] = rig.register([rig.scraper('oomsync', _m2)]);
      final last = (await rig.fanOut(movie('1'))).last;
      _expectTooLarge(statusOf(last, id));
      expect(_slotsOf(rig, id), 3);
      await _expectFinalRow(rig, id);
    });

    test('M1 with nothing left: a run that fills the last bytes after an '
        'await fails ExtensionTooLarge too, and not at its time', () async {
      final rig = _rig();
      final [id] = rig.register([rig.scraper('oomfull', _m1Full)]);
      final last = (await rig.fanOut(movie('1'))).last;
      _expectTooLarge(statusOf(last, id));
      expect(_slotsOf(rig, id), 3);
      await _expectFinalRow(rig, id);
    });

    test('M3: a scraper holding about 75 MB answers at the floor, on run 1 '
        'and on run 2, in one slot each', () async {
      final rig = _rig();
      final [id] = rig.register([rig.scraper('eighty', _m3)]);
      final first = (await rig.fanOut(movie('1'))).last;
      expect(statusOf(first, id).outcome, NuvioRunOutcome.links);
      expect(first.streams.single.title, 'n70000');
      final second = (await rig.fanOut(movie('2'))).last;
      expect(statusOf(second, id).outcome, NuvioRunOutcome.links);
      expect(_slotsOf(rig, id), 2, reason: 'one slot per run');
      expect(_shortOfMemory(rig), isEmpty);
      expect(await rig.failures.list(), isEmpty);
    });

    test('M4 (the control): the same scraper with the start at 96 MB '
        'answers', () async {
      final rig = _rig(jsHeapStartMb: 96);
      final [id] = rig.register([rig.scraper('eighty', _m3)]);
      final last = (await rig.fanOut(movie('1'))).last;
      expect(statusOf(last, id).outcome, NuvioRunOutcome.links);
      expect(_slotsOf(rig, id), 1);
    });

    test('M5: out of memory at its top level, under the install script, '
        'climbs as a call does, then fails ExtensionTooLarge', () async {
      final rig = _rig();
      final [id] = rig.register([rig.scraper('oomtop', _m5)]);
      final last = (await rig.fanOut(movie('1'))).last;
      _expectTooLarge(statusOf(last, id));
      expect(_slotsOf(rig, id), 3);
      await _expectFinalRow(rig, id);
    });
  });

  group('the floor (Ruling 2E-81)', () {
    test('a scraper holding about 80 MB answers on the low class at the '
        'floor, in one slot, with nothing raised', () async {
      final rig = _rig();
      expect(rig.pool.debugStartMbOf(rig.idOf('x'), JsSlotKind.nuvio), 96);
      final [id] = rig.register([rig.scraper('held', _holding(80))]);
      final last = (await rig.fanOut(movie('1'))).last;
      expect(statusOf(last, id).outcome, NuvioRunOutcome.links);
      expect(last.streams.single.title, 'held 80');
      expect(_slotsOf(rig, id), 1);
      expect(_shortOfMemory(rig), isEmpty);
      expect(rig.pool.debugStartMbOf(id, JsSlotKind.nuvio), 96);
    });
  });

  group('a run that runs out of memory goes again in a fresh slot '
      '(Ruling 2E-81)', () {
    test('one that needs more than the floor answers after a climb, and its '
        'next run opens at the raised limit, in one slot', () async {
      final rig = _rig();
      final [id] = rig.register([rig.scraper('big', _holding(150))]);
      final first = (await rig.fanOut(movie('1'))).last;
      expect(statusOf(first, id).outcome, NuvioRunOutcome.links);
      expect(first.streams.single.title, 'held 150');
      expect(_slotsOf(rig, id), 2, reason: 'at 96 MB, then at 192 MB');
      expect(_shortOfMemory(rig), [
        '${id.label} ran short of memory at 96 MB; its next runtime opens at '
            '192 MB',
      ]);
      // The run answered: no failure row (Ruling 2E-86).
      await _expectNoRow(rig, id);
      expect(rig.pool.debugStartMbOf(id, JsSlotKind.nuvio), 192);
      expect(
        rig.pool.debugStartMbOf(rig.idOf('other'), JsSlotKind.nuvio),
        96,
        reason: "another scraper's runs keep the floor",
      );
      final second = (await rig.fanOut(movie('2'))).last;
      expect(statusOf(second, id).outcome, NuvioRunOutcome.links);
      expect(_slotsOf(rig, id), 3, reason: 'the next run ran once');
      expect(_shortOfMemory(rig), hasLength(1));
    });

    test('a climb that answers leaves no failure row, so the Settings badge '
        'counts none for it (Ruling 2E-86)', () async {
      final rig = _rig();
      final [id] = rig.register([rig.scraper('climbs', _holding(150))]);
      final last = (await rig.fanOut(movie('1'))).last;
      expect(statusOf(last, id).outcome, NuvioRunOutcome.links);
      expect(_slotsOf(rig, id), 2, reason: 'it climbed once');
      await _expectNoRow(rig, id);
      expect(await rig.failures.list(), isEmpty);
      expect(await rig.failures.watchCount().first, 0);
    });

    test('the run that goes again finds a fresh realm: none of the failed '
        "run's globals, and its fetch already ended", () async {
      final rig = _rig();
      final liveAtArrival = <int>[];
      rig.http.route('https://held.test/x', (request, scope) async {
        liveAtArrival.add(
          [
                for (final sent in rig.http.to('held.test'))
                  if (!sent.scope.isCancelled) sent,
              ].length -
              1,
        );
        await scope.whenCancelled;
        throw const ExtensionHttpException('the request was cancelled');
      });
      final [id] = rig.register([rig.scraper('fresh', _leavesState(150))]);
      final last = (await rig.fanOut(movie('1'))).last;
      expect(statusOf(last, id).outcome, NuvioRunOutcome.links);
      expect(last.streams.single.title, 'global:undefined');
      expect(_slotsOf(rig, id), 2);
      expect(liveAtArrival, [
        0,
        0,
      ], reason: "the failed run's fetch had ended before the run went again");
    });

    test('it keeps its place at the gate: on the low class, the next '
        "scraper's run waits for the whole climb", () async {
      final rig = _rig();
      final [big, small] = rig.register([
        rig.scraper('big', _holding(150)),
        rig.scraper('small', oneStream('small')),
      ]);
      // The second scraper's code comes once the first holds the gate's one
      // place, so it is the one that waits.
      rig.http.route('https://repo.test/small.js', (request, scope) async {
        await rig.eventually(() => rig.bridge.opened.isNotEmpty);
        return respond(request, body: oneStream('small'));
      });
      final snapshots = await rig.fanOut(movie('1'));
      final last = snapshots.last;
      expect(statusOf(last, big).outcome, NuvioRunOutcome.links);
      expect(statusOf(last, small).outcome, NuvioRunOutcome.links);
      expect(rig.bridge.opened, [big, big, small]);
      // Its status was running throughout: running, then links, once each.
      final outcomes = [
        for (final snapshot in snapshots) statusOf(snapshot, big).outcome,
      ];
      expect(outcomes.toSet().toList(), [
        NuvioRunOutcome.pending,
        NuvioRunOutcome.running,
        NuvioRunOutcome.links,
      ]);
      expect(
        outcomes.where((outcome) => outcome == NuvioRunOutcome.running),
        hasLength(1),
        reason: 'told running once, not once a slot',
      );
    });

    test('one that needs more than the safe maximum fails ExtensionTooLarge, '
        'with the failure row; the worker lives, and the next scraper '
        'runs', () async {
      final rig = _rig();
      final [huge, next] = rig.register([
        rig.scraper('huge', _holding(300)),
        rig.scraper('next', oneStream('next')),
      ]);
      final last = (await rig.fanOut(movie('1'), only: {huge})).last;
      _expectTooLarge(statusOf(last, huge));
      expect(_slotsOf(rig, huge), 3);
      await _expectFinalRow(rig, huge);
      expect(_shortOfMemory(rig), hasLength(2));
      final spawned = rig.spawns;
      final after = (await rig.fanOut(movie('1'), only: {next})).last;
      expect(statusOf(after, next).outcome, NuvioRunOutcome.links);
      expect(rig.spawns, spawned, reason: 'no worker was started again');
      expect(rig.reports, isEmpty);
      expect(rig.pool.stats.abandonedIsolates, 0);
      // A later run of the scraper opens at the safe maximum, and fails at
      // once.
      final again = (await rig.fanOut(movie('2'), only: {huge})).last;
      _expectTooLarge(statusOf(again, huge));
      expect(_slotsOf(rig, huge), 4);
      await _expectFinalRow(rig, huge, attempts: 2);
    });

    test('a settings run gets the same: one climbs and answers its form, one '
        'too large fails ExtensionTooLarge', () async {
      final rig = _rig();
      final [form, huge] = rig.register([
        rig.scraper('form', _settingsHolding(150)),
        rig.scraper('hugeform', _settingsHolding(300)),
      ]);
      final layout = await rig.runtime.settingsLayout(form, scope: CallScope());
      expect(layout.single.key, 'held 150');
      expect(_slotsOf(rig, form), 2);
      expect(rig.pool.debugStartMbOf(form, JsSlotKind.nuvio), 192);
      await _expectNoRow(rig, form);
      await expectLater(
        rig.runtime.settingsLayout(huge, scope: CallScope()),
        throwsA(_tooLarge),
      );
      expect(_slotsOf(rig, huge), 3);
      await _expectFinalRow(rig, huge);
    });

    test('a cancel while the run goes again ends it, with no further '
        'run', () async {
      final rig = _rig();
      rig.http.hold('https://held.test/x');
      final [id] = rig.register([rig.scraper('slow', _thenFetch(150))]);
      final scope = CallScope();
      final done = rig.fanOut(movie('1'), scope: scope);
      // Its second run is past its memory, and waits on its fetch.
      await rig.eventually(() => rig.http.to('held.test').isNotEmpty);
      expect(_slotsOf(rig, id), 2);
      scope.cancel();
      await done;
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(_slotsOf(rig, id), 2, reason: 'no run went again');
      expect(rig.bridge.open, 0, reason: 'its slot closed');
      expect(rig.http.to('held.test').single.scope.isCancelled, isTrue);
    });
  });

  group("QuickJS's out-of-memory shapes (Rulings 2E-81 and 2E-87)", () {
    // QuickJS-ng throws an out of memory as `InternalError: out of memory`,
    // as its regexp engine's `out of memory in regexp execution`, as an
    // InternalError with no message or with `Invalid error message`, or as
    // `null` (the wrapper's doc). Each, thrown here on purpose, reads as out
    // of memory at every limit, so the run climbs to the safe maximum.
    for (final (name, thrown) in [
      ('InternalError: out of memory', "new InternalError('out of memory')"),
      (
        'out of memory in regexp execution',
        "new InternalError('out of memory in regexp execution')",
      ),
      ('an InternalError with no message', 'new InternalError()'),
      ('Invalid error message', "new InternalError('Invalid error message')"),
      ('null', 'null'),
    ]) {
      test('$name, from getStreams and from the top level', () async {
        final rig = _rig();
        final [call, top] = rig.register([
          rig.scraper(
            'call',
            'module.exports = { getStreams: function () { throw $thrown; } };',
          ),
          rig.scraper('top', 'throw $thrown;'),
        ]);
        final last = (await rig.fanOut(movie('1'))).last;
        _expectTooLarge(statusOf(last, call));
        _expectTooLarge(statusOf(last, top));
        expect(_slotsOf(rig, call), 3);
        expect(_slotsOf(rig, top), 3);
      });
    }

    test('a scraper that throws null itself reads so too: its null and '
        "QuickJS's cannot be told apart once its frames are gone", () async {
      final rig = _rig();
      final [id] = rig.register([
        rig.scraper(
          'nullish',
          'module.exports = { getStreams: async function () { '
              'await 0; throw null; } };',
        ),
      ]);
      final last = (await rig.fanOut(movie('1'))).last;
      _expectTooLarge(statusOf(last, id));
    });

    test('R1: a regexp that runs out of memory in getStreams climbs to '
        'ExtensionTooLarge, with the failure row', () async {
      final rig = _rig();
      final [id] = rig.register([rig.scraper('regexp', _r1Streams)]);
      final last = (await rig.fanOut(movie('1'))).last;
      _expectTooLarge(statusOf(last, id));
      expect(_slotsOf(rig, id), 3);
      await _expectFinalRow(rig, id);
    });

    test('R1: a regexp that runs out of memory in onSettings climbs to '
        'ExtensionTooLarge, with the failure row', () async {
      final rig = _rig();
      final [id] = rig.register([rig.scraper('regexpform', _r1Settings)]);
      await expectLater(
        rig.runtime.settingsLayout(id, scope: CallScope()),
        throwsA(_tooLarge),
      );
      expect(_slotsOf(rig, id), 3);
      await _expectFinalRow(rig, id);
    });

    test("R3, accepted (Ruling 2E-87): a scraper's own out-of-memory text "
        'climbs from its top level, where the throw keeps the text and the '
        "worker's rule reads it as memory (2D's); from getStreams it stays "
        'its own failure', () async {
      final rig = _rig();
      final [top, error, call] = rig.register([
        rig.scraper('owntop', "throw 'InternalError: out of memory';"),
        rig.scraper(
          'ownerror',
          "throw new Error('InternalError: out of memory, said the site');",
        ),
        rig.scraper(
          'owncall',
          'module.exports = { getStreams: function () { '
              "throw 'InternalError: out of memory'; } };",
        ),
      ]);
      final last = (await rig.fanOut(movie('1'))).last;
      for (final id in [top, error]) {
        _expectTooLarge(statusOf(last, id));
        expect(_slotsOf(rig, id), 3, reason: id.label);
        await _expectFinalRow(rig, id);
      }
      expect(statusOf(last, call).failure, isA<ExtensionFailed>());
      expect(_messageOf(last, call), 'InternalError: out of memory');
      expect(_slotsOf(rig, call), 1);
      await _expectNoRow(rig, call);
    });

    test("other throws stay the scraper's own failure, in one slot", () async {
      final rig = _rig();
      final cases = {
        'long': "throw new InternalError('string too long');",
        'error': "throw new Error('out of memory');",
        'text': "throw 'InternalError: out of memory';",
        'undef': 'throw undefined;',
      };
      final ids = rig.register([
        for (final MapEntry(:key, :value) in cases.entries)
          rig.scraper(
            key,
            'module.exports = { getStreams: function () { $value } };',
          ),
      ]);
      final last = (await rig.fanOut(movie('1'))).last;
      for (final id in ids) {
        expect(
          statusOf(last, id).failure,
          isA<ExtensionFailed>(),
          reason: id.label,
        );
        expect(_slotsOf(rig, id), 1, reason: id.label);
      }
      expect(_messageOf(last, ids[0]), 'string too long');
      expect(_messageOf(last, ids[1]), 'out of memory');
      expect(_messageOf(last, ids[2]), 'InternalError: out of memory');
      expect(_messageOf(last, ids[3]), 'undefined');
      expect(_shortOfMemory(rig), isEmpty);
      expect(await rig.failures.list(), isEmpty);
    });
  });
}

NuvioRig _rig({int jsHeapStartMb = 64}) => nuvioRig(
  runBudget: const Duration(seconds: 20),
  jsHeapStartMb: jsHeapStartMb,
);

/// How many slots were opened for [id]: one per run.
int _slotsOf(NuvioRig rig, ExtensionId id) =>
    rig.bridge.opened.where((owner) => owner == id).length;

/// The pool's lines about a scraper's raised limit.
List<String> _shortOfMemory(NuvioRig rig) => [
  for (final line in rig.poolLogs)
    if (line.contains('ran short of memory')) line,
];

String? _messageOf(NuvioStreamsProgress progress, ExtensionId id) =>
    statusOf(progress, id).failure?.message;

final Matcher _tooLarge = isA<ExtensionTooLarge>()
    .having((failure) => failure.neededMb, 'neededMb', 512)
    .having((failure) => failure.safeMaxMb, 'safeMaxMb', 256);

/// [status] failed as too large for this device: it needs twice the 256 MB
/// safe maximum it failed at.
void _expectTooLarge(NuvioScraperStatus status) {
  expect(status.outcome, NuvioRunOutcome.failed);
  expect(status.failure, _tooLarge);
}

/// [id]'s rows in the rig's failure store.
Future<List<ExtensionFailureRecord>> _rowsOf(
  NuvioRig rig,
  ExtensionId id,
) async => [
  for (final row in await rig.failures.list())
    if (row.id == id) row,
];

/// The pool's one failure row of kind `load` for [id], once written, with
/// [attempts]: one for each run that failed for memory at its end, too large,
/// and none for a run that went again (Ruling 2E-86). Long enough after it
/// for another write to show.
Future<void> _expectFinalRow(
  NuvioRig rig,
  ExtensionId id, {
  int attempts = 1,
}) async {
  await rig.eventually(() async => (await _rowsOf(rig, id)).isNotEmpty);
  await Future<void>.delayed(const Duration(milliseconds: 200));
  final row = (await _rowsOf(rig, id)).single;
  expect(row.kind, ExtensionFailureKinds.load);
  expect(loadFaultOf(row.message).fault.code, CatalogFaultCode.memory);
  expect(row.attempts, attempts, reason: 'one write for each run that ended');
}

/// No failure row for [id], long after the run's end, when a write would have
/// shown.
Future<void> _expectNoRow(NuvioRig rig, ExtensionId id) async {
  await Future<void>.delayed(const Duration(milliseconds: 200));
  expect(await _rowsOf(rig, id), isEmpty);
}

// -- Scrapers ------------------------------------------------------------------

/// The final review's M1: out of memory after an await.
const _m1 = r'''
module.exports = { getStreams: async function () {
  await Promise.resolve();
  var keep = [];
  for (var i = 0; i < 2000000; i++) keep.push('x'.repeat(1000) + i);
  return [{ url: 'https://cdn.test/a', name: 'a' + keep.length }];
} };
''';

/// M1 with ever smaller pieces, until no room is left for the smallest. How
/// much M1 leaves is the C library's chance: on Linux it was too little for
/// the engine to queue the failure, which was then lost.
const _m1Full = r'''
module.exports = { getStreams: async function () {
  await Promise.resolve();
  var keep = null, failed;
  for (var size = 65536; size >= 1; size = size >> 1) {
    try {
      for (;;) keep = { next: keep, held: 'x'.repeat(size) + size };
    } catch (e) { failed = e; }
  }
  throw failed;
} };
''';

/// The final review's M2: out of memory with no await.
const _m2 = r'''
module.exports = { getStreams: function () {
  var keep = [];
  for (var i = 0; i < 2000000; i++) keep.push('x'.repeat(1000) + i);
  return [{ url: 'https://cdn.test/a', name: 'a' + keep.length }];
} };
''';

/// The final review's M3 and M4: about 75 MB held across an await.
const _m3 = r'''
module.exports = { getStreams: async function () {
  await Promise.resolve();
  var keep = [];
  for (var i = 0; i < 70000; i++) keep.push('x'.repeat(1000) + i);
  return [{ url: 'https://cdn.test/a', name: 'n' + keep.length }];
} };
''';

/// The final review's M5: out of memory at the top level.
const _m5 = r'''
var keep = [];
for (var i = 0; i < 2000000; i++) keep.push('x'.repeat(1000) + i);
module.exports = { getStreams: function () { return []; } };
''';

/// Holds [mb] MiB in typed arrays across an await, then answers one stream
/// named by what it holds.
String _holding(int mb) =>
    '''
module.exports = { getStreams: async function () {
  var keep = [];
  for (var i = 0; i < $mb; i++) keep.push(new Uint8Array(1024 * 1024));
  await Promise.resolve();
  return [{ url: 'https://cdn.test/held', name: 'held ' + keep.length }];
} };
''';

/// Sets a global, leaves a fetch in flight and a timer pending, then holds
/// [mb] MiB, and answers with what it saw of a run before it.
String _leavesState(int mb) =>
    '''
module.exports = { getStreams: function () {
  var seen = typeof globalThis.leftBehind;
  globalThis.leftBehind = 'here';
  fetch('https://held.test/x');
  setTimeout(function () { globalThis.timerRan = true; }, 0);
  var keep = [];
  for (var i = 0; i < $mb; i++) keep.push(new Uint8Array(1024 * 1024));
  return [{ url: 'https://cdn.test/fresh', name: 'global:' + seen }];
} };
''';

/// Holds [mb] MiB, then waits on a fetch.
String _thenFetch(int mb) =>
    '''
module.exports = { getStreams: async function () {
  var keep = [];
  for (var i = 0; i < $mb; i++) keep.push(new Uint8Array(1024 * 1024));
  await fetch('https://held.test/x');
  return [{ url: 'https://cdn.test/never', name: String(keep.length) }];
} };
''';

/// The final re-review's R1, from getStreams: `/(a|b)*c/` over 24 MiB of
/// `a`, whose backtracking outgrows every limit up to the safe maximum.
/// QuickJS-ng throws that as `InternalError: out of memory in regexp
/// execution` (`quickjs.c:49788` and `:50006`).
const _r1Streams = r'''
module.exports = { getStreams: async function () {
  await Promise.resolve();
  var s = 'a'.repeat(24 * 1024 * 1024);
  var hit = /(a|b)*c/.test(s);
  return [{ url: 'https://cdn.test/a', name: 'n' + hit }];
} };
''';

/// R1 from `onSettings`.
const _r1Settings = r'''
module.exports = {
  getStreams: function () { return []; },
  onSettings: async function () {
    await Promise.resolve();
    var s = 'a'.repeat(24 * 1024 * 1024);
    var hit = /(a|b)*c/.test(s);
    return [{ type: 'toggle', key: 'hit ' + hit, label: 'Hit' }];
  }
};
''';

/// A settings form whose one field is named by the [mb] MiB its
/// `onSettings` holds.
String _settingsHolding(int mb) =>
    '''
module.exports = {
  getStreams: function () { return []; },
  onSettings: async function () {
    var keep = [];
    for (var i = 0; i < $mb; i++) keep.push(new Uint8Array(1024 * 1024));
    return [{ type: 'toggle', key: 'held ' + keep.length, label: 'Held' }];
  }
};
''';
