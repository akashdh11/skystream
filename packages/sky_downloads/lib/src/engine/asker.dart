import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:meta/meta.dart';
import 'package:sky_net/sky_net.dart'
    show
        DohResolver,
        SkyHttpConfig,
        isWebAddress,
        kDefaultBrowserUserAgent,
        skyHttpClient;

import '../files/recipe.dart';
import '../files/site_rules.dart';
import '../limits.dart';
import 'answer.dart';
import 'ending.dart';
import 'film_body.dart';
import 'own_device.dart';
import 'site_cookies.dart';

/// A link, with what its site has to be told.
@immutable
final class SiteLink {
  const SiteLink(
    this.address, {
    required this.site,
    this.headers = const {},
    this.homeCookies = const {},
    this.rules,
    this._home,
  });

  /// The link of a film. It has one address, which the [rules] say nothing of.
  SiteLink.of(Recipe recipe) : this._of(recipe, null);

  /// The link of a stream's lists.
  SiteLink.ofLists(Recipe recipe) : this._of(recipe, recipe.rules);

  SiteLink._of(Recipe recipe, SiteRules? rules)
    : this(
        recipe.address,
        site: recipe.site,
        headers: recipe.headers,
        homeCookies: recipe.homeCookies,
        rules: rules,
      );

  /// The real address, and never one of our own proxy's.
  final String address;

  /// The link's site: a host, whose subdomains are the same site.
  final String site;

  /// The link's own headers.
  final Map<String, String> headers;

  /// The names of those cookies in the [headers] that come from the app's own
  /// browser, a person's sign-in among them. They go to the [site] alone.
  final Set<String> homeCookies;

  /// What counts for all addresses that the link's list names, when an extension
  /// has said something about that.
  final SiteRules? rules;

  /// The link that has led to this [address], when it is another one's: its
  /// server and its site are what is at home here.
  final String? _home;

  /// Another [address] that this link's list names. The headers go along, but
  /// home stays home, whichever host the list names: `Authorization` goes to the
  /// link's own server alone, and the [homeCookies] to its own site.
  SiteLink at(Uri address) => SiteLink(
    '$address',
    site: site,
    headers: headers,
    homeCookies: homeCookies,
    rules: rules,
    home: _home ?? this.address,
  );

  @override
  String toString() => 'SiteLink';
}

/// What a site has answered, and the film when it sends one.
final class Answered {
  Answered._(
    this.verdict, {
    required this.body,
    required this.ledTo,
    required this.isHeldBack,
    required this._headers,
    required this._addresses,
  });

  /// What it means. It is never an [AskAgain].
  final Verdict verdict;

  /// The film's bytes from where the [verdict] says, when it is a
  /// [FilmFollows]; else null, and the line is closed. Whoever gets one closes
  /// it.
  final FilmBody? body;

  /// The address that has answered, when redirects led there, with the headers
  /// that may go to it: for whoever fetches the film without the [Asker]. Null
  /// when it was the link's own address, or when nobody has answered.
  final SiteLink? ledTo;

  /// Whether the link has an `Authorization` that the answer's host wasn't sent,
  /// since it isn't the link's own server. A refusal can be for that.
  final bool isHeldBack;

  final Map<String, String> _headers;
  final List<Uri> _addresses;

  /// The ending of the film's file name, by the film's [first] bytes. An answer
  /// that begins in the middle doesn't bring them, so they are read from the
  /// part.
  String endingOf(List<int> first) => _endingOf(
    first,
    type: _headers['content-type'],
    disposition: _headers['content-disposition'],
    addresses: _addresses,
  );

  @override
  String toString() => 'Answered($verdict)';
}

const _endingOf = endingOf;

/// What a small thing at a site has come to: a list, or a key.
sealed class SiteWhole {
  const SiteWhole();
}

/// All of it is here.
final class WholeCame extends SiteWhole {
  const WholeCame(this.bytes, {required this.from});

  final Uint8List bytes;

  /// The address that has answered, after all redirects.
  final Uri from;

  @override
  String toString() => 'WholeCame(${bytes.length})';
}

/// It is longer than it may be.
final class WholeTooLong extends SiteWhole {
  const WholeTooLong();

  @override
  String toString() => 'WholeTooLong';
}

/// It isn't here. The [verdict] is that on a film that nothing is there of.
/// When it is a [FilmFollows], there is something else than what was looked for.
final class WholeNot extends SiteWhole {
  const WholeNot(this.verdict, {this.isHeldBack = false});

  final Verdict verdict;

  /// See [Answered.isHeldBack].
  final bool isHeldBack;

  @override
  String toString() => 'WholeNot($verdict)';
}

/// Asks a site for a film as the player does, and says what its answer means
/// ([verdictOn]).
///
/// It holds nothing of a download and writes nothing, so the engine's isolate
/// and the app's own check use the same one. It never waits for a better time,
/// and never throws: what goes wrong is a verdict too.
final class Asker {
  /// Asks through a client of one's own, which has to leave an answer as it
  /// comes (`autoUncompress`).
  Asker(this._client, {this.limits = const EngineLimits()});

  /// Asks through a client that looks names up with [names], as everywhere in
  /// the app. The caller closes [names].
  factory Asker.through(
    DohResolver names, {
    EngineLimits limits = const EngineLimits(),
  }) => Asker(
    skyHttpClient(
        SkyHttpConfig(
          gzip: false,
          idleTimeout: const Duration(seconds: 15),
          // The lookup, the address it finds and then the name share the time.
          socketConnectTimeout: limits.connectWithin * (2 / 3),
        ),
        doh: names,
      )
      // The engine itself counts its connections.
      ..maxConnectionsPerHost = null
      ..connectionTimeout = limits.connectWithin,
    limits: limits,
  );

  final HttpClient _client;
  final EngineLimits limits;

  /// Asks for the film at [link] from the place [from] on, up to [until] when
  /// that is given, for a download that stands as [standing] says. Without a
  /// [from] it asks for the whole, as players do for a stream's parts.
  ///
  /// Where one answer settles nothing it asks again, twice at most: from the
  /// first byte, and without a range.
  ///
  /// When [stopped] ends before there is an answer, the line is closed, and the
  /// verdict is a [TryAgain], whatever it says. After that only the body's own
  /// `close` ends it. Each request wants a [stopped] of its own, since nothing
  /// lets go of a future before it ends.
  ///
  /// The [cookies] are those of all requests for one film. Without them each
  /// request knows only what its own redirects set.
  Future<Answered> ask(
    SiteLink link,
    Standing standing, {
    int? from = 0,
    int? until,
    SiteCookies? cookies,
    Future<void>? stopped,
  }) async {
    var askedFrom = from;
    var askedUntil = until;
    while (true) {
      final reply = await _follow(
        link,
        range: askedFrom == null
            ? null
            : 'bytes=$askedFrom-${askedUntil == null ? '' : askedUntil - 1}',
        cookies: cookies,
        stopped: stopped,
      );
      final verdict = verdictOn(
        reply.heard,
        standing,
        askedFrom: askedFrom,
        clipShare: limits.clipShare,
      );
      final body = reply.body;
      final follows = verdict is FilmFollows;
      if (follows) {
        if (verdict.until case final until?) {
          body!.promise(until - verdict.from);
        }
      } else {
        await body?.close();
      }
      if (verdict is AskAgain) {
        askedFrom = verdict.from;
        askedUntil = null;
        continue;
      }
      return Answered._(
        verdict,
        body: follows ? body : null,
        ledTo: reply.ledTo,
        isHeldBack: reply.isHeldBack,
        headers: switch (reply.heard) {
          SiteAnswer(:final headers) => headers,
          NoAnswer() => const {},
        },
        addresses: reply.addresses,
      );
    }
  }

  /// Fetches all of a small thing: a list, or a key. It may have [most] bytes.
  ///
  /// With [isIt] only what begins as that says is read. For all else, and for
  /// what isn't given at all, the verdict is that on a film. What some sites
  /// pack although nobody has asked for that is unpacked, unless [isAsItComes]:
  /// a key can begin with any bytes.
  ///
  /// Where a site doesn't say how long it is, a line that breaks looks like its
  /// end. So it is only all of it when it [hasEnd], or when it has come twice in
  /// the same length.
  ///
  /// It never throws, and [stopped] ends it as it does [ask].
  Future<SiteWhole> whole(
    SiteLink link, {
    required int most,
    bool Function(Uint8List first)? isIt,
    bool Function(Uint8List all)? hasEnd,
    bool isAsItComes = false,
    bool inCompany = false,
    SiteCookies? cookies,
    Future<void>? stopped,
  }) async {
    int? before;
    for (var times = 1; ; times++) {
      final (it, :isSure) = await _wholeOnce(
        link,
        most: most,
        isIt: isIt,
        isAsItComes: isAsItComes,
        inCompany: inCompany,
        cookies: cookies,
        stopped: stopped,
      );
      if (it is! WholeCame || isSure) return it;
      final WholeCame(:bytes) = it;
      if (bytes.length == before || (hasEnd?.call(bytes) ?? false)) return it;
      if (times == _wholeTimesMost) {
        return const WholeNot(TryAgain(TryAgainReason.cut));
      }
      before = bytes.length;
    }
  }

  /// How often a small thing is asked for that ends elsewhere each time.
  static const int _wholeTimesMost = 4;

  /// One request of [whole], and whether what came is sure to be all.
  Future<(SiteWhole, {bool isSure})> _wholeOnce(
    SiteLink link, {
    required int most,
    required bool Function(Uint8List first)? isIt,
    required bool isAsItComes,
    required bool inCompany,
    required SiteCookies? cookies,
    required Future<void>? stopped,
  }) async {
    final reply = await _follow(
      link,
      range: null,
      cookies: cookies,
      stopped: stopped,
    );
    final heard = reply.heard;
    final body = reply.body;
    (SiteWhole, {bool isSure}) not([Verdict? verdict]) => (
      WholeNot(
        verdict ??
            verdictOn(
              heard,
              Standing.nothing(inCompany: inCompany),
              askedFrom: null,
            ),
        isHeldBack: reply.isHeldBack,
      ),
      isSure: true,
    );
    const tooLong = (WholeTooLong(), isSure: true);
    if (heard is! SiteAnswer || body == null) return not();
    try {
      final isGiven = heard.status == 200 || heard.status == 206;
      if (!isGiven || heard.first.isEmpty) return not();
      final comesPacked = !isAsItComes && isPacked(heard.first);
      final isWanted =
          comesPacked || (isIt?.call(Uint8List.fromList(heard.first)) ?? true);
      if (!isWanted) return not();
      stopped?.whenComplete(body.close).ignore();
      final all = BytesBuilder(copy: false);
      while (true) {
        final piece = await body.next();
        if (piece == null) break;
        all.add(piece);
        if (all.length > most) return tooLong;
      }
      var bytes = all.takeBytes();
      if (comesPacked) {
        final open = unpacked(bytes, most: most);
        if (open == null) return tooLong;
        if (!(isIt?.call(open) ?? true)) {
          return not(const TryAgain(TryAgainReason.notUnderstood));
        }
        bytes = open;
      }
      return (
        WholeCame(bytes, from: reply.addresses.first),
        // What is packed says itself where it ends.
        isSure: comesPacked || body.isEndSure,
      );
    } on CutLine {
      return not(const TryAgain(TryAgainReason.cut));
    } on FormatException {
      // Packed, and damaged.
      return not(const TryAgain(TryAgainReason.notUnderstood));
    } finally {
      await body.close();
    }
  }

  /// Ends every request.
  void close() => _client.close(force: true);

  /// One request and its redirects, up to the first bytes of the last answer.
  Future<_Reply> _follow(
    SiteLink link, {
    required String? range,
    required SiteCookies? cookies,
    required Future<void>? stopped,
  }) async {
    var start = _webAddress(() => Uri.parse(link.address.trim()));
    final home = switch (link._home) {
      null => start,
      final home => _webAddress(() => Uri.parse(home.trim())),
    };
    bool isBarred(Uri to) => !mayLeadTo(to.host, from: home?.host ?? '');
    if (start == null || home == null || isBarred(start)) {
      return const _Reply(NoAnswer(NoAnswerReason.nowhere));
    }
    start = _signedInAs(start, home);
    final way = [start];
    final headers = _HopHeaders(
      link,
      home,
      start,
      cookies: cookies ?? SiteCookies(),
    );
    HttpClientResponse response;
    while (true) {
      final hop = way.last;
      try {
        response = await _send(
          hop,
          headers.at(hop, range: range),
          stopped: stopped,
        );
      } on NoAnswer catch (none) {
        return _Reply(none);
      }
      headers.took(response, hop);
      final next = way.length <= limits.hopsMost
          ? _redirectOf(response, hop)
          : null;
      if (next == null || isBarred(next)) break;
      headers.follow(from: hop, to: next);
      _hangUp(response);
      way.add(next);
    }

    final said = _headersOf(response);
    final status = response.statusCode;
    final body = FilmBody(
      response,
      limits: limits,
      hasLength: response.contentLength >= 0,
      // In chunks, whose last one says so.
      saysItsEnd: said.containsKey('transfer-encoding'),
    );
    List<int> first;
    try {
      first = await _within(
        body.lookAt(
          bytesToLookAt(
            status,
            said,
            usual: limits.firstLookBytes,
            ofAPage: limits.pageLookBytes,
          ),
        ),
        stopped: stopped,
      );
    } on Exception {
      first = body.seen;
      await body.close();
      // A refusal stays one without its page.
      if (status == 200 || status == 206) {
        return const _Reply(NoAnswer(NoAnswerReason.cut));
      }
    }
    return _Reply(
      SiteAnswer(
        status: status,
        headers: said,
        first: first,
        isAllHttps: way.every((hop) => hop.isScheme('https')),
      ),
      body: body,
      addresses: [way.last, if (way.length > 1) way.first],
      isHeldBack: headers.isHeldBack,
      ledTo: way.length > 1
          ? SiteLink(
              '${way.last}',
              site: link.site,
              headers: {
                for (final (name, value) in headers.at(way.last, range: null))
                  name: value,
              },
              homeCookies: link.homeCookies,
            )
          : null,
    );
  }

  /// Sends one request, and waits for the head of its answer. Throws a
  /// [NoAnswer] when there is none: what dart:io throws names the address.
  Future<HttpClientResponse> _send(
    Uri hop,
    List<(String, String)> headers, {
    required Future<void>? stopped,
  }) async {
    // A site may close an idle connection just as a request goes out over it.
    // So one that fails before its answer goes out once more, as the player's.
    for (var again = true; ; again = false) {
      final HttpClientRequest request;
      try {
        request = await _within(
          Future.sync(() => _client.openUrl('GET', hop)),
          limit: limits.connectWithin,
          stopped: stopped,
          late: (request) => request.abort(),
        );
      } on Object catch (error) {
        throw NoAnswer(
          NoAnswerReason.unreachable,
          errorNumber: _numberOf(error),
        );
      }
      try {
        request.followRedirects = false;
        _write(headers, request.headers);
        final response = await _within(
          request.close(),
          limit: limits.answerWithin,
          stopped: stopped,
          late: _hangUp,
        );
        if (response.statusCode >= HttpStatus.ok) return response;
        // An interim answer: the real one would still be to come.
        _hangUp(response);
        throw const NoAnswer(NoAnswerReason.cut);
      } on NoAnswer {
        rethrow;
      } on Object catch (error) {
        request.abort();
        if (again && error is IOException) continue;
        throw NoAnswer(NoAnswerReason.cut, errorNumber: _numberOf(error));
      }
    }
  }
}

/// What a request came to, its redirects included.
final class _Reply {
  const _Reply(
    this.heard, {
    this.body,
    this.addresses = const [],
    this.ledTo,
    this.isHeldBack = false,
  });

  final Heard heard;
  final FilmBody? body;

  /// See [Answered.ledTo].
  final SiteLink? ledTo;

  /// See [Answered.isHeldBack].
  final bool isHeldBack;

  /// Where the answer came from, and then where the link led to.
  final List<Uri> addresses;
}

/// It took too long, or whoever wanted it has left.
final class _GivenUp implements Exception {
  const _GivenUp();
}

/// Waits for [coming], for [limit] at most and until [stopped] ends. Then it
/// throws, and what still comes goes to [late].
Future<T> _within<T>(
  Future<T> coming, {
  Duration? limit,
  Future<void>? stopped,
  void Function(T it)? late,
}) {
  final result = Completer<T>();
  Timer? timer;
  void fail(Object error) {
    if (result.isCompleted) return;
    timer?.cancel();
    result.completeError(error);
  }

  if (limit != null) timer = Timer(limit, () => fail(const _GivenUp()));
  coming.then((it) {
    if (result.isCompleted) return late?.call(it);
    timer?.cancel();
    result.complete(it);
  }, onError: fail);
  stopped?.whenComplete(() => fail(const _GivenUp())).ignore();
  return result.future;
}

int? _numberOf(Object error) => switch (error) {
  SocketException(:final osError) => osError?.errorCode,
  TlsException(:final osError) => osError?.errorCode,
  _ => null,
};

/// Ends [response], which nobody reads. What came along with its head leaves
/// the line to the next request; any other line ends with it.
void _hangUp(HttpClientResponse response) {
  if (response.statusCode < HttpStatus.ok) {
    response.detachSocket().then((it) => it.destroy()).ignore();
  } else {
    response.listen(null, onError: (Object _) {}).cancel().ignore();
  }
}

Map<String, String> _headersOf(HttpClientResponse response) {
  final headers = <String, String>{};
  response.headers.forEach(
    (name, values) => headers[name.toLowerCase()] = values.join(', '),
  );
  return headers;
}

/// The address that [read] gives, or null when it can't be read, or is none on
/// the web.
Uri? _webAddress(Uri Function() read) {
  try {
    final address = read();
    // Dart reads a port only when it is asked for one.
    final isPort = address.port > 0 && address.port <= 0xffff;
    return isWebAddress(address) && isPort ? address : null;
  } on FormatException {
    return null;
  }
}

/// The player's list of redirects: a browser's, and 300.
const Set<int> _redirects = {300, 301, 302, 303, 307, 308};

/// Where [response] sends whoever asked [from], or null when it is no redirect
/// or leads nowhere on the web.
Uri? _redirectOf(HttpClientResponse response, Uri from) {
  if (!_redirects.contains(response.statusCode)) return null;
  final location = response.headers[HttpHeaders.locationHeader]?.last;
  if (location == null) return null;
  // dart:io reads every byte as a letter of Latin-1. Escaped, they are the
  // bytes that the site has sent.
  final escaped = location.trim().replaceAllMapped(
    RegExp('[\x80-\xff]'),
    (byte) => '%${byte[0]!.codeUnitAt(0).toRadixString(16).toUpperCase()}',
  );
  final to = _webAddress(() => from.resolve(escaped));
  return to == null ? null : _signedInAs(to, from);
}

/// [to], as [from] is signed in. Who does that by the address goes on doing so
/// at the same server: sites write a whole address without it.
Uri _signedInAs(Uri to, Uri from) =>
    to.userInfo.isEmpty && from.userInfo.isNotEmpty && _isSameServer(from, to)
    ? to.replace(userInfo: from.userInfo)
    : to;

/// Whether [a] and [b] are of one scheme, host and port.
bool _isSameServer(Uri a, Uri b) =>
    a.scheme == b.scheme && a.host == b.host && a.port == b.port;

/// The headers of a link for each address that it leads to, as the player sends
/// them.
///
/// They belong to the link, whichever host serves it, and so do its cookies.
/// Two things stay behind. `Authorization` ends where the way leaves the link's
/// own server, and no later request has it. And the cookies of the app's own
/// browser ([SiteLink.homeCookies]) go to no other site, nor to http when the
/// link was https: a person's sign-in can be among them. Where the way leads
/// back home they go along again, since they belong there.
///
/// Where an extension has said how it is with a list's addresses
/// ([SiteLink.rules]), that counts for the link's cookies and its `Referer`.
///
/// What the engine asks for is its own to say, so the link's `Range`, `Host`,
/// `Accept-Encoding` and conditions count for nothing.
final class _HopHeaders {
  /// For a way that begins at [_start]. [_home] is the link's own address, which
  /// is another one where a list has named this.
  _HopHeaders(this._link, this._home, this._start, {required this._cookies})
    : _isAtServer = _isSameServer(_home, _start);

  final SiteLink _link;
  final Uri _home;
  final Uri _start;
  final SiteCookies _cookies;
  bool _isAtServer;

  /// See [Answered.isHeldBack].
  bool get isHeldBack =>
      !_isAtServer &&
      (_home.userInfo.isNotEmpty ||
          _link.headers.entries.any(
            (it) =>
                it.key.toLowerCase() == HttpHeaders.authorizationHeader &&
                it.value.trim().isNotEmpty,
          ));

  static const Set<String> _saidByEachRequest = {
    ...{'accept-encoding', 'connection', 'content-length', 'expect', 'host'},
    ...{'if-match', 'if-modified-since', 'if-none-match', 'if-range'},
    ...{'if-unmodified-since', 'range', 'transfer-encoding'},
  };

  /// Keeps the cookies that the [answer] of [hop] sets.
  void took(HttpClientResponse answer, Uri hop) =>
      _cookies.take(answer, at: hop, site: _link.site);

  /// Goes on [from] a redirect's address [to] another.
  void follow({required Uri from, required Uri to}) =>
      _isAtServer = _isAtServer && _isSameServer(from, to);

  List<(String, String)> at(Uri hop, {required String? range}) {
    final headers = <(String, String)>[];
    final names = <String>{};
    final cookies = <String>[];
    for (final MapEntry(key: name, :value) in _link.headers.entries) {
      final key = name.toLowerCase();
      if (value.trim().isEmpty || _saidByEachRequest.contains(key)) continue;
      if (key == HttpHeaders.cookieHeader) {
        cookies.add(value);
      } else if (key != HttpHeaders.authorizationHeader || _isAtServer) {
        final isOwn =
            key == HttpHeaders.refererHeader &&
            (_link.rules?.hasOwnReferer ?? false);
        headers.add((
          name,
          isOwn ? '${_start.scheme}://${_start.host}/' : value,
        ));
        names.add(key);
      }
    }
    final cookie = _cookiesAt(hop, cookies);
    return [
      ...headers,
      if (cookie.isNotEmpty) ('Cookie', cookie),
      if (!names.contains(HttpHeaders.authorizationHeader) &&
          hop.userInfo.isNotEmpty)
        ('Authorization', _basicOf(hop.userInfo)),
      if (!names.contains(HttpHeaders.userAgentHeader))
        ('User-Agent', kDefaultBrowserUserAgent),
      if (!names.contains(HttpHeaders.acceptHeader)) ('Accept', '*/*'),
      ('Accept-Encoding', 'identity'),
      if (range != null) ('Range', range),
    ];
  }

  String _cookiesAt(Uri hop, List<String> own) {
    final set = _cookies.at(hop);
    final isHome = _isHome(hop);
    final rules = _link.rules;
    final toAll = isHome || rules == null || rules.isMirror(hop.host);
    bool goes(String name) =>
        !set.containsKey(name) &&
        (isHome || !_link.homeCookies.contains(name)) &&
        (toAll || rules.cookies.contains(name));
    return [
      for (final value in own)
        for (final pair in value.split(';'))
          if (pair.trim().isNotEmpty && goes(pair.split('=').first.trim()))
            pair.trim(),
      for (final MapEntry(key: name, :value) in set.entries) '$name=$value',
    ].join('; ');
  }

  /// Whether [hop] is the link's own site, and as safe as the link.
  bool _isHome(Uri hop) {
    if (_home.isScheme('https') && !hop.isScheme('https')) return false;
    final site = _link.site.toLowerCase();
    return hop.host == _home.host ||
        hop.host == site ||
        site.isNotEmpty && hop.host.endsWith('.$site');
  }
}

/// How the user part of an address signs in, as in browsers: with its escapes
/// read, and with a colon also where there is no password.
String _basicOf(String userInfo) {
  var user = userInfo;
  try {
    user = Uri.decodeComponent(userInfo);
  } on Object {
    // No text: as it is written.
  }
  if (!user.contains(':')) user += ':';
  return 'Basic ${base64.encode(utf8.encode(user))}';
}

/// Makes [to], a new request's headers, say what [headers] do, and besides them
/// only the `Host`. What dart:io has put there by itself goes first.
void _write(List<(String, String)> headers, HttpHeaders to) {
  to
    ..removeAll(HttpHeaders.userAgentHeader)
    ..removeAll(HttpHeaders.acceptEncodingHeader)
    ..removeAll(HttpHeaders.authorizationHeader);
  final host = to.value(HttpHeaders.hostHeader);
  if (host != null) to.set('Host', host, preserveHeaderCase: true);
  for (final (name, value) in headers) {
    try {
      to
        ..noFolding(name)
        ..add(name, value, preserveHeaderCase: true);
    } on Exception {
      // dart:io can't write it, because of a letter outside ASCII for example.
      // It is left out, that one alone. The error's text holds the value.
    }
  }
}

/// Whether what begins with [first] is packed.
bool isPacked(List<int> first) =>
    first.length > 2 && first[0] == 0x1f && first[1] == 0x8b;

/// What is packed in [bytes], or null when that is more than [most]. A few bytes
/// can stand for gigabytes, so it is counted while it comes out. Throws a
/// [FormatException] for what is damaged or cut off.
Uint8List? unpacked(Uint8List bytes, {required int most}) {
  // Its frame alone has 18 bytes.
  if (bytes.length < 18) throw const FormatException();
  final all = BytesBuilder(copy: false);
  try {
    gzip.decoder.startChunkedConversion(_Counted(all, most))
      ..add(bytes)
      ..close();
  } on _GivenUp {
    return null;
  }
  // dart:io says nothing when the end is missing. It would hold the length of
  // what is packed, or of the last piece of that.
  final end = ByteData.sublistView(bytes, bytes.length - 4);
  if (end.getUint32(0, Endian.little) > all.length) {
    throw const FormatException();
  }
  return all.takeBytes();
}

/// Takes no more than a certain number of bytes.
final class _Counted extends ByteConversionSink {
  _Counted(this._all, this._most);

  final BytesBuilder _all;
  final int _most;

  @override
  void add(List<int> chunk) {
    if (_all.length + chunk.length > _most) throw const _GivenUp();
    _all.add(chunk);
  }

  @override
  void close() {}
}
