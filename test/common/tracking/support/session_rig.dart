// What the tests of the trackers' sessions share (plan 6E, task 6E-5b): the
// app's own sessions over a database in memory, a secure store of the device
// that refuses, stalls or is killed when the test says so, and a service that
// spends a renewal token the way Trakt does.
//
// Every token here is a plain word and a number, `token 1` and `renewal 1`, so
// that a failing test shows nothing that looks like a real one.
import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart'
    show
        AppDatabase,
        SecureKeys,
        SecureStore,
        TrackerEnded,
        TrackerRefused,
        TrackerSyncStore,
        TrackerTokens;
import 'package:skystream/common/tracking/kept_tracker_session.dart'
    show TrackerLink;
import 'package:skystream/common/tracking/tracker.dart';
import 'package:skystream/common/tracking/tracker_sessions.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;

/// The time in every case, until the case moves it.
final sessionStart = DateTime.utc(2026, 12, 22, 12);

/// The device's clock.
late DateTime now;

/// A case of the sessions: [body] under test(), on a clock of its own, with the
/// log empty and quiet.
void sessionTest(String description, Future<void> Function() body) =>
    test(description, () {
      now = sessionStart;
      final printing = debugPrint;
      debugPrint = (String? message, {int? wrapWidth}) {};
      addTearDown(() => debugPrint = printing);
      talker.cleanHistory();
      addTearDown(talker.cleanHistory);
      return withClock(Clock(() => now), body);
    });

/// The names a service's secrets lie under.
typedef SecretNames = ({String access, String? refresh, String? expiry});

const Map<SignInService, SecretNames> secretNames = {
  Tracker.trakt: (
    access: SecureKeys.traktAccessToken,
    refresh: SecureKeys.traktRefreshToken,
    expiry: SecureKeys.traktTokenExpiresAt,
  ),
  Tracker.simkl: (
    access: SecureKeys.simklAccessToken,
    refresh: SecureKeys.simklRefreshToken,
    expiry: SecureKeys.simklTokenExpiresAt,
  ),
  Tracker.myAnimeList: (
    access: SecureKeys.malAccessToken,
    refresh: SecureKeys.malRefreshToken,
    expiry: null,
  ),
  Tracker.aniList: (
    access: SecureKeys.anilistAccessToken,
    refresh: null,
    expiry: null,
  ),
  TitleAccount.tmdb: (
    access: SecureKeys.tmdbSession,
    refresh: null,
    expiry: null,
  ),
};

/// The device's secure store: [entries], and every call it was asked, which a
/// test may refuse, hold up, or let the app be killed in.
final class DeviceStore implements SecureStore {
  DeviceStore([Map<String, String> entries = const {}])
    : entries = {...entries};

  final Map<String, String> entries;

  /// Each call, `read`, `write` or `delete` with the name, as it came.
  final calls = <(String, String)>[];

  /// The names it refuses. [locked] refuses every one.
  final refused = <String>{};
  bool locked = false;

  /// How many more writes and deletions go through before the app is killed:
  /// the next one never ends, and nothing after it comes. Null for all.
  int? changesLeft;

  Completer<void>? _held;

  /// From now on each call waits, until [letGo].
  void hold() => _held = Completer<void>();
  void letGo() {
    _held?.complete();
    _held = null;
  }

  int get reads => calls.where((call) => call.$1 == 'read').length;

  /// What [tracker]'s names hold: token, renewal token, end.
  (String?, String?, String?) of(SignInService tracker) {
    final names = secretNames[tracker]!;
    return (
      entries[names.access],
      entries[names.refresh],
      entries[names.expiry],
    );
  }

  Future<void> _asked(String call, String name) async {
    calls.add((call, name));
    if (_held case final held?) await held.future;
    if (locked || refused.contains(name)) throw StateError('locked');
    final left = changesLeft;
    if (call == 'read' || left == null) return;
    if (left == 0) await Completer<void>().future;
    changesLeft = left - 1;
  }

  @override
  Future<String?> read(String key) async {
    await _asked('read', key);
    return entries[key];
  }

  @override
  Future<void> write(String key, String value) async {
    await _asked('write', key);
    entries[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    await _asked('delete', key);
    entries.remove(key);
  }
}

/// A service with one account. It takes the token it gave out last, and renews
/// once with each renewal token, which spends the token too.
final class StandInService {
  int _pairs = 0;

  /// The token it takes, and the renewal token it renews with.
  String? good;
  String? spendable;

  /// The renewal tokens it was asked with, the tokens of each request, whether
  /// or not it took them, and the tokens it was told to forget.
  final renewals = <String>[];
  final requests = <String>[];
  final forgotten = <String>[];

  /// What it answers every renewal with, instead of a pair. Null for a pair.
  Object? renewalFails;

  /// Whether its next pairs come without a renewal token of their own, or
  /// without a time.
  bool keepsRenewalToken = false;
  bool namesNoEnd = false;

  /// How long a token lasts.
  Duration life = const Duration(days: 1);

  Completer<void>? _held;

  /// From now on each renewal waits, until [letGo].
  void hold() => _held = Completer<void>();
  void letGo() {
    _held?.complete();
    _held = null;
  }

  /// A new pair, as a sign-in gives one: `token 1` with `renewal 1`, and so on.
  TrackerTokens issue() {
    final n = ++_pairs;
    good = 'token $n';
    if (!keepsRenewalToken || spendable == null) spendable = 'renewal $n';
    return TrackerTokens(
      access: 'token $n',
      refresh: keepsRenewalToken && n > 1 ? null : 'renewal $n',
      expiresAt: namesNoEnd ? null : clock.now().add(life),
    );
  }

  Future<TrackerTokens> renew(String refresh) async {
    renewals.add(refresh);
    if (_held case final held?) await held.future;
    if (renewalFails case final failure?) throw failure;
    if (refresh != spendable) throw const TrackerEnded();
    return issue();
  }

  Future<void> forget(TrackerAccess access) async =>
      forgotten.add(access.token);

  /// A request with [access], which gives back the token it was taken with.
  Future<String> take(TrackerAccess access) async {
    requests.add(access.token);
    if (access.token != good) throw const TrackerRefused();
    return access.token;
  }

  /// The id of its account, the tokens it was asked for that with, what each of
  /// those questions waits for, and what it answers them with instead. Null for
  /// nothing, and for the id.
  String owner = 'the one who is in';
  final questions = <String>[];
  Completer<void>? questionHeld;
  Object? questionFails;

  /// The id of the account that [access] is good for.
  Future<String> whose(TrackerAccess access) async {
    questions.add(access.token);
    final (answer, isGood) = (owner, access.token == good);
    await questionHeld?.future;
    if (questionFails case final failure?) throw failure;
    if (!isGood) throw const TrackerRefused();
    return answer;
  }
}

/// The app with its sessions, on one device over as many launches as a test
/// needs.
final class SessionRig {
  SessionRig._(this.device);

  final DeviceStore device;
  final AppDatabase db = AppDatabase.memory();
  final services = {
    for (final service in secretNames.keys) service: StandInService(),
  };

  /// The sign-outs the queue of waiting reports heard of, and what the hook
  /// does beside.
  final dropped = <SignInService>[];
  Future<void> Function()? onDrop;

  /// The sign-ins whose owner the sessions wanted to know, and what that hook
  /// does.
  final wanted = <SignInService>[];
  Future<void> Function(SignInService service)? onWanted;

  /// The app's version, which an update changes before [launch].
  String version = '3.0.0 +50';

  /// The secure store a launch makes over [device]: the device's own unless a
  /// test gives the app's.
  late SecureStore Function() secretsOver = () => device;

  late SecureStore secrets;
  late TrackerSyncStore marks;
  late TrackerSessions sessions;

  /// A device whose store holds [stored]. [marked] has a word for each service
  /// that has a mark, and [fromV2] says whether v2's import has left its record.
  /// Every mark without another date was renewed an hour ago.
  static Future<SessionRig> open({
    Map<String, String> stored = const {},
    Map<SignInService, String> marked = const {},
    bool fromV2 = false,
  }) async {
    final rig = SessionRig._(DeviceStore(stored));
    addTearDown(rig.db.close);
    if (fromV2) await rig.importedFromV2();
    final marks = TrackerSyncStore(rig.db);
    for (final MapEntry(key: tracker, :value) in marked.entries) {
      await marks.write(tracker.storedName, 'account', value);
      await marks.write(
        tracker.storedName,
        'renewed',
        msOf(now.subtract(const Duration(hours: 1))),
      );
    }
    await rig.launch();
    return rig;
  }

  /// One service signed in, as the last launch left it: `token 1`, which ends in
  /// [left], and `renewal 1`.
  /// Not [looked] for, it came from v2, and nobody knows of it yet.
  static Future<SessionRig> signedIn(
    SignInService tracker, {
    Duration left = const Duration(hours: 5),
    bool looked = true,
  }) async {
    final names = secretNames[tracker]!;
    final rig = await open(
      stored: {
        names.access: 'token 1',
        ?names.refresh: 'renewal 1',
        ?names.expiry: msOf(now.add(left)),
      },
      marked: {if (looked) tracker: 'connected'},
      fromV2: !looked,
    );
    rig.services[tracker]!.issue();
    return rig;
  }

  /// The record that v2's import leaves for the step with the secrets.
  Future<void> importedFromV2() => db.customStatement(
    'INSERT INTO import_checkpoints (step, version, state, read_count, '
    'written_count, skipped_count, pruned_count, verified, updated_at_ms, '
    "notes_json) VALUES ('secrets', 1, 'done', 0, 0, 0, 0, 1, 0, '[]')",
  );

  /// The app starts, or starts again: nothing it had in memory is left.
  Future<void> launch() async {
    secrets = secretsOver();
    marks = TrackerSyncStore(db);
    await marks.warm();
    TrackerLink link(SignInService tracker) {
      final names = secretNames[tracker]!;
      final service = services[tracker]!;
      return TrackerLink(
        accessName: names.access,
        refreshName: names.refresh,
        expiryName: names.expiry,
        renew: names.refresh == null ? null : service.renew,
        revoke: tracker == Tracker.aniList ? null : service.forget,
        fromOldApp: tracker == Tracker.simkl
            ? (access) => access.startsWith('old')
            : null,
      );
    }

    sessions = TrackerSessions(
      marks: marks,
      secrets: secrets,
      links: {for (final service in secretNames.keys) service: link(service)},
      appVersion: () async => version,
      dropReports: (tracker) async {
        dropped.add(tracker);
        await onDrop?.call();
      },
      askOwner: (tracker) async {
        wanted.add(tracker);
        await onWanted?.call(tracker);
      },
    );
  }

  /// What start-up asks when the round is due, and runs.
  TrackerUpkeep get upkeep =>
      TrackerUpkeep(sessions: sessions, secrets: secrets);

  /// The round, as start-up runs it.
  Future<void> round() => upkeep.run();

  TrackerSession of(SignInService tracker) => sessions.of(tracker);
  TrackerAccount account(SignInService tracker) => of(tracker).account;

  /// A request to [tracker]'s service, as the app sends it.
  Future<String> ask(SignInService tracker) =>
      of(tracker).call(services[tracker]!.take);

  /// Has [tracker]'s session learn its owner. What waits there without one is
  /// marked by [claim], at once and on the disk when there is none.
  Future<void> learn(
    SignInService tracker, {
    Future<bool> Function(String owner)? claim,
  }) => of(tracker)
      .learnOwner(services[tracker]!.whose, claim: claim ?? (_) async => true);

  /// The owner that the database keeps of [tracker]'s sign-in.
  Future<String?> keptOwner(SignInService tracker) =>
      TrackerSyncStore(db).read(tracker.storedName, 'owner');

  /// What the database keeps of [tracker]: the word, the date in milliseconds
  /// and the version.
  Future<(String?, String?, String?)> kept(SignInService tracker) async {
    final store = TrackerSyncStore(db);
    return (
      await store.read(tracker.storedName, 'account'),
      await store.read(tracker.storedName, 'renewed'),
      await store.read(tracker.storedName, 'ended-in'),
    );
  }
}

/// The type of what [work] fails with.
Future<Type> failureOf(Future<Object?> work) => work.then(
  (value) => fail('it should have failed, and gave a value'),
  onError: (Object error) => error.runtimeType,
);

/// [at] as the app keeps it.
String msOf(DateTime at) => '${at.millisecondsSinceEpoch}';
