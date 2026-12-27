/// The sign-ins at the trackers and at TMDB, one session a service for the whole app
/// (plan 6E, Rulings 6E-R1 to 6E-R4; batch 2, part B), and their round. `tracker.dart`
/// says what a session does, `kept_tracker_session.dart` how.
library;

import 'dart:async';

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_data/sky_data.dart'
    show AppSecrets, ProfileNames, SecureKeys, SecureStore, TrackerSyncStore;
import 'package:skystream/common/app_info/app_version.dart'
    show keptAppVersionProvider;
import 'package:skystream/common/data/data_providers.dart'
    show
        dataReadyProvider,
        openProfileIdProvider,
        secureStoreProvider,
        trackerSyncStoreProvider;
import 'package:skystream/common/tracking/kept_tracker_session.dart';
import 'package:skystream/common/tracking/tracker.dart';
import 'package:skystream/common/tracking/tracker_clients.dart';
import 'package:skystream/common/tracking/tracker_marks.dart';
import 'package:skystream/common/tracking/trakt_providers.dart'
    show traktClientProvider;
import 'package:skystream/core/logger/app_logger.dart' show talker;

part 'tracker_sessions.g.dart';

/// The sessions, and what is asked of all of them.
class TrackerSessions {
  /// Sessions whose marks lie in [marks] and whose tokens lie in [secrets], one for
  /// each of [links], which has each service's own. [appVersion] gives this build's
  /// version,
  /// [dropReports] forgets what waits to be sent to a service, and [askOwner] has
  /// one asked whose the sign-in there is.
  TrackerSessions({
    required TrackerSyncStore marks,
    required SecureStore secrets,
    required Map<SignInService, TrackerLink> links,
    required Future<String> Function() appVersion,
    required TrackerReportsDrop dropReports,
    required TrackerOwnerAsk askOwner,
  }) {
    final looking = TrackerLooking();
    for (final MapEntry(key: service, value: link) in links.entries) {
      _sessions[service] = KeptTrackerSession(
        service,
        link: link,
        marks: TrackerMarks(marks, service),
        secrets: secrets,
        looking: looking,
        appVersion: appVersion,
        dropReports: () => dropReports(service),
        askOwner: () => askOwner(service),
      );
    }
  }

  final Map<SignInService, KeptTrackerSession> _sessions = {};

  /// [service]'s session.
  TrackerSession of(SignInService service) => _sessions[service]!;

  /// Calls [changed] after a change at any of them, until the function it gives
  /// back is called.
  void Function() listen(void Function() changed) {
    final ends = [
      for (final session in _sessions.values) session.listen(changed),
    ];
    return () {
      for (final end in ends) {
        end();
      }
    };
  }

  /// The services whose sign-in has ended without anybody having been told.
  List<SignInService> get untold => [
    for (final session in _sessions.values)
      if (session.marks.readable && session.marks.account == TrackerMark.ended)
        session.service,
  ];

  /// Whether somebody is signed in at one of the trackers, after a look for v2's
  /// sign-ins where nobody has looked yet ([TrackerSession.look]). Null while
  /// nobody can say: the device's store doesn't answer, or the marks can't be
  /// read yet.
  Future<bool?> isAnybodySignedIn() async {
    var isKnown = true;
    for (final session in _sessions.values) {
      if (session.service is! Tracker) continue;
      switch (await session.look()) {
        case TrackerAccount.connected || TrackerAccount.stuck:
          return true;
        case TrackerAccount.unknown:
          isKnown = false;
        case TrackerAccount.notConnected || TrackerAccount.ended:
          break;
      }
    }
    return isKnown ? false : null;
  }

  /// Marks that somebody was told of [service]'s end: it is told once, also
  /// over restarts.
  void told(SignInService service) {
    if (!untold.contains(service)) return;
    unawaited(_sessions[service]!.marks.setAccount(TrackerMark.told));
  }

  /// The round (Rulings 6E-R2 and 6E-R3): looks for sign-ins from v2 where
  /// nobody has yet, then renews what wasn't renewed for a week and tries again
  /// what ended before the app was updated, one service after another, and has
  /// each asked whose a sign-in is that nobody knows the owner of. With
  /// nobody signed in it reads marks and no secret.
  Future<void> keepUp() async {
    for (final session in _sessions.values) {
      await session.look();
    }
    for (final session in _sessions.values) {
      try {
        await session.keepUp();
      } on Object catch (error) {
        talker.warning(
          '${session.service.title}: the sign-in could not be looked after '
          '(${error.runtimeType})',
        );
      }
    }
  }

  /// Nobody hears of a change any more.
  void close() {
    for (final session in _sessions.values) {
      session.close();
    }
  }
}

/// Forgets what waits to be sent to [service], when somebody signs out there.
typedef TrackerReportsDrop = Future<void> Function(SignInService service);

/// The hook of a sign-out for the reports that wait (Ruling 6E-R4).
/// `trackingOverrides()` in `lib/app` puts the accounts' queue here. Without it,
/// as in a test of the sessions, nothing waits.
@Riverpod(keepAlive: true)
TrackerReportsDrop trackerReportsDrop(Ref ref) => (_) async {};

/// Has [service] asked whose the sign-in there is ([TrackerSession.learnOwner]).
typedef TrackerOwnerAsk = Future<void> Function(SignInService service);

/// The hook of a new sign-in, and of the round for one without an owner (plan 6E,
/// task 6E-8). `trackingOverrides()` in `lib/app` puts the accounts' queue here:
/// it knows when a service wants quiet, and what waits there has to have an owner
/// before the sign-in keeps one. Without it nobody asks.
@Riverpod(keepAlive: true)
TrackerOwnerAsk trackerOwnerAsk(Ref ref) => (_) async {};

/// The app's sessions. New ones, with the stores, after a data layer that
/// failed was opened again.
@Riverpod(keepAlive: true)
TrackerSessions trackerSessions(Ref ref) {
  // Each person signs in for themselves.
  final id = ref.watch(openProfileIdProvider);
  String name(String name) => ProfileNames.own(id, name);
  final sessions = TrackerSessions(
    marks: ref.watch(trackerSyncStoreProvider),
    secrets: ref.watch(secureStoreProvider),
    links: {
      Tracker.trakt: TrackerLink(
        accessName: name(SecureKeys.traktAccessToken),
        refreshName: name(SecureKeys.traktRefreshToken),
        expiryName: name(SecureKeys.traktTokenExpiresAt),
        renew: (refresh) => ref.read(traktClientProvider).renew(refresh),
        revoke: (access) => ref.read(traktClientProvider).revoke(access.token),
      ),
      Tracker.simkl: TrackerLink(
        accessName: name(SecureKeys.simklAccessToken),
        refreshName: name(SecureKeys.simklRefreshToken),
        expiryName: name(SecureKeys.simklTokenExpiresAt),
        renew: (refresh) => ref.read(simklClientProvider).renew(refresh),
        // The old app has no address that forgets a session.
        revoke: (access) async {
          if (access.old) return;
          await ref.read(simklClientProvider).revoke(access.token);
        },
        // The new app's tokens start like this, also one that has lost its
        // renewal token; anything else came with the old app's PIN.
        fromOldApp: (access) => !access.startsWith('simkl_at_'),
      ),
      Tracker.myAnimeList: TrackerLink(
        accessName: name(SecureKeys.malAccessToken),
        refreshName: name(SecureKeys.malRefreshToken),
        renew: (refresh) => ref.read(malClientProvider).renew(refresh),
      ),
      Tracker.aniList: TrackerLink(
        accessName: name(SecureKeys.anilistAccessToken),
      ),
      // A session there has no end of its own.
      TitleAccount.tmdb: TrackerLink(
        accessName: name(SecureKeys.tmdbSession),
        revoke: (access) =>
            ref.read(tmdbAccountClientProvider).revoke(access.token),
      ),
    },
    appVersion: () => ref.read(keptAppVersionProvider.future),
    dropReports: (service) => ref.read(trackerReportsDropProvider)(service),
    askOwner: (service) => ref.read(trackerOwnerAskProvider)(service),
  );
  ref.onDispose(sessions.close);
  return sessions;
}

/// [service]'s session.
@Riverpod(keepAlive: true)
TrackerSession trackerSession(Ref ref, SignInService service) =>
    ref.watch(trackerSessionsProvider).of(service);

/// How [service]'s sign-in stands, for a row, a message or a dot: it reads
/// marks and never a secret. [TrackerAccount.unknown] until the data layer is
/// ready.
@Riverpod(keepAlive: true)
TrackerAccount trackerAccount(Ref ref, SignInService service) {
  final ready = ref.watch(dataReadyProvider);
  if (ready is! AsyncData<void> || ready.isLoading) {
    return TrackerAccount.unknown;
  }
  final session = ref.watch(trackerSessionProvider(service));
  ref.onDispose(session.listen(ref.invalidateSelf));
  return session.account;
}

/// The round that looks after the sign-ins every few hours (Ruling 6E-R3).
/// Start-up runs it, and not before the data layer is ready.
class TrackerUpkeep {
  TrackerUpkeep({
    required TrackerSessions sessions,
    required SecureStore secrets,
  }) : _sessions = sessions,
       _secrets = secrets;

  final TrackerSessions _sessions;
  final SecureStore _secrets;

  /// Whether the secure store still holds a sign-in that somebody has deleted, so
  /// that the first round had better come soon.
  bool get owesDeletion => switch (_secrets) {
    final AppSecrets secrets => secrets.owesDeletion,
    _ => false,
  };

  /// One round: lets the secure store take what lies in plain copies because it
  /// refused them (Ruling 6E-R5), then looks after each sign-in.
  Future<void> run() async {
    if (_secrets case final AppSecrets secrets) await secrets.settle();
    await _sessions.keepUp();
  }
}

@Riverpod(keepAlive: true)
TrackerUpkeep trackerUpkeep(Ref ref) => TrackerUpkeep(
  sessions: ref.watch(trackerSessionsProvider),
  secrets: ref.watch(secureStoreProvider),
);
