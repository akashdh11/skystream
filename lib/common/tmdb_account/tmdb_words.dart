import 'package:nightfall/nightfall.dart' show NfToast, NfToastKind, NfToasts;
import 'package:sky_data/sky_data.dart'
    show
        TrackerBlocked,
        TrackerEnded,
        TrackerFailure,
        TrackerOffline,
        TrackerRateLimited,
        TrackerRefused,
        TrackerWrongApp;
import 'package:skystream/common/tracking/tracker.dart' show TitleAccount;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// Why TMDB didn't do what was asked in somebody's name, in a sentence.
String tmdbProblemText(AppLocalizations l10n, TrackerFailure why) {
  final service = TitleAccount.tmdb.title;
  return switch (why) {
    TrackerOffline() => l10n.accountNoAnswer(service),
    TrackerRateLimited() => l10n.accountPause(service),
    TrackerBlocked() => l10n.accountBlocked(service),
    TrackerRefused() || TrackerEnded() => l10n.accountSignInEnded(service),
    TrackerWrongApp() => l10n.accountWrongApp(service),
    _ => l10n.accountUnreadable(service),
  };
}

/// Runs [change], and gives back whether TMDB has taken it. If not, [toasts] says why,
/// but for a sign-in that has ended: the app says that by itself, on every screen.
Future<bool> tryTmdbChange(
  NfToasts toasts,
  AppLocalizations l10n,
  Future<void> Function() change,
) async {
  try {
    await change();
    return true;
  } on TrackerFailure catch (why) {
    if (why is! TrackerEnded) {
      toasts.show(NfToast(tmdbProblemText(l10n, why), kind: NfToastKind.error));
    }
    return false;
  }
}
