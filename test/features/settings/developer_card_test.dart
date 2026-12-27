// Who makes the app (plan 6A, Task 6A-10): the card as an alert on every
// device, its links, a remote's way through them, and the smallest phone with
// the largest text.
import 'dart:async' show unawaited;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show
        NfArtwork,
        NfArtworkScope,
        NfButton,
        NfDialogSurface,
        NfIcons,
        NfTvPanelSurface,
        PassThroughArtworkUrlResolver;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, press;
import 'package:skystream/features/settings/domain/about_links.dart';
import 'package:skystream/features/settings/presentation/developer_card.dart';

import '../../support/app_golden.dart';
import '../../support/browser_probe.dart';
import '../../support/silent_cache_manager.dart';

void main() {
  // How the links stand goes by how wide their names are.
  setUpAll(loadAppTestFonts);

  late SilentCacheManager pictures;
  setUp(() => pictures = SilentCacheManager());

  /// Pumps a page with one button, `Go`, and opens the card from it.
  Future<void> open(
    WidgetTester tester, {
    FormFactorPreset preset = FormFactorPreset.phonePortrait,
    Locale? locale,
    Size? window,
  }) async {
    await pumpAppScreen(
      tester,
      Center(
        child: Builder(
          builder: (context) => NfButton(
            label: 'Go',
            stopId: 'go',
            autofocus: true,
            onPressed: () => unawaited(showDeveloperCard(context)),
          ),
        ),
      ),
      preset: preset,
      locale: locale,
      around: (navigator) => NfArtworkScope(
        resolver: const PassThroughArtworkUrlResolver(),
        cacheManager: pictures,
        child: navigator,
      ),
    );
    if (window != null) {
      tester.view.physicalSize = window * tester.view.devicePixelRatio;
      await tester.pump();
    }
    await press(tester, 'O');
    await tester.pumpAndSettle();
    expect(find.byType(NfDialogSurface), findsOneWidget);
  }

  /// The four links as they stand, a line for each row of them.
  List<String> lines(WidgetTester tester) {
    final rows = <double, List<(double, String)>>{};
    for (final link
        in find
            .descendant(
              of: find.byType(NfDialogSurface),
              matching: find.byType(NfButton),
            )
            .evaluate()) {
      final button = link.widget as NfButton;
      if (!button.stopId!.startsWith('developer-links.')) continue;
      final box = tester.getRect(find.byWidget(button));
      (rows[box.top] ??= []).add((box.left, button.stopId!.split('.').last));
    }
    return [
      for (final top in rows.keys.toList()..sort())
        (rows[top]!..sort((a, b) => a.$1.compareTo(b.$1)))
            .map((link) => link.$2)
            .join(' '),
    ];
  }

  testWidgets(
    'says who, with a photo and where to find them; a link leaves the '
    'card where it is',
    (tester) async {
      final browser = BrowserProbe(tester);
      await open(tester);
      expect(pictures.askedUrls, [AboutLinks.photo]);
      expect(
        tester.widget<NfArtwork>(find.byType(NfArtwork)).failedIcon,
        NfIcons.person,
      );
      for (final (label, address) in [
        ('GitHub', AboutLinks.gitHub),
        ('LinkedIn', AboutLinks.linkedIn),
        ('Discord', AboutLinks.discord),
        ('Telegram', AboutLinks.telegram),
      ]) {
        browser.opened.clear();
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
        expect(browser.opened, [address], reason: label);
        expect(find.byType(NfDialogSurface), findsOneWidget, reason: label);
      }
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      expect(find.byType(NfDialogSurface), findsNothing);
    },
  );

  testWidgets('two presses of Close in one frame close the card alone', (
    tester,
  ) async {
    await open(tester);
    final close = tester.getCenter(find.text('Close'));
    await tester.tapAt(close);
    await tester.tapAt(close);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(NfDialogSurface), findsNothing);
    expect(find.text('Go'), findsOneWidget);
  });

  testWidgets('its name is the heading a screen reader hears as it opens', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await open(tester);
    final name = tester
        .getSemantics(find.text(AboutLinks.developer))
        .getSemanticsData();
    expect(name.headingLevel, 1);
    expect(name.flagsCollection.namesRoute, isTrue);
    expect(name.label, AboutLinks.developer);
    handle.dispose();
  });

  testWidgets('a remote starts on Close, goes up to the links and along them, '
      'and back', (tester) async {
    await open(tester, preset: FormFactorPreset.tv);
    expectFocus('developer.close');
    await press(tester, 'U');
    expectFocus('developer-links.github');
    await press(tester, 'L');
    expectFocus('developer-links.github');
    await press(tester, 'R');
    expectFocus('developer-links.linkedin');
    await press(tester, 'DD');
    expectFocus('developer.close');
    await press(tester, 'D');
    expectFocus('developer.close');
    // Up always leads to the first.
    await press(tester, 'U');
    expectFocus('developer-links.github');
    await press(tester, 'B');
    await tester.pumpAndSettle();
    expect(find.byType(NfDialogSurface), findsNothing);
    expectFocus('go');
  });

  testWidgets('every link can be reached with a remote, and shows its address '
      'over the card', (tester) async {
    final browser = BrowserProbe(tester);
    await open(tester, preset: FormFactorPreset.tv);
    // The way there depends on how many fit in a line.
    final toTelegram = lines(tester).length == 1 ? 'URRR' : 'URD';
    await press(tester, toTelegram);
    expectFocus('developer-links.telegram');
    await press(tester, 'O');
    await tester.pumpAndSettle();
    expect(browser.opened, isEmpty);
    expect(find.byType(NfTvPanelSurface), findsOneWidget);
    expect(
      find.text('${AboutLinks.telegram}'.replaceFirst('https://', '')),
      findsOneWidget,
    );
    await press(tester, 'B');
    await tester.pumpAndSettle();
    expect(find.byType(NfTvPanelSurface), findsNothing);
    expectFocus('developer-links.telegram');
  });

  for (final preset in FormFactorPreset.values) {
    for (final locale in const [Locale('en'), Locale('hi'), Locale('kn')]) {
      testWidgets('the links stand in twos or all in a line: ${preset.name}, '
          '$locale', (tester) async {
        await open(tester, preset: preset, locale: locale);
        // Never three and one. The letters of Hindi and Kannada are squares in a
        // test, wider than they are, so on a phone each may stand alone there.
        expect(
          lines(tester),
          anyOf([
            equals(['github linkedin discord telegram']),
            equals(['github linkedin', 'discord telegram']),
            if (locale.languageCode != 'en')
              equals(['github', 'linkedin', 'discord', 'telegram']),
          ]),
        );
      });
    }
  }

  testWidgets('right to left the links run the other way', (tester) async {
    await open(
      tester,
      preset: FormFactorPreset.desktop,
      locale: const Locale('ar'),
    );
    expect(lines(tester), ['linkedin github', 'telegram discord']);
  });

  testWidgets('with the largest text on the smallest phone every part can be '
      'read and pressed', (tester) async {
    final browser = BrowserProbe(tester);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    // One that doesn't fit is an error of its own here.
    await open(tester, window: const Size(320, 568));
    for (final (label, address) in [
      ('Telegram', AboutLinks.telegram),
      ('GitHub', AboutLinks.gitHub),
    ]) {
      await tester.ensureVisible(find.text(label));
      await tester.pumpAndSettle();
      browser.opened.clear();
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      expect(browser.opened, [address]);
    }
    await tester.ensureVisible(find.text('Close'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    expect(find.byType(NfDialogSurface), findsNothing);
  });
}
