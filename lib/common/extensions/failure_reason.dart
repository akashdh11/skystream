/// Why an extension's call failed, as a person is told it (plan 2J-6,
/// Ruling 2J-5): a reason the screens localize, never the failure's English
/// message. [FailureReason] is the short one; [ExtensionProblem] is for a
/// screen that tells of each extension by itself (phase 4, 4A-5).
library;

import 'package:flutter/foundation.dart' show immutable;
import 'package:sky_core/sky_core.dart' show publicHostOf, redactAddresses;
import 'package:sky_extensions/sky_extensions.dart'
    show
        ExtensionBlocked,
        ExtensionCancelled,
        ExtensionFailure,
        ExtensionHttpFailed,
        ExtensionNeedsPerson,
        ExtensionNetworkFailed,
        ExtensionPasswordUnread,
        ExtensionTimedOut;

/// The reasons a failed call is shown with.
enum FailureReason {
  /// It took longer than it was allowed to.
  timeout,

  /// Its site wants a person to pass a check.
  needsCheck,

  /// It couldn't reach the network.
  offline,

  /// Anything else.
  other,
}

/// [failure]'s reason: [ExtensionTimedOut] is [FailureReason.timeout],
/// [ExtensionNeedsPerson] is [FailureReason.needsCheck],
/// [ExtensionNetworkFailed] is [FailureReason.offline], and the rest are
/// [FailureReason.other]. A cancel is no failure a person is shown: callers
/// tell it apart first.
FailureReason failureReasonOf(ExtensionFailure failure) => switch (failure) {
  ExtensionTimedOut() => FailureReason.timeout,
  ExtensionNeedsPerson() => FailureReason.needsCheck,
  ExtensionNetworkFailed() => FailureReason.offline,
  _ => FailureReason.other,
};

/// The kinds of [ExtensionProblem].
enum ExtensionProblemKind {
  /// It took longer than it was allowed to.
  tooSlow,

  /// It couldn't reach the network.
  noNetwork,

  /// Its site refused the connection itself, which no check lifts.
  blocked,

  /// Its site wants a person to pass a check.
  siteCheck,

  /// Its site answered with an error number.
  siteError,

  /// It has nothing for titles of this kind, so it was asked nothing.
  notHandled,

  /// It stopped before it answered: its call was cancelled, or its runtime
  /// closed, while somebody still waited for it.
  cutShort,

  /// The password that was saved for it can't be read on this device any more,
  /// and has to be entered again, so it wasn't run (6G-R1).
  passwordLost,

  /// The same, but only while the device's protected storage doesn't answer.
  passwordShut,

  /// Anything else.
  other,
}

/// What kept one extension, an add-on or a scraper say, from answering: its
/// [kind], with the site and the error number where there are any.
///
/// Equal by value. It holds no address: a site is a host.
@immutable
final class ExtensionProblem {
  const ExtensionProblem._(this.kind) : host = null, status = null;

  /// The site at [host] refused the connection itself.
  const ExtensionProblem.blocked(String this.host)
    : kind = ExtensionProblemKind.blocked,
      status = null;

  /// The site at [host] wants a person to pass a check.
  const ExtensionProblem.siteCheck(String this.host)
    : kind = ExtensionProblemKind.siteCheck,
      status = null;

  /// The site at [host] answered with the error number [status].
  const ExtensionProblem.siteError(int this.status, String this.host)
    : kind = ExtensionProblemKind.siteError;

  static const tooSlow = ExtensionProblem._(ExtensionProblemKind.tooSlow);
  static const noNetwork = ExtensionProblem._(ExtensionProblemKind.noNetwork);
  static const notHandled = ExtensionProblem._(ExtensionProblemKind.notHandled);
  static const cutShort = ExtensionProblem._(ExtensionProblemKind.cutShort);
  static const passwordLost = ExtensionProblem._(
    ExtensionProblemKind.passwordLost,
  );
  static const passwordShut = ExtensionProblem._(
    ExtensionProblemKind.passwordShut,
  );
  static const other = ExtensionProblem._(ExtensionProblemKind.other);

  final ExtensionProblemKind kind;

  /// The site, for [ExtensionProblemKind.blocked],
  /// [ExtensionProblemKind.siteCheck] and [ExtensionProblemKind.siteError].
  final String? host;

  /// The error number, for [ExtensionProblemKind.siteError].
  final int? status;

  @override
  bool operator ==(Object other) =>
      other is ExtensionProblem &&
      other.kind == kind &&
      other.host == host &&
      other.status == status;

  @override
  int get hashCode => Object.hash(kind, host, status);

  @override
  String toString() =>
      ['ExtensionProblem.${kind.name}', ?status, ?host].join(' ');
}

/// [host] as a page may show it, without what looks like a person's key; an
/// address that stands where a site should be is cut to its host first.
String _siteOf(String host) =>
    host.contains('://') ? redactAddresses(host) : publicHostOf(host);

/// What [error], which ended an extension's call, says kept it from answering.
/// A cancel here is one nobody waiting for the answer asked for.
ExtensionProblem extensionProblemOf(Object error) => switch (error) {
  ExtensionTimedOut() => ExtensionProblem.tooSlow,
  ExtensionBlocked(:final host) => ExtensionProblem.blocked(_siteOf(host)),
  ExtensionNetworkFailed() => ExtensionProblem.noNetwork,
  ExtensionNeedsPerson(:final host) => ExtensionProblem.siteCheck(
    _siteOf(host),
  ),
  ExtensionHttpFailed(:final status, :final host) => ExtensionProblem.siteError(
    status,
    _siteOf(host),
  ),
  ExtensionCancelled() => ExtensionProblem.cutShort,
  ExtensionPasswordUnread(:final missing) =>
    missing ? ExtensionProblem.passwordLost : ExtensionProblem.passwordShut,
  _ => ExtensionProblem.other,
};
