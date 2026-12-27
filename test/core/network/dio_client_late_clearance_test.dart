/// A clearance that becomes ready after `dioClientProvider`'s client was built
/// still applies to that client's requests (plan 1H, task 1H-13, Review
/// Focus 2).
///
/// v2 asked `Clearance.instance.interceptorFor` once, when it built the client.
/// The client is built early and kept for the life of the process, while
/// `Clearance.init` loads the saved clearances in the background. A client
/// built before the loading finished had no clearance interceptor, and never
/// got one. The client built on `sky_net` asks request by request
/// (`ClearanceGate`).
///
/// Its own file, with this one case. `Clearance.instance` is one object for the
/// life of the isolate, and once any test has called `debugUse` it stays ready.
/// The case needs it not ready when the client is built, so nothing in the file
/// may call `debugUse` before it, and `flutter test` runs each file in an
/// isolate of its own.
///
/// The host is a reserved `.test` name, as in `dio_client_pin_test.dart`.
library;

import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_test/sky_test.dart';
import 'package:skystream/core/network/clearance/clearance.dart';
import 'package:skystream/core/network/clearance/clearance_solver.dart';
import 'package:skystream/core/network/clearance/clearance_store.dart';
import 'package:skystream/core/network/clearance/site_keys.dart';
import 'package:skystream/core/network/dio_client_provider.dart';

void main() {
  test(
    'clearance that becomes ready after the client is built still applies',
    () async {
      final keys = SiteKeys.parse(
        File('assets/clearance/public_suffix_list.dat').readAsStringSync(),
      );
      const cf = StoredCookie(
        name: 'cf_clearance',
        value: 'v1',
        domain: '.example.test',
        secure: true,
      );
      final store = ClearanceStore(clock: () => DateTime(2026, 10, 22, 12));
      final solver = ClearanceSolver(store: store, siteKeys: keys);
      final scripted = ScriptedAdapter()
        ..enqueue(ScriptedAnswer.json(const <String, Object?>{}));
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final dio = container.read(dioClientProvider)
        ..httpClientAdapter = scripted;
      addTearDown(() => dio.close(force: true));
      expect(
        Clearance.instance.isReady,
        isFalse,
        reason: 'the client is built while Clearance is still loading',
      );

      // Clearance finishes loading, and a site is cleared, after the client
      // exists and before its first request.
      Clearance.instance.debugUse(store: store, siteKeys: keys, solver: solver);
      store.recordSolve(
        'example.test',
        cookies: [cf],
        agent: 'Agent',
        url: 'https://w1.example.test/',
      );

      await dio.get<dynamic>('https://w1.example.test/b.json');

      expect(scripted.calls.single.headers['Cookie'], 'cf_clearance=v1');
      expect(scripted.calls.single.headers['User-Agent'], 'Agent');
    },
  );
}
