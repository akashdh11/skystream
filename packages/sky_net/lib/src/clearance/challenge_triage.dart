/// What a response says about a site's bot check.
///
/// The same four values, in the same order, as v2's `Triage`
/// (`lib/core/network/clearance/challenge_triage.dart`). It is copied here
/// because neither `sky_extensions` nor new app code may import that file
/// (Ruling 2G-12).
enum ChallengeTriage {
  /// No check: the site answered.
  none,

  /// A check a browser can clear: Cloudflare's challenge, or DDoS-Guard's.
  challenge,

  /// A block page: no check clears it (Cloudflare's "Sorry, you have been
  /// blocked", a firewall rule, a country ban).
  block,

  /// A Cloudflare 403 or 503 whose headers don't tell a challenge from a
  /// block or the site's own error: the body decides ([triageChallengeBody]).
  unsure,
}

/// Whether a cookie named [name] is a bot check's own: what Cloudflare's,
/// DDoS-Guard's, AWS WAF's, Vercel's, Anubis' or HostAdmin's check leaves. A
/// site's other cookies in the app's browser, a person's sign-in among them,
/// are not a check's.
///
/// This copies v2's `isCheckCookie` rule for rule
/// (`lib/core/network/clearance/challenge_triage.dart`), which neither
/// `sky_extensions` nor new app code may import (Ruling 2G-12).
bool isCheckCookie(String name) =>
    name == 'cf_clearance' ||
    name == '_cfuvid' ||
    name.startsWith('__cf') ||
    name.startsWith('cf_chl') ||
    name.startsWith('cf_ob') ||
    name.startsWith('__ddg') ||
    name == 'aws-waf-token' ||
    name == '_vcrcs' ||
    name.contains('anubis-auth') ||
    name.startsWith('ha-waf-');

/// Classifies a response from its status and headers alone, which is all a
/// streamed response offers before its body is read.
///
/// This copies v2's `triageHeaders` rule for rule
/// (`lib/core/network/clearance/challenge_triage.dart`), which neither
/// `sky_extensions` nor new app code may import (Ruling 2G-12).
///
/// [header] returns a header's value, or null.
ChallengeTriage triageChallengeHeaders(
  int status,
  String? Function(String name) header,
) {
  if (header('cf-mitigated')?.toLowerCase() == 'challenge') {
    return ChallengeTriage.challenge;
  }
  // AWS WAF (IMDb's, a 202) and Vercel (a 429) say so in headers of their own.
  if (header('x-amzn-waf-action')?.toLowerCase() == 'challenge' ||
      header('x-vercel-mitigated')?.toLowerCase() == 'challenge') {
    return ChallengeTriage.challenge;
  }
  final server = header('server')?.toLowerCase() ?? '';
  if (server.contains('ddos-guard') && (status == 403 || status == 503)) {
    return ChallengeTriage.unsure;
  }
  if (!server.contains('cloudflare')) return ChallengeTriage.none;
  if (status == 403 || status == 503 || status == 429) {
    return ChallengeTriage.unsure;
  }
  return ChallengeTriage.none;
}

/// Settles an [ChallengeTriage.unsure] response from the start of its body.
///
/// This copies v2's `triageBody` rule for rule
/// (`lib/core/network/clearance/challenge_triage.dart`), which neither
/// `sky_extensions` nor new app code may import (Ruling 2G-12).
///
/// Block pages go first: Cloudflare puts its bot-detection script
/// (`/cdn-cgi/challenge-platform/scripts/jsd/`) in block pages and ordinary
/// ones alike, so only the challenge's own script (`.../h/`) counts.
ChallengeTriage triageChallengeBody(String body) {
  if (body.contains('Attention Required! | Cloudflare') ||
      body.contains('Sorry, you have been blocked') ||
      body.contains('cf-error-details')) {
    return ChallengeTriage.block;
  }
  if (body.contains('_cf_chl_opt') ||
      body.contains('/cdn-cgi/challenge-platform/h/') ||
      body.contains('<title>Just a moment...</title>') ||
      (body.contains('ddos-guard') && body.contains('check.ddos-guard.net'))) {
    return ChallengeTriage.challenge;
  }
  return ChallengeTriage.none;
}

/// Reads a page that answers 200 and is a check all the same, from the start
/// of its body: Anubis' (its assets live under `/.within.website/`), or
/// HostAdmin's ("Verification..." with its own `ha-waf-` cookie). Only a 200
/// with no content type, or an HTML one, can be.
///
/// This copies v2's `triagePage` rule for rule
/// (`lib/core/network/clearance/challenge_triage.dart`), which neither
/// `sky_extensions` nor new app code may import (Ruling 2G-12).
///
/// [header] returns a header's value, or null.
ChallengeTriage triageChallengePage(
  int status,
  String? Function(String name) header,
  String body,
) {
  if (status != 200) return ChallengeTriage.none;
  final type = header('content-type')?.toLowerCase();
  if (type != null && !type.contains('html')) return ChallengeTriage.none;
  if (body.contains('/.within.website/')) return ChallengeTriage.challenge;
  if (body.contains('<title>Verification...</title>') &&
      (header('set-cookie') ?? '').contains('ha-waf-')) {
    return ChallengeTriage.challenge;
  }
  return ChallengeTriage.none;
}
