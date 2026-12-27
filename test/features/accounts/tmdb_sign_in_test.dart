// Settings, Accounts: the row for TMDB and its sign-in, which has a page and no code
// (batch 2, part B). What all sign-ins share is connect_tracker_test.dart's.
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show NfButton, NfCodeBox, NfQrCode, NfRow;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, findStop, focusedStopId, press;
import 'package:skystream/common/tracking/tracker.dart';

import '../../support/app_golden.dart';
import '../../support/browser_probe.dart';
import 'support/accounts_page.dart';

const _tmdb = TitleAccount.tmdb;
const _tv = FormFactorPreset.tv;
const _desktop = FormFactorPreset.desktop;

final Finder _row = find.widgetWithText(NfRow, 'TMDB');
Finder _button(String label) => find.widgetWithText(NfButton, label);

String? _line(WidgetTester tester) => tester.widget<NfRow>(_row).line;

/// Lets the next question go out, and what it brings settle.
Future<void> _nextAnswer(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 5));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(loadAppTestFonts);

  testWidgets('without a key there is no row, unless somebody is signed in and '
      'may want to leave', (tester) async {
    final page = AccountsPage(tester);
    await page.open(ids: false);
    expect(_row, findsNothing);
    page.sessions[_tmdb]!.account = TrackerAccount.connected;
    await tester.pumpAndSettle();
    expect(_line(tester), 'Connected');
  });

  testWidgets('on a phone a button opens the page, and the yes there is the '
      'sign-in', (tester) async {
    final browser = BrowserProbe(tester);
    final page = AccountsPage(tester);
    await page.open();
    await page.connect(_tmdb);
    expect(find.text('Connect TMDB'), findsOneWidget);
    expect(
      find.text("Open TMDB's page and allow SkyStream there."),
      findsOneWidget,
    );
    expect(find.text('Waiting for TMDB…'), findsOneWidget);
    expect(find.byType(NfCodeBox), findsNothing);
    expect(find.byType(NfQrCode), findsNothing);
    await tester.tap(_button('Open themoviedb.org'));
    await tester.pumpAndSettle();
    expect('${browser.opened.single}', page.tmdb.page);

    await _nextAnswer(tester);
    expect(page.isIn(_tmdb), isFalse);
    page.tmdb.isAllowed = true;
    await _nextAnswer(tester);
    expect(find.text('TMDB is connected.'), findsOneWidget);
    expect(_line(tester), 'Connected');
  });

  testWidgets('whoever comes back from the browser is asked for within the '
      "service's own pace", (tester) async {
    final page = AccountsPage(tester);
    await page.open();
    await page.connect(_tmdb);
    page.tmdb.isAllowed = true;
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
    await _nextAnswer(tester);
    expect(page.isIn(_tmdb), isTrue);
    expect(page.tmdb.asks, 1);
  });

  testWidgets('without a browser it says where to go', (tester) async {
    BrowserProbe(tester).answer = () async => false;
    final page = AccountsPage(tester);
    await page.open();
    await page.connect(_tmdb);
    await tester.tap(_button('Open themoviedb.org'));
    await tester.pumpAndSettle();
    expect(
      find.text('No browser opened. Go to ${page.tmdb.address} on any device.'),
      findsOneWidget,
    );
  });

  testWidgets(
    'on a computer the button has the focus, beside a QR code for the '
    'phone',
    (tester) async {
      final browser = BrowserProbe(tester);
      final page = AccountsPage(tester);
      await page.open(preset: _desktop);
      await page.connect(_tmdb);
      expect(
        tester.widget<NfQrCode>(find.byType(NfQrCode)).data,
        page.tmdb.page,
      );
      expect(find.text(page.tmdb.address), findsOneWidget);
      expect(find.byType(NfCodeBox), findsNothing);
      expectFocus('form.go');
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expect(browser.opened, hasLength(1));
    },
  );

  testWidgets('on a TV there are the QR code and the address, which has the '
      'focus; an OK too many closes nothing', (tester) async {
    final page = AccountsPage(tester);
    await page.open(preset: _tv);
    await page.connect(_tmdb);
    expect(
      find.text(
        'Scan the QR code with your phone, or go to the address on any device. '
        'Then allow SkyStream there.',
      ),
      findsOneWidget,
    );
    expect(tester.widget<NfQrCode>(find.byType(NfQrCode)).data, page.tmdb.page);
    expect(find.text(page.tmdb.address), findsOneWidget);
    expectFocus('form.code');
    await press(tester, 'OO');
    await tester.pumpAndSettle();
    expectFocus('form.code');
    page.tmdb.isAllowed = true;
    await _nextAnswer(tester);
    expect(page.isIn(_tmdb), isTrue);
    expectFocus('settings-accounts.tmdb');
  });

  testWidgets('a page that is too old is said, and a new one is given', (
    tester,
  ) async {
    final page = AccountsPage(tester);
    await page.open(preset: _tv);
    await page.connect(_tmdb);
    final first = page.tmdb.page;
    page.tmdb.next.add((401, 33));
    await _nextAnswer(tester);
    expect(find.text('The code has expired.'), findsOneWidget);
    expectFocus('form.go');
    await press(tester, 'O');
    await tester.pumpAndSettle();
    expect(page.tmdb.page, isNot(first));
    expect(find.text(page.tmdb.address), findsOneWidget);
    expectFocus('form.code');
  });

  for (final (preset, start) in [(_tv, 'form.code'), (_desktop, 'form.go')]) {
    testWidgets(
      'whoever has allowed it, and whose answer got lost, begins again '
      'beside the waiting (${preset.name})',
      (tester) async {
        final page = AccountsPage(tester);
        await page.open(preset: preset);
        await page.connect(_tmdb);
        final first = page.tmdb.page;
        await _nextAnswer(tester);
        expect(_button('Retry'), findsNothing);

        page.tmdb.next.add((503, 11));
        await _nextAnswer(tester);
        expect(find.text("Can't reach TMDB. Trying again…"), findsOneWidget);
        expect(_button('Retry'), findsNothing, reason: 'it may be on its way');
        await _nextAnswer(tester);
        await _nextAnswer(tester);
        expect(find.text('Waiting for TMDB…'), findsOneWidget);
        expect(_button('Retry'), findsOneWidget);
        expectFocus(start);

        for (final key in ['D', 'R', 'R', 'R', 'L', 'L', 'L']) {
          if (focusedStopId() == 'form.again') break;
          await press(tester, key);
        }
        expectFocus('form.again');
        await press(tester, 'O');
        await tester.pumpAndSettle();
        expect(page.tmdb.page, isNot(first));
        expect(find.text(page.tmdb.address), findsOneWidget);
        expect(_button('Retry'), findsNothing);
        expectFocus(start);
        page.tmdb.isAllowed = true;
        await _nextAnswer(tester);
        expect(page.isIn(_tmdb), isTrue);
      },
    );
  }

  testWidgets('left, it asks no more, and nobody is signed in', (tester) async {
    final page = AccountsPage(tester);
    await page.open();
    await page.connect(_tmdb);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    page.tmdb.isAllowed = true;
    await tester.pump(const Duration(minutes: 1));
    expect(page.tmdb.asks, 0);
    expect(page.isIn(_tmdb), isFalse);
  });

  testWidgets(
    'to a screen reader the address on a TV is a text, not a button',
    (tester) async {
      final semantics = tester.ensureSemantics();
      final page = AccountsPage(tester);
      await page.open(preset: _tv);
      await page.connect(_tmdb);
      expect(
        find.semantics.byLabel(page.tmdb.address).evaluate().single,
        isSemantics(isButton: false, isFocused: true),
      );
      semantics.dispose();
    },
  );

  testWidgets('disconnecting says that everything stays there', (tester) async {
    final page = AccountsPage(tester);
    page.sessions[_tmdb]!.account = TrackerAccount.connected;
    await page.open();
    await page.connect(_tmdb);
    expect(find.text('Disconnect TMDB?'), findsOneWidget);
    expect(
      find.text('Your watchlist and ratings stay on TMDB.'),
      findsOneWidget,
    );
    await tester.tap(_button('Disconnect'));
    await tester.pumpAndSettle();
    expect(_line(tester), 'Not connected');
  });

  testWidgets('one that has ended can be renewed', (tester) async {
    final page = AccountsPage(tester);
    page.sessions[_tmdb]!.account = TrackerAccount.ended;
    await page.open();
    await page.connect(_tmdb);
    expect(find.text('Your TMDB sign-in has ended'), findsOneWidget);
    expect(
      find.text('Your watchlist and ratings stay on TMDB.'),
      findsOneWidget,
    );
    await tester.tap(_button('Sign in again'));
    await tester.pumpAndSettle();
    page.tmdb.isAllowed = true;
    await _nextAnswer(tester);
    expect(_line(tester), 'Connected');
  });

  for (final (preset, locale) in [
    (FormFactorPreset.phonePortrait, null),
    (FormFactorPreset.phonePortrait, const Locale('ar')),
    (FormFactorPreset.phoneLandscape, null),
    (FormFactorPreset.tabletPortrait, const Locale('ar')),
    (_tv, null),
  ]) {
    testWidgets('all of it can be reached at twice the text size '
        '(${preset.name}${locale == null ? '' : ', $locale'})', (tester) async {
      final page = AccountsPage(tester);
      await page.open(preset: preset, textScale: 2, locale: locale);
      // On a phone on its side the row lies too far below to be built.
      await tester.scrollUntilVisible(
        _row,
        80,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.pumpAndSettle();
      await page.connect(_tmdb);
      // With each button that it can have.
      page.tmdb.next.add((503, 11));
      for (var i = 0; i < 3; i++) {
        await _nextAnswer(tester);
      }
      expect(findStop('form.again'), findsOneWidget);
      expect(tester.takeException(), isNull);
      expect(findStop('form.cancel'), findsOneWidget);
      final labels = tester.renderObjectList<RenderParagraph>(
        find.descendant(
          of: find.byType(NfButton),
          matching: find.byType(RichText),
        ),
      );
      for (final label in labels) {
        expect(
          label.didExceedMaxLines,
          isFalse,
          reason: label.text.toPlainText(),
        );
      }
      await tester.ensureVisible(findStop('form.cancel'));
      await tester.pumpAndSettle();
      expect(findStop('form.cancel').hitTestable(), findsOneWidget);
    });
  }
}
