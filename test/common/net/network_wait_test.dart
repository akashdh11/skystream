// A page's wait for the network (`network_wait.dart`): while a page says that
// the device is offline it hears of the network, and is told once when it is
// back, with the app in front.
@Timeout(Duration(seconds: 60))
library;

import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/common/net/device_network.dart'
    show deviceNetworkProvider, networkChangesProvider;
import 'package:skystream/common/net/network_wait.dart';

import '../../app/support/lifecycle_walk.dart';
import '../../features/title/support/network_fakes.dart';

/// A page that waits: how often it was told to load.
final class _Page {
  _Page(Ref ref) {
    wait = NetworkWait(ref, onBack: () => loads++);
  }

  late final NetworkWait wait;
  int loads = 0;
}

final _pageProvider = Provider.autoDispose(_Page.new);

/// A page that shows, on a device whose network is [network]'s.
(_Page, ProviderSubscription<_Page>, ProviderContainer) _show(
  FakeNetwork network,
) {
  final container = ProviderContainer(
    overrides: [deviceNetworkProvider.overrideWithValue(network)],
  );
  addTearDown(container.dispose);
  final shown = container.listen(_pageProvider, (_, _) {});
  return (shown.read(), shown, container);
}

void main() {
  testWidgets('it hears of the network only while the page says that there is '
      'none, and loads the page once it is back', (tester) async {
    final network = FakeNetwork()..say(isUp: false);
    final (page, _, _) = _show(network);
    await tester.pump();
    expect(network.listening, 0);

    page.wait
      ..says(offline: true)
      ..says(offline: true);
    await tester.pump();
    expect(network.listening, 1);
    expect(page.loads, 0);

    network.say(isUp: true);
    await tester.pump();
    expect(page.loads, 1);
    page.wait.says(offline: false);
    // A provider that nobody listens to any more goes with a timer.
    await tester.pump(const Duration(milliseconds: 1));
    expect(network.listening, 0);
  });

  testWidgets('a network that is up already as the page says so is one that is '
      'back', (tester) async {
    final (page, _, _) = _show(FakeNetwork());
    page.wait.says(offline: true);
    expect(page.loads, 0, reason: 'never inside a build');
    await tester.pump();
    expect(page.loads, 1);
  });

  testWidgets('a load that fails again waits until the network has gone and '
      'come back', (tester) async {
    final network = FakeNetwork();
    final (page, _, _) = _show(network);
    Future<void> failAgain() async {
      page.wait.says(offline: false);
      await tester.pump();
      page.wait.says(offline: true);
      await tester.pump();
    }

    await failAgain();
    expect(page.loads, 1);
    await failAgain();
    await failAgain();
    expect(page.loads, 1);

    network.say(isUp: false);
    await tester.pump();
    network.say(isUp: true);
    await tester.pump();
    expect(page.loads, 2);
  });

  testWidgets('with the app out of sight it waits for its return', (
    tester,
  ) async {
    final network = FakeNetwork()..say(isUp: false);
    final (page, _, _) = _show(network);
    page.wait.says(offline: true);
    await tester.pump();

    walk(tester, const [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]);
    network.say(isUp: true);
    await tester.idle();
    expect(page.loads, 0);
    walk(tester, const [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]);
    await tester.pump();
    expect(page.loads, 1);

    // A second leave and return use it no more.
    walk(tester, const [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]);
    await tester.pump();
    expect(page.loads, 1);
  });

  testWidgets('a page that no longer says so by the time it would be told is '
      'told nothing', (tester) async {
    final network = FakeNetwork()..say(isUp: false);
    final (page, _, container) = _show(network);
    page.wait.says(offline: true);
    // It hears of the network after the page's wait does, and before the
    // microtask in which the page would be told.
    var isHeard = false;
    container.listen(networkChangesProvider, (_, next) {
      if (!(next.value ?? false)) return;
      isHeard = true;
      page.wait.says(offline: false);
    });
    await tester.pump();
    network.say(isUp: true);
    await tester.pump();
    expect(isHeard, isTrue);
    expect(page.loads, 0);
  });

  testWidgets('a page that is gone is told nothing', (tester) async {
    final network = FakeNetwork()..say(isUp: false);
    final (page, shown, container) = _show(network);
    page.wait.says(offline: true);
    await tester.pump();
    expect(network.listening, 1);
    shown.close();
    await tester.pump(const Duration(milliseconds: 1));
    expect(container.read(_pageProvider.exists), isFalse);
    // What it listened to goes a timer later.
    await tester.pump(const Duration(milliseconds: 1));
    expect(network.listening, 0);
    network.say(isUp: true);
    await tester.pump();
    expect(page.loads, 0);
  });
}
