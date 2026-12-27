/// The CloudStream engine's web port (plan 2F-7, Ruling 2F-8): what the
/// engine asks of the app's browser and its bot-check clearance, and what the
/// runtime tells a new engine about the app.
///
/// The engine sends its plugins' requests itself, in the JVM, with the
/// clearances the app handed it. It asks the app only for what a browser
/// does: a bot check to clear (`solve`), a request a site takes only from one
/// of its own pages (`fetch`), and a page to load hidden while the engine
/// watches its requests (`resolve`: CloudStream's `WebViewResolver` on the
/// JVM). It reports the sites it found moved, and those that let only the
/// browser through, for the app to keep for its later runs.
///
/// `CloudStreamRuntime` routes all of it to the port and sends the answers
/// back: see [CloudStreamWeb]. The pages extension screens show (`page`,
/// `navigate`, `closePage`, `eval`) are not the port's.
library;

/// The app's side of the CloudStream engine's web work. `CloudStreamRuntime`
/// routes to it (Rulings 2F-41 to 2F-45):
/// - on every engine start, before any call, it tells the engine the app's
///   [repositories], its [language] and the [clearances], in that order;
/// - on [clearancesChanged] it tells a running engine the [clearances] again,
///   300 ms after the last of a burst; on [languageChanges], the language at
///   once;
/// - the engine's `siteMoved`, `siteMoveDropped` and `siteBrowserOnly` events
///   go to [siteMoved], [siteMoveDropped] and [siteBrowserOnly];
/// - its `webRequest`s whose `op` is `solve`, `fetch` or `resolve` go to
///   [answer], whose answer goes back to the engine;
/// - [siteOf] and the moves in [clearances] decide which plugin a bot check is
///   filed under (`CloudStreamRuntime.checkSourceFor`).
///
/// The app's is `AppCloudStreamWeb`, over its bot-check clearance; tests pass
/// fakes. Nothing it is given or gives is logged: cookies, agents, header
/// values, bodies and addresses stay out of the runtime's log lines.
abstract interface class CloudStreamWeb {
  /// Every site's clearance, as the engine's `setClearances` takes it:
  /// `{sites: [{site, cookies: {name: value}, secure?: [name], userAgent,
  /// browserOnly?}], moves: {host: origin}}`. A site is a registrable domain,
  /// and covers its subdomains. `secure` names the cookies for https alone. The
  /// moves are the hosts that moved, each to the origin it moved to, whose
  /// requests the engine sends there.
  Map<String, Object?> clearances();

  /// Fires when [clearances] may have changed. Listened to once.
  Stream<void> get clearancesChanged;

  /// The engine's `siteMoved` event: a request for [from] reached [to]
  /// through permanent redirects that kept its path and query, so the site
  /// may have moved. Whether the two hosts are two sites is the app's to say.
  void siteMoved(String from, String to);

  /// The engine's `siteMoveDropped` event: [from]'s new domain didn't answer,
  /// so its move is dropped.
  void siteMoveDropped(String from);

  /// The engine's `siteBrowserOnly` event: the site of [url] lets only the
  /// browser through. It is kept, so the engine's later runs know it.
  void siteBrowserOnly(String url);

  /// The site [url] is on: its registrable domain.
  String siteOf(String url);

  /// The answer to a `webRequest` whose `op` is `solve`, `fetch` or
  /// `resolve`, [request] being the event as the engine sent it. The runtime
  /// sends the answer back with the request's `rid` (the engine's `webReply`;
  /// `webAnswer` for a resolve):
  /// - `solve` (`url`; `failed`: the cookies of the clearance the request met
  ///   the check with; `isPage: false` for a request that is no page load, whose
  ///   address can hold a person's key and isn't to be kept): `{cookies,
  ///   secure?, userAgent, earned}`, the site's clearance, or nothing when it
  ///   has none;
  /// - `fetch` (`url`, `method`, `headers`, `body`): `{status, url, headers,
  ///   body}`, the request sent from inside a page on its site, or nothing;
  /// - `resolve` (`url`, `headers`, `script`, `timeoutMs`): nothing, once the
  ///   app is done with the page it loaded.
  ///
  /// An empty answer, or a throw, tells the engine the app couldn't.
  ///
  /// [personWaiting]: a person waits on the engine (a title opening, its
  /// links), so a check that wants a person may ask them. [stillWaiting]:
  /// whether that person still does, asked right before such a check would
  /// open by itself, perhaps minutes later (plan 4A, Ruling 4A-R7); with none,
  /// they count as waiting. [checkSource]: the plugin a check met is filed
  /// under.
  ///
  /// A resolve's page is reported once it is there through [onOpened]: its
  /// `timeoutMs` counts from then on, not from the call, for it may have
  /// waited for room behind others. False: nobody waits for it any more, and
  /// it closes unused. It hands the engine each request it makes through
  /// [onRequest], which answers true once the engine has what it waited for
  /// (the page then closes), and each result of its script through
  /// [onScript]. The runtime gives the three to a resolve only (Ruling 2F-47).
  ///
  /// They are void once the answer is sent, which ends the resolve: from then
  /// on [onOpened] and [onRequest] send nothing and answer so that the page
  /// closes, and [onScript] does nothing. Nothing reaches the engine after its answer.
  Future<Map<String, Object?>> answer(
    Map<String, dynamic> request, {
    required bool personWaiting,
    required String checkSource,
    bool Function()? stillWaiting,
    Future<bool> Function()? onOpened,
    Future<bool> Function(String url, String? method)? onRequest,
    Future<void> Function(String result)? onScript,
  });

  /// The app's language, as a language tag (`hi`, `pt-BR`): extensions'
  /// resources loaded from then on use their strings in it, where they ship
  /// them.
  String get language;

  /// Each change of [language]. Listened to once.
  Stream<String> get languageChanges;

  /// The app's active CloudStream repositories, `{url, name}` each: what
  /// plugins read as CloudStream's list of repositories.
  Future<List<Map<String, Object?>>> repositories();
}

/// Which provider a bot check on [url] belongs to, by its id, as v2's
/// `cloudStreamCheckSource` filed it (Ruling 2F-44): the provider [running]
/// whose home site, or a site that home site moved to by [moves], is [url]'s
/// site; else the only provider running; else none in particular (`cs3`).
/// The engine's requests don't say which plugin sent them.
///
/// [siteOf] reads an address's site. [moves] are a [CloudStreamWeb.clearances]
/// snapshot's, by host: any host of a provider's site that moved counts.
String cloudStreamCheckSource(
  String url,
  Iterable<({String provider, String mainUrl})> running, {
  required String Function(String url) siteOf,
  Map<String, String> moves = const {},
}) {
  final calls = running.toList();
  final site = siteOf(url);
  if (site.isNotEmpty) {
    for (final (:provider, :mainUrl) in calls) {
      if ((Uri.tryParse(mainUrl)?.host ?? '').isEmpty) continue;
      final home = siteOf(mainUrl);
      if (home == site) return provider;
      for (final MapEntry(key: host, value: origin) in moves.entries) {
        if (siteOf(_addressOf(host)) == home && siteOf(origin) == site) {
          return provider;
        }
      }
    }
  }
  final providers = {for (final call in calls) call.provider};
  return providers.length == 1 ? providers.single : 'cs3';
}

/// The moves in a [CloudStreamWeb.clearances] snapshot, `{host: origin}`:
/// none when it has none, or they are not that.
Map<String, String> cloudStreamMovesOf(Map<String, Object?> clearances) => {
  if (clearances['moves'] case final Map<Object?, Object?> moves)
    for (final MapEntry(:key, :value) in moves.entries)
      if ((key, value) case (final String host, final String origin))
        host: origin,
};

/// An address on [host], for [CloudStreamWeb.siteOf]: a move is kept by its
/// host alone.
String _addressOf(String host) => Uri(scheme: 'https', host: host).toString();
