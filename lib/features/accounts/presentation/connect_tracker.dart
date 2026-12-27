import 'dart:async' show unawaited;

import 'package:flutter/widgets.dart' show BuildContext;
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderContainer, ProviderScope;
import 'package:nightfall/nightfall.dart'
    show
        FormFactor,
        NfAlert,
        NfAlertAction,
        NfAlertRole,
        NfToast,
        NfToastKind,
        NfToasts,
        confirmNf,
        showNfAlert;
import 'package:skystream/common/l10n/app_locale.dart' show appLocaleProvider;
import 'package:skystream/common/l10n/app_texts.dart' show textsIn;
import 'package:skystream/common/net/net_providers.dart'
    show dohSettingsProvider, skyDioProvider;
import 'package:skystream/common/tracking/tracker.dart'
    show SignInService, TitleAccount, Tracker, TrackerAccount, TrackerSession;
import 'package:skystream/common/tracking/tracker_clients.dart'
    show
        aniListAccountClientProvider,
        kMalRedirect,
        malClientProvider,
        simklClientProvider,
        tmdbAccountClientProvider;
import 'package:skystream/common/tracking/tracker_sessions.dart'
    show trackerSessionProvider;
import 'package:skystream/common/tracking/trakt_providers.dart'
    show traktClientProvider;
import 'package:skystream/features/accounts/application/accounts_providers.dart'
    show trackerReportsProvider;
import 'package:skystream/features/accounts/application/code_sign_in.dart';
import 'package:skystream/features/accounts/application/page_sign_in.dart';
import 'package:skystream/features/accounts/domain/sign_in_problem.dart';
import 'package:skystream/features/accounts/presentation/device_code_dialog.dart';
import 'package:skystream/features/accounts/presentation/service_page.dart'
    show servicePageProvider;
import 'package:skystream/features/accounts/presentation/sign_in_words.dart';
import 'package:skystream/l10n/generated/app_localizations.dart'
    show AppLocalizations;

/// What a press on [service]'s row does (plan 6E §4): it connects, or asks
/// whether to disconnect. A sign-in that the device's store holds back is asked
/// for once more first, for the press may come right after an unlock. One that
/// has ended, or stays held back, can be renewed or given up.
Future<void> pressTracker(BuildContext context, SignInService service) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final session = container.read(trackerSessionProvider(service));
  switch (session.account) {
    case TrackerAccount.connected:
      return _disconnect(context, container, service);
    case TrackerAccount.unknown || TrackerAccount.stuck:
      final toasts = NfToasts.of(context);
      final now = await session.look(pressed: true);
      if (now == TrackerAccount.connected) {
        return _sayConnected(container, toasts, service);
      }
      if (!context.mounted) return;
      return now == TrackerAccount.stuck || now == TrackerAccount.ended
          ? _renew(context, container, service, now)
          : _connect(context, container, service);
    case TrackerAccount.ended:
      return _renew(context, container, service, TrackerAccount.ended);
    case TrackerAccount.notConnected:
      return _connect(context, container, service);
  }
}

/// How many plays wait to be sent to [service]. TMDB is told of none.
Future<int> _waitingFor(ProviderContainer container, SignInService service) =>
    switch (service) {
      Tracker() => container.read(trackerReportsProvider).watchedFor(service),
      TitleAccount() => Future.value(0),
    };

/// Asks what becomes of a sign-in that is [now] of no use: another one, which
/// what waits is sent under, or none.
Future<void> _renew(
  BuildContext context,
  ProviderContainer container,
  SignInService service,
  TrackerAccount now,
) async {
  final waiting = await _waitingFor(container, service);
  if (!context.mounted) return;
  final again = await showNfAlert<bool>(
    context,
    builder: (context) {
      final l10n = AppLocalizations.of(context)!;
      return NfAlert(
        title: now == TrackerAccount.ended
            ? l10n.accountEndedTitle(service.title)
            : l10n.accountStuckTitle(service.title),
        body: [
          switch (service) {
            Tracker() => l10n.accountRenewBody(service.title),
            TitleAccount.tmdb => l10n.accountTmdbKeeps,
          },
          if (waiting > 0) l10n.accountRenewWaiting(waiting),
        ].join(' '),
        actions: [
          NfAlertAction(
            id: 'cancel',
            label: l10n.cancel,
            onPressed: () => NfAlert.close(context),
          ),
          NfAlertAction(
            id: 'disconnect',
            label: l10n.accountDisconnect,
            role: NfAlertRole.danger,
            onPressed: () => NfAlert.close(context, false),
          ),
          NfAlertAction(
            id: 'again',
            label: l10n.accountRenew,
            role: NfAlertRole.main,
            onPressed: () => NfAlert.close(context, true),
          ),
        ],
      );
    },
  );
  switch (again) {
    case null:
      return;
    case false:
      _signOut(container, service);
    case true:
      if (context.mounted) return _connect(context, container, service);
  }
}

Future<void> _connect(
  BuildContext context,
  ProviderContainer container,
  SignInService service,
) async {
  // The page that asked may be gone by the time somebody is signed in.
  final toasts = NfToasts.of(context);
  final session = container.read(trackerSessionProvider(service));
  final connected = await switch (service) {
    Tracker.trakt => showDeviceCodeDialog(
      context,
      service: service,
      begin: () => CodeSignIn(
        session: session,
        askForCode: (stop) =>
            container.read(traktClientProvider).deviceCode(cancelToken: stop),
        askForAnswer: (code, interval) => container
            .read(traktClientProvider)
            .codeAnswer(code, interval: interval),
      ),
    ),
    Tracker.simkl => showDeviceCodeDialog(
      context,
      service: service,
      begin: () => CodeSignIn(
        session: session,
        askForCode: (stop) =>
            container.read(simklClientProvider).deviceCode(cancelToken: stop),
        askForAnswer: (code, interval) => container
            .read(simklClientProvider)
            .codeAnswer(code, interval: interval),
      ),
    ),
    Tracker.myAnimeList => _onPage(
      context,
      container,
      service,
      session,
      () => malSignInPage(container.read(malClientProvider)),
    ),
    Tracker.aniList => _onPage(
      context,
      container,
      service,
      session,
      () => aniListSignInPage(container.read(aniListAccountClientProvider)),
    ),
    TitleAccount.tmdb => showDeviceCodeDialog(
      context,
      service: service,
      begin: () => CodeSignIn(
        session: session,
        askForCode: (stop) => container
            .read(tmdbAccountClientProvider)
            .signInPage(cancelToken: stop),
        askForAnswer: (code, _) =>
            container.read(tmdbAccountClientProvider).signInAnswer(code),
      ),
    ),
  };
  if (connected) _sayConnected(container, toasts, service);
}

void _sayConnected(
  ProviderContainer container,
  NfToasts toasts,
  SignInService service,
) => toasts.show(
  NfToast(
    textsIn(container.read(appLocaleProvider))
        .accountIsConnected(service.title),
    kind: NfToastKind.success,
  ),
);

/// Signs somebody in on [service]'s own page, over [context], as often as they
/// want to try. It gives back whether they are signed in now.
Future<bool> _onPage(
  BuildContext context,
  ProviderContainer container,
  SignInService service,
  TrackerSession session,
  SignInPage Function() begin,
) async {
  final tv = FormFactor.peek(context).isTv;
  while (true) {
    final (:connected, :problem) = await signInOnPage(
      session: session,
      begin: begin,
      reaches: (page) => serviceAnswers(container.read(skyDioProvider), page),
      show: (page) async => context.mounted
          ? await container.read(servicePageProvider)(
              context,
              service: service.title,
              page: page,
              // AniList is registered with the same address.
              redirect: kMalRedirect,
              tv: tv,
            )
          : null,
    );
    if (problem == null) return connected;
    if (!context.mounted) return false;
    final again = await _sayProblem(context, container, service, problem);
    if (!again || !context.mounted) return false;
  }
}

/// Says why nobody is signed in, and gives back whether to try again.
Future<bool> _sayProblem(
  BuildContext context,
  ProviderContainer container,
  SignInService service,
  SignInProblem problem,
) async {
  final again = await showNfAlert<bool>(
    context,
    builder: (context) {
      final l10n = AppLocalizations.of(context)!;
      return NfAlert(
        title: l10n.accountNotConnectedTitle(service.title),
        body: signInProblemText(
          l10n,
          service,
          problem,
          canTurnOnDns: !container.read(dohSettingsProvider).enabled,
        ),
        actions: [
          NfAlertAction(
            id: 'close',
            label: l10n.close,
            onPressed: () => NfAlert.close(context),
          ),
          if (problem != SignInProblem.wrongApp)
            NfAlertAction(
              id: 'retry',
              label: l10n.retry,
              role: NfAlertRole.main,
              onPressed: () => NfAlert.close(context, true),
            ),
        ],
      );
    },
  );
  return again ?? false;
}

Future<void> _disconnect(
  BuildContext context,
  ProviderContainer container,
  SignInService service,
) async {
  final waiting = await _waitingFor(container, service);
  if (!context.mounted) return;
  final l10n = AppLocalizations.of(context)!;
  final sure = await confirmNf(
    context,
    title: l10n.accountDisconnectAsk(service.title),
    body: [
      switch (service) {
        Tracker() => l10n.accountDisconnectBody(service.title),
        TitleAccount.tmdb => l10n.accountTmdbKeeps,
      },
      if (waiting > 0) l10n.accountDisconnectWaiting(waiting),
    ].join(' '),
    confirmLabel: l10n.accountDisconnect,
    danger: true,
  );
  if (sure) _signOut(container, service);
}

/// The row says so at once. A locked store can hold up the rest for half a
/// minute, and nobody waits for it.
void _signOut(ProviderContainer container, SignInService service) =>
    unawaited(container.read(trackerSessionProvider(service)).signOut());
