/// How a source reaches the engine, by the port's rules.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:skystream/features/player/application/delivery_plan.dart';

import '../support/recording_gateways.dart';

const _full = EngineCapabilities(
  name: 'full',
  hls: true,
  dash: true,
  dashLive: true,
  dashMultiPeriod: true,
  clearKey: true,
  clearKeyMultiKey: true,
  widevine: true,
  headers: HeaderSupport.all,
  videoInterceptor: true,
  dnsOverHttps: true,
  serverCookies: true,
  authorizationStays: true,
  backBuffer: true,
);
final _few = _full.copyWith(
  clearKey: false,
  clearKeyMultiKey: false,
  widevine: false,
  headers: HeaderSupport.userAgentAndReferer,
  videoInterceptor: false,
  dnsOverHttps: false,
  backBuffer: false,
);

RemoteSource _remote({
  MediaType type = MediaType.hls,
  String url = 'https://a.example/x',
  Map<String, String> headers = const {'User-Agent': 'UA'},
  Map<String, String> keys = const {},
}) => RemoteSource(
  uri: Uri.parse(url),
  mediaType: type,
  headers: headers,
  clearKeys: keys,
  drm: keys.isEmpty ? DrmScheme.none : DrmScheme.clearKey,
);

MpdSummary _mpd({int periods = 1, Set<String> kids = const {}}) =>
    MpdSummary(isLive: false, periodCount: periods, defaultKids: kids);

Matcher _handed(AppRoute via) => isA<Handed>().having((h) => h.via, 'via', via);

Matcher _skipped(UnplayableReason reason) =>
    isA<Skipped>().having((s) => s.reason, 'reason', reason);

PlaybackSource _sourceOf(DeliveryPlan plan) => (plan as Handed).source;

void main() {
  test('a cookie goes through the gateway to an engine that sends two headers, '
      'and straight to one that sends all', () async {
    final cookie = _remote(headers: {'User-Agent': 'UA', 'Cookie': 'sid=1'});
    final gateway = RecordingGateway();
    final onFew = await planDelivery(cookie, _few, gateway: gateway);
    expect(onFew, _handed(AppRoute.proxy));
    expect(isLoopback((_sourceOf(onFew) as RemoteSource).uri), isTrue);
    expect(gateway.asked, ['wrap:headers']);

    final unused = RecordingGateway();
    final onFull = await planDelivery(cookie, _full, gateway: unused);
    expect(onFull, _handed(AppRoute.direct));
    expect(_sourceOf(onFull), same(cookie), reason: 'the cookie still in it');
    expect(unused.asked, isEmpty);
  });

  test('two keys are more than the gateway can take off', () async {
    final gateway = RecordingGateway();
    final source = _remote(
      type: MediaType.dash,
      keys: {'k1': 'v1', 'k2': 'v2'},
    );
    expect(
      await planDelivery(source, _few, gateway: gateway),
      _skipped(UnplayableReason.clearKey),
    );
    expect(gateway.asked, isEmpty);
  });

  test('an engine for one key gets the one the manifest names, out of the '
      'several a licence server gave', () async {
    final one = _full.copyWith(clearKeyMultiKey: false);
    final source = _remote(
      type: MediaType.dash,
      keys: {'k1': 'v1', 'k2': 'v2'},
    );
    Future<DeliveryPlan> plan([MpdSummary? mpd]) =>
        planDelivery(source, one, gateway: RecordingGateway(), mpd: mpd);

    final named = _sourceOf(await plan(_mpd(kids: {'k2'}))) as RemoteSource;
    expect(named.clearKeys, {'k2': 'v2'});
    // Not one the source has: the engine says what is wrong.
    expect(_sourceOf(await plan(_mpd(kids: {'k3'}))), same(source));
    // Without the manifest both may be needed.
    expect(await plan(), _skipped(UnplayableReason.clearKeyMultiKey));
  });

  test('an engine with ClearKey gets the keys and the real address', () async {
    final gateway = RecordingGateway();
    final source = _remote(
      type: MediaType.dash,
      keys: {'k1': 'v1', 'k2': 'v2'},
    );
    final plan = await planDelivery(source, _full, gateway: gateway);
    expect(_sourceOf(plan), same(source));
    expect(gateway.asked, isEmpty);
  });

  test('what the engine cannot play at all is skipped', () async {
    final gateway = RecordingGateway();
    expect(
      await planDelivery(
        _remote(),
        _few.copyWith(hls: false),
        gateway: gateway,
      ),
      _skipped(UnplayableReason.hls),
    );
    final widevine = RemoteSource(
      uri: Uri.parse('https://a.example/m.mpd'),
      mediaType: MediaType.dash,
      drm: DrmScheme.widevine,
      licenseUri: Uri.parse('https://l.example/widevine'),
    );
    expect(
      await planDelivery(widevine, _few, gateway: gateway),
      _skipped(UnplayableReason.widevine),
    );
  });

  test(
    'a source the proxy cannot serve is skipped: another mirror may play',
    () async {
      final gateway = RecordingGateway(serves: false);
      final source = _remote(headers: {'Cookie': 'a=1'});
      expect(
        await planDelivery(source, _few, gateway: gateway),
        _skipped(UnplayableReason.proxy),
      );
    },
  );

  test('a proxy wanted for the DNS setting alone is done without', () async {
    final gateway = RecordingGateway(serves: false);
    final source = _remote();
    final plan = await planDelivery(
      source,
      _full.copyWith(dnsOverHttps: false),
      gateway: gateway,
      dnsOverHttps: true,
    );
    expect(plan, _handed(AppRoute.direct));
    expect(_sourceOf(plan), same(source));
  });

  test('a second way is there for what the proxy can do better, and never for '
      "the app's own addresses", () {
    ProxyReason? way(FailureKind kind, {String url = 'https://a.example/x'}) =>
        secondWayFor(_remote(url: url), _full, kind: kind);
    for (final kind in FailureKind.values) {
      expect(
        way(kind),
        kind == FailureKind.tls ? ProxyReason.tls : isNull,
        reason: kind.name,
      );
    }
    expect(way(FailureKind.tls, url: 'http://127.0.0.1:41000/x'), isNull);
  });

  test('a refusal before the first picture may be for a cookie the engine did '
      'not give back, for the name of who asks, or for how it asks', () {
    final forgets = _full.copyWith(serverCookies: false);
    ProxyReason? way(
      int? status, {
      EngineCapabilities? on,
      bool hasPlayed = false,
      String url = 'https://a.example/x',
      MediaType type = MediaType.progressive,
    }) => secondWayFor(
      _remote(url: url, type: type),
      on ?? forgets,
      kind: status == 403 ? FailureKind.expired : FailureKind.network,
      httpStatus: status,
      hasPlayed: hasPlayed,
    );
    for (final (status, expected, givesBack) in [
      (401, ProxyReason.cookies, null),
      (403, ProxyReason.cookies, ProxyReason.agent),
      (428, ProxyReason.agent, ProxyReason.agent),
      (400, ProxyReason.parts, ProxyReason.parts),
      (416, ProxyReason.parts, ProxyReason.parts),
      // Round in a circle.
      (302, ProxyReason.cookies, null),
      (404, null, null),
      (410, null, null),
      (500, null, null),
      (null, null, null),
    ]) {
      expect(way(status), expected, reason: '$status');
      // Then the link has run out.
      expect(way(status, hasPlayed: true), isNull);
      expect(way(status, hasPlayed: true, on: _full), isNull);
      expect(way(status, on: _full), givesBack, reason: '$status');
      expect(way(status, url: 'http://127.0.0.1:41000/x'), isNull);
    }
    // A playlist and its parts are small: nobody refuses those for that.
    expect(way(400, type: MediaType.hls), isNull);
  });

  test("what an extension's interceptor answers is asked for in no other form, "
      'and what holds under its own name alone is', () {
    ProxyReason? way(RemoteSource source, int status) => secondWayFor(
      source,
      _full,
      kind: FailureKind.network,
      httpStatus: status,
    );
    final intercepted = RemoteSource(
      uri: Uri.parse('https://a.example/x'),
      mediaType: MediaType.progressive,
      interceptorHandle: 'cs3:1',
    );
    final checked = _remote(
      type: MediaType.progressive,
      headers: {'cookie': 'sid=1; cf_clearance=good'},
    );
    for (final status in [400, 416]) {
      expect(way(intercepted, status), isNull, reason: '$status');
      expect(way(checked, status), ProxyReason.parts, reason: '$status');
    }
  });

  test('no other name is tried for what holds under its own alone, nor past an '
      "extension's interceptor", () {
    for (final source in [
      _remote(headers: {'cookie': 'sid=1; cf_clearance=good'}),
      RemoteSource(
        uri: Uri.parse('https://a.example/x'),
        mediaType: MediaType.hls,
        interceptorHandle: 'cs3:1',
      ),
    ]) {
      final way = secondWayFor(
        source,
        _full,
        kind: FailureKind.expired,
        httpStatus: 403,
      );
      expect(way, isNull);
    }
    // Nor for the refusal of a server of keys.
    final keys = secondWayFor(
      _remote(),
      _full,
      kind: FailureKind.drm,
      httpStatus: 403,
    );
    expect(keys, isNull);
  });

  test('a login never goes straight to an engine that may show it to another '
      'server', () async {
    final leaks = _full.copyWith(authorizationStays: false);
    final source = _remote(headers: {'Authorization': 'made-up'});
    final gateway = RecordingGateway();
    expect(
      await planDelivery(source, leaks, gateway: gateway),
      isA<Handed>()
          .having((it) => it.via, 'via', AppRoute.proxy)
          .having((it) => it.reason, 'reason', ProxyReason.authorization),
    );
    // Without the DNS service it could play, without the proxy it can't.
    for (final dnsOverHttps in [false, true]) {
      expect(
        await planDelivery(
          source,
          leaks.copyWith(dnsOverHttps: false),
          gateway: RecordingGateway(serves: false),
          dnsOverHttps: dnsOverHttps,
        ),
        _skipped(UnplayableReason.proxy),
      );
    }
  });

  test("an extension's own playlist plays without the viewer's DNS when the "
      "proxy can't serve it", () async {
    final gateway = RecordingGateway(serves: false);
    final source = _remote(url: 'http://127.0.0.1:41000/own.m3u8');
    final plan = await planDelivery(
      source,
      _full.copyWith(dnsOverHttps: false),
      gateway: gateway,
      dnsOverHttps: true,
    );
    expect(_sourceOf(plan), same(source));
    expect(gateway.asked, ['wrap:dnsOverHttps']);
  });

  group('the second way', () {
    Future<DeliveryPlan> plan(
      PlaybackSource source, {
      RecordingGateway? gateway,
      EngineCapabilities on = _full,
      bool dnsOverHttps = false,
    }) => planDelivery(
      source,
      on,
      gateway: gateway ?? RecordingGateway(),
      dnsOverHttps: dnsOverHttps,
      secondWay: ProxyReason.tls,
    );

    test('leads through the proxy', () async {
      final gateway = RecordingGateway();
      expect(await plan(_remote(), gateway: gateway), _handed(AppRoute.proxy));
      expect(gateway.asked, ['wrap:tls']);
    });

    test('is none for what goes there anyway', () async {
      final gateway = RecordingGateway();
      final cookie = _remote(headers: {'Cookie': 'a=1'});
      expect(
        await plan(cookie, on: _few, gateway: gateway),
        _handed(AppRoute.proxy),
      );
      expect(gateway.asked, ['wrap:headers']);
    });

    test("leaves torrents, files and the app's own addresses as they "
        'are', () async {
      final gateway = RecordingGateway();
      for (final source in [
        TorrentSource(Uri.parse('http://127.0.0.1:8090/stream')),
        LocalSource(Uri.parse('file:///a.mkv')),
        _remote(url: 'http://127.0.0.1:41000/x'),
      ]) {
        expect(_sourceOf(await plan(source, gateway: gateway)), same(source));
      }
      expect(gateway.asked, isEmpty);
    });

    test('is not done without: such a source is skipped, whatever else the '
        'proxy was for', () async {
      for (final dnsOverHttps in [false, true]) {
        expect(
          await plan(
            _remote(),
            on: _full.copyWith(dnsOverHttps: false),
            gateway: RecordingGateway(serves: false),
            dnsOverHttps: dnsOverHttps,
          ),
          _skipped(UnplayableReason.proxy),
        );
      }
    });

    test('is done without where the server is only slow', () async {
      final source = _remote();
      final gateway = RecordingGateway(serves: false);
      final plan = await planDelivery(
        source,
        _full,
        gateway: gateway,
        secondWay: ProxyReason.slowHost,
      );
      expect(_sourceOf(plan), same(source));
      expect(gateway.asked, ['wrap:slowHost']);
    });
  });

  test('a source the engine plays only in part is deferred, and handed over '
      'once that will do', () async {
    final onePeriod = _full.copyWith(dashMultiPeriod: false);
    Future<DeliveryPlan> plan({bool allowDegraded = false}) => planDelivery(
      _remote(type: MediaType.dash),
      onePeriod,
      gateway: RecordingGateway(),
      mpd: _mpd(periods: 3),
      allowDegraded: allowDegraded,
    );
    const inPart = DegradedReason.dashLongestPeriodOnly;
    expect(
      await plan(),
      isA<Deferred>().having((d) => d.reason, 'reason', inPart),
    );
    expect(
      await plan(allowDegraded: true),
      isA<Handed>().having((h) => h.degraded, 'degraded', inPart),
    );
  });

  test("torrents, files and the app's own addresses are handed over as they "
      'are', () async {
    final gateway = RecordingGateway();
    for (final source in [
      TorrentSource(Uri.parse('http://127.0.0.1:8090/stream')),
      LocalSource(Uri.parse('file:///a.mkv')),
      _remote(
        url: 'http://127.0.0.1:41000/proxy?url=x',
        headers: {'Cookie': 'a=1'},
      ),
    ]) {
      final plan = await planDelivery(source, _few, gateway: gateway);
      expect(_sourceOf(plan), same(source));
    }
    expect(gateway.asked, isEmpty);
  });

  test('a manifest tells what it holds, however long it is', () async {
    String manifest(int length) =>
        '<MPD type="dynamic"><Period/><Period/></MPD>${' ' * length}';
    for (final length in [0, 300 << 10]) {
      final summary = (await mpdSummaryOf(manifest(length)))!;
      expect((summary.isLive, summary.periodCount), (true, 2));
      expect(await mpdSummaryOf('no manifest${' ' * length}'), isNull);
    }
  });

  test('whether the manifest is needed first', () {
    final dash = _remote(type: MediaType.dash);
    final notLive = _full.copyWith(dashLive: false);
    expect(needsMpd(dash, _full), isFalse);
    expect(needsMpd(dash, notLive), isTrue);
    expect(needsMpd(dash, _full.copyWith(dashMultiPeriod: false)), isTrue);
    expect(needsMpd(_remote(), notLive), isFalse, reason: 'not DASH');
    final own = _remote(type: MediaType.dash, url: 'http://127.0.0.1:9/m.mpd');
    expect(
      needsMpd(own, notLive),
      isTrue,
      reason: "one of the app's own servers may serve a live manifest too",
    );
    final two = _remote(type: MediaType.dash, keys: {'k1': 'v1', 'k2': 'v2'});
    expect(needsMpd(two, _full), isFalse);
    expect(
      needsMpd(two, _full.copyWith(clearKeyMultiKey: false)),
      isTrue,
      reason: 'which of the keys it is',
    );
  });
}
