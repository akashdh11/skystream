// Which servers an engine's films go to through the app's proxy at once.
import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart'
    show MediaType, ProxyReason, RemoteSource;
import 'package:skystream/features/player/application/proxied_servers.dart';
import 'package:skystream/features/player/data/known_servers.dart';
import 'package:skystream/features/player/data/proxy/server_habit.dart';

import '../../../app/support/test_preferences.dart' show testPreferences;

RemoteSource _film({
  int? port,
  Map<String, String> headers = const {},
  String? interceptor,
}) => RemoteSource(
  uri: Uri.parse('https://films.example/a.mkv').replace(port: port),
  mediaType: MediaType.progressive,
  headers: headers,
  interceptorHandle: interceptor,
);

void main() {
  final now = DateTime(2026, 12, 28);
  T at<T>(DateTime time, T Function() what) =>
      withClock(Clock.fixed(time), what);

  test('one that looks at the name of who asks is one for a week, also after '
      'the app was closed', () async {
    for (final habit in ServerHabit.ofNames) {
      final preferences = await testPreferences();
      at(
        now,
        () =>
            KnownServers(preferences)
                .keepHabit('films.example:443', habit, isSo: true),
      );
      ProxyReason? reason(DateTime time, RemoteSource source) => at(
        time,
        () => ProxiedServers(KnownServers(preferences)).reasonFor(source),
      );
      expect(reason(now, _film()), ProxyReason.agent, reason: habit.name);
      expect(reason(now, _film(port: 8443)), isNull);
      expect(reason(now.add(const Duration(days: 7)), _film()), isNull);
    }
  });

  test('that is no reason for what holds under its own name alone, nor for an '
      "extension's interceptor", () async {
    final known = KnownServers(await testPreferences())
      ..keepHabit('films.example:443', ServerHabit.refusesBrowsers, isSo: true);
    final proxied = ProxiedServers(known);
    final checked = _film(headers: const {'Cookie': 'cf_clearance=good'});
    final intercepted = _film(interceptor: 'cs3:1');
    expect(proxied.reasonFor(checked), isNull);
    expect(proxied.reasonFor(intercepted), isNull);
    // Any other reason is one for them too.
    proxied.add(checked.uri, ProxyReason.tls);
    expect(proxied.reasonFor(checked), ProxyReason.tls);
    expect(proxied.reasonFor(intercepted), ProxyReason.tls);
  });

  test('one that has played under another name is one for as long as that is '
      'known, and no longer', () async {
    const server = 'films.example:443', habit = ServerHabit.refusesBrowsers;
    final known = KnownServers(await testPreferences())
      ..keepHabit(server, habit, isSo: true);
    final proxied = ProxiedServers(known)..add(_film().uri, ProxyReason.agent);
    expect(proxied.reasonFor(_film()), ProxyReason.agent);
    known.keepHabit(server, habit, isSo: false);
    expect(proxied.reasonFor(_film()), isNull);
  });

  test('one that looks at how it is asked is one for as long as that is known, '
      "but for an extension's interceptor", () async {
    const server = 'films.example:443';
    for (final habit in [ServerHabit.wantsEnds, ServerHabit.wantsParts]) {
      final known = KnownServers(await testPreferences());
      final proxied = ProxiedServers(known)
        ..add(_film().uri, ProxyReason.parts);
      expect(proxied.reasonFor(_film()), isNull, reason: habit.name);
      known.keepHabit(server, habit, isSo: true);
      final checked = _film(headers: const {'Cookie': 'cf_clearance=good'});
      expect(proxied.reasonFor(_film()), ProxyReason.parts, reason: habit.name);
      expect(proxied.reasonFor(checked), ProxyReason.parts);
      expect(proxied.reasonFor(_film(interceptor: 'cs3:1')), isNull);
      expect(proxied.reasonFor(_film(port: 8443)), isNull);
      known.keepHabit(server, habit, isSo: false);
      expect(proxied.reasonFor(_film()), isNull, reason: habit.name);
    }
  });

  test('one that was silent over IPv6 is one for an hour, and only in the same '
      'network', () {
    var told = 0;
    final proxied = ProxiedServers(null, () => told++);
    at(now, () {
      proxied
        ..add(_film().uri, ProxyReason.silence)
        ..add(_film(port: 8443).uri, ProxyReason.tls);
      expect(proxied.reasonFor(_film()), ProxyReason.silence);
    });
    at(
      now.add(const Duration(hours: 1)),
      () => expect(proxied.reasonFor(_film()), isNull),
    );
    at(now, () {
      expect(told, 0);
      proxied.changesNetwork();
      expect(told, 1);
      expect(proxied.reasonFor(_film()), isNull);
      // What a server lacks it lacks everywhere.
      expect(proxied.reasonFor(_film(port: 8443)), ProxyReason.tls);
    });
  });

  test('one that takes one request at a time is none', () async {
    final known = KnownServers(await testPreferences())
      ..keepHabit('films.example:443', ServerHabit.oneAtATime, isSo: true);
    expect(ProxiedServers(known).reasonFor(_film()), isNull);
  });
}
