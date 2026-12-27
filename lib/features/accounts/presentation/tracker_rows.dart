import 'package:flutter/foundation.dart' show TargetPlatform;
import 'package:nightfall/nightfall.dart' show NfIcons;
import 'package:skystream/common/settings/settings.dart'
    show ActionRow, SettingsScope;
import 'package:skystream/common/tracking/tracker.dart'
    show SignInService, TitleAccount, Tracker, TrackerAccount;
import 'package:skystream/common/tracking/tracker_clients.dart'
    show
        aniListClientIdProvider,
        malClientIdProvider,
        simklClientIdProvider,
        tmdbAccountKeyProvider;
import 'package:skystream/common/tracking/tracker_sessions.dart'
    show trackerAccountProvider;
import 'package:skystream/common/tracking/trakt_providers.dart'
    show traktClientIdProvider, traktClientSecretProvider;
import 'package:skystream/features/accounts/presentation/connect_tracker.dart'
    show pressTracker;

/// Accounts: the sign-in at [service] (plan 6E §4).
///
/// It has no line until the app knows how that stands, so it never says "Not
/// connected" for a moment to somebody who is. A build without the service's id
/// can't sign anybody in, and has no such row.
ActionRow trackerRow(SignInService service) => ActionRow(
  id: 'accounts.${service.storedName}',
  icon: NfIcons.cloud,
  title: (l10n) => switch (service) {
    Tracker.trakt => l10n.accountTrakt,
    Tracker.simkl => l10n.accountSimkl,
    Tracker.myAnimeList => l10n.accountMyAnimeList,
    Tracker.aniList => l10n.accountAniList,
    TitleAccount.tmdb => l10n.tmdb,
  },
  opens: true,
  shownWhen: (scope) => _isIn(scope, service),
  line: (l10n, scope) => switch (scope.watch(trackerAccountProvider(service))) {
    TrackerAccount.unknown => null,
    TrackerAccount.notConnected => l10n.accountNotConnected,
    TrackerAccount.connected => l10n.accountConnected,
    TrackerAccount.ended => l10n.accountEnded,
    // There the desktop's keyring is what is locked.
    TrackerAccount.stuck when scope.platform == TargetPlatform.linux =>
      l10n.accountStuckKeyring,
    TrackerAccount.stuck => l10n.accountStuck,
  },
  onPressed: (context, _) => pressTracker(context, service),
);

/// Whether this build has what a sign-in at [service] needs.
bool _isIn(SettingsScope scope, SignInService service) => switch (service) {
  Tracker.trakt =>
    scope.watch(traktClientIdProvider).isNotEmpty &&
        scope.watch(traktClientSecretProvider).isNotEmpty,
  Tracker.simkl => scope.watch(simklClientIdProvider).isNotEmpty,
  Tracker.myAnimeList => scope.watch(malClientIdProvider).isNotEmpty,
  Tracker.aniList => scope.watch(aniListClientIdProvider).isNotEmpty,
  // Its key can go from Settings again, and a sign-in has to have its way out.
  TitleAccount.tmdb =>
    scope.watch(tmdbAccountKeyProvider).isNotEmpty ||
        switch (scope.watch(trackerAccountProvider(service))) {
          TrackerAccount.unknown || TrackerAccount.notConnected => false,
          TrackerAccount.connected ||
          TrackerAccount.stuck ||
          TrackerAccount.ended => true,
        },
};
