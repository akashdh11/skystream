import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'test_http_server.dart';

/// The forms in which a DNS over HTTPS service can be asked.
enum DohForm {
  /// The standard one (RFC 8484): a DNS message, in base64url without padding,
  /// as `dns`.
  standard,

  /// JSON: the name as `name` and the type of record as `type`.
  json,
}

/// One question a [TestDohServer] was asked.
final class DohQuestion {
  DohQuestion._({
    required this.method,
    required this.form,
    required this.name,
    required this.type,
    required this.message,
    required this.uri,
    required this.headers,
  });

  factory DohQuestion._of(String method, Uri uri, Map<String, String> headers) {
    final query = uri.queryParameters;
    final dns = query['dns'];
    if (dns == null) {
      return DohQuestion._(
        method: method,
        form: DohForm.json,
        name: query['name'] ?? '',
        type: _typeNamed(query['type']),
        message: null,
        uri: uri,
        headers: headers,
      );
    }
    final message = _decoded(dns);
    final asked = message == null ? null : _questionIn(message);
    return DohQuestion._(
      method: method,
      form: DohForm.standard,
      name: asked?.name ?? '',
      type: asked?.type ?? 0,
      message: message,
      uri: uri,
      headers: headers,
    );
  }

  /// The HTTP method it came by, as the client sent it.
  final String method;

  /// The form it came in.
  final DohForm form;

  /// The name it asks for, or an empty one if the question can't be read.
  final String name;

  /// The type of record it asks for, by its number: 1 for an IPv4 address.
  final int type;

  /// The DNS message of a question in the standard form, as it came. Null for
  /// JSON, and for a `dns` that isn't base64url without padding.
  final Uint8List? message;

  /// Where it was asked: the path and the whole query.
  final Uri uri;

  /// The request's headers by lower-case name, read-only.
  final Map<String, String> headers;

  final Completer<int> _dropped = Completer<int>();

  /// Completes when the client closes the connection before the whole answer has
  /// been written to it, with the number of bytes of the answer's body that had
  /// been by then. If the client stays until the end, it never completes.
  Future<int> get dropped => _dropped.future;

  @override
  String toString() => '${form.name} question for "$name", type $type';
}

/// One record of a DNS answer.
final class DnsRecord {
  /// The IPv4 address [address].
  const DnsRecord.a(String address, {this.ttl = 300})
    : type = 1,
      data = address;

  /// The IPv6 address [address].
  const DnsRecord.aaaa(String address, {this.ttl = 300})
    : type = 28,
      data = address;

  /// Another name for the name asked for, which the records after it belong to.
  const DnsRecord.cname(String name, {this.ttl = 300}) : type = 5, data = name;

  /// The type of record, by its number.
  final int type;

  /// The address or the name it holds.
  final String data;

  /// For how many seconds it may be kept.
  final int ttl;
}

/// What a [TestDohServer] does with a question.
sealed class DohReply {
  const DohReply._();

  /// Answers in the form of the question: with the response code [code] (0 for
  /// no error, 2 for a server failure, 3 for no such name, 5 for refused) and
  /// with [records].
  const factory DohReply.dns({int code, List<DnsRecord> records}) = _Dns;

  /// Answers with an HTTP status, a content type and a body of any size.
  const factory DohReply.http(int status, {String type, List<int> body}) =
      _Http;

  /// Begins an answer like [DohReply.http] and never ends it: a byte goes out
  /// every few milliseconds, for as long as the client stays.
  const factory DohReply.endless({int status, String type}) = _Endless;

  /// Sends the bytes [after], the head of the answer included, and closes the
  /// connection. Without any, the client gets no answer at all.
  const factory DohReply.hangUp({List<int> after}) = _HangUp;

  /// Sends nothing until [reply] completes, and then does what that says.
  const factory DohReply.hold(Future<DohReply> reply) = _Hold;
}

final class _Dns extends DohReply {
  const _Dns({this.code = 0, this.records = const []}) : super._();

  final int code;
  final List<DnsRecord> records;
}

final class _Http extends DohReply {
  const _Http(this.status, {this.type = 'text/html', this.body = const []})
    : super._();

  final int status;
  final String type;
  final List<int> body;
}

final class _Endless extends DohReply {
  const _Endless({this.status = 200, this.type = _dnsMessage}) : super._();

  final int status;
  final String type;
}

final class _HangUp extends DohReply {
  const _HangUp({this.after = const []}) : super._();

  final List<int> after;
}

final class _Hold extends DohReply {
  const _Hold(this.reply) : super._();

  final Future<DohReply> reply;
}

/// A DNS over HTTPS service on the loopback interface, over plain HTTP, for the
/// tests of a client that asks one and of whatever connects through it.
///
/// It is a [TestHttpServer] with one route, [endpoint], which takes questions
/// by `GET` in either form ([DohForm]). [speaks] says which of them it knows: a
/// question in the other gets a 400, as from a service that has only one.
/// [zone] holds the names that exist and their IPv4 addresses.
///
/// [reply] is for everything that goes wrong: it is asked first, and its answer
/// goes out whatever [speaks] and [zone] say. [questions] keeps every question,
/// however it was answered.
///
/// The connection is closed after each answer, and no answer says how long it
/// is, so a client has to count for itself.
final class TestDohServer {
  TestDohServer._(this._http, this.speaks, this.zone)
    : endpoint = _http.base.resolve(_path) {
    _http.route(_path, _serve);
  }

  /// Starts a service on a port the system picks.
  static Future<TestDohServer> start({
    Set<DohForm> speaks = const {DohForm.standard},
    Map<String, String> zone = const {},
  }) async =>
      TestDohServer._(await TestHttpServer.start(), {...speaks}, {...zone});

  static const String _path = '/dns-query';

  final TestHttpServer _http;
  final List<DohQuestion> _questions = [];
  final Set<_Line> _lines = {};
  bool _closed = false;

  /// Where it is asked: `http://127.0.0.1:<port>/dns-query`. Once the server is
  /// closed, nothing listens there.
  final Uri endpoint;

  /// The forms it answers in.
  Set<DohForm> speaks;

  /// The names it knows, each with its IPv4 address. Any other name gets "no
  /// such name".
  final Map<String, String> zone;

  /// What to do with a question, or null to answer it by [speaks] and [zone].
  /// It is called once the question is among [questions].
  DohReply? Function(DohQuestion question)? reply;

  /// Every question so far, in the order they came.
  List<DohQuestion> get questions => List.unmodifiable(_questions);

  /// Stops listening and drops the connections still open.
  Future<void> close() async {
    _closed = true;
    for (final line in _lines.toList()) {
      line.drop();
    }
    await _http.close();
  }

  Future<void> _serve(HttpRequest request) async {
    // The server has recorded the request just now.
    final question = DohQuestion._of(
      request.method,
      request.uri,
      _http.requests.last.headers,
    );
    // By hand from here on: an HttpResponse doesn't tell that its client has
    // left, and takes what is written to it all the same.
    final line = _Line(
      await request.response.detachSocket(writeHeaders: false),
      question,
      onGone: _lines.remove,
    );
    if (_closed) return line.drop();
    _lines.add(line);
    _questions.add(question);
    await line.send(reply?.call(question) ?? _byTheZone(question));
  }

  DohReply _byTheZone(DohQuestion question) {
    if (!speaks.contains(question.form) || question.name.isEmpty) {
      return const DohReply.http(HttpStatus.badRequest);
    }
    final address = zone[question.name];
    if (address == null) return const DohReply.dns(code: 3);
    return DohReply.dns(
      records: [if (question.type == 1) DnsRecord.a(address)],
    );
  }
}

/// The connection of one question.
final class _Line {
  _Line(this._socket, this._question, {required this._onGone}) {
    // A failure to write shows in the flush that waits for it.
    _socket.done.ignore();
    _socket.listen((_) {}, onError: (_) => _clientLeft(), onDone: _clientLeft);
  }

  final Socket _socket;
  final DohQuestion _question;
  final void Function(_Line line) _onGone;

  /// How much of the answer's body has been written, and whether that was all.
  int _written = 0;
  bool _whole = false;

  /// Whether the connection is closed.
  bool _gone = false;

  /// Closes the connection, whatever is still to come.
  void drop() {
    _gone = true;
    _socket.destroy();
    _onGone(this);
  }

  Future<void> send(DohReply reply) async {
    switch (reply) {
      case _Dns(:final code, :final records):
        await send(switch (_question.form) {
          DohForm.standard => DohReply.http(
            200,
            type: _dnsMessage,
            body: dnsAnswer(_question.name, code: code, records: records),
          ),
          DohForm.json => DohReply.http(
            200,
            type: 'application/dns-json',
            body: _jsonAnswer(_question, code, records),
          ),
        });
      case _Http(:final status, :final type, :final body):
        await _write(_head(status, type));
        while (_written < body.length && !_gone) {
          final piece = body.sublist(
            _written,
            math.min(_written + _pieceLength, body.length),
          );
          _written += piece.length;
          _whole = _written == body.length;
          await _write(piece);
          // A client on the same event loop needs its turn, to read and to
          // leave. Without it the whole of the system's buffers fills first.
          await Future<void>.delayed(Duration.zero);
        }
        await _hangUp();
      case _Endless(:final status, :final type):
        await _write(_head(status, type));
        while (!_gone) {
          _written++;
          await _write(const [0x20]);
          await Future<void>.delayed(const Duration(milliseconds: 5));
        }
      case _HangUp(:final after):
        await _write(after);
        await _hangUp();
      case _Hold(:final reply):
        await send(await reply);
    }
  }

  static const int _pieceLength = 16 * 1024;

  static List<int> _head(int status, String type) => ascii.encode(
    'HTTP/1.1 $status Stand-in\r\n'
    'Content-Type: $type\r\n'
    'Connection: close\r\n'
    '\r\n',
  );

  /// Hands [bytes] to the system, or finds that the client has left.
  Future<void> _write(List<int> bytes) async {
    if (_gone) return;
    try {
      _socket.add(bytes);
      await _socket.flush();
    } on SocketException {
      _clientLeft();
    }
  }

  Future<void> _hangUp() async {
    if (_gone) return;
    _whole = true;
    try {
      await _socket.close();
    } on SocketException {
      _clientLeft();
    }
  }

  void _clientLeft() {
    if (_gone) return;
    drop();
    if (!_whole) _question._dropped.complete(_written);
  }
}

const String _dnsMessage = 'application/dns-message';

/// The DNS message with which a service answers a question for the IPv4 address
/// of [name], for a test that has no use for a server: a [ScriptedAdapter] can
/// carry it, as `application/dns-message`.
///
/// Names are written once and pointed to after that, as services do.
Uint8List dnsAnswer(
  String name, {
  int code = 0,
  List<DnsRecord> records = const [],
}) {
  final message = BytesBuilder();
  void add16(int value) => message.add([value >> 8 & 0xff, value & 0xff]);

  add16(0);
  add16(0x8180 | code);
  add16(1);
  add16(records.length);
  add16(0);
  add16(0);
  // Where the name begins that the next record belongs to.
  var owner = message.length;
  message.add(_nameBytes(name));
  add16(1);
  add16(1);
  for (final record in records) {
    add16(0xc000 | owner);
    add16(record.type);
    add16(1);
    add16(record.ttl >> 16);
    add16(record.ttl);
    final isName = record.type == 5;
    final data = isName
        ? _nameBytes(record.data)
        : InternetAddress(record.data).rawAddress;
    add16(data.length);
    if (isName) owner = message.length;
    message.add(data);
  }
  return message.takeBytes();
}

List<int> _nameBytes(String name) => [
  for (final label in name.split('.')) ...[
    label.length,
    ...ascii.encode(label),
  ],
  0,
];

List<int> _jsonAnswer(DohQuestion question, int code, List<DnsRecord> records) {
  var owner = question.name;
  final answers = <Map<String, Object>>[];
  for (final record in records) {
    answers.add({
      'name': owner,
      'type': record.type,
      'TTL': record.ttl,
      'data': record.data,
    });
    if (record.type == 5) owner = record.data;
  }
  return utf8.encode(
    jsonEncode({
      'Status': code,
      'TC': false,
      'RD': true,
      'RA': true,
      'AD': false,
      'CD': false,
      'Question': [
        {'name': question.name, 'type': question.type},
      ],
      if (answers.isNotEmpty) 'Answer': answers,
    }),
  );
}

/// The bytes of [dns], or null if it isn't base64url without padding.
Uint8List? _decoded(String dns) {
  if (dns.contains('=')) return null;
  try {
    return base64Url.decode(base64Url.normalize(dns));
  } on FormatException {
    return null;
  }
}

/// The name and the type the one question of [message] asks for, or null if it
/// has none that can be read.
({String name, int type})? _questionIn(Uint8List message) {
  if (message.length < 12) return null;
  final view = ByteData.sublistView(message);
  if (view.getUint16(4) != 1) return null;
  final labels = <String>[];
  var at = 12;
  while (at < message.length && message[at] != 0) {
    final end = at + 1 + message[at];
    if (end > message.length) return null;
    labels.add(latin1.decode(Uint8List.sublistView(message, at + 1, end)));
    at = end;
  }
  // The empty label at the end, the type and the class.
  if (at + 5 != message.length) return null;
  return (name: labels.join('.'), type: view.getUint16(at + 1));
}

/// The number of the type of record [name] names: `A`, or a number.
int _typeNamed(String? name) => name == 'A' ? 1 : int.tryParse(name ?? '') ?? 0;
