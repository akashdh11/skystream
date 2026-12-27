import 'package:meta/meta.dart';
import 'package:sky_core/sky_core.dart';

import 'duration_text.dart';
import 'answer_shape.dart';
import 'http_reason.dart';

/// Why a call to an extension did not give an answer. Each kind carries the
/// extension it happened to, so a screen can say which one to blame.
@immutable
sealed class ExtensionFailure implements Exception {
  const ExtensionFailure(this.extension);

  /// The extension the call was made to.
  final ExtensionId extension;

  /// The kind as the database stores it: `timeout`, `cancelled`,
  /// `outOfMemory`, `tooLarge`, `crashed`, `network`, `needsPerson` or
  /// `error`.
  String get kind;

  String get _rawMessage;

  /// A short English sentence for the person. Secrets are removed, an address
  /// is cut to its host (Ruling 2B-14), and it is at most 500 characters long.
  String get message => redactAndCut(_rawMessage);

  /// Whether the failure is worth storing. Only a cancelled call is not: the
  /// person walked away, and the extension did nothing wrong.
  bool get keep => true;

  @override
  String toString() => '$kind: $message';
}

/// The call took longer than it was allowed to.
final class ExtensionTimedOut extends ExtensionFailure {
  /// A timeout of [extension] after waiting [after].
  const ExtensionTimedOut(super.extension, this.after);

  /// How long the call was given.
  final Duration after;

  @override
  String get kind => 'timeout';

  @override
  String get _rawMessage =>
      'The extension did not answer within '
      '${after < const Duration(seconds: 1) ? durationText(after) : '${after.inSeconds} seconds'}.';
}

/// The call was stopped because the person no longer needs the answer.
final class ExtensionCancelled extends ExtensionFailure {
  /// A cancelled call to [extension].
  const ExtensionCancelled(super.extension);

  @override
  String get kind => 'cancelled';

  @override
  String get _rawMessage => 'The call was cancelled.';

  @override
  bool get keep => false;
}

/// The extension used more memory than its limit.
final class ExtensionOutOfMemory extends ExtensionFailure {
  /// An out-of-memory stop of [extension] at [limitMb] megabytes.
  const ExtensionOutOfMemory(super.extension, this.limitMb);

  /// The memory limit, in megabytes, that the extension went over.
  final int limitMb;

  @override
  String get kind => 'outOfMemory';

  @override
  String get _rawMessage =>
      'The extension ran out of memory '
      '(limit $limitMb MB).';
}

/// The extension needs more memory than this device can safely give.
final class ExtensionTooLarge extends ExtensionFailure {
  /// [extension] needs [neededMb] megabytes, and [safeMaxMb] is the most the
  /// device can safely give.
  const ExtensionTooLarge(super.extension, this.neededMb, this.safeMaxMb);

  /// The memory the extension needs, in megabytes.
  final int neededMb;

  /// The most memory the device can safely give, in megabytes.
  final int safeMaxMb;

  @override
  String get kind => 'tooLarge';

  @override
  String get _rawMessage =>
      'The extension needs $neededMb MB, and this device '
      'can safely give $safeMaxMb MB.';
}

/// The extension's worker stopped in a way it should not have.
final class ExtensionCrashed extends ExtensionFailure {
  /// A crash of [extension], with what happened in the words of whoever saw
  /// it.
  const ExtensionCrashed(super.extension, this._what);

  /// What happened, in the words of whoever saw it, as given: private, so
  /// that only the redacted [message] is read.
  final String _what;

  @override
  String get kind => 'crashed';

  @override
  String get _rawMessage => 'The extension stopped unexpectedly: $_what';
}

/// The extension could not reach the network.
final class ExtensionNetworkFailed extends ExtensionFailure {
  /// A network failure of [extension], with what went wrong, and why
  /// ([reason]), at which cap ([limitBytes]) and at which host ([failedHost])
  /// where the port said so (`ExtensionHttpException`).
  const ExtensionNetworkFailed(
    super.extension,
    this._cause, {
    this.reason = ExtensionHttpReason.other,
    this.limitBytes,
    this.failedHost,
  });

  /// Why the request got no answer; [ExtensionHttpReason.other] for a failure
  /// nobody told apart.
  final ExtensionHttpReason reason;

  /// The cap the answer's body ran over, in bytes; null for any other failure.
  final int? limitBytes;

  /// The host that failed, after a redirect another than the one asked; null
  /// where the network doesn't say. As it is, so never print it: show it as
  /// `publicHostOf` gives it.
  final String? failedHost;

  /// What went wrong on the network, as given: private, so that only the
  /// redacted [message] is read.
  final String _cause;

  @override
  String get kind => 'network';

  @override
  String get _rawMessage => 'The network failed: $_cause';
}

/// The site refused the connection itself, with a page no person can pass, as
/// it does many VPNs and some whole networks.
final class ExtensionBlocked extends ExtensionNetworkFailed {
  /// [host] blocked the connection of [extension].
  const ExtensionBlocked(ExtensionId extension, this.host)
    : super(extension, '$host blocked this connection');

  /// The site that blocked it.
  final String host;

  @override
  String get _rawMessage =>
      'The network failed: ${publicHostOf(host)} blocked this connection';
}

/// The site asks the person to do something, such as pass a bot check.
final class ExtensionNeedsPerson extends ExtensionFailure {
  /// [extension] needs the person to act on [host].
  const ExtensionNeedsPerson(super.extension, this.host);

  /// The site that needs the person.
  final String host;

  @override
  String get kind => 'needsPerson';

  @override
  String get _rawMessage =>
      '${publicHostOf(host)} needs you to open it and pass its check.';
}

/// The extension ran and reported an error of its own.
final class ExtensionFailed extends ExtensionFailure {
  /// An error of [extension], in the extension's own words, or, when it
  /// [isOurs], in a sentence of the app's.
  const ExtensionFailed(
    super.extension,
    this._text, {
    this.status,
    this.answered,
    this.otherSystem,
    this.isOurs = false,
  });

  /// Whether [message] is a sentence of the app's own, for the log, and nothing
  /// that the extension said. No page shows it as the extension's words.
  final bool isOurs;

  /// What the extension itself said, redacted and cut as [message] is; null
  /// when the text [isOurs].
  String? get ownWords => isOurs ? null : message;

  /// The error number the extension's site answered with, 404 say, where that
  /// is why; null for any other error.
  final int? status;

  /// What the site answered with, where the answer itself is why: a web page
  /// in place of an add-on's file, say. Null for any other error. In no text.
  final ExtensionAnswerShape? answered;

  /// The system whose repository the site answered with, in place of an
  /// add-on's file. Null for any other error, and where nobody can tell. In no
  /// text.
  final ExtensionSystem? otherSystem;

  /// What the extension said, as given: private, so that only the redacted
  /// [message] is read.
  final String _text;

  @override
  String get kind => 'error';

  @override
  String get _rawMessage => _text;

  /// This failure with its text as [scrub] leaves it, or itself where that
  /// changes nothing. [scrub] is given the text whole, before the redaction of
  /// [message] reads it, for whoever knows what in it is a secret.
  ExtensionFailed scrubbed(String Function(String text) scrub) {
    final clean = scrub(_text);
    return clean == _text
        ? this
        : ExtensionFailed(
            extension,
            clean,
            status: status,
            answered: answered,
            otherSystem: otherSystem,
            isOurs: isOurs,
          );
  }
}

/// The extension was asked for a window of its own, its settings say, and
/// showed none.
final class ExtensionShowedNothing extends ExtensionFailed {
  /// [extension] showed nothing.
  const ExtensionShowedNothing(ExtensionId extension)
    : super(extension, 'The extension showed no window.', isOurs: true);
}

/// The extension's site answered with an error number.
final class ExtensionHttpFailed extends ExtensionFailed {
  /// [host] answered [extension] with [status].
  const ExtensionHttpFailed(ExtensionId extension, int status, this.host)
    : super(extension, 'HTTP $status from $host', status: status);

  /// The error number, 503 say.
  @override
  int get status => super.status!;

  /// The site that answered.
  final String host;

  @override
  String get _rawMessage => 'HTTP $status from ${publicHostOf(host)}';
}

/// A password that is saved for the extension can't be read, so it wasn't run,
/// or its settings weren't saved (6G-R1): without the password, the run would
/// end like one with a wrong one.
final class ExtensionPasswordUnread extends ExtensionFailed {
  /// The saved password of [extension] can't be read now, or is [missing].
  const ExtensionPasswordUnread(ExtensionId extension, {required this.missing})
    : super(
        extension,
        missing
            ? 'its saved password is missing'
            : "its saved password can't be read right now",
        isOurs: true,
      );

  /// Whether it is gone, and has to be entered again. When not, it may be there
  /// again later.
  final bool missing;
}
