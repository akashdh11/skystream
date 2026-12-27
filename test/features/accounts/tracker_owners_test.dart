/// What waits belongs to an account (plan 6E, task 6E-8): a report of what one
/// person watched reaches nobody else's history, whoever signs in next, and
/// however long it takes to learn who that is.
///
/// Person 1 and person 2 share the device. The queue, the teller and the clients
/// are the app's own, over sign-ins that a test changes. How the real sign-ins
/// keep an owner, with the app killed in between, is in
/// `test/common/tracking/tracker_sessions_test.dart` and
/// `test/app/tracking/tracker_owners_test.dart`.
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/common/tracking/tracker.dart';

import '../../support/test_logging.dart' show expectLogHoldsNone;
import 'support/anime_lists_stand_in.dart' show AnimeIds, Standing;
import 'support/reports_rig.dart';

const _trakt = Tracker.trakt;
const _simkl = Tracker.simkl;
const _mal = Tracker.myAnimeList;

/// The question whose Trakt's sign-in is.
const _who = Asked.traktOwner;

/// The entries of the show 'tt9' on both lists.
const AnimeIds _entries = (aniList: 2, mal: 1);

/// Both lists at episode [watched].
List<(Standing, int)> _listsAt(int watched) =>
    List.filled(2, (Standing.watching, watched));

/// What Trakt and Simkl are told of episode [number], seen to its end.
List<String> _seen(int number) => [
  'trakt stop 100 tt9 s1e$number',
  'simkl watched #9 s1e$number',
];

/// All that tells a service of a play.
const _tellings = [Asked.trakt, Asked.simkl, Asked.aniList, Asked.mal];

/// A case after which nobody's id has gone out or stands in the log.
void _ownersTest(String description, void Function(ReportsRig rig) body) =>
    reportsTest(description, (rig) {
      rig.services.lists.add(_entries, episodes: 25);
      body(rig);
      expect(rig.services.saidAnId, isFalse);
      expectLogHoldsNone([ownersHold]);
    });

extension on ReportsRig {
  void seen(int number) => watched(showOf(), episodeAt(1, number));

  void left(int number, double progress, {String session = ''}) =>
      stopped(showOf(), episodeAt(1, number), progress, session: session);

  void paused(int number, double progress) =>
      done(tracker.scrobblePause(showOf(), episodeAt(1, number), progress));

  /// Person 1 was signed in at every service, and each has ended that. They have
  /// seen episode 4 to its end since, and left 5 at 42 %.
  void leaveOnesReports() {
    signInAs(1);
    end();
    seen(4);
    left(5, 0.42);
    expect(waiting, [
      'watched tt9 s1e4: trakt simkl mal anilist',
      'stopped tt9 s1e5: trakt',
    ]);
    expect(services.told, isEmpty);
  }

  /// Whether any service was told of a play in [person]'s name.
  bool spokeAs(int person) =>
      _tellings.any((what) => services.askedAs.contains((person, what)));
}

void main() {
  for (final fromDisk in [false, true]) {
    group('a queue ${fromDisk ? 'read from the disk' : 'in memory'}:', () {
      void between(ReportsRig rig) {
        if (!fromDisk) return;
        rig
          ..launch()
          ..done(rig.reports.wake());
      }

      _ownersTest("what is somebody's goes to them, once, and nobody asks who "
          'they are again', (rig) {
        rig.leaveOnesReports();
        between(rig);
        // The sign-in works again, as after an update of the app.
        rig.signIn(Tracker.values);
        expect(
          rig.services.told,
          unorderedEquals([..._seen(4), 'trakt stop 42 tt9 s1e5']),
        );
        expect(rig.services.lists.entriesOf(_entries), _listsAt(4));
        expect(rig.waiting, isEmpty);
        for (final question in ownerAsked.values) {
          expect(rig.services.count(question), 1);
        }
      });

      _ownersTest("what is somebody else's loses the service, without a "
          'question, and goes when nobody is owed it any more', (rig) {
        rig.leaveOnesReports();
        between(rig);
        rig.signInAs(2, [_trakt]);
        expect(rig.waiting, ['watched tt9 s1e4: simkl mal anilist']);
        expect(rig.ownersOnDisk, [
          {
            for (final tracker in Tracker.values.skip(1))
              tracker.storedName: ownerOf(tracker, 1),
          },
        ]);
        rig.signInAs(2, Tracker.values.skip(1));
        expect(rig.waiting, isEmpty);
        expect(rig.disk, isNull);
        rig.wait(const Duration(days: 8));
        expect(rig.spokeAs(2), isFalse);
      });

      _ownersTest('while nobody knows who is signed in it waits, its week goes '
          'on, no refusal is counted, and what may go goes past it', (rig) {
        rig.leaveOnesReports();
        between(rig);
        rig.services.down.addAll(ownerAsked.values);
        rig
          ..signInAs(2)
          ..seen(6);
        const mark = 'watched tt9 s1e4: trakt simkl mal anilist';
        expect(rig.services.told, unorderedEquals(_seen(6)));
        expect(rig.services.lists.entriesOf(_entries), _listsAt(6));
        expect(rig.waiting, [mark, 'stopped tt9 s1e5: trakt']);

        void after(Duration time, List<String> waiting) {
          rig
            ..wait(time)
            ..done(rig.reports.wake());
          expect(rig.waiting, waiting);
          expect(rig.disk ?? '', isNot(contains('refusals')));
        }

        after(const Duration(hours: 1), [mark, 'stopped tt9 s1e5: trakt']);
        after(const Duration(minutes: 1), [mark]);
        after(const Duration(days: 6, hours: 22), [mark]);
        after(const Duration(hours: 1), []);
        expect(rig.services.told, hasLength(2));
      });

      for (final next in [1, 2]) {
        _ownersTest("what is nobody's is theirs who is signed in, as soon as "
            'they are known, and for good: then person $next signs in', (rig) {
          rig.services.down.addAll([_who, Asked.trakt]);
          rig
            ..signInAs(1, [_trakt])
            ..seen(4);
          expect(rig.ownersOnDisk, [null]);
          between(rig);
          rig.services.down.remove(_who);
          rig.round();
          expect(rig.ownersOnDisk, [
            {'trakt': ownerOf(_trakt, 1)},
          ]);
          expect(rig.services.told, isEmpty, reason: 'Trakt is still down');

          rig.end([_trakt]);
          between(rig);
          rig.services.down.clear();
          rig.signInAs(next, [_trakt]);
          expect(rig.services.told, [if (next == 1) _seen(4).first]);
          expect(rig.waiting, isEmpty);
          expect(rig.spokeAs(2), isFalse);
        });
      }

      _ownersTest("what is nobody's goes while nobody knows who is signed in, "
          'as ever', (rig) {
        rig.services.down.addAll([_who, Asked.trakt]);
        rig
          ..signInAs(1, [_trakt])
          ..seen(4);
        between(rig);
        rig.services.down.remove(Asked.trakt);
        rig.wait(const Duration(minutes: 1));
        expect(rig.services.told, [_seen(4).first]);
        expect(rig.sessions[_trakt]!.owner, isNull);
        expect(rig.disk, isNull);
      });
    });
  }

  group('a week without a network, and no sign-in is left after it:', () {
    void oneWatches(ReportsRig rig) {
      rig.signInAs(1);
      rig.services.cut.addAll([Asked.lookup, ..._tellings]);
      rig
        ..seen(1)
        ..wait(const Duration(days: 2))
        ..seen(2)
        ..end()
        ..seen(3);
      rig.services.cut.clear();
      expect(rig.services.told, isEmpty);
      expect(rig.waiting, hasLength(3));
    }

    _ownersTest('nothing of it reaches the next one, and what they watch '
        'does', (rig) {
      oneWatches(rig);
      rig
        ..signInAs(2)
        ..seen(9);
      expect(rig.services.told, unorderedEquals(_seen(9)));
      expect(rig.services.lists.entriesOf(_entries), _listsAt(9));
      expect(rig.waiting, isEmpty);
    });

    _ownersTest('all of it arrives, once, when the same one signs in again', (
      rig,
    ) {
      oneWatches(rig);
      rig
        ..signInAs(1)
        ..wait(const Duration(days: 1));
      expect(
        rig.services.told,
        unorderedEquals([
          for (final number in [1, 2, 3]) ..._seen(number),
        ]),
      );
      expect(rig.services.lists.entriesOf(_entries), _listsAt(3));
      expect(rig.waiting, isEmpty);
    });
  });

  group('who has signed in is not known at once:', () {
    for (final next in [1, 2]) {
      /// What waited for Trakt has gone to person 1, or to nobody.
      void expectSettled(ReportsRig rig) {
        expect(rig.services.told, [
          if (next == 1) ...[_seen(4).first, 'trakt stop 42 tt9 s1e5'],
        ]);
        expect(rig.waiting, ['watched tt9 s1e4: simkl mal anilist']);
        expect(rig.spokeAs(2), isFalse);
        expect(rig.sessions[_trakt]!.keptOwner, ownerOf(_trakt, next));
      }

      for (final (what, failing) in [
        ('there is no network', (TrackerServices services) => services.cut),
        ('the service is down', (TrackerServices services) => services.down),
      ]) {
        _ownersTest('$what, and it is asked again when a report would be: '
            'person $next', (rig) {
          rig.leaveOnesReports();
          final before = rig.services.count(_who);
          failing(rig.services).add(_who);
          rig.signInAs(next, [_trakt]);
          rig.wait(const Duration(seconds: 29));
          expect(rig.services.count(_who), before + 1);
          failing(rig.services).clear();
          rig.wait(const Duration(seconds: 1));
          expect(rig.services.count(_who), before + 2);
          expectSettled(rig);
        });
      }

      _ownersTest('the network returns, and it is asked at once: person '
          '$next', (rig) {
        rig.leaveOnesReports();
        rig.services.cut.add(_who);
        rig.signInAs(next, [_trakt]);
        rig.services.cut.clear();
        rig.online();
        expectSettled(rig);
      });

      _ownersTest('the service wants quiet, and nobody asks it anything until '
          'that is over: person $next', (rig) {
        rig.leaveOnesReports();
        rig.services.reply(
          _who,
          status: 429,
          headers: {
            'retry-after': ['600'],
          },
        );
        rig.signInAs(next, [_trakt]);
        final before = rig.services.asked.length;
        rig
          ..signInAs(next, [_trakt])
          ..round()
          ..wait(const Duration(minutes: 9, seconds: 59));
        expect(rig.services.asked, hasLength(before));
        rig.wait(const Duration(seconds: 1));
        expect(rig.services.asked[before], _who, reason: 'before any report');
        expectSettled(rig);
      });

      _ownersTest('nobody can read the answer, and it is asked again in the '
          'next round, not with each report: person $next', (rig) {
        rig.leaveOnesReports();
        final id = int.parse('${ownersHold}9');
        for (final user in <Object>[
          'a name',
          {
            'ids': {'slug': 'a name', 'uuid': id},
          },
        ]) {
          rig.services.reply(_who, status: 200, body: {'user': user});
        }
        rig.signInAs(next, [_trakt]);
        final before = rig.services.count(_who);
        rig
          ..seen(6)
          ..wait(const Duration(hours: 6))
          ..seen(7)
          ..online();
        expect(rig.services.count(_who), before);
        rig
          ..round()
          ..wait(const Duration(hours: 6));
        expect(rig.services.count(_who), before + 1);
        expect(rig.services.told, [_seen(6).first, _seen(7).first]);
        rig.round();
        expect(rig.services.count(_who), before + 2);
        expect(rig.services.told.skip(2), [if (next == 1) _seen(4).first]);
        expect(rig.sessions[_trakt]!.keptOwner, ownerOf(_trakt, next));
      });
    }

    _ownersTest(
      'nobody can read the answer, and the next round gets none: it is '
      'asked again when a report would be',
      (rig) {
        rig.leaveOnesReports();
        rig.services.reply(_who, status: 200, body: {'user': 'a name'});
        rig.signInAs(1, [_trakt]);
        rig.services.down.add(_who);
        rig.round();
        rig.services.down.clear();
        final before = rig.services.count(_who);
        rig.wait(const Duration(seconds: 30));
        expect(rig.services.count(_who), before + 1);
        expect(rig.services.told, hasLength(2));
      },
    );

    _ownersTest('one service does not say it, and the other hears everything', (
      rig,
    ) {
      rig.leaveOnesReports();
      rig.services.down.add(_who);
      rig
        ..signInAs(1, [_trakt, _simkl])
        ..seen(6);
      expect(rig.services.told, unorderedEquals([_seen(4).last, ..._seen(6)]));
      expect(rig.waiting, [
        'watched tt9 s1e4: trakt mal anilist',
        'stopped tt9 s1e5: trakt',
        'watched tt9 s1e6: mal anilist',
      ]);
    });

    _ownersTest('two who ask at once are one question', (rig) {
      rig.leaveOnesReports();
      final before = rig.services.count(_who);
      final held = rig.services.hold(_who);
      rig.signInAs(1, [_trakt]);
      rig.reports
        ..learnOwner(_trakt).ignore()
        ..wake().ignore();
      rig.settle();
      expect(held.hasArrived, isTrue);
      held.letGo();
      rig.settle();
      expect(rig.services.count(_who), before + 1);
      expect(rig.services.told, hasLength(2));
    });

    _ownersTest('a no to that question alone ends no sign-in', (rig) {
      for (final question in ownerAsked.values) {
        rig.services.reply(question, status: 403);
      }
      rig.signInAs(1);
      // Nothing renews a sign-in of Simkl's old app.
      rig.sessions[_simkl]!.old = true;
      rig.services.reply(Asked.simklOwner, status: 401);
      rig.signInAs(1, [_simkl]);
      for (final session in rig.sessions.values) {
        expect(session.account, TrackerAccount.connected);
        expect(session.owner, isNull);
      }
      rig.round();
      for (final MapEntry(key: tracker, value: session)
          in rig.sessions.entries) {
        expect(session.owner, ownerOf(tracker, 1));
      }
    });
  });

  group('somebody else signs in', () {
    for (final isFirst in [true, false]) {
      _ownersTest('while the question for the one before is on its way, whose '
          'answer comes ${isFirst ? 'first' : 'last'}', (rig) {
        rig.leaveOnesReports();
        final ones = rig.services.hold(_who);
        rig.signInAs(1, [_trakt]);
        final twos = rig.services.hold(_who);
        rig.signInAs(2, [_trakt]);
        expect([ones.hasArrived, twos.hasArrived], [true, true]);
        final session = rig.sessions[_trakt]!;
        (isFirst ? ones : twos).letGo();
        rig.settle();
        expect(session.owner, isFirst ? isNull : ownerOf(_trakt, 2));
        (isFirst ? twos : ones).letGo();
        rig.settle();
        expect(session.owner, ownerOf(_trakt, 2));
        expect(session.keptOwner, session.owner);
        expect(rig.waiting, ['watched tt9 s1e4: simkl mal anilist']);
        expect(rig.services.told, isEmpty);
      });
    }

    _ownersTest('after a sign-out, with that question still on its way', (rig) {
      rig.leaveOnesReports();
      final ones = rig.services.hold(_who);
      rig
        ..signInAs(1, [_trakt])
        ..signOut(_trakt)
        ..signInAs(2, [_trakt]);
      ones.letGo();
      rig
        ..settle()
        ..seen(6);
      expect(rig.sessions[_trakt]!.keptOwner, ownerOf(_trakt, 2));
      expect(rig.services.told, [_seen(6).first]);
    });

    _ownersTest('while what the one before did waits for its turn: none of it '
        'goes out, queued or not', (rig) {
      rig.signInAs(1, [_trakt]);
      final held = rig.services.hold(Asked.trakt);
      rig.tracker.scrobbleStart(showOf(), episodeAt(1, 8), 0.1).ignore();
      rig.settle();
      expect(held.hasArrived, isTrue);
      rig.seen(4);
      rig.tracker.scrobblePause(showOf(), episodeAt(1, 8), 0.2).ignore();
      rig.services.down.add(_who);
      rig.signInAs(2, [_trakt]);
      held.letGo();
      rig.settle();
      expect(rig.services.told, ['trakt start 10 tt9 s1e8']);
      expect(rig.waiting, ['watched tt9 s1e4: trakt']);
      expect(rig.spokeAs(2), isFalse);
      rig.services.down.clear();
      rig.round();
      expect(rig.waiting, isEmpty);
      expect(rig.spokeAs(2), isFalse);
    });

    _ownersTest('while a title of the one before is looked up', (rig) {
      rig.signInAs(1, [_mal]);
      final held = rig.services.hold(Asked.lookup);
      rig.seen(4);
      expect(held.hasArrived, isTrue);
      rig.services.down.add(Asked.malOwner);
      rig.signInAs(2, [_mal]);
      held.letGo();
      rig.settle();
      expect(rig.waiting, ['watched tt9 s1e4: mal']);
      expect(rig.spokeAs(2), isFalse);
    });

    _ownersTest('before the queue was ever read: what lies there without an '
        'owner is still the first one\'s', (rig) {
      rig.services.down.addAll([_who, Asked.trakt]);
      rig
        ..signInAs(1, [_trakt])
        ..seen(4)
        ..diskFails = true
        ..launch();
      rig.services.down.clear();
      rig.round();
      final session = rig.sessions[_trakt]!;
      expect(session.owner, ownerOf(_trakt, 1));
      expect(session.keptOwner, isNull, reason: 'the queue could not have it');
      rig
        ..signInAs(2, [_trakt])
        ..diskFails = false
        ..done(rig.reports.wake());
      expect(rig.spokeAs(2), isFalse);
      expect(rig.waiting, isEmpty);
    });
  });

  group('the same one signs in again', () {
    _ownersTest('while a report is on its way: Trakt counts it once', (rig) {
      rig.signInAs(1, [_trakt]);
      final held = rig.services.hold(Asked.trakt);
      rig
        ..seen(4)
        ..signInAs(1, [_trakt]);
      held.letGo();
      rig
        ..settle()
        ..wait(const Duration(days: 1));
      expect(rig.services.told, [_seen(4).first]);
      expect(rig.waiting, isEmpty);
    });

    // Trakt keeps the place it heard of last.
    for (final isLive in [true, false]) {
      _ownersTest('and goes on from a later place before anybody knows it is '
          'them, ${isLive ? 'which was a pause' : 'and stops there'}: the '
          'older place stays away', (rig) {
        rig
          ..signInAs(1, [_trakt])
          ..end([_trakt])
          ..left(5, 0.3)
          ..left(6, 0.9)
          ..wait(const Duration(minutes: 5));
        rig.services.down.add(_who);
        rig.signInAs(1, [_trakt]);
        for (final number in [5, 6]) {
          isLive
              ? rig.paused(number, 0.95)
              : rig.left(number, 0.95, session: 'the next viewing');
        }
        final word = isLive ? 'pause' : 'stop';
        final heard = [
          for (final number in [5, 6]) 'trakt $word 95 tt9 s1e$number',
        ];
        expect(rig.services.told, heard);
        expect(rig.waiting, hasLength(2));
        rig.services.down.clear();
        rig.round();
        expect(rig.services.told, [
          ...heard,
          // One near the end is a play, and a pause takes that place all the
          // same, as it does everywhere.
          if (!isLive) 'trakt stop 90 tt9 s1e6',
        ]);
        expect(rig.waiting, isEmpty);
      });
    }

    _ownersTest('after somebody else, who was never known, went past the same '
        'place: theirs still arrives', (rig) {
      rig
        ..signInAs(1, [_trakt])
        ..end([_trakt])
        ..left(5, 0.3)
        ..wait(const Duration(minutes: 5));
      rig.services.down.add(_who);
      rig
        ..signInAs(2, [_trakt])
        ..paused(5, 0.6)
        ..end([_trakt]);
      rig.services.down.clear();
      rig.signInAs(1, [_trakt]);
      expect(rig.services.told, [
        'trakt pause 60 tt9 s1e5',
        'trakt stop 30 tt9 s1e5',
      ]);
    });
  });

  group('on the disk', () {
    _ownersTest('an owner stands for each service a report is still owed to, '
        'and only there', (rig) {
      rig.signInAs(1, [_trakt, _simkl]);
      rig.services.down.add(Asked.simkl);
      rig.seen(4);
      expect(rig.ownersOnDisk, [
        {'simkl': ownerOf(_simkl, 1)},
      ]);
      rig
        ..signIn([_mal])
        ..end([_mal])
        ..seen(6);
      expect(rig.ownersOnDisk.last, {'simkl': ownerOf(_simkl, 1)});
    });

    _ownersTest('a report without one is written as it was before', (rig) {
      rig
        ..signIn([_trakt])
        ..end([_trakt])
        ..seen(4);
      final row = (jsonDecode(rig.disk!) as List).single as Map;
      expect(row.keys, [
        'key',
        'op',
        'progress',
        'lookedUpFit',
        'at',
        'owed',
        'delivered',
        'item',
        'episode',
      ]);
    });

    _ownersTest('a report whose owner nobody can read goes to nobody, and '
        'costs no other', (rig) {
      rig.signInAs(1, [_trakt]);
      rig.end([_trakt]);
      for (final number in [1, 2, 3, 4, 5]) {
        rig.seen(number);
      }
      final rows = (jsonDecode(rig.disk!) as List).cast<Map<String, Object?>>();
      final id = int.parse('${ownersHold}1');
      rows[0]['owners'] = 'trakt $id';
      rows[1]['owners'] = {'trakt': id};
      rows[2]['owners'] = {'trakt': ''};
      // Not owed to that one.
      rows[3]['owners'] = {'trakt': ownerOf(_trakt, 1), 'simkl': id};
      rig
        ..disk = jsonEncode(rows)
        ..launch()
        ..signInAs(1, [_trakt]);
      expect(rig.services.told, [_seen(4).first, _seen(5).first]);
      expect(rig.waiting, isEmpty);
    });

    _ownersTest('an owner is kept only once what waits there without one is '
        'marked as theirs', (rig) {
      final session = rig.sessions[_trakt]!;
      rig.services.down.addAll([_who, Asked.trakt]);
      rig
        ..signInAs(1, [_trakt])
        ..seen(4);
      rig.services.down.remove(_who);
      final held = rig.diskHeld = Completer<void>();
      rig.round();
      expect(session.owner, ownerOf(_trakt, 1));
      expect(session.keptOwner, isNull);
      expect(rig.ownersOnDisk, [null]);
      held.complete();
      rig
        ..diskHeld = null
        ..settle();
      expect(session.keptOwner, ownerOf(_trakt, 1));
      expect(rig.ownersOnDisk, [
        {'trakt': ownerOf(_trakt, 1)},
      ]);
    });

    _ownersTest('an owner holds for this launch where the disk takes nothing', (
      rig,
    ) {
      final session = rig.sessions[_trakt]!;
      rig.services.down.addAll([_who, Asked.trakt]);
      rig
        ..signInAs(1, [_trakt])
        ..seen(4);
      rig.services.down.remove(_who);
      rig
        ..diskFails = true
        ..round();
      expect(session.owner, ownerOf(_trakt, 1));
      expect(session.keptOwner, isNull);
    });
  });
}
