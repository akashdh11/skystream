import 'dart:async' show unawaited;
import 'dart:io' show HandshakeException;

import 'package:dio/dio.dart';
import 'package:sky_core/sky_core.dart' show LogLevel;
import 'package:sky_net/sky_net.dart'
    show
        ChallengeTriage,
        isTransientOutage,
        retryAfterOfResponse,
        triageChallengeHeaders;

import 'request_gate.dart' show RequestGateHeld;

/// The extra of every TMDB, AniList, ani.zip and Trakt request (plan 3H), so
/// that a check page met on one files nothing (Ruling 2I-28; D1).
///
/// It is the clearance interceptor's opt-out, v2's `ClearanceExtra.enabled`
/// (`lib/core/network/clearance/clearance_interceptor.dart`), set to false.
/// The interceptor then leaves the request alone on its way out and on its way
/// back, so a check met on it never files the request's address, whose query
/// may hold a key, in the clearance store's plain-text file. It is spelled
/// here, as debrid spells it, since sky_data may not import v2's
/// `lib/core/network/`. A request spreads it into its `Options.extra`.
const Map<String, Object> skipClearanceExtra = {'clearance.enabled': false};

/// A metadata call its caller cancelled, while it waited its turn or while it
/// was sent.
///
/// A cancel is no failure a person is shown, so no client's failure family
/// names it: TMDB's, AniList's and Trakt's clients each throw this (plan 3A,
/// Ruling 3A-6; plan 3H, Ruling 3H-2).
final class MetadataCancelled implements Exception {
  const MetadataCancelled();

  @override
  String toString() => 'MetadataCancelled';
}

/// Lets [caller]'s cancel reach [own], a call's own cancel token, until the
/// call ends and calls what this gives back: TMDB's, AniList's and Trakt's
/// clients each link a caller's token so (3A-2's re-review; Ruling 3A-40, M3;
/// the final fix wave, item 18; plan 3H, Ruling 3H-2).
///
/// dio keeps a request's options on the token it is given, whose address holds
/// TMDB's key, or whose headers Trakt's token, and a client's queue and dio
/// each hang a listener on it: so a call gives them [own], never [caller].
/// [own] is cancelled at once when [caller] is already. AniList's calls and
/// TMDB's suggestions refuse an already cancelled token before they link, as
/// [MetadataCancelled]; TMDB's other calls rely on this cancel, after which
/// dio sends nothing, and the call is [MetadataCancelled] too.
///
/// [caller] holds one listener a call, about 192 B (3A-7b's measure), until it
/// is cancelled or dropped, however the call ended: sent, answered from drift,
/// or answered from memory at its turn in a queue. That is why a caller passes
/// a token per request, or one per provider that it cancels when the request
/// is no longer wanted, never one for a client's life
/// (`metadata_providers.dart`).
///
/// Once the call has ended, that listener reaches an emptied variable,
/// nothing of the call. The listener is made here, in a function of its own,
/// so that its closure holds that variable and nothing else: a closure the
/// call made itself would hold whatever else of the call's it captured, such
/// as [own].
void Function() linkCancel(CancelToken? caller, CancelToken own) {
  if (caller == null) return _unlinked;
  if (caller.isCancelled) {
    own.cancel();
    return _unlinked;
  }
  CancelToken? linked = own;
  unawaited(caller.whenCancel.then((_) => linked?.cancel()));
  return () => linked = null;
}

/// What ends a link there is none of.
void _unlinked() {}

/// Where a metadata client tells of a failed call: one [LogLevel.warning] line
/// a failure, `'<source>: <call> failed (<kind>)'` ([logFailure]), which holds
/// no id, query, address, status text, body or message (Ruling 3A-7; D1).
///
/// The app routes it to its log. A client binds it to the zone it was made in,
/// and ignores a log that throws, as the v2 importer does.
typedef MetadataLog = void Function(LogLevel level, String message);

/// What a failed metadata call comes to: a cancel, or one of the five kinds
/// TMDB's, AniList's and Trakt's failure families share.
enum MetadataOutcomeKind {
  cancelled,
  refused,
  rateLimited,
  offline,
  notFound,
  unreadable,
}

/// A failed call, classified by [metadataOutcomeOf]: its [kind], and what the
/// kind carries.
final class MetadataOutcome {
  const MetadataOutcome(this.kind, {this.retryAfter, this.parseError});

  final MetadataOutcomeKind kind;

  /// The wait a [MetadataOutcomeKind.rateLimited] call was asked for: the
  /// answer's `Retry-After`, or the gate's hold left. Null when neither gave
  /// one.
  final Duration? retryAfter;

  /// The parse error's type when an answer of the wrong shape failed its read
  /// ([MetadataOutcomeKind.unreadable]): [FormatException] or [TypeError].
  /// The log line names it.
  final Type? parseError;
}

/// The one classification of a failed metadata call, for TMDB's, AniList's
/// and Trakt's clients (Ruling 3A-6; plan 3H, Ruling 3H-2). Its rows are read
/// in this order:
///
/// 1. a cancel, dio's or a token cancelled while queued ([MetadataCancelled]),
///    is [MetadataOutcomeKind.cancelled];
/// 2. a 403 that is a bot check met with the clearance skipped, one that
///    carries `cf-mitigated` or that sky_net's `triageChallengeHeaders` reads
///    as [ChallengeTriage.challenge], is [MetadataOutcomeKind.offline]: to a
///    person it is no answer, not a refused key;
/// 3. an outage ([isTransientOutage], a body cut short among them), a refused
///    certificate (dio's `badCertificate`, or `unknown` with a
///    [HandshakeException], the form the app's client gives) and a 5xx are
///    [MetadataOutcomeKind.offline];
/// 4. a 401 and any other 403 are [MetadataOutcomeKind.refused];
/// 5. a 404 is [MetadataOutcomeKind.notFound];
/// 6. a 429 and the gate's [RequestGateHeld] are
///    [MetadataOutcomeKind.rateLimited], with the answer's `Retry-After`
///    ([retryAfterOfResponse]) or the hold's time left;
/// 7. anything else is [MetadataOutcomeKind.unreadable]: any other status, a
///    transform timeout, an answer of the wrong shape, and any other error. A
///    [FormatException] or a [TypeError], bare or inside dio's failure as dio
///    wraps its transformer's, is the outcome's parse error.
///
/// It never throws (Ruling 3A-35, N6). A header is read as its values joined
/// with `,`, never with dio's `Headers.value`, which throws on a repeated
/// header. Anything that throws all the same makes the outcome
/// [MetadataOutcomeKind.unreadable], so every failure leaves a client as one of
/// its failure family's kinds.
MetadataOutcome metadataOutcomeOf(Object error) {
  try {
    return _outcomeOf(error);
  } catch (_) {
    return const MetadataOutcome(MetadataOutcomeKind.unreadable);
  }
}

MetadataOutcome _outcomeOf(Object error) => switch (error) {
  MetadataCancelled() => const MetadataOutcome(MetadataOutcomeKind.cancelled),
  RequestGateHeld(:final remaining) => MetadataOutcome(
    MetadataOutcomeKind.rateLimited,
    retryAfter: remaining,
  ),
  DioException() => _outcomeOfDio(error),
  _ => MetadataOutcome(
    MetadataOutcomeKind.unreadable,
    parseError: _parseErrorOf(error),
  ),
};

/// [error] classified. dio puts a response on a bad response alone, so a
/// status is the server's answer.
MetadataOutcome _outcomeOfDio(DioException error) {
  if (error.type == DioExceptionType.cancel) {
    return const MetadataOutcome(MetadataOutcomeKind.cancelled);
  }
  final response = error.response;
  final status = response?.statusCode;
  if (response != null && status == 403 && _isBotCheck(response)) {
    return const MetadataOutcome(MetadataOutcomeKind.offline);
  }
  if (isTransientOutage(error) ||
      isRefusedCertificate(error) ||
      (status != null && status >= 500 && status <= 599)) {
    return const MetadataOutcome(MetadataOutcomeKind.offline);
  }
  return switch (status) {
    401 || 403 => const MetadataOutcome(MetadataOutcomeKind.refused),
    404 => const MetadataOutcome(MetadataOutcomeKind.notFound),
    429 => MetadataOutcome(
      MetadataOutcomeKind.rateLimited,
      retryAfter: retryAfterOfResponse(response),
    ),
    _ => MetadataOutcome(
      MetadataOutcomeKind.unreadable,
      parseError: _parseErrorOf(error.error),
    ),
  };
}

/// Whether [response], a 403, is a bot check: one that carries `cf-mitigated`,
/// whatever its value, or that the triage reads as a check by its headers
/// (Cloudflare's, AWS WAF's or Vercel's). Each header is read as its values
/// joined, as the bridge's `headerOf` reads one.
bool _isBotCheck(Response<dynamic> response) {
  final headers = response.headers;
  String? header(String name) => headers[name]?.join(',');
  return header('cf-mitigated') != null ||
      triageChallengeHeaders(403, header) == ChallengeTriage.challenge;
}

/// Whether [error] is a certificate refused: dio's own `badCertificate`, or
/// dart:io's [HandshakeException] inside `unknown`, which is how the app's
/// client, with no `validateCertificate`, gives one.
bool isRefusedCertificate(DioException error) =>
    error.type == DioExceptionType.badCertificate ||
    (error.type == DioExceptionType.unknown &&
        error.error is HandshakeException);

/// The type of [error] when it is a parse error, what a read of an answer of
/// the wrong shape throws: [FormatException] or [TypeError]. Named, not read
/// from the error, since the VM's failed cast is a private subclass of
/// [TypeError].
Type? _parseErrorOf(Object? error) => switch (error) {
  FormatException() => FormatException,
  TypeError() => TypeError,
  _ => null,
};

/// Tells [log] of a failed call, in one [LogLevel.warning] line:
/// `'<source>: <call> failed (<kind>)'`, the kind followed by `: ` and the
/// parse error's type when the outcome has one (Ruling 3A-7).
///
/// [source] is `tmdb`, `anilist`, `ani.zip` or `trakt`, and [call] a fixed
/// word, such as `details` or `section`. The line holds nothing else: no id,
/// query, address, status text, body or message, and no wait. A cancel logs
/// nothing. A log that throws is ignored: it must not turn one failure into
/// another.
void logFailure(
  MetadataLog? log,
  String source,
  String call,
  MetadataOutcome outcome,
) {
  if (log == null || outcome.kind == MetadataOutcomeKind.cancelled) return;
  final parseError = outcome.parseError;
  final kind = parseError == null
      ? outcome.kind.name
      : '${outcome.kind.name}: $parseError';
  try {
    log(LogLevel.warning, '$source: $call failed ($kind)');
  } catch (_) {
    // Nothing to tell it with.
  }
}
