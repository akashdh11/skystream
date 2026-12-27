import 'package:flutter_test/flutter_test.dart';
import 'package:sky_net/sky_net.dart';

void main() {
  test('defaults are the contract values', () {
    const c = SkyHttpConfig();
    expect(c.connectTimeout, const Duration(seconds: 15));
    expect(c.receiveTimeout, const Duration(seconds: 30));
    expect(c.userAgent, kDefaultBrowserUserAgent);
    expect(c.gzip, isTrue);
    expect(c.maxConnectionsPerHost, 6);
    expect(c.jsonIsolateThreshold, 64 * 1024);
    expect(c.retry.maxRetries, 2);
    expect(c.coalesce, isTrue);
  });
  test('v2Compatible matches dio_client_provider.dart today', () {
    const c = SkyHttpConfig.v2Compatible;
    expect(c.connectTimeout, const Duration(seconds: 15));
    expect(c.receiveTimeout, const Duration(seconds: 15));
    expect(c.maxConnectionsPerHost, 10);
    expect(c.idleTimeout, const Duration(minutes: 5));
    expect(c.socketConnectTimeout, const Duration(seconds: 10));
    expect(c.dohResolveGuard, const Duration(seconds: 6));
    expect(c.retry.maxRetries, 0);
    expect(c.coalesce, isFalse);
    expect(c.gzip, isTrue);
  });
  test('the DoH waits together stay inside the advertised connect budget', () {
    // dio's connect timeout wraps the whole HttpClient.openUrl call. Inside it
    // the connection factory waits for the DoH settings, then for the lookup,
    // and must still have time left to connect by host name.
    for (final c in const [SkyHttpConfig(), SkyHttpConfig.v2Compatible]) {
      expect(c.dohReadyGuard + c.dohResolveGuard, lessThan(c.connectTimeout));
    }
  });
  test('backoff is 500 ms x 2^n within +-20 %', () {
    const p = RetryPolicy();
    expect(p.backoff(0, 0.5), const Duration(milliseconds: 500));
    expect(p.backoff(1, 0.5), const Duration(milliseconds: 1000));
    expect(p.backoff(0, 0.0), const Duration(milliseconds: 400));
    expect(p.backoff(1, 0.999999).inMilliseconds, inInclusiveRange(1199, 1200));
    expect(p.statuses, {408, 429, 500, 502, 503, 504});
    expect(p.maxRetryAfter, const Duration(seconds: 10));
  });
  test('the user agent is byte-identical to v2', () {
    expect(
      kDefaultBrowserUserAgent,
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36',
    );
  });

  // The cases below pin contract values the five above leave open.

  test('the pool, DoH and clearance defaults are the contract values', () {
    const c = SkyHttpConfig();
    expect(c.idleTimeout, const Duration(minutes: 5));
    expect(c.socketConnectTimeout, const Duration(seconds: 10));
    expect(c.dohResolveGuard, const Duration(seconds: 6));
    expect(c.dohReadyGuard, const Duration(seconds: 1));
    expect(c.clearanceReadyGuard, const Duration(seconds: 3));
    expect(c.retry.baseDelay, const Duration(milliseconds: 500));
    expect(c.retry.jitter, 0.2);
  });
  test('v2Compatible differs from the defaults in exactly four fields', () {
    const d = SkyHttpConfig();
    const v = SkyHttpConfig.v2Compatible;
    expect(v.connectTimeout, d.connectTimeout);
    expect(v.userAgent, d.userAgent);
    expect(v.gzip, d.gzip);
    expect(v.idleTimeout, d.idleTimeout);
    expect(v.socketConnectTimeout, d.socketConnectTimeout);
    expect(v.dohResolveGuard, d.dohResolveGuard);
    expect(v.dohReadyGuard, d.dohReadyGuard);
    expect(v.clearanceReadyGuard, d.clearanceReadyGuard);
    expect(v.jsonIsolateThreshold, d.jsonIsolateThreshold);
    expect(v.receiveTimeout, isNot(d.receiveTimeout));
    expect(v.maxConnectionsPerHost, isNot(d.maxConnectionsPerHost));
    expect(v.retry, same(RetryPolicy.none));
    expect(v.coalesce, isNot(d.coalesce));
  });
  test('RetryPolicy.none never retries', () {
    expect(RetryPolicy.none.maxRetries, 0);
  });
  test('a huge attempt does not wrap', () {
    const p = RetryPolicy();
    final slow = p.backoff(20, 0.5);
    for (final attempt in [63, 64, 100, 5000]) {
      expect(p.backoff(attempt, 0.5), greaterThanOrEqualTo(slow));
    }
  });

  group('SkyNetExtra', () {
    const keys = [
      SkyNetExtra.noRetry,
      SkyNetExtra.idempotent,
      SkyNetExtra.noCoalesce,
      SkyNetExtra.cache,
      SkyNetExtra.cacheResult,
      SkyNetExtra.coalesced,
      SkyNetExtra.keepRawBody,
      SkyNetExtra.rawBody,
      SkyNetExtra.attempt,
      SkyNetExtra.internal,
    ];
    test('every key starts with sky.', () {
      for (final key in keys) {
        expect(key, startsWith('sky.'));
        expect(key.length, greaterThan('sky.'.length));
      }
    });
    test('no two keys are the same string', () {
      expect(keys.toSet(), hasLength(keys.length));
    });
  });
}
