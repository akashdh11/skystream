import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart'
    show FailureKind;
import 'package:skystream/features/player/domain/recovery_policy.dart';
import 'package:skystream/features/player/domain/source_check.dart';
import 'package:skystream/features/player/domain/stream_resolver.dart'
    show ProbeOutcome;

/// The time every policy in this file reads. Moved by hand: a jump is one
/// assignment, and nothing waits for real.
DateTime _now = DateTime.utc(2026, 10, 15, 20);

void _pass(Duration d) => _now = _now.add(d);

/// A test on the clock [_pass] moves.
void _test(String description, void Function() body) {
  test(description, () {
    _now = DateTime.utc(2026, 10, 15, 20);
    withClock(Clock(() => _now), body);
  });
}

const _answers = CheckResult(
  kind: CheckClass.answers,
  outcome: ProbeOutcome.healthy,
  status: 206,
);
const _noAnswer = CheckResult(
  kind: CheckClass.network,
  outcome: ProbeOutcome.unhealthy,
  fault: NetworkFault.refused,
);
const _untrusted = CheckResult(
  kind: CheckClass.network,
  outcome: ProbeOutcome.unhealthy,
  fault: NetworkFault.certificate,
);
CheckResult _gone(int status) => CheckResult(
  kind: CheckClass.gone,
  outcome: ProbeOutcome.unhealthy,
  status: status,
);
CheckResult _busy([Duration? retryAfter]) => CheckResult(
  kind: CheckClass.busy,
  outcome: ProbeOutcome.unhealthy,
  status: 503,
  retryAfter: retryAfter,
);

/// A policy over one candidate per entry of [hosts], playing [source], which
/// has shown a picture.
RecoveryPolicy _playing(
  List<String> hosts, {
  int source = 0,
  bool live = false,
  bool resuming = true,
  List<bool>? checkable,
}) => RecoveryPolicy(resuming: () => resuming)
  ..candidatesChanged([
    for (var i = 0; i < hosts.length; i++)
      RecoveryCandidate(authority: hosts[i], checkable: checkable?[i] ?? true),
  ])
  ..opened(source: source, live: live)
  ..pictured();

/// As [_playing], with [source] opened but showing nothing yet.
RecoveryPolicy _opening(
  List<String> hosts, {
  int source = 0,
  int? uncheckable,
  bool lastResort = false,
}) => RecoveryPolicy(hasLastResort: () => lastResort)
  ..candidatesChanged([
    for (final (index, host) in hosts.indexed)
      RecoveryCandidate(authority: host, checkable: index != uncheckable),
  ])
  ..opened(source: source, live: false);

RecoveryStep _fail(
  RecoveryPolicy policy, [
  FailureSign sign = FailureSign.engineError,
]) => policy.failed(sign, detail: 'playback error');

/// The engine gives the attempt up for a reason of [kind], with [status] where
/// its server answered with one.
RecoveryStep _lose(
  RecoveryPolicy policy, {
  FailureKind kind = FailureKind.network,
  int? status,
}) {
  policy.engineFailed(kind, status: status);
  return _fail(policy);
}

/// How long the films of these tests are.
const _long = Duration(minutes: 90);

/// The server refuses, with [status], the part of the film that comes [at] so
/// many seconds, and answers when it is asked. [length] is zero where the
/// engine hasn't said how long the film is.
RecoveryStep _refuse(
  RecoveryPolicy policy, {
  int status = 404,
  int at = 600,
  Duration length = _long,
  int source = 0,
}) {
  policy.engineFailed(
    status == 404 ? FailureKind.network : FailureKind.expired,
    status: status,
    film: (at: Duration(seconds: at), length: length),
  );
  expect(_fail(policy), _checks(source));
  return policy.checked(source, _answers);
}

/// As [_refuse], and the source opens again at once, [to] so many seconds.
void _leaps(
  RecoveryPolicy policy, {
  int status = 404,
  int at = 600,
  required int to,
  Duration length = _long,
}) {
  expect(
    _refuse(policy, status: status, at: at, length: length),
    _reopensAt(to),
    reason: '$status at $at',
  );
  policy.opened(source: 0, live: false);
}

/// As [_refuse], and the source opens again where it was, after [seconds].
void _staysAt(
  RecoveryPolicy policy, {
  int status = 404,
  int at = 600,
  required int seconds,
  Duration length = _long,
}) {
  expect(_refuse(policy, status: status, at: at, length: length), _carry);
  expect(policy.nextDue, _now.add(Duration(seconds: seconds)));
  expect(_wake(policy), _reopensAt(null));
  policy.opened(source: 0, live: false);
}

/// Moves the clock to [policy]'s next due time and asks it.
RecoveryStep _wake(RecoveryPolicy policy) {
  final due = policy.nextDue;
  expect(due, isNotNull, reason: 'nothing is scheduled');
  if (due!.isAfter(_now)) _now = due;
  return policy.due();
}

/// The picture stands still for [seconds] while the engine asks by itself.
void _engineAsks(RecoveryPolicy policy, int seconds) {
  policy.engineStands(waitedFor: true, seeks: 0);
  for (var second = 0; second < seconds; second++) {
    _pass(const Duration(seconds: 1));
    policy.engineStands(waitedFor: true, seeks: 0);
  }
}

/// The server of [source], which has played, says with [status] that it is gone,
/// and says so again when it is asked once more.
RecoveryStep _isGone(
  RecoveryPolicy policy, {
  int source = 0,
  int status = 404,
}) {
  expect(policy.checked(source, _gone(status)), _carry);
  expect(_wake(policy), _checks(source));
  return policy.checked(source, _gone(status));
}

/// Healthy playback for [d], one report a second.
void _play(RecoveryPolicy policy, Duration d) {
  policy.moved();
  for (var t = Duration.zero; t < d; t += const Duration(seconds: 1)) {
    _pass(const Duration(seconds: 1));
    policy.moved();
  }
}

/// One failure of the source playing, its check answered, its reopen
/// scheduled and run, and the reopened attempt opened: returns the wait
/// before the reopen.
Duration _failAnsweredReopened(RecoveryPolicy policy, {int source = 0}) {
  expect(_fail(policy), _checks(source));
  expect(policy.checked(source, _answers), _carry);
  final wait = policy.nextDue!.difference(_now);
  expect(_wake(policy), _reopens(source));
  policy.opened(source: source, live: false);
  return wait;
}

Matcher _checks(int source) =>
    isA<RunCheck>().having((s) => s.source, 'source', source);
Matcher _reopens(int source, {bool keepPicture = true, bool live = false}) =>
    isA<ReopenSource>()
        .having((s) => s.source, 'source', source)
        .having((s) => s.keepPicture, 'keepPicture', keepPicture)
        .having((s) => s.live, 'live', live);
Matcher _reopensAt(int? seconds) => allOf(
  _reopens(0),
  isA<ReopenSource>().having(
    (s) => s.pastHole,
    'pastHole',
    seconds == null ? null : Duration(seconds: seconds),
  ),
);
Matcher _failsOverTo(int source, {bool revert = false}) => isA<FailOverTo>()
    .having((s) => s.source, 'source', source)
    .having((s) => s.revert, 'revert', revert)
    .having((s) => s.detail, 'detail', 'playback error');
Matcher _waits(RecoveryLabel label) =>
    isA<WaitHere>().having((s) => s.label, 'label', label);
Matcher _givesUp(GiveUpCause cause) => isA<GiveUp>()
    .having((s) => s.cause, 'cause', cause)
    .having((s) => s.detail, 'detail', 'playback error');
const _carry = TypeMatcher<Carry>();

void main() {
  test('what an engine says of a failure decides whether the same source is '
      'worth another try', () {
    // The media itself, or what it needs, will be no different next time.
    for (final kind in const [
      FailureKind.source,
      FailureKind.wholeFileOnly,
      FailureKind.tls,
      FailureKind.decoder,
      FailureKind.drm,
      FailureKind.unsupported,
    ]) {
      expect(failureSignOf(kind), FailureSign.unplayable, reason: kind.name);
    }
    for (final kind in const [
      FailureKind.network,
      FailureKind.expired,
      FailureKind.unknown,
    ]) {
      expect(failureSignOf(kind), FailureSign.engineError, reason: kind.name);
    }
  });

  group('played, the server answers', () {
    _test('a failure of a source that has played is checked first', () {
      final policy = _playing(['a.test']);

      expect(_fail(policy), _checks(0));
      expect(policy.phase, RecoveryPhase.checking);
      expect(policy.label, RecoveryLabel.reconnecting);
    });

    _test(
      'an answer reopens the same source 1 s later, keeping the picture',
      () {
        final policy = _playing(['a.test']);
        _fail(policy);

        expect(policy.checked(0, _answers), _carry);
        expect(policy.phase, RecoveryPhase.scheduled);
        expect(policy.nextDue, _now.add(const Duration(seconds: 1)));
        _pass(const Duration(milliseconds: 999));
        expect(policy.due(), _carry);
        _pass(const Duration(milliseconds: 1));
        expect(policy.due(), _reopens(0));
        expect(policy.phase, RecoveryPhase.watching);
        expect(policy.reopens, 1);
      },
    );

    _test('four failures that answer reopen at 1, 2, 4 and 8 s and the fifth '
        'fails over', () {
      final policy = _playing(['a.test', 'b.test']);

      final waits = [for (var i = 0; i < 4; i++) _failAnsweredReopened(policy)];
      expect(waits, const [
        Duration(seconds: 1),
        Duration(seconds: 2),
        Duration(seconds: 4),
        Duration(seconds: 8),
      ]);
      expect(_fail(policy), _checks(0));
      expect(policy.checked(0, _answers), _failsOverTo(1));
      expect(policy.isFailed(0), isTrue);
    });

    _test('the failover walks past tried and dead sources, and past ones that '
        'cannot seek when resuming', () {
      final policy = _playing(['a.test', 'b.test', 'c.test', 'd.test'])
        ..probed(1, ProbeOutcome.gone)
        ..probed(2, ProbeOutcome.unseekable);
      for (var i = 0; i < 4; i++) {
        _failAnsweredReopened(policy);
      }
      _fail(policy);
      expect(policy.checked(0, _answers), _failsOverTo(3));

      policy
        ..opened(source: 3, live: false)
        ..pictured();
      for (var i = 0; i < 4; i++) {
        _failAnsweredReopened(policy, source: 3);
      }
      _fail(policy);
      expect(policy.checked(3, _answers), _failsOverTo(2));
    });

    _test('one that would begin at its start goes on at another source that '
        'keeps the place', () {
      for (final dead in [ProbeOutcome.unhealthy, ProbeOutcome.gone]) {
        final policy = _playing(['a.test', 'b.test', 'c.test'])
          ..probed(0, ProbeOutcome.unseekable)
          ..probed(1, dead);
        expect(_fail(policy), _checks(0));
        expect(policy.checked(0, _answers), _failsOverTo(2));
      }
    });

    _test('after a wait too', () {
      final policy = _playing(['a.test', 'b.test'])
        ..probed(0, ProbeOutcome.unseekable);
      _fail(policy);
      policy.checked(0, _noAnswer);
      expect(_wake(policy), _checks(1));
      policy.checked(1, _noAnswer);
      expect(_wake(policy), _checks(0));
      expect(policy.checked(0, _answers), _failsOverTo(1));
    });

    _test('one that never played does so after a wait', () {
      for (final (other, step) in [
        (ProbeOutcome.healthy, _failsOverTo(1)),
        (ProbeOutcome.unseekable, _reopens(0, keepPicture: false)),
      ]) {
        final policy = RecoveryPolicy(resuming: () => true)
          ..candidatesChanged(const [
            RecoveryCandidate(authority: 'a.test'),
            RecoveryCandidate(authority: 'b.test'),
          ])
          ..opened(source: 0, live: false);
        _fail(policy);
        expect(policy.checked(0, _noAnswer), _checks(1));
        policy.checked(1, _noAnswer);
        expect(_wake(policy), _checks(0));
        policy
          ..probed(0, ProbeOutcome.unseekable)
          ..probed(1, other);
        expect(policy.checked(0, _answers), step);
      }
    });

    _test('it opens again where no other keeps the place, or none is '
        'to keep', () {
      for (final other in [
        ProbeOutcome.unhealthy,
        ProbeOutcome.gone,
        ProbeOutcome.unseekable,
      ]) {
        final policy = _playing(['a.test', 'b.test'])
          ..probed(0, ProbeOutcome.unseekable)
          ..probed(1, other);
        _fail(policy);
        expect(policy.checked(0, _answers), _carry, reason: other.name);
        expect(_wake(policy), _reopens(0));
      }
      for (final policy in [
        _playing(['a.test', 'b.test'], resuming: false),
        _playing(['a.test', 'b.test'], live: true),
      ]) {
        policy.probed(0, ProbeOutcome.unseekable);
        _fail(policy);
        expect(policy.checked(0, _answers), _carry);
        expect(_wake(policy), isA<ReopenSource>());
      }
    });

    _test('with no source left it gives up with the failure\'s reason', () {
      final policy = _playing(['a.test']);
      for (var i = 0; i < 4; i++) {
        _failAnsweredReopened(policy);
      }
      _fail(policy);

      expect(policy.checked(0, _answers), _givesUp(GiveUpCause.noSourceLeft));
      expect(policy.phase, RecoveryPhase.gaveUp);
      expect(_fail(policy), _carry);
    });
  });

  group('played, no answer', () {
    _test('no answer waits, uses no attempt, and says Reconnecting…', () {
      final policy = _playing(['a.test']);
      _fail(policy);

      expect(policy.checked(0, _noAnswer), _waits(RecoveryLabel.reconnecting));
      expect(policy.phase, RecoveryPhase.waiting);
      expect(policy.label, RecoveryLabel.reconnecting);
      expect(policy.reopens, 0);
    });

    _test('it checks every 2 s for five minutes, then every 10 s', () {
      final policy = _playing(['a.test']);
      _fail(policy);
      policy.checked(0, _noAnswer);
      final waitBegan = _now;

      var checks = 0;
      while (_now.difference(waitBegan) < const Duration(minutes: 5)) {
        expect(policy.nextDue!.difference(_now), const Duration(seconds: 2));
        expect(_wake(policy), _checks(0));
        policy.checked(0, _noAnswer);
        checks++;
      }
      expect(checks, 150);
      expect(policy.nextDue!.difference(_now), const Duration(seconds: 10));
    });

    _test('a check still out when the next is due is not doubled', () {
      final policy = _playing(['a.test']);
      _fail(policy);
      policy.checked(0, _noAnswer);
      expect(_wake(policy), _checks(0));

      _pass(const Duration(seconds: 5));
      expect(policy.nextDue, isNull);
      expect(policy.due(), _carry);
    });

    _test('an answer after a wait reopens at once', () {
      final policy = _playing(['a.test']);
      _fail(policy);
      policy.checked(0, _noAnswer);
      _wake(policy);

      expect(policy.checked(0, _answers), _reopens(0));
    });

    _test(
      'a ten-minute wait still reopens the same source, attempts intact',
      () {
        final policy = _playing(['a.test']);
        _fail(policy);
        policy.checked(0, _noAnswer);
        while (_now.difference(DateTime.utc(2026, 10, 15, 20)) <
            const Duration(minutes: 10)) {
          _wake(policy);
          policy.checked(0, _noAnswer);
        }
        _wake(policy);
        expect(policy.checked(0, _answers), _reopens(0));
        policy.opened(source: 0, live: false);

        // The four reopens are all still there.
        for (var i = 0; i < 4; i++) {
          _failAnsweredReopened(policy);
        }
      },
    );

    _test('the clock running on after the engine gave the film up ends '
        'nothing', () {
      for (final sign in [FailureSign.engineError, FailureSign.falseEnd]) {
        final policy = _playing(['a.test']);
        _fail(policy, sign);
        policy.checked(0, _noAnswer);

        policy.moved();
        expect(policy.phase, RecoveryPhase.waiting, reason: sign.name);
      }
    });

    _test('playback moving again ends a stall\'s wait with no reopen', () {
      final policy = _playing(['a.test']);
      _fail(policy, FailureSign.stalled);
      policy.checked(0, _noAnswer);

      policy.moved();
      expect(policy.phase, RecoveryPhase.watching);
      expect(policy.label, RecoveryLabel.none);
      expect(policy.nextDue, isNull);
      // A later failure of the same attempt is handled again.
      expect(_fail(policy), _checks(0));
    });
  });

  group('the network or the host', () {
    _test('no answer for 30 s while another host answers fails over to it', () {
      final policy = _playing(['a.test', 'b.test']);
      _fail(policy);
      policy.checked(0, _noAnswer);

      expect(policy.due(), _checks(1));
      expect(policy.checked(1, _answers), _carry);
      final began = _now;
      while (_now.difference(began) < const Duration(seconds: 28)) {
        final step = _wake(policy);
        if (step is RunCheck && step.source == 1) {
          policy.checked(1, _answers);
        } else {
          expect(step, _checks(0));
          expect(policy.checked(0, _noAnswer), _carry);
        }
      }
      RecoveryStep last = const Carry();
      while (last is! FailOverTo) {
        final step = _wake(policy);
        last = policy.checked(
          (step as RunCheck).source,
          step.source == 1 ? _answers : _noAnswer,
        );
      }
      expect(last, _failsOverTo(1));
      expect(
        _now.difference(began),
        lessThanOrEqualTo(const Duration(seconds: 32)),
      );
    });

    _test('an answer within 30 s keeps the source', () {
      final policy = _playing(['a.test', 'b.test']);
      _fail(policy);
      policy.checked(0, _noAnswer);
      policy.due();
      policy.checked(1, _answers);
      for (var i = 0; i < 9; i++) {
        _wake(policy);
        policy.checked(0, _noAnswer);
      }

      _wake(policy);
      expect(policy.checked(0, _answers), _reopens(0));
    });

    _test('when the other host does not answer either, it keeps waiting', () {
      final policy = _playing(['a.test', 'b.test']);
      _fail(policy);
      policy.checked(0, _noAnswer);
      while (_now.difference(DateTime.utc(2026, 10, 15, 20)) <
          const Duration(seconds: 60)) {
        final step = _wake(policy) as RunCheck;
        expect(policy.checked(step.source, _noAnswer), _carry);
      }
      expect(policy.phase, RecoveryPhase.waiting);
    });

    _test('where the next one is down as well, the one after it is asked, and '
        'gets the film', () {
      final policy = _playing(['a.test', 'b.test', 'c.test']);
      _fail(policy);
      policy.checked(0, _noAnswer);
      final began = _now;
      expect(policy.due(), _checks(1));
      expect(policy.checked(1, _noAnswer), _carry);
      expect(policy.due(), _checks(2));
      expect(policy.checked(2, _answers), _carry);
      expect(_now, began);

      RecoveryStep last = const Carry();
      while (last is! FailOverTo) {
        final step = _wake(policy) as RunCheck;
        // The one that answers stays the one that is asked.
        expect(step.source, isNot(1));
        last = policy.checked(
          step.source,
          step.source == 2 ? _answers : _noAnswer,
        );
      }
      expect(last, _failsOverTo(2));
      expect(_now.difference(began), const Duration(seconds: 30));
    });

    _test('a wait that the device was offline in asks the other host as well, '
        'once the network is back', () {
      final policy = _playing(['a.test', 'b.test']);
      _fail(policy);
      policy.checked(0, _noAnswer);
      expect(
        policy.connectivity(online: false),
        _waits(RecoveryLabel.waitingForNetwork),
      );
      expect(policy.connectivity(online: true), _checks(0));
      final began = _now;
      expect(policy.checked(0, _noAnswer), _carry);
      expect(policy.due(), _checks(1));
      expect(policy.checked(1, _answers), _carry);

      RecoveryStep last = const Carry();
      while (last is! FailOverTo) {
        final step = _wake(policy) as RunCheck;
        last = policy.checked(
          step.source,
          step.source == 1 ? _answers : _noAnswer,
        );
      }
      expect(last, _failsOverTo(1));
      expect(_now.difference(began), const Duration(seconds: 30));
    });

    _test('three are asked at once, and then one in ten seconds, in turn', () {
      final policy = _playing([for (final host in 'abcdef'.split('')) host]);
      _fail(policy);
      policy.checked(0, _noAnswer);
      final began = _now;
      final asked = <(int, int)>[];
      while (asked.length < 7) {
        final step = _wake(policy) as RunCheck;
        if (step.source != 0) {
          asked.add((step.source, _now.difference(began).inSeconds));
        }
        expect(policy.checked(step.source, _noAnswer), _carry);
      }
      expect(asked, [
        (1, 0),
        (2, 0),
        (3, 0),
        (4, 10),
        (5, 20),
        (1, 30),
        (2, 40),
      ]);
    });

    _test(
      'a source with no other host to compare waits without failing over',
      () {
        final policy = _playing(['a.test']);
        _fail(policy);
        policy.checked(0, _noAnswer);
        for (var i = 0; i < 100; i++) {
          _wake(policy);
          expect(policy.checked(0, _noAnswer), _carry);
        }
        expect(policy.phase, RecoveryPhase.waiting);
      },
    );

    _test('a candidate on the same host and port is no witness', () {
      final policy = _playing(['a.test:80', 'a.test:80', 'b.test:8080']);
      _fail(policy);
      policy.checked(0, _noAnswer);

      expect(policy.due(), _checks(2));
    });
  });

  group('the device offline', () {
    _test('going offline while nothing is wrong changes nothing', () {
      final policy = _playing(['a.test']);

      expect(policy.connectivity(online: false), _carry);
      expect(policy.label, RecoveryLabel.none);
      expect(policy.nextDue, isNull);
    });

    _test('a failure while offline waits, says Waiting for network…, and '
        'checks nothing but the fallback', () {
      final policy = _playing(['a.test'])..connectivity(online: false);

      expect(_fail(policy), _waits(RecoveryLabel.waitingForNetwork));
      expect(policy.label, RecoveryLabel.waitingForNetwork);
      expect(policy.nextDue!.difference(_now), const Duration(seconds: 10));
    });

    _test('going offline during a wait switches the label and stops the 2 s '
        'checks', () {
      final policy = _playing(['a.test']);
      _fail(policy);
      policy.checked(0, _noAnswer);

      expect(
        policy.connectivity(online: false),
        _waits(RecoveryLabel.waitingForNetwork),
      );
      expect(policy.nextDue!.difference(_now), const Duration(seconds: 10));
    });

    _test('the network coming back checks at once, and an answer reopens at '
        'once', () {
      final policy = _playing(['a.test'])..connectivity(online: false);
      _fail(policy);

      expect(policy.connectivity(online: true), _checks(0));
      expect(policy.label, RecoveryLabel.reconnecting);
      expect(policy.checked(0, _answers), _reopens(0));
    });

    _test('while offline a fallback check runs every 10 s, and its answer '
        'reopens', () {
      final policy = _playing(['a.test'])..connectivity(online: false);
      _fail(policy);

      expect(_wake(policy), _checks(0));
      expect(policy.checked(0, _noAnswer), _carry);
      expect(policy.nextDue!.difference(_now), const Duration(seconds: 10));
      expect(_wake(policy), _checks(0));
      expect(policy.checked(0, _answers), _reopens(0));
    });

    _test('online and offline in quick succession check once', () {
      final policy = _playing(['a.test']);
      _fail(policy);
      policy.checked(0, _noAnswer);
      policy.connectivity(online: false);

      expect(policy.connectivity(online: true), _checks(0));
      expect(
        policy.connectivity(online: false),
        _waits(RecoveryLabel.waitingForNetwork),
      );
      expect(policy.connectivity(online: true), _carry);
    });

    _test('two minutes offline use no source and no attempt', () {
      final policy = _playing(['a.test', 'b.test'])
        ..connectivity(online: false);
      _fail(policy);
      while (_now.difference(DateTime.utc(2026, 10, 15, 20)) <
          const Duration(minutes: 2)) {
        _wake(policy);
        policy.checked(0, _noAnswer);
      }

      expect(policy.connectivity(online: true), _checks(0));
      expect(policy.checked(0, _answers), _reopens(0));
      expect(policy.isFailed(1), isFalse);
      policy.opened(source: 0, live: false);
      for (var i = 0; i < 4; i++) {
        _failAnsweredReopened(policy);
      }
    });
  });

  group('gone', () {
    _test('401, 404 and 410 are asked once more after 2 s, and then the next '
        'source opens', () {
      for (final live in [false, true]) {
        for (final status in [401, 404, 410]) {
          final policy = _playing(['a.test', 'b.test'], live: live);
          _fail(policy);
          expect(policy.checked(0, _gone(status)), _carry);
          expect(policy.nextDue!.difference(_now), const Duration(seconds: 2));
          expect(_wake(policy), _checks(0));
          expect(policy.checked(0, _gone(status)), _failsOverTo(1));
          expect(policy.isFailed(0), isTrue);
        }
      }
      final unseen = _opening(['a.test', 'b.test']);
      _fail(unseen);
      expect(unseen.checked(0, _gone(404)), _failsOverTo(1));
    });

    _test('what has played and is refused is asked for again for 50 s, a film '
        'and a channel, and then the next source opens', () {
      for (final live in [false, true]) {
        final policy = _playing(['a.test', 'b.test'], live: live);
        _fail(policy);
        final waits = <Duration>[];
        for (var i = 0; i < 4; i++) {
          expect(policy.checked(0, _gone(403)), _carry);
          expect(policy.label, RecoveryLabel.reconnecting);
          waits.add(policy.nextDue!.difference(_now));
          expect(_wake(policy), _checks(0));
        }

        expect(waits, const [
          Duration(seconds: 5),
          Duration(seconds: 10),
          Duration(seconds: 15),
          Duration(seconds: 20),
        ]);
        expect(policy.checked(0, _gone(403)), _failsOverTo(1));
        expect(policy.isFailed(0), isTrue);
      }
    });

    _test('one that is let in again opens at once, and uses no attempt', () {
      final policy = _playing(['a.test', 'b.test']);
      _fail(policy);
      policy.checked(0, _gone(403));
      _wake(policy);
      expect(policy.checked(0, _answers), _reopens(0));

      policy.opened(source: 0, live: false);
      expect(_failAnsweredReopened(policy), const Duration(seconds: 1));
      // Refused once more before it has played on it isn't waited for anew.
      _fail(policy);
      policy.checked(0, _gone(403));
      expect(policy.nextDue!.difference(_now), const Duration(seconds: 10));
    });

    _test('a new jump and 30 s of playing give it the whole wait again', () {
      for (final again in <void Function(RecoveryPolicy)>[
        (policy) => policy.jumped(),
        (policy) => _play(policy, const Duration(seconds: 31)),
      ]) {
        final policy = _playing(['a.test', 'b.test']);
        _fail(policy);
        policy.checked(0, _gone(403));
        _wake(policy);
        policy
          ..checked(0, _answers)
          ..opened(source: 0, live: false)
          ..pictured();
        again(policy);
        _fail(policy);
        policy.checked(0, _gone(403));
        expect(policy.nextDue!.difference(_now), const Duration(seconds: 5));
      }
    });

    _test('what has never played is not waited for', () {
      final unseen = _opening(['a.test', 'b.test']);
      _fail(unseen);
      expect(unseen.checked(0, _gone(403)), _failsOverTo(1));
    });

    _test('one whose engine was made to let it go is asked by nobody until it '
        'opens again', () {
      final policy = _playing(['a.test', 'b.test'])
        ..engineTries(FailureKind.expired, torrent: false)
        ..failed(FailureSign.stalled, detail: 'playback error');
      _engineAsks(policy, 40);
      policy.engineLetGo();
      expect(policy.engineHolds, isFalse);
      expect(policy.nextDue, isNull);

      policy.opened(source: 0, live: false);
      expect(_fail(policy), _checks(0));
      expect(policy.checked(0, _gone(403)), _carry);
      expect(policy.nextDue!.difference(_now), const Duration(seconds: 5));
    });

    _test('an engine that asks again by itself is waited for, and its asking '
        'counts as ours, as long as it went on', () {
      const all = [5, 10, 15, 20];
      for (final (seconds, left) in [
        (1, all),
        (6, [10, 15, 20]),
        (25, [15, 20]),
        (40, [20]),
        (60, <int>[]),
      ]) {
        final policy = _playing(['a.test', 'b.test'])
          ..engineTries(FailureKind.expired, torrent: false)
          ..failed(FailureSign.stalled, detail: 'playback error');
        _engineAsks(policy, seconds);
        policy
          ..engineGaveUp()
          ..failed(FailureSign.engineError, detail: 'playback error');
        for (final wait in left) {
          expect(policy.checked(0, _gone(403)), _carry, reason: '$seconds s');
          expect(
            policy.nextDue!.difference(_now).inSeconds,
            wait,
            reason: '$seconds s',
          );
          expect(_wake(policy), _checks(0));
        }
        expect(
          policy.checked(0, _gone(403)),
          _failsOverTo(1),
          reason: '$seconds s',
        );
      }
    });

    _test('nobody but the engine asks its server while that does', () {
      // The engine speaks before the picture stands, or after it.
      for (final first in [true, false]) {
        void asks(RecoveryPolicy policy, FailureKind kind) =>
            policy.engineTries(kind, torrent: false);
        final policy = _playing(['a.test', 'b.test']);
        if (first) asks(policy, FailureKind.expired);
        final step = policy.failed(FailureSign.stalled, detail: 'stalled');
        if (first) {
          expect(step, _waits(RecoveryLabel.reconnecting));
        } else {
          expect(step, _checks(0));
          asks(policy, FailureKind.expired);
          expect(policy.checked(0, _gone(403)), _carry);
        }
        expect(policy.engineIsRefused, isTrue);
        expect(policy.phase, RecoveryPhase.waiting);
        expect(policy.label, RecoveryLabel.reconnecting);
        expect(policy.nextDue, isNull);

        // Our network goes and comes back, and the viewer too.
        policy.connectivity(online: false);
        expect(policy.label, RecoveryLabel.waitingForNetwork);
        policy.connectivity(online: true);
        expect(policy.nextDue, isNull);
        policy
          ..foreground(visible: false)
          ..foreground(visible: true);
        expect(policy.nextDue, isNull);

        // It is let in, or then the line is cut: that is watched as ever.
        if (first) {
          asks(policy, FailureKind.network);
        } else {
          policy.engineIsLetIn();
        }
        expect(policy.engineIsRefused, isFalse);
        expect(policy.engineHolds, isTrue);
        expect(policy.nextDue!.difference(_now), const Duration(seconds: 2));
        expect(_wake(policy), _checks(0));
      }
    });

    _test('a refusal outlasts the loaded film that plays on over it', () {
      final policy = _playing(['a.test', 'b.test'])
        ..engineTries(FailureKind.expired, torrent: false);
      _play(policy, const Duration(seconds: 100));
      expect(policy.engineIsRefused, isTrue);
      expect(policy.engineStands(waitedFor: true, seeks: 0), isFalse);

      // Its minute begins as the picture stands.
      expect(
        policy.failed(FailureSign.stalled, detail: 'stalled'),
        _waits(RecoveryLabel.reconnecting),
      );
      _engineAsks(policy, 60);
      expect(policy.engineHolds, isTrue);
      policy
        ..engineGaveUp()
        ..failed(FailureSign.engineError, detail: 'playback error');
      expect(policy.checked(0, _gone(403)), _failsOverTo(1));

      final let = _playing(['a.test'])
        ..engineTries(FailureKind.expired, torrent: false)
        ..engineIsLetIn()
        ..moved();
      expect(let.engineHolds, isFalse);
    });

    _test('an answer ends the wait for a network under a refusal, though the '
        'device never said that it is back', () {
      final policy = _playing(['a.test'])
        ..engineTries(FailureKind.expired, torrent: false)
        ..failed(FailureSign.stalled, detail: 'stalled');
      expect(
        policy.connectivity(online: false),
        _waits(RecoveryLabel.waitingForNetwork),
      );
      expect(_wake(policy), _checks(0));
      expect(policy.checked(0, _noAnswer), _carry);
      expect(policy.label, RecoveryLabel.waitingForNetwork);
      expect(_wake(policy), _checks(0), reason: 'it goes on looking');
      policy.checked(0, _gone(403));
      expect(policy.label, RecoveryLabel.reconnecting);
      expect(policy.nextDue, isNull, reason: 'the engine asks');
    });

    _test("so does the engine's word that the server refuses it", () {
      final policy = _playing(['a.test'])
        ..failed(FailureSign.stalled, detail: 'stalled')
        ..connectivity(online: false);
      expect(policy.label, RecoveryLabel.waitingForNetwork);
      policy.engineTries(FailureKind.expired, torrent: false);
      expect(policy.label, RecoveryLabel.reconnecting);
    });

    _test('what our own check finds under a hold is left to the engine', () {
      final policy = _playing(['a.test', 'b.test'])
        ..engineTries(FailureKind.network, torrent: false);
      expect(_fail(policy, FailureSign.stalled), _checks(0));
      expect(policy.checked(0, _gone(403)), _waits(RecoveryLabel.reconnecting));
      expect(policy.engineIsRefused, isTrue);
      expect(policy.nextDue, isNull);

      // What is gone is gone for the engine too.
      final gone = _playing(['a.test', 'b.test'])
        ..engineTries(FailureKind.network, torrent: false);
      _fail(gone, FailureSign.stalled);
      expect(gone.checked(0, _gone(404)), _carry);
      expect(_wake(gone), _checks(0));
      expect(gone.checked(0, _gone(404)), _failsOverTo(1));
    });

    _test('gone with nowhere to go gives up', () {
      final policy = _playing(['a.test']);
      _fail(policy);

      expect(_isGone(policy), _givesUp(GiveUpCause.noSourceLeft));
    });
  });

  group('busy', () {
    /// The waits between the asks of [policy], whose server is busy each time and
    /// asks for [retryAfter], until another source opens.
    List<int> waits(RecoveryPolicy policy, [Duration? retryAfter]) {
      final waits = <int>[];
      while (true) {
        final step = policy.checked(0, _busy(retryAfter));
        if (step is! Carry) {
          expect(step, _failsOverTo(1));
          return waits;
        }
        waits.add(policy.nextDue!.difference(_now).inSeconds);
        expect(_wake(policy), _checks(0));
      }
    }

    _test('a busy server is asked again for a minute, then the next source '
        'opens', () {
      for (final live in [false, true]) {
        final policy = _playing(['a.test', 'b.test'], live: live);
        _fail(policy);
        expect(waits(policy), [1, 2, 4, 8, 8, 8, 8, 8, 8]);
      }
      final policy = _playing(['a.test', 'b.test']);
      _fail(policy);
      expect(waits(policy, const Duration(seconds: 30)), [30, 30]);
    });

    _test('a jump gives it its minute again', () {
      final policy = _playing(['a.test', 'b.test']);
      _fail(policy);
      for (var i = 0; i < 4; i++) {
        policy.checked(0, _busy());
        _wake(policy);
      }
      expect(policy.checked(0, _answers), _reopens(0));
      policy
        ..opened(source: 0, live: false)
        ..pictured();
      _play(policy, const Duration(seconds: 10));
      policy.jumped();
      _fail(policy);
      expect(waits(policy), [1, 2, 4, 8, 8, 8, 8, 8, 8]);
    });

    _test('the time its answers take is part of that minute', () {
      final policy = _playing(['a.test', 'b.test']);
      _fail(policy);
      const slow = CheckResult(
        kind: CheckClass.busy,
        outcome: ProbeOutcome.unhealthy,
        status: 503,
        elapsed: Duration(seconds: 15),
      );
      var asks = 0;
      while (policy.checked(0, slow) is Carry) {
        asks++;
        _wake(policy);
      }
      // 15 + 1, 15 + 2, 15 + 4: the next answer is past the minute.
      expect(asks, 3);
    });

    _test('the minute goes on where the source opens and fails again, and the '
        "engine's own asking is part of it", () {
      final again = _playing(['a.test', 'b.test']);
      _fail(again);
      for (var i = 0; i < 4; i++) {
        again.checked(0, _busy());
        _wake(again);
      }
      expect(again.checked(0, _answers), _reopens(0));
      again
        ..opened(source: 0, live: false)
        ..pictured();
      _fail(again);
      expect(waits(again), [8, 8, 8, 8, 8]);

      for (final (seconds, left) in [
        (10, [1, 2, 4, 8, 8, 8, 8, 8]),
        (45, [1, 2, 4, 8]),
        (60, <int>[]),
      ]) {
        final policy = _playing(['a.test', 'b.test'])
          ..engineTries(FailureKind.network, torrent: false)
          ..failed(FailureSign.stalled, detail: 'stalled');
        _engineAsks(policy, seconds);
        policy
          ..engineGaveUp()
          ..failed(FailureSign.engineError, detail: 'playback error');
        expect(waits(policy), left, reason: '$seconds s');
      }
    });

    _test('a Retry-After longer than the schedule is waited out', () {
      final policy = _playing(['a.test']);
      _fail(policy);

      policy.checked(0, _busy(const Duration(seconds: 6)));
      expect(policy.nextDue!.difference(_now), const Duration(seconds: 6));
    });

    _test('a Retry-After shorter than the schedule is not', () {
      final policy = _playing(['a.test']);
      _fail(policy);
      policy.checked(0, _busy());
      _wake(policy);

      policy.checked(0, _busy(const Duration(seconds: 1)));
      expect(policy.nextDue!.difference(_now), const Duration(seconds: 2));
    });

    _test('a Retry-After past 30 s fails over at once', () {
      final policy = _playing(['a.test', 'b.test']);
      _fail(policy);

      expect(
        policy.checked(0, _busy(const Duration(seconds: 31))),
        _failsOverTo(1),
      );
    });

    _test('unless there is nothing else: it is asked after 30 s', () {
      final policy = _playing(['a.test']);
      _fail(policy);
      expect(policy.checked(0, _busy(const Duration(seconds: 45))), _carry);
      expect(policy.nextDue!.difference(_now), const Duration(seconds: 30));
      expect(_wake(policy), _checks(0));
      expect(policy.checked(0, _answers), _reopens(0));
    });

    _test('an answer after busy reopens at once', () {
      final policy = _playing(['a.test']);
      _fail(policy);
      policy.checked(0, _busy());
      _wake(policy);

      expect(policy.checked(0, _answers), _reopens(0));
    });
  });

  group('never played', () {
    _test('a source that never played and answers fails over at once', () {
      final policy = _opening(['a.test', 'b.test']);

      expect(_fail(policy), _checks(0));
      expect(policy.label, RecoveryLabel.none);
      expect(policy.checked(0, _answers), _failsOverTo(1));
    });

    _test('no answer while another host answers fails over at once', () {
      final policy = _opening(['a.test', 'b.test']);
      _fail(policy);

      expect(policy.checked(0, _noAnswer), _checks(1));
      expect(policy.checked(1, _answers), _failsOverTo(1));
    });

    _test('and where that one is down too, to the next that answers', () {
      final policy = _opening(['a.test', 'b.test', 'b.test', 'c.test']);
      _fail(policy);

      expect(policy.checked(0, _noAnswer), _checks(1));
      expect(policy.checked(1, _noAnswer), _checks(3));
      expect(policy.checked(3, _answers), _failsOverTo(3));
      expect(policy.isFailed(1), isFalse, reason: 'it has its turn later');
    });

    _test('no answer waits while the device is offline', () {
      final policy = _opening(['a.test', 'b.test'])
        ..connectivity(online: false);

      expect(_fail(policy), _waits(RecoveryLabel.waitingForNetwork));
      for (var i = 0; i < 12; i++) {
        _wake(policy);
        expect(policy.checked(0, _noAnswer), _carry);
      }
      expect(policy.isFailed(0), isFalse);
    });

    _test('with no witness it waits 30 s, then gives up with one source', () {
      final policy = _opening(['a.test']);
      _fail(policy);
      expect(policy.checked(0, _noAnswer), _carry);
      final began = _now;

      RecoveryStep last = const Carry();
      while (last is Carry) {
        _wake(policy);
        last = policy.checked(0, _noAnswer);
      }
      expect(last, _givesUp(GiveUpCause.noSourceLeft));
      expect(_now.difference(began), const Duration(seconds: 30));
    });

    _test('a certificate nobody can trust fails over at once', () {
      final policy = _opening(['a.test', 'b.test']);
      _fail(policy);
      expect(policy.checked(0, _untrusted), _failsOverTo(1));

      final alone = _opening(['a.test']);
      _fail(alone);
      expect(alone.checked(0, _untrusted), _givesUp(GiveUpCause.noSourceLeft));
    });

    _test('but not one that has played: the network may want a login', () {
      final policy = _playing(['a.test', 'b.test']);
      _fail(policy);
      expect(policy.checked(0, _untrusted), isNot(_failsOverTo(1)));
      expect(policy.isFailed(0), isFalse);
    });

    _test('nobody there ends it at once, with all that comes from the same '
        'server', () {
      final policy = _opening(['a.test', 'a.test', 'b.test']);
      _fail(policy);
      expect(policy.checked(0, _noAnswer), _checks(2));
      expect(_fail(policy, FailureSign.nobodyThere), _failsOverTo(2));
      expect(
        [for (var i = 0; i < 3; i++) policy.isFailed(i)],
        [true, true, false],
      );

      final alone = _opening(['a.test', 'a.test']);
      expect(
        _fail(alone, FailureSign.nobodyThere),
        _givesUp(GiveUpCause.noSourceLeft),
        reason: 'the engine may still be at it',
      );
    });

    _test('nobody there leaves the last turn to one that a server had turned '
        'away', () {
      final policy = _opening(['a.test', 'b.test']);
      _fail(policy);
      expect(policy.checked(0, _busy()), _failsOverTo(1));
      policy.opened(source: 1, live: false);
      _pass(const Duration(seconds: 2));
      expect(_fail(policy, FailureSign.nobodyThere), _carry);
      expect(_wake(policy), _failsOverTo(0));
    });

    _test('nobody there is no word against what has played, nor without a '
        'network', () {
      expect(
        _fail(_playing(['a.test', 'b.test']), FailureSign.nobodyThere),
        _carry,
      );
      final offline = _opening(['a.test'])..connectivity(online: false);
      expect(_fail(offline, FailureSign.nobodyThere), _carry);
      expect(offline.isFailed(0), isFalse);
    });

    _test('with a witness that does not answer either it waits 30 s, then '
        'fails over', () {
      final policy = _opening(['a.test', 'b.test']);
      _fail(policy);
      policy.checked(0, _noAnswer);
      policy.checked(1, _noAnswer);

      RecoveryStep last = const Carry();
      while (last is! FailOverTo) {
        final step = _wake(policy) as RunCheck;
        last = policy.checked(step.source, _noAnswer);
      }
      expect(last, _failsOverTo(1));
    });

    _test('one that never played and answers after a network wait opens '
        'again, behind the start-up view', () {
      // A film opened while offline: the network coming back says nothing
      // against the source (rows 2 and 4; P1 Part 3 review, finding 2).
      final policy = _opening(['a.test'])..connectivity(online: false);

      expect(_fail(policy), _waits(RecoveryLabel.waitingForNetwork));
      expect(policy.connectivity(online: true), _checks(0));
      expect(policy.checked(0, _answers), _reopens(0, keepPicture: false));
    });

    _test('so does one whose connection went with the network it was on', () {
      // The server answers at once, and that is no word against the source.
      final policy = _opening(['a.test', 'b.test']);

      expect(
        policy.failed(
          FailureSign.stalled,
          detail: 'network',
          networkChanged: true,
        ),
        _checks(0),
      );
      expect(policy.checked(0, _answers), _reopens(0, keepPicture: false));
    });

    _test('a film whose network changed opens again at no cost', () {
      final policy = _playing(['a.test', 'b.test']);

      for (var change = 0; change < 6; change++) {
        expect(
          policy.failed(
            FailureSign.stalled,
            detail: 'network',
            networkChanged: true,
          ),
          _checks(0),
        );
        expect(
          policy.checked(0, _answers),
          _reopens(0, keepPicture: true),
          reason: 'change $change',
        );
        policy.opened(source: 0, live: false);
      }
    });

    _test('so does one whose own server answers inside the 30 s wait', () {
      final policy = _opening(['a.test']);
      _fail(policy);
      expect(policy.checked(0, _noAnswer), _carry);

      expect(_wake(policy), _checks(0));
      expect(policy.checked(0, _answers), _reopens(0, keepPicture: false));
    });

    _test('a reopen of a source that has played is not a source that never '
        'played (Android, 2026-10-14)', () {
      final policy = _playing(['a.test'])
        // The step-down's reopen, failing during the outage before its
        // first picture.
        ..opened(source: 0, live: false);

      expect(_fail(policy), _checks(0));
      expect(policy.checked(0, _noAnswer), _waits(RecoveryLabel.reconnecting));
      expect(policy.isFailed(0), isFalse);
    });

    group('the only source left', () {
      _test(
        'opens again after 1 s and after 2 s more, and then it is over',
        () {
          for (final (source, status) in const [(0, 503), (1, null)]) {
            final policy = _opening([
              for (var i = 0; i <= source; i++) 'host$i.test',
            ]);
            // The last of two comes after the first.
            if (source == 1) {
              _lose(policy);
              expect(policy.checked(0, _answers), _failsOverTo(1));
              policy.opened(source: 1, live: false);
            }
            for (final seconds in const [1, 2]) {
              expect(_lose(policy, status: status), _checks(source));
              expect(policy.checked(source, _answers), _carry);
              expect(policy.label, RecoveryLabel.none);
              expect(policy.nextDue, _now.add(Duration(seconds: seconds)));
              expect(_wake(policy), _reopens(source, keepPicture: false));
              policy.opened(source: source, live: false);
            }
            _lose(policy, status: status);
            expect(
              policy.checked(source, _answers),
              _givesUp(GiveUpCause.noSourceLeft),
            );

            // Retry.
            policy
              ..reset()
              ..opened(source: source, live: false);
            _lose(policy, status: status);
            expect(policy.checked(source, _answers), _carry);
            expect(policy.nextDue, _now.add(const Duration(seconds: 1)));
          }
        },
      );

      _test('waits for as long as a busy server asks, up to 30 s', () {
        const second = Duration(seconds: 1);
        for (final (asked, wait) in const [
          (null, second),
          (Duration.zero, second),
          (Duration(seconds: 30), Duration(seconds: 30)),
        ]) {
          final policy = _opening(['a.test']);
          _lose(policy, status: 503);
          expect(policy.checked(0, _busy(asked)), _carry);
          expect(policy.nextDue, _now.add(wait));
          expect(_wake(policy), _reopens(0, keepPicture: false));
        }
        final policy = _opening(['a.test']);
        _lose(policy, status: 503);
        expect(
          policy.checked(0, _busy(const Duration(seconds: 31))),
          _givesUp(GiveUpCause.noSourceLeft),
        );
      });

      _test('is not tried again for what will be no different', () {
        for (final (kind, status) in const [
          (FailureKind.network, 401),
          (FailureKind.network, 404),
          (FailureKind.expired, 410),
          (FailureKind.unknown, null),
        ]) {
          final policy = _opening(['a.test']);
          _lose(policy, kind: kind, status: status);
          expect(
            policy.checked(0, _answers),
            _givesUp(GiveUpCause.noSourceLeft),
            reason: '${kind.name} $status',
          );
        }
        // The viewer has waited long enough for one that only stays silent, but
        // a server that answered so late may be better in a moment.
        for (final (status, seconds, then) in [
          (null, 20, _givesUp(GiveUpCause.noSourceLeft)),
          (null, 19, _carry),
          (503, 40, _carry),
        ]) {
          final policy = _opening(['a.test']);
          _pass(Duration(seconds: seconds));
          _lose(policy, status: status);
          expect(policy.checked(0, _answers), then, reason: '$status $seconds');
        }
        // What was said of one attempt says nothing of the next.
        final policy = _opening(['a.test']);
        _lose(policy);
        policy.checked(0, _answers);
        _wake(policy);
        policy.opened(source: 0, live: false);
        _fail(policy);
        expect(policy.checked(0, _answers), _givesUp(GiveUpCause.noSourceLeft));
        // No check reaches a torrent or a file.
        expect(
          _lose(_opening(['a.test'], uncheckable: 0)),
          _givesUp(GiveUpCause.noSourceLeft),
        );
      });

      _test('leaves the turn to whatever else there is', () {
        // The caller begins the film anew.
        final resort = _opening(['a.test'], lastResort: true);
        _lose(resort);
        expect(resort.checked(0, _answers), _givesUp(GiveUpCause.noSourceLeft));
        // A pick on trial goes back to what it interrupted.
        final trial = _playing(['a.test', 'b.test'])
          ..opened(source: 1, live: false, revertTo: 0);
        expect(_lose(trial), _failsOverTo(0, revert: true));
      });
    });
  });

  group('what ends a second time at one place', () {
    const length = Duration(minutes: 90);
    RecoveryStep ends(RecoveryPolicy policy, {bool missesMuch = true}) =>
        policy.endedAgain(
          length: length,
          missesMuch: missesMuch,
          detail: 'playback error',
        );
    Matcher endsHere({required bool cutShort}) => isA<EndHere>()
        .having((s) => s.length, 'length', length)
        .having((s) => s.cutShort, 'cutShort', cutShort);

    _test(
      'is over where little is missing, though another source is there',
      () {
        final policy = _playing(['a.test', 'b.test']);
        expect(ends(policy, missesMuch: false), endsHere(cutShort: false));
        expect(policy.phase, RecoveryPhase.watching);
      },
    );

    _test('goes on from another source where much is, also from one that no '
        'check has reached', () {
      for (final found in [
        null,
        ProbeOutcome.healthy,
        ProbeOutcome.unhealthy,
      ]) {
        final policy = _playing(['a.test', 'b.test']);
        if (found != null) policy.probed(1, found);
        expect(ends(policy), _failsOverTo(1), reason: '$found');
      }
    });

    _test('and is cut short where none can', () {
      expect(ends(_playing(['a.test'])), endsHere(cutShort: true));
      for (final found in [
        ProbeOutcome.gone,
        ProbeOutcome.notVideo,
        ProbeOutcome.unseekable,
      ]) {
        final policy = _playing(['a.test', 'b.test'])..probed(1, found);
        expect(ends(policy), endsHere(cutShort: true), reason: '$found');
      }
    });

    _test('one that a server had turned away has its last turn first', () {
      final policy = _opening(['a.test', 'b.test']);
      _fail(policy);
      expect(policy.checked(0, _busy()), _failsOverTo(1));
      policy
        ..opened(source: 1, live: false)
        ..pictured();
      _pass(const Duration(seconds: 2));
      expect(ends(policy), _carry);
      expect(_wake(policy), _failsOverTo(0));
    });

    _test('and is cut short as well where the others turn out to have no more '
        'of it', () {
      final policy = _playing(['a.test', 'b.test', 'c.test']);
      expect(ends(policy), _failsOverTo(1));
      policy.opened(source: 1, live: false);
      _fail(policy);
      expect(policy.checked(1, _answers), _failsOverTo(2));
      policy.opened(source: 2, live: false);
      _fail(policy);
      expect(policy.checked(2, _gone(404)), endsHere(cutShort: true));
      expect(policy.phase, RecoveryPhase.watching);
    });

    _test('but one that has played on from there fails like any other', () {
      final policy = _playing(['a.test', 'b.test']);
      expect(ends(policy), _failsOverTo(1));
      policy
        ..opened(source: 1, live: false)
        ..pictured();
      _play(policy, const Duration(seconds: 31));
      _fail(policy);
      expect(_isGone(policy, source: 1), isNot(isA<EndHere>()));
    });

    _test('a viewer who goes back in it has recovery with them', () {
      final policy = _playing(['a.test']);
      expect(ends(policy), endsHere(cutShort: true));
      _play(policy, const Duration(seconds: 5));
      expect(_fail(policy), _checks(0));
    });

    _test('or while another source waits for its last turn: then it stays '
        'theirs', () {
      final policy = _opening(['a.test', 'b.test']);
      _fail(policy);
      expect(policy.checked(0, _busy()), _failsOverTo(1));
      policy
        ..opened(source: 1, live: false)
        ..pictured();
      expect(ends(policy), _carry);
      _play(policy, const Duration(seconds: 5));
      expect(policy.nextDue, isNull);
      expect(_fail(policy), _checks(1));
    });
  });

  group('before the failed screen', () {
    _test('the one that is free first comes first', () {
      final policy = _opening(['a.test', 'b.test', 'c.test']);
      for (final (source, answer) in [
        (0, _busy(const Duration(seconds: 25))),
        (1, _gone(403)),
      ]) {
        _fail(policy);
        expect(policy.checked(source, answer), _failsOverTo(source + 1));
        policy.opened(source: source + 1, live: false);
      }
      _pass(const Duration(seconds: 6));
      _fail(policy);
      expect(policy.checked(2, _gone(404)), _failsOverTo(1));
    });

    _test(
      'a last turn that the network keeps from coming is still to come',
      () {
        final policy = _opening(['a.test', 'b.test']);
        _fail(policy);
        expect(policy.checked(0, _busy()), _failsOverTo(1));
        policy.opened(source: 1, live: false);
        _fail(policy);
        expect(policy.checked(1, _gone(404)), _carry);
        expect(
          policy.connectivity(online: false),
          _waits(RecoveryLabel.waitingForNetwork),
        );
        _pass(const Duration(seconds: 1));
        expect(policy.connectivity(online: true), _checks(1));
        expect(policy.checked(1, _gone(404)), _carry);
        expect(_wake(policy), _failsOverTo(0));
      },
    );

    _test('its last turn is over with its picture: refused after that it is '
        'waited for as ever', () {
      final policy = _opening(['a.test']);
      _fail(policy);
      expect(policy.checked(0, _gone(403)), _carry);
      expect(_wake(policy), _reopens(0, keepPicture: false));
      policy
        ..opened(source: 0, live: false)
        ..pictured();
      _fail(policy);
      expect(policy.checked(0, _answers), _carry);
      expect(_wake(policy), _reopens(0));
      policy.opened(source: 0, live: false);
      _fail(policy);
      expect(policy.checked(0, _gone(403)), _carry);
      expect(policy.nextDue!.difference(_now), const Duration(seconds: 5));
    });

    _test('what was refused or busy has one more turn, in the order of the '
        'list', () {
      final policy = _opening(['a.test', 'b.test', 'c.test', 'd.test']);
      RecoveryStep fails(int source, CheckResult answer) {
        expect(_fail(policy), _checks(source));
        return policy.checked(source, answer);
      }

      void opens(int source) => policy.opened(source: source, live: false);

      expect(fails(0, _gone(404)), _failsOverTo(1));
      opens(1);
      expect(fails(1, _busy()), _failsOverTo(2));
      opens(2);
      expect(fails(2, _gone(403)), _failsOverTo(3));
      opens(3);
      _pass(const Duration(seconds: 3));
      expect(fails(3, _gone(410)), _carry);
      expect(policy.nextDue, _now.add(const Duration(seconds: 2)));
      expect(_wake(policy), _failsOverTo(1));
      opens(1);
      expect(fails(1, _busy()), _failsOverTo(2));
      opens(2);
      expect(fails(2, _gone(403)), _givesUp(GiveUpCause.noSourceLeft));

      // Retry begins from the top.
      policy.candidatesChanged([
        for (final host in ['a.test', 'b.test', 'c.test', 'd.test'])
          RecoveryCandidate(authority: host),
      ]);
      opens(0);
      expect(fails(0, _gone(403)), _failsOverTo(1));
    });

    _test('the only one there is opens again after 5 s, and then as late as '
        'its server asks', () {
      for (final (answer, seconds) in [
        (_gone(403), 5),
        (_busy(const Duration(seconds: 2)), 5),
        (_busy(const Duration(seconds: 20)), 20),
      ]) {
        final policy = _opening(['a.test']);
        _fail(policy);
        expect(policy.checked(0, answer), _carry);
        expect(policy.nextDue, _now.add(Duration(seconds: seconds)));
        expect(_wake(policy), _reopens(0, keepPicture: false));
        policy.opened(source: 0, live: false);
        _fail(policy);
        expect(policy.checked(0, answer), _givesUp(GiveUpCause.noSourceLeft));
      }
      final policy = _opening(['a.test']);
      _fail(policy);
      expect(
        policy.checked(0, _busy(const Duration(seconds: 31))),
        _givesUp(GiveUpCause.noSourceLeft),
      );
    });

    _test(
      'the only one there is opens once more, at once, when its server gives '
      'our check the film right after a refusal',
      () {
        // With its last turn before that, and without.
        for (final hadLastTurn in [true, false]) {
          final policy = _opening(['a.test']);
          RecoveryStep refused(CheckResult answer) {
            final step = _lose(policy, kind: FailureKind.expired, status: 403);
            expect(step, _checks(0));
            return policy.checked(0, answer);
          }

          if (hadLastTurn) {
            expect(refused(_gone(403)), _carry);
            expect(_wake(policy), _reopens(0, keepPicture: false));
            policy.opened(source: 0, live: false);
          }
          expect(refused(_answers), _reopens(0, keepPicture: false));
          policy.opened(source: 0, live: false);
          expect(refused(_answers), _givesUp(GiveUpCause.noSourceLeft));
        }
      },
    );

    _test('and not for a page in its place, a number that brings nothing, a '
        'link that is gone, or where another source is left', () {
      const page = CheckResult(
        kind: CheckClass.answers,
        outcome: ProbeOutcome.notVideo,
        status: 200,
      );
      for (final (status, answer, hosts, then) in [
        (403, page, ['a.test'], _givesUp(GiveUpCause.noSourceLeft)),
        for (final number in [401, 403, 410, 416, null])
          (
            403,
            CheckResult(
              kind: CheckClass.answers,
              outcome: ProbeOutcome.healthy,
              status: number,
            ),
            ['a.test'],
            _givesUp(GiveUpCause.noSourceLeft),
          ),
        (404, _answers, ['a.test'], _givesUp(GiveUpCause.noSourceLeft)),
        (403, _answers, ['a.test', 'b.test'], _failsOverTo(1)),
      ]) {
        final policy = _opening(hosts);
        _lose(policy, kind: FailureKind.expired, status: status);
        expect(policy.checked(0, answer), then, reason: '$status, $hosts');
      }
    });

    _test('one that has played is not waited for a second time as long', () {
      final policy = _playing(['a.test', 'b.test']);
      _fail(policy);
      var step = policy.checked(0, _gone(403));
      while (step is Carry) {
        expect(_wake(policy), _checks(0));
        step = policy.checked(0, _gone(403));
      }
      expect(step, _failsOverTo(1));
      policy.opened(source: 1, live: false);
      _pass(const Duration(seconds: 5));
      _fail(policy);
      expect(policy.checked(1, _gone(404)), _failsOverTo(0));
      policy.opened(source: 0, live: false);
      _fail(policy);
      expect(policy.checked(0, _gone(403)), _givesUp(GiveUpCause.noSourceLeft));
    });

    _test('one that a check refused while it opened comes too, and a real '
        'stretch of playing gives all of them their turn again', () {
      final policy = _opening(['a.test', 'b.test'])
        ..probed(1, ProbeOutcome.healthy)
        ..heard(0, _gone(403));
      expect(
        _fail(policy, FailureSign.unreachableWhileOpening),
        _failsOverTo(1),
      );
      policy.opened(source: 1, live: false);
      _pass(const Duration(seconds: 5));
      _fail(policy);
      expect(policy.checked(1, _gone(404)), _failsOverTo(0));
      policy
        ..opened(source: 0, live: false)
        ..pictured();
      _play(policy, const Duration(seconds: 40));
      policy.engineFailed(FailureKind.source);
      _fail(policy);
      var step = policy.checked(0, _gone(404));
      while (step is Carry) {
        _wake(policy);
        step = policy.checked(0, _gone(404));
      }
      expect(step, isA<GiveUp>(), reason: 'a link that is gone has no turn');
    });
  });

  group('a part of the film that its server refuses', () {
    _test('is left out at its first 404, by 12, 24 and 36 s, and then another '
        'source has its turn', () {
      for (final (hosts, then) in [
        (['a.test', 'b.test'], _failsOverTo(1)),
        (['a.test'], _carry),
      ]) {
        final policy = _playing(hosts);
        for (final to in const [612, 624, 636]) {
          _leaps(policy, to: to);
        }
        expect(policy.reopens, 3);
        expect(_refuse(policy), then);
      }
    });

    _test('is asked for again where nothing else has the film, after 5, 10 and '
        '15 s, and before that for a new link', () {
      final policy = _playing(['a.test']);
      for (final to in const [612, 624, 636]) {
        expect(policy.leapsInVain, isFalse);
        _leaps(policy, to: to);
      }
      policy.engineFailed(
        FailureKind.network,
        status: 404,
        film: (at: const Duration(seconds: 600), length: _long),
      );
      expect(policy.leapsInVain, isTrue);
      for (final seconds in const [5, 10, 15]) {
        _staysAt(policy, seconds: seconds);
        expect(policy.leapsInVain, isFalse);
      }
      // A whole minute may be missing.
      _leaps(policy, to: 672);
      expect(policy.leapsInVain, isFalse);
      expect(_refuse(policy), _givesUp(GiveUpCause.noSourceLeft));
    });

    _test('is no whole minute where the film has no more than that left', () {
      const length = Duration(seconds: 672);
      final policy = _playing(['a.test']);
      for (final to in const [612, 624, 636]) {
        _leaps(policy, length: length, to: to);
      }
      for (final seconds in const [5, 10, 15]) {
        _staysAt(policy, length: length, seconds: seconds);
      }
      expect(
        _refuse(policy, length: length),
        _givesUp(GiveUpCause.noSourceLeft),
      );
    });

    _test('is asked for as often again once the film has played there', () {
      final policy = _playing(['a.test']);
      for (final to in const [612, 624, 636]) {
        _leaps(policy, to: to);
      }
      _staysAt(policy, seconds: 5);
      policy.pictured();
      for (var second = 0; second < 40; second++) {
        _pass(const Duration(seconds: 1));
        policy.moved();
      }
      for (final to in const [652, 664, 676]) {
        _leaps(policy, at: 640, to: to);
      }
      _staysAt(policy, at: 640, seconds: 5);
    });

    _test('goes on as far behind it where the engine only waits there', () {
      for (final (status, sign) in const [
        (404, FailureSign.engineError),
        (403, FailureSign.neverStarted),
      ]) {
        final policy = _playing(['a.test']);
        if (status == 403) _staysAt(policy, status: status, seconds: 1);
        _leaps(policy, status: status, to: 612);
        RecoveryStep silent({int seconds = 20, int at = 600}) {
          _pass(Duration(seconds: seconds));
          policy.engineFailed(
            sign == FailureSign.neverStarted
                ? FailureKind.unknown
                : FailureKind.network,
            film: (at: Duration(seconds: at), length: Duration.zero),
          );
          expect(_fail(policy, sign), _checks(0));
          return policy.checked(0, _answers);
        }

        expect(silent(), _reopensAt(624), reason: '$status');
        policy.opened(source: 0, live: false);
        // One bad moment, and the silence of another place.
        expect(silent(seconds: 19), _carry);
        expect(_wake(policy), _reopensAt(null));
        policy.opened(source: 0, live: false);
        expect(silent(at: 900), _carry);
      }
    });

    _test('is left out before the first picture too where nothing else is left '
        'to play: a viewer has come back to the place before it', () {
      RecoveryStep back(
        RecoveryPolicy policy, {
        int status = 404,
        int at = 600,
      }) {
        final step = _refuse(policy, status: status, at: at);
        expect(policy.leapsNext, step is ReopenSource);
        return step;
      }

      final policy = _opening(['a.test']);
      for (final to in const [612, 624, 636, 672]) {
        expect(
          back(policy),
          isA<ReopenSource>()
              .having((s) => s.pastHole, 'pastHole', Duration(seconds: to))
              .having((s) => s.keepPicture, 'keepPicture', isFalse),
        );
        policy.opened(source: 0, live: false);
      }
      expect(_refuse(policy), _givesUp(GiveUpCause.noSourceLeft));

      expect(back(_opening(['a.test', 'b.test'])), _failsOverTo(1));
      for (final step in [
        back(_opening(['a.test']), at: 0),
        back(_opening(['a.test'], lastResort: true)),
        _refuse(_opening(['a.test']), length: Duration.zero),
      ]) {
        expect(step, _givesUp(GiveUpCause.noSourceLeft));
      }

      // One that is refused with a 403 opens once more as it is.
      final refused = _opening(['a.test']);
      expect(
        _refuse(refused, status: 403),
        isA<ReopenSource>().having((s) => s.pastHole, 'pastHole', isNull),
      );
      expect(refused.leapsNext, isFalse);
      refused.opened(source: 0, live: false);
      expect(back(refused, status: 403), _givesUp(GiveUpCause.noSourceLeft));
    });

    _test('ends the film when nothing of it is left behind that', () {
      const length = Duration(seconds: 625);
      final ends = isA<EndHere>().having((s) => s.length, 'length', length);
      // Nobody wants another source for the last seconds.
      for (final hosts in [
        ['a.test'],
        ['a.test', 'b.test'],
      ]) {
        for (final at in const [613, 624]) {
          final policy = _playing(hosts);
          expect(_refuse(policy, at: at, length: length), ends);
          expect(policy.phase, RecoveryPhase.watching);
          expect(policy.nextDue, isNull);
        }
      }
      for (final (hosts, then) in [
        (['a.test'], ends),
        (['a.test', 'b.test'], _failsOverTo(1)),
      ]) {
        final policy = _playing(hosts);
        _leaps(policy, length: length, to: 612);
        _leaps(policy, length: length, to: 624);
        expect(_refuse(policy, length: length), then);
      }
      // One that has shown nothing hasn't been watched.
      expect(
        _refuse(_opening(['a.test']), at: 620, length: length),
        _givesUp(GiveUpCause.noSourceLeft),
      );
    });

    _test('with another refusal the same place is tried again first', () {
      for (final status in const [401, 403, 410]) {
        final policy = _playing(['a.test']);
        _staysAt(policy, status: status, seconds: 1);
        _leaps(policy, status: status, to: 612);
        _leaps(policy, status: status, to: 624);
      }
    });

    _test('or with a new link, of which no failure tells', () {
      final policy = _playing(['a.test'])
        ..engineFailed(
          FailureKind.expired,
          status: 403,
          film: (at: const Duration(minutes: 10), length: _long),
        )
        ..addressesChanged(const [RecoveryCandidate(authority: 'a.test')])
        ..opened(source: 0, live: false);
      // It has shown nothing, and knows no length.
      _leaps(policy, status: 403, length: Duration.zero, to: 612);
    });

    _test('is the same one within 3 s of film, until the film has played '
        'on', () {
      for (final (at, to) in const [(597, 612), (603, 615)]) {
        final policy = _playing(['a.test']);
        _staysAt(policy, status: 403, seconds: 1);
        _leaps(policy, status: 403, at: at, to: to);
      }
      for (final at in const [596, 604]) {
        final policy = _playing(['a.test']);
        _staysAt(policy, status: 403, seconds: 1);
        _staysAt(policy, status: 403, at: at, seconds: 2);
      }
      for (final (seconds, on) in const [(3, false), (4, true)]) {
        final policy = _playing(['a.test']);
        _staysAt(policy, status: 403, seconds: 1);
        _play(policy, Duration(seconds: seconds));
        if (on) {
          _staysAt(policy, status: 403, seconds: 2);
        } else {
          _leaps(policy, status: 403, to: 612);
        }
      }
    });

    _test('is no other failure, at the same place either', () {
      for (final status in const [500, 503, null]) {
        final policy = _playing(['a.test']);
        _staysAt(policy, status: 403, seconds: 1);
        policy.engineFailed(
          FailureKind.network,
          status: status,
          film: (at: const Duration(minutes: 10), length: _long),
        );
        _fail(policy);
        expect(policy.checked(0, _answers), _carry);
        expect(_wake(policy), _reopensAt(null));
        // Nor does what was said of one attempt count for the next.
        policy.opened(source: 0, live: false);
        _fail(policy);
        expect(policy.checked(0, _answers), _carry);
      }
    });

    _test('is left out only when the server answers', () {
      RecoveryPolicy refused() {
        final policy = _playing(['a.test'])
          ..engineFailed(
            FailureKind.network,
            status: 404,
            film: (at: const Duration(minutes: 10), length: _long),
          );
        expect(_fail(policy), _checks(0));
        return policy;
      }

      expect(_isGone(refused()), _givesUp(GiveUpCause.noSourceLeft));
      // A server that was away: that may be all there was.
      for (final away in [_noAnswer, _busy()]) {
        final policy = refused()..checked(0, away);
        expect(_wake(policy), _checks(0));
        expect(policy.checked(0, _answers), _reopensAt(null));
      }
    });

    _test('is left out of a film alone, whose end lies behind it', () {
      // A file, and a channel.
      final file = _playing(['a.test'])
        ..engineFailed(FailureKind.network, status: 404);
      _fail(file);
      expect(file.checked(0, _answers), _carry);
      expect(_wake(file), _reopensAt(null));
      expect(
        _refuse(_playing(['a.test'], live: true)),
        _carry,
        reason: 'a channel reconnects',
      );
      // One that has shown no picture is no way to go on, and a new link may
      // still help it.
      final unseen = _opening(['a.test', 'b.test']);
      expect(_refuse(unseen), _failsOverTo(1));
      expect(unseen.leapsNext, isFalse);

      // Nobody knows where its end is.
      _staysAt(_playing(['a.test']), length: Duration.zero, seconds: 1);
    });

    _test('can be one of several: three without 30 s of film between them, '
        'and each from its own place', () {
      final policy = _playing(['a.test']);
      _leaps(policy, to: 612);
      policy.pictured();
      _play(policy, const Duration(seconds: 20));
      _leaps(policy, at: 632, to: 644);
      _leaps(policy, at: 632, to: 656);
      _play(policy, const Duration(seconds: 10));
      _staysAt(policy, at: 666, seconds: 1);

      _play(policy, const Duration(seconds: 31));
      for (final to in const [709, 721, 733]) {
        _leaps(policy, at: 697, to: to);
      }
      for (final seconds in const [5, 10, 15]) {
        _staysAt(policy, at: 697, seconds: seconds);
      }
      _leaps(policy, at: 697, to: 769);
      expect(_refuse(policy, at: 697), _givesUp(GiveUpCause.noSourceLeft));
    });

    _test('counts anew with another source and with Retry, and never past the '
        "session's cap", () {
      for (final anew in <void Function(RecoveryPolicy)>[
        (policy) => policy
          ..opened(source: 1, live: false)
          ..opened(source: 0, live: false),
        (policy) => policy
          ..reset()
          ..opened(source: 0, live: false),
      ]) {
        final policy = _playing(['a.test', 'b.test']);
        for (final to in const [612, 624, 636]) {
          _leaps(policy, to: to);
        }
        anew(policy);
        _leaps(policy, to: 612);
      }

      final policy = _playing(['a.test']);
      for (var i = 0; i < 20; i++) {
        _leaps(policy, to: 612);
        policy.pictured();
        _play(policy, const Duration(seconds: 31));
      }
      expect(_refuse(policy), _givesUp(GiveUpCause.sessionCap));
    });
  });

  group('live', () {
    _test('a live failure that answers reconnects 2 s later, keeping the '
        'picture', () {
      final policy = _playing(['a.test'], live: true);
      _fail(policy, FailureSign.falseEnd);
      policy.checked(0, _answers);

      expect(policy.nextDue!.difference(_now), const Duration(seconds: 2));
      expect(_wake(policy), _reopens(0, live: true));
    });

    _test('five reconnects without 30 s of playback fail over without '
        'another', () {
      final policy = _playing(['a.test', 'b.test'], live: true);
      for (var i = 0; i < 5; i++) {
        _fail(policy, FailureSign.falseEnd);
        policy.checked(0, _answers);
        expect(_wake(policy), _reopens(0, live: true));
        policy.opened(source: 0, live: true);
      }

      _fail(policy, FailureSign.falseEnd);
      expect(policy.checked(0, _answers), _failsOverTo(1));
    });

    _test('a live wait uses no reconnect', () {
      final policy = _playing(['a.test', 'b.test'], live: true);
      _fail(policy);
      policy.checked(0, _noAnswer);
      for (var i = 0; i < 20; i++) {
        _wake(policy);
        policy.checked(0, _noAnswer);
      }
      _wake(policy);
      expect(policy.checked(0, _answers), _reopens(0, live: true));
      policy.opened(source: 0, live: true);

      for (var i = 0; i < 4; i++) {
        _fail(policy);
        policy.checked(0, _answers);
        expect(_wake(policy), _reopens(0, live: true));
        policy.opened(source: 0, live: true);
      }
    });

    _test(
      'a live error, a live stall and a live false end share the budget',
      () {
        final policy = _playing(['a.test', 'b.test'], live: true);
        for (final sign in [
          FailureSign.engineError,
          FailureSign.stalled,
          FailureSign.falseEnd,
          FailureSign.engineError,
          FailureSign.stalled,
        ]) {
          _fail(policy, sign);
          policy.checked(0, _answers);
          _wake(policy);
          policy.opened(source: 0, live: true);
        }

        _fail(policy, FailureSign.falseEnd);
        expect(policy.checked(0, _answers), _failsOverTo(1));
      },
    );

    _test('30 s of live playback refill the reconnects', () {
      final policy = _playing(['a.test', 'b.test'], live: true);
      for (var i = 0; i < 5; i++) {
        _fail(policy, FailureSign.falseEnd);
        policy.checked(0, _answers);
        _wake(policy);
        policy.opened(source: 0, live: true);
      }
      _play(policy, const Duration(seconds: 30));

      _fail(policy, FailureSign.falseEnd);
      policy.checked(0, _answers);
      expect(_wake(policy), _reopens(0, live: true));
    });
  });

  group('budgets and the cap', () {
    _test('30 s of playback refill the attempts and the walk', () {
      final policy = _playing(['a.test', 'b.test']);
      for (var i = 0; i < 4; i++) {
        _failAnsweredReopened(policy);
      }
      _play(policy, const Duration(seconds: 30));

      expect(_failAnsweredReopened(policy), const Duration(seconds: 1));
    });

    _test('stalled or paused time is not healthy', () {
      final policy = _playing(['a.test', 'b.test']);
      for (var i = 0; i < 4; i++) {
        _failAnsweredReopened(policy);
      }
      // Moves 2 s apart for 40 s count 2 s each: 20 reports, 40 s healthy.
      // Moves 20 s apart count 2 s each too: 10 of them are 20 s.
      policy.moved();
      for (var i = 0; i < 10; i++) {
        _pass(const Duration(seconds: 20));
        policy.moved();
      }

      _fail(policy);
      expect(policy.checked(0, _answers), _failsOverTo(1));
    });

    _test(
      'a clock jump while playing adds at most one step of healthy time',
      () {
        final policy = _playing(['a.test', 'b.test']);
        for (var i = 0; i < 4; i++) {
          _failAnsweredReopened(policy);
        }
        policy.moved();
        _pass(const Duration(minutes: 10));
        policy.moved();

        _fail(policy);
        expect(policy.checked(0, _answers), _failsOverTo(1));
      },
    );

    _test(
      'the twenty-first reopen gives up, and the failed screen keeps Retry',
      () {
        final policy = _playing(['a.test']);
        for (var i = 0; i < 20; i++) {
          _failAnsweredReopened(policy);
          // Healthy playback refills the attempts, never the cap.
          _play(policy, const Duration(seconds: 30));
        }
        expect(policy.reopens, 20);

        _fail(policy);
        policy.checked(0, _answers);
        expect(_wake(policy), _givesUp(GiveUpCause.sessionCap));

        policy
          ..reset()
          ..opened(source: 0, live: false)
          ..pictured();
        expect(_failAnsweredReopened(policy), const Duration(seconds: 1));
      },
    );

    _test('picks, Quality picks, step-downs and the software retry do not '
        'count toward the cap', () {
      final policy = _playing(['a.test']);
      for (var i = 0; i < 40; i++) {
        policy.opened(source: 0, live: false);
      }

      expect(policy.reopens, 0);
    });

    _test('a new resolve restores the attempts and the cap', () {
      final policy = _playing(['a.test']);
      for (var i = 0; i < 4; i++) {
        _failAnsweredReopened(policy);
      }
      policy
        ..candidatesChanged(const [RecoveryCandidate(authority: 'a.test')])
        ..opened(source: 0, live: false)
        ..pictured();

      expect(policy.reopens, 0);
      expect(_failAnsweredReopened(policy), const Duration(seconds: 1));
    });
  });

  group('new addresses for the same sources', () {
    _test('take nothing from what was learned about the sources: attempts, '
        'reopens, what has played and what has failed', () {
      final policy = _playing(['a.test', 'b.test', 'c.test']);
      _failAnsweredReopened(policy);
      _fail(policy);
      expect(_isGone(policy), _failsOverTo(1));
      policy
        ..opened(source: 1, live: false)
        ..pictured();
      _failAnsweredReopened(policy, source: 1);
      final reopens = policy.reopens;

      policy
        ..addressesChanged(const [
          RecoveryCandidate(authority: 'a.test'),
          RecoveryCandidate(authority: 'b2.test'),
          RecoveryCandidate(authority: 'c.test'),
        ])
        ..opened(source: 1, live: false);

      expect(policy.current, 1);
      expect(policy.reopens, reopens);
      expect(policy.hasPlayed(0), isTrue);
      expect(policy.isFailed(0), isTrue);
      expect(
        _failAnsweredReopened(policy, source: 1),
        const Duration(seconds: 2),
        reason: 'the second attempt, not the first again',
      );
    });

    _test('give their turn again to those that had nothing but an old one '
        'against them', () {
      final policy = _playing(['a.test', 'b.test']);
      _fail(policy);
      expect(_isGone(policy, status: 410), _failsOverTo(1));
      policy
        ..opened(source: 1, live: false)
        ..pictured()
        ..addressesChanged(
          const [
            RecoveryCandidate(authority: 'a2.test'),
            RecoveryCandidate(authority: 'b2.test'),
          ],
          untried: {0},
        );
      expect(policy.isFailed(0), isFalse);
      _fail(policy);
      expect(_isGone(policy, source: 1), _failsOverTo(0));
    });

    _test('take what was found about the old ones', () {
      final policy = _playing(['a.test', 'b.test', 'c.test'])
        ..probed(1, ProbeOutcome.unhealthy);
      _fail(policy);
      policy.addressesChanged(const [
        RecoveryCandidate(authority: 'a.test'),
        RecoveryCandidate(authority: 'b.test'),
        RecoveryCandidate(authority: 'c.test'),
      ]);
      // The check that was out still counts.
      expect(_isGone(policy, status: 410), _failsOverTo(1));
    });
  });

  group('the background', () {
    _test('no check runs in the background, however long it lasts', () {
      final policy = _playing(['a.test']);
      _fail(policy);
      policy.checked(0, _noAnswer);

      expect(policy.foreground(visible: false), _carry);
      expect(policy.nextDue, isNull);
      _pass(const Duration(hours: 1));
      expect(policy.due(), _carry);
    });

    _test('coming back runs a check at once', () {
      final policy = _playing(['a.test']);
      _fail(policy);
      policy.checked(0, _noAnswer);
      policy.foreground(visible: false);

      expect(policy.foreground(visible: true), _checks(0));
    });

    // Coming back dropped what was scheduled and classified the failure
    // again: a busy server asked again before its Retry-After, and a
    // back-off's attempt spent twice (P1 Part 3 review, finding 9).
    _test('coming back inside a Retry-After keeps its time', () {
      final policy = _playing(['a.test']);
      _fail(policy);
      policy.checked(0, _busy(const Duration(seconds: 6)));
      _pass(const Duration(seconds: 1));
      policy.foreground(visible: false);
      _pass(const Duration(seconds: 1));

      expect(policy.foreground(visible: true), _carry);
      expect(policy.nextDue!.difference(_now), const Duration(seconds: 4));
      expect(_wake(policy), _checks(0));
    });

    _test('coming back inside a back-off keeps its time and its attempt', () {
      final policy = _playing(
        ['localhost:8090', 'b.test'],
        checkable: [false, true],
      );
      expect(_fail(policy), _carry);
      final due = policy.nextDue;
      policy.foreground(visible: false);
      _pass(const Duration(milliseconds: 500));

      expect(policy.foreground(visible: true), _carry);
      expect(policy.nextDue, due);
      expect(_wake(policy), _reopens(0));
      policy
        ..opened(source: 0, live: false)
        ..pictured();
      expect(_fail(policy), _carry);
      expect(
        policy.nextDue!.difference(_now),
        const Duration(seconds: 2),
        reason: 'the second of the four attempts, not the third',
      );
    });

    _test('a step that came due while away runs on the return', () {
      final policy = _playing(['a.test']);
      _fail(policy);
      policy.checked(0, _busy(const Duration(seconds: 2)));
      policy.foreground(visible: false);
      _pass(const Duration(seconds: 10));

      expect(policy.foreground(visible: true), _checks(0));
    });

    _test('coming back offline inside a back-off waits for the network', () {
      final policy = _playing(['a.test']);
      _fail(policy);
      policy
        ..checked(0, _answers)
        ..foreground(visible: false)
        ..connectivity(online: false);
      _pass(const Duration(milliseconds: 500));

      expect(
        policy.foreground(visible: true),
        _waits(RecoveryLabel.waitingForNetwork),
      );
    });

    _test('a failure in the background waits for the return', () {
      final policy = _playing(['a.test'])..foreground(visible: false);

      expect(_fail(policy), _carry);
      expect(policy.nextDue, isNull);
      expect(policy.foreground(visible: true), _checks(0));
    });
  });

  group('bookkeeping', () {
    _test('a stall right after an error is one failure', () {
      final policy = _playing(['a.test']);

      expect(_fail(policy), _checks(0));
      expect(_fail(policy, FailureSign.stalled), _carry);
    });

    _test('a trial pick that fails goes back to the interrupted source, with '
        'no check', () {
      final policy = _playing(['a.test', 'b.test'])
        ..opened(source: 1, live: false, revertTo: 0);

      expect(_fail(policy), _failsOverTo(0, revert: true));
      expect(policy.isFailed(1), isTrue);
    });

    _test('a trial pick that played 30 s is a source like any other', () {
      final policy = _playing(['a.test', 'b.test'])
        ..opened(source: 1, live: false, revertTo: 0)
        ..pictured();
      _play(policy, const Duration(seconds: 30));

      expect(_fail(policy), _checks(1));
    });

    _test('an unplayable source fails over with no check', () {
      final policy = _opening(['a.test', 'b.test']);

      expect(_fail(policy, FailureSign.unplayable), _failsOverTo(1));
    });

    _test('torrents and local files skip the check and keep the ladder, with '
        'the back-off', () {
      final policy = _playing(
        ['localhost:8090', 'b.test'],
        checkable: [false, true],
      );

      expect(_fail(policy), _carry);
      expect(policy.nextDue!.difference(_now), const Duration(seconds: 1));
      expect(_wake(policy), _reopens(0));
    });

    _test('an unreachable source with no picture moves to a proven one', () {
      final policy = _opening(['a.test', 'b.test'])
        ..probed(1, ProbeOutcome.healthy);

      expect(
        _fail(policy, FailureSign.unreachableWhileOpening),
        _failsOverTo(1),
      );
    });

    _test('an unreachable source carries on with nowhere proven to go, and a '
        'source on screen is never abandoned', () {
      final opening = _opening(['a.test', 'b.test']);
      expect(_fail(opening, FailureSign.unreachableWhileOpening), _carry);
      // The ignored report does not use the attempt's one failure.
      expect(_fail(opening), _checks(0));

      final playing = _playing(['a.test', 'b.test'])
        ..probed(1, ProbeOutcome.healthy);
      expect(_fail(playing, FailureSign.unreachableWhileOpening), _carry);
    });

    _test('a torrent passed the check unasked: an unreachable source does not '
        'move back to it', () {
      final policy = _opening(
        ['', 'b.test', 'c.test'],
        source: 1,
        uncheckable: 0,
      )..probed(0, ProbeOutcome.healthy);
      expect(_fail(policy, FailureSign.unreachableWhileOpening), _carry);

      policy.probed(2, ProbeOutcome.healthy);
      expect(
        _fail(policy, FailureSign.unreachableWhileOpening),
        _failsOverTo(2),
      );
    });

    _test('nextDue is the earliest scheduled check or reopen, and null when '
        'nothing is', () {
      final policy = _playing(['a.test', 'b.test']);
      expect(policy.nextDue, isNull);
      _fail(policy);
      expect(policy.nextDue, isNull);
      policy.checked(0, _noAnswer);

      // The source in 2 s, the witness at once.
      expect(policy.nextDue, _now);
      expect(policy.due(), _checks(1));
      expect(policy.nextDue, _now.add(const Duration(seconds: 2)));
    });

    _test('a check answered for an earlier resolve or attempt is dropped', () {
      final policy = _playing(['a.test']);
      _fail(policy);
      policy.opened(source: 0, live: false);

      expect(policy.checked(0, _answers), _carry);
      expect(policy.phase, RecoveryPhase.watching);
    });
  });

  group('the engine tries again', () {
    const second = Duration(seconds: 1);

    /// [time] goes by over a picture that stands still, looked at every second.
    /// True as soon as the engine's last word is overdue.
    bool stands(
      RecoveryPolicy policy,
      Duration time, {
      bool waitedFor = true,
      int seeks = 0,
      bool arriving = false,
    }) {
      for (var gone = Duration.zero; gone < time; gone += second) {
        _pass(second);
        if (policy.engineStands(
          waitedFor: waitedFor,
          seeks: seeks,
          arriving: arriving,
        )) {
          return true;
        }
      }
      return false;
    }

    /// [_playing], and the engine has just said that it tries again.
    RecoveryPolicy held(
      List<String> hosts, {
      FailureKind kind = FailureKind.network,
      bool torrent = false,
    }) {
      final policy = _playing(hosts, checkable: torrent ? [false] : null);
      expect(policy.engineTries(kind, torrent: torrent), _carry);
      policy.engineStands(waitedFor: true, seeks: 0);
      return policy;
    }

    _test('it is waited for as long as it stands there', () {
      final policy = held(['a.test', 'b.test']);
      expect(stands(policy, const Duration(seconds: 25)), isFalse);
      expect(_fail(policy, FailureSign.stalled), _checks(0));
      expect(policy.checked(0, _answers), _waits(RecoveryLabel.reconnecting));
      final since = clock.now();
      while (clock.now().difference(since) < const Duration(seconds: 60)) {
        final step = _wake(policy);
        expect(step, isA<RunCheck>());
        expect(policy.checked((step as RunCheck).source, _answers), _carry);
      }
      expect(policy.engineHolds, isTrue);
      expect(policy.reopens, 0);

      policy.moved();
      expect(policy.engineHolds, isFalse);
      expect(policy.phase, RecoveryPhase.watching);
      expect(policy.label, RecoveryLabel.none);
    });

    // It may read the film from its start to where that broke off.
    _test('while the film comes in, its time begins with the last of it', () {
      final policy = held(['a.test']);
      expect(stands(policy, const Duration(minutes: 3), arriving: true), false);
      expect(stands(policy, const Duration(seconds: 89)), isFalse);
      expect(stands(policy, second), isTrue);
    });

    _test('but it has five minutes in all, whatever comes', () {
      final policy = held(['a.test']);
      const most = Duration(minutes: 5);
      expect(stands(policy, most - second, arriving: true), isFalse);
      expect(stands(policy, second, arriving: true), isTrue);
    });

    _test('said while the check is out, an answer waits all the same', () {
      final policy = _playing(['a.test']);
      expect(_fail(policy, FailureSign.stalled), _checks(0));
      policy.engineTries(FailureKind.network, torrent: false);

      expect(policy.checked(0, _answers), _waits(RecoveryLabel.reconnecting));
      expect(policy.label, RecoveryLabel.reconnecting);
      expect(policy.nextDue, isNotNull, reason: 'it checks on');
      expect(policy.reopens, 0);
    });

    // The engine holds the request, the policy decides about the source.
    _test('no answer for 30 s while another host answers fails over to it '
        'all the same', () {
      final policy = held(['a.test', 'b.test']);
      expect(_fail(policy, FailureSign.stalled), _checks(0));
      policy.checked(0, _noAnswer);

      expect(policy.due(), _checks(1));
      expect(policy.checked(1, _answers), _carry);
      final began = _now;
      RecoveryStep last = const Carry();
      while (last is! FailOverTo) {
        final step = _wake(policy) as RunCheck;
        last = policy.checked(
          step.source,
          step.source == 1 ? _answers : _noAnswer,
        );
      }
      expect(last, _failsOverTo(1));
      expect(
        _now.difference(began),
        lessThanOrEqualTo(const Duration(seconds: 32)),
      );
    });

    _test('its last word counts, though the stall was noticed before', () {
      final policy = held(['a.test']);
      _fail(policy, FailureSign.stalled);
      policy.checked(0, _answers);
      expect(_fail(policy), _carry, reason: 'the second of one attempt');

      policy.engineGaveUp();
      expect(_fail(policy), _checks(0));
      expect(policy.checked(0, _answers), _carry);
      expect(
        policy.nextDue!.difference(_now),
        second,
        reason: 'an attempt like any other: the wait was not the server\'s',
      );
      expect(_wake(policy), _reopens(0));
    });

    _test('a film that is broken is not asked for again after it', () {
      final policy = held(['a.test', 'b.test']);
      _fail(policy, FailureSign.stalled);
      policy.checked(0, _answers);
      policy.engineGaveUp();
      expect(_fail(policy, failureSignOf(FailureKind.source)), _failsOverTo(1));
    });

    for (final (what, torrent, limit) in const [
      ('a film', false, Duration(seconds: 90)),
      ('a torrent', true, Duration(seconds: 210)),
    ]) {
      _test('$what is not waited for longer when the last word is lost', () {
        final policy = held(['a.test'], torrent: torrent);
        expect(stands(policy, limit - second), isFalse);
        // Said again, it is the same hold.
        policy.engineTries(FailureKind.network, torrent: torrent);
        expect(stands(policy, second), isTrue);
        expect(policy.engineHolds, isFalse);
        policy.engineTries(FailureKind.network, torrent: torrent);
        expect(policy.engineHolds, isFalse, reason: 'nothing has moved since');

        policy
          ..moved()
          ..engineTries(FailureKind.network, torrent: torrent);
        expect(policy.engineHolds, isTrue, reason: 'another outage');
      });
    }

    for (final (what, rest) in <(String, void Function(RecoveryPolicy))>[
      (
        'a pause',
        (policy) => expect(
          stands(policy, const Duration(minutes: 10), waitedFor: false),
          isFalse,
        ),
      ),
      (
        'a lost network',
        (policy) {
          policy.connectivity(online: false);
          expect(stands(policy, const Duration(minutes: 10)), isFalse);
          policy.connectivity(online: true);
        },
      ),
      (
        'a trip off the screen',
        (policy) {
          policy.foreground(visible: false);
          expect(stands(policy, const Duration(minutes: 10)), isFalse);
          policy.foreground(visible: true);
        },
      ),
      ('a seek', (policy) => expect(stands(policy, second, seeks: 1), isFalse)),
    ]) {
      _test('after $what its time starts again', () {
        final policy = held(['a.test']);
        stands(policy, const Duration(seconds: 80));
        rest(policy);
        final seeks = what == 'a seek' ? 1 : 0;
        expect(
          stands(policy, const Duration(seconds: 89), seeks: seeks),
          isFalse,
        );
        expect(
          stands(policy, const Duration(seconds: 2), seeks: seeks),
          isTrue,
        );
      });
    }

    _test('while the viewer has paused nobody asks the server, and what it '
        'left unsaid before is forgotten', () {
      final policy = held(['a.test', 'b.test']);
      _fail(policy, FailureSign.stalled);
      policy.checked(0, _noAnswer);
      expect(policy.nextDue, isNotNull);

      stands(policy, const Duration(minutes: 10), waitedFor: false);
      expect(policy.nextDue, isNull);
      expect(policy.label, RecoveryLabel.reconnecting);

      policy.engineStands(waitedFor: true, seeks: 0);
      expect(policy.nextDue!.isAfter(_now), isFalse, reason: 'at once');
      // The other host answers, and this one's silence is a new one.
      for (var i = 0; i < 2; i++) {
        final step = _wake(policy) as RunCheck;
        expect(
          policy.checked(step.source, step.source == 0 ? _noAnswer : _answers),
          _carry,
        );
      }
    });

    _test('back at its picture, paused, it is waited for no longer', () {
      final policy = held(['a.test', 'b.test']);
      policy.engineIsBack();
      expect(policy.engineHolds, isTrue, reason: 'nobody waits yet');

      _fail(policy, FailureSign.stalled);
      policy
        ..checked(0, _answers)
        ..engineIsBack();
      expect(policy.engineHolds, isFalse);
      expect(policy.phase, RecoveryPhase.watching);
      expect(policy.nextDue, isNull);
      expect(_fail(policy), _checks(0), reason: 'the attempt can fail again');
    });

    _test('an hour in which nobody looked is not its time', () {
      final policy = held(['a.test']);
      _pass(const Duration(hours: 1));
      expect(policy.engineStands(waitedFor: true, seeks: 0), isFalse);
      expect(stands(policy, const Duration(seconds: 80)), isFalse);
      expect(stands(policy, const Duration(seconds: 10)), isTrue);
    });

    _test('a busy server hears from the engine alone, and that costs no '
        'attempt', () {
      final policy = held(['a.test', 'b.test']);
      _fail(policy, FailureSign.stalled);
      expect(policy.checked(0, _busy()), _waits(RecoveryLabel.reconnecting));
      expect(policy.nextDue, isNull);
      // Its engine says at every try how it went.
      expect(policy.engineTries(FailureKind.network, torrent: false), _carry);
      expect(policy.nextDue, isNull);

      policy.engineGaveUp();
      _fail(policy);
      for (final wait in const [1, 2, 4, 8, 8, 8, 8, 8, 8]) {
        policy.checked(0, _busy());
        expect(policy.nextDue!.difference(_now), Duration(seconds: wait));
        _wake(policy);
      }
      expect(policy.checked(0, _busy()), _failsOverTo(1));
    });

    _test('a server that says gone is asked once more, and left', () {
      final policy = held(['a.test', 'b.test']);
      _fail(policy, FailureSign.stalled);
      expect(_isGone(policy), _failsOverTo(1));
    });

    _test('30 s of silence are not waited for twice', () {
      final policy = held(['a.test', 'b.test']);
      _fail(policy, FailureSign.stalled);
      policy.checked(0, _noAnswer);
      expect(policy.due(), _checks(1));
      policy.checked(1, _answers);
      _pass(const Duration(seconds: 29));

      policy.engineGaveUp();
      expect(_fail(policy), _checks(0));
      _pass(second);
      expect(policy.checked(0, _noAnswer), _failsOverTo(1));
    });

    _test('a torrent is asked nothing, nor on the way back to the screen', () {
      final policy = held(['']);
      final torrent = held([''], torrent: true);
      expect(_fail(policy, FailureSign.stalled), _checks(0));
      expect(
        _fail(torrent, FailureSign.stalled),
        _waits(RecoveryLabel.reconnecting),
      );
      expect(torrent.nextDue, isNull);
      torrent.foreground(visible: false);
      expect(torrent.foreground(visible: true), _carry);
      expect(torrent.label, RecoveryLabel.reconnecting);
      expect(torrent.nextDue, isNull);
      expect(torrent.reopens, 0);
    });

    _test('said after the stall was noticed, it stops the reopen', () {
      final policy = _playing(['a.test']);
      _fail(policy, FailureSign.stalled);
      policy.checked(0, _answers);
      expect(policy.phase, RecoveryPhase.scheduled);
      expect(
        policy.engineTries(FailureKind.network, torrent: false),
        _waits(RecoveryLabel.reconnecting),
      );
      _pass(second);
      expect(policy.due(), _carry);
      expect(policy.reopens, 0);
    });

    _test('before the first picture it holds nothing', () {
      final policy = _opening(['a.test']);
      policy.engineTries(FailureKind.network, torrent: false);
      expect(policy.engineHolds, isFalse);
    });

    _test('the next open ends it', () {
      final policy = held(['a.test'])..opened(source: 0, live: false);
      expect(policy.engineHolds, isFalse);
    });

    _test('a pick on trial is waited for, and goes back when it is lost', () {
      final policy = _playing(['a.test', 'b.test', 'c.test'])
        ..opened(source: 1, live: false, revertTo: 0)
        ..pictured()
        ..engineTries(FailureKind.network, torrent: false);
      expect(_fail(policy, FailureSign.stalled), _checks(1));
      expect(policy.checked(1, _answers), _waits(RecoveryLabel.reconnecting));
      expect(_wake(policy), _checks(1));
      expect(_isGone(policy, source: 1), _failsOverTo(0, revert: true));
    });

    _test('only a lost connection is worth a line at once', () {
      expect(held(['a.test']).holdShows, isTrue);
      expect(held(['a.test'], kind: FailureKind.decoder).holdShows, isFalse);
    });
  });

  group('after a jump', () {
    RecoveryStep lose(RecoveryPolicy policy, FailureKind kind) {
      policy.engineFailed(kind);
      return _fail(policy, failureSignOf(kind));
    }

    _test('however many of them fail within a minute, the source that answers '
        'opens again each time', () {
      final policy = _playing(['a.test', 'b.test']);
      for (var nth = 1; nth <= 25; nth++) {
        policy.jumped();
        expect(
          _failAnsweredReopened(policy),
          const Duration(seconds: 1),
          reason: 'jump $nth',
        );
        policy.pictured();
        _play(policy, const Duration(seconds: 2));
      }
    });

    _test('one of them has the tries that the source has, and no more', () {
      final policy = _playing(['a.test', 'b.test'])..jumped();
      final waits = [for (var i = 0; i < 4; i++) _failAnsweredReopened(policy)];
      expect([for (final wait in waits) wait.inSeconds], [1, 2, 4, 8]);
      expect(_fail(policy), _checks(0));
      expect(policy.checked(0, _answers), _failsOverTo(1));
    });

    _test('what the engine calls broken there is tried twice, and then given '
        'up', () {
      for (final kind in const [FailureKind.source, FailureKind.decoder]) {
        final policy = _playing(['a.test', 'b.test'])..jumped();
        for (var tries = 0; tries < 2; tries++) {
          expect(lose(policy, kind), _checks(0), reason: '$kind, $tries');
          expect(policy.checked(0, _answers), _carry);
          expect(_wake(policy), _reopens(0));
          policy
            ..opened(source: 0, live: false)
            ..pictured();
          _play(policy, const Duration(seconds: 2));
        }
        expect(lose(policy, kind), _failsOverTo(1), reason: '$kind');
      }
    });

    _test('what no jump can bring is given up at once', () {
      for (final kind in const [
        FailureKind.wholeFileOnly,
        FailureKind.tls,
        FailureKind.drm,
        FailureKind.unsupported,
      ]) {
        final policy = _playing(['a.test', 'b.test'])..jumped();
        expect(lose(policy, kind), _failsOverTo(1), reason: '$kind');
      }
    });

    _test('it is over once the film has played on for five seconds', () {
      for (final (seconds, step) in [(4, _checks(0)), (5, _failsOverTo(1))]) {
        final policy = _playing(['a.test', 'b.test'])..jumped();
        _play(policy, Duration(seconds: seconds));
        expect(lose(policy, FailureKind.source), step, reason: '$seconds s');
      }
    });

    _test('a source that never played gets nothing from one', () {
      final policy = _opening(['a.test', 'b.test'])..jumped();
      expect(lose(policy, FailureKind.source), _failsOverTo(1));
    });

    _test('the next source knows nothing of it', () {
      final policy = _playing(['a.test', 'b.test', 'c.test'])
        ..jumped()
        ..opened(source: 1, live: false)
        ..pictured();
      expect(lose(policy, FailureKind.source), _failsOverTo(2));
    });

    _test('a pick on trial that only a jump has stopped is opened again, and '
        'goes back when it is lost', () {
      RecoveryPolicy trial() => _playing(['a.test', 'b.test'])
        ..opened(source: 1, live: false, revertTo: 0)
        ..pictured();

      expect(
        lose(trial(), FailureKind.source),
        _failsOverTo(0, revert: true),
        reason: 'without a jump',
      );
      final policy = trial()..jumped();
      expect(lose(policy, FailureKind.source), _checks(1));
      expect(policy.checked(1, _answers), _carry);
      expect(_wake(policy), _reopens(1));
      // Also after another jump while it is waited for.
      for (final jumpsAgain in [false, true]) {
        final gone = trial()..jumped();
        expect(lose(gone, FailureKind.network), _checks(1));
        if (jumpsAgain) gone.jumped();
        expect(
          _isGone(gone, source: 1),
          _failsOverTo(0, revert: true),
          reason: '$jumpsAgain',
        );
      }
    });
  });
}
