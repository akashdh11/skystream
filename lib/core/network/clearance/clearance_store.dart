import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:sky_core/sky_core.dart' show TmdbConfig;
import 'package:sky_net/sky_net.dart' show siteRootOf, withoutQuery;

/// A cookie as a clearance holds it.
@immutable
class StoredCookie {
  const StoredCookie({
    required this.name,
    required this.value,
    required this.domain,
    this.path = '/',
    this.expires,
    this.httpOnly = false,
    this.secure = false,
  });

  factory StoredCookie.fromJson(Map<String, dynamic> json) => StoredCookie(
    name: json['n'] as String,
    value: json['v'] as String,
    domain: json['d'] as String,
    path: json['p'] as String? ?? '/',
    expires: switch (json['e']) {
      final int ms => DateTime.fromMillisecondsSinceEpoch(ms),
      _ => null,
    },
    httpOnly: json['h'] == true,
    secure: json['s'] == true,
  );

  final String name;
  final String value;

  /// As the browser reports it: `.example.com` for the site and its
  /// subdomains, `example.com` for that host only.
  final String domain;
  final String path;

  /// Null for a session cookie.
  final DateTime? expires;
  final bool httpOnly;

  /// It goes over https alone. False too where nobody said: an Android whose
  /// browser gives no more of a cookie than its name and value.
  final bool secure;

  /// Whether a request to [uri] gets this cookie.
  bool matches(Uri uri) {
    if (secure && !uri.isScheme('https')) return false;
    final h = uri.host.toLowerCase();
    final d = domain.toLowerCase();
    final domainMatches = d.startsWith('.')
        ? h == d.substring(1) || h.endsWith(d)
        : h == d;
    if (!domainMatches) return false;
    final p = uri.path.isEmpty ? '/' : uri.path;
    return p == path ||
        p.startsWith(path.endsWith('/') ? path : '$path/') ||
        path == '/';
  }

  Map<String, dynamic> toJson() => {
    'n': name,
    'v': value,
    'd': domain,
    if (path != '/') 'p': path,
    if (expires != null) 'e': expires!.millisecondsSinceEpoch,
    if (httpOnly) 'h': true,
    if (secure) 's': true,
  };
}

/// What SkyStream knows about one site's bot check.
@immutable
class SiteClearance {
  const SiteClearance({
    required this.site,
    this.cookies = const [],
    this.agent,
    this.solvedAt,
    this.lifetime,
    this.lastAcceptedAt,
    this.browserOnly = false,
    this.lastCheckAt,
    this.checkUrl,
    this.needsPerson = false,
  });

  factory SiteClearance.fromJson(Map<String, dynamic> json) => SiteClearance(
    site: json['site'] as String,
    cookies: [
      for (final c in (json['cookies'] as List<dynamic>? ?? const []))
        StoredCookie.fromJson(c as Map<String, dynamic>),
    ],
    agent: json['agent'] as String?,
    solvedAt: _time(json['solvedAt']),
    lifetime: switch (json['lifetimeMin']) {
      final int min => Duration(minutes: min),
      _ => null,
    },
    lastAcceptedAt: _time(json['acceptedAt']),
    browserOnly: json['browserOnly'] == true,
    lastCheckAt: _time(json['checkAt']),
    checkUrl: json['checkUrl'] as String?,
  );

  static DateTime? _time(Object? ms) =>
      ms is int ? DateTime.fromMillisecondsSinceEpoch(ms) : null;

  /// The registrable domain (see `SiteKeys`).
  final String site;

  /// The cookies the check left: `cf_clearance` and whatever the site set.
  /// Empty when there is no clearance.
  final List<StoredCookie> cookies;

  /// The browser's user agent: the clearance holds only under it.
  final String? agent;
  final DateTime? solvedAt;

  /// How long the site's clearance lasts (its Challenge Passage), learned
  /// from when it first challenged again after a solve.
  final Duration? lifetime;

  /// The last time a request with the clearance got through.
  final DateTime? lastAcceptedAt;

  /// The site refuses requests from outside the browser even with a fresh
  /// clearance: its requests go through a page.
  final bool browserOnly;

  /// The last time a request to the site met a check.
  final DateTime? lastCheckAt;

  /// The page to load to clear the site's check, without its query
  /// ([ClearanceStore.filedFor]).
  final String? checkUrl;

  /// A hidden solve couldn't clear the check: a person has to. Not saved:
  /// after a restart, a site's next check is a new automatic try.
  final bool needsPerson;

  bool get hasClearance => cookies.isNotEmpty && agent != null;

  /// Whether a request to [uri] goes without some of the cookies that its host
  /// gets, because they are for https alone. A check that such a request meets
  /// says nothing of the clearance.
  bool keepsBackFrom(Uri uri) {
    if (uri.isScheme('https')) return false;
    final secured = uri.replace(scheme: 'https');
    return cookies.any((c) => c.secure && c.matches(secured));
  }

  /// Where a request to [uri] takes all of the cookies along: over https, when
  /// it [keepsBackFrom] there. An address with a port of its own names no
  /// counterpart, and stays as it is.
  Uri whereItHolds(Uri uri) =>
      keepsBackFrom(uri) && !uri.hasPort ? uri.replace(scheme: 'https') : uri;

  SiteClearance copyWith({
    List<StoredCookie>? cookies,
    String? agent,
    DateTime? solvedAt,
    Duration? lifetime,
    DateTime? lastAcceptedAt,
    bool? browserOnly,
    DateTime? lastCheckAt,
    String? checkUrl,
    bool? needsPerson,
  }) => SiteClearance(
    site: site,
    cookies: cookies ?? this.cookies,
    agent: agent ?? this.agent,
    solvedAt: solvedAt ?? this.solvedAt,
    lifetime: lifetime ?? this.lifetime,
    lastAcceptedAt: lastAcceptedAt ?? this.lastAcceptedAt,
    browserOnly: browserOnly ?? this.browserOnly,
    lastCheckAt: lastCheckAt ?? this.lastCheckAt,
    checkUrl: checkUrl ?? this.checkUrl,
    needsPerson: needsPerson ?? this.needsPerson,
  );

  Map<String, dynamic> toJson() => {
    'site': site,
    if (cookies.isNotEmpty) 'cookies': [for (final c in cookies) c.toJson()],
    if (agent != null) 'agent': agent,
    if (solvedAt != null) 'solvedAt': solvedAt!.millisecondsSinceEpoch,
    if (lifetime != null) 'lifetimeMin': lifetime!.inMinutes,
    if (lastAcceptedAt != null)
      'acceptedAt': lastAcceptedAt!.millisecondsSinceEpoch,
    if (browserOnly) 'browserOnly': true,
    if (lastCheckAt != null) 'checkAt': lastCheckAt!.millisecondsSinceEpoch,
    if (checkUrl != null) 'checkUrl': checkUrl,
  };
}

/// Every site's clearance, saved across restarts. One entry per site serves
/// every extension and every client.
class ClearanceStore {
  ClearanceStore({File? file, DateTime Function()? clock})
    : _file = file,
      _clock = clock ?? DateTime.now;

  /// How long a clearance counts as fresh when its site's lifetime isn't
  /// known yet, or the site is browser-only ([isFresh]): Cloudflare's default
  /// Challenge Passage.
  static const defaultLifetime = Duration(minutes: 30);

  /// Counted off a clearance's lifetime, so a clearance about to lapse isn't
  /// sent.
  static const _margin = Duration(minutes: 2);

  /// How soon after its solve a clearance meeting a check means that the site
  /// refuses the request, from outside the browser or from its own page: one
  /// that new hasn't lapsed.
  static const justSolved = Duration(seconds: 90);

  final File? _file;
  final DateTime Function() _clock;
  final Map<String, SiteClearance> _sites = {};
  final _changes = StreamController<void>.broadcast();
  Timer? _saveTimer;

  /// Fires after any change.
  Stream<void> get changes => _changes.stream;

  /// Hosts that moved, to the origin they moved to ([recordMove]). Saved.
  /// By host: another host of the same site may live elsewhere.
  final Map<String, Uri> _moves = {};

  /// The addresses of [forgetAddress] in this run. Not saved.
  final Map<String, _ForgottenAddress> _forgotten = {};

  /// Sites whose check the person asked not to open by itself.
  final Set<String> _quiet = {};

  /// Whether [site]'s check shouldn't open the sheet by itself: the person
  /// asked so. Verify still opens it.
  bool isQuiet(String site) => _quiet.contains(site);

  void setQuiet(String site, bool quiet) {
    final changed = quiet ? _quiet.add(site) : _quiet.remove(site);
    if (changed) _changed(saveNow: true);
  }

  /// Where [host] moved, when it did.
  Uri? movedTo(String host) => _moves[host];

  /// Every move, for the CloudStream engine.
  Map<String, Uri> get moves => Map.unmodifiable(_moves);

  /// [host] answered from [origin] through permanent redirects: its later
  /// requests go there. A later move replaces it.
  void recordMove(String host, Uri origin) {
    if (_moves[host] == origin) return;
    _moves[host] = origin;
    _changed(saveNow: true);
  }

  /// [host]'s new domain stopped answering, or it moved back: its requests go
  /// to its own address again, which says where it is now.
  void forgetMove(String host) {
    if (_moves.remove(host) == null) return;
    _changed(saveNow: true);
  }

  DateTime get now => _clock();

  SiteClearance? operator [](String site) => _sites[site];

  /// The values that say yes or no, and so can't be a secret.
  static const _plainMarks = {
    '0',
    '1',
    'true',
    'false',
    'yes',
    'no',
    'on',
    'off',
  };

  /// Those of [cookies], each a name and its value, that a site gave for https
  /// alone, where they are on their way to a host of the site [to].
  ///
  /// All of that site's own count. Of the other sites' all but a plain mark
  /// (`age_verified=1`): that is no site's alone, and [to] may ask for one that
  /// reads the same.
  Set<(String, String)> httpsOnlyAmong(
    Set<(String, String)> cookies, {
    required String? to,
  }) => {
    if (cookies.isNotEmpty)
      for (final MapEntry(key: site, value: entry) in _sites.entries)
        for (final c in entry.cookies)
          if (c.secure &&
              (site == to || !_plainMarks.contains(c.value.toLowerCase())) &&
              cookies.contains((c.name, c.value)))
            (c.name, c.value),
  };

  Iterable<SiteClearance> get all => _sites.values;

  /// Reads the saved entries. A missing or unreadable file means none.
  ///
  /// A record of TMDB's address with its key is dropped once the file is read,
  /// and the file is written again without it, once (plan 3A, Rulings 3A-58
  /// and 3A-59): one whose check address holds an `api_key` parameter, its `=`
  /// plain or percent-encoded (`api_key=`, `api_key%3D`), and names one of
  /// [TmdbConfig.apiHosts], anywhere in it, each in any case. A TMDB address
  /// carried in another site's query counts: its host stays as it is when
  /// encoded.
  ///
  /// Released v2.9.0 sent TMDB's requests through the clearance with no
  /// opt-out, and filed a check met on one with its whole address, TMDB's key
  /// in its query; v3 reads the same file, keeps no TMDB key at rest (D1),
  /// and files no TMDB address. Nothing reads the store before its load ends,
  /// so no reader meets such a record. A rewrite that fails leaves them
  /// dropped in memory, and the next load drops them again.
  ///
  /// The drop is TMDB's alone. v2 filed the whole address of every check, with
  /// any key in it. So a file that v3 has not written yet ([_version]) has each
  /// check address cut to the root of its host, and is written again, once; the
  /// record and its clearance stay, and no site is solved again for it. The quiet
  /// sites and the moves stay too: a move holds an origin, never a path or a
  /// query. A damaged file is written again as well, with what could be read of
  /// it, and what a save that was cut off left beside the file is deleted: either
  /// may still hold a whole address.
  Future<void> load() async {
    final file = _file;
    if (file == null) return;
    await _deleteCutOff(_besideOf(file));
    final List<int> bytes;
    try {
      if (!await file.exists()) return;
      bytes = await file.readAsBytes();
    } on FileSystemException {
      // It may be whole, so it stays as it is.
      return;
    }
    // Until the file says otherwise, as one that is damaged may not.
    var isBeforeV3 = true;
    try {
      final json = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
      if (json['version'] case final int version) {
        isBeforeV3 = version < _version;
      }
      // Not 'moves': development builds saved some from redirects that were no
      // moves (GitHub's raw host to github.com), which broke its downloads.
      final quiet = json['quietSites'];
      if (quiet is List<dynamic>) _quiet.addAll(quiet.whereType<String>());
      final moves = json['checkedMoves'];
      if (moves is Map<String, dynamic>) {
        for (final e in moves.entries) {
          final origin = Uri.tryParse('${e.value}');
          if (origin != null && origin.hasScheme) _moves[e.key] = origin;
        }
      }
      // Last: a damaged record ends the read.
      for (final entry in json['sites'] as List<dynamic>) {
        final site = SiteClearance.fromJson(entry as Map<String, dynamic>);
        _sites[site.site] = site;
      }
    } catch (_) {
      // A damaged file costs one solve per site.
    }
    // After the read, whatever it read before any damage: a record kept in
    // memory would reach the store's readers.
    final keyed = [
      for (final entry in _sites.values)
        if (_isTmdbAddressWithKey(entry.checkUrl)) entry.site,
    ];
    for (final site in keyed) {
      _sites.remove(site);
    }
    if (isBeforeV3) _cutToRoots();
    // Once, through the store's own write, which never throws.
    if (keyed.isNotEmpty || isBeforeV3) await _write();
  }

  /// Where a save writes before that takes the place of [file].
  static File _besideOf(File file) => File('${file.path}.tmp');

  /// Deletes [left], what a save that was cut off wrote. When it can't be, the
  /// next save writes over it.
  static Future<void> _deleteCutOff(File left) async {
    try {
      if (await left.exists()) await left.delete();
    } on FileSystemException {
      // The load goes on.
    }
  }

  /// The file's version, which v2 wrote as 1 and never read. From 2 on, a check
  /// address in it is one that v3 filed ([filedFor]). A file that doesn't say its
  /// version is taken as v2's.
  static const _version = 2;

  /// Cuts every check address to the root of its host.
  void _cutToRoots() {
    for (final entry in _sites.values.toList()) {
      final url = entry.checkUrl;
      if (url == null) continue;
      final uri = Uri.tryParse(url);
      final root = uri == null || uri.host.isEmpty
          ? 'https://${entry.site}/'
          : '${siteRootOf(uri)}';
      _sites[entry.site] = entry.copyWith(checkUrl: root);
    }
  }

  /// Whether [checkUrl] is a TMDB address with its key, as v2.9.0 filed one:
  /// it holds an `api_key` parameter, `api_key=`, or `api_key%3D` in an
  /// address carried in another's query, and names one of
  /// [TmdbConfig.apiHosts], anywhere, each in any case.
  static bool _isTmdbAddressWithKey(String? checkUrl) {
    if (checkUrl == null || !_apiKeyParameter.hasMatch(checkUrl)) return false;
    final address = checkUrl.toLowerCase();
    return TmdbConfig.apiHosts.any(address.contains);
  }

  static final _apiKeyParameter = RegExp(
    'api_key(?:=|%3D)',
    caseSensitive: false,
  );

  /// Whether [site]'s clearance should still hold.
  ///
  /// A browser-only site refuses requests from outside the browser however
  /// good its clearance is, so what they taught of its lifetime doesn't count:
  /// they made it shorter again and again, down to a new solve every three
  /// minutes.
  bool isFresh(String site) {
    final entry = _sites[site];
    final solvedAt = entry?.solvedAt;
    if (entry == null || solvedAt == null) return false;
    // A browser-only site may hold no cookie: the browser saw no check.
    if (!entry.hasClearance && !entry.browserOnly) return false;
    final learned = entry.browserOnly ? null : entry.lifetime;
    final lifetime = learned ?? defaultLifetime;
    return now.isBefore(solvedAt.add(lifetime - _margin));
  }

  /// Whether [site] was solved within [justSolved].
  bool isJustSolved(String site) {
    final solvedAt = _sites[site]?.solvedAt;
    return solvedAt != null && now.difference(solvedAt) < justSolved;
  }

  /// A solve cleared [site]: its cookies and the agent they hold under.
  /// Clearances earned under another agent (the browser was updated) are
  /// dropped: they no longer hold.
  void recordSolve(
    String site, {
    required List<StoredCookie> cookies,
    required String agent,
    required String url,
  }) {
    final time = now;
    for (final other in _sites.values.toList()) {
      if (other.site != site && other.agent != null && other.agent != agent) {
        _sites[other.site] = SiteClearance(
          site: other.site,
          lifetime: other.lifetime,
          browserOnly: other.browserOnly,
          lastCheckAt: other.lastCheckAt,
          checkUrl: other.checkUrl,
        );
      }
    }
    final previous = _sites[site];
    _sites[site] = SiteClearance(
      site: site,
      cookies: cookies,
      agent: agent,
      solvedAt: time,
      lifetime: previous?.lifetime,
      browserOnly: previous?.browserOnly ?? false,
      lastCheckAt: previous?.lastCheckAt ?? time,
      checkUrl: filedFor(url),
    );
    _changed(saveNow: true);
  }

  /// A request to [site] met a check. If the site had a clearance, it has
  /// lapsed: its lifetime is learned from when, and its cookies dropped.
  void recordCheck(String site, String url) {
    final time = now;
    final previous = _sites[site];
    Duration? lifetime = previous?.lifetime;
    final solvedAt = previous?.solvedAt;
    if (previous != null && previous.hasClearance && solvedAt != null) {
      lifetime = learnLifetime(
        known: previous.lifetime,
        lapsedAfter: time.difference(solvedAt),
        acceptedFor: previous.lastAcceptedAt?.difference(solvedAt),
      );
    }
    _sites[site] = SiteClearance(
      site: site,
      lifetime: lifetime,
      browserOnly: previous?.browserOnly ?? false,
      lastCheckAt: time,
      checkUrl: _kept(previous?.checkUrl, filedFor(url)),
      needsPerson: previous?.needsPerson ?? false,
    );
    _changed();
  }

  /// [site]'s own page got nothing through: its clearance counts as lapsed, and
  /// is dropped. Its lifetime stays as known: only answers from outside the
  /// browser can make that longer again, and a browser-only site gives none.
  void recordLapse(String site) {
    final entry = _sites[site];
    if (entry == null || entry.solvedAt == null) return;
    _sites[site] = SiteClearance(
      site: site,
      lifetime: entry.lifetime,
      browserOnly: entry.browserOnly,
      lastCheckAt: entry.lastCheckAt,
      checkUrl: entry.checkUrl,
      needsPerson: entry.needsPerson,
    );
    _changed();
  }

  /// A request with [site]'s clearance got through. Saved with the next
  /// change, not on its own: it happens on every request.
  void recordAccepted(String site) {
    final entry = _sites[site];
    if (entry == null || !entry.hasClearance) return;
    _sites[site] = entry.copyWith(lastAcceptedAt: now);
  }

  void markBrowserOnly(String site) {
    final entry = _sites[site];
    if (entry == null || entry.browserOnly) return;
    _sites[site] = entry.copyWith(browserOnly: true);
    _changed(saveNow: true);
  }

  /// Whether a person has to clear [site]'s check.
  void markNeedsPerson(String site, String url, {bool needed = true}) {
    final filed = filedFor(url);
    final entry = _sites[site] ?? SiteClearance(site: site, checkUrl: filed);
    final kept = _kept(entry.checkUrl, filed);
    if (entry.needsPerson == needed && (!needed || kept == entry.checkUrl)) {
      return;
    }
    _sites[site] = entry.copyWith(
      needsPerson: needed,
      checkUrl: kept,
      lastCheckAt: entry.lastCheckAt ?? now,
    );
    _changed();
  }

  /// Takes [address], that of a Stremio add-on that goes, out of the check
  /// address of every entry, and ends once that is saved: it can hold the
  /// person's key (plan 6G, R8).
  ///
  /// A check address goes when it is on the host of [address], whichever site it
  /// is kept with, or when it holds a part of [address] that may be the key: a
  /// redirect takes that along to another host. All the rest of an entry stays,
  /// the cookies too: everything on the site shares them. Without an address,
  /// the site's root is what Verify opens.
  ///
  /// A request or a check that is under way still holds the address and files it
  /// when it ends. So until the app ends, only the root of its host is filed for
  /// it, where an automatic try for an add-on opens its check anyway.
  ///
  /// Where the file can't be written, it is deleted, which costs one solve per
  /// site. It throws when that fails too: the file may still hold the address.
  Future<void> forgetAddress(String address) async {
    final gone = _ForgottenAddress.of(address);
    if (gone == null) return;
    _forgotten[address] = gone;
    var isChanged = false;
    for (final entry in _sites.values.toList()) {
      final url = entry.checkUrl;
      if (url == null || !gone.isIn(url)) continue;
      // Not copyWith, which can't take a value away.
      _sites[entry.site] = SiteClearance(
        site: entry.site,
        cookies: entry.cookies,
        agent: entry.agent,
        solvedAt: entry.solvedAt,
        lifetime: entry.lifetime,
        lastAcceptedAt: entry.lastAcceptedAt,
        browserOnly: entry.browserOnly,
        lastCheckAt: entry.lastCheckAt,
        needsPerson: entry.needsPerson,
      );
      isChanged = true;
    }
    if (isChanged && !_changes.isClosed) _changes.add(null);
    // Also when no entry had it: an earlier save may have failed, or the file
    // not have been read whole.
    if (!await flush()) await _deleteFile();
  }

  /// Which address Verify opens, of the one an entry has and the one a check
  /// was met at now: the first, but a page's in place of a bare root. A request
  /// that is no page load files the root (`checkAddressOf` in sky_net), and that
  /// may show no check where the page does.
  static String _kept(String? known, String met) =>
      known == null || (_isRoot(known) && !_isRoot(met)) ? met : known;

  static bool _isRoot(String url) {
    final uri = Uri.tryParse(url);
    return uri != null && (uri.path.isEmpty || uri.path == '/');
  }

  /// What an entry keeps of the check address [url]: never its query or its
  /// fragment (`withoutQuery` in sky_net), and only the root of its host when it
  /// says one that [forgetAddress] was asked to forget.
  String filedFor(String url) {
    final known = openedFor(url);
    final uri = Uri.tryParse(known);
    // One without a host is no web address: it ends where a query would begin.
    if (uri == null || uri.host.isEmpty) return known.split(_query).first;
    return '${withoutQuery(uri)}';
  }

  static final _query = RegExp('[?#]');

  /// Where the check of [url] may be opened: there, or at the root of its host
  /// when it says one that [forgetAddress] was asked to forget.
  String openedFor(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null || !_forgotten.values.any((gone) => gone.isIn(url))) {
      return url;
    }
    return '${siteRootOf(uri)}';
  }

  /// Forgets everything (Settings › clear data).
  void clear() {
    _sites.clear();
    _moves.clear();
    _changed(saveNow: true);
  }

  /// Writes pending changes now. False when they couldn't be written.
  Future<bool> flush() {
    _saveTimer?.cancel();
    _saveTimer = null;
    return _write();
  }

  void _changed({bool saveNow = false}) {
    if (!_changes.isClosed) _changes.add(null);
    if (_file == null) return;
    _saveTimer?.cancel();
    _saveTimer = Timer(
      saveNow ? Duration.zero : const Duration(seconds: 2),
      () => unawaited(_write()),
    );
  }

  /// The save under way, and whether what it writes is out of date by now.
  Future<bool>? _saving;
  bool _isStale = false;

  /// Saves the store as it is now. One save runs at a time, and one that was
  /// asked for meanwhile follows it: two at once could end in either order, and
  /// put back what [forgetAddress] took out. Both end with the last one, and say
  /// whether that was written.
  Future<bool> _write() {
    _isStale = true;
    return _saving ??= _saveAll();
  }

  Future<bool> _saveAll() async {
    var isSaved = true;
    try {
      while (_isStale) {
        _isStale = false;
        isSaved = await _writeFile();
      }
    } finally {
      _saving = null;
    }
    return isSaved;
  }

  Future<bool> _writeFile() async {
    final file = _file;
    if (file == null) return true;
    try {
      await file.parent.create(recursive: true);
      final temp = _besideOf(file);
      await temp.writeAsString(
        jsonEncode({
          'version': _version,
          'sites': [for (final e in _sites.values) e.toJson()],
          'checkedMoves': {
            for (final e in _moves.entries) e.key: e.value.toString(),
          },
          'quietSites': [..._quiet],
        }),
        flush: true,
      );
      await temp.rename(file.path);
      return true;
    } catch (_) {
      // Unwritable: clearances last as long as the process.
      return false;
    }
  }

  /// Deletes the file, and what a save that was cut off left beside it.
  Future<void> _deleteFile() async {
    final file = _file;
    if (file == null) return;
    for (final one in [file, _besideOf(file)]) {
      if (await one.exists()) await one.delete();
    }
  }
}

/// What tells that a check address is, or came from, one that was forgotten.
final class _ForgottenAddress {
  const _ForgottenAddress._(this._host, this._parts, this._keys);

  /// Null for an [address] without a host, which no check is met at.
  static _ForgottenAddress? of(String address) {
    final uri = Uri.tryParse(address.trim());
    if (uri == null || uri.host.isEmpty) return null;
    var path = _plain(uri.path);
    if (path.endsWith(_manifest)) {
      path = path.substring(0, path.length - _manifest.length);
    }
    final query = _plain(uri.query);
    return _ForgottenAddress._(
      uri.host,
      {
        for (final part in [path, query])
          if (part.length > 1 && !_word.hasMatch(part)) part,
      },
      {
        for (final piece in _piecesOf('$path $query'))
          if (_looksLikeKey(piece)) piece,
      },
    );
  }

  /// The end of every add-on's address.
  static const _manifest = '/manifest.json';

  /// A path or a query that is one word, `/search` say. On another host it tells
  /// nothing: many a page of other sites has it in its address, and without that
  /// its check could be out of reach, for the site's root may show none.
  static final _word = RegExp(r'^/?[\p{L}_-]{1,20}$', unicode: true);

  /// What stands between two pieces of an address: whatever a key is not made of.
  static final _joins = RegExp(r'[^\p{L}\p{N}_.~+-]+', unicode: true);

  static Iterable<String> _piecesOf(String text) => text.split(_joins);

  /// Whether [piece] counts by itself, wherever it stands: six signs or more with
  /// a digit, or longer than a word. So a short key of letters alone is found on
  /// another host only with the whole path or query around it.
  static bool _looksLikeKey(String piece) =>
      piece.length > 20 || piece.length >= 6 && piece.contains(_digit);
  static final _digit = RegExp(r'\p{N}', unicode: true);

  final String _host;

  /// Its path and its query, without escapes.
  final Set<String> _parts;

  /// The pieces of the two that look like a key.
  final Set<String> _keys;

  /// Whether [url] is on its host, or holds its path, its query or a key of it.
  bool isIn(String url) {
    if (Uri.tryParse(url)?.host == _host) return true;
    if (_parts.isEmpty && _keys.isEmpty) return false;
    final plain = _plain(url);
    return _parts.any(plain.contains) || _piecesOf(plain).any(_keys.contains);
  }

  /// [text] without its escapes, those of an address inside another's query
  /// too. What doesn't decode stays as it is.
  static String _plain(String text) {
    var plain = text;
    for (var i = 0; i < 3 && plain.contains('%'); i++) {
      try {
        plain = Uri.decodeComponent(plain);
      } on Object {
        break;
      }
    }
    return plain;
  }
}

/// A site's clearance lifetime, from a lapse seen [lapsedAfter] its solve.
///
/// The lapse is seen at the first request after it, so one observation can
/// overstate the lifetime; the shortest seen wins. A request accepted
/// [acceptedFor] after the solve proves the lifetime is at least that long.
/// Rounded down to five minutes, since sites set it in round numbers (15, 30,
/// 45, 60 minutes).
@visibleForTesting
Duration learnLifetime({
  required Duration? known,
  required Duration lapsedAfter,
  Duration? acceptedFor,
}) {
  const step = 5;
  final rounded = Duration(
    minutes: math.max(step, lapsedAfter.inMinutes ~/ step * step),
  );
  var lifetime = known == null || rounded < known ? rounded : known;
  if (acceptedFor != null && acceptedFor > lifetime) {
    lifetime = Duration(minutes: acceptedFor.inMinutes);
  }
  return lifetime;
}
