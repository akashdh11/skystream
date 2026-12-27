/// What the player's check of a source found, as recovery acts on it.
///
/// An engine doesn't always say what a server answered. So after a playback
/// failure, recovery asks the source's server the health probe's question again
/// (a ranged GET for the first kilobyte, with the source's headers) and reads
/// the answer's class (spec 2, *Error handling*). Pure: the request itself is
/// the resolver's `checkSource`.
library;

import 'dart:async' show TimeoutException;
import 'dart:io' show HttpDate, SocketException, TlsException;

import 'package:flutter/foundation.dart' show immutable;
import 'package:http/http.dart' show ClientException;
import 'package:sky_core/sky_core.dart';

import 'stream_resolver.dart' show ProbeOutcome;

/// What a check found, as recovery acts on it.
enum CheckClass {
  /// The server answered: below 400 after redirects, or 416 (an empty file).
  answers,

  /// No answer: the name didn't resolve; the connection was refused, reset
  /// or unreachable; TLS failed; or no headers came back in time.
  network,

  /// The link is expired or gone: 401, 403, 404, 410, or another 4xx the HEAD
  /// didn't overrule. Or a site's check came in its place, whatever its status.
  /// Or an archive did, which nothing makes a film of ([CheckResult.isArchive]).
  gone,

  /// The server is there but busy: 408, 425, 429 or 5xx.
  busy,
}

/// How a check got no answer. Every one is [CheckClass.network], and only
/// [certificate] means something of its own to recovery. The kind is for the QoE
/// log as well.
enum NetworkFault {
  dns,
  refused,
  reset,
  unreachable,
  timeout,

  /// The server was reached, and nobody can trust its certificate: it has run
  /// out, say, or the site made it itself. Waiting doesn't mend that.
  certificate,
  tls,
  other,
}

/// What one check found.
@immutable
class CheckResult {
  const CheckResult({
    required this.kind,
    required this.outcome,
    this.status,
    this.fault,
    this.retryAfter,
    this.sentWhole = false,
    this.elapsed = Duration.zero,
  });

  final CheckClass kind;

  /// The same answer as the race and the source rows read it: healthy,
  /// unseekable or notVideo for an answer, else gone or unhealthy. An archive is
  /// notVideo too.
  final ProbeOutcome outcome;

  /// The status the server sent, when it sent one.
  final int? status;

  /// How a [CheckClass.network] check got no answer.
  final NetworkFault? fault;

  /// A [CheckClass.busy] server's `Retry-After`, when it sent one that can be
  /// read and lies ahead.
  final Duration? retryAfter;

  /// Whether the server, asked for the first kilobyte of a file, began to send
  /// all of it. Some do so and still say that they serve parts, which
  /// [outcome] takes them at their word for.
  final bool sentWhole;

  /// How long the check took.
  final Duration elapsed;

  /// Whether a site's check came instead of an answer, from a server that calls
  /// itself busy: nothing else is [CheckClass.gone] with such a status.
  bool get isSiteCheck => switch (status) {
    final status? =>
      kind == CheckClass.gone && checkClassOfStatus(status) == CheckClass.busy,
    null => false,
  };

  /// Whether the server gives out an archive where the film should be.
  bool get isArchive =>
      kind == CheckClass.gone && outcome == ProbeOutcome.notVideo;

  /// Whether it gives out a web page there, and calls that a good answer.
  bool get isPage =>
      kind == CheckClass.answers && outcome == ProbeOutcome.notVideo;

  @override
  String toString() =>
      'CheckResult(${kind.name}, ${outcome.name}, status: $status, '
      'fault: ${fault?.name}, retryAfter: $retryAfter)';
}

/// Checks one source: the resolver's `checkSource`, or a test's.
typedef SourceCheck = Future<CheckResult> Function(StreamResult stream);

/// The class of an HTTP status, on its own. A 4xx other than 401, 403, 404 and
/// 410 is `gone` here; the check puts it to a HEAD before it settles.
CheckClass checkClassOfStatus(int status) {
  if (status < 400 || status == 416) return CheckClass.answers;
  if (const {408, 425, 429}.contains(status) || status >= 500) {
    return CheckClass.busy;
  }
  return CheckClass.gone;
}

/// The statuses that settle `gone` with no HEAD: the link has expired or never
/// existed, and a HEAD would say the same.
const Set<int> kGoneStatuses = <int>{401, 403, 404, 410};

// The errno values each fault carries: macOS and iOS, then Linux and Android,
// then Windows' WSA codes.
const Set<int> _refused = <int>{61, 111, 10061};
const Set<int> _reset = <int>{54, 104, 10054};
const Set<int> _unreachable = <int>{51, 65, 101, 113, 10051, 10065};
const Set<int> _timedOut = <int>{60, 110, 10060};

/// How [error], thrown by a check's request, failed.
///
/// package:http 1.6's IOClient rethrows a SocketException as a
/// ClientException that also implements SocketException, an HttpException as
/// a plain ClientException, and lets a TLS failure through as it is.
NetworkFault networkFaultOf(Object error) {
  if (error is TimeoutException) return NetworkFault.timeout;
  if (error is TlsException) {
    return '$error'.contains('CERTIFICATE_VERIFY_FAILED')
        ? NetworkFault.certificate
        : NetworkFault.tls;
  }
  if (error is SocketException) {
    if (error.message.startsWith('Failed host lookup')) return NetworkFault.dns;
    final code = error.osError?.errorCode;
    if (code != null) {
      if (_refused.contains(code)) return NetworkFault.refused;
      if (_reset.contains(code)) return NetworkFault.reset;
      if (_unreachable.contains(code)) return NetworkFault.unreachable;
      if (_timedOut.contains(code)) return NetworkFault.timeout;
    }
    return NetworkFault.other;
  }
  if (error is ClientException &&
      error.message.startsWith('Connection closed before full header')) {
    return NetworkFault.reset;
  }
  return NetworkFault.other;
}

/// A `Retry-After` header's wait, in delta-seconds or as an HTTP date against
/// [now]. Null for none, zero, a date that has passed, or a value that can't
/// be read. A day is the most: a server can write any number there, and nobody
/// could count from now to some of them.
Duration? retryAfterOf(String? header, {required DateTime now}) {
  final value = header?.trim();
  if (value == null || value.isEmpty) return null;
  const most = Duration(days: 1);
  final seconds = int.tryParse(value);
  if (seconds != null) {
    if (seconds <= 0) return null;
    return seconds < most.inSeconds ? Duration(seconds: seconds) : most;
  }
  try {
    final wait = HttpDate.parse(value).difference(now);
    if (wait <= Duration.zero) return null;
    return wait < most ? wait : most;
  } on Exception {
    return null;
  }
}
