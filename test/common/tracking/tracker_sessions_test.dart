// The trackers' sessions (plan 6E, task 6E-5b; Rulings 6E-R1 to 6E-R4): who is
// signed in, one renewal at a time, what ends a sign-in, and every order in
// which a renewal, a sign-in, a sign-out, the device's store and the end of the
// app can meet. The service is a stand-in that spends a renewal token with each
// renewal, as Trakt does; what the real clients make of each answer is in
// tracker_answers_test.dart.
@Timeout(Duration(seconds: 60))
library;

import 'dart:async';

import 'package:dio/dio.dart' show CancelToken;
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart'
    show
        AppSecrets,
        MetadataCancelled,
        SecretCopies,
        TrackerBlocked,
        TrackerEnded,
        TrackerFailure,
        TrackerOffline,
        TrackerRateLimited,
        TrackerRefused,
        TrackerTokens,
        TrackerUnreadable,
        TrackerWrongApp;
import 'package:skystream/common/data/data_providers.dart'
    show dataReadyProvider;
import 'package:skystream/common/profiles/last_restore.dart' show LastRestore;
import 'package:skystream/common/tracking/tracker.dart';
import 'package:skystream/common/tracking/tracker_sessions.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;

import '../../app/support/test_preferences.dart';
import '../../support/kept_restore.dart';
import 'support/session_rig.dart';

const _trakt = Tracker.trakt;

/// Another person's sign-in.
TrackerTokens _another() => TrackerTokens(
  access: 'another token',
  refresh: 'another renewal',
  expiresAt: now.add(const Duration(days: 1)),
);

/// A device on which [tracker]'s sign-in, which would renew, has ended.
Future<SessionRig> _endedAt(Tracker tracker) async {
  final names = secretNames[tracker]!;
  final rig = await SessionRig.open(
    stored: {names.access: 'token 1', names.refresh!: 'renewal 1'},
    marked: {tracker: 'ended'},
  );
  rig.services[tracker]!.issue();
  return rig;
}

/// What makes an earlier sign-in's answers worthless.
final _changes = <Future<void> Function(TrackerSession)>[
  (session) => session.signOut(),
  (session) => session.connected(_another()),
];

void main() {
  group('a no to the question whose the sign-in is', () {
    Future<Type> learn(SessionRig rig, Tracker tracker) => failureOf(
      rig
          .of(tracker)
          .learnOwner(rig.services[tracker]!.whose, claim: (_) async => true),
    );

    sessionTest('costs one renewal, and the sign-in stays', () async {
      final rig = await SessionRig.signedIn(_trakt);
      final service = rig.services[_trakt]!
        ..questionFails = const TrackerRefused();
      expect(await learn(rig, _trakt), TrackerRefused);
      expect(service.questions, hasLength(2));
      expect(service.renewals, ['renewal 1']);
      expect(rig.account(_trakt), TrackerAccount.connected);
      expect(rig.of(_trakt).owner, isNull);
      expect(await rig.ask(_trakt), service.good);
    });

    for (final tracker in [Tracker.aniList, Tracker.simkl]) {
      sessionTest('ends no sign-in that nothing renews: ${tracker.title}, '
          'which ends with the next no to anything else', () async {
        final names = secretNames[tracker]!;
        final rig = await SessionRig.open(
          stored: {names.access: 'old one'},
          marked: {tracker: 'connected'},
        );
        final service = rig.services[tracker]!
          ..good = 'old one'
          ..questionFails = const TrackerRefused();
        expect(await learn(rig, tracker), TrackerUnreadable);
        expect(service.questions, ['old one']);
        expect(rig.account(tracker), TrackerAccount.connected);
        expect(await rig.ask(tracker), 'old one');
        service.good = null;
        expect(await failureOf(rig.ask(tracker)), TrackerEnded);
        expect(rig.account(tracker), TrackerAccount.ended);
      });
    }
  });

  group('one renewal at a time', () {
    sessionTest('ten calls at once renew once and go out with the new token, '
        'which is stored with its end and its date', () async {
      final rig = await SessionRig.signedIn(_trakt, left: Duration.zero);
      final service = rig.services[_trakt]!;
      final answers = await Future.wait([
        for (var i = 0; i < 10; i++) rig.ask(_trakt),
      ]);
      expect(answers, List.filled(10, 'token 2'));
      expect(service.renewals, ['renewal 1']);
      expect(service.requests, List.filled(10, 'token 2'));
      await pumpEventQueue();
      expect(rig.device.reads, 3, reason: 'one look at the pair for all ten');
      expect(rig.device.of(_trakt), (
        'token 2',
        'renewal 2',
        msOf(now.add(service.life)),
      ));
      expect(await rig.kept(_trakt), ('connected', msOf(now), null));
    });

    sessionTest('ten callers that all give up stop no renewal: the new pair is '
        'kept, and none of their requests goes out', () async {
      final rig = await SessionRig.signedIn(_trakt, left: Duration.zero);
      final service = rig.services[_trakt]!..hold();
      final cancels = [for (var i = 0; i < 10; i++) CancelToken()];
      final calls = [
        for (final cancel in cancels)
          failureOf(rig.of(_trakt).call(service.take, cancelToken: cancel)),
      ];
      await pumpEventQueue();
      expect(service.renewals, ['renewal 1']);
      for (final cancel in cancels) {
        cancel.cancel();
      }
      expect(
        await Future.wait(calls),
        List.filled(10, MetadataCancelled),
        reason: 'while the renewal still waits for its answer',
      );
      service.letGo();
      await pumpEventQueue();
      expect(service.requests, isEmpty);
      expect(rig.device.of(_trakt).$2, 'renewal 2');
      expect(await rig.ask(_trakt), 'token 2');
      expect(service.renewals, ['renewal 1']);
    });

    sessionTest(
      'a call that was given up before it began reads nothing',
      () async {
        final rig = await SessionRig.signedIn(_trakt);
        final cancel = CancelToken()..cancel();
        final call = rig
            .of(_trakt)
            .call(rig.services[_trakt]!.take, cancelToken: cancel);
        expect(await failureOf(call), MetadataCancelled);
        expect(rig.device.calls, isEmpty);
      },
    );

    sessionTest('calls refused together share one renewal, and one refused '
        'later takes the pair that came meanwhile', () async {
      final rig = await SessionRig.signedIn(_trakt);
      final service = rig.services[_trakt]!..good = null;
      final late = Completer<void>();
      final asked = <String>[];
      final slow = rig.of(_trakt).call((access) async {
        asked.add(access.token);
        if (access.token == 'token 1') {
          await late.future;
          throw const TrackerRefused();
        }
        return access.token;
      });
      final answers = await Future.wait([
        for (var i = 0; i < 3; i++) rig.ask(_trakt),
      ]);
      expect(answers, List.filled(3, 'token 2'));
      late.complete();
      expect(await slow, 'token 2');
      expect(asked, ['token 1', 'token 2']);
      expect(service.renewals, ['renewal 1']);
    });

    sessionTest(
      'a request goes out twice at most: refused with the renewed '
      'token too, its refusal is passed on, and the sign-in stands',
      () async {
        final rig = await SessionRig.signedIn(_trakt);
        final service = rig.services[_trakt]!;
        var sent = 0;
        final call = rig.of(_trakt).call<void>((_) async {
          sent++;
          throw const TrackerRefused();
        });
        expect(await failureOf(call), TrackerRefused);
        expect([sent, service.renewals.length], [2, 1]);
        expect(rig.account(_trakt), TrackerAccount.connected);
        expect(await rig.ask(_trakt), 'token 2');
      },
    );

    sessionTest('a token is renewed ten minutes before its end, and not a '
        'second sooner', () async {
      final rig = await SessionRig.signedIn(
        _trakt,
        left: const Duration(minutes: 10, seconds: 1),
      );
      expect(await rig.ask(_trakt), 'token 1');
      now = now.add(const Duration(seconds: 1));
      expect(await rig.ask(_trakt), 'token 2');
      expect(rig.services[_trakt]!.renewals, ['renewal 1']);
    });

    sessionTest('an early renewal without a pair is no reason to stop: the '
        'token goes out as long as it lasts, and not after its end', () async {
      for (final failure in const <TrackerFailure>[
        TrackerOffline(),
        TrackerRateLimited(),
        TrackerBlocked(),
        TrackerUnreadable(),
        TrackerWrongApp(),
      ]) {
        final what = failure.kind;
        final rig = await SessionRig.signedIn(
          _trakt,
          left: const Duration(minutes: 5),
        );
        final service = rig.services[_trakt]!..renewalFails = failure;
        expect(await rig.ask(_trakt), 'token 1', reason: what);
        now = now.add(const Duration(minutes: 5));
        expect(
          await failureOf(rig.ask(_trakt)),
          failure.runtimeType,
          reason: what,
        );
        expect(service.requests, ['token 1'], reason: what);
        expect(rig.account(_trakt), TrackerAccount.connected, reason: what);
        // The service is back.
        service.renewalFails = null;
        expect(await rig.ask(_trakt), 'token 2', reason: what);
      }
    });

    sessionTest('a new pair without a renewal token keeps the old one, and one '
        'without an end has none', () async {
      final rig = await SessionRig.signedIn(_trakt, left: Duration.zero);
      final service = rig.services[_trakt]!
        ..keepsRenewalToken = true
        ..namesNoEnd = true;
      expect(await rig.ask(_trakt), 'token 2');
      await pumpEventQueue();
      expect(rig.device.of(_trakt), ('token 2', 'renewal 1', null));
      service.good = null;
      expect(await rig.ask(_trakt), 'token 3');
      expect(service.renewals, ['renewal 1', 'renewal 1']);
    });

    sessionTest('a device clock a week ahead renews once and not before every '
        'call, and set right again it goes by what the service says', () async {
      final rig = await SessionRig.signedIn(_trakt);
      final service = rig.services[_trakt]!;
      now = now.add(const Duration(days: 7));
      expect(await rig.ask(_trakt), 'token 2');
      expect(await rig.ask(_trakt), 'token 2');
      expect(service.renewals, hasLength(1));
      now = now.subtract(const Duration(days: 7));
      expect(await rig.ask(_trakt), 'token 2');
      // A day later the token is over, whatever the device makes of its end.
      now = now.add(const Duration(days: 1));
      service.good = null;
      expect(await rig.ask(_trakt), 'token 3');
      expect(service.renewals, hasLength(2));
    });
  });

  group('the end of a sign-in', () {
    sessionTest('a refused token that nothing renews has ended, and stays in '
        'the store unused', () async {
      final rig = await SessionRig.signedIn(Tracker.aniList);
      final service = rig.services[Tracker.aniList]!..good = null;
      expect(await failureOf(rig.ask(Tracker.aniList)), TrackerEnded);
      expect(service.requests, ['token 1'], reason: 'sent once');
      expect(service.renewals, isEmpty);
      expect(rig.account(Tracker.aniList), TrackerAccount.ended);
      await pumpEventQueue();
      expect(rig.device.of(Tracker.aniList).$1, 'token 1');
      final (word, _, version) = await rig.kept(Tracker.aniList);
      expect([word, version], ['ended', '3.0.0 +50']);

      // Over a restart too, and without a look at the store.
      await rig.launch();
      rig.device.calls.clear();
      expect(await failureOf(rig.ask(Tracker.aniList)), TrackerEnded);
      expect(service.requests, hasLength(1));
      expect(rig.device.calls, isEmpty);
    });

    sessionTest("the renewal's own no ends it for every call that waits, and "
        'the pair stays', () async {
      final rig = await SessionRig.signedIn(_trakt, left: Duration.zero);
      rig.services[_trakt]!.spendable = 'spent elsewhere';
      final stored = rig.device.of(_trakt);
      final calls = await Future.wait([
        for (var i = 0; i < 3; i++) failureOf(rig.ask(_trakt)),
      ]);
      expect(calls, List.filled(3, TrackerEnded));
      expect(rig.services[_trakt]!.renewals, hasLength(1));
      expect(rig.account(_trakt), TrackerAccount.ended);
      await pumpEventQueue();
      expect(rig.device.of(_trakt), stored);
    });

    sessionTest(
      '"connected" with nothing in the store has ended, as on a phone '
      "set up from another one's backup",
      () async {
        for (final stored in [
          const <String, String>{},
          {
            secretNames[_trakt]!.access: ' \n',
            secretNames[_trakt]!.refresh!: '',
          },
        ]) {
          final rig = await SessionRig.open(
            stored: stored,
            marked: {_trakt: 'connected'},
          );
          expect(rig.account(_trakt), TrackerAccount.connected);
          expect(await failureOf(rig.ask(_trakt)), TrackerEnded);
          expect(rig.account(_trakt), TrackerAccount.ended);
          expect(rig.sessions.untold, [_trakt]);
          expect(rig.services[_trakt]!.requests, isEmpty);
        }
      },
    );

    sessionTest('a wrong id in one build, the right one in the next: signed in '
        'again by itself, and each build tries once', () async {
      final rig = await SessionRig.signedIn(_trakt, left: Duration.zero);
      final service = rig.services[_trakt]!
        ..renewalFails = const TrackerEnded();
      expect(await failureOf(rig.ask(_trakt)), TrackerEnded);
      rig.sessions.told(_trakt);
      await pumpEventQueue();
      await rig.round();
      await rig.launch();
      await rig.round();
      expect(service.renewals, hasLength(1), reason: 'not in the same build');

      // The next build is no better.
      rig.version = '3.0.1 +51';
      await rig.launch();
      await rig.round();
      await rig.round();
      expect(service.renewals, hasLength(2));
      final (word, _, version) = await rig.kept(_trakt);
      expect([word, version], ['told', '3.0.1 +51'], reason: 'told once');

      // The one after it is, but the service doesn't answer at first.
      rig.version = '3.0.2 +52';
      service.renewalFails = const TrackerOffline();
      await rig.launch();
      await rig.round();
      expect(rig.account(_trakt), TrackerAccount.ended);
      service.renewalFails = null;
      final heard = <TrackerAccount>[];
      rig.of(_trakt).listen(() => heard.add(rig.account(_trakt)));
      await rig.round();
      await pumpEventQueue();
      expect(heard, [TrackerAccount.connected]);
      expect(await rig.ask(_trakt), 'token 2');
      expect(await rig.kept(_trakt), ('connected', msOf(now), null));
    });
  });

  group("the device's store", () {
    sessionTest(
      'one that refuses the renewed pair: it is kept beside, the next '
      'launch uses it, and the round hands it over once the store takes it',
      () async {
        final preferences = await testPreferences();
        final rig = await SessionRig.signedIn(_trakt, left: Duration.zero);
        rig.secretsOver = () => AppSecrets(
          store: rig.device,
          copies: SecretCopies.among(preferences),
        );
        await rig.launch();
        final service = rig.services[_trakt]!..hold();
        final asked = rig.ask(_trakt);
        await pumpEventQueue();
        rig.device.locked = true;
        service.letGo();
        expect(await asked, 'token 2');
        await pumpEventQueue();
        expect(rig.device.of(_trakt).$2, 'renewal 1', reason: 'it was refused');

        await rig.launch();
        expect(await rig.ask(_trakt), 'token 2');
        expect(service.renewals, ['renewal 1']);

        rig.device.locked = false;
        await rig.launch();
        await rig.round();
        expect(rig.device.of(_trakt), (
          'token 2',
          'renewal 2',
          msOf(now.add(service.life)),
        ));
      },
    );

    sessionTest("one that won't hand out the token: stuck, not ended, asked "
        'again by each call, and well again when it does', () async {
      final rig = await SessionRig.signedIn(_trakt);
      final heard = <TrackerAccount>[];
      rig.of(_trakt).listen(() => heard.add(rig.account(_trakt)));
      rig.device.locked = true;
      expect(await failureOf(rig.ask(_trakt)), TrackerOffline);
      expect(await failureOf(rig.ask(_trakt)), TrackerOffline);
      expect(rig.device.reads, 2, reason: 'the first refusal is enough');
      expect(rig.services[_trakt]!.requests, isEmpty);
      expect((await rig.kept(_trakt)).$1, 'connected');
      expect(await rig.of(_trakt).look(pressed: true), TrackerAccount.stuck);
      expect(talker.history.map((entry) => entry.message), [
        'Trakt: the token could not be read (StateError)',
      ], reason: 'said once, until it is well again');
      rig.device.locked = false;
      expect(await rig.of(_trakt).look(), TrackerAccount.stuck);
      expect(
        await rig.of(_trakt).look(pressed: true),
        TrackerAccount.connected,
      );
      expect(await rig.ask(_trakt), 'token 1');
      expect(heard, [TrackerAccount.stuck, TrackerAccount.connected]);
    });

    sessionTest("one that refuses every call, as every Mac's does: v2's "
        'sign-ins lie in plain copies, and each is found, asked with, and over '
        'when the service says so', () async {
      final simkl = secretNames[Tracker.simkl]!;
      final mal = secretNames[Tracker.myAnimeList]!;
      final aniList = secretNames[Tracker.aniList]!;
      final preferences = await testPreferences();
      // Nobody is signed in at Trakt, which is looked at first, and Simkl's old
      // app gave no more than a token.
      for (final (name, value) in [
        (simkl.access, 'token 1'),
        (mal.access, 'token 1'),
        (mal.refresh!, 'renewal 1'),
        (aniList.access, 'token 1'),
      ]) {
        await preferences.setRaw(name, value);
      }
      final rig = await SessionRig.open(fromV2: true);
      rig.device.locked = true;
      rig.secretsOver = () => AppSecrets(
        store: rig.device,
        copies: SecretCopies.among(preferences),
      );
      for (final service in rig.services.values) {
        service.issue();
      }
      for (var i = 0; i < 2; i++) {
        await rig.launch();
        rig.device.calls.clear();
        await rig.round();
        await pumpEventQueue();
        expect(
          [for (final tracker in Tracker.values) rig.account(tracker)],
          [
            TrackerAccount.unknown,
            TrackerAccount.connected,
            TrackerAccount.connected,
            TrackerAccount.connected,
          ],
        );
        expect(await rig.ask(Tracker.simkl), 'token 1');
        expect(await rig.ask(Tracker.myAnimeList), 'token 2');
        expect(await rig.ask(Tracker.aniList), 'token 1');
        expect(
          rig.device.calls,
          isNot(contains(('read', simkl.access))),
          reason: 'the copy answers',
        );
      }
      expect(rig.services[Tracker.myAnimeList]!.renewals, ['renewal 1']);

      rig.services[Tracker.simkl]!.good = null;
      expect(await failureOf(rig.ask(Tracker.simkl)), TrackerEnded);
      expect(rig.sessions.untold, [Tracker.simkl]);
    });

    sessionTest('one that hands out the token and keeps back the rest: it is '
        'asked again once the token is refused', () async {
      final names = secretNames[_trakt]!;
      for (final opens in [true, false]) {
        final rig = await SessionRig.signedIn(_trakt, left: Duration.zero);
        final service = rig.services[_trakt]!;
        rig.device.refused.addAll([names.refresh!, names.expiry!]);
        expect(await rig.ask(_trakt), 'token 1');
        expect(rig.account(_trakt), TrackerAccount.connected);

        service.good = null;
        if (opens) {
          rig.device.refused.clear();
          expect(
            await Future.wait([for (var i = 0; i < 3; i++) rig.ask(_trakt)]),
            List.filled(3, 'token 2'),
          );
          expect(service.renewals, ['renewal 1']);
        } else {
          // The service refuses, and nobody has asked it for a new pair yet:
          // that is no end, and neither is it asked with the old one again.
          final stored = rig.device.of(_trakt);
          expect(
            await Future.wait([
              for (var i = 0; i < 3; i++) failureOf(rig.ask(_trakt)),
            ]),
            List.filled(3, TrackerOffline),
          );
          expect(await failureOf(rig.ask(_trakt)), TrackerOffline);
          final session = rig.of(_trakt);
          expect(await session.look(pressed: true), TrackerAccount.stuck);
          expect(service.requests, hasLength(4));
          expect(service.renewals, isEmpty);
          expect(rig.sessions.untold, isEmpty);
          expect(rig.device.of(_trakt), stored);

          rig.device.refused.clear();
          expect(await session.look(pressed: true), TrackerAccount.connected);
          expect(await rig.ask(_trakt), 'token 2');
          expect(service.renewals, ['renewal 1']);
        }
      }
    });

    sessionTest(
      "a sign-in of Simkl's old app has no renewal, whether or not the "
      "store says so: it ends by the service's word",
      () async {
        final names = secretNames[Tracker.simkl]!;
        final rig = await SessionRig.open(
          stored: {names.access: 'old 1'},
          marked: {Tracker.simkl: 'connected'},
        );
        rig.device.refused.add(names.refresh!);
        expect(await failureOf(rig.ask(Tracker.simkl)), TrackerEnded);
        expect(rig.account(Tracker.simkl), TrackerAccount.ended);
        await pumpEventQueue();
        rig.version = '3.0.1 +51';
        await rig.round();
        expect((await rig.kept(Tracker.simkl)).$3, '3.0.1 +51');
      },
    );

    sessionTest('an ended one is tried again after an update as soon as the '
        'store gives its renewal, however late that is', () async {
      final names = secretNames[_trakt]!;
      final rig = await _endedAt(_trakt);
      final service = rig.services[_trakt]!;
      rig.device.refused.add(names.refresh!);
      await rig.round();
      expect(service.renewals, isEmpty);
      expect((await rig.kept(_trakt)).$3, isNull);
      rig.device.refused.clear();
      await rig.round();
      expect(service.renewals, ['renewal 1']);
      expect(rig.account(_trakt), TrackerAccount.connected);
    });

    sessionTest('the app killed between any two writes of a renewed pair: the '
        'next launch finds one that still renews', () async {
      for (var written = 1; written <= 3; written++) {
        final rig = await SessionRig.signedIn(_trakt, left: Duration.zero);
        final names = secretNames[_trakt]!;
        rig.device.changesLeft = written;
        expect(await rig.ask(_trakt), 'token 2');
        await pumpEventQueue();
        expect(
          rig.device.calls.where((call) => call.$1 == 'write'),
          [
            ('write', names.refresh!),
            ('write', names.expiry!),
            ('write', names.access),
          ].take(written + 1),
        );
        rig.device.changesLeft = null;
        await rig.launch();
        final token = await rig.ask(_trakt);
        expect(token, written == 3 ? 'token 2' : 'token 3', reason: '$written');
      }
    });

    sessionTest(
      'the app killed while somebody else signs in: nobody is signed '
      "in then, and never one with the other, v2's unknown one neither",
      () async {
        for (final looked in [true, false]) {
          for (var written = 0; written <= 2; written++) {
            final rig = await SessionRig.signedIn(_trakt, looked: looked);
            rig.device.changesLeft = written;
            unawaited(rig.of(_trakt).connected(_another()));
            await pumpEventQueue();
            rig.device.changesLeft = null;
            await rig.launch();
            expect(rig.account(_trakt), TrackerAccount.notConnected);
            expect(await failureOf(rig.ask(_trakt)), TrackerRefused);
            expect(rig.services[_trakt]!.requests, isEmpty);
          }
        }
      },
    );

    sessionTest('the app killed while somebody signs in over an ended one: it '
        'stays ended, and is tried again with one renewal alone', () async {
      for (var written = 0; written <= 2; written++) {
        final rig = await _endedAt(_trakt);
        rig.device.changesLeft = written;
        unawaited(rig.of(_trakt).connected(_another()));
        await pumpEventQueue();
        rig.device.changesLeft = null;
        await rig.launch();
        expect(rig.account(_trakt), TrackerAccount.ended);
        expect(await failureOf(rig.ask(_trakt)), TrackerEnded);
        await rig.round();
        expect(rig.services[_trakt]!.requests, isEmpty);
        expect(rig.services[_trakt]!.renewals, [
          if (written == 0) 'renewal 1' else 'another renewal',
        ]);
      }
    });

    sessionTest('the app killed during a sign-out: nobody is signed in then, '
        'whatever is left in the store', () async {
      for (var deleted = 0; deleted <= 2; deleted++) {
        final rig = await SessionRig.signedIn(_trakt);
        rig.device.changesLeft = deleted;
        unawaited(rig.of(_trakt).signOut());
        await pumpEventQueue();
        rig.device.changesLeft = null;
        await rig.launch();
        expect(rig.account(_trakt), TrackerAccount.notConnected);
        expect(await failureOf(rig.ask(_trakt)), TrackerRefused);
      }
    });

    sessionTest('a sign-in is over on the disk before the store loses a name, '
        'at a sign-out and at a sign-in over it', () async {
      for (final (change, meanwhile) in [
        (
          (TrackerSession session) => session.signOut(),
          TrackerAccount.notConnected,
        ),
        (
          (TrackerSession session) => session.connected(_another()),
          TrackerAccount.unknown,
        ),
      ]) {
        final rig = await SessionRig.signedIn(_trakt);
        final disk = Completer<void>();
        final busy = rig.db.transaction(() => disk.future);
        await pumpEventQueue();
        final changed = change(rig.of(_trakt));
        await pumpEventQueue();
        expect(rig.account(_trakt), meanwhile);
        expect(rig.device.calls, isEmpty);
        disk.complete();
        await Future.wait([busy, changed]);
        expect(rig.device.calls, isNotEmpty);
      }
    });
  });

  group('signing out', () {
    sessionTest('during a renewal: the late pair goes nowhere, and the service '
        'is told to forget that one too', () async {
      final rig = await SessionRig.signedIn(_trakt, left: Duration.zero);
      final service = rig.services[_trakt]!..hold();
      final asked = failureOf(rig.ask(_trakt));
      await pumpEventQueue();
      await rig.of(_trakt).signOut();
      expect(rig.account(_trakt), TrackerAccount.notConnected);
      service.letGo();
      expect(await asked, TrackerRefused);
      await pumpEventQueue();
      expect(rig.account(_trakt), TrackerAccount.notConnected);
      expect(service.forgotten, ['token 1', 'token 2']);
      expect(service.requests, isEmpty);
      expect(rig.device.of(_trakt), (null, null, null));
      expect(await rig.kept(_trakt), ('left', null, null));
      expect(rig.dropped, [_trakt]);
    });

    sessionTest(
      'during a write of the renewed pair, whichever of the three it '
      'is: that write ends, no other follows, and then every name goes',
      () async {
        final names = secretNames[_trakt]!;
        final writes = [
          ('write', names.refresh!),
          ('write', names.expiry!),
          ('write', names.access),
        ];
        for (var done = 0; done < writes.length; done++) {
          final rig = await SessionRig.signedIn(_trakt, left: Duration.zero);
          final service = rig.services[_trakt]!..hold();
          final asked = rig.ask(_trakt);
          await pumpEventQueue();
          rig.device.hold();
          service.letGo();
          expect(await asked, 'token 2');
          await pumpEventQueue();
          for (var i = 0; i < done; i++) {
            rig.device
              ..letGo()
              ..hold();
            await pumpEventQueue();
          }
          final out = rig.of(_trakt).signOut();
          expect(rig.account(_trakt), TrackerAccount.notConnected);
          expect(service.forgotten, [
            'token 2',
          ], reason: 'the store is still busy');
          rig.device.letGo();
          await out;
          expect(rig.device.calls.where((call) => call.$1 != 'read'), [
            ...writes.take(done + 1),
            ('delete', names.access),
            ('delete', names.refresh!),
            ('delete', names.expiry!),
          ]);
          expect(rig.device.of(_trakt), (null, null, null));
          expect(await rig.kept(_trakt), ('left', null, null));
          await rig.launch();
          expect(rig.account(_trakt), TrackerAccount.notConnected);
        }
      },
    );

    sessionTest('at TMDB, whose session nothing renews: it is forgotten there, '
        'and on the device', () async {
      final rig = await SessionRig.signedIn(TitleAccount.tmdb);
      expect(await rig.ask(TitleAccount.tmdb), 'token 1');
      await rig.of(TitleAccount.tmdb).signOut();
      await pumpEventQueue();
      expect(rig.services[TitleAccount.tmdb]!.forgotten, ['token 1']);
      expect(rig.device.of(TitleAccount.tmdb), (null, null, null));
      expect(await rig.kept(TitleAccount.tmdb), ('left', null, null));
      expect(rig.dropped, [TitleAccount.tmdb]);
    });

    sessionTest(
      'not even in: a session that nobody wants is forgotten there, and '
      'whoever is signed in stays',
      () async {
        final rig = await SessionRig.signedIn(TitleAccount.tmdb);
        final service = rig.services[TitleAccount.tmdb]!;
        final unwanted = service.issue();
        rig.of(TitleAccount.tmdb).giveBack(unwanted);
        await pumpEventQueue();
        expect(service.forgotten, ['token 2']);
        expect(rig.account(TitleAccount.tmdb), TrackerAccount.connected);
        expect(rig.device.of(TitleAccount.tmdb).$1, 'token 1');
        // Nobody can end one there.
        rig.of(Tracker.aniList).giveBack(unwanted);
        expect(rig.account(Tracker.aniList), TrackerAccount.notConnected);
      },
    );

    sessionTest('during a sign-in: nobody is signed in, and the new session is '
        'forgotten at the service', () async {
      final rig = await SessionRig.open();
      final service = rig.services[_trakt]!;
      rig.device.hold();
      final into = rig.of(_trakt).connected(service.issue());
      await pumpEventQueue();
      final out = rig.of(_trakt).signOut();
      rig.device.letGo();
      await Future.wait([into, out]);
      expect(rig.account(_trakt), TrackerAccount.notConnected);
      expect(rig.device.of(_trakt), (null, null, null));
      expect(await rig.kept(_trakt), ('left', null, null));
      expect(service.forgotten, ['token 1']);
    });

    sessionTest(
      'during the look at the pair: what it finds is nobody\'s, and a '
      'store that refuses it makes nothing stuck',
      () async {
        for (final refuses in [false, true]) {
          final rig = await SessionRig.signedIn(_trakt);
          rig.device.hold();
          final asked = failureOf(rig.ask(_trakt));
          await pumpEventQueue();
          final out = rig.of(_trakt).signOut();
          rig.device.locked = refuses;
          rig.device.letGo();
          expect(await asked, TrackerRefused);
          await out;
          expect(rig.account(_trakt), TrackerAccount.notConnected);
          expect(rig.services[_trakt]!.requests, isEmpty);
        }
      },
    );

    sessionTest('by a listener, as the store hands out the pair after all: '
        'nothing is renewed', () async {
      final rig = await SessionRig.signedIn(_trakt, left: Duration.zero);
      final session = rig.of(_trakt);
      rig.device.locked = true;
      expect(await failureOf(rig.ask(_trakt)), TrackerOffline);
      final outs = <Future<void>>[];
      session.listen(() {
        if (session.account == TrackerAccount.connected) {
          outs.add(session.signOut());
        }
      });
      rig.device.locked = false;
      expect(await failureOf(rig.ask(_trakt)), TrackerRefused);
      expect(outs, hasLength(1));
      await outs.single;
      await pumpEventQueue();
      expect(rig.services[_trakt]!.renewals, isEmpty);
      expect(session.account, TrackerAccount.notConnected);
      expect(rig.device.of(_trakt), (null, null, null));
    });

    sessionTest(
      'with the store locked: signed out at once and after a restart, '
      'and the names go when the store lets them',
      () async {
        final preferences = await testPreferences();
        for (final asked in [false, true]) {
          final rig = await SessionRig.signedIn(_trakt);
          rig.secretsOver = () => AppSecrets(
            store: rig.device,
            copies: SecretCopies.among(preferences),
          );
          await rig.launch();
          if (asked) await rig.ask(_trakt);
          rig.device.locked = true;
          final out = rig.of(_trakt).signOut();
          expect(rig.account(_trakt), TrackerAccount.notConnected);
          await out;
          expect(
            rig.services[_trakt]!.forgotten,
            [if (asked) 'token 1'],
            reason:
                'a token that was asked for once is known without the store',
          );
          await rig.launch();
          expect(rig.account(_trakt), TrackerAccount.notConnected);
          expect(await failureOf(rig.ask(_trakt)), TrackerRefused);
          rig.device.locked = false;
          await rig.launch();
          expect(rig.upkeep.owesDeletion, isTrue);
          await rig.round();
          expect(rig.device.of(_trakt), (null, null, null));
          expect(rig.upkeep.owesDeletion, isFalse);
        }
      },
    );

    sessionTest(
      'the token for the service is read before it is deleted, and an '
      'ended sign-in has none to forget',
      () async {
        final rig = await SessionRig.signedIn(_trakt);
        await rig.of(_trakt).signOut();
        expect(rig.services[_trakt]!.forgotten, ['token 1']);
        expect(rig.device.of(_trakt), (null, null, null));

        final ended = await SessionRig.signedIn(Tracker.simkl);
        ended.services[Tracker.simkl]!
          ..good = null
          ..spendable = null;
        expect(await failureOf(ended.ask(Tracker.simkl)), TrackerEnded);
        ended.device.calls.clear();
        await ended.of(Tracker.simkl).signOut();
        expect(ended.services[Tracker.simkl]!.forgotten, isEmpty);
        expect(ended.device.reads, 0);
        expect(ended.device.of(Tracker.simkl), (null, null, null));
        expect(await ended.kept(Tracker.simkl), ('left', null, null));
      },
    );

    sessionTest(
      'neither the waiting reports nor a listener that fails can hold '
      'it up',
      () async {
        final rig = await SessionRig.signedIn(_trakt);
        final uncaught = <Object>[];
        final never = Completer<void>();
        addTearDown(never.complete);
        rig.onDrop = () => never.future;
        rig.of(_trakt).listen(() => throw StateError('a broken listener'));
        final heard = <int>[];
        rig.of(_trakt).listen(() => heard.add(rig.of(_trakt).signIn));
        runZonedGuarded(
          () => unawaited(rig.of(_trakt).signOut()),
          (error, _) => uncaught.add(error),
        );
        await pumpEventQueue();
        expect(rig.device.of(_trakt), (null, null, null));
        expect(rig.services[_trakt]!.forgotten, ['token 1']);
        expect(heard, [1]);
        expect(uncaught, [isStateError], reason: 'reported, and gone on from');

        final failing = await SessionRig.signedIn(_trakt);
        failing.onDrop = () async => throw StateError('no queue');
        await failing.of(_trakt).signOut();
        expect(failing.device.of(_trakt), (null, null, null));
      },
    );
  });

  group('signing in', () {
    sessionTest('stays with the undo of a backup, until somebody signs out '
        'again; one that was renewed goes with it', () async {
      keepRestore();
      addTearDown(LastRestore.forget);
      final rig = await SessionRig.signedIn(_trakt, left: Duration.zero);
      expect(await rig.ask(_trakt), 'token 2');
      expect(LastRestore.last.value!.signedIn, isEmpty);
      await rig.of(_trakt).connected(_another());
      expect(LastRestore.last.value!.signedIn, {secretNames[_trakt]!.access});
      await rig.of(_trakt).signOut();
      expect(LastRestore.last.value!.signedIn, isEmpty);
    });

    sessionTest('the tokens first and the mark after them; a name the new '
        'sign-in lacks goes', () async {
      final names = secretNames[Tracker.simkl]!;
      final rig = await SessionRig.open(
        stored: {
          names.access: 'token 1',
          names.refresh!: 'renewal 1',
          names.expiry!: msOf(now),
        },
        marked: {Tracker.simkl: 'ended'},
      );
      final session = rig.of(Tracker.simkl);
      final heard = <(int, TrackerAccount)>[];
      session.listen(() => heard.add((session.signIn, session.account)));
      rig.device.hold();
      final into = session.connected(const TrackerTokens(access: 'new token'));
      await pumpEventQueue();
      expect(session.account, TrackerAccount.ended);
      expect((await rig.kept(Tracker.simkl)).$1, 'ended');
      rig.device.letGo();
      await into;
      expect(rig.device.calls, [
        ('delete', names.refresh!),
        ('delete', names.expiry!),
        ('write', names.access),
      ]);
      expect(rig.device.of(Tracker.simkl), ('new token', null, null));
      expect(await rig.kept(Tracker.simkl), ('connected', msOf(now), null));
      expect(heard, [(1, TrackerAccount.ended), (1, TrackerAccount.connected)]);
    });

    sessionTest(
      'a call belongs to the sign-in it began under: another '
      "person's gets nothing of it, and is not renewed or ended by it",
      () async {
        final rig = await SessionRig.signedIn(_trakt);
        final service = rig.services[_trakt]!;
        final refused = Completer<void>();
        final sent = <String>[];
        final first = failureOf(
          rig.of(_trakt).call((access) async {
            sent.add(access.token);
            await refused.future;
            throw const TrackerRefused();
          }),
        );
        await pumpEventQueue();
        await rig.of(_trakt).connected(_another());
        refused.complete();
        expect(await first, TrackerRefused);
        expect(sent, ['token 1']);
        expect(service.renewals, isEmpty);
        expect(rig.account(_trakt), TrackerAccount.connected);
        expect(rig.device.of(_trakt).$1, 'another token');

        // The same while the call still waits for a renewal.
        final other = await SessionRig.signedIn(_trakt, left: Duration.zero);
        final slow = other.services[_trakt]!..hold();
        final waiting = failureOf(other.ask(_trakt));
        await pumpEventQueue();
        await other.of(_trakt).connected(_another());
        slow.letGo();
        expect(await waiting, TrackerRefused);
        await pumpEventQueue();
        expect(slow.requests, isEmpty);
        expect(slow.forgotten, [
          'token 2',
        ], reason: 'nobody holds the late pair');
        expect(other.device.of(_trakt).$1, 'another token');
        expect(other.account(_trakt), TrackerAccount.connected);
      },
    );

    sessionTest(
      'two sign-ins right after each other: the second one stays',
      () async {
        final rig = await SessionRig.open();
        final session = rig.of(_trakt);
        final first = session.connected(rig.services[_trakt]!.issue());
        final second = session.connected(_another());
        await Future.wait([first, second]);
        expect(rig.device.of(_trakt).$1, 'another token');
        expect(rig.device.of(_trakt).$2, 'another renewal');
        expect(session.account, TrackerAccount.connected);
        expect(session.signIn, 2);
      },
    );

    sessionTest("a sign-in the device can't keep fails, and nobody is signed "
        'in', () async {
      final rig = await SessionRig.signedIn(_trakt);
      rig.device.locked = true;
      final another = _another();
      expect(await failureOf(rig.of(_trakt).connected(another)), StateError);
      expect(rig.account(_trakt), TrackerAccount.notConnected);
      expect(await failureOf(rig.ask(_trakt)), TrackerRefused);
      expect(
        rig.services[_trakt]!.forgotten.single == another.access,
        isTrue,
        reason: 'the service would go on with it',
      );
      rig.device.locked = false;
      await rig.launch();
      expect(rig.account(_trakt), TrackerAccount.notConnected);
    });

    // What waits to be sent is let go where nobody is signed in.
    sessionTest('over another sign-in, nobody hears that somebody signed out, '
        "unless the device can't keep the new one", () async {
      for (final locked in [false, true]) {
        final rig = await SessionRig.signedIn(_trakt);
        final session = rig.of(_trakt);
        final heard = <TrackerAccount>[];
        session.listen(() => heard.add(session.account));
        rig.device.locked = locked;
        final into = session.connected(_another());
        if (locked) {
          expect(await failureOf(into), StateError);
        } else {
          await into;
        }
        expect(heard, [
          TrackerAccount.unknown,
          if (locked) TrackerAccount.notConnected else TrackerAccount.connected,
        ]);
      }
    });

    sessionTest(
      'twice at once over another sign-in, nobody hears that either',
      () async {
        final rig = await SessionRig.signedIn(_trakt);
        final session = rig.of(_trakt);
        final heard = <TrackerAccount>{};
        session.listen(() => heard.add(session.account));
        rig.device.hold();
        final both = [
          session.connected(_another()),
          session.connected(_another()),
        ];
        rig.device.letGo();
        await Future.wait(both);
        expect(heard, isNot(contains(TrackerAccount.notConnected)));
        expect(session.account, TrackerAccount.connected);
      },
    );

    sessionTest('signed out and in again before the store has caught up: the '
        'new tokens are the ones it holds', () async {
      final rig = await SessionRig.signedIn(_trakt);
      rig.device.hold();
      final out = rig.of(_trakt).signOut();
      final into = rig.of(_trakt).connected(_another());
      rig.device.letGo();
      await Future.wait([out, into]);
      expect(rig.device.of(_trakt).$1, 'another token');
      expect(rig.account(_trakt), TrackerAccount.connected);
      expect((await rig.kept(_trakt)).$1, 'connected');
    });
  });

  // An answer to an earlier sign-in changes nothing in the next one.
  group('signed out, or somebody else signed in, meanwhile', () {
    sessionTest(
      'a renewal that the service refuses then ends nothing',
      () async {
        for (final change in _changes) {
          final rig = await SessionRig.signedIn(_trakt, left: Duration.zero);
          final service = rig.services[_trakt]!
            ..hold()
            ..renewalFails = const TrackerEnded();
          final asked = failureOf(rig.ask(_trakt));
          await pumpEventQueue();
          await change(rig.of(_trakt));
          final account = rig.account(_trakt);
          final kept = await rig.kept(_trakt);
          service.letGo();
          expect(await asked, TrackerRefused);
          await pumpEventQueue();
          expect(rig.account(_trakt), account);
          expect(account, isNot(TrackerAccount.ended));
          expect(await rig.kept(_trakt), kept);
        }
      },
    );

    sessionTest('an ended one that the round was just reading is not tried '
        'again', () async {
      for (final change in _changes) {
        final rig = await _endedAt(_trakt);
        rig.device.hold();
        final round = rig.round();
        await pumpEventQueue();
        expect(rig.device.reads, 1);
        final changed = change(rig.of(_trakt));
        final account = rig.account(_trakt);
        rig.device.letGo();
        await Future.wait([round, changed]);
        await pumpEventQueue();
        expect(rig.services[_trakt]!.renewals, isEmpty);
        expect(
          rig.account(_trakt),
          account == TrackerAccount.ended ? TrackerAccount.connected : account,
        );
        expect(
          rig.device.of(_trakt).$1,
          account == TrackerAccount.ended ? 'another token' : null,
        );
      }
    });

    sessionTest('a pair that was just being read is not the new one, which is '
        'kept', () async {
      final rig = await SessionRig.signedIn(_trakt);
      rig.device.hold();
      final asked = failureOf(rig.ask(_trakt));
      await pumpEventQueue();
      final into = rig.of(_trakt).connected(_another());
      rig.device.letGo();
      expect(await asked, TrackerRefused);
      await into;
      expect(rig.device.of(_trakt).$1, 'another token');
      expect((await rig.kept(_trakt)).$1, 'connected');
      rig.services[_trakt]!.good = 'another token';
      expect(await rig.ask(_trakt), 'another token');
      expect(rig.services[_trakt]!.requests, ['another token']);
    });

    sessionTest('an answer is not given to whoever asked for it', () async {
      for (final change in _changes) {
        final rig = await SessionRig.signedIn(_trakt);
        final answer = Completer<String>();
        final asked = failureOf(rig.of(_trakt).call((_) => answer.future));
        await pumpEventQueue();
        await change(rig.of(_trakt));
        answer.complete('of the one before');
        expect(await asked, TrackerRefused);
      }
    });
  });

  group('not known yet', () {
    sessionTest('a new install has no mark and nobody signed in: no account, '
        'round or request reads a secret', () async {
      final rig = await SessionRig.open();
      for (var i = 0; i < 2; i++) {
        await rig.round();
        for (final tracker in Tracker.values) {
          expect(rig.account(tracker), TrackerAccount.notConnected);
          expect(await rig.of(tracker).look(), TrackerAccount.notConnected);
          expect(await failureOf(rig.ask(tracker)), TrackerRefused);
        }
        await rig.launch();
      }
      expect(rig.device.calls, isEmpty);
    });

    sessionTest('after an import from v2 each name is looked at once, by the '
        'first who needs it or by the round, and the look leaves a mark', () async {
      final rig = await SessionRig.open(
        stored: {
          for (final tracker in [
            _trakt,
            Tracker.simkl,
            Tracker.myAnimeList,
          ]) ...{
            secretNames[tracker]!.access: 'token 1',
            if (tracker != Tracker.simkl)
              secretNames[tracker]!.refresh!: 'renewal 1',
          },
        },
        fromV2: true,
      );
      for (final service in rig.services.values) {
        service.issue();
      }
      List<TrackerAccount> accounts() => [
        for (final tracker in Tracker.values) rig.account(tracker),
      ];
      expect(accounts(), List.filled(4, TrackerAccount.unknown));
      expect(rig.device.calls, isEmpty, reason: 'only a mark is read for it');

      // Home's row is the first who needs Trakt.
      expect(await rig.ask(_trakt), 'token 1');
      expect(accounts().skip(1), List.filled(3, TrackerAccount.unknown));

      // Nobody ever asks for the others: the round finds them, and renews what
      // can be renewed, since nobody knows when that was done last.
      await rig.round();
      expect(accounts(), [
        TrackerAccount.connected,
        TrackerAccount.connected,
        TrackerAccount.connected,
        TrackerAccount.notConnected,
      ]);
      expect(rig.services[Tracker.myAnimeList]!.renewals, ['renewal 1']);
      expect(rig.services[Tracker.simkl]!.renewals, isEmpty);
      await pumpEventQueue();

      await rig.launch();
      rig.device.calls.clear();
      expect(accounts().last, TrackerAccount.notConnected);
      expect(accounts().take(3), List.filled(3, TrackerAccount.connected));
      expect(rig.device.calls, isEmpty);
    });

    sessionTest(
      'whether anybody is signed in is known after a look for the '
      "sign-ins of v2, and not known while the store doesn't answer",
      () async {
        final found = await SessionRig.signedIn(Tracker.aniList, looked: false);
        expect(await found.sessions.isAnybodySignedIn(), isTrue);

        final nobody = await SessionRig.open(fromV2: true);
        expect(await nobody.sessions.isAnybodySignedIn(), isFalse);
        nobody.device.calls.clear();
        await pumpEventQueue();
        await nobody.launch();
        expect(await nobody.sessions.isAnybodySignedIn(), isFalse);
        expect(nobody.device.calls, isEmpty, reason: 'the marks say it');

        final locked = await SessionRig.signedIn(Tracker.simkl, looked: false);
        locked.device.locked = true;
        expect(await locked.sessions.isAnybodySignedIn(), isNull);
        locked.device.locked = false;
        await locked.launch();
        expect(await locked.sessions.isAnybodySignedIn(), isTrue);
      },
    );

    sessionTest(
      'TMDB is none of the trackers: v2 has left nothing of it to look '
      'for, and somebody signed in there alone keeps no plays anywhere',
      () async {
        final fromV2 = await SessionRig.open(fromV2: true);
        expect(fromV2.account(TitleAccount.tmdb), TrackerAccount.notConnected);

        final rig = await SessionRig.signedIn(TitleAccount.tmdb);
        expect(rig.account(TitleAccount.tmdb), TrackerAccount.connected);
        expect(await rig.sessions.isAnybodySignedIn(), isFalse);
      },
    );

    sessionTest('a store that refuses one name ends the looking for this '
        'launch, at every service; a press asks all the same', () async {
      final mal = secretNames[Tracker.myAnimeList]!;
      final rig = await SessionRig.open(
        stored: {
          for (final names in secretNames.values) names.access: 'token 1',
        },
        fromV2: true,
      );
      final simkl = ('read', secretNames[Tracker.simkl]!.access);
      rig.device.refused.add(simkl.$2);
      await rig.round();
      await rig.round();
      expect(await failureOf(rig.ask(Tracker.simkl)), TrackerOffline);
      expect(await failureOf(rig.ask(Tracker.myAnimeList)), TrackerOffline);
      expect(rig.account(_trakt), TrackerAccount.connected);
      for (final tracker in Tracker.values.skip(1)) {
        expect(rig.account(tracker), TrackerAccount.unknown);
      }
      expect(rig.device.calls.where((call) => call == simkl), hasLength(1));
      expect(rig.device.calls, isNot(contains(('read', mal.access))));

      expect(
        await rig.of(Tracker.simkl).look(pressed: true),
        TrackerAccount.unknown,
      );
      expect(
        await rig.of(Tracker.myAnimeList).look(pressed: true),
        TrackerAccount.connected,
      );

      // The next launch starts with those that nobody knows yet.
      rig.device.refused.clear();
      await rig.launch();
      await rig.round();
      for (final tracker in Tracker.values) {
        expect(rig.account(tracker), TrackerAccount.connected);
      }
    });

    sessionTest(
      'looks at several services at once ask the store one at a time, '
      'so a locked one is asked once',
      () async {
        final rig = await SessionRig.open(fromV2: true);
        rig.device
          ..locked = true
          ..hold();
        final looks = [
          for (final tracker in Tracker.values) rig.of(tracker).look(),
        ];
        await pumpEventQueue();
        expect(rig.device.calls, hasLength(1));
        rig.device.letGo();
        expect(
          await Future.wait(looks),
          List.filled(4, TrackerAccount.unknown),
        );
        expect(rig.device.calls, hasLength(1));
      },
    );

    sessionTest('a look that comes back after a sign-in, or after a sign-out, '
        'leaves no mark', () async {
      final rig = await SessionRig.open(fromV2: true);
      rig.device.hold();
      final look = rig.of(_trakt).look();
      final into = rig.of(_trakt).connected(_another());
      await pumpEventQueue();
      rig.device.letGo();
      await Future.wait([look, into]);
      expect(rig.account(_trakt), TrackerAccount.connected);
      expect((await rig.kept(_trakt)).$1, 'connected');

      final names = secretNames[Tracker.simkl]!;
      rig.device.entries[names.access] = 'token 1';
      rig.device.hold();
      final late = rig.of(Tracker.simkl).look();
      final out = rig.of(Tracker.simkl).signOut();
      await pumpEventQueue();
      rig.device.letGo();
      await Future.wait([late, out]);
      expect(rig.account(Tracker.simkl), TrackerAccount.notConnected);
    });
  });

  group('the round', () {
    sessionTest('renews what was not renewed for a week or has no date, by a '
        'clock that ran wrong either way, and nothing younger', () async {
      final rig = await SessionRig.signedIn(_trakt);
      final service = rig.services[_trakt]!;
      now = sessionStart.add(const Duration(days: 6, hours: 22));
      await rig.round();
      expect(service.renewals, isEmpty);
      now = sessionStart.add(const Duration(days: 6, hours: 23));
      await rig.round();
      expect(service.renewals, hasLength(1));
      await pumpEventQueue();
      expect((await rig.kept(_trakt)).$2, msOf(now));

      // The clock was a week and an hour ahead then, and is right now.
      now = now.subtract(const Duration(days: 6, hours: 23));
      await rig.round();
      expect(service.renewals, hasLength(1));
      now = now.subtract(const Duration(hours: 1));
      await rig.round();
      expect(service.renewals, hasLength(2));
      await pumpEventQueue();

      await rig.marks.write(_trakt.storedName, 'renewed', null);
      await rig.launch();
      await rig.round();
      expect(service.renewals, hasLength(3));
    });

    sessionTest("leaves alone what can't be renewed: AniList's sign-in and one "
        "of Simkl's old app", () async {
      final rig = await SessionRig.open(
        stored: {
          secretNames[Tracker.aniList]!.access: 'token 1',
          secretNames[Tracker.simkl]!.access: 'token 1',
        },
        marked: {Tracker.aniList: 'connected', Tracker.simkl: 'connected'},
      );
      now = now.add(const Duration(days: 30));
      await rig.round();
      for (final tracker in [Tracker.aniList, Tracker.simkl]) {
        expect(rig.services[tracker]!.renewals, isEmpty);
        expect(rig.account(tracker), TrackerAccount.connected);
      }
    });

    sessionTest('one service that fails, in whatever way, does not hold up the '
        'next', () async {
      for (final failure in [const TrackerOffline(), StateError('broken')]) {
        final names = secretNames[Tracker.myAnimeList]!;
        final rig = await SessionRig.signedIn(_trakt);
        rig.device.entries.addAll({
          names.access: 'token 1',
          names.refresh!: 'renewal 1',
        });
        await rig.marks.write('mal', 'account', 'connected');
        rig.services[Tracker.myAnimeList]!.issue();
        rig.services[_trakt]!.renewalFails = failure;
        now = now.add(const Duration(days: 8));
        await rig.round();
        expect(rig.services[_trakt]!.renewals, hasLength(1));
        expect(rig.services[Tracker.myAnimeList]!.renewals, hasLength(1));
        expect(rig.account(_trakt), TrackerAccount.connected);
      }
    });
  });

  group('whose it is', () {
    /// Trakt's sign-in with its owner known and kept, [ended] or not.
    Future<SessionRig> known({bool ended = false}) async {
      final rig = await SessionRig.signedIn(_trakt);
      await rig.learn(_trakt);
      if (ended) {
        await rig.marks.write(_trakt.storedName, 'account', 'ended');
        await rig.launch();
      }
      expect(await rig.keptOwner(_trakt), isNotNull);
      expect(rig.of(_trakt).owner, isNotNull);
      return rig;
    }

    /// Nobody knows it, now or after the next launch.
    Future<void> expectUnknown(SessionRig rig, String reason) async {
      expect(rig.of(_trakt).owner, isNull, reason: reason);
      expect(await rig.keptOwner(_trakt), isNull, reason: reason);
      await rig.launch();
      expect(rig.of(_trakt).owner, isNull, reason: reason);
    }

    sessionTest('a new sign-in has its service asked, and neither waits for '
        'what comes of that nor fails with it', () async {
      for (final hook in <Future<void> Function(SignInService)>[
        (_) => Completer<void>().future,
        (_) async => throw StateError('the hook'),
      ]) {
        final rig = await SessionRig.open();
        rig.onWanted = hook;
        await rig.of(_trakt).connected(_another());
        expect(rig.account(_trakt), TrackerAccount.connected);
        expect(rig.of(_trakt).owner, isNull);
        expect(rig.wanted, [_trakt]);
      }
    });

    sessionTest('it is there before what waits is marked as theirs, on the '
        'disk after that, and stays for a renewal, an end and the next launch, '
        'and not for a sign-out', () async {
      final rig = await SessionRig.signedIn(_trakt, left: Duration.zero);
      final service = rig.services[_trakt]!;
      final session = rig.of(_trakt);
      expect(session.owner, isNull);
      final claimed = <Object?>[];
      await rig.learn(
        _trakt,
        claim: (owner) async {
          claimed.addAll([owner, session.owner, await rig.keptOwner(_trakt)]);
          return true;
        },
      );
      expect(claimed, [service.owner, service.owner, null]);
      expect(service.questions, ['token 2'], reason: 'as every other request');
      expect(await rig.keptOwner(_trakt), service.owner);

      now = now.add(const Duration(days: 8));
      await rig.round();
      expect(service.renewals, hasLength(2));
      expect(session.owner, service.owner);
      service.renewalFails = const TrackerEnded();
      now = now.add(const Duration(days: 8));
      await rig.round();
      expect(session.account, TrackerAccount.ended);
      expect(session.owner, service.owner);
      await rig.launch();
      expect(rig.of(_trakt).owner, service.owner);
      expect(rig.wanted, isEmpty);

      await rig.of(_trakt).signOut();
      await expectUnknown(rig, 'signed out');
    });

    sessionTest('it holds for this launch alone when what waits could not be '
        'marked on the disk', () async {
      final rig = await SessionRig.signedIn(_trakt);
      await rig.learn(_trakt, claim: (_) async => false);
      expect(rig.of(_trakt).owner, rig.services[_trakt]!.owner);
      expect(await rig.keptOwner(_trakt), isNull);
      await rig.launch();
      expect(rig.of(_trakt).owner, isNull);
    });

    sessionTest('two who ask at once are one question', () async {
      final rig = await SessionRig.signedIn(_trakt);
      final service = rig.services[_trakt]!;
      final held = service.questionHeld = Completer<void>();
      final both = [rig.learn(_trakt), rig.learn(_trakt)];
      await pumpEventQueue();
      held.complete();
      await Future.wait(both);
      expect(service.questions, hasLength(1));
      expect(rig.of(_trakt).owner, service.owner);
    });

    sessionTest('signed out, or somebody else signed in, while the question is '
        'on its way: the answer is nobody\'s', () async {
      for (final change in _changes) {
        final rig = await SessionRig.signedIn(_trakt);
        final service = rig.services[_trakt]!;
        final held = service.questionHeld = Completer<void>();
        var claims = 0;
        final asked = failureOf(
          rig.learn(
            _trakt,
            claim: (_) async {
              claims++;
              return true;
            },
          ),
        );
        await pumpEventQueue();
        expect(service.questions, hasLength(1));
        await change(rig.of(_trakt));
        held.complete();
        expect(await asked, TrackerRefused);
        expect(claims, 0);
        await expectUnknown(rig, 'the answer came late');
      }
    });

    sessionTest(
      'signed out, or somebody else signed in, while what waits is '
      'marked, or while the disk still writes the owner: it is gone',
      () async {
        for (final change in _changes) {
          final rig = await SessionRig.signedIn(_trakt);
          final claimed = Completer<bool>();
          final learned = rig.learn(_trakt, claim: (_) => claimed.future);
          await pumpEventQueue();
          expect(rig.of(_trakt).owner, isNotNull);
          await change(rig.of(_trakt));
          claimed.complete(true);
          await learned;
          await expectUnknown(rig, 'the mark came late');
        }
        for (final change in _changes) {
          final rig = await SessionRig.signedIn(_trakt);
          final disk = Completer<void>();
          final busy = rig.db.transaction(() => disk.future);
          final learned = rig.learn(_trakt);
          await pumpEventQueue();
          expect(rig.of(_trakt).owner, isNotNull);
          final changed = change(rig.of(_trakt));
          await pumpEventQueue();
          disk.complete();
          await Future.wait([busy, learned, changed]);
          await expectUnknown(rig, 'the disk was busy');
        }
      },
    );

    sessionTest('the app killed while somebody else signs in, at any name, and '
        'over an ended sign-in too: no launch finds the last owner', () async {
      for (final ended in [false, true]) {
        for (var written = 0; written <= 3; written++) {
          final rig = await known(ended: ended);
          rig.device.changesLeft = written;
          unawaited(rig.of(_trakt).connected(_another()));
          await pumpEventQueue();
          rig.device.changesLeft = null;
          await expectUnknown(rig, 'after $written names, ended: $ended');
        }
      }
    });

    sessionTest(
      'killed between the marks, with the sign-in over and its owner '
      'still on the disk: nobody is found, and the next one begins without',
      () async {
        final rig = await known();
        await rig.marks.write(_trakt.storedName, 'account', 'none');
        await rig.launch();
        final session = rig.of(_trakt);
        expect(await rig.keptOwner(_trakt), isNotNull);
        expect(session.owner, isNull);
        await session.connected(_another());
        expect(session.account, TrackerAccount.connected);
        await expectUnknown(rig, 'somebody else is in');
      },
    );

    sessionTest('the last owner is off the disk before the store changes a '
        'name, over an ended sign-in too', () async {
      for (final change in _changes) {
        final rig = await known(ended: true);
        rig.device.calls.clear();
        final disk = Completer<void>();
        final busy = rig.db.transaction(() => disk.future);
        await pumpEventQueue();
        final changed = change(rig.of(_trakt));
        await pumpEventQueue();
        expect(rig.of(_trakt).owner, isNull);
        expect(rig.device.calls, isEmpty);
        disk.complete();
        await Future.wait([busy, changed]);
        expect(rig.device.calls, isNotEmpty);
      }
    });

    sessionTest('a disk that keeps the last owner lets nobody else in, until '
        'it gives way: the next launch would take them for that one', () async {
      final rig = await known();
      final before = rig.device.of(_trakt);
      await rig.db.customStatement(
        'CREATE TRIGGER held BEFORE DELETE ON tracker_sync '
        "WHEN OLD.key = 'owner' BEGIN SELECT RAISE(ABORT, 'held'); END",
      );
      final session = rig.of(_trakt);
      expect(await failureOf(session.connected(_another())), StateError);
      expect(session.account, TrackerAccount.notConnected);
      expect(session.owner, isNull);
      expect(rig.device.of(_trakt), before);

      await rig.db.customStatement('DROP TRIGGER held');
      await session.connected(_another());
      expect(session.account, TrackerAccount.connected);
      expect(rig.device.of(_trakt).$1, 'another token');
      await expectUnknown(rig, 'somebody else is in');
    });

    sessionTest('the round has it asked for where somebody is signed in and '
        'nobody knows it, with the pair it has renewed, and waits for no '
        'answer', () async {
      final rig = await SessionRig.open(
        stored: {
          for (final tracker in Tracker.values) ...{
            secretNames[tracker]!.access: 'token 1',
            ?secretNames[tracker]!.refresh: 'renewal 1',
          },
        },
        marked: {
          _trakt: 'connected',
          Tracker.simkl: 'none',
          Tracker.myAnimeList: 'told',
          Tracker.aniList: 'connected',
        },
      );
      for (final service in rig.services.values) {
        service.issue();
      }
      rig
        ..version = '3.0.1 +51'
        ..services[Tracker.myAnimeList]!.renewalFails = const TrackerEnded()
        ..onWanted = (_) => Completer<void>().future;
      now = now.add(const Duration(days: 8));
      await rig.round();
      expect(rig.wanted, [_trakt, Tracker.aniList]);
      expect(rig.services[_trakt]!.renewals, ['renewal 1']);

      rig.onWanted = rig.learn;
      await rig.round();
      await pumpEventQueue();
      expect(rig.services[_trakt]!.renewals, ['renewal 1']);
      expect(rig.services[_trakt]!.questions, ['token 2']);
      for (final tracker in [_trakt, Tracker.aniList]) {
        expect(await rig.keptOwner(tracker), rig.services[tracker]!.owner);
      }
      rig.wanted.clear();
      await rig.round();
      expect(rig.wanted, isEmpty);
    });
  });

  group('what the app sees', () {
    sessionTest('an account is unknown until the data layer is ready, follows '
        'its session, and reads no secret', () async {
      final rig = await SessionRig.signedIn(_trakt);
      final ready = Completer<void>();
      final container = ProviderContainer(
        overrides: [
          dataReadyProvider.overrideWith((ref) => ready.future),
          trackerSessionsProvider.overrideWithValue(rig.sessions),
        ],
      );
      addTearDown(container.dispose);
      final seen = <TrackerAccount>[];
      container.listen(
        trackerAccountProvider(_trakt),
        (_, next) => seen.add(next),
        fireImmediately: true,
      );
      await pumpEventQueue();
      expect(seen, [TrackerAccount.unknown]);
      ready.complete();
      await pumpEventQueue();
      expect(seen, [TrackerAccount.unknown, TrackerAccount.connected]);
      expect(rig.device.calls, isEmpty);

      await rig.of(_trakt).signOut();
      await pumpEventQueue();
      expect(seen.last, TrackerAccount.notConnected);
      await rig.of(_trakt).connected(_another());
      await pumpEventQueue();
      expect(seen.skip(2), [
        TrackerAccount.notConnected,
        TrackerAccount.connected,
      ]);
      expect(
        container.read(trackerSessionProvider(_trakt)),
        same(rig.of(_trakt)),
      );
    });

    sessionTest('an access never says its token', () async {
      final rig = await SessionRig.signedIn(_trakt);
      final said = await rig.of(_trakt).call((access) async => '$access');
      expect(said, 'TrackerAccess()');
      expect(const TrackerAccess('token 1', old: true).simkl.old, isTrue);
    });
  });
}
