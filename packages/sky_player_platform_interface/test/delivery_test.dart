import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

const full = EngineCapabilities(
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
);

RemoteSource remote({
  MediaType type = MediaType.hls,
  String url = 'https://a.example/x',
  Map<String, String> headers = const {},
  Map<String, String> keys = const {},
  DrmScheme drm = DrmScheme.none,
  String? interceptor,
  bool? live,
}) => RemoteSource(
  uri: Uri.parse(url),
  mediaType: type,
  headers: headers,
  clearKeys: keys,
  drm: drm,
  interceptorHandle: interceptor,
  isLiveHint: live,
);

MpdSummary mpd({
  bool live = false,
  int periods = 1,
  Set<String> kids = const {},
}) => MpdSummary(isLive: live, periodCount: periods, defaultKids: kids);

void main() {
  test('torrents and local files are always direct', () {
    const bare = EngineCapabilities(name: 'bare');
    expect(
      deliveryFor(
        TorrentSource(Uri.parse('http://127.0.0.1:8090/stream')),
        bare,
      ),
      isA<Direct>(),
    );
    expect(
      deliveryFor(LocalSource(Uri.parse('file:///a.mkv')), bare),
      isA<Direct>(),
    );
  });

  test('a loopback address needs no proxy', () {
    const bare = EngineCapabilities(name: 'bare', hls: true);
    final s = remote(
      url: 'http://127.0.0.1:4000/proxy?url=x',
      headers: {'Cookie': 'a=1'},
      interceptor: 'cs3:1',
    );
    expect(deliveryFor(s, bare, dnsOverHttps: true), const Direct());
    expect(isLoopback(Uri.parse('http://localhost:1/')), isTrue);
    expect(isLoopback(Uri.parse('http://[::1]:1/')), isTrue);
    expect(isLoopback(Uri.parse('http://127.0.0.2:1/')), isFalse);
  });

  test('an Authorization goes through the proxy where a playlist could lead it '
      'to another server', () {
    const via = ViaProxy(ProxyReason.authorization);
    final leaks = full.copyWith(authorizationStays: false);
    for (final name in ['Authorization', 'authorization']) {
      final login = {'Referer': 'https://a.example/', name: 'made-up'};
      for (final (type, expected) in [
        (MediaType.hls, via),
        (MediaType.dash, via),
        // One address, and curl leaves the header out behind a redirect.
        (MediaType.progressive, const Direct()),
      ]) {
        final source = remote(type: type, headers: login);
        expect(deliveryFor(source, leaks), expected, reason: '$name $type');
        expect(deliveryFor(source, full), const Direct());
      }
    }
    expect(
      deliveryFor(remote(headers: {'Cookie': 'a=1'}), leaks),
      const Direct(),
    );
    expect(
      deliveryFor(
        remote(url: 'http://127.0.0.1:1/x', headers: {'Authorization': 'a'}),
        leaks,
      ),
      const Direct(),
    );
  });

  test('cookies of a server are no reason before it has refused', () {
    final source = remote(headers: {'Cookie': 'a=1'});
    expect(
      deliveryFor(source, full.copyWith(serverCookies: false)),
      const Direct(),
    );
  });

  test('what an engine lacks it lacks for a loopback address too', () {
    const url = 'http://127.0.0.1:4000/proxy?url=x';
    expect(
      deliveryFor(remote(url: url), full.copyWith(hls: false)),
      const Unplayable(UnplayableReason.hls),
    );
    expect(
      deliveryFor(
        remote(type: MediaType.dash, url: url, keys: {'k1': 'v1', 'k2': 'v2'}),
        full.copyWith(clearKeyMultiKey: false),
      ),
      const Unplayable(UnplayableReason.clearKeyMultiKey),
    );
    expect(
      deliveryFor(
        remote(type: MediaType.dash, url: url),
        full.copyWith(dashMultiPeriod: false),
        mpd: mpd(periods: 3),
      ),
      const Direct(degraded: DegradedReason.dashLongestPeriodOnly),
    );
  });

  test('a cookie header stays direct on engines that send all headers', () {
    final d = deliveryFor(
      remote(headers: {'Cookie': 'sid=1', 'Referer': 'https://a/'}),
      full,
    );
    expect(d, isA<Direct>().having((x) => x.degraded, 'degraded', isNull));
  });

  test('a header the engine cannot send goes through the proxy', () {
    final twoHeadersOnly = full.copyWith(
      headers: HeaderSupport.userAgentAndReferer,
    );
    expect(
      deliveryFor(
        remote(headers: {'USER-AGENT': 'x', 'referer': 'y'}),
        twoHeadersOnly,
      ),
      isA<Direct>(),
    );
    expect(
      deliveryFor(remote(headers: {'Cookie': 'a=1'}), twoHeadersOnly),
      isA<ViaProxy>().having((p) => p.reason, 'reason', ProxyReason.headers),
    );
    final tizenLike = full.copyWith(headers: HeaderSupport.userAgentAndCookie);
    expect(
      deliveryFor(
        remote(headers: {'User-Agent': 'x', 'Cookie': 'a=1'}),
        tizenLike,
      ),
      isA<Direct>(),
    );
    expect(
      deliveryFor(remote(headers: {'Referer': 'r'}), tizenLike),
      isA<ViaProxy>(),
    );
    expect(
      deliveryFor(
        remote(headers: {'X-Any': '1'}),
        full.copyWith(headers: HeaderSupport.none),
      ),
      isA<ViaProxy>(),
    );
  });

  test('hls or dash on an engine without it is unplayable', () {
    expect(
      deliveryFor(remote(), full.copyWith(hls: false)),
      isA<Unplayable>().having((u) => u.reason, 'reason', UnplayableReason.hls),
    );
    expect(
      deliveryFor(remote(type: MediaType.dash), full.copyWith(dash: false)),
      isA<Unplayable>().having(
        (u) => u.reason,
        'reason',
        UnplayableReason.dash,
      ),
    );
  });

  test('live dash needs dashLive, known from the manifest or the hint', () {
    final noLive = full.copyWith(dashLive: false);
    expect(
      deliveryFor(remote(type: MediaType.dash), noLive, mpd: mpd(live: true)),
      isA<Unplayable>().having(
        (u) => u.reason,
        'reason',
        UnplayableReason.dashLive,
      ),
    );
    expect(
      deliveryFor(remote(type: MediaType.dash, live: true), noLive),
      isA<Unplayable>(),
    );
    expect(deliveryFor(remote(type: MediaType.dash), noLive), isA<Direct>());
    // The manifest knows better than the provider.
    expect(
      deliveryFor(remote(type: MediaType.dash, live: true), noLive, mpd: mpd()),
      isA<Direct>(),
    );
  });

  test('drm the engine lacks is unplayable', () {
    expect(
      deliveryFor(
        remote(type: MediaType.dash, drm: DrmScheme.widevine),
        full.copyWith(widevine: false),
      ),
      isA<Unplayable>().having(
        (u) => u.reason,
        'reason',
        UnplayableReason.widevine,
      ),
    );
    expect(
      deliveryFor(
        remote(type: MediaType.dash, keys: {'k1': 'v1'}),
        full.copyWith(clearKey: false),
      ),
      isA<Unplayable>().having(
        (u) => u.reason,
        'reason',
        UnplayableReason.clearKey,
      ),
    );
  });

  test('two keys on a single-key engine are unplayable', () {
    final single = full.copyWith(clearKeyMultiKey: false);
    final two = remote(type: MediaType.dash, keys: {'k1': 'v1', 'k2': 'v2'});
    expect(
      deliveryFor(two, single),
      isA<Unplayable>().having(
        (u) => u.reason,
        'reason',
        UnplayableReason.clearKeyMultiKey,
      ),
    );
    // The manifest says only one key is really used, so it can play.
    expect(deliveryFor(two, single, mpd: mpd(kids: {'k1'})), isA<Direct>());
    // One key given, but the manifest needs two.
    expect(
      deliveryFor(
        remote(type: MediaType.dash, keys: {'k1': 'v1'}),
        single,
        mpd: mpd(kids: {'k1', 'k2'}),
      ),
      isA<Unplayable>(),
    );
    // The manifest names no key, so both may be needed.
    expect(
      deliveryFor(two, single, mpd: mpd()),
      const Unplayable(UnplayableReason.clearKeyMultiKey),
    );
  });

  test('a source has as many keys as its manifest names, or as it brought', () {
    final two = remote(type: MediaType.dash, keys: {'k1': 'v1', 'k2': 'v2'});
    expect(keyCountOf(two, null), 2);
    expect(keyCountOf(two, mpd()), 2);
    expect(keyCountOf(two, mpd(kids: {'k1'})), 1);
    expect(keyCountOf(two, mpd(kids: {'k1', 'k2', 'k3'})), 3);
    expect(keyCountOf(remote(), null), 0);
  });

  test('an interceptor or DoH the engine lacks goes through the proxy', () {
    expect(
      deliveryFor(
        remote(interceptor: 'cs3:1'),
        full.copyWith(videoInterceptor: false),
      ),
      isA<ViaProxy>().having(
        (p) => p.reason,
        'reason',
        ProxyReason.interceptor,
      ),
    );
    expect(
      deliveryFor(
        remote(),
        full.copyWith(dnsOverHttps: false),
        dnsOverHttps: true,
      ),
      isA<ViaProxy>().having(
        (p) => p.reason,
        'reason',
        ProxyReason.dnsOverHttps,
      ),
    );
    expect(
      deliveryFor(remote(), full.copyWith(dnsOverHttps: false)),
      isA<Direct>(),
    );
  });

  test('unplayable wins over the proxy', () {
    final caps = full.copyWith(dash: false, headers: HeaderSupport.none);
    expect(
      deliveryFor(
        remote(type: MediaType.dash, headers: {'Cookie': 'a=1'}),
        caps,
      ),
      isA<Unplayable>(),
    );
  });

  test('a proxy that cannot serve a source says why it was needed', () {
    const e = ProxyUnavailable(ProxyReason.headers, 'the proxy is off');
    expect(e, isA<Exception>());
    expect(e.toString(), contains('headers'));
    expect(e.toString(), contains('the proxy is off'));
  });

  test('several periods without support still play, marked degraded', () {
    final d = deliveryFor(
      remote(type: MediaType.dash),
      full.copyWith(dashMultiPeriod: false),
      mpd: mpd(periods: 3),
    );
    expect(
      d,
      isA<Direct>().having(
        (x) => x.degraded,
        'degraded',
        DegradedReason.dashLongestPeriodOnly,
      ),
    );
  });
}
