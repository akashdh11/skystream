import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'loopback_certificate.dart';
import 'seed_film.dart';

/// Whether a step is the one for a request.
typedef When = bool Function(ServedRequest request);

/// Which requests a [ServerStep] is for.
abstract final class Asked {
  /// The first [times] requests for this address.
  static When first([int times = 1]) =>
      (request) => request.number < times;

  /// Every request for this address after the first [times].
  static When after(int times) =>
      (request) => request.number >= times;

  /// One that comes while another of this address is still answered: a second
  /// connection.
  static bool inCompany(ServedRequest request) => request.alongside > 0;

  /// One that comes while another address is still answered: a second film.
  static bool withAnotherFilm(ServedRequest request) => request.others > 0;

  /// One for a stretch, and not for the whole.
  static bool forAStretch(ServedRequest request) => request.from != null;

  /// One without the header [name], or whose header doesn't contain [value].
  static When without(String name, [String value = '']) =>
      (request) => !(request.headers[name.toLowerCase()] ?? '').contains(value);
}

/// A request as the [FilmServer] has seen it.
final class ServedRequest {
  ServedRequest._({
    required this.path,
    required this.method,
    required this.headers,
    required this.number,
    required this.alongside,
    required this.others,
  }) {
    final asked = _range.firstMatch(headers['range'] ?? '');
    from = int.tryParse(asked?[1] ?? '');
    to = switch (int.tryParse(asked?[2] ?? '')) {
      null => null,
      final last => last + 1,
    };
  }

  static final RegExp _range = RegExp(r'^bytes=(\d+)-(\d*)$');

  final String path;
  final String method;

  /// The headers, their names in small letters.
  final Map<String, String> headers;

  /// Which one this is for its [path]: the first is 0.
  final int number;

  /// How many others of the same [path] were still answered when it came.
  final int alongside;

  /// How many of other paths were still answered when it came.
  final int others;

  /// When it came.
  final DateTime at = DateTime.now();

  /// The first byte that `Range` asks for, or null without one.
  late final int? from;

  /// The place behind the last byte that `Range` asks for, or null when it goes
  /// to the end.
  late final int? to;

  /// How many bytes of a body were sent.
  int get sent => _sent;
  int _sent = 0;

  /// The status of the answer, or null while there is none.
  int? get status => _status;
  int? _status;

  /// Whether the answer is over, whole or cut.
  bool get isOver => _over.isCompleted;

  /// Ends when the answer is over.
  Future<void> get over => _over.future;
  final Completer<void> _over = Completer<void>();
}

/// What the server does with a request.
abstract base class ServerStep {
  const ServerStep({this.when});

  /// Which requests it is for: all, when nothing is said.
  final When? when;

  /// Answers. When this returns, the connection is closed.
  Future<void> answer(Answer to);
}

/// The way back to whoever asked. Everything is written by hand: Dart's own
/// response keeps to the rules that a test wants to break.
final class Answer {
  Answer._(this.request, this._socket, this.closing) {
    closing.then((_) => _left = true);
  }

  final ServedRequest request;
  final Socket _socket;
  bool _left = false;

  /// Ends when the server is closed, or when whoever asked has left.
  final Future<void> closing;

  /// Sends the head.
  void head(int status, Map<String, String> headers) {
    request._status = status;
    _socket.write(
      [
        'HTTP/1.1 $status ${status < 400 ? 'Fine' : 'Not fine'}',
        for (final MapEntry(:key, :value) in headers.entries) '$key: $value',
        'connection: close',
        '\r\n',
      ].join('\r\n'),
    );
  }

  /// Sends a piece of the body, and waits until the system has taken it. A
  /// request with HEAD gets none.
  Future<void> body(List<int> bytes) async {
    if (bytes.isNotEmpty) await _put(bytes, counts: bytes.length);
  }

  /// Sends a piece of a body in chunks. An empty one says that this was all.
  Future<void> chunk(List<int> bytes) => _put([
    ...ascii.encode('${bytes.length.toRadixString(16)}\r\n'),
    ...bytes,
    ...ascii.encode('\r\n'),
  ], counts: bytes.length);

  Future<void> _put(List<int> bytes, {required int counts}) async {
    if (request.method == 'HEAD') return;
    if (!_left) {
      _socket.add(bytes);
      // Who doesn't read holds this up. Then only the end of it all helps.
      await Future.any([_socket.flush(), closing]);
    }
    if (_left) throw const SocketException.closed();
    request._sent += counts;
  }
}

/// Serves a film, as well or as badly as a site does.
final class SendFilm extends ServerStep {
  const SendFilm(
    this.film, {
    super.when,
    this.ranges = true,
    this.mark,
    this.type = 'video/mp4',
    this.saysSize = true,
    this.saysPlace = true,
    this.inChunks = false,
    this.shift = 0,
    this.cutAt,
    this.cutAfter,
    this.stretch = 64 * 1024,
    this.valve,
    this.headers = const {},
  });

  final SeedFilm film;

  /// Whether it gives a stretch when asked for one. If not, it sends the whole
  /// film each time, with a 200.
  final bool ranges;

  /// The film's mark, its `ETag`. Two servers of one site often give one film
  /// two.
  final String? mark;

  /// The kind of film that it claims.
  final String type;

  /// Whether it says how long the film is. Without that an answer just ends.
  final bool saysSize;

  /// Whether a 206 says which stretch it holds.
  final bool saysPlace;

  /// Whether a body comes in chunks, as from a site that makes it while it
  /// sends. Then no answer has a length, but its last chunk says that it is the
  /// last.
  final bool inChunks;

  /// By how many bytes a 206 begins elsewhere than it was asked to.
  final int shift;

  /// The place in the film at which the line is cut, once an answer gets there.
  final int? cutAt;

  /// After how many bytes of an answer the line is cut.
  final int? cutAfter;

  /// How many bytes it sends in one go.
  final int stretch;

  /// Lets each stretch through. With a [stretch] of 1 that is a server that
  /// sends a byte a minute.
  final Future<void> Function()? valve;

  /// More headers, or others.
  final Map<String, String> headers;

  @override
  Future<void> answer(Answer to) async {
    final request = to.request;
    final size = film.size;
    final common = {
      'content-type': type,
      if (ranges) 'accept-ranges': 'bytes',
      'etag': ?mark,
      ...headers,
    };
    // Whoever has a part of another film gets this one whole.
    final isOfThis = switch (request.headers['if-range']) {
      final wanted? => wanted == mark,
      null => true,
    };
    final asked = ranges && isOfThis ? request.from : null;
    if (asked == null) {
      to.head(200, {
        ...common,
        if (inChunks)
          'transfer-encoding': 'chunked'
        else if (saysSize)
          'content-length': '$size',
      });
      return _send(to, 0, size);
    }
    if (asked >= size) {
      return to.head(416, {
        ...common,
        'content-range': 'bytes */${saysSize ? size : '*'}',
        'content-length': '0',
      });
    }
    final from = math.max(0, asked + shift);
    final end = math.min(request.to ?? size, size);
    to.head(206, {
      ...common,
      if (saysPlace)
        'content-range': 'bytes $from-${end - 1}/${saysSize ? size : '*'}',
      if (inChunks)
        'transfer-encoding': 'chunked'
      else
        'content-length': '${end - from}',
    });
    await _send(to, from, end);
  }

  Future<void> _send(Answer to, int from, int end) async {
    final stop = [
      end,
      if (cutAfter case final bytes?) from + bytes,
      if (cutAt case final place? when from < place) place,
    ].reduce(math.min);
    for (var at = from; at < stop; at += stretch) {
      await valve?.call();
      final bytes = film.bytes(at, math.min(at + stretch, stop));
      await (inChunks ? to.chunk(bytes) : to.body(bytes));
    }
    if (inChunks && stop == end) await to.chunk(const []);
  }
}

/// Sends a text: a page, a playlist, a refusal.
final class SendText extends ServerStep {
  const SendText(
    this.text, {
    super.when,
    this.status = 200,
    this.type = 'text/html; charset=utf-8',
    this.headers = const {},
  });

  /// A web page, as a site sends one in place of a film that is gone, or a
  /// hotel that wants a sign-in first.
  const SendText.page({When? when, int status = 200})
    : this(
        '<!doctype html><html><head><title>Not here</title></head>'
        '<body>This is no film.</body></html>',
        when: when,
        status: status,
      );

  /// A playlist in place of a film.
  const SendText.playlist({When? when})
    : this(
        '#EXTM3U\n#EXT-X-VERSION:3\n#EXTINF:4,\na.ts\n#EXT-X-ENDLIST\n',
        when: when,
        type: 'application/vnd.apple.mpegurl',
      );

  /// A bot check of Cloudflare's, for everyone who doesn't bring its [cookie].
  SendText.botCheck({String cookie = 'cf_clearance=passed'})
    : this(
        '<!doctype html><title>Just a moment...</title>'
        '<script src="/cdn-cgi/challenge-platform/h/b/orchestrate"></script>',
        when: Asked.without('cookie', cookie),
        status: 403,
        headers: const {'server': 'cloudflare', 'cf-mitigated': 'challenge'},
      );

  final String text;
  final int status;
  final String type;

  /// More headers, or others.
  final Map<String, String> headers;

  @override
  Future<void> answer(Answer to) async {
    final bytes = utf8.encode(text);
    to.head(status, {
      'content-type': type,
      'content-length': '${bytes.length}',
      ...headers,
    });
    await to.body(bytes);
  }
}

/// Refuses with a status and no words: 403, 429, 503. The site can say how long
/// to wait, in seconds or as a date.
final class SendStatus extends ServerStep {
  const SendStatus(this.status, {super.when, this.retryAfter});

  final int status;
  final String? retryAfter;

  @override
  Future<void> answer(Answer to) async =>
      to.head(status, {'content-length': '0', 'retry-after': ?retryAfter});
}

/// Sends whoever asks to another address, of whatever kind.
final class SendElsewhere extends ServerStep {
  const SendElsewhere(
    this.address, {
    super.when,
    this.status = 302,
    this.headers = const {},
  });

  final String address;
  final int status;

  /// More headers, or others.
  final Map<String, String> headers;

  @override
  Future<void> answer(Answer to) async =>
      to.head(status, {'location': address, 'content-length': '0', ...headers});
}

/// Takes the request and never says a word.
final class SaysNothing extends ServerStep {
  const SaysNothing({super.when});

  @override
  Future<void> answer(Answer to) => to.closing;
}

/// Cuts the line without an answer.
final class HangsUp extends ServerStep {
  const HangsUp({super.when});

  @override
  Future<void> answer(Answer to) async {}
}

/// A web server that does what a test puts together, and keeps what it was
/// asked. Nobody outside this device reaches it.
///
/// What it does at an address is a list of steps. For each request the first
/// one counts that is for it; with none it is a 404. One film that is served
/// twice and refused from then on:
///
/// ```dart
/// final server = await FilmServer.start();
/// server.at('/film', [
///   SendFilm(film, cutAfter: 1000, when: Asked.first(2)),
///   const SendText.page(status: 403),
/// ]);
/// ```
final class FilmServer {
  FilmServer._(this._server, {required this.isSecure}) {
    // A connection that breaks before its request is none of ours.
    _server.listen(_serve, onError: (Object _) {});
  }

  /// Starts one, over https when it [isSecure]. Its certificate is made up, so
  /// whoever asks has to [trust] it.
  static Future<FilmServer> start({bool isSecure = false}) async {
    final here = InternetAddress.loopbackIPv4;
    return FilmServer._(
      isSecure
          ? await HttpServer.bindSecure(here, 0, loopbackServerContext())
          : await HttpServer.bind(here, 0),
      isSecure: isSecure,
    );
  }

  /// What a client takes that trusts this server's certificate, and no other.
  static SecurityContext trust() => loopbackClientContext();

  final HttpServer _server;
  final bool isSecure;
  final Map<String, List<ServerStep>> _steps = {};
  final Completer<void> _closing = Completer<void>();
  final Set<Socket> _sockets = {};

  /// What was asked, in the order in which it came.
  final List<ServedRequest> requests = [];

  /// What was asked for [path].
  List<ServedRequest> requestsAt(String path) => [
    for (final request in requests)
      if (request.path == path) request,
  ];

  /// Does these [steps] at [path] from now on. What is being answered goes on
  /// as it began.
  void at(String path, List<ServerStep> steps) => _steps[path] = steps;

  /// The address of [path]. With [onAnotherHost] it is the same server under
  /// another name, so for whoever asks it is another site.
  Uri address(String path, {bool onAnotherHost = false}) => Uri(
    scheme: isSecure ? 'https' : 'http',
    host: onAnotherHost ? 'localhost' : _server.address.address,
    port: _server.port,
    path: path,
  );

  /// Ends it, and with it every answer that isn't over.
  Future<void> close() async {
    if (!_closing.isCompleted) _closing.complete();
    for (final socket in [..._sockets]) {
      socket.destroy();
    }
    await _server.close(force: true);
  }

  Future<void> _serve(HttpRequest asked) async {
    final path = asked.uri.path;
    final open = requests.where((request) => !request.isOver);
    final request = ServedRequest._(
      path: path,
      method: asked.method,
      headers: _headersOf(asked),
      number: requests.where((request) => request.path == path).length,
      alongside: open.where((request) => request.path == path).length,
      others: open.where((request) => request.path != path).length,
    );
    requests.add(request);
    final step = (_steps[path] ?? const <ServerStep>[])
        .where((step) => step.when?.call(request) ?? true)
        .firstOrNull;
    Socket? socket;
    try {
      socket = await asked.response.detachSocket(writeHeaders: false);
      _sockets.add(socket);
      // Whoever asked may have left. That is no error of the server's.
      socket.done.ignore();
      final gone = Completer<void>();
      socket.listen((_) {}, onError: (Object _) {}, onDone: gone.complete);
      final answer = Answer._(
        request,
        socket,
        Future.any([_closing.future, gone.future]),
      );
      // Whoever leaves ends it, also while a test holds the answer back.
      await Future.any([
        (step ?? const SendStatus(404))
            .answer(answer)
            .then((_) => socket!.flush())
            .then((_) => socket!.close()),
        answer.closing,
      ]);
    } on SocketException {
      // The same.
    } on HttpException {
      // The same, before the first word.
    } finally {
      socket?.destroy();
      _sockets.remove(socket);
      request._over.complete();
    }
  }

  static Map<String, String> _headersOf(HttpRequest asked) {
    final headers = <String, String>{};
    asked.headers.forEach((name, values) => headers[name] = values.join(', '));
    return headers;
  }
}
