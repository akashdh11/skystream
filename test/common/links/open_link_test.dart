// A link that leaves the app (plan 6A, Task 6A-10): the browser has it, or, on a
// TV and where the system can't open it, a person reads the address.
import 'dart:async' show Completer, unawaited;

import 'package:flutter/services.dart'
    show MethodCall, PlatformException, SystemChannels;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show
        NfButton,
        NfDialogSurface,
        NfQrCode,
        NfSheetSurface,
        NfToastHost,
        NfTvPanelSurface;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, press;
import 'package:skystream/common/links/open_link.dart';

import '../../support/app_golden.dart';
import '../../support/browser_probe.dart';
import '../../support/test_logging.dart';

final _address = Uri.parse('https://www.example.test/a?b=1');
const _shown = 'www.example.test/a?b=1';
const _notOpened = "Couldn't open this address";
const _elsewhere = 'Open this address on your phone or computer';

void main() {
  /// How often a link has been dealt with to its end.
  late int over;
  setUp(() => over = 0);

  /// Pumps a page with one button, `Go`, that opens [address], or [_address].
  Future<void> pump(
    WidgetTester tester, {
    FormFactorPreset preset = FormFactorPreset.phonePortrait,
    Locale? locale,
    Uri? address,
    bool hasOwnApp = false,
    bool hidesAddress = false,
  }) => pumpAppScreen(
    tester,
    Center(
      child: Builder(
        builder: (context) => NfButton(
          label: 'Go',
          stopId: 'go',
          autofocus: true,
          onPressed: () => unawaited(
            openLink(
              context,
              address ?? _address,
              hasOwnApp: hasOwnApp,
              hidesAddress: hidesAddress,
            ).then((_) => over++),
          ),
        ),
      ),
    ),
    preset: preset,
    locale: locale,
    around: (navigator) =>
        NfToastHost(suppressed: ValueNotifier(false), child: navigator),
  );

  /// What the app has put on the clipboard.
  List<String> copied(WidgetTester tester, {bool fails = false}) {
    final texts = <String>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (
      MethodCall call,
    ) async {
      if (call.method != 'Clipboard.setData') return null;
      if (fails) {
        throw PlatformException(code: 'full', message: '$_address');
      }
      texts.add((call.arguments as Map<Object?, Object?>)['text']! as String);
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    return texts;
  }

  testWidgets('goes to the browser, and nothing else is seen', (tester) async {
    final browser = BrowserProbe(tester);
    await pump(tester);
    await tester.tap(find.text('Go'));
    await tester.pumpAndSettle();
    expect(browser.opened, [_address]);
    expect(find.text(_shown), findsNothing);
    expect(over, 1);
  });

  for (final (name, answer) in <(String, Future<bool> Function())>[
    ('says no', () async => false),
    (
      'fails',
      // Android's own words hold the address.
      () async => throw PlatformException(
        code: 'ACTIVITY_NOT_FOUND',
        message: 'No Activity found to handle intent { $_address }',
      ),
    ),
  ]) {
    testLogging('that the system $name for is shown, to copy', (tester) async {
      BrowserProbe(tester).answer = answer;
      final texts = copied(tester);
      await pump(tester, preset: FormFactorPreset.desktop);
      await tester.tap(find.text('Go'));
      await tester.pumpAndSettle();

      expect(find.byType(NfDialogSurface), findsOneWidget);
      expect(find.text(_notOpened), findsOneWidget);
      // Without the https:// that a browser adds by itself, and with the www.
      // that it doesn't.
      expect(find.text(_shown), findsOneWidget);
      expect(over, 0, reason: 'it is still on the screen');

      // The whole address is what goes on the clipboard.
      await tester.tap(find.text('Copy'));
      await tester.pumpAndSettle();
      expect(texts, ['$_address']);
      expect(find.byType(NfDialogSurface), findsNothing);
      expect(find.text('Copied'), findsOneWidget);
      expect(over, 1);
      expectLogHoldsNone(['example.test']);
    });
  }

  testLogging('stays on the screen when the clipboard fails', (tester) async {
    BrowserProbe(tester).answer = () async => false;
    copied(tester, fails: true);
    await pump(tester);
    await tester.tap(find.text('Go'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Copy'));
    await tester.pumpAndSettle();
    expect(find.text(_shown), findsOneWidget);
    expect(find.text('Copied'), findsNothing);
    expectLogHoldsNone(['example.test']);
  });

  testWidgets('is asked for once, however often it is pressed, and shown when '
      'the system never answers', (tester) async {
    final browser = BrowserProbe(tester)
      ..answer = () => Completer<bool>().future;
    await pump(tester);
    await tester.tap(find.text('Go'));
    await tester.pump();
    await tester.tap(find.text('Go'));
    await tester.pump(const Duration(seconds: 9));
    expect(browser.opened, hasLength(1));
    expect(find.text(_shown), findsNothing);

    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text(_shown), findsOneWidget);
    // The next one is asked for again.
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    browser.answer = () async => true;
    await tester.tap(find.text('Go'));
    await tester.pumpAndSettle();
    expect(browser.opened, hasLength(2));
    expect(find.text(_shown), findsNothing);
  });

  testWidgets('is shown on a TV, whose browser nobody has', (tester) async {
    final browser = BrowserProbe(tester);
    await pump(tester, preset: FormFactorPreset.tv);
    await press(tester, 'O');
    await tester.pumpAndSettle();

    expect(browser.opened, isEmpty);
    expect(find.byType(NfTvPanelSurface), findsOneWidget);
    expect(find.text(_elsewhere), findsOneWidget);
    expect(find.text(_shown), findsOneWidget);
    // The whole address, for the phone in one's hand.
    final code = tester.widget<NfQrCode>(find.byType(NfQrCode));
    expect(code.data, '$_address');
    expect(code.size, 220);
    // All of it can be seen at once, with Close under it.
    final panel = tester.getRect(find.byType(NfTvPanelSurface));
    for (final part in [
      find.byType(NfQrCode),
      find.text(_shown),
      find.text('Close'),
    ]) {
      expect(tester.getRect(part).expandToInclude(panel), panel);
    }
    expect(
      find.text('Copy'),
      findsNothing,
      reason: 'there is nowhere to paste',
    );
    expectFocus('link.close');

    await press(tester, 'O');
    await tester.pumpAndSettle();
    expect(find.byType(NfTvPanelSurface), findsNothing);
    expectFocus('go');
    expect(over, 1);
  });

  testWidgets(
    'is opened on a TV by an app of its own, and shown where there is '
    'none',
    (tester) async {
      final browser = BrowserProbe(tester);
      await pump(tester, preset: FormFactorPreset.tv, hasOwnApp: true);
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expect(browser.opened, [_address]);
      expect(browser.onlyApps, isTrue, reason: 'never a browser');
      expect(find.text(_shown), findsNothing);
      expect(over, 1);

      browser.answer = () async => false;
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expect(find.text(_elsewhere), findsOneWidget);
      expect(find.text(_shown), findsOneWidget);
    },
  );

  testWidgets('goes alone at two presses of Close in one frame', (
    tester,
  ) async {
    BrowserProbe(tester).answer = () async => false;
    await pump(tester);
    await tester.tap(find.text('Go'));
    await tester.pumpAndSettle();
    final close = tester.getCenter(find.text('Close'));
    await tester.tapAt(close);
    await tester.tapAt(close);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(NfSheetSurface), findsNothing);
    expect(find.text('Go'), findsOneWidget);
    expect(over, 1);
  });

  testWidgets('comes in a sheet on a phone, and reads from left to right in '
      'every language', (tester) async {
    BrowserProbe(tester).answer = () async => false;
    await pump(tester, locale: const Locale('ar'));
    await tester.tap(find.text('Go'));
    await tester.pumpAndSettle();
    expect(find.byType(NfSheetSurface), findsOneWidget);
    final address = tester.widget<Text>(find.text(_shown));
    expect(address.textDirection, TextDirection.ltr);
    // It stands at the side the page begins at.
    expect(address.textAlign, TextAlign.right);
  });

  testWidgets('has a QR code beside a larger screen, not on a phone, and none '
      'when it is too long to be scanned', (tester) async {
    BrowserProbe(tester).answer = () async => false;
    for (final (preset, code) in const [
      (FormFactorPreset.phonePortrait, false),
      (FormFactorPreset.tabletPortrait, true),
      (FormFactorPreset.desktop, true),
    ]) {
      await pump(tester, preset: preset);
      await tester.tap(find.text('Go'));
      await tester.pumpAndSettle();
      expect(find.text(_shown), findsOneWidget);
      expect(
        find.byType(NfQrCode),
        code ? findsOneWidget : findsNothing,
        reason: preset.name,
      );
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
    }
    await pump(
      tester,
      preset: FormFactorPreset.desktop,
      address: Uri.parse('https://example.test/${'a' * 300}'),
    );
    await tester.tap(find.text('Go'));
    await tester.pumpAndSettle();
    expect(find.text(_notOpened), findsOneWidget);
    expect(find.byType(NfQrCode), findsNothing);
  });

  testWidgets('shows nothing once the page that opened it has gone', (
    tester,
  ) async {
    final answer = Completer<bool>();
    BrowserProbe(tester).answer = () => answer.future;
    await pump(tester);
    await tester.tap(find.text('Go'));
    await tester.pump();
    await pumpAppScreen(tester, const SizedBox());
    answer.complete(false);
    await tester.pumpAndSettle();
    expect(find.text(_notOpened), findsNothing);
    expect(over, 1);
  });

  group('one that may hold a key', () {
    // Made up. A test that finds it says where, never what.
    const key = 'c4p7k9m2x8v5';
    final address = Uri.parse('https://addon.test/$key/configure?k=$key');

    /// Every text on the screen and everything a screen reader is told.
    List<String> said(WidgetTester tester) => [
      for (final text in tester.widgetList<Text>(find.byType(Text)))
        text.data ?? text.textSpan!.toPlainText(),
      for (final node in find.semantics.byPredicate((_) => true).evaluate())
        '${node.label} ${node.value} ${node.hint} ${node.tooltip} '
            '${node.identifier}',
    ];

    testLogging('goes to the browser whole', (tester) async {
      final browser = BrowserProbe(tester);
      await pump(tester, address: address, hidesAddress: true);
      await tester.tap(find.text('Go'));
      await tester.pumpAndSettle();
      expect(browser.opened.single == address, isTrue);
      expect(over, 1);
      expectLogHoldsNone([key]);
    });

    for (final (preset, code) in const [
      (FormFactorPreset.phonePortrait, false),
      (FormFactorPreset.tabletPortrait, true),
      (FormFactorPreset.desktop, true),
      (FormFactorPreset.tv, false),
    ]) {
      testLogging('that nothing opens is named by its host alone, on '
          '${preset.name}', (tester) async {
        final semantics = tester.ensureSemantics();
        BrowserProbe(tester).answer = () async => throw PlatformException(
          code: 'ACTIVITY_NOT_FOUND',
          message: 'No Activity found to handle intent { $address }',
        );
        final texts = copied(tester);
        await pump(
          tester,
          preset: preset,
          address: address,
          hidesAddress: true,
        );
        if (preset == FormFactorPreset.tv) {
          await press(tester, 'O');
        } else {
          await tester.tap(find.text('Go'));
        }
        await tester.pumpAndSettle();

        expect(find.text('addon.test'), findsOneWidget);
        expect(find.text('Copy'), findsNothing);
        // For the person's own phone; a TV is looked at by others.
        expect(find.byType(NfQrCode), code ? findsOneWidget : findsNothing);
        for (final one in said(tester)) {
          expect(one.contains(key), isFalse, reason: 'on the screen');
        }
        expect(texts, isEmpty);
        expectLogHoldsNone([key]);
        await tester.tap(find.text('Close'));
        await tester.pumpAndSettle();
        expect(over, 1);
        semantics.dispose();
      });
    }

    testWidgets('has no part of its host shown that looks like a key', (
      tester,
    ) async {
      BrowserProbe(tester).answer = () async => false;
      const long = 'a1b2c3d4e5f6a7b8c9d0e1f2a3b4c5d6';
      await pump(
        tester,
        address: Uri.parse('https://$long.addon.test/configure'),
        hidesAddress: true,
      );
      await tester.tap(find.text('Go'));
      await tester.pumpAndSettle();
      for (final one in said(tester)) {
        expect(one.contains(long), isFalse, reason: 'on the screen');
      }
      expect(find.textContaining('addon.test'), findsOneWidget);
    });
  });
}
