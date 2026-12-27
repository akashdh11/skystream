import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart' show MergeOutcome, PortableKind;
import 'package:sky_data/sync.dart' show SyncResult, SyncRound;
import 'package:skystream/common/sync/sync_pace.dart';

/// A pace, and what it asked for.
final class _Rig {
  _Rig(this.async, {bool hasWindows = false}) {
    pace = SyncPace(
      round: ({required mayPack}) async {
        rounds++;
        packs.add(mayPack);
        await Future<void>.delayed(takes);
        return answer;
      },
      company: () => company,
      others: () => others,
      foreground: foreground,
      playerUp: playerUp,
      hasWindows: hasWindows,
      changes: changes.stream,
    );
  }

  final FakeAsync async;
  final ValueNotifier<bool> foreground = ValueNotifier(true);
  final ValueNotifier<bool> playerUp = ValueNotifier(false);
  final StreamController<Set<PortableKind>> changes = StreamController();
  late final SyncPace pace;

  SyncCompany company = SyncCompany.others;
  Set<String> others = {'a'};
  SyncRound answer = const SyncRound(SyncResult.done);
  Duration takes = const Duration(milliseconds: 200);
  final List<bool> packs = [];
  int rounds = 0;

  /// How many rounds [time] brings, with [does] before it.
  int during(Duration time, [void Function()? does]) {
    final before = rounds;
    does?.call();
    async.elapse(time);
    return rounds - before;
  }

  void change(PortableKind kind) => changes.add({kind});

  /// A film that plays for [time], and tells of its place as it does.
  int play(Duration time) {
    final before = rounds;
    for (var i = 0; i < time.inSeconds ~/ 5; i++) {
      change(PortableKind.title);
      async.elapse(const Duration(seconds: 5));
    }
    return rounds - before;
  }
}

const Duration _second = Duration(seconds: 1);
const Duration _minute = Duration(minutes: 1);

/// A round that brings a bookmark of another device's.
const SyncRound _news = SyncRound(
  SyncResult.done,
  merged: MergeOutcome(added: {PortableKind.bookmark: 1}),
);

void main() {
  void paced(
    String name,
    void Function(_Rig rig) body, {
    bool hasWindows = false,
  }) => test(
    name,
    () => fakeAsync((async) => body(_Rig(async, hasWindows: hasWindows))),
  );

  paced('nothing is asked while nobody does anything', (rig) {
    expect(rig.during(_second, rig.pace.start), 1);
    expect(rig.during(const Duration(days: 2)), 0);
  });

  paced('nothing is asked at all without company', (rig) {
    rig.company = SyncCompany.none;
    expect(rig.during(_minute, rig.pace.start), 0);
    expect(rig.during(_minute, () => rig.change(PortableKind.setting)), 0);
    rig.foreground.value = false;
    expect(
      rig.during(const Duration(hours: 1), () => rig.foreground.value = true),
      0,
    );
  });

  paced('a change is told 30 seconds after it, and others don’t put that off', (
    rig,
  ) {
    rig.change(PortableKind.setting);
    expect(rig.during(const Duration(seconds: 20)), 0);
    rig.change(PortableKind.repository);
    expect(rig.during(const Duration(seconds: 9)), 0);
    expect(rig.during(const Duration(seconds: 2)), 1);
    expect(rig.during(const Duration(hours: 1)), 0);
  });

  for (final kind in [
    PortableKind.bookmark,
    PortableKind.collection,
    PortableKind.collectionTitle,
    PortableKind.watched,
  ]) {
    paced('a press is told 5 seconds after the last of a row · ${kind.name}', (
      rig,
    ) {
      // A setting that waits goes with it.
      rig.change(PortableKind.setting);
      expect(rig.during(const Duration(seconds: 3)), 0);
      for (var i = 0; i < 4; i++) {
        rig.change(kind);
        expect(rig.during(const Duration(seconds: 4)), 0);
      }
      rig.change(PortableKind.setting);
      expect(rig.during(const Duration(seconds: 2)), 1);
      expect(rig.during(const Duration(hours: 1)), 0);
    });
  }

  paced('a row of presses that doesn’t end is told every 30 seconds', (rig) {
    expect(
      rig.during(Duration.zero, () {
        for (var i = 0; i < 39; i++) {
          rig.change(PortableKind.bookmark);
          rig.async.elapse(const Duration(seconds: 3));
        }
      }),
      3,
    );
    expect(rig.during(const Duration(hours: 1)), 1, reason: 'the last ones');
  });

  paced('presses don’t ask a server any sooner that isn’t reached', (rig) {
    rig.answer = const SyncRound(SyncResult.later);
    expect(rig.during(_second, rig.pace.start), 1);
    // It tries after 1, 2, 5, 15 and 60 minutes.
    expect(
      rig.during(Duration.zero, () {
        for (var i = 0; i < 84 * 6; i++) {
          rig.change(PortableKind.bookmark);
          rig.async.elapse(const Duration(seconds: 10));
        }
      }),
      5,
    );
  });

  paced('an episode that ends is told of as before', (rig) {
    rig.playerUp.value = true;
    rig.change(PortableKind.watched);
    expect(rig.during(const Duration(seconds: 29)), 0);
    expect(rig.during(const Duration(seconds: 2)), 1);
  });

  paced('a film is told every 30 minutes, at a pause and at its end', (rig) {
    rig.during(_second, rig.pace.start);
    rig.async.elapse(const Duration(hours: 1));
    rig.playerUp.value = true;
    expect(rig.play(const Duration(minutes: 29)), 0);
    expect(rig.play(const Duration(minutes: 2)), 1);
    expect(rig.play(const Duration(minutes: 29)), 0);
    expect(rig.packs.last, isFalse, reason: 'not beside a film');
    // It stands still now.
    expect(rig.during(const Duration(seconds: 50)), 0);
    expect(rig.during(const Duration(seconds: 15)), 1);
    expect(rig.during(const Duration(minutes: 40)), 0);
    expect(rig.play(const Duration(seconds: 30)), 1, reason: '30 min are over');
    expect(rig.play(const Duration(seconds: 30)), 0);
    expect(rig.during(_second, () => rig.playerUp.value = false), 1);
    expect(rig.packs.last, isTrue);
    expect(rig.during(const Duration(hours: 1)), 0);
  });

  paced('a player that was left with nothing told asks nothing', (rig) {
    rig.playerUp.value = true;
    expect(rig.during(_minute, () => rig.playerUp.value = false), 0);
  });

  paced('it looks each time the app comes back, and tells on the way out', (
    rig,
  ) {
    rig.during(_second, rig.pace.start);
    for (final away in const [
      _second,
      Duration(seconds: 10),
      Duration(minutes: 4),
      Duration(hours: 3),
    ]) {
      rig.foreground.value = false;
      expect(rig.during(away), 0);
      expect(rig.during(_second, () => rig.foreground.value = true), 1);
    }
    rig.change(PortableKind.watched);
    rig.async.elapse(_second);
    expect(rig.during(_minute, () => rig.foreground.value = false), 1);
    expect(rig.during(_second, () => rig.foreground.value = true), 1);
    // One at a time.
    rig.takes = const Duration(seconds: 20);
    expect(
      rig.during(_minute, () {
        for (var i = 0; i < 3; i++) {
          rig.foreground.value = false;
          rig.async.elapse(_second);
          rig.foreground.value = true;
          rig.async.elapse(_second);
        }
      }),
      1,
    );
  });

  paced('a window that is taken up again asks when a minute is over', (rig) {
    expect(rig.during(_second, rig.pace.clicked), 0, reason: 'no start yet');
    rig
      ..takes = Duration.zero
      ..during(Duration.zero, rig.pace.start);
    // However often in a row it brings nothing.
    for (var i = 0; i < 10; i++) {
      rig.async.elapse(const Duration(seconds: 59));
      expect(rig.during(_second, rig.pace.clicked), 0);
      expect(rig.during(Duration.zero, rig.pace.clicked), 1);
    }
    // Library puts itself off no longer for it.
    rig.async.elapse(_minute);
    expect(rig.during(Duration.zero, rig.pace.opened), 1);

    // One that was out of sight comes back, and is then the one in use.
    rig
      ..takes = const Duration(milliseconds: 200)
      ..foreground.value = false
      ..async.elapse(const Duration(hours: 1));
    expect(
      rig.during(_minute - _second, () {
        rig.foreground.value = true;
        rig.pace.clicked();
        rig.async.elapse(_second);
        rig.pace.clicked();
      }),
      1,
    );

    for (final company in [SyncCompany.none, SyncCompany.invited]) {
      rig.company = company;
      rig.async.elapse(const Duration(hours: 1));
      expect(rig.during(_second, rig.pace.clicked), 0);
    }
  });

  paced(
    'a computer whose window comes to the front asks when a minute is over',
    (rig) {
      int back(Duration after) {
        rig.foreground.value = false;
        rig.async.elapse(after);
        return rig.during(Duration.zero, () => rig.foreground.value = true);
      }

      rig
        ..takes = Duration.zero
        ..during(Duration.zero, rig.pace.start);
      expect(back(const Duration(seconds: 59)), 0);
      expect(back(_second), 1);
      expect(back(const Duration(seconds: 30)), 0);
      expect(rig.during(const Duration(seconds: 30), rig.pace.clicked), 0);
      expect(back(Duration.zero), 1);
      expect(back(const Duration(hours: 5)), 1);
      // What was changed is told on the way out all the same.
      rig.change(PortableKind.watched);
      rig.async.elapse(_second);
      expect(rig.during(_second, () => rig.foreground.value = false), 1);
      rig.foreground.value = true;
      // It gave a code: somebody may have come at any moment.
      rig.company = SyncCompany.invited;
      expect([back(_second), back(_second)], [1, 1]);
      rig.company = SyncCompany.none;
      expect(back(const Duration(hours: 1)), 0);
    },
    hasWindows: true,
  );

  paced('who touches a device that stood still asks as who opens a place', (
    rig,
  ) {
    rig
      ..takes = Duration.zero
      ..during(Duration.zero, rig.pace.start);
    rig.async.elapse(const Duration(seconds: 59));
    expect(rig.during(_second, rig.pace.touched), 0);
    expect(rig.during(Duration.zero, rig.pace.touched), 1);
    rig.async.elapse(_minute);
    expect(rig.during(_minute, rig.pace.touched), 0, reason: 'two minutes now');
    rig.playerUp.value = true;
    expect(rig.during(Duration.zero, rig.pace.touched), 0, reason: 'a film');
    rig.playerUp.value = false;
    expect(rig.during(Duration.zero, rig.pace.touched), 1);
  });

  group('who opens Library or Home', () {
    paced('has what the others told, asked for once in a minute', (rig) {
      expect(rig.during(_second, rig.pace.opened), 0, reason: 'no start yet');
      rig.during(_second, rig.pace.start);
      expect(rig.during(const Duration(seconds: 57), rig.pace.opened), 0);
      rig.async.elapse(const Duration(seconds: 3));
      expect(rig.during(_second, rig.pace.opened), 1);
      expect(rig.packs.last, isTrue, reason: 'nothing plays');
      expect(rig.during(const Duration(seconds: 58), rig.pace.opened), 0);
      expect(rig.during(const Duration(days: 1)), 0, reason: 'by itself');
    });

    paced('asks less often the longer it brings nothing', (rig) {
      rig.during(_second, rig.pace.start);

      /// After how many minutes since the last round an opening asks again.
      int next() {
        for (var minutes = 1; ; minutes++) {
          rig.async.elapse(_minute);
          if (rig.during(Duration.zero, rig.pace.opened) == 1) return minutes;
        }
      }

      rig.takes = Duration.zero;
      expect([for (var i = 0; i < 6; i++) next()], [1, 2, 5, 15, 15, 15]);
      // Something came: the other one is being used.
      rig.answer = _news;
      expect(next(), 15);
      rig.answer = const SyncRound(SyncResult.done);
      expect([next(), next(), next()], [1, 2, 5]);
      // Whatever round it came with.
      rig.answer = _news;
      rig.change(PortableKind.setting);
      rig.async.elapse(_minute);
      rig.answer = const SyncRound(SyncResult.done);
      expect([next(), next(), next()], [1, 2, 5]);
      // Somebody starts the sync's page.
      rig.pace.start();
      expect([next(), next(), next()], [1, 2, 5]);
      // A return, which asks by itself, changes nothing about it.
      rig.foreground.value = false;
      rig.async.elapse(const Duration(hours: 6));
      expect(rig.during(Duration.zero, () => rig.foreground.value = true), 1);
      expect([next(), next()], [15, 15]);
    });

    paced('asks nothing without company', (rig) {
      rig.during(_second, rig.pace.start);
      for (final company in [SyncCompany.none, SyncCompany.invited]) {
        rig.company = company;
        rig.async.elapse(const Duration(hours: 1));
        expect(rig.during(_second, rig.pace.opened), 0);
      }
    });

    paced('asks nothing while the server is to be left alone', (rig) {
      rig.answer = const SyncRound(SyncResult.later, retry: Duration(hours: 3));
      rig.during(_second, rig.pace.start);
      rig.async.elapse(const Duration(hours: 2));
      expect(
        rig.during(const Duration(minutes: 30), () {
          rig.pace
            ..opened()
            ..touched()
            ..clicked();
          rig.foreground.value = false;
          rig.foreground.value = true;
        }),
        0,
      );
      expect(rig.during(const Duration(minutes: 30)), 1, reason: 'by itself');
    });

    paced('asks nothing once more while a round runs', (rig) {
      rig.during(_second, rig.pace.start);
      rig.async.elapse(const Duration(hours: 1));
      rig.takes = const Duration(seconds: 20);
      expect(
        rig.during(_minute, () {
          for (var i = 0; i < 5; i++) {
            rig.pace.opened();
          }
        }),
        1,
      );
    });
  });

  group('who presses for it', () {
    /// After how long a press is through.
    Duration through(_Rig rig) {
      final begun = rig.async.elapsed;
      Duration? took;
      rig.pace.askNow().then((_) => took = rig.async.elapsed - begun).ignore();
      rig.async.elapse(const Duration(seconds: 30));
      return took!;
    }

    paced('is asked for at once, each time, until the round is through', (rig) {
      rig.during(_second, rig.pace.start);
      for (var i = 0; i < 3; i++) {
        rig.change(PortableKind.setting);
        rig.async.elapse(_second);
        final before = rig.rounds;
        expect(through(rig), rig.takes);
        expect(rig.rounds - before, 1, reason: 'and it was told with it');
      }
      expect(rig.during(const Duration(hours: 1)), 0);
    });

    paced('waits for the round that runs, and for five seconds at most', (rig) {
      rig.takes = const Duration(seconds: 3);
      rig.pace.start();
      rig.async.elapse(_second);
      expect(through(rig), const Duration(seconds: 2));
      expect(rig.rounds, 1);
      rig.takes = const Duration(seconds: 20);
      expect(through(rig), const Duration(seconds: 5));
      expect(rig.rounds, 2);
      // What was changed meanwhile goes right after it.
      rig.pace.askNow();
      rig.async.elapse(_second);
      rig.change(PortableKind.setting);
      rig.async.elapse(_second);
      rig.pace.askNow();
      expect(rig.during(const Duration(seconds: 19)), 1);
    });

    paced('tries a server again that couldn’t be reached', (rig) {
      rig.answer = const SyncRound(SyncResult.later);
      rig.during(_second, rig.pace.start);
      for (var i = 0; i < 6; i++) {
        final before = rig.rounds;
        expect(through(rig), rig.takes);
        expect(rig.rounds - before, 1);
      }
      // It goes on by itself as after a first miss.
      expect(rig.during(const Duration(seconds: 31)), 1);
      rig.answer = const SyncRound(SyncResult.done);
      expect(through(rig), rig.takes);
      expect(rig.during(const Duration(hours: 1)), 0);
    });

    paced('asks nothing of one that has said when to come back', (rig) {
      rig.answer = const SyncRound(SyncResult.later, retry: Duration(hours: 3));
      rig.during(_second, rig.pace.start);
      expect(through(rig), Duration.zero);
      expect(rig.during(const Duration(minutes: 178)), 0);
      rig.answer = const SyncRound(SyncResult.later);
      expect(rig.during(const Duration(minutes: 3)), 2, reason: 'by itself');
      expect(through(rig), rig.takes, reason: 'not reached this time');
    });

    paced('looks who has come after a code, and else needs company', (rig) {
      rig.company = SyncCompany.none;
      expect(through(rig), Duration.zero);
      expect(rig.rounds, 0);
      rig.company = SyncCompany.invited;
      expect(through(rig), rig.takes);
      expect(rig.rounds, 1);
    });

    paced('isn’t kept waiting by an end', (rig) {
      var isThrough = false;
      rig.pace.askNow().then((_) => isThrough = true).ignore();
      rig.pace.dispose();
      rig.async.elapse(_second);
      expect(isThrough, isTrue);
      expect(through(rig), Duration.zero);
      expect(rig.rounds, 1);
      expect(rig.async.pendingTimers, isEmpty);
    });
  });

  paced('it waits longer each time the server is away', (rig) {
    rig.answer = const SyncRound(SyncResult.later);
    expect(rig.during(_second, rig.pace.start), 1);
    expect(rig.during(_minute), 1);
    // Whatever is done meanwhile.
    rig
      ..change(PortableKind.setting)
      ..foreground.value = false;
    expect(rig.during(_minute), 0);
    rig.foreground.value = true;
    expect(rig.during(_minute + _second), 1);
    expect(rig.during(const Duration(minutes: 21)), 2);
    expect(rig.during(const Duration(hours: 10)), inInclusiveRange(9, 10));
    rig.answer = const SyncRound(SyncResult.done);
    expect(rig.during(const Duration(hours: 2)), 1);
    rig.answer = const SyncRound(SyncResult.later);
    rig.change(PortableKind.setting);
    expect(rig.during(const Duration(seconds: 95)), 2, reason: 'anew');
  });

  paced('it leaves the server alone for as long as that says', (rig) {
    rig.answer = const SyncRound(SyncResult.later, retry: Duration(hours: 3));
    expect(rig.during(_second, rig.pace.start), 1);
    expect(rig.during(const Duration(minutes: 179)), 0);
    expect(rig.during(const Duration(minutes: 2)), 1);
  });

  paced('it doesn’t knock from the background, and does on the return', (rig) {
    rig.answer = const SyncRound(SyncResult.later);
    rig.during(_second, rig.pace.start);
    rig.foreground.value = false;
    expect(rig.during(const Duration(minutes: 3)), 0);
    expect(rig.during(_second, () => rig.foreground.value = true), 1);
  });

  paced('what changes while it asks is told after that', (rig) {
    rig.takes = const Duration(seconds: 40);
    rig.pace.start();
    rig.async.elapse(_second);
    rig.change(PortableKind.setting);
    expect(rig.during(const Duration(seconds: 35)), 0);
    expect(rig.during(const Duration(seconds: 10)), 1);
    expect(rig.during(const Duration(hours: 1)), 0);
  });

  group('after a code was given', () {
    paced('it looks often, for ten minutes', (rig) {
      rig
        ..company = SyncCompany.invited
        ..others = {};
      rig.pace.expectCompany();
      expect(rig.during(const Duration(minutes: 2)), inInclusiveRange(23, 24));
      expect(rig.during(const Duration(minutes: 9)), inInclusiveRange(30, 33));
      expect(rig.during(const Duration(hours: 1)), 0);
      expect(rig.during(_minute, () => rig.change(PortableKind.setting)), 0);
      rig.foreground.value = false;
      rig.async.elapse(const Duration(minutes: 6));
      expect(rig.during(_minute, () => rig.foreground.value = true), 1);
    });

    paced('and no more once it knows who has come', (rig) {
      rig
        ..company = SyncCompany.invited
        ..others = {};
      rig.pace.expectCompany();
      rig.async.elapse(const Duration(seconds: 12));
      // The server says that somebody is there, who hasn't said yet who.
      rig.company = SyncCompany.others;
      expect(rig.during(const Duration(seconds: 21)), 4);
      rig.others = {'a'};
      expect(rig.during(const Duration(seconds: 6)), 1);
      expect(rig.during(const Duration(minutes: 20)), 0);
    });

    paced('with others there already it looks for one more', (rig) {
      rig.pace.expectCompany();
      expect(rig.during(const Duration(seconds: 21)), 4);
      rig.others = {'a', 'b'};
      expect(rig.during(const Duration(seconds: 6)), 1);
      expect(rig.during(const Duration(minutes: 20)), 0);
    });

    paced('the one that has come asks until there is something', (rig) {
      rig
        ..answer = const SyncRound(SyncResult.waiting)
        ..others = {};
      rig.pace.expectCompany();
      expect(rig.during(const Duration(seconds: 21)), 4);
      rig
        ..answer = const SyncRound(SyncResult.done)
        ..others = {'a'};
      expect(rig.during(const Duration(minutes: 20)), 1);
    });
  });

  paced('it waits longer each time for a device that has to tell first, and '
      'when it can’t go on itself', (rig) {
    rig.answer = const SyncRound(SyncResult.waiting);
    expect(rig.during(_second, rig.pace.start), 1);
    expect(rig.during(const Duration(minutes: 2)), inInclusiveRange(1, 2));
    expect(rig.during(const Duration(hours: 10)), inInclusiveRange(38, 44));
    rig.answer = const SyncRound(SyncResult.done);
    rig.async.elapse(const Duration(hours: 1));
    rig.answer = const SyncRound(SyncResult.stuck);
    rig.change(PortableKind.setting);
    rig.async.elapse(const Duration(minutes: 30));
    expect(rig.during(const Duration(hours: 10)), inInclusiveRange(9, 10));
  });

  // The day that server/test/costs.test.js counts and server/README.md goes by. Of
  // the 100,000 requests a day that a free server has, it is 38, twenty of them as
  // somebody takes up the phone again.
  test('an ordinary day of two devices is 38 rounds', () {
    /// Three minutes in the app, with Library and Home opened in between.
    void visit(_Rig rig) {
      for (final seconds in [20, 70, 80]) {
        rig.async.elapse(Duration(seconds: seconds));
        rig.pace.opened();
      }
      rig.async.elapse(const Duration(seconds: 10));
    }

    int day(void Function(_Rig rig) lived) => fakeAsync((async) {
      final rig = _Rig(async)..pace.start();
      visit(rig);
      lived(rig);
      for (final kind in [PortableKind.bookmark, PortableKind.setting]) {
        rig.change(kind);
        rig.async.elapse(_minute);
      }
      return rig.rounds;
    });

    final tv = day((rig) {
      rig.playerUp.value = true;
      rig.play(const Duration(minutes: 90));
      rig.async.elapse(const Duration(minutes: 3));
      rig.play(const Duration(minutes: 90));
      rig.playerUp.value = false;
      visit(rig);
      // It stands on Home until somebody takes the remote.
      rig.async.elapse(const Duration(hours: 1));
      rig.pace.touched();
      rig.async.elapse(_minute);
    });
    // Taken up twenty times, five of them for more than a short look.
    final phone = day((rig) {
      for (var i = 0; i < 20; i++) {
        rig.foreground.value = false;
        rig.async.elapse(const Duration(minutes: 40));
        rig.foreground.value = true;
        i % 4 == 0 ? visit(rig) : rig.async.elapse(_minute);
      }
    });
    expect((tv: tv, phone: phone), (tv: 13, phone: 25));
  });

  paced('nothing comes after its end', (rig) {
    rig.answer = const SyncRound(SyncResult.later);
    rig.pace.expectCompany();
    rig.async.elapse(const Duration(seconds: 6));
    rig.change(PortableKind.setting);
    rig.async.elapse(_second);
    rig.pace.dispose();
    expect(rig.during(const Duration(hours: 2)), 0);
    expect(rig.async.pendingTimers, isEmpty);
  });
}
