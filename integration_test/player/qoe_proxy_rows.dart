part of 'qoe_test.dart';

// The local proxy's rows (plan NP-05, Task 22): each wraps a source through the
// app's gateway for one of its reasons, as the next player will, plays what
// comes back with today's player, and releases it. They run when `QOE_ONLY`
// names them.

/// A host that nothing but the origin's `/dns-query` can find: no real name ends
/// in `.test` (RFC 2606). The origin's certificate has it too (`mkca.sh`).
const _dohOnly = 'qoe.test';

/// Whether the origin is on this device, as it is for the simulator and the
/// desktops. The gateway leaves a source on this device alone, so the rows call
/// the origin [_dohOnly] there.
final bool _originIsHere =
    InternetAddress.tryParse(_host)?.isLoopback ?? _host == 'localhost';

/// The host of what a row wraps ([_withOriginName]).
final String _originName = _originIsHere ? _dohOnly : _host;

/// SkyStream's own test extension, which the origin serves (`run.sh`).
const _testExtension = String.fromEnvironment('CS3_TEST_EXTENSION');

/// How much of the 4K film the interceptor's row reads: some 30 s of it.
const _bulkBytes = 100 * 1000 * 1000;

void _proxyRows() {
  _scenario('proxy-headers-hls', _proxyHeadersHls, whenAsked: true);
  _scenario('proxy-headers-dash', _proxyHeadersDash, whenAsked: true);
  _scenario('proxy-doh-hls', _proxyDohHls, whenAsked: true);
  _scenario(
    'proxy-interceptor-hls',
    _proxyInterceptorHls,
    whenAsked: true,
    plain: _ownServers,
  );
  _scenario('engine-dns', _engineDns, whenAsked: true, plain: _ownServers);
  _scenario('inline-dns', _inlineDns, whenAsked: true);
}

/// The servers of [_withTestExtension], as `host:port`.
final Set<String> _ownServers = {};

/// Sends the origin [cmd], which it has to take: a refused one would show much
/// later, as a name nobody finds.
Future<void> _controlOk(
  WidgetTester tester,
  String cmd,
  Map<String, String> query,
) async {
  final answer = await _control(tester, cmd, query);
  if (answer['ok'] != true) {
    throw TestFailure('the origin refused $cmd: $answer');
  }
}

/// The headers of the two header rows' source, each of which the origin wants
/// exactly so, and once, on every request.
const _exactHeaders = {
  'Cookie': 'sid=qoe; v=1',
  'Referer': 'http://page.qoe.test/film?a=1',
  'Origin': 'http://page.qoe.test',
  'User-Agent': 'QoE/1.0 (the proxy rows)',
};

/// What the proxy serves instead of [source] for as long as [play] runs.
Future<T> _wrapped<T>(
  WidgetTester tester,
  RemoteSource source,
  ProxyReason reason,
  Future<T> Function(RemoteSource wrapped) play,
) async {
  final gateway = _container!.read(proxyGatewayProvider);
  final wrapped = await whilePumping(tester, gateway.wrap(source, reason));
  if (wrapped.uri == source.uri) {
    throw TestFailure('the gateway left the source alone: nothing to prove');
  }
  try {
    return await play(wrapped);
  } finally {
    gateway.release(wrapped);
  }
}

/// Wraps [source] for [reason], opens it as a link handed in, does [then] with
/// the open player, and reports the row [name]: the play and whether it still
/// went on after [then], what the origin's log says of the requests, and what
/// [then] adds, and [afterwards], once the player has gone.
Future<void> _proxyRow(
  WidgetTester tester,
  String name, {
  required String path,
  required RemoteSource source,
  required ProxyReason reason,
  required Future<Map<String, Object?>> Function(_Opened opened) then,
  Future<Map<String, Object?>> Function()? afterwards,
  bool live = false,
}) async {
  // The log is read from a second before this: what an extension or the app
  // asked for until now is none of the film's.
  await pumpFor(tester, const Duration(seconds: 1));
  final since = _serverNowMs();
  final fields = await _wrapped(tester, source, reason, (wrapped) async {
    final (opened, why) = await _openOrWhy(
      tester,
      path,
      live: live,
      sources: [
        StreamResult(
          url: '${wrapped.uri}',
          source: 'Proxy',
          providerName: 'QoE',
        ),
      ],
      timeout: const Duration(minutes: 1),
    );
    if (opened == null) return {'played': false, 'failed': why};
    final (:playback, :trace, :ttff) = opened;
    final views = trace.startupViews;
    final more = await then(opened);
    final atEnd = {
      'playingAtEnd': playback.value.isPlaying && !playback.value.stalled,
      'startupViews': trace.startupViews - views,
      'stalls': trace.stalls().count,
    };
    final leave = await _leave(tester);
    trace.dispose();
    return {
      'ttffMs': ttff,
      'played': true,
      ...atEnd,
      ...more,
      'leaveMs': leave,
      ...?await afterwards?.call(),
    };
  });
  final requests = await _headeredSince(tester, since);
  _report(name, {
    'reason': reason.name,
    ...fields,
    'requestsRead': requests != null,
    ...headerMeasures([
      for (final request in requests ?? const <HeaderedRequest>[])
        if (!request.path.startsWith('/dns-query')) request,
    ]),
  });
}

Future<void> _wantExactHeaders(WidgetTester tester) async {
  for (final MapEntry(key: header, :value) in _exactHeaders.entries) {
    await _controlOk(tester, 'require', {
      'header': header,
      'value': value,
      'exact': '1',
    });
  }
}

/// NP-00's A04: a live feed whose origin wants its headers on everything. Its
/// playlist holds 24 s, so what plays after 40 s stands in a later one only.
Future<void> _proxyHeadersHls(WidgetTester tester) async {
  await _control(tester, 'reset', {'kbps': '30000'});
  await _startLiveFeed(tester, 'hls', 5);
  await _wantExactHeaders(tester);
  const path = 'live/index.m3u8';
  await _withOriginName(
    tester,
    () => _proxyRow(
      tester,
      'proxy-headers-hls',
      path: path,
      live: true,
      source: RemoteSource(
        uri: Uri.parse(_at(_originName, path)),
        mediaType: MediaType.hls,
        headers: _exactHeaders,
        isLiveHint: true,
      ),
      reason: ProxyReason.headers,
      then: (opened) async {
        await _watch(tester, opened.trace, const Duration(seconds: 40));
        return const {};
      },
    ),
  );
}

/// NP-00's A06: a DASH film with the same headers, and a jump to 80 % of it.
Future<void> _proxyHeadersDash(WidgetTester tester) async {
  await _control(tester, 'reset', {'kbps': '30000'});
  await _wantExactHeaders(tester);
  const path = 'dash/manifest.mpd';
  await _withOriginName(
    tester,
    () => _proxyRow(
      tester,
      'proxy-headers-dash',
      path: path,
      source: RemoteSource(
        uri: Uri.parse(_at(_originName, path)),
        mediaType: MediaType.dash,
        headers: _exactHeaders,
      ),
      reason: ProxyReason.headers,
      then: (opened) async {
        final (:playback, :trace, ttff: _) = opened;
        await _watch(tester, trace, const Duration(seconds: 10));
        final before = trace.stalls().count;
        final length = playback.value.duration.inMilliseconds;
        final position = playback.value.position.inMilliseconds;
        final jump = await _seekStep(
          tester,
          trace,
          length * 8 ~/ 10 - position,
          hls: true,
          settledAt: position,
        );
        await _watch(tester, trace, const Duration(seconds: 10));
        return {
          'lengthMs': length,
          'stallsBeforeJump': before,
          'jump': jump.result,
        };
      },
    ),
  );
}

/// The app's DNS setting asks the origin's service, which knows [_dohOnly], for
/// as long as [body] runs. The origin hears the name first: the app keeps "no
/// such name" for a minute.
///
/// With [tls] the service is an https one. The settings take no other, and the
/// player goes by no other: a row whose source the app wraps by itself needs it.
Future<T> _withOriginDns<T>(
  WidgetTester tester,
  Future<T> Function(void Function({required bool on}) use) body, {
  bool tls = false,
}) async {
  await _controlOk(tester, 'doh', {'name': _dohOnly, 'address': _host});
  return withDnsService(
    tester,
    _container!,
    '${tls ? 'https://$_host:$_tlsPort' : 'http://$_host:$_port'}/dns-query',
    body,
  );
}

/// [body], with a DNS that finds [_originName].
Future<T> _withOriginName<T>(WidgetTester tester, Future<T> Function() body) =>
    _originIsHere ? _withOriginDns(tester, (_) => body()) : body();

/// The origin's address for [path], as [_url] gives it, with [host] for its
/// name.
String _at(String host, String path) =>
    'http://$host:$_port/r/$_tag/$path?qoe=$_tag';

/// NP-00's A03: a film at a host that the device's own DNS doesn't know.
Future<void> _proxyDohHls(WidgetTester tester) async {
  await _control(tester, 'reset', {'kbps': '30000'});
  await _withOriginDns(tester, (_) async {
    const path = 'hls/master.m3u8';
    final since = _serverNowMs();
    await _proxyRow(
      tester,
      'proxy-doh-hls',
      path: path,
      source: RemoteSource(
        uri: Uri.parse(_at(_dohOnly, path)),
        mediaType: MediaType.hls,
      ),
      reason: ProxyReason.dnsOverHttps,
      then: (opened) async {
        await _watch(tester, opened.trace, const Duration(seconds: 15));
        return {'lookups': await _lookupsSince(tester, since)};
      },
    );
  });
}

/// How often the origin's DNS service was asked for [_dohOnly] since then.
Future<int?> _lookupsSince(WidgetTester tester, int serverEpochMs) async {
  final rows = await tester.runAsync(
    () => fetchJson(
      Uri.parse(_url('_control/requests'))
          .replace(queryParameters: {'since': '$serverEpochMs'}),
    ),
  );
  return rows is List ? lookupsOf(rows, _dohOnly) : null;
}

/// Installs the test extension as a person would, from a repository of this
/// row's, and gives its provider to [body]. It is gone again afterwards.
Future<T> _withTestExtension<T>(
  WidgetTester tester,
  Future<T> Function(SkyStreamProvider provider) body,
) async {
  final container = _container!;
  final server = await runAsyncOrThrow(tester, TestHttpServer.start);
  _ownServers.addAll([
    server.base.authority,
    Uri.parse(_testExtension).authority,
  ]);
  try {
    final repository = SyntheticExtensions.start(
      server,
      media: Uri.parse(_url('none')),
      cloudStreamPlugin: _testExtension,
    ).cloudStreamRepository;
    final changes = await ensureInstalled(
      tester,
      container,
      repository: repository,
      internalName: 'SkyStreamTest',
    );
    try {
      final served = await runAsyncOrThrow(
        tester,
        () => servedCloudStream(
          container,
          repository: repository,
          internalName: 'SkyStreamTest',
        ),
      );
      return await body(served.entry);
    } finally {
      await changes.undo(tester, container);
    }
  } finally {
    await tester.runAsync(server.close);
  }
}

/// The one link that the extension gives for [address] once it has read it, or
/// none when it couldn't.
Future<StreamResult?> _linkFor(
  WidgetTester tester,
  SkyStreamProvider provider,
  String address,
) async {
  try {
    final links = await whilePumping(
      tester,
      provider.loadStreams('$address#fetch', scope: CallScope()),
    );
    return links.firstOrNull;
  } on Exception {
    return null;
  }
}

/// The address of an interceptor's row: links of the test extension under a
/// folder `signed` have its interceptor, which signs each request.
String _signed(String path, {bool tls = false}) =>
    '${tls ? 'https://$_originName:$_tlsPort' : 'http://$_originName:$_port'}'
    '/r/$_tag/signed/$path?qoe=$_tag';

/// NP-00's A03 with an extension: a stream that plays only through its
/// extension's interceptor, then 4K as fast as that way carries it. Once more
/// from the TLS port where the device trusts the test's CA: the proxy does the
/// TLS, because the engine's own is slow on iOS.
Future<void> _proxyInterceptorHls(WidgetTester tester) async {
  const name = 'proxy-interceptor-hls';
  if (_testExtension.isEmpty) {
    _skip(name, 'no test extension (run.sh names one)');
    return;
  }
  await _control(tester, 'reset', {'kbps': '0'});
  await _withTestExtension(tester, (provider) async {
    for (final tls in [false, if (_tlsPort != 0 && _tlsTrust != 'none') true]) {
      await _withOriginName(tester, () async {
        const path = 'hls/master.m3u8';
        final address = _signed(path, tls: tls);
        // Always over http: the extension reads its page with the engine's own
        // TLS, which knows no CA of the test's. The film's TLS is the proxy's.
        final link = await _linkFor(tester, provider, _signed(path));
        final handle = link?.interceptorHandle;
        if (handle == null) {
          throw TestFailure('$name: ${link == null ? 'no link' : 'no handle'}');
        }
        // The page that the extension read itself had no signature.
        await _controlOk(tester, 'require', {
          'header': 'X-Sky-Signature',
          'value': 'signed',
          'exact': '1',
        });
        final headers = link!.headers ?? const <String, String>{};
        await _proxyRow(
          tester,
          tls ? '$name-tls' : name,
          path: path,
          source: RemoteSource(
            uri: parseAsWritten(address)!,
            mediaType: MediaType.hls,
            headers: headers,
            interceptorHandle: handle,
          ),
          reason: ProxyReason.interceptor,
          then: (opened) async {
            final cpu = await _engineCpuMs();
            await _watch(tester, opened.trace, const Duration(seconds: 60));
            final after = await _engineCpuMs();
            return {
              'height': opened.playback.value.videoSize?.height,
              if (cpu != null && after != null) 'cpuMsPerMinute': after - cpu,
            };
          },
          // The film's own bytes and its decoding are none of this.
          afterwards: () => _readBulk(
            tester,
            RemoteSource(
              uri: parseAsWritten(_signed('big4k.mp4', tls: tls))!,
              mediaType: MediaType.progressive,
              headers: headers,
              interceptorHandle: handle,
            ),
          ),
        );
      });
      await _control(tester, 'reset', {'kbps': '0'});
    }
  });
}

/// Reads [_bulkBytes] of [source] through a wrap of its own as fast as they
/// come: how fast that was, and the processor time that it took.
Future<Map<String, Object?>> _readBulk(
  WidgetTester tester,
  RemoteSource source,
) => _wrapped(tester, source, ProxyReason.interceptor, (wrapped) async {
  final cpu = await _engineCpuMs();
  final clock = Stopwatch()..start();
  final got = await whilePumping(tester, _readBytes(wrapped.uri, _bulkBytes));
  final ms = clock.elapsedMilliseconds;
  final after = await _engineCpuMs();
  return {
    'bulkBytes': got,
    'bulkMbps': (got * 8 / 1000 / ms * 10).round() / 10,
    if (cpu != null && after != null)
      'bulkCpuMsPerMb': ((after - cpu) * 1000000 / got * 10).round() / 10,
  };
});

/// The first [count] bytes of [address], or as many as come.
Future<int> _readBytes(Uri address, int count) async {
  final client = HttpClient()..autoUncompress = false;
  try {
    final request = await client.getUrl(address);
    request.headers.set(HttpHeaders.rangeHeader, 'bytes=0-${count - 1}');
    final response = await request.close();
    if (response.statusCode != HttpStatus.partialContent) {
      throw TestFailure('the 4K film: ${response.statusCode}');
    }
    var got = 0;
    await for (final piece in response) {
      got += piece.length;
    }
    return got;
  } finally {
    client.close(force: true);
  }
}

/// CLOCKS_PER_SEC is a million on every system but Windows, where `clock` is no
/// processor time.
@ffi.Native<ffi.Long Function()>(symbol: 'clock')
external int _clock();

/// The processor time that the engine has used, in ms: its own process's on the
/// desktops, all of the app's where it is one with it. Null where this system
/// doesn't say.
Future<int?> _engineCpuMs() async {
  if (Platform.isAndroid || Platform.isIOS) return _clock() ~/ 1000;
  if (Platform.isWindows) return null;
  if (Platform.isLinux) {
    // `ps` counts whole seconds there.
    for (final entry in Directory('/proc').listSync()) {
      try {
        final stat = File('${entry.path}/stat').readAsStringSync();
        final ms = statCpuMs(stat, parent: pid, command: 'java');
        if (ms != null) return ms;
      } on FileSystemException {
        // No process, or one that has just ended.
      }
    }
    return null;
  }
  final said = await Process.run('ps', ['-axo', 'ppid=,time=,comm=']);
  return childCpuMs('${said.stdout}', parent: pid, command: 'java');
}

/// Gap 4 against v2.9.1: a playlist that an extension wrote itself, whose
/// addresses are at a host that only the origin's DNS service knows. It plays
/// with the app's DNS setting on that service, not with it off, and with it on
/// again. It takes the way that an extension's playlist takes: the app serves
/// it from this device, and whatever wraps it for the engine is the app's own
/// doing.
Future<void> _inlineDns(WidgetTester tester) async {
  const path = 'hls/master.m3u8';
  if (_tlsPort == 0 || (_tlsTrust == 'none' && _tlsCa.isEmpty)) {
    _skip('inline-dns', 'nobody here trusts the TLS port of the DNS service');
    return;
  }
  await _control(tester, 'reset', {'kbps': '30000'});
  final written = withWholeAddresses(
    await runAsyncOrThrow(tester, () => fetchText(Uri.parse(_url(path)))),
    Uri.parse(_at(_dohOnly, path)),
  );
  final proxy = _container!.read(localProxyProvider);
  final addresses = AppStreamAddresses(proxy: proxy);
  if (_tlsCa.isNotEmpty) {
    _trustTlsCa(null);
    await whilePumping(tester, proxy.ensureStarted());
    await whilePumping(tester, proxy.debugAsk(_trustTlsCa));
  }
  final since = _serverNowMs();
  await _withOriginDns(tester, tls: true, (use) async {
    final plays = <bool>[];
    // What the player said where it didn't play. The report reads a field
    // 'failed' as a row that broke off, and the second play has to fail.
    final whyNot = <String?>[];
    // Why the app wrapped it, null where it didn't.
    final wrappedFor = <Object?>[];
    for (final on in const [true, false, true]) {
      use(on: on);
      await pumpFor(tester, const Duration(seconds: 1));
      final (opened, why) = await _openOrWhy(
        tester,
        path,
        sources: [
          StreamResult(
            url: await runAsyncOrThrow(
              tester,
              () => addresses.servePlaylist(written),
            ),
            source: 'Written by an extension',
            providerName: 'QoE',
          ),
        ],
        timeout: const Duration(minutes: 1),
      );
      plays.add(opened != null);
      whyNot.add(why);
      wrappedFor.add(
        (QoeLog.latest?.events ?? const <QoeEvent>[])
            .where((e) => e.kind == QoeEventKind.engine)
            .lastOrNull
            ?.fields['reason'],
      );
      if (opened == null) continue;
      await _watch(tester, opened.trace, const Duration(seconds: 10));
      await _leave(tester);
      opened.trace.dispose();
    }
    _report('inline-dns', {
      'plays': plays,
      'why': whyNot,
      'wrappedFor': wrappedFor,
      'lookups': await _lookupsSince(tester, since),
    });
  });
}

/// Has Dart's TLS trust [_tlsCa] in the isolate that calls it: each has a trust
/// of its own. A function by itself, so that it can be sent to the proxy's.
void _trustTlsCa(Object? _) => SecurityContext.defaultContext
    .setTrustedCertificatesBytes(base64Decode(_tlsCa));

/// Task 15A: an extension's own requests find a host through the app's DNS
/// setting, and follow it without a restart.
Future<void> _engineDns(WidgetTester tester) async {
  const name = 'engine-dns';
  if (_testExtension.isEmpty) {
    _skip(name, 'no test extension (run.sh names one)');
    return;
  }
  await _control(tester, 'reset', {'kbps': '30000'});
  final since = _serverNowMs();
  await _withTestExtension(tester, (provider) async {
    await _withOriginDns(tester, (use) async {
      final got = <bool>[];
      for (final on in const [true, false, true]) {
        use(on: on);
        // The engine hears of the change by the event loop's next turns.
        await pumpFor(tester, const Duration(seconds: 1));
        final link = await _linkFor(
          tester,
          provider,
          _at(_dohOnly, 'hls/master.m3u8'),
        );
        got.add(link != null);
      }
      _report(name, {
        'links': got,
        'lookups': await _lookupsSince(tester, since),
      });
    });
  });
}
