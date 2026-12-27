import 'package:skystream/common/extensions/failure_reason.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// What a person is told of an extension's call that gave no answer (plan 2J,
/// Ruling 2J-5): one short line per reason, in their language, never the
/// failure's English message.
///
/// - [cutShort]: the call stopped before it answered, its runtime closed or
///   its call cancelled while the person still waited for it;
/// - else [reason]: a timeout, a site that wants a check, no connection, or
///   anything else, which a null reason is too.
///
/// Search's sections say it, and so do the failures of Home, of the title
/// page, its sources panel and its episode list, of a grid page and of
/// Explore's page. Its line for any other reason is the extension pages'
/// own, `catalogErrorUnexpected`, whose description names them all.
String extensionFailureText(
  AppLocalizations l10n,
  FailureReason? reason, {
  bool cutShort = false,
}) {
  if (cutShort) return l10n.extensionCutShort;
  return switch (reason) {
    FailureReason.timeout => l10n.extensionFailedTimeout,
    FailureReason.needsCheck => l10n.extensionFailedCheck,
    FailureReason.offline => l10n.extensionFailedOffline,
    // An existing key whose English is this one's exactly (Ruling 2J-13).
    FailureReason.other || null => l10n.catalogErrorUnexpected,
  };
}

/// What a person is told of one extension that gave no answer, on a screen
/// that tells of each by itself (phase 4, 4A-5): one line, with the site it
/// met and that site's error number, never an address.
String extensionProblemText(AppLocalizations l10n, ExtensionProblem problem) {
  final host = problem.host ?? '';
  return switch (problem.kind) {
    ExtensionProblemKind.tooSlow => l10n.extensionFailedTimeout,
    ExtensionProblemKind.noNetwork => l10n.extensionFailedOffline,
    ExtensionProblemKind.blocked => l10n.extensionFailedBlocked(host),
    ExtensionProblemKind.siteCheck => l10n.checkLineNeedsYou(host),
    ExtensionProblemKind.siteError => l10n.extensionFailedHttp(
      host,
      '${problem.status}',
    ),
    ExtensionProblemKind.notHandled => l10n.extensionNotHandled,
    ExtensionProblemKind.cutShort => l10n.extensionCutShort,
    ExtensionProblemKind.passwordLost => l10n.extPasswordMissing,
    ExtensionProblemKind.passwordShut => l10n.extFormPasswordShut,
    ExtensionProblemKind.other => l10n.catalogErrorUnexpected,
  };
}
