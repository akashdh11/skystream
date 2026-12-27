import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:skystream/common/tracking/tracker.dart' show SignInService;
import 'package:skystream/features/accounts/domain/sign_in_problem.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// Why nobody is signed in at [service], in a sentence or two that also say what
/// helps, where something does. [canTurnOnDns] is whether DNS over HTTPS is off
/// and so still worth a try.
String signInProblemText(
  AppLocalizations l10n,
  SignInService service,
  SignInProblem why, {
  required bool canTurnOnDns,
}) => switch (why) {
  SignInProblem.expired => l10n.accountCodeExpired,
  SignInProblem.declined => l10n.accountDeclined(service.title),
  SignInProblem.readOnly => l10n.accountReadOnly(service.title),
  SignInProblem.wrongApp => l10n.accountWrongApp(service.title),
  SignInProblem.blocked when canTurnOnDns => l10n.accountBlockedTryDns(
    service.title,
  ),
  SignInProblem.blocked => l10n.accountBlocked(service.title),
  SignInProblem.noAnswer => l10n.accountNoAnswer(service.title),
  SignInProblem.tooOften => l10n.accountPause(service.title),
  SignInProblem.unreadable => l10n.accountUnreadable(service.title),
  SignInProblem.notKept => l10n.accountNotKept,
  SignInProblem.noBrowser
      when defaultTargetPlatform == TargetPlatform.windows =>
    l10n.accountNoOwnBrowserWindows,
  SignInProblem.noBrowser => l10n.accountNoOwnBrowser,
};
