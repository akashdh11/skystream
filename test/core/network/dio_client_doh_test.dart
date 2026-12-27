/// DoH from the saved legacy settings reaches the requests of
/// `dioClientProvider`'s client, through the app's own providers (plan 1H, task
/// 1H-9, Review Focus 1).
///
/// Its own file: it needs preferences and a DoH resolver of its own.
///
/// The host is a reserved `.test` name, which no system resolver knows. The
/// request reaches the loopback server only if DoH resolved the name, and
/// nothing leaves the machine: the DoH endpoint is a loopback server too.
library;

import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart' show Dio;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sky_data/sky_data.dart' show LegacyPrefsSource, Preferences;
import 'package:sky_test/sky_test.dart';
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/data/legacy_prefs_source.dart'
    show AppLegacyPrefsSource;
import 'package:skystream/common/net/doh_settings_store.dart';
import 'package:skystream/common/net/net_providers.dart';
import 'package:skystream/core/network/dio_client_provider.dart';

import '../../app/support/test_preferences.dart';

/// A test that runs with no proxy, even where the environment names one.
///
/// dart:io has no loopback exemption, so the resolver's lookups at the loopback
/// DoH endpoint would otherwise go through the proxy. The app's connection
/// factory ignores proxies; the resolver's own client does not.
void directTest(String description, Future<void> Function() body) => test(
  description,
  () => HttpOverrides.runZoned(
    body,
    findProxyFromEnvironment: (_, _) => 'DIRECT',
  ),
);

Future<void> okText(HttpRequest request) async {
  request.response
    ..headers.contentType = ContentType.text
    ..write('ok');
  await request.response.close();
}

/// v2's store, which answers only once [open] completes: the first moments of
/// the launch after the update, when the settings are not in yet.
class HeldV2 implements LegacyPrefsSource {
  HeldV2(this.open);

  final Future<void> open;

  @override
  Future<Object?> get(String key) async {
    await open;
    return const AppLegacyPrefsSource().get(key);
  }
}

void main() {
  late TestHttpServer server;
  late TestDohServer dns;
  late Preferences prefs;

  /// The settings a v2 user left behind: DoH on, at the fake endpoint.
  void savedViaServer() => SharedPreferences.setMockInitialValues({
    'doh_enabled': true,
    'doh_provider': 'custom',
    'doh_custom_url': '${dns.endpoint}',
  });

  /// The app's client, built in a container of the test's own, and closed when
  /// the test ends.
  Dio clientOf(ProviderContainer container) {
    final dio = container.read(dioClientProvider);
    addTearDown(() => dio.close(force: true));
    return dio;
  }

  setUp(() async {
    prefs = await testPreferences();
    server = await TestHttpServer.start();
    addTearDown(server.close);
    server.route('/ok', okText);
    dns = await TestDohServer.start(zone: {'skystream.test': '127.0.0.1'});
    addTearDown(dns.close);
  });

  directTest(
    'DoH from the saved legacy settings reaches a .test host',
    () async {
      savedViaServer();
      final c = ProviderContainer(
        overrides: [preferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(c.dispose);

      final r = await clientOf(c)
          .get<dynamic>('http://skystream.test:${server.base.port}/ok');

      expect(r.statusCode, 200);
      expect(r.data, 'ok');
      expect(dns.questions.single.name, 'skystream.test');
      expect(dns.questions.single.type, 1);
      expect(
        server.requests.singleWhere((q) => q.path == '/ok').headers['host'],
        'skystream.test:${server.base.port}',
        reason: 'the request still names the host it was made for',
      );
    },
  );

  directTest('a request made before the settings load waits for them', () async {
    // The first request after launch: the client is built and used while the
    // saved settings are still being read. It must not go out by host name, to
    // a system resolver that may be blocked.
    savedViaServer();
    final loaded = Completer<void>();
    final c = ProviderContainer(
      overrides: [
        dohSettingsStoreProvider.overrideWithValue(
          PrefsDohSettingsStore(prefs, v2: HeldV2(loaded.future)),
        ),
      ],
    );
    addTearDown(c.dispose);
    final first = clientOf(c)
        .get<dynamic>('http://skystream.test:${server.base.port}/ok');
    var settled = false;
    unawaited(
      first.then((_) => settled = true, onError: (_) => settled = true),
    );

    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(settled, isFalse, reason: 'it waits for the settings');
    expect(dns.questions, isEmpty, reason: 'nothing is sent before then');
    expect(server.requests, isEmpty);

    loaded.complete();

    expect((await first).statusCode, 200);
    expect(dns.questions, hasLength(1));
  });
}
