// The page a service signs people in on, in SkyStream's browser: where it stops,
// what counts as its answer, and its words. The page itself is walked by
// integration_test/sign_in/sign_in_test.dart on a device.
import 'dart:async';

import 'package:flutter/services.dart' show StandardMessageCodec;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/accounts/presentation/service_page.dart';

import '../../app/support/bootstrap_test_hygiene.dart' show settleRealIo;

/// How the browser takes it to delete cookies once the page has been there.
enum _Forgets { well, fails, neverAnswers }

/// Answers the app's browser as a platform would, and gives back what it was
/// asked, in order: `deleteCookies https://list.example/`. The page stays on its
/// way until [loads] is completed.
List<String> _browser({
  required Future<void> loads,
  _Forgets forgets = _Forgets.well,
}) {
  const codec = StandardMessageCodec();
  final asked = <String>[];
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  for (final method in [
    'create',
    'deleteCookies',
    'setNavigationStops',
    'load',
    'dispose',
  ]) {
    final channel = 'dev.flutter.pigeon.challenge_browser.PageHostApi.$method';
    messenger.setMockMessageHandler(channel, (data) async {
      final sent = codec.decodeMessage(data) as List<Object?>;
      asked.add([method, if (method == 'deleteCookies') sent[1]].join(' '));
      if (method == 'load') await loads;
      if (method == 'deleteCookies' && asked.contains('load')) {
        switch (forgets) {
          case _Forgets.well:
            break;
          case _Forgets.fails:
            return codec.encodeMessage(['gone', 'the page is gone', null]);
          case _Forgets.neverAnswers:
            await Completer<void>().future;
        }
      }
      return codec.encodeMessage([if (method == 'create') 1 else null]);
    });
    addTearDown(() => messenger.setMockMessageHandler(channel, null));
  }
  return asked;
}

void main() {
  final redirect = Uri.parse('http://localhost');

  // Any page an extension opens there would be signed in as well.
  for (final forgets in _Forgets.values) {
    testWidgets("the service's cookies go before the page and after it: "
        'the browser ${forgets.name}', (tester) async {
      final loads = Completer<void>();
      final asked = _browser(loads: loads.future, forgets: forgets);
      await tester.pumpWidget(const SizedBox());
      final shown = showServicePage(
        tester.element(find.byType(SizedBox)),
        service: 'A list',
        page: Uri.parse('https://list.example/oauth?client=app'),
        redirect: redirect,
        tv: false,
      );
      Uri? came = redirect;
      var isOver = false;
      unawaited(
        shown.then<void>((it) {
          came = it;
          isOver = true;
        }),
      );
      await tester.pump();
      expect(asked.last, 'load');
      // Whoever asked is gone: the shortest way out.
      await tester.pumpWidget(const Placeholder());
      loads.complete();
      if (forgets == _Forgets.neverAnswers) {
        await settleRealIo(tester, () => asked.last.startsWith('delete'));
        await tester.pump(const Duration(seconds: 4));
        expect(isOver, isFalse);
        await tester.pump(const Duration(seconds: 1));
      }
      await settleRealIo(tester, () => isOver);
      expect(came, isNull);
      expect(asked, [
        'create',
        'deleteCookies https://list.example/',
        'setNavigationStops',
        'load',
        'deleteCookies https://list.example/',
        'dispose',
      ]);
    });
  }

  test('an answer is at the very address, compared by its parts', () {
    for (final (url, yes) in [
      ('http://localhost/?code=1', true),
      ('http://localhost?code=1', true),
      ('http://localhost/#a=1', true),
      ('http://localhost.example.com/?code=1', false),
      ('https://localhost/?code=1', false),
      ('http://localhost:8080/?code=1', false),
      ('http://localhost/other?code=1', false),
    ]) {
      expect(isAnswerAt(Uri.parse(url), redirect), yes, reason: url);
    }
  });

  test('the browser stops at an address that ends after the host', () {
    expect(stopFor(redirect), 'http://localhost/');
    expect(
      stopFor(Uri.parse('http://localhost:43217/mal')),
      'http://localhost:43217/mal',
    );
  });

  test(
    'its words are English, and it has no Done and no way to be silenced',
    () {
      final strings = serviceSheetStrings('MyAnimeList');
      expect(strings.note, 'Sign in to MyAnimeList to sync what you watch.');
      // Not "Signed in": somebody may have declined there.
      expect(strings.verified, 'Done');
      expect(strings.done, isNull);
      expect(strings.quiet, isNull);
    },
  );
}
