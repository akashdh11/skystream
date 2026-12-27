// Settings, Accounts: the four services' rows, what a press on one opens, how each
// way out of it looks, and the disconnecting (plan 6E, task 6E-7). How often a
// service is asked is code_sign_in_test.dart's.
import 'dart:async';

import 'package:flutter/foundation.dart'
    show debugDefaultTargetPlatformOverride;
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show NfButton, NfCodeBox, NfQrCode, NfRow, NfSpinner;
import 'package:sky_core/sky_core.dart'
    show MultimediaContentType, MultimediaItem;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, focusedStopId, hold, press;
import 'package:skystream/common/tracking/tracker.dart';
import 'package:skystream/features/accounts/domain/tracker_report.dart'
    show WatchEvent;

import '../../support/app_golden.dart';
import '../../support/browser_probe.dart';
import 'support/accounts_page.dart';
import 'support/code_service.dart';

const _tv = FormFactorPreset.tv;
const _desktop = FormFactorPreset.desktop;

Finder _button(String label) => find.widgetWithText(NfButton, label);
Finder _row(Tracker tracker) => find.widgetWithText(NfRow, tracker.title);

/// The line under [tracker]'s name.
String? _line(WidgetTester tester, Tracker tracker) =>
    tester.widget<NfRow>(_row(tracker)).line;

/// Everything that is copied from now on.
List<String> _copies(WidgetTester tester, {bool fails = false}) {
  final copied = <String>[];
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
    if (call.method != 'Clipboard.setData') return null;
    if (fails) throw PlatformException(code: 'no');
    copied.add((call.arguments as Map)['text'] as String);
    return null;
  });
  addTearDown(
    () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
  );
  return copied;
}

/// Lets the next question go out, and what it brings settle.
Future<void> _nextAnswer(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 5));
  await tester.pumpAndSettle();
}

void main() {
  // What fits beside what depends on the words' widths.
  setUpAll(loadAppTestFonts);

  group('The rows', () {
    testWidgets('say how each sign-in stands, and nothing of one that nobody '
        'has looked for yet', (tester) async {
      final page = AccountsPage(tester);
      page.sessions[Tracker.trakt]!.account = TrackerAccount.connected;
      page.sessions[Tracker.simkl]!.account = TrackerAccount.ended;
      page.sessions[Tracker.myAnimeList]!.account = TrackerAccount.stuck;
      page.sessions[Tracker.aniList]!.account = TrackerAccount.unknown;
      await page.open();
      expect(
        [for (final tracker in Tracker.values) _line(tester, tracker)],
        [
          'Connected',
          'This sign-in has ended. Sign in again.',
          "SkyStream can't read this sign-in. Try again, or sign in again.",
          null,
        ],
      );
      page.sessions[Tracker.aniList]!.account = TrackerAccount.notConnected;
      await tester.pumpAndSettle();
      expect(_line(tester, Tracker.aniList), 'Not connected');
    });

    testWidgets('name the keyring where a locked one is why', (tester) async {
      final page = AccountsPage(tester);
      page.sessions[Tracker.trakt]!.account = TrackerAccount.stuck;
      await page.open(preset: _desktop);
      expect(
        _line(tester, Tracker.trakt),
        "SkyStream can't read this sign-in. Unlock your keyring, or sign in "
        'again.',
      );
    }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

    testWidgets('are not there in a build that could not sign anybody in', (
      tester,
    ) async {
      await AccountsPage(tester).open(ids: false);
      expect(find.byType(NfRow), findsNothing);
    });
  });

  group('By a code', () {
    testWidgets('a button opens the page with the code in it, and copies '
        'nothing', (tester) async {
      final browser = BrowserProbe(tester);
      final copied = _copies(tester);
      final page = AccountsPage(tester);
      await page.open();
      await page.connect(Tracker.simkl);
      expect(find.text('Connect Simkl'), findsOneWidget);
      expect(find.text(firstCode), findsOneWidget);
      expect(find.text('simkl.com/pin'), findsOneWidget);
      expect(find.text('Waiting for Simkl…'), findsOneWidget);
      expect(find.byType(NfQrCode), findsNothing, reason: 'this is the phone');
      await tester.tap(_button('Open simkl.com'));
      await tester.pumpAndSettle();
      expect('${browser.opened.single}', endsWith('/pin?user_code=$firstCode'));
      expect(copied, isEmpty);

      page.simkl.allow();
      await _nextAnswer(tester);
      expect(find.byType(NfCodeBox), findsNothing);
      expect(find.text('Simkl is connected.'), findsOneWidget);
      expect(_line(tester, Tracker.simkl), 'Connected');
    });

    testWidgets("Trakt's page has the code in it too, which Trakt itself "
        "doesn't say", (tester) async {
      final browser = BrowserProbe(tester);
      final copied = _copies(tester);
      final page = AccountsPage(tester);
      await page.open();
      await page.connect(Tracker.trakt);
      expect(
        find.text(
          "Open Trakt's page and allow SkyStream there. The code is filled in "
          'for you.',
        ),
        findsOneWidget,
      );
      expect(find.text('trakt.tv/activate'), findsOneWidget);
      await tester.tap(_button('Open trakt.tv'));
      await tester.pumpAndSettle();
      expect(
        '${browser.opened.single}',
        'https://auth.trakt.tv/activate/$firstCode',
      );
      expect(copied, isEmpty);
    });

    testWidgets("on a TV Trakt's QR code brings the code along", (
      tester,
    ) async {
      final page = AccountsPage(tester);
      await page.open(preset: _tv);
      await page.connect(Tracker.trakt);
      expect(
        tester.widget<NfQrCode>(find.byType(NfQrCode)).data,
        'https://auth.trakt.tv/activate/$firstCode',
      );
      page.trakt.allow();
      await _nextAnswer(tester);
    });

    testWidgets('without a browser it says where to go', (tester) async {
      final browser = BrowserProbe(tester)..answer = () async => false;
      final page = AccountsPage(tester);
      await page.open();
      await page.connect(Tracker.trakt);
      await tester.tap(_button('Open trakt.tv'));
      await tester.pumpAndSettle();
      expect(browser.opened, hasLength(1));
      expect(
        find.text(
          'No browser opened. Go to trakt.tv/activate on any device and type '
          'the code.',
        ),
        findsOneWidget,
      );
      page.trakt.allow();
      await _nextAnswer(tester);
      expect(page.isIn(Tracker.trakt), isTrue);
    });

    testWidgets('a clipboard that refuses says nothing, and the code stands '
        'there', (tester) async {
      _copies(tester, fails: true);
      final page = AccountsPage(tester);
      await page.open(preset: _desktop);
      await page.connect(Tracker.trakt);
      await tester.tap(find.byType(NfCodeBox));
      await tester.pumpAndSettle();
      expect(find.text('Copied'), findsNothing);
      expect(find.text(firstCode), findsOneWidget);
      page.trakt.allow();
      await _nextAnswer(tester);
    });

    testWidgets('on a larger screen the code is copied by a press on it, and a '
        'QR code is for the phone', (tester) async {
      final copied = _copies(tester);
      final page = AccountsPage(tester);
      await page.open(preset: _desktop);
      await page.connect(Tracker.simkl);
      expect(
        tester.widget<NfQrCode>(find.byType(NfQrCode)).data,
        endsWith('/pin?user_code=$firstCode'),
      );
      await tester.tap(find.byType(NfCodeBox));
      await tester.pumpAndSettle();
      expect(copied, [firstCode]);
      expect(find.text('Copied'), findsOneWidget);
    });

    for (final (what, answer, words, goOn)
        in <(String, CodeReply Function(CodeService), String, String?)>[
          (
            'the code is too old',
            (service) => service.expired,
            'The code has expired.',
            'Get a new code',
          ),
          (
            'somebody says no',
            (service) => service.declined,
            'You declined at Simkl.',
            'Get a new code',
          ),
          (
            'somebody allows reading alone',
            (service) => service.allowed(scope: 'media:read'),
            'Simkl gave the right to read only, so nothing could be sent. Allow '
                'SkyStream to write, too.',
            'Retry',
          ),
          (
            "the app isn't welcome",
            (service) => service.wrongApp,
            "Simkl doesn't accept this version of SkyStream. An update may help.",
            null,
          ),
          (
            'the service wants a long quiet',
            (_) => reply(
              429,
              const {'error': 'user_limit_exceeded'},
              const {'retry-after': '3600'},
            ),
            'Simkl asks for a pause. Try again later.',
            'Retry',
          ),
        ]) {
      testWidgets('on a TV, when $what, it says so and has the focus where it '
          'goes on', (tester) async {
        final page = AccountsPage(tester);
        await page.open(preset: _tv);
        await page.connect(Tracker.simkl);
        expectFocus('form.code');
        page.simkl.toAnswer.add(answer(page.simkl));
        await _nextAnswer(tester);
        expect(find.text(words), findsOneWidget);
        expect(find.byType(NfCodeBox), findsNothing);
        expect(page.isIn(Tracker.simkl), isFalse);
        if (goOn == null) {
          expect(find.byType(NfButton), findsOneWidget);
          expectFocus('form.cancel');
          await pressKeys(tester, 'O');
          await tester.pumpAndSettle();
          expect(find.text(words), findsNothing);
          expectFocus('settings-accounts.simkl');
          return;
        }
        expect(_button(goOn), findsOneWidget);
        expectFocus('form.go');
        await pressKeys(tester, 'O');
        await tester.pumpAndSettle();
        expect(find.text(secondCode), findsOneWidget);
        expectFocus('form.code');
        page.simkl.allow();
        await _nextAnswer(tester);
        expect(page.isIn(Tracker.simkl), isTrue);
        expectFocus('settings-accounts.simkl');
      });
    }

    testWidgets(
      'on a TV an OK too many, or one held too long, closes nothing',
      (tester) async {
        final page = AccountsPage(tester);
        page.simkl.hold();
        await page.open(preset: _tv);
        await page.press(Tracker.simkl);
        await hold(tester, 'O', repeats: 20);
        await pressKeys(tester, 'OO');
        await tester.pump(const Duration(seconds: 1));
        expect(find.byType(NfCodeBox), findsOneWidget);
        expectFocus('form.code');
        page.simkl.letGo();
        await tester.pumpAndSettle();
        expect(find.text(firstCode), findsOneWidget);
        expectFocus('form.code');
        await pressKeys(tester, 'O');
        await tester.pumpAndSettle();
        expect(find.text(firstCode), findsOneWidget);
        expect(find.byType(NfQrCode), findsOneWidget);
      },
    );

    testWidgets('it says that nothing comes, and goes on trying', (
      tester,
    ) async {
      final page = AccountsPage(tester);
      page.trakt.toCode.addAll([silence, silence]);
      await page.open();
      await page.press(Tracker.trakt);
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text("Can't reach Trakt. Trying again…"), findsOneWidget);
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
      expect(find.text(firstCode), findsOneWidget);
      expect(find.text('Waiting for Trakt…'), findsOneWidget);
    });

    testWidgets('whoever comes back from the browser is asked for at once', (
      tester,
    ) async {
      final page = AccountsPage(tester);
      await page.open();
      await page.connect(Tracker.simkl);
      // The network goes as the browser comes to the front.
      page.simkl.toAnswer.addAll([silence, silence]);
      await tester.pump(const Duration(seconds: 15));
      final before = page.simkl.asksAt.length;
      await tester.pump(const Duration(seconds: 6));
      expect(page.simkl.asksAt, hasLength(before), reason: 'a longer wait');
      page.simkl.allow();
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pumpAndSettle();
      expect(page.isIn(Tracker.simkl), isTrue);
    });

    testWidgets('left just before the yes, it signs nobody in', (tester) async {
      final page = AccountsPage(tester);
      await page.open();
      await page.connect(Tracker.simkl);
      page.simkl
        ..allow()
        ..hold();
      await tester.pump(const Duration(seconds: 5));
      expect(page.simkl.asksAt, hasLength(1));
      await tester.binding.handlePopRoute();
      page.simkl.letGo();
      await tester.pumpAndSettle();
      await tester.pump(const Duration(minutes: 1));
      expect(find.byType(NfCodeBox), findsNothing);
      expect(page.isIn(Tracker.simkl), isFalse);
      expect(_line(tester, Tracker.simkl), 'Not connected');
      expect(find.text('Simkl is connected.'), findsNothing);
      expect(page.simkl.asksAt, hasLength(1));
    });

    testWidgets('a bot check is met with DNS over HTTPS, unless that is on', (
      tester,
    ) async {
      for (final dns in [false, true]) {
        final page = AccountsPage(tester);
        page.simkl.toCode.add(webPage);
        await page.open(dns: dns);
        await page.connect(Tracker.simkl);
        expect(
          find.textContaining('a web page instead of data'),
          findsOneWidget,
        );
        expect(
          find.textContaining('DNS over HTTPS'),
          dns ? findsNothing : findsOneWidget,
        );
        await tester.tap(_button('Close'));
        await tester.pumpAndSettle();
      }
    });

    testWidgets('a screen reader spells the code, and hears each change', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final page = AccountsPage(tester);
      await page.open(preset: _tv);
      await page.connect(Tracker.simkl);
      expect(
        tester.getSemantics(find.byType(NfCodeBox)),
        isSemantics(label: firstCode.split('').join(' '), isButton: false),
      );
      expect(find.bySemanticsLabel('QR code for this address'), findsOneWidget);
      SemanticsFinder live(String words) =>
          find.semantics.byPredicate((node) => node.label == words);
      expect(
        live('Waiting for Simkl…').evaluate().single,
        isSemantics(isLiveRegion: true),
      );
      page.simkl.toAnswer.add(page.simkl.declined);
      await _nextAnswer(tester);
      expect(
        live('You declined at Simkl.').evaluate().single,
        isSemantics(isLiveRegion: true),
      );
      semantics.dispose();
    });

    for (final (preset, locale) in [
      (FormFactorPreset.phonePortrait, null),
      (FormFactorPreset.phonePortrait, const Locale('ar')),
      (FormFactorPreset.phoneLandscape, null),
      (FormFactorPreset.tabletPortrait, const Locale('ar')),
      (_tv, null),
    ]) {
      testWidgets('all of it can be reached at twice the text size '
          '(${preset.name}${locale == null ? '' : ', $locale'})', (
        tester,
      ) async {
        final page = AccountsPage(tester);
        await page.open(preset: preset, textScale: 2, locale: locale);
        await tester.ensureVisible(_row(Tracker.trakt));
        await tester.pumpAndSettle();
        await page.connect(Tracker.trakt);
        expect(tester.takeException(), isNull);
        expect(find.text(firstCode), findsOneWidget);
        expect(
          tester.widget<Text>(find.text(firstCode)).textDirection,
          TextDirection.ltr,
        );
        page.trakt.toAnswer.add(page.trakt.wrongApp);
        await _nextAnswer(tester);
        expect(tester.takeException(), isNull);
        final close = find.byType(NfButton);
        await tester.ensureVisible(close);
        await tester.pumpAndSettle();
        expect(close.hitTestable(), findsOneWidget);
      });
    }
  });

  group("On the service's page", () {
    /// What MyAnimeList's page goes on to when somebody says yes.
    Future<Uri?> yes(Uri page) async => Uri.parse(
      'http://localhost/?code=stand-in&state=${page.queryParameters['state']}',
    );

    /// And AniList's.
    Future<Uri?> aniListYes(Uri _) async => Uri(
      scheme: 'http',
      host: 'localhost',
      path: '/',
      fragment: '${'access'}_token=stand-in&expires_in=31536000',
    );

    testWidgets('a yes connects MyAnimeList and AniList', (tester) async {
      final page = AccountsPage(tester)..atPage = yes;
      await page.open();
      await page.connect(Tracker.myAnimeList);
      expect(page.shown.single.host, 'myanimelist.net');
      expect(find.text('MyAnimeList is connected.'), findsOneWidget);
      expect(_line(tester, Tracker.myAnimeList), 'Connected');
      page.atPage = aniListYes;
      await page.connect(Tracker.aniList);
      expect(page.shown.last.host, 'anilist.co');
      expect(page.isIn(Tracker.aniList), isTrue);
    });

    testWidgets('closed, it says nothing', (tester) async {
      final page = AccountsPage(tester);
      await page.open();
      await page.connect(Tracker.aniList);
      expect(page.shown, hasLength(1));
      expect(find.byType(NfButton), findsNothing);
      expect(_line(tester, Tracker.aniList), 'Not connected');
    });

    testWidgets('a no is said, and another try shows the page again', (
      tester,
    ) async {
      final page = AccountsPage(tester)
        ..atPage = (_) async =>
            Uri.parse('http://localhost/?error=access_denied');
      await page.open(preset: _tv);
      await page.connect(Tracker.myAnimeList);
      expect(find.text("MyAnimeList isn't connected"), findsOneWidget);
      expect(find.text('You declined at MyAnimeList.'), findsOneWidget);
      page.atPage = yes;
      for (var i = 0; i < 3 && focusedStopId() != 'alert.retry'; i++) {
        await pressKeys(tester, 'R');
      }
      expectFocus('alert.retry');
      await pressKeys(tester, 'O');
      await tester.pumpAndSettle();
      expect(page.shown, hasLength(2));
      expect(
        page.shown.first.queryParameters['state'],
        isNot(page.shown.last.queryParameters['state']),
      );
      expect(page.isIn(Tracker.myAnimeList), isTrue);
      expectFocus('settings-accounts.mal');
    });

    testWidgets('without a network no page opens', (tester) async {
      final page = AccountsPage(tester)..down = true;
      await page.open();
      await page.connect(Tracker.aniList);
      expect(page.shown, isEmpty);
      expect(
        find.text("Can't reach AniList. Check your connection."),
        findsOneWidget,
      );
      await tester.tap(_button('Close'));
      await tester.pumpAndSettle();
      expect(find.byType(NfButton), findsNothing);
    });

    testWidgets(
      "it says when the app's own browser can't start",
      (tester) async {
        final page = AccountsPage(tester)
          ..atPage = (_) async => throw PlatformException(code: 'engine');
        await page.open(preset: _desktop);
        await page.connect(Tracker.aniList);
        expect(
          find.textContaining("SkyStream's own browser can't start."),
          findsOneWidget,
        );
        expect(
          find.textContaining('WebView2'),
          debugDefaultTargetPlatformOverride == TargetPlatform.windows
              ? findsOneWidget
              : findsNothing,
        );
      },
      variant: const TargetPlatformVariant({
        TargetPlatform.windows,
        TargetPlatform.linux,
      }),
    );
  });

  group('A sign-in the device holds back', () {
    testWidgets('is looked for by a press, and connected if it is there now', (
      tester,
    ) async {
      final page = AccountsPage(tester);
      final session = page.sessions[Tracker.trakt]!
        ..account = TrackerAccount.stuck
        ..found = TrackerAccount.connected;
      await page.open();
      await page.connect(Tracker.trakt);
      expect(session.looks, [true]);
      expect(find.byType(NfCodeBox), findsNothing);
      expect(find.text('Trakt is connected.'), findsOneWidget);
    });

    testWidgets('leads to a new one if it is not', (tester) async {
      final page = AccountsPage(tester);
      page.sessions[Tracker.trakt]!
        ..account = TrackerAccount.unknown
        ..found = TrackerAccount.notConnected;
      await page.open();
      await page.connect(Tracker.trakt);
      expect(find.text(firstCode), findsOneWidget);
    });
  });

  group('A sign-in of no use', () {
    for (final (account, title) in [
      (TrackerAccount.ended, 'Your Trakt sign-in has ended'),
      (TrackerAccount.stuck, "SkyStream can't read your Trakt sign-in"),
    ]) {
      testWidgets('can be renewed: ${account.name}', (tester) async {
        final page = AccountsPage(tester);
        page.sessions[Tracker.trakt]!.account = account;
        await page.open(preset: _tv);
        await page.connect(Tracker.trakt);
        expect(find.text(title), findsOneWidget);
        expect(find.byType(NfCodeBox), findsNothing);
        expectFocus('alert.again');
        await press(tester, 'O');
        await tester.pumpAndSettle();
        expect(find.text(firstCode), findsOneWidget);
        page.trakt.allow();
        await _nextAnswer(tester);
        expect(_line(tester, Tracker.trakt), 'Connected');
        expectFocus('settings-accounts.trakt');
      });

      testWidgets('can be given up: ${account.name}', (tester) async {
        final page = AccountsPage(tester);
        final session = page.sessions[Tracker.trakt]!..account = account;
        await page.open();
        await page.connect(Tracker.trakt);
        await tester.tap(_button('Cancel'));
        await tester.pumpAndSettle();
        expect(session.account, account);
        expect(find.byType(NfCodeBox), findsNothing);

        await page.connect(Tracker.trakt);
        await tester.tap(_button('Disconnect'));
        await tester.pumpAndSettle();
        expect(_line(tester, Tracker.trakt), 'Not connected');
        expect(find.byType(NfCodeBox), findsNothing);
      });
    }

    testWidgets('names what giving it up loses', (tester) async {
      final page = AccountsPage(tester);
      page.sessions[Tracker.trakt]!.account = TrackerAccount.ended;
      await page.reports.add(
        WatchEvent.watched,
        MultimediaItem(
          title: 'A film',
          url: 'https://films.example/1',
          posterUrl: '',
          imdbId: 'tt0900001',
          contentType: MultimediaContentType.movie,
        ),
        null,
        progress: 1,
        session: 'one',
      );
      await page.open();
      await page.connect(Tracker.trakt);
      expect(
        find.text(
          'Sign in again to go on syncing what you watch. If you disconnect, '
          'what you watched stays on Trakt. One thing you watched hasn\'t been '
          'sent yet. Disconnecting loses it.',
        ),
        findsOneWidget,
      );
    });
  });

  group('Disconnecting', () {
    testWidgets('asks first, and does it at once', (tester) async {
      final page = AccountsPage(tester);
      page.sessions[Tracker.trakt]!.account = TrackerAccount.connected;
      await page.open();
      await page.connect(Tracker.trakt);
      expect(find.text('Disconnect Trakt?'), findsOneWidget);
      expect(find.text('What you watched stays on Trakt.'), findsOneWidget);
      await tester.tap(_button('Cancel'));
      await tester.pumpAndSettle();
      expect(page.isIn(Tracker.trakt), isTrue);
      await page.connect(Tracker.trakt);
      await tester.tap(_button('Disconnect'));
      await tester.pumpAndSettle();
      expect(_line(tester, Tracker.trakt), 'Not connected');
    });

    testWidgets('names what would be lost', (tester) async {
      final page = AccountsPage(tester);
      final session = page.sessions[Tracker.simkl]!
        ..account = TrackerAccount.unknown;
      for (final (i, imdb) in ['tt0900001', 'tt0900002'].indexed) {
        await page.reports.add(
          i == 0 ? WatchEvent.watched : WatchEvent.stopped,
          MultimediaItem(
            title: 'A film',
            url: 'https://films.example/$i',
            posterUrl: '',
            imdbId: imdb,
            contentType: MultimediaContentType.movie,
          ),
          null,
          progress: 1,
          session: 'one',
        );
      }
      session.account = TrackerAccount.connected;
      await page.open();
      await page.connect(Tracker.simkl);
      expect(
        find.text(
          "What you watched stays on Simkl. One thing you watched hasn't been "
          'sent yet and will be lost.',
        ),
        findsOneWidget,
      );
    });
  });

  testWidgets('a row that is at it for long shows that', (tester) async {
    final page = AccountsPage(tester);
    final leaves = Completer<Uri?>();
    page.atPage = (_) => leaves.future;
    await page.open();
    final spinner = find.descendant(
      of: _row(Tracker.aniList),
      matching: find.byType(NfSpinner),
    );
    await page.press(Tracker.aniList);
    await tester.pump(const Duration(milliseconds: 300));
    expect(spinner, findsNothing);
    await tester.pump(const Duration(milliseconds: 200));
    expect(spinner, findsOneWidget);
    leaves.complete(null);
    await tester.pumpAndSettle();
    expect(spinner, findsNothing);
  });

  // Last, since the letters stay for whatever comes after them.
  group('In the app\'s own letters', () {
    setUpAll(loadAppTestFonts);

    for (final tracker in [Tracker.trakt, Tracker.simkl]) {
      testWidgets('no button of the code is cut off on a phone at twice the '
          'text size (${tracker.title})', (tester) async {
        final page = AccountsPage(tester);
        await page.open(preset: FormFactorPreset.phonePortrait, textScale: 2);
        await tester.ensureVisible(_row(tracker));
        await tester.pumpAndSettle();
        await page.connect(tracker);
        final labels = tester.renderObjectList<RenderParagraph>(
          find.descendant(
            of: find.byType(NfButton),
            matching: find.byType(RichText),
          ),
        );
        expect(labels, hasLength(greaterThan(1)));
        for (final label in labels) {
          expect(
            label.didExceedMaxLines,
            isFalse,
            reason: label.text.toPlainText(),
          );
        }
      });
    }
  });
}
