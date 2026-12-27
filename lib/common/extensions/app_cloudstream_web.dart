import 'dart:async';
import 'dart:ui' show Locale;

import 'package:challenge_browser/challenge_browser.dart'
    show CapturedRequest, InPageRequest, RendererGone;
import 'package:sky_core/sky_core.dart' show ExtensionSystem;
import 'package:sky_data/sky_data.dart' show ExtensionRepository;
import 'package:sky_extensions/sky_extensions.dart'
    show CloudStreamWeb, ExtensionLog;
import 'package:sky_net/sky_net.dart' show siteRootOf;
import 'package:skystream/core/network/clearance/clearance.dart' show Clearance;

/// The CloudStream engine's web port (plan 2F-7, Ruling 2F-8), over v2's
/// `Clearance.instance`: the one store and one solver every extension kind and
/// every client shares, so a check one plugin cleared is cleared for all of
/// them on that site.
///
/// It reaches the clearance through `clearance.dart` alone, a file the player
/// imports. v2's engine went through more: `site_keys.dart`, which new code
/// may not import, and `clearance_broker.dart`, `page_resolver.dart` and its
/// engine host, which went with v2's engine in plan 2I. So what it used of
/// them is done here, as they did it:
/// - a `solve` is v2's `CloudStreamWeb._solve` and `ClearanceBroker.solve`;
/// - a `fetch` is v2's `CloudStreamWeb._fetch` and
///   `ClearanceBroker.sendFromPage`, which left marking the site
///   browser-only to the engine;
/// - a `resolve` is v2's `CloudStreamWeb._resolve` and `resolvePage`;
/// - the moves and browser-only sites are v2's `recordSiteMoved`,
///   `forgetSiteMove` and `recordSiteBrowserOnly`;
/// - the snapshot is v2's clearance push, and [siteOf] the site keys' own.
///
/// The language is `appLocaleProvider`'s and the repositories are
/// `extensionRepositoryStoreProvider`'s CloudStream rows, which the app hands
/// in. It holds nothing of its own. The lines it logs name a site at most.
final class AppCloudStreamWeb implements CloudStreamWeb {
  /// A port speaking [locale], with [localeChanges] its changes (the app's
  /// `appLocaleProvider`), and [repositoryRows] the store's CloudStream rows.
  /// [clearanceReady] completes once the clearance is set up: the app starts
  /// that at launch, and asking again gives the same one. [log] takes the
  /// lines a resolve that failed logs.
  AppCloudStreamWeb({
    required Locale Function() locale,
    required Stream<Locale> localeChanges,
    required Future<List<ExtensionRepository>> Function() repositoryRows,
    Future<void> Function() clearanceReady = _setUpClearance,
    ExtensionLog? log,
  }) : _locale = locale,
       _localeChanges = localeChanges,
       _repositoryRows = repositoryRows,
       _clearanceReady = clearanceReady,
       _log = log;

  final Locale Function() _locale;
  final Stream<Locale> _localeChanges;
  final Future<List<ExtensionRepository>> Function() _repositoryRows;
  final Future<void> Function() _clearanceReady;
  final ExtensionLog? _log;

  static Future<void> _setUpClearance() => Clearance.instance.init();

  /// Headers a page load doesn't take from the caller: the browser sends its
  /// own agent and cookies (v2's `resolvePage`).
  static const _ownedByTheBrowser = {
    'user-agent',
    'cookie',
    'host',
    'content-length',
  };

  /// How long a resolve's page may take when the engine doesn't say.
  static const _defaultResolveTimeout = Duration(seconds: 60);

  /// `{sites: [], moves: {}}` before the clearance is set up.
  @override
  Map<String, Object?> clearances() {
    final clearance = Clearance.instance;
    if (!clearance.isReady) {
      return const {'sites': <Object?>[], 'moves': <String, String>{}};
    }
    return {
      'sites': clearance.liveClearances(),
      'moves': {
        for (final MapEntry(:key, :value) in clearance.store.moves.entries)
          key: '$value',
      },
    };
  }

  /// The store's changes. Asked for before the clearance is set up, it waits
  /// for that, then fires once, for what it loaded. Each read is a stream of
  /// its own.
  @override
  Stream<void> get clearancesChanged async* {
    final clearance = Clearance.instance;
    if (!clearance.isReady) {
      await _clearanceReady();
      // Without it, the engine's requests go out with no clearance.
      if (!clearance.isReady) return;
      yield null;
    }
    yield* clearance.store.changes;
  }

  /// Keeps the move by [from]'s host, to [to]'s origin, unless the two are
  /// one site: then it moved back, and the move is forgotten. An address [to]
  /// with no scheme is no move.
  @override
  void siteMoved(String from, String to) {
    final clearance = Clearance.instance;
    if (!clearance.isReady) return;
    final source = Uri.tryParse(from);
    final target = Uri.tryParse(to);
    if (source == null || source.host.isEmpty) return;
    if (target == null || !target.hasScheme) return;
    final keys = clearance.siteKeys;
    if (keys.siteOf(source.host) == keys.siteOf(target.host)) {
      clearance.store.forgetMove(source.host);
      return;
    }
    clearance.store.recordMove(
      source.host,
      Uri(
        scheme: target.scheme,
        host: target.host,
        port: target.hasPort ? target.port : null,
      ),
    );
  }

  @override
  void siteMoveDropped(String from) {
    final clearance = Clearance.instance;
    if (!clearance.isReady) return;
    final host = Uri.tryParse(from)?.host ?? '';
    if (host.isNotEmpty) clearance.store.forgetMove(host);
  }

  /// Marks [url]'s site browser-only, so its requests go to its pages first,
  /// in this engine's run and the next ones.
  @override
  void siteBrowserOnly(String url) {
    final clearance = Clearance.instance;
    if (!clearance.isReady) return;
    final host = Uri.tryParse(url)?.host ?? '';
    if (host.isEmpty) return;
    clearance.store.markBrowserOnly(clearance.siteKeys.siteOf(host));
  }

  /// By the Public Suffix List; before the clearance is set up, the host
  /// without `www.`.
  @override
  String siteOf(String url) {
    final host = Uri.tryParse(url)?.host ?? '';
    final clearance = Clearance.instance;
    if (clearance.isReady) return clearance.siteKeys.siteOf(host);
    final lower = host.toLowerCase();
    return lower.startsWith('www.') ? lower.substring(4) : lower;
  }

  /// Nothing before the clearance is set up, for an address with no host, or
  /// for a resolve with no [onRequest]: the engine's answer would be the
  /// page's requests. What fails unexpectedly throws, and the runtime answers
  /// the engine with nothing.
  @override
  Future<Map<String, Object?>> answer(
    Map<String, dynamic> request, {
    required bool personWaiting,
    required String checkSource,
    bool Function()? stillWaiting,
    Future<bool> Function()? onOpened,
    Future<bool> Function(String url, String? method)? onRequest,
    Future<void> Function(String result)? onScript,
  }) async {
    final url = Uri.tryParse(_text(request['url']) ?? '');
    if (url == null || url.host.isEmpty || !Clearance.instance.isReady) {
      return const {};
    }
    switch (request['op']) {
      case 'solve':
        final failed = request['failed'];
        return _solve(
          url,
          isPage: request['isPage'] != false,
          failed: failed is Map ? _texts(failed) : null,
          personWaiting: personWaiting,
          stillWaiting: stillWaiting,
          checkSource: checkSource,
        );
      case 'fetch':
        return _fetch(url, request);
      case 'resolve' when onRequest != null:
        await _resolve(url, request, onOpened, onRequest, onScript);
        return const {};
    }
    return const {};
  }

  /// [url]'s clearance: a fresh one as it is, else solved in a hidden page,
  /// or by a person in the check sheet while one waits. The check is filed
  /// under [checkSource], and under the site it moved from when it is
  /// reached through a move the app knows. [failed]: the cookies of the
  /// clearance the request met the check with. When they are the one held,
  /// it has lapsed however fresh, and is solved again, unless it was solved
  /// moments ago: then the check says the site lets only the browser through,
  /// and it goes back as earned. Nothing when there is none.
  ///
  /// The store keeps [url] without its query, in clear, for Verify to open it
  /// again. The address of a request that is no page load can hold a person's key
  /// in its path too: unless [isPage], the root of its host is filed. The check
  /// is solved at [url] all the same, as it may show nowhere else on the site.
  Future<Map<String, Object?>> _solve(
    Uri url, {
    required bool isPage,
    required Map<String, String>? failed,
    required bool personWaiting,
    required bool Function()? stillWaiting,
    required String checkSource,
  }) async {
    final clearance = Clearance.instance;
    final store = clearance.store;
    final keys = clearance.siteKeys;
    final site = keys.siteOf(url.host);
    final movedFrom = [
      for (final MapEntry(key: host, value: origin) in store.moves.entries)
        if (keys.siteOf(origin.host) == site) keys.siteOf(host),
    ].firstOrNull;
    final justSolved = clearance.solver.isJustSolved(site);
    final solving =
        !store.isFresh(site) || (_holds(site, failed) && !justSolved);
    if (solving) {
      // Asked first: the check is recorded, and the cookies are gone.
      final at = store[site]?.whereItHolds(url) ?? url;
      store.recordCheck(site, '${isPage ? url : siteRootOf(url)}');
      clearance.checks.met(site, source: checkSource, movedFrom: movedFrom);
      await clearance.solver.solve(
        at,
        filedAs: isPage ? at : siteRootOf(at),
        personWaiting: personWaiting,
        stillWaiting: stillWaiting,
      );
    }
    // The engine asks after an answer of the site's. One from before a solve
    // says nothing of what its clearance does.
    if (!solving) clearance.solver.heardFrom(site);
    final held = clearance.engineClearanceFor(url);
    if (held == null) return const {};
    return {...held, 'earned': solving || justSolved};
  }

  /// Whether [site]'s clearance is the one whose [cookies] met a check: each
  /// cookie they name is one it holds.
  static bool _holds(String site, Map<String, String>? cookies) {
    final entry = Clearance.instance.store[site];
    if (cookies == null || cookies.isEmpty || entry == null) return false;
    return cookies.entries.every(
      (sent) => entry.cookies.any(
        (held) => held.name == sent.key && held.value == sent.value,
      ),
    );
  }

  /// [request] sent from inside a page on [url]'s site, which refused it from
  /// the engine even with a fresh clearance: `{status, url, headers, body}`,
  /// or nothing when the page can't send it, the site refused the page too, or
  /// its clearance has lapsed.
  /// Whether the site lets only the browser through is the engine's to say.
  Future<Map<String, Object?>> _fetch(
    Uri url,
    Map<String, dynamic> request,
  ) async {
    final reply = await Clearance.instance.solver.sendFromPage(
      url,
      InPageRequest(
        '$url',
        method: _text(request['method']) ?? 'GET',
        headers: _texts(request['headers']),
        body: _text(request['body']),
      ),
    );
    if (reply == null) return const {};
    return {
      'status': reply.status,
      'url': '${reply.url}',
      'headers': reply.headers,
      'body': reply.body,
    };
  }

  /// Loads [url] in a hidden page from the solver's page budget, and hands
  /// each request the page makes to [onRequest], in order, until it answers
  /// true. It also ends when the request's `timeoutMs` passes (counted from
  /// when the page is there and [onOpened] said so, for it may have waited
  /// for room behind others), when the page's renderer ends, or when
  /// [onRequest] throws: whoever asked went away. A page [onOpened] answers
  /// false or fails for goes back unused: nobody waits for it any more.
  /// With a `script`,
  /// the page runs it after each request, one run at a time, and [onScript]
  /// gets each result.
  ///
  /// Never throws, and the page always goes back.
  Future<void> _resolve(
    Uri url,
    Map<String, dynamic> request,
    Future<bool> Function()? onOpened,
    Future<bool> Function(String url, String? method) onRequest,
    Future<void> Function(String result)? onScript,
  ) async {
    final timeoutMs = request['timeoutMs'];
    final timeout = timeoutMs is num
        ? Duration(milliseconds: timeoutMs.toInt())
        : _defaultResolveTimeout;
    final script = _text(request['script']);
    final headers = {
      for (final MapEntry(:key, :value) in _texts(request['headers']).entries)
        if (!_ownedByTheBrowser.contains(key.toLowerCase())) key: value,
    };
    final site = siteOf('$url');
    await Clearance.instance.solver.borrowPage().then<void>(
      (page) async {
        final done = Completer<void>();
        void finish() {
          if (!done.isCompleted) done.complete();
        }

        // Each request is handed over once the one before has been answered.
        var reported = Future<void>.value();
        var scripting = false;
        final events = page.events.listen((event) {
          if (event is RendererGone) return finish();
          if (event is! CapturedRequest) return;
          reported = reported.then((_) async {
            if (done.isCompleted) return;
            try {
              if (await onRequest('${event.url}', event.method)) finish();
            } on Object {
              finish();
            }
          });
          if (script == null || onScript == null || scripting) return;
          scripting = true;
          unawaited(() async {
            try {
              final result = await page.evaluate(script);
              if (!done.isCompleted) await onScript(result);
            } on Object {
              // Between documents, or the page has closed.
            } finally {
              scripting = false;
            }
          }());
        });
        try {
          if (onOpened != null && !await onOpened()) return;
          final deadline = DateTime.now().add(timeout);
          await page.setCapture(true);
          await page.load('$url', headers: headers);
          await done.future.timeout(
            deadline.difference(DateTime.now()),
            onTimeout: () {},
          );
        } on Object catch (error) {
          _debug('resolving a page on $site failed (${error.runtimeType})');
        } finally {
          finish();
          await events.cancel();
          await page.dispose();
        }
      },
      onError: (Object error) =>
          _debug('no page to resolve on $site (${error.runtimeType})'),
    );
  }

  @override
  String get language => _locale().toLanguageTag();

  @override
  Stream<String> get languageChanges =>
      _localeChanges.map((locale) => locale.toLanguageTag());

  /// The rows of CloudStream that are active and in use, in the store's
  /// order; one with no name goes by its address.
  @override
  Future<List<Map<String, Object?>>> repositories() async => [
    for (final row in await _repositoryRows())
      if (row.system == ExtensionSystem.cloudstream &&
          row.state == ExtensionRepository.activeState &&
          row.enabled)
        {'url': row.url, 'name': row.name ?? row.url},
  ];

  /// Logs [line] at the log's lowest level, its plain lines: v2 logged these
  /// at debug (`page_resolver.dart`), a level the log doesn't have (review
  /// M3).
  void _debug(String line) {
    try {
      _log?.call('CloudStream: $line');
    } on Object {
      // A log that throws must not stop the answer.
    }
  }

  static String? _text(Object? value) => value is String ? value : null;

  /// [json]'s entries as text, as v2 read headers and cookies.
  static Map<String, String> _texts(Object? json) => {
    if (json is Map)
      for (final MapEntry(:key, :value) in json.entries) '$key': '$value',
  };
}
