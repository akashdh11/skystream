// A sign-in on a service's own page (plan 6E, Rulings 6E-R7 and 6E-R8): every way
// it can end, and that a service nobody reaches never gets a page. What the page
// itself does is service_page_test.dart's.
import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart'
    show
        TrackerBlocked,
        TrackerOffline,
        TrackerRefused,
        TrackerTokens,
        TrackerWrongApp;
import 'package:skystream/common/tracking/tracker.dart' show TrackerAccount;
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/features/accounts/application/page_sign_in.dart';
import 'package:skystream/features/accounts/domain/sign_in_problem.dart';

import '../../support/test_logging.dart';
import 'support/reports_rig.dart' show StandInSession;

final _page = Uri.parse('https://service.example/authorize?state=fixture');
final _answer = Uri.parse('http://localhost/?code=fixture');

const _closed = (connected: false, problem: null);

PageSignInEnd _failed(SignInProblem why) => (connected: false, problem: why);

/// An answer to every request, or none.
final class _Net implements HttpClientAdapter {
  _Net(this.answer);

  final Future<ResponseBody> Function() answer;
  final List<String> asked = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    asked.add('${options.method} ${options.uri}');
    return answer();
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late StandInSession session;
  late List<Uri> shown;

  setUp(() {
    session = StandInSession();
    shown = [];
    final printing = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {};
    addTearDown(() => debugPrint = printing);
    talker.cleanHistory();
    addTearDown(talker.cleanHistory);
  });

  /// One sign-in, whose page goes on to [answer], which holds [finish].
  Future<PageSignInEnd> signIn({
    SignInPage Function()? begin,
    bool reaches = true,
    Future<Uri?> Function()? answer,
    FutureOr<TrackerTokens?> Function()? finish,
  }) => signInOnPage(
    session: session,
    begin:
        begin ??
        () => (
          page: _page,
          finish: (answer) {
            expect(answer, _answer);
            return finish == null
                ? const TrackerTokens(access: 'fixture')
                : finish();
          },
        ),
    reaches: (page) async {
      expect(page, _page);
      return reaches;
    },
    show: (page) {
      shown.add(page);
      return answer == null ? Future.value(_answer) : answer();
    },
  );

  test('signs somebody in with what the page went on to', () async {
    expect(await signIn(), (connected: true, problem: null));
    expect(shown, [_page]);
    expect(session.account, TrackerAccount.connected);
  });

  test('has no problem when somebody closes the page', () async {
    expect(await signIn(answer: () async => null), _closed);
    expect(session.account, TrackerAccount.notConnected);
  });

  test('says why nobody is signed in', () async {
    Never fail(Object error) => throw error;
    for (final (why, end) in [
      (SignInProblem.declined, signIn(finish: () => null)),
      (
        SignInProblem.wrongApp,
        signIn(begin: () => fail(const TrackerWrongApp())),
      ),
      (
        SignInProblem.noBrowser,
        signIn(answer: () async => fail(StateError('no engine'))),
      ),
      (
        SignInProblem.noAnswer,
        signIn(finish: () async => fail(const TrackerOffline())),
      ),
      (
        SignInProblem.blocked,
        signIn(finish: () async => fail(const TrackerBlocked())),
      ),
      // The code is worth nothing, or the answer is another sign-in's.
      (
        SignInProblem.unreadable,
        signIn(finish: () async => fail(const TrackerRefused())),
      ),
      (
        SignInProblem.unreadable,
        signIn(finish: () => fail(const FormatException('odd'))),
      ),
    ]) {
      expect(await end, _failed(why));
    }
    session.keepFails = true;
    expect(await signIn(), _failed(SignInProblem.notKept));
    expect(session.account, TrackerAccount.notConnected);
    expectLogHoldsNone(['fixture', 'service.example', 'localhost']);
  });

  test('shows no page of a service that nobody reaches: the browser could not '
      'say so', () async {
    expect(await signIn(reaches: false), _failed(SignInProblem.noAnswer));
    expect(shown, isEmpty);
  });

  test('a sign-out while the device writes it down wins', () async {
    session.keeping = Completer<void>();
    final end = signIn();
    await pumpEventQueue();
    await session.signOut();
    session.keeping!.complete();
    expect(await end, _closed);
  });

  test('a service answers when anything comes, a no and a bot check included, '
      'and is asked for no page of the sign-in', () async {
    ResponseBody answer(int status, String type) => ResponseBody.fromString(
      '',
      status,
      headers: {
        Headers.contentTypeHeader: [type],
      },
    );
    for (final (body, answers) in [
      (() async => answer(200, 'text/html'), true),
      (() async => answer(403, 'text/html'), true),
      (() async => answer(405, 'text/plain'), true),
      (() async => throw StateError('no network'), false),
    ]) {
      final net = _Net(body);
      final client = Dio()..httpClientAdapter = net;
      expect(await serviceAnswers(client, _page), answers);
      expect(net.asked, ['HEAD https://service.example/']);
    }
  });

  test('a service that says nothing is given up after eight seconds', () {
    fakeAsync((async) {
      final net = _Net(() => Completer<ResponseBody>().future);
      bool? answers;
      unawaited(
        serviceAnswers(
          Dio()..httpClientAdapter = net,
          _page,
        ).then<void>((it) => answers = it),
      );
      async.elapse(const Duration(seconds: 7));
      expect(answers, isNull);
      async.elapse(const Duration(seconds: 1));
      expect(answers, isFalse);
    });
  });
}
