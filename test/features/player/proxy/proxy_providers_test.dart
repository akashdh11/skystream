import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/extensions/cloudstream_providers.dart'
    show cloudStreamRuntimeProvider;
import 'package:skystream/core/network/clearance/clearance.dart';
import 'package:skystream/core/network/clearance/clearance_solver.dart';
import 'package:skystream/core/network/clearance/clearance_store.dart';
import 'package:skystream/core/network/clearance/site_keys.dart';
import 'package:skystream/core/services/local_proxy_service.dart';
import 'package:skystream/features/player/data/known_servers.dart';
import 'package:skystream/features/player/data/proxy/proxy_providers.dart';
import 'package:skystream/features/player/data/proxy/server_habit.dart';

import '../../../app/support/test_preferences.dart' show testPreferences;

/// A proxy that opens no port, and notes what it is asked to serve.
final class _Proxy extends LocalProxyService {
  ProxySessionSpec? opened;
  KnownNames? names;

  @override
  Future<void> ensureStarted({bool verify = false}) async {}

  @override
  Future<ProxySessionAddress> openSession(
    ProxySessionSpec spec, {
    String? id,
    bool joins = false,
    KnownNames? names,
  }) async {
    opened = spec;
    this.names = names;
    return const ProxySessionAddress(port: 1, token: 't', sessionId: 's');
  }
}

void main() {
  test('tells the proxy which cookies of a source came of a site check for '
      'https alone', () async {
    final keys = SiteKeys.parse('test');
    final store = ClearanceStore();
    Clearance.instance.debugUse(
      store: store,
      siteKeys: keys,
      solver: ClearanceSolver(store: store, siteKeys: keys),
    );
    addTearDown(store.clear);
    store.recordSolve(
      'site.test',
      cookies: const [
        StoredCookie(
          name: 'cf_clearance',
          value: 'good',
          domain: '.site.test',
          secure: true,
        ),
        StoredCookie(name: 'seen', value: '1', domain: '.site.test'),
      ],
      agent: 'Engine/1.0',
      url: 'https://site.test/',
    );
    final proxy = _Proxy();
    final container = ProviderContainer(
      overrides: [
        localProxyProvider.overrideWithValue(proxy),
        preferencesProvider.overrideWithValue(await testPreferences()),
      ],
    );
    addTearDown(container.dispose);
    await container
        .read(proxyGatewayProvider)
        .wrap(
          RemoteSource(
            uri: Uri.parse('https://cdn.other.test/a.m3u8'),
            mediaType: MediaType.hls,
            headers: const {'Cookie': 'sid=1; seen=1; cf_clearance=good'},
          ),
          ProxyReason.headers,
        );
    expect(proxy.opened?.httpsOnly, {('cf_clearance', 'good')});
  });

  test(
    'tells the proxy what the engine and a check have found out of the names '
    'that a server lets in',
    () async {
      var now = DateTime(2026, 12, 28);
      await withClock(Clock(() => now), () async {
        final proxy = _Proxy();
        final container = ProviderContainer(
          overrides: [
            localProxyProvider.overrideWithValue(proxy),
            preferencesProvider.overrideWithValue(await testPreferences()),
          ],
        );
        addTearDown(container.dispose);
        final known = container.read(knownServersProvider);
        final gateway = container.read(proxyGatewayProvider);
        Future<void> says(
          ProxyReason reason,
          ServerHabit? habit,
          NamesTried tried,
        ) async {
          await gateway.wrap(
            RemoteSource(
              uri: Uri.parse('https://cdn.test/a.mp4'),
              mediaType: MediaType.progressive,
            ),
            reason,
          );
          expect(proxy.names, (habit: habit, tried: tried));
        }

        const minute = Duration(minutes: 1);
        const habit = ServerHabit.refusesBrowsers;
        await says(ProxyReason.cookies, null, NamesTried.none);
        await says(ProxyReason.agent, null, NamesTried.own);

        known.triedNames('cdn.test:443');
        await says(ProxyReason.cookies, null, NamesTried.both);
        await says(ProxyReason.agent, null, NamesTried.own);
        now = now.add(minute);
        await says(ProxyReason.cookies, null, NamesTried.none);

        known
          ..keepHabit('cdn.test:443', habit, isSo: true)
          ..triedNames('cdn.test:443');
        await says(ProxyReason.agent, habit, NamesTried.both);
        now = now.add(minute);
        await says(ProxyReason.agent, habit, NamesTried.none);
      });
    },
  );

  test(
    "builds no extension runtime before a source needs its interceptor",
    () async {
      var built = 0;
      final container = ProviderContainer(
        retry: (_, _) => null,
        overrides: [
          localProxyProvider.overrideWithValue(_Proxy()),
          preferencesProvider.overrideWithValue(await testPreferences()),
          cloudStreamRuntimeProvider.overrideWith((ref) {
            built++;
            throw StateError('none in this test');
          }),
        ],
      );
      addTearDown(container.dispose);
      final gateway = container.read(proxyGatewayProvider);
      expect(built, 0);
      await expectLater(
        gateway.wrap(
          RemoteSource(
            uri: Uri.parse('https://cdn.test/a.m3u8'),
            mediaType: MediaType.hls,
            interceptorHandle: 'cs3:1.1',
          ),
          ProxyReason.interceptor,
        ),
        throwsA(isA<ProxyUnavailable>()),
      );
      expect(built, 1);
    },
  );

  test('tells the proxy to begin over IPv4 where the engine met silence, and '
      'else not', () async {
    final proxy = _Proxy();
    final container = ProviderContainer(
      overrides: [
        localProxyProvider.overrideWithValue(proxy),
        preferencesProvider.overrideWithValue(await testPreferences()),
      ],
    );
    addTearDown(container.dispose);
    for (final reason in [ProxyReason.silence, ProxyReason.tls]) {
      await container
          .read(proxyGatewayProvider)
          .wrap(
            RemoteSource(
              uri: Uri.parse('https://a.test/film.mkv'),
              mediaType: MediaType.progressive,
            ),
            reason,
          );
      expect(proxy.opened?.overIPv4, reason == ProxyReason.silence);
    }
  });
}
