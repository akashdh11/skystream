import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart'
    show ConnectivityResult;
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/common/extensions/failure_reason.dart'
    show FailureReason;
import 'package:skystream/common/net/offline_probe.dart';

import '../../support/fake_connection.dart';

void main() {
  test('offline only when the platform says there is no connection', () async {
    for (final (types, offline) in const [
      ([ConnectivityResult.none], true),
      (<ConnectivityResult>[], false),
      ([ConnectivityResult.wifi], false),
      ([ConnectivityResult.mobile], false),
      ([ConnectivityResult.vpn], false),
      ([ConnectivityResult.other], false),
      ([ConnectivityResult.none, ConnectivityResult.ethernet], false),
    ]) {
      final probe = OfflineProbe(check: () async => types);
      expect(await probe.isOffline(), offline, reason: '$types');
    }
  });

  test('where an address takes the platform\'s "none" back, as on Windows, it '
      'is asked for only then', () async {
    for (final (type, address, offline) in const [
      (ConnectivityResult.none, false, true),
      (ConnectivityResult.none, true, false),
      (ConnectivityResult.wifi, false, false),
    ]) {
      var asked = 0;
      final probe = OfflineProbe(
        check: () async => [type],
        hasAddress: () async {
          asked++;
          return address;
        },
      );
      expect(await probe.isOffline(), offline, reason: '$type, $address');
      expect(asked, type == ConnectivityResult.none ? 1 : 0);
    }
    final failed = OfflineProbe(
      check: () async => const [ConnectivityResult.none],
      hasAddress: () => throw StateError('no interfaces'),
    );
    expect(await failed.isOffline(), isFalse);
  });

  test('an answer that the caller has is judged the same way, and at once '
      'where no address is asked for', () async {
    final plain = OfflineProbe();
    expect(plain.isNone(const [ConnectivityResult.none]), isTrue);
    expect(plain.isNone(const [ConnectivityResult.wifi]), isFalse);
    expect(plain.isNone(const []), isFalse);

    for (final address in [true, false]) {
      final probe = OfflineProbe(hasAddress: () async => address);
      expect(probe.isNone(const [ConnectivityResult.wifi]), isFalse);
      expect(await probe.isNone(const [ConnectivityResult.none]), !address);
    }
    final failed = OfflineProbe(
      hasAddress: () => throw StateError('no interfaces'),
    );
    expect(await failed.isNone(const [ConnectivityResult.none]), isFalse);
  });

  testWidgets('an address that nobody tells is no offline after a second', (
    tester,
  ) async {
    final probe = OfflineProbe(hasAddress: () => Completer<bool>().future);
    bool? none;
    unawaited(
      Future.sync(() => probe.isNone(const [ConnectivityResult.none]))
          .then((answer) => none = answer),
    );
    await tester.pump(kOfflineProbeMost - const Duration(milliseconds: 1));
    expect(none, isNull);
    await tester.pump(const Duration(milliseconds: 1));
    expect(none, isFalse);
  });

  test('an ask that fails, at once or later, is no offline', () async {
    final thrown = OfflineProbe(check: () => throw StateError('no plugin'));
    expect(await thrown.isOffline(), isFalse);
    final failed = OfflineProbe(
      check: () => Future.error(StateError('no plugin')),
    );
    expect(await failed.isOffline(), isFalse);
  });

  testWidgets('an ask that hangs is no offline after a second, and the next '
      'one asks anew', (tester) async {
    final held = [Completer<List<ConnectivityResult>>()];
    var asks = 0;
    final probe = OfflineProbe(
      check: () {
        asks++;
        return held.last.future;
      },
    );
    bool? answer;
    unawaited(probe.isOffline().then((offline) => answer = offline));
    await tester.pump(kOfflineProbeMost - const Duration(milliseconds: 1));
    expect(answer, isNull);
    await tester.pump(const Duration(milliseconds: 1));
    expect(answer, isFalse);

    // The late answer is nobody's.
    held.last.complete(const [ConnectivityResult.none]);
    held.add(Completer()..complete(const [ConnectivityResult.none]));
    unawaited(probe.isOffline().then((offline) => answer = offline));
    await tester.pump();
    expect(asks, 2);
    expect(answer, isTrue);
  });

  test('those who ask at the same moment share one ask', () async {
    final held = Completer<List<ConnectivityResult>>();
    var asks = 0;
    final probe = OfflineProbe(
      check: () {
        asks++;
        return held.future;
      },
    );
    final answers = Future.wait([
      for (var i = 0; i < 40; i++) probe.isOffline(),
    ]);
    held.complete(const [ConnectivityResult.none]);
    expect(await answers, everyElement(isTrue));
    expect(asks, 1);
    await probe.isOffline();
    expect(asks, 2);
  });

  test("every other test's device is on Wi-Fi", () async {
    expect(await OfflineProbe().isOffline(), isFalse);
  });

  test('what a reason comes to once the device was asked', () {
    for (final reason in FailureReason.values) {
      expect(reasonOnceAsked(reason, offline: true), FailureReason.offline);
      expect(
        reasonOnceAsked(reason, offline: false),
        reason == FailureReason.offline ? FailureReason.other : reason,
      );
    }
  });

  test('a page asks once for as long as it has the same to say, and an older '
      "ask's answer is nobody's", () async {
    final device = FakeConnection()..holds = true;
    final probe = OfflineProbe(check: device.check);
    var told = 0;
    final ask = OfflineAsk(() => probe, onAnswer: () => told++);
    expect(ask.of(null), isNull);
    expect(device.asks, 0);
    expect(ask.of('a'), isNull);
    expect(ask.of('a'), isNull);
    expect(device.asks, 1);
    device.land(offline: true);
    await pumpEventQueue();
    expect(told, 1);
    expect(ask.of('a'), isTrue);
    expect(device.asks, 1);

    // The page loaded meanwhile, so the same is asked anew.
    expect(ask.of(null), isNull);
    expect(ask.of('a'), isNull);
    expect(device.asks, 2);
    ask.of(null);
    device.land(offline: true);
    await pumpEventQueue();
    expect(told, 1);
    expect(ask.of('b'), isNull);
    device.land(offline: false);
    await pumpEventQueue();
    expect(ask.of('b'), isFalse);
  });
}
