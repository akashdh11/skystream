import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState, WidgetsBinding;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/common/net/sign_in_probe.dart';
import 'package:skystream/common/net/wifi_sign_in.dart';

import '../../support/fake_sign_in_probe.dart';

final class _Broken implements SignInProbe {
  @override
  bool get asksTheNetwork => false;

  @override
  Future<bool> isWanted() => throw StateError('no answer');

  @override
  Future<bool> open() => Future.error(StateError('no browser'));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeSignInProbe probe;
  late ProviderContainer app;

  setUp(() {
    probe = FakeSignInProbe();
    app = ProviderContainer(
      overrides: [signInProbeProvider.overrideWithValue(probe)],
    );
    addTearDown(app.dispose);
  });

  WifiSignIn signIn() => app.read(wifiSignInProvider.notifier);
  bool isWanted() => app.read(wifiSignInProvider);

  void go(AppLifecycleState state) =>
      WidgetsBinding.instance.handleAppLifecycleStateChanged(state);

  /// The person leaves the app and comes back.
  void leaveAndReturn() {
    go(AppLifecycleState.inactive);
    go(AppLifecycleState.resumed);
  }

  /// Runs [body] in a time of its own, and what it started to the end.
  void inTime(void Function(FakeAsync time) body) => fakeAsync((time) {
    body(time);
    time.flushMicrotasks();
  });

  test('nothing is asked before somebody asks, a return to the app '
      'included', () {
    probe.wanted = true;
    expect(isWanted(), isFalse);
    leaveAndReturn();
    expect(probe.asks, 0);
  });

  test('those who ask at once share one ask', () async {
    probe
      ..wanted = true
      ..holds = true;
    final asks = [signIn().ask(), signIn().ask()];
    probe.land(wanted: true);
    await Future.wait(asks);
    expect(probe.asks, 1);
    expect(isWanted(), isTrue);
  });

  for (final (stands, isRequest, how) in [
    (kNoSignInStands, false, 'some seconds'),
    (kNoSignInStandsAsked, true, 'a minute where each ask is a request'),
  ]) {
    test('a "no" stands for $how', () {
      inTime((time) {
        probe.asksTheNetwork = isRequest;
        unawaited(signIn().ask());
        time.flushMicrotasks();
        probe.wanted = true;
        time.elapse(stands - const Duration(seconds: 1));
        unawaited(signIn().ask());
        time.flushMicrotasks();
        expect(probe.asks, 1);
        expect(isWanted(), isFalse);

        time.elapse(const Duration(seconds: 1));
        unawaited(signIn().ask());
        time.flushMicrotasks();
        expect(probe.asks, 2);
        expect(isWanted(), isTrue);
      });
    });
  }

  test('where each ask is a request, none goes out again for the same trouble, '
      'nor by a timer', () {
    inTime((time) {
      probe
        ..asksTheNetwork = true
        ..wanted = true;
      unawaited(signIn().ask());
      time.elapse(const Duration(minutes: 2));
      unawaited(signIn().ask(again: true));
      time.flushMicrotasks();
      expect(probe.asks, 1);

      leaveAndReturn();
      time.elapse(const Duration(minutes: 2));
      expect(probe.asks, 2);

      probe.asksTheNetwork = false;
      unawaited(signIn().ask(again: true));
      time.flushMicrotasks();
      expect(probe.asks, 3);
    });
  });

  test('a "no" ends as the person comes back, who may have picked another '
      'Wi-Fi; nothing is asked for that alone', () async {
    await signIn().ask();
    probe.wanted = true;
    leaveAndReturn();
    await pumpEventQueue();
    expect(probe.asks, 1);

    await signIn().ask();
    expect(probe.asks, 2);
    expect(isWanted(), isTrue);
  });

  test('while it is wanted, each return asks again, until it is not', () async {
    probe.wanted = true;
    await signIn().ask();
    leaveAndReturn();
    await pumpEventQueue();
    expect(probe.asks, 2);
    expect(isWanted(), isTrue);

    probe.wanted = false;
    leaveAndReturn();
    await pumpEventQueue();
    expect(isWanted(), isFalse);

    leaveAndReturn();
    await pumpEventQueue();
    expect(probe.asks, 3);
  });

  test('after a return with a sign-in still wanted, two more asks follow, and '
      'no third', () {
    inTime((time) {
      probe.wanted = true;
      unawaited(signIn().ask());
      time.elapse(const Duration(minutes: 5));
      expect(probe.asks, 1, reason: 'nobody came back');

      leaveAndReturn();
      time.flushMicrotasks();
      expect(probe.asks, 2);
      time.elapse(const Duration(milliseconds: 1999));
      expect(probe.asks, 2);
      time.elapse(const Duration(milliseconds: 1));
      expect(probe.asks, 3);
      time.elapse(const Duration(seconds: 6));
      expect(probe.asks, 4);
      time.elapse(const Duration(minutes: 5));
      expect(probe.asks, 4);
      expect(isWanted(), isTrue);
    });
  });

  test(
    'a system that sees late that the sign-in is done is heard, and asked no '
    'more',
    () {
      inTime((time) {
        probe.wanted = true;
        unawaited(signIn().ask());
        time.flushMicrotasks();
        leaveAndReturn();
        time.flushMicrotasks();
        probe.wanted = false;
        time.elapse(const Duration(seconds: 2));
        expect(isWanted(), isFalse);
        time.elapse(const Duration(minutes: 5));
        expect(probe.asks, 3);
      });
    },
  );

  test('who leaves again is asked for no more', () {
    inTime((time) {
      probe.wanted = true;
      unawaited(signIn().ask());
      time.flushMicrotasks();
      leaveAndReturn();
      time.flushMicrotasks();
      go(AppLifecycleState.inactive);
      time.elapse(const Duration(minutes: 5));
      expect(probe.asks, 2);
      go(AppLifecycleState.resumed);
    });
  });

  test('an answer from before the return counts for nothing, and who waits for '
      'it gets the newer one', () async {
    probe.holds = true;
    var isAnswered = false;
    final ask = signIn().ask().whenComplete(() => isAnswered = true);
    leaveAndReturn();
    expect(probe.asks, 2);

    probe.land(wanted: true);
    await pumpEventQueue();
    expect(isWanted(), isFalse);
    expect(isAnswered, isFalse);

    probe.land(wanted: false);
    await ask;
    expect(isWanted(), isFalse);
    leaveAndReturn();
    expect(probe.asks, 2, reason: 'nothing is wanted, and nobody asks');
  });

  test('a "yes" never keeps the next ask from the system', () async {
    probe.wanted = true;
    await signIn().ask();
    await signIn().ask();
    expect(probe.asks, 2);
  });

  test('a system that fails wants nothing and opens nothing', () async {
    final app = ProviderContainer(
      overrides: [signInProbeProvider.overrideWithValue(_Broken())],
    );
    addTearDown(app.dispose);
    await app.read(wifiSignInProvider.notifier).ask();
    expect(app.read(wifiSignInProvider), isFalse);
    expect(await app.read(wifiSignInProvider.notifier).open(), isFalse);
  });
}
