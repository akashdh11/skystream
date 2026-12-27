import 'package:skystream/l10n/generated/app_localizations.dart';

import 'service_check.dart';

/// What a person reads when [service] hasn't said whether it takes what it was
/// sent, or what it was asked for. [dns] says that DNS over HTTPS is there as
/// another way past a network that answers in the service's place.
///
/// A pause of more than two hours is no number that anybody waits for: it is
/// the rest of a day.
String serviceSilentText(
  AppLocalizations l10n,
  String service,
  ServiceNotChecked check, {
  bool dns = false,
}) => switch (check.why) {
  ServiceSilence.noAnswer => l10n.accountNoAnswer(service),
  ServiceSilence.tooOften => switch (check.retryAfter) {
    final pause? when pause <= const Duration(hours: 2) =>
      l10n.accountPauseMinutes(service, (pause.inSeconds / 60).ceil()),
    _ => l10n.accountPause(service),
  },
  ServiceSilence.blocked when dns => l10n.accountBlockedTryDns(service),
  ServiceSilence.blocked => l10n.accountBlocked(service),
  ServiceSilence.unreadable => l10n.accountUnreadable(service),
};
