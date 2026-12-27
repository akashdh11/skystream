// One SkyStream package's slot (plan 2D-12): what it remembers of a load that
// failed (Ruling 2D-46), how its open fails (the first open's preference
// read), and how it closes once its calls in flight end (plan 2H-5, Ruling
// 2H-17). Each test runs real worker isolates on the host QuickJS library.
@Timeout(Duration(seconds: 120))
library;

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_extensions/sky_extensions.dart';

import 'skystream_rig.dart';

void main() {
  group('a load that failed (Ruling 2D-46)', () {
    test('only ExtensionFailed is remembered, by namespace and text, for the '
        'slot that is open', () async {
      final rig = skyRig();
      final owner = skyId('com.test.slot');
      final slot = SkyStreamSlot(pool: rig.pool, owner: owner);
      final ref = await slot.open();
      for (final failure in <ExtensionFailure>[
        ExtensionTimedOut(owner, const Duration(seconds: 30)),
        ExtensionCancelled(owner),
        ExtensionOutOfMemory(owner, 64),
        ExtensionTooLarge(owner, 512, 256),
        ExtensionCrashed(owner, 'worker'),
        ExtensionNetworkFailed(owner, 'no route'),
        ExtensionNeedsPerson(owner, 'site.test'),
      ]) {
        slot.rememberLoadFailure(ref, 'ns', 'text', failure);
        expect(slot.loadFailureOf('ns', 'text'), isNull, reason: failure.kind);
      }
      final failed = ExtensionFailed(owner, 'SyntaxError: unexpected end');
      slot.rememberLoadFailure(ref, 'ns', 'text', failed);
      expect(slot.loadFailureOf('ns', 'text'), same(failed));
      expect(
        slot.loadFailureOf('ns', 'other text'),
        isNull,
        reason: 'another text of the namespace loads afresh',
      );
      expect(slot.loadFailureOf('other', 'text'), isNull);
    });

    test('refresh and close forget it, and a failure of a slot refreshed since '
        'is not kept', () async {
      final rig = skyRig();
      final owner = skyId('com.test.slot');
      final slot = SkyStreamSlot(pool: rig.pool, owner: owner);
      final failed = ExtensionFailed(owner, 'SyntaxError');
      final first = await slot.open();
      slot.rememberLoadFailure(first, 'ns', 'text', failed);
      await slot.refresh();
      expect(slot.loadFailureOf('ns', 'text'), isNull);
      // The load of the slot the refresh closed answers late.
      slot.rememberLoadFailure(first, 'ns', 'text', failed);
      expect(slot.loadFailureOf('ns', 'text'), isNull);
      final second = await slot.open();
      slot.rememberLoadFailure(second, 'ns', 'text', failed);
      expect(slot.loadFailureOf('ns', 'text'), same(failed));
      await slot.close();
      expect(slot.loadFailureOf('ns', 'text'), isNull);
      await expectLater(slot.open(), throwsA(isA<ExtensionCancelled>()));
    });
  });

  // They go with the address its code came from (plan 6C, 6C-13).
  test('the first call after its settings changed hands gets a fresh slot, and '
      'the old one is closed', () async {
    final rig = skyRig();
    final owner = skyId('com.test.slot');
    final slot = SkyStreamSlot(pool: rig.pool, owner: owner);
    final first = await slot.open();
    expect(await slot.open(), same(first));
    await rig.data.replacing(
      owner,
      repositoryUrl: 'https://b.test/repo.json',
      install: () async => true,
      isWritten: (_) => true,
    );
    final second = await slot.open();
    expect(second, isNot(same(first)));
    expect(first.isClosed, isTrue);
    expect(await slot.open(), same(second));
  });

  group("the first open's preference read", () {
    test('a read that fails is ExtensionFailed, naming its type only, and is '
        'not remembered: the next call reads again', () async {
      final rig = skyRig(dataOf: _FailingOnce.new);
      final provider = await rig.provider('''
function search(query, cb) { cb(ok([item(String(getPreference('mode')))])); }
''');
      await rig.data.set('${provider.owner.id}:mode', 'night');
      expect(
        await failureOf(provider.search('q', scope: CallScope())),
        failedWith('its preferences could not be read (StateError)'),
      );
      expect(
        (await provider.search('q', scope: CallScope())).single.title,
        'night',
      );
    });
  });

  group('the drain (Ruling 2H-17)', () {
    test('use and closeWhenIdle: a slot with a call in flight closes when the '
        'call ends, and one with none closes at once', () async {
      final rig = skyRig();
      final slot = SkyStreamSlot(pool: rig.pool, owner: skyId('com.test.busy'));
      final ref = await slot.open();
      final answer = Completer<String>();
      final inFlight = slot.use(() => answer.future);
      expect(slot.callsInFlight, 1);
      var closed = false;
      final whenIdle = slot.closeWhenIdle();
      unawaited(whenIdle.then((_) => closed = true));
      expect(
        slot.closeWhenIdle(),
        same(whenIdle),
        reason: 'a second ask gives the same close',
      );
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(closed, isFalse, reason: 'its call is in flight');
      expect(ref.isClosed, isFalse);
      await expectLater(
        slot.use(() async => 'late'),
        throwsA(isA<ExtensionCancelled>()),
        reason: 'it takes no new call',
      );
      expect(slot.callsInFlight, 1, reason: 'the refused call never counted');
      answer.complete('answered');
      expect(await inFlight, 'answered', reason: 'the call ends as it would');
      await whenIdle;
      expect(closed, isTrue);
      expect(ref.isClosed, isTrue);
      expect(slot.callsInFlight, 0);
      await expectLater(slot.open(), throwsA(isA<ExtensionCancelled>()));

      final idle = SkyStreamSlot(pool: rig.pool, owner: skyId('com.test.idle'));
      final idleRef = await idle.open();
      await idle.closeWhenIdle();
      expect(idleRef.isClosed, isTrue, reason: 'none in flight: at once');
      // A call that fails counts out as one that answers.
      final failing = SkyStreamSlot(pool: rig.pool, owner: skyId('com.test.f'));
      final failingRef = await failing.open();
      final failed = failing.use<void>(
        () => Future<void>.error(StateError('the call failed')),
      );
      final failingIdle = failing.closeWhenIdle();
      await expectLater(failed, throwsA(isA<StateError>()));
      await failingIdle;
      expect(failingRef.isClosed, isTrue);
      expect(rig.pool.stats.slotsPerWorker, [0]);
    });
  });
}

/// A store whose first read of an owner's values fails, as a store that is
/// down does, with the values in its error's text.
final class _FailingOnce extends ExtensionDataStore {
  _FailingOnce(super.db);

  bool _failed = false;

  @override
  Future<Map<String, String>> valuesOf(String owner) {
    if (_failed) return super.valuesOf(owner);
    _failed = true;
    return Future.error(StateError('the store is down: night'));
  }
}
