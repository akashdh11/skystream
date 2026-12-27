// sky_net's copy of v2's bot-check triage answers what v2's does, over one
// table of cases, compared by enum name (Ruling 2G-12), and so do its copies of
// v2's check-cookie rule (plan 2E-2) and of v2's rule for a check that answers
// 200 (plan 2E-5). A test may import v2's file to compare; neither
// sky_extensions nor app code may.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_net/sky_net.dart';
import 'package:skystream/core/network/clearance/challenge_triage.dart' as v2;

typedef _HeaderCase = ({int status, Map<String, String> headers});

const _headerCases = <_HeaderCase>[
  (status: 403, headers: {'cf-mitigated': 'challenge'}),
  (status: 200, headers: {'cf-mitigated': 'Challenge'}),
  (status: 200, headers: {'cf-mitigated': 'other'}),
  (
    status: 202,
    headers: {'x-amzn-waf-action': 'challenge', 'server': 'Server'},
  ),
  (status: 429, headers: {'x-vercel-mitigated': 'challenge'}),
  (status: 429, headers: {'server': 'Vercel'}),
  (status: 403, headers: {'server': 'ddos-guard'}),
  (status: 503, headers: {'server': 'DDoS-Guard'}),
  (status: 200, headers: {'server': 'ddos-guard'}),
  (status: 403, headers: {'server': 'cloudflare'}),
  (status: 503, headers: {'server': 'cloudflare'}),
  (status: 429, headers: {'server': 'cloudflare'}),
  (status: 200, headers: {'server': 'cloudflare'}),
  (status: 429, headers: {'server': 'ddos-guard'}),
  (status: 502, headers: {'server': 'cloudflare'}),
  (status: 403, headers: {'server': 'Cloudflare'}),
  (status: 202, headers: {'x-amzn-waf-action': 'CHALLENGE'}),
  (status: 429, headers: {'x-vercel-mitigated': 'CHALLENGE'}),
  (status: 403, headers: {'server': 'nginx'}),
  (status: 403, headers: <String, String>{}),
];

const _bodies = <String>[
  'Attention Required! | Cloudflare',
  'Sorry, you have been blocked',
  'cf-error-details',
  '_cf_chl_opt',
  '/cdn-cgi/challenge-platform/h/',
  '<title>Just a moment...</title>',
  'ddos-guard check.ddos-guard.net',
  'ddos-guard',
  'check.ddos-guard.net',
  '<script src="/cdn-cgi/challenge-platform/scripts/jsd/main.js"></script>',
  '{"error":"forbidden"}',
  '<title>Attention Required! | Cloudflare</title>'
      '<script>window._cf_chl_opt={}</script>',
  '',
];

/// Pages answering 200 or not, Anubis' and HostAdmin's checks among them:
/// their status, headers and the start of their body (plan 2E-5, Ruling
/// 2E-41).
typedef _PageCase = ({int status, Map<String, String> headers, String body});

const _anubisHead =
    '<!doctype html><html><head><title>Making sure you&#39;re not a bot!'
    '</title><link rel="stylesheet" '
    'href="/.within.website/x/xess/xess.min.css">';

const _hostAdminHead = '<html><head><title>Verification...</title></head>';

const _pageCases = <_PageCase>[
  (status: 200, headers: {'content-type': 'text/html'}, body: _anubisHead),
  (status: 200, headers: <String, String>{}, body: _anubisHead),
  (status: 200, headers: {'content-type': 'TEXT/HTML'}, body: _anubisHead),
  (status: 200, headers: {'content-type': 'text/plain'}, body: _anubisHead),
  (
    status: 200,
    headers: {'content-type': 'application/json'},
    body: '/.within.website/',
  ),
  (status: 403, headers: {'content-type': 'text/html'}, body: _anubisHead),
  (status: 503, headers: <String, String>{}, body: _anubisHead),
  (
    status: 200,
    headers: {'content-type': 'text/html', 'set-cookie': 'ha-waf-token=1'},
    body: _hostAdminHead,
  ),
  (
    status: 200,
    headers: {'set-cookie': 'session=1; ha-waf-hash=2'},
    body: _hostAdminHead,
  ),
  (status: 200, headers: {'content-type': 'text/html'}, body: _hostAdminHead),
  (
    status: 200,
    headers: {'content-type': 'text/html', 'set-cookie': 'session=1'},
    body: _hostAdminHead,
  ),
  (
    status: 200,
    headers: {'content-type': 'text/html', 'set-cookie': 'ha-waf-token=1'},
    body: '<title>Verification</title>',
  ),
  (
    status: 404,
    headers: {'set-cookie': 'ha-waf-token=1'},
    body: _hostAdminHead,
  ),
  (
    status: 200,
    headers: {'content-type': 'text/html'},
    body: '<html><head><title>Results</title></head><body>x</body>',
  ),
  (status: 200, headers: <String, String>{}, body: ''),
];

/// Cookie names: a check's own, each vendor's (v2's check_cookies_test.dart
/// names among them), then a site's own and near misses of each rule.
const _cookieNames = <String>[
  'cf_clearance',
  '_cfuvid',
  '__cf_bm',
  '__cflb',
  '__cfruid',
  '__cfduid',
  'cf_chl_rc_m',
  'cf_chl_2',
  'cf_ob_info',
  '__ddg1_',
  '__ddgid_',
  '__ddgmark_',
  'aws-waf-token',
  '_vcrcs',
  'techaro.lol-anubis-auth-347ddb4a',
  'within.website-x-cmd-anubis-auth',
  'anubis-auth',
  'ha-waf-ticket',
  'ha-waf-hash',
  'sessionid',
  'PHPSESSID',
  'MALSESSIONID',
  'cf_session',
  'token',
  'CF_CLEARANCE',
  'cf-clearance',
  'xcf_clearance',
  'cf_clearance2',
  '_cf',
  '_cfuvid2',
  'xcf_chl',
  'cf_o',
  '__dd',
  'aws-waf-token2',
  '_vcrcsx',
  'anubis_auth',
  'ha-waf',
  'xha-waf-ticket',
  '',
];

void main() {
  test('the enums hold the same names in the same order', () {
    expect(
      ChallengeTriage.values.map((v) => v.name),
      v2.Triage.values.map((v) => v.name),
    );
  });

  test('triageChallengeHeaders answers what v2 triageHeaders does', () {
    for (final c in _headerCases) {
      String? header(String name) => c.headers[name];
      expect(
        triageChallengeHeaders(c.status, header).name,
        v2.triageHeaders(c.status, header).name,
        reason: '${c.status} ${c.headers}',
      );
    }
  });

  test('triageChallengeBody answers what v2 triageBody does', () {
    for (final body in _bodies) {
      expect(
        triageChallengeBody(body).name,
        v2.triageBody(body).name,
        reason: body,
      );
    }
  });

  test('triageChallengePage answers what v2 triagePage does', () {
    for (final c in _pageCases) {
      String? header(String name) => c.headers[name];
      expect(
        triageChallengePage(c.status, header, c.body).name,
        v2.triagePage(c.status, header, c.body).name,
        reason: '${c.status} ${c.headers} ${c.body}',
      );
    }
    // The table holds pages of both answers, so a copy that gave one answer
    // for every page fails it.
    final answers = {
      for (final c in _pageCases)
        v2.triagePage(c.status, (name) => c.headers[name], c.body),
    };
    expect(answers, {v2.Triage.challenge, v2.Triage.none});
  });

  test('isCheckCookie answers what v2 isCheckCookie does', () {
    for (final name in _cookieNames) {
      expect(isCheckCookie(name), v2.isCheckCookie(name), reason: name);
    }
    // The table holds names of both answers, so a copy that gave one answer
    // for every name fails it.
    expect(_cookieNames.where(v2.isCheckCookie), isNotEmpty);
    expect(_cookieNames.where((name) => !v2.isCheckCookie(name)), isNotEmpty);
  });
}
