/// SkyStream's shortcodes (plan 2H-6, Ruling 2H-17): v2's
/// `RepositoryService.resolveShortcode` and `resolveShortLink`, ported over
/// the scheduler's `http` lane, and v2's searches of a shortener's page as
/// linear scans ([catalogShortLinkTarget]).
///
/// A shortcode is a repository's code at a shortener: `cutt.ly/sky-<code>`
/// leads, by a redirect or a page that sends the browser on, to where the
/// repository is. Nothing here logs.
library;

import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:meta/meta.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;
import 'package:sky_net/sky_net.dart' show kDefaultBrowserUserAgent;

import '../js/bridge/page_check.dart' show headerOf;
import '../js/ports.dart';
import '../model/extension_failure.dart';
import '../scheduler/call.dart';
import '../scheduler/call_scope.dart';
import '../scheduler/extension_scheduler.dart';
import '../scheduler/lanes.dart';
import 'catalog_error.dart';
import 'catalog_fault.dart';
import 'catalog_fetcher.dart' show catalogFetchTimeoutAt;
import '../runtime/extension_worker.dart';

/// The most of a shortener's page a lookup reads: 64 KiB, where v2 read it
/// all. A shortener's page names its target near its start.
const int _pageMaxBytes = 64 * 1024;

/// The name of the isolate the last page of 16 KiB or more was decoded and
/// searched on, for tests: `short link page`, or the caller's own for a
/// smaller one.
@visibleForTesting
String? debugShortLinkPageReadOn;

/// Looks SkyStream's repository codes up at their shorteners, each lookup one
/// call on the scheduler's `http` lane over the app's [ExtensionHttp].
///
/// A lookup's source, which names its call, its bot check and its failure, is
/// an id of the short link, whose label is the shortener's host.
final class CatalogShortcodes {
  /// Lookups over [http], each a call on [scheduler]'s `http` lane.
  CatalogShortcodes({required this._http, required this._scheduler});

  final ExtensionHttp _http;
  final ExtensionScheduler _scheduler;

  /// v2's `_findShortcode`: each of [shortLinks] looked up in turn
  /// ([follow]), at [priority] under [scope]; the first that leads somewhere
  /// answers, with the short link it was found at. Each lookup runs through
  /// [each] when it is given: a catalog's pass asks before each fetch whether
  /// it may go on (Ruling 2H-76). No lookup holds a lock (plan 6C-3; Ruling
  /// 2H-38 M1 held the catalog's for each).
  ///
  /// When none does, a lookup that failed (a shortener turning lookups away,
  /// or one that could not be reached) is thrown, the last such; with none,
  /// the code does not exist: [CatalogNotARepository]. A cancel ends the
  /// search at once, untyped.
  Future<({String url, String shortLink})> find(
    List<String> shortLinks, {
    required CallPriority priority,
    required CallScope scope,
    Future<String?> Function(Future<String?> Function() lookup)? each,
  }) async {
    CatalogError? failed;
    for (final shortLink in shortLinks) {
      try {
        Future<String?> lookup() =>
            follow(shortLink, priority: priority, scope: scope);
        final target = await (each == null ? lookup() : each(lookup));
        if (target != null) return (url: target, shortLink: shortLink);
      } on CatalogError catch (error) {
        failed = error;
      }
    }
    if (failed != null) throw failed;
    throw CatalogNotARepository(
      system: ExtensionSystem.skystream,
      subject: _sourceOf(shortLinks.isEmpty ? '' : shortLinks.first).label,
      cause: 'that shortcode does not exist',
      code: CatalogFaultCode.unknownCode,
    );
  }

  /// v2's `resolveShortLink`: where [shortLink] leads, one hop, or null when
  /// it leads nowhere. One GET, as v2's browser, its redirects not followed,
  /// at [priority] under [scope], its page read to 64 KiB:
  /// - **a 3xx** leads to its `location`, read against [shortLink];
  /// - **a 404 or a 410** is no such code: null;
  /// - **a 429** is a shortener turning lookups away ("too many lookups"),
  ///   and any other status of 400 or more one that could not be reached:
  ///   both [CatalogUnreachable], never "no such code";
  /// - **any other** is a page, searched by [catalogShortLinkTarget], off
  ///   the UI isolate at 16 KiB and over.
  ///
  /// A failure of the port, or the call's timeout, is [CatalogUnreachable];
  /// a cancel of [scope] is never a catalog error: it throws
  /// [ExtensionCancelled].
  Future<String?> follow(
    String shortLink, {
    required CallPriority priority,
    required CallScope scope,
  }) async {
    final source = _sourceOf(shortLink);
    if (scope.isCancelled) throw ExtensionCancelled(source);
    final url = Uri.tryParse(shortLink);
    if (url == null) return null;
    final _Outcome outcome;
    try {
      outcome = await _scheduler.run(
        ExtensionCall<_Outcome>(
          extension: source,
          lane: ExtensionLane.http,
          priority: priority,
          timeout: catalogFetchTimeoutAt(priority),
          scope: scope,
          run: (context) => _attempt(shortLink, url, source, priority, context),
        ),
      );
    } on ExtensionCancelled {
      rethrow;
    } on ExtensionFailure catch (failure) {
      // The call's own timeout: no answer came in time.
      throw CatalogUnreachable.after(
        failure,
        system: source.system,
        subject: source.label,
        host: url.host,
      );
    }
    return switch (outcome) {
      _Led(:final target) => target,
      _Refused(:final error) => throw error,
    };
  }

  /// The call's run. A [CatalogError] is answered, not thrown, so the
  /// scheduler keeps it as it is; a cancel is thrown.
  Future<_Outcome> _attempt(
    String shortLink,
    Uri url,
    ExtensionId source,
    CallPriority priority,
    CallContext context,
  ) async {
    try {
      return _Led(await _lookUp(shortLink, url, source, priority, context));
    } on CatalogError catch (error) {
      return _Refused(error);
    } on ExtensionCancelled {
      rethrow;
    } on Object catch (error) {
      return _Refused(
        CatalogUnexpected(
          system: source.system,
          subject: source.label,
          cause: error,
        ),
      );
    }
  }

  Future<String?> _lookUp(
    String shortLink,
    Uri url,
    ExtensionId source,
    CallPriority priority,
    CallContext context,
  ) async {
    final scope = context.scope;
    final personWaiting = priority != CallPriority.background;
    final request = ExtensionHttpRequest(
      method: 'GET',
      url: url,
      headers: const {'User-Agent': kDefaultBrowserUserAgent},
      maxBytes: _pageMaxBytes,
      cutAtCap: true,
      followRedirects: false,
      personWaiting: personWaiting,
      checkSource: source.label,
      timeout: catalogFetchTimeoutAt(priority),
      // As a fetch of the list itself: a check that the person works on is no
      // slowness of the shortener's.
      onCheckWait: personWaiting
          ? ({required waiting}) => context.holdTimeout(held: waiting)
          : null,
    );
    final ExtensionHttpResponse response;
    try {
      response = await _http.send(request, scope: scope);
    } on ExtensionHttpException catch (error) {
      if (scope.isCancelled) throw ExtensionCancelled(source);
      throw CatalogUnreachable.after(
        ExtensionNetworkFailed(
          source,
          error.message,
          reason: error.reason,
          failedHost: error.host,
        ),
        system: source.system,
        subject: source.label,
        host: url.host,
      );
    }
    if (scope.isCancelled) throw ExtensionCancelled(source);
    final status = response.statusCode;
    if (status >= 300 && status < 400) {
      final location = headerOf(response.headers, 'location');
      return location == null ? null : _followable(shortLink, location);
    }
    if (status == 404 || status == 410) return null;
    if (status >= 400) {
      // Turned away, which cutt.ly does after a burst of lookups, is not the
      // same as "no such code".
      throw CatalogUnreachable(
        system: source.system,
        subject: source.label,
        cause: status == 429
            ? 'too many lookups, try again in a minute'
            : 'it answered $status',
        code: _codeOfRefusal(status),
        number: status,
        host: url.host,
      );
    }
    final body = response.body.materialize().asUint8List();
    final found = body.length >= kExtensionHttpHeadBytes
        ? await _searchAway(shortLink, body)
        : _search(shortLink, body);
    debugShortLinkPageReadOn = found.isolate;
    return found.target;
  }

  /// Why a service that answered a lookup with [status], 400 or more, gave no
  /// answer to it: it is busy, whichever status it turns lookups away with,
  /// but for three that don't mean that: too slow a request, 408, a block by
  /// law, 451, and a network that wants a person to sign in to it, 511.
  static CatalogFaultCode _codeOfRefusal(int status) => switch (status) {
    408 || 451 || 511 => catalogCodeOfStatus(status),
    _ => CatalogFaultCode.codeServiceBusy,
  };

  static ExtensionId _sourceOf(String shortLink) =>
      ExtensionId(ExtensionSystem.skystream, shortLink);
}

/// What a lookup's call ended with: where it led, or why it failed.
sealed class _Outcome {
  const _Outcome();
}

final class _Led extends _Outcome {
  const _Led(this.target);

  final String? target;
}

final class _Refused extends _Outcome {
  const _Refused(this.error);

  final CatalogError error;
}

/// What a page's search found, and the isolate it ran on.
typedef _Found = ({String? target, String? isolate});

/// [_search] on a worker, `short link page`. The closure captures only the
/// two values.
Future<_Found> _searchAway(String shortLink, Uint8List body) =>
    runExtensionWorker(
      () => _search(shortLink, body),
      debugName: 'short link page',
    );

/// [body] decoded as UTF-8, malformed bytes allowed as v2's client decoded a
/// plain answer, and searched.
_Found _search(String shortLink, Uint8List body) => (
  target: catalogShortLinkTarget(
    shortLink,
    utf8.decode(body, allowMalformed: true),
  ),
  isolate: Isolate.current.debugName,
);

/// Where a shortener's 200 [body], the answer at [shortLink], sends the
/// browser: what v2's `resolveShortLink` answers for that page. Pure.
///
/// v2's three searches run in order, each as one linear scan, and the first
/// whose target `_followable` takes answers:
/// 1. **the meta refresh**: v2's
///    `<meta[^>]+http-equiv=["]?refresh["]?[^>]+content=["][^"]*url=([^">\s]+)`,
///    in any case. Its regex is greedy, so the first `<meta` tag that matches
///    wins, and within it the last `http-equiv` refresh that still lets the
///    rest match, then the last such `content="`, then the last `url=` in
///    that value. A `content` value may hold `>`, and may run past the tag,
///    to its closing quote.
/// 2. **a `location` assignment in double quotes**,
///    `(?:window\.)?location(?:\.href)?\s*=\s*"([^"]+)"`, in any case: the
///    first that matches.
/// 3. **the same in single quotes.**
///
/// Each target is unescaped as v2 unescaped it (`&amp;`, `&#39;`,
/// `&quot;`, then trimmed), read against [shortLink], and taken over https;
/// one that is no web address, the short link's own page again, or a
/// shortener's dead end leads nowhere, and the next search is tried. An
/// empty page leads nowhere. Case is read as v2's regexes read it: ASCII
/// letters alone, and `\s` is JavaScript's.
String? catalogShortLinkTarget(String shortLink, String body) {
  if (body.isEmpty) return null;
  final meta = _metaRefreshUrl(body);
  if (meta != null) {
    final target = _followable(shortLink, _unescapeHtml(meta));
    if (target != null) return target;
  }
  for (final quote in const [0x22, 0x27]) {
    final assigned = _locationValue(body, quote);
    if (assigned == null) continue;
    final target = _followable(shortLink, _unescapeHtml(assigned));
    if (target != null) return target;
  }
  return null;
}

/// What v2's meta regex captures in [body], its first match's group, or
/// null when it matches nowhere. Linear: each table is filled in one pass,
/// and each `<meta` is judged from them in constant time.
///
/// For a `<meta` at `s`, its tag runs from `s + 5` to the first `>` after
/// it, `g`, since `[^>]+` crosses no `>`. The regex matches there when a
/// refresh (`http-equiv=` then `refresh`, its quote optional) starts at
/// `s + 6` or later, before `g`, and a `content="` whose value holds a `url=`
/// with something to capture starts after that refresh's end, before `g`.
/// The greedy choices then capture from the last such `content="` before `g`
/// (whichever refresh is chosen, the last that lets it match), and the last
/// `url=` in its value: the value runs from its quote to the next `"`, `>`s
/// and all, and the capture to the first `"`, `>` or space.
String? _metaRefreshUrl(String body) {
  final n = body.length;
  // The first `>`, and the first `"`, at or after each index: n for none.
  final nextGt = Int32List(n + 1)..[n] = n;
  final nextQuote = Int32List(n + 1)..[n] = n;
  for (var i = n - 1; i >= 0; i--) {
    final unit = body.codeUnitAt(i);
    nextGt[i] = unit == 0x3E ? i : nextGt[i + 1];
    nextQuote[i] = unit == 0x22 ? i : nextQuote[i + 1];
  }
  // The last `url=` before each index with something after it to capture:
  // -1 for none.
  final lastUrl = Int32List(n + 1)..[0] = -1;
  for (var k = 0; k < n; k++) {
    final captures =
        _at(body, k, 'url=') &&
        k + 4 < n &&
        !_endsCapture(body.codeUnitAt(k + 4));
    lastUrl[k + 1] = captures ? k : lastUrl[k];
  }
  // The last `content="` before each index whose value holds a `url=` that
  // captures: -1 for none.
  final lastContent = Int32List(n + 1)..[0] = -1;
  for (var c = 0; c < n; c++) {
    lastContent[c + 1] = _capturingContent(body, c, nextQuote, lastUrl) >= 0
        ? c
        : lastContent[c];
  }
  // The first refresh at or after each index: -1 for none.
  final nextRefresh = Int32List(n + 1)..[n] = -1;
  for (var p = n - 1; p >= 0; p--) {
    nextRefresh[p] = _refreshEnd(body, p) >= 0 ? p : nextRefresh[p + 1];
  }
  for (var s = 0; s + 6 <= n; s++) {
    if (!_at(body, s, '<meta')) continue;
    final g = nextGt[s + 5];
    final p = nextRefresh[s + 6];
    if (p < 0 || p >= g) continue;
    final c = lastContent[g];
    if (c < _refreshEnd(body, p) + 1) continue;
    final from = _capturingContent(body, c, nextQuote, lastUrl) + 4;
    var to = from;
    while (to < n && !_endsCapture(body.codeUnitAt(to))) {
      to++;
    }
    return body.substring(from, to);
  }
  return null;
}

/// When a `content="` stands at [c] in [body] and its value holds a `url=`
/// that captures, that `url=`'s start, the last in the value; else -1.
int _capturingContent(
  String body,
  int c,
  Int32List nextQuote,
  Int32List lastUrl,
) {
  if (!_at(body, c, 'content="')) return -1;
  final value = c + 9;
  final end = nextQuote[value];
  // A `url=` of the value ends before its closing quote, and so does the
  // first character it captures: it starts at end - 5 at the latest.
  final k = lastUrl[end - 3];
  return k >= value ? k : -1;
}

/// The end of a refresh at [p] in [body], `http-equiv=` then `refresh`,
/// with or without a `"` between: where `refresh` ends, or -1 for none.
int _refreshEnd(String body, int p) {
  if (!_at(body, p, 'http-equiv=')) return -1;
  final r = p + 11;
  if (r < body.length && body.codeUnitAt(r) == 0x22) {
    return _at(body, r + 1, 'refresh') ? r + 8 : -1;
  }
  return _at(body, r, 'refresh') ? r + 7 : -1;
}

/// The value of the first `location` assignment in [quote] that v2's regex
/// matches in [body], or null. Linear: the spaces each assignment skips are
/// its own, and a value's search for its closing quote ends at the next
/// assignment's opening one, or, finding none, leaves no assignment after
/// it to search.
String? _locationValue(String body, int quote) {
  final n = body.length;
  for (var at = 0; at + 8 <= n; at++) {
    if (!_at(body, at, 'location')) continue;
    var i = at + 8;
    if (_at(body, i, '.href')) i += 5;
    while (i < n && _isSpace(body.codeUnitAt(i))) {
      i++;
    }
    if (i >= n || body.codeUnitAt(i) != 0x3D) continue;
    i++;
    while (i < n && _isSpace(body.codeUnitAt(i))) {
      i++;
    }
    if (i >= n || body.codeUnitAt(i) != quote) continue;
    final start = i + 1;
    final end = body.indexOf(String.fromCharCode(quote), start);
    if (end <= start) continue;
    return body.substring(start, end);
  }
  return null;
}

/// Whether [literal], lower-case ASCII, stands at [at] in [text], its letters
/// in either case and nothing else folded, as v2's regexes read them.
bool _at(String text, int at, String literal) {
  if (at < 0 || at + literal.length > text.length) return false;
  for (var j = 0; j < literal.length; j++) {
    final unit = text.codeUnitAt(at + j);
    final want = literal.codeUnitAt(j);
    final letter = want >= 0x61 && want <= 0x7A;
    if (unit != want && !(letter && unit == want - 0x20)) return false;
  }
  return true;
}

/// Whether [unit] ends v2's capture `[^">\s]+`.
bool _endsCapture(int unit) => unit == 0x22 || unit == 0x3E || _isSpace(unit);

/// JavaScript's `\s`, as v2's regexes read it: its white space and its line
/// terminators.
bool _isSpace(int unit) =>
    (unit >= 0x09 && unit <= 0x0D) ||
    unit == 0x20 ||
    unit == 0xA0 ||
    unit == 0x1680 ||
    (unit >= 0x2000 && unit <= 0x200A) ||
    unit == 0x2028 ||
    unit == 0x2029 ||
    unit == 0x202F ||
    unit == 0x205F ||
    unit == 0x3000 ||
    unit == 0xFEFF;

/// v2's `_followable`: where [target], found in [shortLink]'s answer, leads,
/// read against [shortLink] and taken over https. Null for a dead end, for
/// anything that is not a web address, and for the short link's own page
/// again (an empty target, or one that changes only the query or the
/// fragment), so the next spelling of a code is tried.
String? _followable(String shortLink, String target) {
  final trimmed = target.trim();
  if (trimmed.isEmpty) return null;
  final Uri link;
  final Uri resolved;
  try {
    link = Uri.parse(shortLink);
    resolved = link.resolve(trimmed);
  } on FormatException {
    return null;
  }
  if (resolved.scheme != 'https' && resolved.scheme != 'http') return null;
  // `http:foo` has a scheme and nothing else.
  if (resolved.host.isEmpty) return null;
  if (resolved.host == link.host && resolved.path == link.path) return null;
  final address = resolved.replace(scheme: 'https').toString();
  return _isDeadEnd(address) ? null : address;
}

/// v2's `isDeadEnd`: a shortener's own page for a code it does not have. A
/// trailing slash, one, is dropped first, as v2's `/$` dropped it.
bool _isDeadEnd(String location) {
  final cut = location.endsWith('/')
      ? location.substring(0, location.length - 1)
      : location;
  final trimmed = cut.trim();
  return trimmed.startsWith('https://cutt.ly/404') ||
      trimmed == 'https://cutt.ly' ||
      trimmed.startsWith('https://py.md/404') ||
      trimmed == 'https://py.md' ||
      trimmed.isEmpty;
}

/// v2's `unescapeHtml`: three entities, in its order, then trimmed.
String _unescapeHtml(String value) => value
    .replaceAll('&amp;', '&')
    .replaceAll('&#39;', "'")
    .replaceAll('&quot;', '"')
    .trim();
