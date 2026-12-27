import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:sky_extensions/sky_extensions.dart'
    show ClearanceAccess, ExtensionHttpException, SiteClearance;
import 'package:sky_net/sky_net.dart'
    show
        ChallengeTriage,
        isCheckCookie,
        isWebAddress,
        siteRootOf,
        triageChallengePage;
import 'package:skystream/core/network/clearance/clearance.dart' show Clearance;

/// The shared bot-check clearance as the JS runtime needs it (plan 2D-13),
/// over v2's `Clearance.instance`: one store and one solver for every
/// extension kind and every client, so a check one plugin cleared is cleared
/// for all of them on that site.
///
/// It reaches the clearance through `clearance.dart` alone, a file the player
/// imports. v2's engine went through three more: `challenge_triage.dart` and
/// `captcha_solver.dart`, which new code may not import (facts §4.6), and
/// `clearance_broker.dart`, which went with v2's engine in plan 2I. So what
/// it used of them is done here, as they did it:
/// - [withClearance] is `Clearance.withClearance`;
/// - [clearPageCheck] is v2's `_clearedPageCheck`: the page triaged as
///   `triagePage` triages it ([isPageCheck]), then solved as
///   `ClearanceBroker.solve` solved it, through the clearance's own solver;
/// - [solveCaptcha] is v2's `_solveCaptcha`, over `captchas?.solve`, with a
///   refusal's reason told as v2 told it;
/// - [solveSite] is `ClearanceBroker.solve` as v2's Nuvio runtime asked it
///   (plan 2E-2), at the site's root, its answer cut to the check cookies by
///   sky_net's copy of `isCheckCookie`.
///
/// It holds nothing of its own, and logs nothing.
final class AppClearanceAccess implements ClearanceAccess {
  const AppClearanceAccess();

  /// What v2 told a plugin that asked for a captcha before the clearance was
  /// set up.
  static const _notReady = "Captchas can't be solved yet";

  /// How v2's `CaptchaException` writes itself, before the reason the plugin
  /// is told. The type lives in `captcha_solver.dart`, which new code may not
  /// import, so it is known by its text.
  static const _captchaRefusal = 'CaptchaException: ';

  @override
  Map<String, String> withClearance(Uri url, Map<String, String> headers) =>
      Clearance.instance.withClearance(url, headers);

  /// Whether [body], the start of the answer to [url], is a check page
  /// answering 200, and its site now holds a clearance, so the request goes
  /// again with it.
  ///
  /// A site whose clearance is fresh is not solved again: the request goes
  /// again with what it holds, as v2 sent it. Otherwise the check is noted
  /// against the site, filed under [checkSource], and solved in a hidden page,
  /// or in the check sheet when [personWaiting] and the check wants a person.
  /// It is noted and solved at [url], which the store keeps in clear but for its
  /// query: whoever asks gives the site's root for what is no page load
  /// (`checkAddressOf`).
  /// Before the clearance is set up nothing is solved, and an address that is
  /// no web address, http or https with a host, is no check: nothing is
  /// asked, and nothing noted (Ruling 2E-38).
  @override
  Future<bool> clearPageCheck(
    Uri url,
    int statusCode,
    String body, {
    Map<String, List<String>> headers = const {},
    bool personWaiting = false,
    bool Function()? stillWaiting,
    String? checkSource,
  }) async {
    // A check is solved only at a web address (Ruling 2E-38): the check page
    // loads it, and the challenge browser's native loaders open any scheme.
    if (!isWebAddress(url) || !isPageCheck(statusCode, headers, body)) {
      return false;
    }
    final held = await _solved(
      url,
      at: url,
      personWaiting: personWaiting,
      stillWaiting: stillWaiting,
      checkSource: checkSource,
    );
    return held != null && held.cookies.isNotEmpty;
  }

  /// A token for [siteKey]'s captcha on [page], from the clearance's captchas.
  ///
  /// A refusal the captchas give a reason for throws
  /// [ExtensionHttpException] with that reason, as v2 told it to the plugin,
  /// and so does an ask before the clearance is set up. Any other failure is
  /// passed on as it is.
  @override
  Future<String?> solveCaptcha(
    String siteKey,
    Uri page, {
    required bool personWaiting,
    bool Function()? stillWaiting,
    String? checkSource,
  }) async {
    final captchas = Clearance.instance.captchas;
    if (captchas == null) throw const ExtensionHttpException(_notReady);
    try {
      return await captchas.solve(
        siteKey: siteKey,
        url: '$page',
        personWaiting: personWaiting,
        stillWaiting: stillWaiting,
        source: checkSource,
      );
    } on Object catch (error) {
      final text = '$error';
      if (text.startsWith(_captchaRefusal)) {
        throw ExtensionHttpException(text.substring(_captchaRefusal.length));
      }
      rethrow;
    }
  }

  /// [url]'s site cleared for a plugin that asks itself, a Nuvio scraper's
  /// `Cloudflare.solve`, as v2's `ClearanceBroker.solve` cleared it, the
  /// check filed under [checkSource] and shown to the person only with
  /// [personWaiting]. The check is noted at the site's root, never at [url]: the
  /// store keeps the path of the address it is given, and a plugin's can hold a
  /// key (2G's M4). It is solved there too, or at [url] where the root has none.
  ///
  /// The answer is what the site holds for [url] after, cut to its check
  /// cookies (`isCheckCookie`), with the agent they hold under, as v2's Nuvio
  /// runtime cut a grant: a site's other cookies, a person's sign-in among
  /// them, never reach plugin code. Null before the clearance is set up, for
  /// an address that is no web address, http or https with a host, which is
  /// then never noted or opened (Ruling 2E-38), or when the site holds no
  /// cookies after.
  @override
  Future<SiteClearance?> solveSite(
    Uri url, {
    required bool personWaiting,
    bool Function()? stillWaiting,
    String? checkSource,
  }) async {
    // Only at a web address, as a page check (Ruling 2E-38).
    if (!isWebAddress(url)) return null;
    final held = await _solved(
      url,
      at: siteRootOf(url),
      asked: url,
      personWaiting: personWaiting,
      stillWaiting: stillWaiting,
      checkSource: checkSource,
    );
    if (held == null || held.cookies.isEmpty) return null;
    return SiteClearance(
      cookies: Map.unmodifiable({
        for (final MapEntry(:key, :value) in held.cookies.entries)
          if (isCheckCookie(key)) key: value,
      }),
      userAgent: held.agent,
    );
  }

  /// What [url]'s site holds for [url] once its clearance is had as v2's
  /// `ClearanceBroker.solve` had it (`clearance_broker.dart:56-75`): a site
  /// whose clearance is fresh is not solved again; otherwise the check is
  /// noted at [at], filed under [checkSource], and solved there, in a hidden
  /// page, or in the check sheet when [personWaiting], and [stillWaiting] by
  /// then, and the check wants a person. [clearPageCheck] and [solveSite]
  /// differ only in [at], and in [asked], where it is solved if [at] has none.
  ///
  /// The site's cookies for [url] and the agent they hold under, or null
  /// before the clearance is set up, or when the site holds no clearance. Where
  /// some of them are for https alone they are those for [url] over https: the
  /// request that is sent again goes there, and one that takes them to plain
  /// http itself loses them on the way (`ClearanceInterceptor`).
  static Future<({Map<String, String> cookies, String agent})?> _solved(
    Uri url, {
    required Uri at,
    Uri? asked,
    required bool personWaiting,
    bool Function()? stillWaiting,
    String? checkSource,
  }) async {
    final clearance = Clearance.instance;
    if (!clearance.isReady) return null;
    final site = clearance.siteKeys.siteOf(url.host);
    if (!clearance.store.isFresh(site)) {
      final entry = clearance.store[site];
      final page = entry?.whereItHolds(at) ?? at;
      clearance.store.recordCheck(site, '$at');
      clearance.checks.met(site, source: checkSource);
      await clearance.solver.solve(
        page,
        personWaiting: personWaiting,
        stillWaiting: stillWaiting,
      );
      if (asked != null && clearance.solver.showsNoCheck(page)) {
        await clearance.solver.solveAt(
          entry?.whereItHolds(asked) ?? asked,
          root: page,
          personWaiting: personWaiting,
          stillWaiting: stillWaiting,
        );
      }
    }
    return clearance.forUri(clearance.store[site]?.whereItHolds(url) ?? url);
  }

  /// Whether an answer of [statusCode] with [headers] and [body] is a check
  /// page that answers 200, as v2's `triagePage` reads one, through sky_net's
  /// copy of it (`triageChallengePage`, Ruling 2E-44): Anubis' (its assets
  /// under `/.within.website/`), or HostAdmin's ("Verification..." with its
  /// own `ha-waf-` cookie). Only an HTML answer, or one with no type, can be.
  /// A header given more than once is read with all its values.
  @visibleForTesting
  static bool isPageCheck(
    int statusCode,
    Map<String, List<String>> headers,
    String body,
  ) =>
      triageChallengePage(statusCode, (name) => _header(headers, name), body) ==
      ChallengeTriage.challenge;

  /// Every value of header [name] in [headers], whatever its case, joined by
  /// line breaks, or null when there is none.
  static String? _header(Map<String, List<String>> headers, String name) {
    for (final MapEntry(:key, :value) in headers.entries) {
      if (key.toLowerCase() == name) return value.join('\n');
    }
    return null;
  }
}
