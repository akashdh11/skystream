/// The stand-ins a suite's own container of the app's providers takes where
/// start-up would read the app's own data (plan 2K, Task 2K-4; Ruling 2K-26):
/// DoH settings that are the defaults ([DefaultDohSettings]), and a clearance
/// hook with nothing to load ([NoClearanceHook]). The JS pool suite and the
/// CloudStream runtime suite take them. And the resolver of the suites that run
/// with DoH off and with it on ([SuiteDohResolver]).
library;

import 'package:dio/dio.dart' show Dio, Interceptor;
import 'package:sky_net/sky_net.dart'
    show ClearanceHook, DohResolver, DohSettings;
import 'package:skystream/common/net/doh_settings_store.dart'
    show DohSettingsStore;

/// DoH off, never saved: a container reads none of the app's preferences.
final class DefaultDohSettings implements DohSettingsStore {
  const DefaultDohSettings();

  @override
  Future<DohSettings> load() async => const DohSettings();

  @override
  Future<void> save(DohSettings s) async {}

  @override
  Stream<DohSettings> get changes => const Stream.empty();
}

/// Whether the CloudStream runtime suite and the compatibility suite run with
/// DNS over HTTPS on: `--dart-define=SKY_TEST_DOH=true` (plan NP-05, Task 15C).
const kSuiteDoh = bool.fromEnvironment('SKY_TEST_DOH');

/// The app's DoH resolver, with DoH off or, with [kSuiteDoh], Cloudflare's. It
/// counts what the CloudStream engine asks the app.
final class SuiteDohResolver extends DohResolver {
  SuiteDohResolver() {
    apply(const DohSettings(enabled: kSuiteDoh));
  }

  /// How many times the engine asked for a host, and how many times it got an
  /// address.
  int asked = 0;
  int answered = 0;

  @override
  Future<String?> resolve(String host) async {
    // Nothing else tells who is asking. The app's own requests come here too.
    final byEngine = '${StackTrace.current}'.contains('CloudStreamDnsLink');
    if (byEngine) asked++;
    final address = enabled && host.endsWith('.skystream.invalid')
        // The test extension's own, which only time the way to the app and
        // back.
        ? '127.0.0.1'
        : await super.resolve(host);
    if (byEngine && address != null) answered++;
    return address;
  }

  /// What a suite prints at its end.
  String get report =>
      'CS3_DNS {"on":$enabled,"asked":$asked,"answered":$answered}';
}

/// A clearance hook with nothing to load and nothing to apply.
final class NoClearanceHook implements ClearanceHook {
  const NoClearanceHook();

  @override
  Future<void> ready() async {}

  @override
  Interceptor? interceptorFor(Dio dio) => null;
}
