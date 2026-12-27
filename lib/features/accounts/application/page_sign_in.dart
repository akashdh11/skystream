import 'dart:async' show FutureOr;

import 'package:dio/dio.dart' show Dio;
import 'package:sky_data/sky_data.dart'
    show AniListAccountClient, MalClient, TrackerFailure, TrackerTokens;
import 'package:skystream/common/accounts/service_check.dart'
    show ServiceNotChecked, ServiceSilence, askService;
import 'package:skystream/common/tracking/tracker.dart'
    show TrackerAccount, TrackerSession;
import 'package:skystream/common/tracking/tracker_clients.dart'
    show kMalRedirect;
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/features/accounts/domain/sign_in_problem.dart';

/// A sign-in on a service's own page: where it is, and what the address it goes
/// on to holds, or null when somebody said no there.
typedef SignInPage = ({
  Uri page,
  FutureOr<TrackerTokens?> Function(Uri answer) finish,
});

/// How a sign-in on a page ended: with somebody signed in, with a [problem], or
/// with neither when they closed the page.
typedef PageSignInEnd = ({bool connected, SignInProblem? problem});

/// MyAnimeList's page, for one sign-in.
SignInPage malSignInPage(MalClient client) {
  final signIn = client.signIn(redirect: kMalRedirect);
  return (page: signIn.page, finish: (answer) => client.finish(signIn, answer));
}

/// AniList's page.
SignInPage aniListSignInPage(AniListAccountClient client) =>
    (page: client.signInPage(), finish: client.tokensIn);

/// Signs somebody in at a service with a page of its own, which answers at
/// `http://localhost` (plan 6E, Rulings 6E-R7 and 6E-R8), and keeps the sign-in
/// in [session].
///
/// [reaches] says whether the service answers at all. It is asked first, because
/// the browser can't tell a page that failed to load. [show] shows the page and
/// gives the address it went on to, or null when it was closed; it fails when the
/// browser can't start.
///
/// It never fails, and logs no address.
Future<PageSignInEnd> signInOnPage({
  required TrackerSession session,
  required SignInPage Function() begin,
  required Future<bool> Function(Uri page) reaches,
  required Future<Uri?> Function(Uri page) show,
}) async {
  try {
    final (:page, :finish) = begin();
    if (!await reaches(page)) return _failed(SignInProblem.noAnswer);
    final Uri? answer;
    try {
      answer = await show(page);
    } on Object catch (error) {
      talker.warning("A sign-in's page can't open (${error.runtimeType})");
      return _failed(SignInProblem.noBrowser);
    }
    if (answer == null) return (connected: false, problem: null);
    final tokens = await finish(answer);
    if (tokens == null) return _failed(SignInProblem.declined);
    try {
      await session.connected(tokens);
    } on Object catch (error) {
      talker.warning('A sign-in could not be kept (${error.runtimeType})');
      return _failed(SignInProblem.notKept);
    }
    // Signed out again meanwhile, nobody is in.
    final connected = session.account == TrackerAccount.connected;
    return (connected: connected, problem: null);
  } on TrackerFailure catch (failure) {
    return _failed(problemOf(failure));
  } on Object catch (error) {
    talker.warning('A sign-in on a page failed (${error.runtimeType})');
    return _failed(SignInProblem.unreadable);
  }
}

PageSignInEnd _failed(SignInProblem problem) =>
    (connected: false, problem: problem);

/// Whether anything answers where [page] lies, a no and a bot check included:
/// the browser deals with those.
Future<bool> serviceAnswers(Dio client, Uri page) async {
  final check = await askService(client, (client) async {
    await client.headUri<void>(Uri.parse('${page.origin}/'));
    return true;
  }, refusal: (_) => null);
  return check is! ServiceNotChecked || check.why != ServiceSilence.noAnswer;
}
