import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart'
    show ConnectivityResult;
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/app/background/idle_scheduler.dart';

import '../support/fake_connectivity.dart';

void main() {
  Future<bool> metered(List<ConnectivityResult> results) =>
      ConnectivityCostProbe(check: () async => results).isMetered();

  group('isMetered', () {
    test(
      'mobile alone is metered; mobile with a VPN is still metered',
      () async {
        expect(await metered([ConnectivityResult.mobile]), isTrue);
        expect(
          await metered([ConnectivityResult.mobile, ConnectivityResult.vpn]),
          isTrue,
        );
      },
    );
    test('mobile with Wi-Fi or Ethernet is not metered', () async {
      expect(
        await metered([ConnectivityResult.mobile, ConnectivityResult.wifi]),
        isFalse,
      );
      expect(
        await metered([ConnectivityResult.mobile, ConnectivityResult.ethernet]),
        isFalse,
      );
    });
    test('no mobile link is not metered', () async {
      for (final results in [
        <ConnectivityResult>[],
        [ConnectivityResult.none],
        [ConnectivityResult.wifi],
        [ConnectivityResult.ethernet],
        [ConnectivityResult.vpn],
        [ConnectivityResult.bluetooth],
        [ConnectivityResult.other],
      ]) {
        expect(await metered(results), isFalse, reason: '$results');
      }
    });
    test(
      'a check that throws, asynchronously or at once, reads as unmetered',
      () async {
        expect(
          await ConnectivityCostProbe(
            check: () async => throw StateError('no plugin'),
          ).isMetered(),
          isFalse,
        );
        expect(
          await ConnectivityCostProbe(
            check: () => throw StateError('no plugin'),
          ).isMetered(),
          isFalse,
        );
      },
    );
  });

  group('changes', () {
    test('building the probe and asking for the stream touch nothing; the first listener opens the source once', () async {
      var opened = 0;
      final source = StreamController<List<ConnectivityResult>>.broadcast();
      final probe = ConnectivityCostProbe(
        results: () {
          opened++;
          return source.stream;
        },
      );
      final stream = probe.changes;
      expect(opened, 0);
      final first = stream.listen((_) {});
      final second = stream.listen((_) {});
      expect(opened, 1);
      expect(source.hasListener, isTrue);
      await first.cancel();
      expect(source.hasListener, isTrue); // one listener is left
      await second.cancel();
      expect(source.hasListener, isFalse); // the last one ends the subscription
      final third = stream.listen((_) {});
      expect(opened, 2); // and a new listener opens it again
      await third.cancel();
      await source.close();
    });

    test(
      'after the first event, each event whose types differ is one change; an '
      'error event is dropped',
      () async {
        final source = StreamController<List<ConnectivityResult>>.broadcast(
          sync: true,
        );
        final probe = ConnectivityCostProbe(results: () => source.stream);
        var changes = 0;
        final errors = <Object>[];
        final sub = probe.changes.listen((_) => changes++, onError: errors.add);
        source.add([ConnectivityResult.mobile]); // the state, as it stands
        source.add([ConnectivityResult.wifi]);
        source.addError(StateError('platform hiccup'));
        source.add([ConnectivityResult.none]);
        await Future<void>.delayed(Duration.zero);
        expect([changes, errors], [2, isEmpty]);
        await sub.cancel();
        await source.close();
      },
    );

    // The W1 re-review's N1: connectivity_plus sends the types it sees the
    // moment it is listened to, and Android sends them again after each change.
    // Only a change of the types is a change of network.
    group('over a source that sends at once, as the plugin does', () {
      ConnectivityCostProbe over(FakeConnectivity source) =>
          ConnectivityCostProbe(check: source.check, results: source.results);

      test('the opening event is the state, and no change', () async {
        final source = FakeConnectivity();
        var changes = 0;
        final sub = over(source).changes.listen((_) => changes++);
        expect(source.listens, 1);
        await Future<void>.delayed(Duration.zero);
        expect(changes, 0);
        await sub.cancel();
      });

      test('the same types told again are no change, in any order', () async {
        final source = FakeConnectivity([
          ConnectivityResult.wifi,
          ConnectivityResult.vpn,
        ]);
        var changes = 0;
        final sub = over(source).changes.listen((_) => changes++);
        source
          ..repeat()
          ..repeat()
          ..set([ConnectivityResult.vpn, ConnectivityResult.wifi]);
        await Future<void>.delayed(Duration.zero);
        expect(changes, 0);
        await sub.cancel();
      });

      test('a change of the types is one change each time', () async {
        final source = FakeConnectivity();
        var changes = 0;
        final sub = over(source).changes.listen((_) => changes++);
        source
          ..set([ConnectivityResult.none])
          ..repeat()
          ..set([ConnectivityResult.wifi])
          ..set([ConnectivityResult.wifi, ConnectivityResult.ethernet])
          ..set([ConnectivityResult.ethernet]);
        await Future<void>.delayed(Duration.zero);
        expect(changes, 4);
        await sub.cancel();
      });

      test('each listen opens on the state as it then stands, whatever it was '
          'before', () async {
        final source = FakeConnectivity();
        final probe = over(source);
        var changes = 0;
        var sub = probe.changes.listen((_) => changes++);
        await sub.cancel();
        source.set([ConnectivityResult.mobile]); // while nobody listens
        sub = probe.changes.listen((_) => changes++);
        expect(source.listens, 2);
        await Future<void>.delayed(Duration.zero);
        expect(changes, 0);
        source.set([ConnectivityResult.wifi]);
        await Future<void>.delayed(Duration.zero);
        expect(changes, 1);
        await sub.cancel();
      });

      test(
        'a second listener, which opens nothing, hears no opening event',
        () async {
          final source = FakeConnectivity();
          final probe = over(source);
          var first = 0;
          var second = 0;
          final a = probe.changes.listen((_) => first++);
          final b = probe.changes.listen((_) => second++);
          expect(source.listens, 1);
          source.set([ConnectivityResult.ethernet]);
          await Future<void>.delayed(Duration.zero);
          expect([first, second], [1, 1]);
          await a.cancel();
          await b.cancel();
        },
      );
    });

    test(
      'a source that cannot be opened leaves a quiet stream and throws nothing',
      () async {
        final probe = ConnectivityCostProbe(
          results: () => throw StateError('no channel'),
        );
        var changes = 0;
        final sub = probe.changes.listen((_) => changes++);
        await Future<void>.delayed(Duration.zero);
        expect(changes, 0);
        await sub.cancel();
      },
    );
  });
}
