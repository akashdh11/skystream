import 'dart:async';
import 'dart:io';

import 'package:challenge_browser/challenge_browser.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../logger/app_logger.dart';
import '../../providers/device_info_provider.dart';
import 'browser_update.dart';
import 'captcha_solver.dart';
import 'clearance_interceptor.dart';
import 'clearance_solver.dart';
import 'clearance_store.dart';
import 'sheet_strings.dart';
import 'site_checks.dart';
import 'site_keys.dart';
import 'widget_tap.dart';

/// Shows the page in [browser], whose check wants a person, in the check sheet
/// with these [strings]: how the sheet was left. [cleared] completes once the
/// check has cleared.
typedef CheckSheet = Future<ChallengeSheetResult> Function({
  required ChallengeBrowser browser,
  required ChallengeSheetStrings strings,
  required Future<void> cleared,
});

/// The app's bot-check clearances: one store and one solver, used by every
/// extension kind and every client. A check cleared for one extension's
/// request is cleared for all of them on that site, for as long as the site's
/// clearance lasts.
class Clearance {
  Clearance._();

  static final instance = Clearance._();

  ClearanceStore? _store;
  SiteKeys? _siteKeys;
  ClearanceSolver? _solver;
  Captchas? _captchas;
  Future<void>? _ready;

  /// The saved clearances, being read or read.
  Future<ClearanceStore>? _loaded;

  /// What the app gave ([showChecksWith], [fitTo]), for the solver there is
  /// and for one built later.
  CheckSheet? _sheet;
  bool Function()? _appSeen;
  DeviceProfile? _profile;

  /// Whether [init] has finished.
  bool get isReady => _solver != null;

  ClearanceStore get store => _store!;
  SiteKeys get siteKeys => _siteKeys!;
  ClearanceSolver get solver => _solver!;

  /// Each site's check this run, for the screens that wait on them: the
  /// solver's own, so what it reports is what screens read.
  SiteChecks get checks => _solver!.checks;

  /// Plugins' captcha tokens (`solveCaptcha`); null before [init] finishes.
  Captchas? get captchas => _captchas;

  /// Reads the Public Suffix List and the saved clearances. Opens no browser.
  ///
  /// The clearances live in Application Support, never Documents: they are
  /// session cookies and a record of the sites used, and on iOS Documents is
  /// shown in Files and copied into unencrypted backups.
  Future<void> init() => _ready ??= _init();

  /// Takes [address], that of a Stremio add-on that goes, out of the saved
  /// clearances ([ClearanceStore.forgetAddress]), and ends once that is saved.
  ///
  /// It reads them when nobody has yet, and waits for no more of [init] than
  /// that. It throws when they can't be read or written.
  Future<void> forgetAddress(String address) async =>
      (_store ?? await _load()).forgetAddress(address);

  Future<ClearanceStore> _load() async {
    try {
      return await (_loaded ??= _read());
    } on Object {
      // Whoever asks next tries again.
      _loaded = null;
      rethrow;
    }
  }

  static Future<ClearanceStore> _read() async {
    final support = await getApplicationSupportDirectory();
    final store = ClearanceStore(
      file: File(p.join(support.path, 'clearance', 'clearances.json')),
    );
    await store.load();
    return store;
  }

  Future<void> _init() async {
    try {
      final keys = await SiteKeys.load();
      final store = await _load();
      _siteKeys = keys;
      _store = store;
      final solver = _solver = ClearanceSolver(store: store, siteKeys: keys);
      _captchas = CaptchaSolver(solver);
      _equip(solver);
      if (_profile case final profile?) fitTo(profile);
      await fitToBrowser(solver);
    } catch (e) {
      // Without it, requests go out as they come and checks stay unsolved.
      talker.error('[Clearance] init failed', e);
    }
  }

  /// Sets [solver] up for this platform's browser: whether it can tap a
  /// Cloudflare checkbox (not iOS) and read where its widget is (not
  /// Android), which way the device's language faces and where Cloudflare
  /// puts the widget in it, and on Android whether System WebView is too old.
  static Future<void> fitToBrowser(ClearanceSolver solver) async {
    try {
      final capabilities = await ChallengeBrowser.capabilities();
      solver
        ..canTap = capabilities.canTap
        ..isolatedWorlds = capabilities.isolatedWorlds
        ..rtl = widgetRtlIn(Platform.localeName)
        ..widgetRaised = widgetRaisedIn(Platform.localeName);
      if (Platform.isAndroid) {
        solver.engineOutdated = ClearanceSolver.engineIsOutdated(
          await ChallengeBrowser.engineVersion(),
        );
        solver.engineUpdatable =
            solver.engineOutdated && await browserUpdateIsPossible();
      }
    } catch (e) {
      talker.debug('[Clearance] no browser capabilities: $e');
    }
  }

  /// Opens the store's page of the browser engine
  /// ([ClearanceSolver.engineUpdatable]), and looks at the engine again when
  /// the person is back: with a newer one, whoever waits on a site asks it again,
  /// and that try runs its check.
  Future<void> updateBrowser() async {
    if (!await openBrowserUpdate()) return;
    _back?.dispose();
    _back = AppLifecycleListener(
      onResume: () {
        _back?.dispose();
        _back = null;
        if (_solver case final solver?) unawaited(_afterUpdate(solver));
      },
    );
  }

  static Future<void> _afterUpdate(ClearanceSolver solver) async {
    await fitToBrowser(solver);
    if (!solver.engineOutdated) solver.checks.engineRenewed();
  }

  /// Waits for the person to come back from the store.
  AppLifecycleListener? _back;

  /// Set up for tests, with a store and solver of their own. [checks], when
  /// given, must be the solver's: there is one list.
  @visibleForTesting
  void debugUse({
    required ClearanceStore store,
    required SiteKeys siteKeys,
    required ClearanceSolver solver,
    SiteChecks? checks,
  }) {
    assert(checks == null || identical(checks, solver.checks));
    _store = store;
    _siteKeys = siteKeys;
    _solver = solver;
    _captchas = CaptchaSolver(solver);
    _equip(solver);
    _ready = Future.value();
  }

  /// For tests of what asks for captcha tokens: [captchas] answers them; null
  /// puts back the solver's own, if there is a solver.
  @visibleForTesting
  void debugUseCaptchas(Captchas? captchas) {
    final solver = _solver;
    _captchas = captchas ?? (solver == null ? null : CaptchaSolver(solver));
  }

  /// From now on a check that wants a person is shown by [sheet], and opens by
  /// itself only while [appSeen] says that the person has the app before them
  /// ([ClearanceSolver.appSeen]). Null takes it back: Verify shows nothing then.
  ///
  /// The app gives it once, at start-up, and may do so before [init]: the
  /// solver gets it as it is built.
  void showChecksWith(CheckSheet? sheet, {bool Function()? appSeen}) {
    _sheet = sheet;
    _appSeen = appSeen;
    final solver = _solver;
    if (solver == null) return;
    solver
      ..presenter = _presenter
      ..appSeen = appSeen;
  }

  /// [_sheet] as the solver asks for it. Only a test's page has no browser, and
  /// can't be shown.
  CheckPresenter? get _presenter {
    final sheet = _sheet;
    if (sheet == null) return null;
    return ({required page, required site, required cleared}) async {
      return sheet(
        browser: page.browser ?? (throw StateError('no page to show')),
        strings: checkSheetStrings(site),
        cleared: cleared,
      );
    };
  }

  /// Sizes the solver for [profile]: fewer pages at once on a low-end
  /// device, whose memory a few heavy pages fill. As [showChecksWith], it may
  /// come before [init].
  void fitTo(DeviceProfile profile) {
    _profile = profile;
    _solver?.parallel = profile.isLowEnd
        ? ClearanceSolver.lowEndParallel
        : ClearanceSolver.defaultParallel;
  }

  /// Gives a new [solver] the sheet that the app gave before there was one. One
  /// that a test built keeps its own, unless the app gave some.
  void _equip(ClearanceSolver solver) {
    if (_sheet == null) return;
    solver
      ..presenter = _presenter
      ..appSeen = _appSeen;
  }

  /// The interceptor for a client, or null before [init] finishes.
  ClearanceInterceptor? interceptorFor(Dio dio) {
    final solver = _solver;
    if (solver == null) return null;
    return ClearanceInterceptor(
      dio: dio,
      store: store,
      solver: solver,
      siteKeys: siteKeys,
      checks: checks,
    );
  }

  /// Whether [a] and [b] are on one site, so that what signs in to one may go
  /// to the other. Before [init] finishes only the same host counts. An address
  /// with no host is on no site.
  bool sameSite(Uri a, Uri b) {
    if (a.host.isEmpty || b.host.isEmpty) return false;
    final keys = _siteKeys;
    if (keys == null) return a.host == b.host;
    return keys.siteOf(a.host) == keys.siteOf(b.host);
  }

  /// The clearance [uri]'s site holds, if any: its cookies for [uri], which
  /// are fewer over plain http, and the agent they hold under. For clients
  /// outside the shared one, such as the player's stream requests.
  ({Map<String, String> cookies, String agent})? forUri(Uri uri) {
    final store = _store;
    final keys = _siteKeys;
    if (store == null || keys == null) return null;
    final entry = store[keys.siteOf(uri.host)];
    if (entry == null || !entry.hasClearance) return null;
    return (
      cookies: {
        for (final c in entry.cookies)
          if (c.matches(uri)) c.name: c.value,
      },
      agent: entry.agent!,
    );
  }

  /// What an engine that sends its own requests gets of [uri]'s clearance:
  /// `{cookies: {name: value}, secure?: [name], userAgent}`, or null when there
  /// is none. It has every cookie that fits [uri]'s host and path, whether
  /// [uri] is https or not, and keeps those that `secure` names to https by
  /// itself.
  Map<String, Object?>? engineClearanceFor(Uri uri) {
    final entry = _store?[_siteKeys?.siteOf(uri.host) ?? ''];
    if (entry == null || !entry.hasClearance) return null;
    final secured = uri.replace(scheme: 'https');
    final cookies = [
      for (final c in entry.cookies)
        if (c.matches(secured)) c,
    ];
    return cookies.isEmpty ? null : _forEngine(cookies, entry.agent!);
  }

  static Map<String, Object?> _forEngine(
    List<StoredCookie> cookies,
    String agent,
  ) => {
    'cookies': {for (final c in cookies) c.name: c.value},
    if (cookies.any((c) => c.secure))
      'secure': [
        for (final c in cookies)
          if (c.secure) c.name,
      ],
    'userAgent': agent,
  };

  /// Every site that holds a clearance, for engines that send their own
  /// requests: `{site, browserOnly?}` and what [engineClearanceFor] gives.
  List<Map<String, Object?>> liveClearances() {
    final store = _store;
    if (store == null) return const [];
    return [
      for (final entry in store.all)
        if (entry.hasClearance)
          {
            'site': entry.site,
            ..._forEngine(entry.cookies, entry.agent!),
            if (entry.browserOnly) 'browserOnly': true,
          },
    ];
  }

  /// The cookies in [headers], on their way to [uri], that go over https alone,
  /// because a site check that was passed gave them so: each a name and its
  /// value. An extension may have been handed them, and may send them to another
  /// of its hosts, so other sites' secrets count too
  /// ([ClearanceStore.httpsOnlyAmong]).
  Set<(String, String)> httpsOnlyIn(Uri uri, Map<String, String> headers) {
    final store = _store;
    if (store == null) return const {};
    final sent = {
      for (final MapEntry(:key, :value) in headers.entries)
        if (key.toLowerCase() == 'cookie')
          for (final part in value.split(';')) ?_pair(part),
    };
    return store.httpsOnlyAmong(sent, to: _siteKeys?.siteOf(uri.host));
  }

  /// [headers] as a request to [uri] may have them: over plain http without
  /// those cookies that go over https alone ([httpsOnlyIn]).
  Map<String, String> asMayGoTo(Uri uri, Map<String, String> headers) {
    if (uri.isScheme('https')) return headers;
    final kept = httpsOnlyIn(uri, headers);
    if (kept.isEmpty) return headers;
    final sent = <String, String>{};
    headers.forEach((name, value) {
      if (name.toLowerCase() != 'cookie') {
        sent[name] = value;
        return;
      }
      final rest = [
        for (final part in value.split(';'))
          if (!kept.contains(_pair(part))) part.trim(),
      ].join('; ');
      if (rest.isNotEmpty) sent[name] = rest;
    });
    return sent;
  }

  /// One cookie of a `Cookie` header, or null for what is none.
  static (String, String)? _pair(String part) {
    final at = part.indexOf('=');
    return at <= 0
        ? null
        : (part.substring(0, at).trim(), part.substring(at + 1).trim());
  }

  /// Adds [uri]'s clearance to [headers]: its cookies merged into any Cookie
  /// header (the clearance's winning), and its agent unless the headers carry
  /// one already. Plain http gets none that is for https alone, also where
  /// [headers] had it already ([asMayGoTo]).
  Map<String, String> withClearance(Uri uri, Map<String, String> headers) {
    final own = asMayGoTo(uri, headers);
    final clearance = forUri(uri);
    if (clearance == null || clearance.cookies.isEmpty) return own;
    final merged = Map<String, String>.of(own);
    final cookieKey = merged.keys
        .where((k) => k.toLowerCase() == 'cookie')
        .firstOrNull;
    final cookies = <String, String>{};
    if (cookieKey != null) {
      for (final part in merged.remove(cookieKey)!.split(';')) {
        if (_pair(part) case (final name, final value)) cookies[name] = value;
      }
    }
    cookies.addAll(clearance.cookies);
    merged['Cookie'] = [for (final e in cookies.entries) '${e.key}=${e.value}']
        .join('; ');
    if (!merged.keys.any((k) => k.toLowerCase() == 'user-agent')) {
      merged['User-Agent'] = clearance.agent;
    }
    return merged;
  }
}
