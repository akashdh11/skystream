import 'package:flutter_test/flutter_test.dart';
import 'package:sky_net/sky_net.dart';

String? Function(String) _headers(Map<String, String> map) =>
    (name) => map[name];

void main() {
  group('triageChallengeHeaders', () {
    test('cf-mitigated: challenge is a challenge, whatever the status', () {
      expect(
        triageChallengeHeaders(403, _headers({'cf-mitigated': 'Challenge'})),
        ChallengeTriage.challenge,
      );
    });

    test("AWS WAF's and Vercel's headers are a challenge, any server", () {
      expect(
        triageChallengeHeaders(
          202,
          _headers({'x-amzn-waf-action': 'challenge', 'server': 'Server'}),
        ),
        ChallengeTriage.challenge,
      );
      expect(
        triageChallengeHeaders(
          429,
          _headers({'x-vercel-mitigated': 'challenge', 'server': 'Vercel'}),
        ),
        ChallengeTriage.challenge,
      );
      expect(
        triageChallengeHeaders(429, _headers({'server': 'Vercel'})),
        ChallengeTriage.none,
      );
    });

    test('ddos-guard on 403 or 503 is unsure, otherwise none', () {
      final ddg = _headers({'server': 'ddos-guard'});
      expect(triageChallengeHeaders(403, ddg), ChallengeTriage.unsure);
      expect(triageChallengeHeaders(503, ddg), ChallengeTriage.unsure);
      expect(triageChallengeHeaders(200, ddg), ChallengeTriage.none);
      expect(triageChallengeHeaders(429, ddg), ChallengeTriage.none);
    });

    test('Cloudflare on 403, 503 or 429 is unsure, on 200 none', () {
      final cf = _headers({'server': 'cloudflare'});
      for (final status in [403, 503, 429]) {
        expect(triageChallengeHeaders(status, cf), ChallengeTriage.unsure);
      }
      expect(triageChallengeHeaders(200, cf), ChallengeTriage.none);
      expect(triageChallengeHeaders(502, cf), ChallengeTriage.none);
    });

    test('header names and values are read without regard to case', () {
      expect(
        triageChallengeHeaders(403, _headers({'server': 'Cloudflare'})),
        ChallengeTriage.unsure,
      );
      expect(
        triageChallengeHeaders(
          202,
          _headers({'x-amzn-waf-action': 'CHALLENGE'}),
        ),
        ChallengeTriage.challenge,
      );
      expect(
        triageChallengeHeaders(
          429,
          _headers({'x-vercel-mitigated': 'CHALLENGE'}),
        ),
        ChallengeTriage.challenge,
      );
    });

    test('any other server is none', () {
      expect(
        triageChallengeHeaders(403, _headers({'server': 'nginx'})),
        ChallengeTriage.none,
      );
      expect(triageChallengeHeaders(403, _headers({})), ChallengeTriage.none);
    });
  });

  group('triageChallengeBody', () {
    test('each block marker is a block', () {
      for (final marker in [
        'Attention Required! | Cloudflare',
        'Sorry, you have been blocked',
        'cf-error-details',
      ]) {
        expect(triageChallengeBody(marker), ChallengeTriage.block);
      }
    });

    test('each challenge marker is a challenge', () {
      for (final marker in [
        '_cf_chl_opt',
        '/cdn-cgi/challenge-platform/h/',
        '<title>Just a moment...</title>',
        'ddos-guard check.ddos-guard.net',
      ]) {
        expect(triageChallengeBody(marker), ChallengeTriage.challenge);
      }
    });

    test('ddos-guard without its check address is none', () {
      expect(triageChallengeBody('ddos-guard'), ChallengeTriage.none);
      // (The address alone holds `ddos-guard` too, so it is the pair.)
    });

    test("Cloudflare's detection script alone is none", () {
      expect(
        triageChallengeBody(
          '<title>Site</title><script src="/cdn-cgi/challenge-platform/'
          'scripts/jsd/main.js"></script>',
        ),
        ChallengeTriage.none,
      );
      expect(
        triageChallengeBody('{"error":"forbidden"}'),
        ChallengeTriage.none,
      );
    });

    test('a block marker beside a challenge script is a block', () {
      expect(
        triageChallengeBody(
          '<title>Attention Required! | Cloudflare</title>'
          '<script>window._cf_chl_opt={}</script>',
        ),
        ChallengeTriage.block,
      );
    });
  });

  group('triageChallengePage', () {
    const anubis =
        '<link rel="stylesheet" href="/.within.website/x/xess/xess.min.css">';
    const hostAdmin = '<html><head><title>Verification...</title></head>';

    test("Anubis' page is a check: a 200 with no type, or an HTML one", () {
      for (final headers in [
        <String, String>{},
        {'content-type': 'text/html; charset=utf-8'},
        {'content-type': 'TEXT/HTML'},
      ]) {
        expect(
          triageChallengePage(200, _headers(headers), anubis),
          ChallengeTriage.challenge,
          reason: '$headers',
        );
      }
    });

    test("HostAdmin's page is a check only with its own cookie", () {
      expect(
        triageChallengePage(
          200,
          _headers({'set-cookie': 'ha-waf-token=1; Path=/'}),
          hostAdmin,
        ),
        ChallengeTriage.challenge,
      );
      expect(
        triageChallengePage(200, _headers({'set-cookie': 'sid=1'}), hostAdmin),
        ChallengeTriage.none,
      );
      expect(
        triageChallengePage(200, _headers({}), hostAdmin),
        ChallengeTriage.none,
      );
    });

    test('another status, a type that is not HTML, or another page is '
        'none', () {
      expect(
        triageChallengePage(403, _headers({}), anubis),
        ChallengeTriage.none,
      );
      expect(
        triageChallengePage(
          200,
          _headers({'content-type': 'application/json'}),
          anubis,
        ),
        ChallengeTriage.none,
      );
      expect(
        triageChallengePage(
          200,
          _headers({'content-type': 'text/html'}),
          '<html><head><title>Results</title></head>',
        ),
        ChallengeTriage.none,
      );
    });
  });
}
