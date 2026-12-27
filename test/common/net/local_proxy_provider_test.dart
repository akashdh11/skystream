// The app's local proxy as its provider keeps it: the DNS setting and the list
// of sites reach it, reading it starts nothing, and it is looked after when the
// app comes back from the background.
import 'dart:io';

import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sky_net/sky_net.dart'
    show DohProvider, DohResolver, DohSettings;
import 'package:skystream/common/net/local_proxy_provider.dart';
import 'package:skystream/common/net/net_providers.dart';
import 'package:skystream/core/network/clearance/clearance.dart';
import 'package:skystream/core/network/clearance/clearance_solver.dart';
import 'package:skystream/core/network/clearance/clearance_store.dart';
import 'package:skystream/core/network/clearance/site_keys.dart';
import 'package:skystream/core/services/local_proxy_service.dart'
    show LocalProxyService;
import 'package:skystream/features/player/domain/source_client.dart';

/// No connection finds anybody, as when iOS has taken a listener.
final class _NobodyHears extends IOOverrides {
  @override
  Future<Socket> socketConnect(
    dynamic host,
    int port, {
    dynamic sourceAddress,
    int sourcePort = 0,
    Duration? timeout,
  }) => Future.error(const SocketException('nobody'));
}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  final proxy = LocalProxyService.instance;

  setUp(() {
    final keys = SiteKeys.parse('uk\nco.uk\ntest');
    final store = ClearanceStore();
    Clearance.instance.debugUse(
      store: store,
      siteKeys: keys,
      solver: ClearanceSolver(
        store: store,
        siteKeys: keys,
        openPage: () => throw StateError('no page in this test'),
      ),
    );
    addTearDown(proxy.shutdown);
    addTearDown(() => proxy.configureDns(const DohSettings()));
  });

  /// The container reads the setting from [resolver].
  ProviderContainer container(DohResolver resolver) {
    final container = ProviderContainer(
      overrides: [dohResolverProvider.overrideWithValue(resolver)],
    );
    addTearDown(container.dispose);
    addTearDown(resolver.close);
    return container;
  }

  test("it is the app's own, and follows the DNS setting", () async {
    const quad9 = DohSettings(enabled: true, provider: DohProvider.quad9);
    final resolver = DohResolver()..apply(quad9);
    final inUse = container(resolver);
    expect(inUse.read(localProxyProvider), same(proxy));
    expect(proxy.debugDns, quad9);

    resolver.apply(const DohSettings());
    await pumpEventQueue();
    expect(proxy.debugDns, const DohSettings());

    inUse.dispose();
    resolver.apply(quad9);
    await pumpEventQueue();
    expect(proxy.debugDns, const DohSettings());
  });

  test("the player's own checks look names up with the app's resolver, for as "
      'long as it is there', () {
    final own = MockClient((_) async => http.Response('', 200));
    http.Client client() => http.runWithClient(sourceClient, () => own);
    final resolver = DohResolver();
    final inUse = container(resolver)..read(localProxyProvider);
    expect(client(), same(own));

    resolver.apply(
      const DohSettings(enabled: true, provider: DohProvider.quad9),
    );
    final through = client();
    addTearDown(through.close);
    expect(through, isNot(same(own)));

    inUse.dispose();
    expect(client(), same(own));
  });

  test('reading it starts nothing', () async {
    final before = proxy.debugStarts;
    container(DohResolver()).read(localProxyProvider);
    await pumpEventQueue();
    expect(proxy.port, 0);
    expect(proxy.debugStarts, before);
  });

  group('back from the background', () {
    void leaveAndComeBack() {
      for (final state in const [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        binding.handleAppLifecycleStateChanged(state);
      }
    }

    /// How often the server had to listen anew.
    Future<int> relistens() async => (await proxy.stats())!.relistens;

    testWidgets('a proxy that is down stays down', (tester) async {
      await tester.runAsync(() async {
        container(DohResolver()).read(localProxyProvider);
        final before = proxy.debugStarts;
        leaveAndComeBack();
        await pumpEventQueue();
        expect(proxy.debugStarts, before);
      });
    });

    for (final first in ['the provider is read', 'the proxy starts']) {
      testWidgets('one that runs looks after its listener, when $first '
          'first', (tester) async {
        await tester.runAsync(() async {
          final inUse = container(DohResolver());
          if (first == 'the proxy starts') await proxy.startServer();
          inUse.read(localProxyProvider);
          await proxy.startServer();
          final port = proxy.port;
          await proxy.debugAsk((_) {
            IOOverrides.global = _NobodyHears();
          });
          expect(await relistens(), 0);
          leaveAndComeBack();
          for (var i = 0; i < 100 && await relistens() == 0; i++) {
            await Future<void>.delayed(const Duration(milliseconds: 50));
          }
          expect(await relistens(), 1);
          expect(proxy.port, port);

          inUse.dispose();
          leaveAndComeBack();
          await Future<void>.delayed(const Duration(milliseconds: 300));
          expect(await relistens(), 1);
        });
      });
    }
  });

  test("the server goes by the app's list of sites", () async {
    container(DohResolver()).read(localProxyProvider);
    await pumpEventQueue();
    await proxy.startServer();
    expect(
      await proxy.debugAsk((server) => server.siteOf('cdn.site.co.uk')),
      'site.co.uk',
    );
  });
}
