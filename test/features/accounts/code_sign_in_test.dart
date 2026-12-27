// A sign-in by a code (plan 6E, Rulings 6E-R6 and 6E-R8): how often the service
// is asked, what a silence does, each way it can end, and that whoever has left
// is signed in nowhere. The two services are stand-ins behind the app's own
// clients, and the clock is the test's.
import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/common/tracking/tracker.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/features/accounts/application/code_sign_in.dart';
import 'package:skystream/features/accounts/domain/sign_in_problem.dart';
import 'package:talker/talker.dart' show LogLevel;

import '../../support/test_logging.dart';
import 'support/code_service.dart';
import 'support/reports_rig.dart' show StandInSession;

final _start = DateTime.utc(2026, 12, 23, 12);

/// One sign-in over a stand-in, on the test's clock.
final class _Rig {
  _Rig(this.async, Tracker tracker) : service = CodeService(tracker) {
    signIn = service.signIn(session);
    signIn.state.addListener(() => said.add(_word(signIn.state.value)));
  }

  final FakeAsync async;
  final CodeService service;
  final StandInSession session = StandInSession();
  late final CodeSignIn signIn;

  /// Each state it came to, in a word: a question mark where the service didn't
  /// answer last.
  final List<String> said = [];

  bool get isIn => session.account == TrackerAccount.connected;
  String get now => _word(signIn.state.value);

  /// Begins, and lets everything come that needs no time.
  void start() {
    signIn.start();
    wait(0);
  }

  void wait(num seconds) =>
      async.elapse(Duration(milliseconds: (seconds * 1000).round()));

  /// The questions so far, by the seconds since the start.
  List<int> get asks => _seconds(service.asksAt);
  List<int> get codes => _seconds(service.codesAt);

  static List<int> _seconds(List<DateTime> times) => [
    for (final time in times) time.difference(_start).inSeconds,
  ];

  static String _word(CodeSignInState state) => switch (state) {
    CodeComing(:final reached) => reached ? 'asks' : 'asks?',
    CodeThere(:final code, :final reached) =>
      '${code.userCode}${reached ? '' : '?'}',
    CodeFailed(:final why) => why.name,
    CodeAllowed() => 'in',
  };
}

void _signInTest(
  String description,
  void Function(_Rig rig) body, {
  Tracker tracker = Tracker.simkl,
}) => test(description, () {
  final printing = debugPrint;
  debugPrint = (String? message, {int? wrapWidth}) {};
  addTearDown(() => debugPrint = printing);
  talker.cleanHistory();
  addTearDown(talker.cleanHistory);
  FakeAsync(initialTime: _start).run((async) {
    final rig = _Rig(async, tracker);
    body(rig);
    rig.signIn.close();
    rig.wait(0);
    expect(async.pendingTimers, isEmpty, reason: 'nothing goes on');
  });
});

void main() {
  for (final tracker in [Tracker.trakt, Tracker.simkl]) {
    group(tracker.title, () {
      _signInTest(
        'a yes signs somebody in, and it is asked for as often as the '
        'service says',
        tracker: tracker,
        (rig) {
          rig.start();
          expect(rig.now, firstCode);
          rig.wait(16);
          expect(rig.asks, [5, 10, 15]);
          expect(rig.isIn, isFalse);
          rig.service.allow();
          rig.wait(4);
          expect(rig.isIn, isTrue);
          expect(rig.said, [firstCode, 'in']);
          rig.wait(3600);
          expect(rig.asks, [5, 10, 15, 20], reason: 'done');
        },
      );

      _signInTest(
        'asked too fast for it, the app waits as long as it says, and gives up '
        'where that is an hour: nobody sits before a code that long',
        tracker: tracker,
        (rig) {
          rig.start();
          rig.service.toAnswer.add(
            reply(429, const <String, Object?>{}, {'retry-after': '40'}),
          );
          rig.wait(44);
          expect(rig.asks, [5]);
          rig.wait(12);
          expect(rig.asks, [5, 45, 55], reason: 'asked to wait so long once');
          rig.service.toAnswer.add(
            reply(429, const <String, Object?>{}, {'retry-after': '3600'}),
          );
          rig.wait(9);
          expect(rig.asks, [5, 45, 55, 65]);
          expect(rig.now, SignInProblem.tooOften.name);
        },
      );

      for (final (why, answer) in <(SignInProblem, CodeReply Function(_Rig))>[
        (SignInProblem.declined, (rig) => rig.service.declined),
        (SignInProblem.expired, (rig) => rig.service.expired),
        (SignInProblem.wrongApp, (rig) => rig.service.wrongApp),
      ]) {
        _signInTest(
          'ends as "${why.name}", and begins again with a new '
          'code',
          tracker: tracker,
          (rig) {
            rig.start();
            rig.service.toAnswer.add(answer(rig));
            rig.wait(5);
            expect(rig.said, [firstCode, why.name]);
            rig.wait(600);
            expect(rig.asks, [5], reason: 'it is over');
            rig.start();
            expect(rig.said, [firstCode, why.name, 'asks', secondCode]);
            rig.service.allow();
            rig.wait(5);
            expect(rig.isIn, isTrue);
          },
        );
      }
    });
  }

  group('It asks', () {
    _signInTest('less often from the moment the service wants that', (rig) {
      rig.start();
      rig.service.toAnswer.add(reply(400, {'error': 'slow_down'}));
      rig.wait(36);
      expect(rig.asks, [5, 15, 25, 35]);
      expect(rig.said, [firstCode], reason: 'nobody has to know');
    });

    _signInTest('less often while nothing comes, up to twice a minute, and as '
        'before once it does', (rig) {
      rig.start();
      rig.service.toAnswer.addAll([for (var i = 0; i < 5; i++) silence]);
      rig.wait(5);
      expect(rig.now, '$firstCode?');
      rig.wait(120);
      expect(rig.asks, [5, 15, 35, 65, 95, 125]);
      expect(rig.now, firstCode);
      rig.wait(5);
      expect(rig.asks.last, 130);
      expect(rig.said, [
        firstCode,
        for (var i = 0; i < 5; i++) '$firstCode?',
        firstCode,
      ]);
    });

    _signInTest('for a code as long as nothing comes, and gives nobody up', (
      rig,
    ) {
      rig.service.toCode.addAll([for (var i = 0; i < 6; i++) silence]);
      rig.start();
      expect(rig.now, 'asks?');
      rig.wait(93);
      expect(rig.codes, [0, 2, 6, 14, 30, 60, 90]);
      expect(rig.now, firstCode);
      expect(rig.asks, isEmpty);
    });

    _signInTest('after the quiet a service wants, unless nobody would sit that '
        'long before a dialog', (rig) {
      final busy = {'error': 'user_limit_exceeded'};
      rig.service.toCode.add(reply(429, busy, {'retry-after': '40'}));
      rig.start();
      expect(rig.now, 'asks?');
      rig.wait(39);
      expect(rig.codes, [0]);
      rig.wait(1);
      expect(rig.now, firstCode);

      rig.service.toAnswer.add(reply(429, busy, {'retry-after': '3600'}));
      rig.wait(5);
      expect(rig.now, SignInProblem.tooOften.name);
      rig.service.toCode.add(reply(429, busy, {'retry-after': '3600'}));
      rig.start();
      expect(rig.now, SignInProblem.tooOften.name);
    });

    _signInTest('less often each time, when a service that is asked too often '
        'names no wait', (rig) {
      rig.service.toCode.addAll([
        for (var i = 0; i < 3; i++)
          reply(429, {'error': 'user_limit_exceeded'}, {'retry-after': '0'}),
      ]);
      rig
        ..start()
        ..wait(14);
      expect(rig.codes, [0, 2, 6, 14]);
      expect(rig.now, firstCode);
    });

    _signInTest('at once for somebody who is back in the app, but never sooner '
        'than the service allows', (rig) {
      rig.start();
      rig.wait(2);
      rig.signIn.askNow();
      rig.wait(0);
      expect(rig.asks, isEmpty, reason: 'five seconds, whatever happens');
      rig.wait(3);
      expect(rig.asks, [5]);

      // After a silence the app waits longer than it has to.
      rig.service.toAnswer.addAll([silence, silence]);
      rig.wait(5);
      expect(rig.asks, [5, 10]);
      rig.wait(7);
      rig.signIn.askNow();
      rig.wait(0);
      expect(rig.asks, [5, 10, 17]);
      rig.wait(1);
      rig.signIn.askNow();
      rig.signIn.askNow();
      rig.wait(3.9);
      expect(rig.asks, hasLength(3));
      rig.wait(0.1);
      expect(rig.asks, [5, 10, 17, 22]);
    });

    _signInTest(
      'back in the app while a question is out, it asks again as soon '
      'as it may when that one fails, and once only',
      (rig) {
        rig.start();
        rig.service
          ..toAnswer.addAll([silence, silence])
          ..hold();
        rig.wait(5);
        rig.signIn.askNow();
        rig.wait(2);
        rig.service.letGo();
        rig.wait(4.9);
        expect(rig.asks, [5]);
        rig.wait(0.1);
        expect(rig.asks, [5, 12]);
        rig.wait(19);
        expect(rig.asks, [5, 12], reason: 'the usual wait after two failures');
      },
    );

    _signInTest('once more when the code is too old by this clock: the yes may '
        'have come in its last seconds', (rig) {
      rig.service.lives = 12;
      rig.start();
      rig.wait(10);
      rig.service.allow();
      rig.wait(5);
      expect(rig.asks, [5, 10, 15]);
      expect(rig.isIn, isTrue);
    });

    _signInTest('no more after that', (rig) {
      rig.service.lives = 12;
      rig.start();
      rig.wait(60);
      expect(rig.asks, [5, 10, 15]);
      expect(rig.now, SignInProblem.expired.name);

      // With a service that says nothing at the end, too.
      rig.start();
      rig.service.toAnswer.addAll([rig.service.notYet, silence, silence]);
      rig.wait(60);
      expect(rig.asks, hasLength(6));
      expect(rig.now, SignInProblem.expired.name);
    });
  });

  group('It ends', () {
    for (final (what, answer, why) in [
      ('a web page', webPage, SignInProblem.blocked),
      ('an answer without sense', reply(200), SignInProblem.unreadable),
    ]) {
      _signInTest('at the third time in a row that $what comes, for somebody '
          'may be typing the code', (rig) {
        rig.start();
        rig.service.toAnswer.addAll([answer, answer, rig.service.notYet]);
        rig.wait(35);
        expect(rig.now, firstCode);
        rig.service.toAnswer.addAll([answer, answer, answer]);
        rig.wait(60);
        expect(rig.now, why.name);
      });

      _signInTest('when $what comes instead of a code', (rig) {
        rig.service.toCode.add(answer);
        rig.start();
        expect(rig.said, [why.name]);
      });
    }

    _signInTest('when somebody allowed reading alone', (rig) {
      rig.start();
      rig.service.toAnswer.add(rig.service.allowed(scope: 'media:read'));
      rig.wait(5);
      expect(rig.now, SignInProblem.readOnly.name);
      expect(rig.isIn, isFalse);
    });

    _signInTest("when the device can't keep it", (rig) {
      rig.session.keepFails = true;
      rig.start();
      rig.service.allow();
      rig.wait(5);
      expect(rig.now, SignInProblem.notKept.name);
      expect(rig.isIn, isFalse);
    });

    _signInTest('with one sign-in, however often it is begun', (rig) {
      rig.signIn.start();
      rig.start();
      rig.start();
      expect(rig.codes, [0]);
      expect(rig.said, [firstCode]);
    });
  });

  group('Whoever has left', () {
    void leave(_Rig rig) {
      final before = [...rig.said];
      rig.signIn.close();
      rig.service.allow();
      rig.service.letGo();
      rig.wait(3600);
      expect(rig.isIn, isFalse);
      expect(rig.said, before, reason: 'nobody is told any more');
      rig.signIn
        ..start()
        ..askNow()
        ..close();
      rig.wait(60);
      expect(rig.said, before);
    }

    _signInTest('before the code came is signed in nowhere', (rig) {
      rig.service.hold();
      rig.start();
      leave(rig);
      expect(rig.asks, isEmpty);
    });

    _signInTest('while it waits is signed in nowhere', (rig) {
      rig.start();
      rig.wait(7);
      leave(rig);
      expect(rig.asks, [5]);
    });

    _signInTest('while a silent service is waited for is signed in nowhere', (
      rig,
    ) {
      rig.service.toCode.add(silence);
      rig.start();
      leave(rig);
      expect(rig.codes, [0]);
    });

    _signInTest('while the yes is on its way is signed in nowhere', (rig) {
      rig.start();
      rig.service
        ..allow()
        ..hold();
      rig.wait(5);
      expect(rig.asks, [5]);
      leave(rig);
      expect(
        rig.session.givenBack,
        hasLength(1),
        reason: 'the service would keep it, and nobody would know',
      );
    });

    _signInTest('with an answer on its way that is no yes gives nothing back', (
      rig,
    ) {
      rig.start();
      rig.service
        ..toAnswer.add(rig.service.notYet)
        ..hold();
      rig.wait(5);
      leave(rig);
      expect(rig.asks, [5]);
      expect(rig.session.givenBack, isEmpty);
    });

    _signInTest('while the device writes it down is signed out again', (rig) {
      rig.session.keeping = Completer<void>();
      rig.start();
      rig.service.allow();
      rig.wait(5);
      rig.signIn.close();
      rig.session.keeping!.complete();
      rig.wait(0);
      expect(rig.isIn, isFalse);
      expect(rig.said, [firstCode]);
    });

    _signInTest('while the device writes it down, the next sign-in stays', (
      rig,
    ) {
      final slow = rig.session.keeping = Completer<void>();
      rig.start();
      rig.service.allow();
      rig.wait(5);
      rig.signIn.close();
      rig.session.keeping = null;
      final next = rig.service.signIn(rig.session)..start();
      rig.wait(0);
      rig.service.allow();
      rig.wait(5);
      expect(next.state.value, isA<CodeAllowed>());
      slow.complete();
      rig.wait(0);
      expect(rig.isIn, isTrue);
      expect(rig.session.givenBack, hasLength(1));
    });
  });

  group('Begun again before its end', () {
    _signInTest('it has a new code, and a yes to the old one is given back', (
      rig,
    ) {
      rig.start();
      rig.service
        ..allow()
        ..hold();
      rig.wait(5);
      final held = rig.service.held;
      rig.service.hold();
      rig.signIn.again();
      rig.service.letGo();
      rig.wait(0);
      expect(rig.said, [firstCode, 'asks', secondCode]);
      held.complete();
      rig.wait(0);
      expect(rig.session.givenBack, hasLength(1));
      expect([rig.isIn, rig.now], [false, secondCode]);
      rig.service.allow();
      rig.wait(5);
      expect(rig.isIn, isTrue);
      expect(rig.session.givenBack, hasLength(1));
    });

    _signInTest('it goes on where the yes is there and being kept', (rig) {
      rig.session.keeping = Completer<void>();
      rig.start();
      rig.service.allow();
      rig.wait(5);
      rig.signIn.again();
      rig.session.keeping!.complete();
      rig.wait(0);
      expect(rig.said, [firstCode, 'in']);
      expect([rig.isIn, rig.codes.length], [true, 1]);
    });

    _signInTest('after it has been left it does nothing', (rig) {
      rig.start();
      rig.signIn
        ..close()
        ..again();
      rig.wait(60);
      expect(rig.codes, [0]);
      expect(rig.said, [firstCode]);
    });
  });

  _signInTest('nothing of the code or the sign-in is in the log', (rig) {
    rig.service.toAnswer.addAll([webPage, reply(200), silence]);
    rig.session.keepFails = true;
    rig.start();
    rig.wait(60);
    rig.service.allow();
    rig.wait(60);
    expect(rig.now, SignInProblem.notKept.name);
    expect(loggedMessages(LogLevel.warning), isNotEmpty);
    expectLogHoldsNone([firstCode, 'a stand-in', 'simkl.com']);
  });
}
