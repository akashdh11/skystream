// The `load` row of a SkyStream extension that doesn't load (plan 6C, 6C-R3):
// what it says, that it is one however many of the extension's providers are
// asked, and that it goes as soon as the extension loads again. Each test runs
// real worker isolates on the host QuickJS library.
@Timeout(Duration(seconds: 120))
library;

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show ExtensionSystem;
import 'package:sky_data/sky_data.dart';
import 'package:sky_extensions/sky_extensions.dart';

import 'skystream_rig.dart';

/// A script that loads once its preference `site` is `up`.
const _wants = r'''
if (getPreference('site') !== 'up') throw new Error('its site is down');
function search(q, cb) { cb([item(q)]); }
''';

const _answers = 'function search(q, cb) { cb([item(q)]); }';

/// Three providers of one script.
const _three = {
  'providers': [
    {'id': 'one', 'name': 'One'},
    {'id': 'two', 'name': 'Two'},
    {'id': 'three', 'name': 'Three'},
  ],
};

Future<List<ExtensionFailureRecord>> _rows(SkyRig rig) async => [
  for (final row in await rig.failures.list(system: ExtensionSystem.skystream))
    if (row.kind == ExtensionFailureKinds.load) row,
];

List<SkyStreamProvider> _providersOf(
  SkyRig rig,
  SkyStreamPluginSource source,
) => [
  for (final one
      in rig.runtime.registered
          .singleWhere((one) => one.plugin == source.id)
          .providers!)
    rig.runtime.provider(one.namespace)!,
];

Future<Object?> _ask(SkyStreamProvider provider) =>
    provider.search('q', scope: CallScope());

void main() {
  test('a script that throws as it loads gets one row, with its words, however '
      'many of its providers are asked, and how often', () async {
    final rig = skyRig();
    final source = rig.source(_wants, manifest: _three);
    await rig.runtime.register(source);
    final providers = _providersOf(rig, source);
    expect(providers, hasLength(3));
    await Future.wait([for (final one in providers) failureOf(_ask(one))]);
    for (final one in providers) {
      await failureOf(_ask(one));
    }
    await rig.eventually(() async => (await _rows(rig)).isNotEmpty);
    // Long enough for another write to show.
    await Future<void>.delayed(const Duration(milliseconds: 200));
    final row = (await _rows(rig)).single;
    expect(row.id, source.id);
    expect(row.attempts, 1);
    final told = loadFaultOf(row.message);
    expect(told.fault.code, CatalogFaultCode.loadFailed);
    expect(told.words, contains('its site is down'));
    // Where in the script that was stays in the row, for whoever wrote it.
    expect(told.words, isNot(contains(' at ')));
    expect(row.message, contains(' at '));
  });

  test(
    'a call that throws in a script that loaded is no failed load',
    () async {
      final rig = skyRig();
      final provider = await rig.provider(
        'function search(q, cb) { throw new Error("no such title"); }',
      );
      expect(await failureOf(_ask(provider)), isA<ExtensionFailed>());
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(await _rows(rig), isEmpty);
    },
  );

  test('the row goes once an update loads', () async {
    final rig = skyRig();
    final source = rig.source(_wants);
    await rig.runtime.register(source);
    await failureOf(_ask(_providersOf(rig, source).single));
    await rig.eventually(() async => (await _rows(rig)).isNotEmpty);

    final update = rig.source(
      _answers,
      packageName: source.packageName,
      version: 2,
    );
    await rig.runtime.register(update);
    expect(await _ask(_providersOf(rig, update).single), hasLength(1));
    await rig.eventually(() async => (await _rows(rig)).isEmpty);
  });

  test('an update that fails in its turn is said, and the code it replaced '
      'says nothing more', () async {
    final rig = skyRig();
    final source = rig.source(_answers);
    await rig.runtime.register(source);
    final old = _providersOf(rig, source).single;
    expect(await _ask(old), hasLength(1));

    final update = rig.source(
      'throw new Error("the second is worse");',
      packageName: source.packageName,
      version: 2,
    );
    await rig.runtime.register(update);
    await failureOf(_ask(_providersOf(rig, update).single));
    await rig.eventually(() async => (await _rows(rig)).isNotEmpty);
    final row = (await _rows(rig)).single;
    expect(loadFaultOf(row.message).words, contains('the second is worse'));
  });

  test('the code an update replaced, whose load fails after it, says '
      'nothing', () async {
    final rig = skyRig();
    final source = rig.source(
      'const end = Date.now() + 3000; while (Date.now() < end) {}'
      'throw new Error("the first was no good");',
    );
    await rig.runtime.register(source);
    final asked = failureOf(_ask(_providersOf(rig, source).single));
    await rig.eventually(() => rig.loadsSent > 0);

    await rig.runtime.register(
      rig.source(_answers, packageName: source.packageName, version: 2),
    );
    expect(await asked, isA<ExtensionFailed>(), reason: 'it was running');
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(await _rows(rig), isEmpty);
  });

  test('registered again as it is, one that failed loads again only when its '
      'row was taken away since, as the switch does', () async {
    final rig = skyRig();
    final source = rig.source(_wants);
    await rig.runtime.register(source);
    final provider = _providersOf(rig, source).single;
    await failureOf(_ask(provider));
    await rig.eventually(() async => (await _rows(rig)).isNotEmpty);
    final loads = rig.loadsSent;

    await rig.runtime.register(source);
    await Future<void>.delayed(const Duration(milliseconds: 200));
    await failureOf(_ask(provider));
    expect(rig.loadsSent, loads);

    await rig.failures.clear(source.id, kind: ExtensionFailureKinds.load);
    await rig.runtime.register(source);
    await Future<void>.delayed(const Duration(milliseconds: 200));
    await failureOf(_ask(provider));
    expect(rig.loadsSent, greaterThan(loads));
    await rig.eventually(() async => (await _rows(rig)).isNotEmpty);
    expect((await _rows(rig)).single.attempts, 1);
  });

  test('the row goes in the next run of the app, once the extension '
      'loads', () async {
    final rig = skyRig();
    final source = rig.source(_answers);
    await rig.failures.record(
      source.id,
      ExtensionFailureKinds.load,
      storedLoadFault(CatalogFaultCode.loadFailed, 'Error: its site is down'),
    );
    await rig.runtime.register(source);
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(await _rows(rig), hasLength(1), reason: 'nothing loaded it yet');
    expect(await _ask(_providersOf(rig, source).single), hasLength(1));
    await rig.eventually(() async => (await _rows(rig)).isEmpty);
  });

  test('another try that fails counts one more, and one that works takes the '
      'row away before it ends', () async {
    final rig = skyRig();
    final source = rig.source(_wants);
    await rig.runtime.register(source);
    Future<void> again() =>
        rig.runtime.loadAgain(source.packageName, scope: CallScope());
    await failureOf(again());
    expect((await _rows(rig)).single.attempts, 1);
    await failureOf(again());
    expect((await _rows(rig)).single.attempts, 2);

    await rig.data.set('${source.packageName}:site', 'up');
    rig.runtime.preferencesChanged(source.packageName);
    await again();
    expect(await _rows(rig), isEmpty);
  });

  test('another try whose worker never starts is said, but not of the code an '
      'update has put in its place meanwhile', () async {
    for (final updated in [false, true]) {
      final rig = skyRig();
      final source = rig.source(_answers);
      await rig.runtime.register(source);
      final gate = rig.spawnGate = Completer<void>();
      final again = failureOf(
        rig.runtime.loadAgain(source.packageName, scope: CallScope()),
      );
      await pumpEventQueue();
      if (updated) {
        await rig.runtime.register(
          rig.source(_answers, packageName: source.packageName, version: 2),
        );
      }
      gate.completeError(StateError('no worker'));
      expect(await again, isA<ExtensionCrashed>(), reason: '$updated');
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(await _rows(rig), hasLength(updated ? 0 : 1), reason: '$updated');
    }
  });

  test('a script that never ends its load is one that takes too long, not one '
      'that threw', () async {
    final owner = skyId('com.test.slot');
    final told = <ExtensionFailure?>[];
    final rig = skyRig();
    final slot = SkyStreamSlot(
      pool: rig.pool,
      owner: owner,
      loadTold: told.add,
    );
    final ref = await slot.open();
    final late = ExtensionTimedOut(owner, const Duration(seconds: 30));
    slot.rememberLoadFailure(ref, 'one', 'text', late);
    expect(told, [same(late)]);
    expect(
      loadFaultOf(storedLoadFailure(late)).fault.code,
      CatalogFaultCode.timeout,
    );
  });

  test('a slot tells that all works again once a call answers after one that '
      'ran out of memory', () async {
    final owner = skyId('com.test.slot');
    final told = <ExtensionFailure?>[];
    final rig = skyRig();
    final slot = SkyStreamSlot(
      pool: rig.pool,
      owner: owner,
      loadTold: told.add,
    );
    final ref = await slot.open();
    slot.noteLoaded(ref, 'one');
    expect(told, [null]);

    Future<void> runsOut() =>
        failureOf(slot.use(() async => throw ExtensionOutOfMemory(owner, 64)));
    await runsOut();
    slot.noteLoaded(ref, 'one');
    expect(told, [null], reason: 'the script is loaded, as it was');
    await failureOf(slot.use(() async => throw ExtensionFailed(owner, 'no')));
    expect(told, [null]);
    await slot.use(() async => 'an answer');
    await slot.use(() async => 'another');
    expect(told, [null, null]);

    // Not while another namespace doesn't load, and not for a slot that has
    // been closed since.
    await runsOut();
    slot.rememberLoadFailure(ref, 'one', 'text', ExtensionFailed(owner, 'no'));
    await slot.use(() async => 'an answer');
    expect(told, hasLength(3));
    await slot.refresh();
    await slot.use(() async => 'an answer');
    expect(told, hasLength(3));

    // Nor of a call that began before a refresh and ends after it: what it
    // says is of the slot that is gone.
    final late = Completer<String>();
    final answer = slot.use(() => late.future);
    final late2 = Completer<String>();
    final runOut = failureOf(slot.use(() => late2.future));
    await slot.refresh();
    late2.completeError(ExtensionOutOfMemory(owner, 64));
    await runOut;
    await slot.use(() async => 'an answer');
    expect(told, hasLength(3), reason: 'the new slot ran out of nothing');
    await runsOut();
    late.complete('late');
    await answer;
    expect(told, hasLength(3), reason: 'an answer of the old slot');
    await slot.use(() async => 'an answer');
    expect(told, hasLength(4));
  });

  test('a slot tells nothing to work while the last load of one of its '
      'namespaces failed, in whatever way', () async {
    final owner = skyId('com.test.slot');
    for (final failure in <ExtensionFailure>[
      ExtensionOutOfMemory(owner, 64),
      ExtensionTooLarge(owner, 512, 256),
      ExtensionTimedOut(owner, const Duration(seconds: 30)),
    ]) {
      final told = <ExtensionFailure?>[];
      final rig = skyRig();
      final slot = SkyStreamSlot(
        pool: rig.pool,
        owner: owner,
        loadTold: told.add,
      );
      final ref = await slot.open();
      slot.noteLoaded(ref, 'one');
      expect(told, [null]);

      // The load's failure is the call's, which waited for it.
      await failureOf(
        slot.use(() async {
          slot.rememberLoadFailure(ref, 'two', 'text', failure);
          throw failure;
        }),
      );
      final before = told.length;
      slot.noteLoaded(ref, 'one');
      await slot.use(() async => 'an answer of the first');
      expect(told, hasLength(before), reason: '$failure: two still fails');

      slot.noteLoaded(ref, 'two');
      await slot.use(() async => 'an answer of the second');
      expect(told, hasLength(before + 1), reason: '$failure');
      expect(told.last, isNull);

      // The same when nobody waited for the load any more.
      told.clear();
      slot
        ..rememberLoadFailure(ref, 'two', 'text', failure)
        ..noteLoaded(ref, 'two');
      await slot.use(() async => 'an answer');
      expect(told.last, isNull, reason: '$failure');
    }
  });

  test('a slot tells the first failure of its loads, or that they work, once; '
      'another try and another open begin anew', () async {
    final owner = skyId('com.test.slot');
    final told = <ExtensionFailure?>[];
    final rig = skyRig();
    final slot = SkyStreamSlot(
      pool: rig.pool,
      owner: owner,
      loadTold: told.add,
    );
    final ref = await slot.open();
    final first = ExtensionFailed(owner, 'first');
    slot
      ..noteLoaded(ref, 'one')
      ..noteLoaded(ref, 'two');
    expect(told, [null], reason: 'one namespace, then another');
    slot
      ..rememberLoadFailure(ref, 'one', 'text', first)
      ..rememberLoadFailure(ref, 'two', 'text', ExtensionFailed(owner, 'next'))
      ..noteLoaded(ref, 'three');
    expect(told, [null, same(first)], reason: 'one that failed is failed');
    expect(slot.toldLoadFailed, isTrue);

    slot.forgetLoadFailures();
    expect(slot.toldLoadFailed, isFalse);
    slot.noteLoaded(ref, 'one');
    expect(told, [null, same(first), null]);

    // Of the pool's failures, and of a worker that ended, it tells nothing.
    slot.forgetLoadFailures();
    for (final failure in <ExtensionFailure>[
      ExtensionOutOfMemory(owner, 64),
      ExtensionTooLarge(owner, 512, 256),
      ExtensionCrashed(owner, 'worker'),
      ExtensionCancelled(owner),
    ]) {
      slot.rememberLoadFailure(ref, 'one', 'text', failure);
    }
    expect(told, hasLength(3));

    // What a slot closed since answers late.
    await slot.refresh();
    slot
      ..rememberLoadFailure(ref, 'one', 'text', first)
      ..noteLoaded(ref, 'two');
    expect(told, hasLength(3));
    slot.noteLoaded(await slot.open(), 'two');
    expect(told, hasLength(4));
  });
}
