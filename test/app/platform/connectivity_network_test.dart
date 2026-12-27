// Whether the device has a network, as connectivity_plus tells it (plan 4B,
// Task 4B-6): there is one until something says that there is none.
import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter/services.dart' show MissingPluginException;
import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/app/platform/connectivity_network.dart';
import 'package:skystream/common/net/device_network.dart';
import 'package:skystream/common/net/offline_probe.dart';

import '../support/lifecycle_walk.dart';

ConnectivityNetwork _network({
  FutureOr<List<ConnectivityResult>> Function()? check,
  Stream<List<ConnectivityResult>> Function()? results,
  Future<bool> Function()? hasAddress,
}) => ConnectivityNetwork(
  probe: OfflineProbe(
    check: () async => await check!(),
    hasAddress: hasAddress,
  ),
  results: results ?? () => const Stream.empty(),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('only "none", with nothing beside it, is no network', () async {
    for (final (results, isUp) in [
      ([ConnectivityResult.none], false),
      ([ConnectivityResult.wifi], true),
      ([ConnectivityResult.none, ConnectivityResult.vpn], true),
      (<ConnectivityResult>[], true),
    ]) {
      expect(
        await _network(check: () => results).isUp(),
        isUp,
        reason: '$results',
      );
    }
  });

  test('a "none" of a device that has an address, as Windows says on a Wi-Fi '
      'that wants a sign-in, is a network', () async {
    var hasAddress = true;
    final source = StreamController<List<ConnectivityResult>>();
    addTearDown(source.close);
    final network = _network(
      check: () => [ConnectivityResult.none],
      results: () => source.stream,
      hasAddress: () async => hasAddress,
    );
    final heard = <bool>[];
    final listener = network.changes.listen(heard.add);
    addTearDown(listener.cancel);

    expect(await network.isUp(), isTrue);
    source.add([ConnectivityResult.none]);
    await pumpEventQueue();
    expect(heard, [true]);

    hasAddress = false;
    expect(await network.isUp(), isFalse);
    source.add([ConnectivityResult.none]);
    await pumpEventQueue();
    expect(heard, [true, false]);
  });

  test(
    'without an answer there is one: no plugin, an error, a second gone by',
    () {
      fakeAsync((async) {
        final answers = <bool>[];
        _network(check: () => throw MissingPluginException())
            .isUp()
            .then(answers.add);
        ConnectivityNetwork(
          probe: OfflineProbe(check: () => throw StateError('no such service')),
        ).isUp().then(answers.add);
        _network(check: () => Completer<List<ConnectivityResult>>().future)
            .isUp()
            .then(answers.add);
        async.elapse(const Duration(milliseconds: 999));
        expect(answers, [true, true]);
        async.elapse(const Duration(milliseconds: 1));
        expect(answers, [true, true, true]);
        expect(async.pendingTimers, isEmpty);
      });
    },
  );

  test('its changes are told once each, errors never, and nothing is watched '
      'after the last listener', () async {
    final source = StreamController<List<ConnectivityResult>>.broadcast();
    addTearDown(source.close);
    final network = _network(
      check: () => [ConnectivityResult.none],
      results: () => source.stream,
    );
    final heard = <bool>[];
    final listener = network.changes.listen(heard.add);
    source
      ..add([ConnectivityResult.none])
      ..add([ConnectivityResult.none])
      ..addError(StateError('lost'))
      ..add([ConnectivityResult.wifi])
      ..add([ConnectivityResult.mobile]);
    await pumpEventQueue();
    expect(heard, [false, true]);
    await listener.cancel();
    expect(source.hasListener, isFalse);
    expect(
      await ConnectivityNetwork(results: () => throw StateError('none')).changes
          .toList(),
      isEmpty,
    );
  });

  // connectivity_plus' own stream is shared, and start-up listens to it for as
  // long as the app runs.
  test(
    'who listens later than start-up hears how it is at once, too',
    () async {
      for (final (now, isUp) in [
        (ConnectivityResult.none, false),
        (ConnectivityResult.wifi, true),
      ]) {
        final source = StreamController<List<ConnectivityResult>>.broadcast();
        addTearDown(source.close);
        final startUp = source.stream.listen((_) {});
        addTearDown(startUp.cancel);
        final heard = <bool>[];
        final listener = _network(
          check: () => [now],
          results: () => source.stream,
        ).changes.listen(heard.add);
        addTearDown(listener.cancel);
        await pumpEventQueue();
        expect(heard, [isUp]);
      }
    },
  );

  test('an answer that a change has overtaken is not told', () async {
    final source = StreamController<List<ConnectivityResult>>.broadcast();
    addTearDown(source.close);
    final answer = Completer<List<ConnectivityResult>>();
    final heard = <bool>[];
    final listener = _network(
      check: () => answer.future,
      results: () => source.stream,
    ).changes.listen(heard.add);
    addTearDown(listener.cancel);
    source.add([ConnectivityResult.none]);
    await pumpEventQueue();
    answer.complete([ConnectivityResult.wifi]);
    await pumpEventQueue();
    expect(heard, [false]);
  });

  test('where a "none" may stay while the connection comes back, the device is '
      'asked every few seconds, as long as somebody listens', () {
    fakeAsync((async) {
      var address = false;
      var asked = 0;
      List<ConnectivityResult> check() {
        asked++;
        return [ConnectivityResult.none];
      }

      final heard = <bool>[];
      final listener = _network(
        check: check,
        hasAddress: () async => address,
      ).changes.listen(heard.add);
      async.elapse(const Duration(seconds: 30));
      expect(heard, [false]);
      address = true;
      async.elapse(const Duration(seconds: 3));
      expect(heard, [false, true]);

      final before = asked;
      listener.pause();
      async.elapse(const Duration(seconds: 30));
      expect(asked, before);
      unawaited(listener.cancel());
      expect(async.pendingTimers, isEmpty);

      // Elsewhere the system says so itself.
      asked = 0;
      final other = _network(check: check).changes.listen((_) {});
      async.elapse(const Duration(seconds: 30));
      expect(asked, 1);
      unawaited(other.cancel());
    });
  });

  // On iOS nothing is told while the app is out of sight.
  testWidgets('it asks again as the app comes back, and no more once nobody '
      'listens', (tester) async {
    var now = ConnectivityResult.none;
    var asked = 0;
    final heard = <bool>[];
    final listener = _network(
      check: () {
        asked++;
        return [now];
      },
      results: () => const Stream<List<ConnectivityResult>>.empty(),
    ).changes.listen(heard.add);
    await tester.idle();
    expect(heard, [false]);

    now = ConnectivityResult.wifi;
    void leaveAndReturn() => walk(tester, const [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]);
    leaveAndReturn();
    await tester.idle();
    expect(heard, [false, true]);

    unawaited(listener.cancel());
    await tester.idle();
    final before = asked;
    leaveAndReturn();
    await tester.idle();
    expect(asked, before);
  });

  test('where nothing tells, there is one, and it never changes', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final network = container.read(deviceNetworkProvider);
    expect(await network.isUp(), isTrue);
    expect(await network.changes.toList(), isEmpty);
  });
}
