import 'dart:async';
import 'dart:convert';
import 'dart:io' show RedirectException;
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:meta/meta.dart';

import 'doh_message.dart';
import 'doh_transport.dart';

/// What a DNS over HTTPS service says about a name.
@immutable
final class DohAnswer {
  const DohAnswer(this.address, {this.lifetime = Duration.zero});

  /// The first IPv4 address of the name, or null if it has none.
  final String? address;

  /// How long [address] may be kept, a day at most.
  final Duration lifetime;
}

/// Why a question to a DNS over HTTPS service got no answer.
enum DohFailureReason {
  /// The service can't be reached, takes too long, or has a fault of its own.
  noAnswer,

  /// Something answers at the address, but not with DNS.
  notDns,

  /// The service is there and answers, but not this client.
  refused,
}

/// A question to a DNS over HTTPS service that got no answer.
///
/// Many a service has an id of its user's in its address. So a failure names
/// the service by its host only, and it doesn't keep the exception beneath it:
/// dart:io writes the whole address into its own.
final class DohFailure implements Exception {
  const DohFailure(this.reason, {required this.host, required this.detail});

  final DohFailureReason reason;

  /// The host of the service.
  final String host;

  /// What came instead of an answer, in a few words, such as `status 404`.
  final String detail;

  @override
  String toString() => 'DohFailure: ${reason.name} from $host, $detail';
}

/// Asks DNS over HTTPS services for the IPv4 address of a name.
///
/// There are two forms to ask in: the standard one (RFC 8484), and JSON, which
/// is all that some services speak. A service is asked in the standard form
/// first, and in JSON only when what it answers is no DNS. Once it has answered
/// in one of them, it is asked in no other.
///
/// An answer is read as it comes in, [kMaxAnswerLength] bytes of it at most. The
/// connection is closed as soon as nothing more can come of it.
final class DohClient {
  /// [transport] is the client the questions go through, `dohTransport`'s if
  /// there is none. Whoever gives one closes it. A question takes [timeout] at
  /// most, both forms together.
  DohClient({Dio? transport, this._timeout = kTimeout})
    : _transport = transport ?? dohTransport(),
      _ownsTransport = transport == null;

  /// How long a question takes at most, if the client isn't told otherwise.
  static const Duration kTimeout = Duration(seconds: 5);

  /// How much of an answer is read, in bytes. No DNS message is longer.
  static const int kMaxAnswerLength = 64 * 1024;

  final Dio _transport;
  final bool _ownsTransport;
  final Duration _timeout;

  /// The form each service has answered in.
  final Map<Uri, _Form> _forms = {};

  final Set<_Question> _onTheirWay = {};
  bool _closed = false;

  /// Asks the service at [endpoint] for the IPv4 address of [host].
  ///
  /// That a service knows no address for the name is an answer too, one without
  /// an address. A [host] that is no name gets the same, and no question goes
  /// out for it. Anything else throws a [DohFailure].
  Future<DohAnswer> ask(Uri endpoint, String host) async {
    if (!isDnsName(host)) return const DohAnswer(null);
    final question = _Question(_transport, endpoint.removeFragment(), host);
    if (_closed) {
      throw question.failure(DohFailureReason.noAnswer, 'the client is closed');
    }
    _onTheirWay.add(question);
    try {
      return await _askInTurn(question).timeout(_timeout);
    } on TimeoutException {
      throw question.failure(
        DohFailureReason.noAnswer,
        'nothing within $_timeout',
      );
    } finally {
      _onTheirWay.remove(question);
      question.drop();
    }
  }

  /// Ends the client. The questions on their way fail at once, and their
  /// connections are closed.
  void close() {
    _closed = true;
    for (final question in _onTheirWay) {
      question.drop();
    }
    if (_ownsTransport) _transport.close(force: true);
  }

  Future<DohAnswer> _askInTurn(_Question question) async {
    final endpoint = question.endpoint;
    final known = _forms[endpoint];
    if (known != null) return question.ask(known);

    DohAnswer answer;
    var form = _Form.standard;
    try {
      answer = await question.ask(form);
    } on DohFailure catch (failure) {
      if (failure.reason != DohFailureReason.notDns ||
          // Another question may have had its answer by now.
          _forms[endpoint] == _Form.standard) {
        rethrow;
      }
      form = _Form.json;
      answer = await question.ask(form);
    }
    _forms.putIfAbsent(endpoint, () => form);
    return answer;
  }
}

/// A form a service can be asked in.
enum _Form {
  standard('application/dns-message', readDnsMessage),
  json('application/dns-json', readDnsJson);

  const _Form(this.contentType, this.read);

  /// The type of the answer that is asked for.
  final String contentType;

  /// Reads the answer about a host, or throws a [FormatException].
  final DnsReading Function(Uint8List body, String host) read;

  /// The address that asks [service] about [host]: the question stands behind
  /// whatever query the service's own address has.
  String addressFor(Uri service, String host) {
    final question = switch (this) {
      // Base64url as it comes, but without padding (RFC 8484, section 6).
      standard =>
        'dns=${base64Url.encode(dnsQuestion(host)).replaceAll('=', '')}',
      json => 'name=$host&type=A',
    };
    return '$service${service.hasQuery ? '&' : '?'}$question';
  }
}

/// One question to one service, and the request that carries it just now.
final class _Question {
  _Question(this._transport, this.endpoint, this._host);

  final Dio _transport;
  final Uri endpoint;
  final String _host;
  CancelToken? _request;

  /// Ends the request, if there is one, and closes its connection.
  void drop() {
    _request?.cancel();
    _request = null;
  }

  Future<DohAnswer> ask(_Form form) async {
    final request = _request = CancelToken();
    final DnsReading reading;
    final Duration age;
    try {
      final response = await _transport.get<ResponseBody>(
        // Not as dio's own parameters: over HTTP/2 it would put those behind
        // the address of a redirect too, which has them already.
        form.addressFor(endpoint, _host),
        cancelToken: request,
        options: Options(
          headers: {'Accept': form.contentType},
          responseType: ResponseType.stream,
          validateStatus: (_) => true,
        ),
      );
      _checkHead(response, form);
      age = _ageOf(response);
      reading = form.read(await _bodyOf(response), _host);
      _request = null;
    } catch (error) {
      drop();
      throw _failureFor(error);
    }
    return switch (reading.code) {
      1 => throw failure(DohFailureReason.notDns, 'DNS says format error'),
      4 => throw failure(DohFailureReason.notDns, 'DNS says not implemented'),
      5 => throw failure(DohFailureReason.refused, 'DNS says refused'),
      _ => DohAnswer(
        reading.address,
        lifetime: reading.lifetime > age
            ? reading.lifetime - age
            : Duration.zero,
      ),
    };
  }

  /// How long a cache on the way has kept [response], as it says itself. That
  /// time is gone from the lifetime of what is in it (RFC 8484, section 5.1).
  static Duration _ageOf(Response<ResponseBody> response) {
    final age = int.tryParse(response.headers['age']?.firstOrNull ?? '') ?? 0;
    return Duration(seconds: age.clamp(0, Duration.secondsPerDay));
  }

  /// Fails unless the head of [response] promises an answer in [form].
  void _checkHead(Response<ResponseBody> response, _Form form) {
    final status = response.statusCode ?? 0;
    final reason = switch (status) {
      200 => null,
      // 505 is for a client that doesn't speak HTTP/2.
      401 || 403 || 429 || 505 => DohFailureReason.refused,
      >= 500 && < 600 => DohFailureReason.noAnswer,
      _ => DohFailureReason.notDns,
    };
    if (reason != null) throw failure(reason, 'status $status');
    if (form == _Form.json) return;

    final type = response.headers[Headers.contentTypeHeader]?.firstOrNull ?? '';
    if (type.split(';').first.trim().toLowerCase() != form.contentType) {
      // Anything can stand there, and this goes into logs.
      final start = type.length > 60 ? '${type.substring(0, 60)}...' : type;
      throw failure(DohFailureReason.notDns, 'content type "$start"');
    }
  }

  Future<Uint8List> _bodyOf(Response<ResponseBody> response) async {
    final body = BytesBuilder(copy: false);
    await for (final piece in response.data!.stream) {
      if (body.length + piece.length > DohClient.kMaxAnswerLength) {
        throw failure(DohFailureReason.notDns, 'more than 64 KB');
      }
      body.add(piece);
    }
    return body.takeBytes();
  }

  DohFailure _failureFor(Object error) => switch (error) {
    DohFailure() => error,
    FormatException(:final message) => failure(
      DohFailureReason.notDns,
      message,
    ),
    DioException(error: RedirectException()) => failure(
      DohFailureReason.notDns,
      'too many redirects',
    ),
    DioException(:final type) => failure(DohFailureReason.noAnswer, type.name),
    _ => failure(DohFailureReason.noAnswer, 'a connection that broke off'),
  };

  DohFailure failure(DohFailureReason reason, String detail) =>
      DohFailure(reason, host: endpoint.host, detail: detail);
}
