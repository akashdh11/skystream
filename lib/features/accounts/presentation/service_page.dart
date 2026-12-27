import 'dart:async';

import 'package:challenge_browser/challenge_browser.dart'
    show
        ChallengeBrowser,
        ChallengeSheetStrings,
        NavigationStopped,
        showChallengeSheet;
import 'package:flutter/widgets.dart' show BuildContext, visibleForTesting;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;

part 'service_page.g.dart';

/// [showServicePage], or what a test has in its place.
typedef ShowServicePage = Future<Uri?> Function(
  BuildContext context, {
  required String service,
  required Uri page,
  required Uri redirect,
  required bool tv,
});

/// Shows a service's own sign-in. A test gives its own: the browser needs a
/// platform.
@Riverpod(keepAlive: true)
ShowServicePage servicePage(Ref ref) => showServicePage;

/// How long the browser has to forget a service: somebody waits to be signed in.
const Duration _forgetLimit = Duration(seconds: 5);

/// Shows [service]'s own sign-in at [page], in SkyStream's browser over
/// [context], and completes with the address it went on to: [redirect] with the
/// answer. Null when the person closed it.
///
/// It is the same on every platform (the owner's choice, 2026-10-02). [redirect]
/// is never loaded: nothing answers there. The browser stops before it, and the
/// answer is read from the stop.
///
/// Its words are in English whatever the app's language, as the page in it is
/// (the owner, 2026-10-04).
Future<Uri?> showServicePage(
  BuildContext context, {
  required String service,
  required Uri page,
  required Uri redirect,
  required bool tv,
}) async {
  final browser = await ChallengeBrowser.create();
  Future<void> forget() => browser.deleteCookies('${page.origin}/');
  final answer = Completer<Uri>();
  final events = browser.events.listen((event) {
    if (event is NavigationStopped &&
        !answer.isCompleted &&
        isAnswerAt(event.url, redirect)) {
      answer.complete(event.url);
    }
  });
  try {
    // The service's own cookies go, so that the person picks the account. Other
    // sites' cookies stay, the ones of passed checks among them.
    await forget();
    await browser.setNavigationStops([stopFor(redirect)]);
    await browser.load('$page');
    if (!context.mounted) return null;
    await showChallengeSheet(
      context,
      browser: browser,
      strings: serviceSheetStrings(service),
      cleared: answer.future,
      tv: tv,
    );
    return answer.isCompleted ? await answer.future : null;
  } finally {
    await events.cancel();
    // And they go again. The browsers of the app share their cookies, so any page
    // an extension opens at the service would be signed in there, for as long as
    // the service likes, and after a Disconnect too.
    try {
      await forget().timeout(_forgetLimit);
    } on Object catch (error) {
      talker.warning(
        '$service: its cookies could not be deleted (${error.runtimeType})',
      );
    }
    await browser.dispose();
  }
}

/// Whether [url] is an answer at [redirect]: the same scheme, host, port and
/// path, compared as parts and not as text, or `http://localhost.example.com`
/// would pass for `http://localhost`.
@visibleForTesting
bool isAnswerAt(Uri url, Uri redirect) =>
    url.scheme == redirect.scheme &&
    url.host == redirect.host &&
    url.port == redirect.port &&
    _pathOf(url) == _pathOf(redirect);

/// What an address the browser stops at begins with: [redirect] with a path
/// after the host always, so that `http://localhost/` can't match
/// `http://localhost.example.com/`.
@visibleForTesting
String stopFor(Uri redirect) =>
    '${redirect.scheme}://${redirect.authority}${_pathOf(redirect)}';

String _pathOf(Uri url) => url.path.isEmpty ? '/' : url.path;

/// The words round [service]'s page. It has no button "Done": a sign-in finishes
/// by itself. The last word fits a refusal too, and an answer that turns out to be
/// worth nothing: only after the window is it known whether somebody is signed in.
@visibleForTesting
ChallengeSheetStrings serviceSheetStrings(String service) =>
    ChallengeSheetStrings(
      note: 'Sign in to $service to sync what you watch.',
      retry: 'Retry',
      fullScreen: 'Full screen',
      exitFullScreen: 'Exit full screen',
      close: 'Close',
      verified: 'Done',
    );
