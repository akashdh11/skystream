import 'dart:async';

import 'package:challenge_browser/challenge_browser.dart';
import 'package:challenge_browser/src/messages.g.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_host.dart';

/// The sheet with keys and a D-pad. A desktop target shows the page without a platform view; the
/// fake host plays the page, reporting where focus leaves it.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FakeHost host;

  setUp(() => host = FakeHost());

  const strings = ChallengeSheetStrings(
    note: 'Tick the box to continue.',
    retry: 'Retry',
    fullScreen: 'Full screen',
    exitFullScreen: 'Exit full screen',
    close: 'Close',
    done: 'Done',
    verified: 'Verified',
  );
  final desktop = TargetPlatformVariant.only(TargetPlatform.linux);

  /// Opens a sheet for [browser] on a [size] screen; completes with its result once it closes.
  Future<Future<ChallengeSheetResult>> open(
    WidgetTester tester,
    ChallengeBrowser browser, {
    Size size = const Size(1280, 800),
    bool tv = false,
    Future<void>? cleared,
    ChallengeSheetStrings strings = strings,
    Locale? locale,
    bool inTab = false,
    double systemBar = 0,
    double keyboard = 0,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.view.padding = FakeViewPadding(bottom: systemBar);
    tester.view.viewInsets = FakeViewPadding(bottom: keyboard);
    addTearDown(tester.view.reset);
    late Future<ChallengeSheetResult> result;
    Widget button(BuildContext context) => Center(
      child: ElevatedButton(
        onPressed: () =>
            result = showChallengeSheet(context, browser: browser, strings: strings, tv: tv, cleared: cleared),
        child: const Text('Open'),
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        locale: locale,
        supportedLocales: [const Locale('en'), ?locale],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        // As in the app: a tab's own navigator, under the app's bottom bar.
        home: inTab
            ? Scaffold(
                extendBody: true,
                body: Navigator(onGenerateRoute: (_) => MaterialPageRoute<void>(builder: button)),
                bottomNavigationBar: const ColoredBox(
                  key: Key('bottom bar'),
                  color: Color(0xFF2196F3),
                  child: SizedBox(height: 64, width: double.infinity),
                ),
              )
            : Builder(builder: (context) => Scaffold(body: button(context))),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    return result;
  }

  Future<void> leave(WidgetTester tester, ChallengeBrowser browser, FocusDirection direction) async {
    await host.emit(browser.id, PageEvent(kind: PageEventKind.focusExit, direction: direction));
    await tester.pump();
  }

  Future<String> press(WidgetTester tester, LogicalKeyboardKey key, {bool shift = false}) async {
    if (shift) await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(key);
    if (shift) await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pump();
    return _focused();
  }

  /// The app's strings: five buttons, and help under the note.
  const appStrings = ChallengeSheetStrings(
    note: '127.0.0.1 checks that you are a person. Finish the check below; SkyStream remembers it for a while.',
    retry: 'Retry',
    fullScreen: 'Full screen',
    exitFullScreen: 'Exit full screen',
    close: 'Close',
    done: 'Done',
    verified: 'Verified',
    quiet: "Don't open this automatically",
    help: 'Keeping Android System WebView updated helps.',
  );

  /// A button of the sheet, by its words or its icon's tooltip.
  Finder button(String label) {
    final words = find.ancestor(of: find.text(label), matching: find.bySubtype<ButtonStyleButton>());
    if (words.evaluate().isNotEmpty) return words;
    return find.byWidgetPredicate((widget) => widget is IconButton && widget.tooltip == label);
  }

  /// Opens a phone's menu of other buttons (Material's "Show menu"), and returns what it offers.
  Future<List<String>> more(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Show menu'));
    await tester.pumpAndSettle();
    return [
      for (final item in tester.widgetList<PopupMenuItem<VoidCallback>>(find.byType(PopupMenuItem<VoidCallback>)))
        ((item.child! as ListTile).title! as Text).data!,
    ];
  }

  testWidgets('desktop: a dialog where Tab goes through the page and every button, and Escape closes it', (
    tester,
  ) async {
    final browser = await ChallengeBrowser.create();
    final result = await open(tester, browser);
    expect(tester.getSize(_card), const Size(480, 640));
    expect(_focused(), 'page', reason: 'the keyboard starts in the page');
    expect(host.callsOf('focus').last, [browser.id, true]);

    // Tab inside the page is the page's; it reports leaving at its last control.
    await leave(tester, browser, FocusDirection.forward);
    final order = [_focused()];
    for (var i = 0; i < 4; i++) {
      order.add(await press(tester, LogicalKeyboardKey.tab));
    }
    expect(order, ['Close', 'Done', 'Retry', 'Full screen', 'page']);
    expect(host.callsOf('focus').last, [browser.id, true], reason: 'entered at its first control');

    await leave(tester, browser, FocusDirection.backward);
    expect(_focused(), 'Full screen');
    expect(await press(tester, LogicalKeyboardKey.tab, shift: true), 'Retry');

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(await result, ChallengeSheetResult.closed);
  }, variant: desktop);

  testWidgets('Shift+Tab into the page enters it at its last control', (tester) async {
    final browser = await ChallengeBrowser.create();
    await open(tester, browser);
    await leave(tester, browser, FocusDirection.forward);
    expect(_focused(), 'Close');
    expect(await press(tester, LogicalKeyboardKey.tab, shift: true), 'page');
    expect(host.callsOf('focus').last, [browser.id, false]);
  }, variant: desktop);

  testWidgets("help shows under the note, and \"don't open this automatically\" closes it so", (tester) async {
    final browser = await ChallengeBrowser.create();
    final result = await open(
      tester,
      browser,
      strings: const ChallengeSheetStrings(
        note: 'Tick the box to continue.',
        retry: 'Retry',
        fullScreen: 'Full screen',
        exitFullScreen: 'Exit full screen',
        close: 'Close',
        done: 'Done',
        verified: 'Verified',
        quiet: "Don't open this automatically",
        help: 'Keeping your browser updated helps.',
      ),
    );
    expect(find.text('Keeping your browser updated helps.'), findsOneWidget);
    await tester.tap(find.text("Don't open this automatically"));
    await tester.pumpAndSettle();
    expect(await result, ChallengeSheetResult.quiet);
  }, variant: desktop);

  testWidgets('a small phone (360×640) keeps room for the page: Close and Done in sight, the rest under More', (
    tester,
  ) async {
    final browser = await ChallengeBrowser.create();
    final result = await open(tester, browser, size: const Size(360, 640), strings: appStrings);
    expect(
      tester.getSize(find.byType(ChallengeBrowserView)).height,
      greaterThanOrEqualTo(180),
      reason: 'the check needs room to be seen and ticked',
    );
    expect(find.text('Close').hitTestable(), findsOneWidget);
    expect(find.text('Done').hitTestable(), findsOneWidget);
    expect(await more(tester), ['Retry', 'Full screen', "Don't open this automatically"]);
    await tester.tap(find.text("Don't open this automatically"));
    await tester.pumpAndSettle();
    expect(await result, ChallengeSheetResult.quiet);
  });

  testWidgets(
    'a phone on its side (740×360) keeps room for the page: one line of words, the buttons beside the address',
    (tester) async {
      final browser = await ChallengeBrowser.create();
      const words = ChallengeSheetStrings(
        note:
            'example.org checks that you are a person. Finish the check below; the app remembers it for a while, '
            'and asks you again only once the site does.',
        retry: 'Retry',
        fullScreen: 'Full screen',
        exitFullScreen: 'Exit full screen',
        close: 'Close',
        done: 'Done',
        verified: 'Verified',
        help: 'Keeping the browser updated helps.',
      );
      final result = await open(tester, browser, size: const Size(740, 360), strings: words);
      expect(tester.getSize(find.byType(ChallengeBrowserView)).height, greaterThan(180));
      expect(find.text('Keeping the browser updated helps.'), findsNothing);
      // More, Close and Done stand above the page.
      final page = tester.getTopLeft(find.byType(ChallengeBrowserView)).dy;
      for (final button in [find.byType(PopupMenuButton<VoidCallback>), find.text('Close'), find.text('Done')]) {
        expect(tester.getBottomLeft(button).dy, lessThanOrEqualTo(page));
      }
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(await result, ChallengeSheetResult.done);
    },
  );

  testWidgets("a phone that is turned keeps the site's page: its view isn't built anew", (tester) async {
    final browser = await ChallengeBrowser.create();
    await open(tester, browser, size: const Size(360, 740), strings: appStrings);
    final view = tester.element(find.byType(ChallengeBrowserView));
    for (final size in const [Size(740, 360), Size(360, 740)]) {
      tester.view.physicalSize = size;
      await tester.pumpAndSettle();
      expect(tester.element(find.byType(ChallengeBrowserView)), same(view));
    }
  });

  testWidgets('the sheet reads English and runs left to right in an app set to Arabic', (tester) async {
    final browser = await ChallengeBrowser.create();
    final result = await open(
      tester,
      browser,
      size: const Size(360, 640),
      strings: appStrings,
      locale: const Locale('ar'),
    );
    expect(Directionality.of(tester.element(find.text('Close'))), TextDirection.ltr);
    expect(find.byTooltip('Show menu'), findsOneWidget, reason: "Material's own words, too");
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    expect(await result, ChallengeSheetResult.closed);
  });

  testWidgets('the dialog keeps room for the page, with every button in sight', (tester) async {
    final browser = await ChallengeBrowser.create();
    await open(tester, browser, strings: appStrings);
    expect(tester.getSize(find.byType(ChallengeBrowserView)).height, greaterThanOrEqualTo(300));
    for (final label in ['Retry', 'Full screen', "Don't open this automatically", 'Close', 'Done']) {
      expect(button(label).hitTestable(), findsOneWidget, reason: label);
    }
  }, variant: desktop);

  // On Windows and Linux the page is a window of its own over the app's: a menu that opened over it was
  // behind it, with Retry in it. The app's smallest window there is a phone's size.
  for (final (size, least) in const [(Size(1280, 800), 300), (Size(800, 600), 250), (Size(360, 640), 130)]) {
    testWidgets('${size.width.toInt()}×${size.height.toInt()}: every button is in sight, and none lies over the page', (
      tester,
    ) async {
      final browser = await ChallengeBrowser.create();
      await open(tester, browser, size: size, strings: appStrings);
      final page = tester.getRect(find.byType(ChallengeBrowserView));
      expect(page.height, greaterThanOrEqualTo(least));
      expect(find.byType(PopupMenuButton<VoidCallback>), findsNothing);
      for (final label in ['Retry', 'Full screen', "Don't open this automatically", 'Close', 'Done']) {
        expect(button(label).hitTestable(), findsOneWidget, reason: label);
        expect(tester.getRect(button(label)).overlaps(page), isFalse, reason: label);
      }
    }, variant: const TargetPlatformVariant({TargetPlatform.windows, TargetPlatform.linux}));
  }

  // The tests' font is about twice as wide as a device's: here the phone's buttons take two lines.
  for (final (name, size, least, labels) in [
    ('dialog', const Size(1280, 800), 200, ['Retry', 'Full screen', "Don't open this automatically", 'Close', 'Done']),
    ('small phone', const Size(360, 640), 150, ['Close', 'Done']),
  ]) {
    testWidgets('$name: text at twice its size leaves the page its room, and the buttons in sight', (tester) async {
      final browser = await ChallengeBrowser.create();
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await open(tester, browser, size: size, strings: appStrings);
      final page = tester.getSize(find.byType(ChallengeBrowserView));
      printOnFailure('page ${page.height}');
      expect(page.height, greaterThanOrEqualTo(least));
      for (final label in labels) {
        expect(button(label).hitTestable(), findsOneWidget, reason: label);
      }
      // The words that don't fit can be scrolled to.
      final words = find.ancestor(of: find.text(appStrings.note), matching: find.byType(SingleChildScrollView));
      await tester.drag(words, const Offset(0, -2000));
      await tester.pumpAndSettle();
      expect(find.text(appStrings.help!).hitTestable(), findsOneWidget);
    });
  }

  group('text at twice its size, by keys', () {
    // On a TV it takes a longer text than the app's: the window is 960 wide there.
    final long = ChallengeSheetStrings(
      note: appStrings.note * 2,
      retry: 'Retry',
      fullScreen: 'Full screen',
      exitFullScreen: 'Exit full screen',
      close: 'Close',
      done: 'Done',
      verified: 'Verified',
      help: appStrings.help,
    );

    bool inSight(WidgetTester tester, String words) => find.text(words).hitTestable().evaluate().isNotEmpty;

    Future<ChallengeBrowser> openLarge(WidgetTester tester, {required Size size, bool tv = false}) async {
      final browser = await ChallengeBrowser.create();
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await open(tester, browser, size: size, tv: tv, strings: long);
      return browser;
    }

    testWidgets('TV: the D-pad stops at the words, reads them to their end, and goes on to the page', (tester) async {
      final browser = await openLarge(tester, size: const Size(960, 540), tv: true);
      expect(_focused(), 'page');
      expect(inSight(tester, long.help!), isFalse);

      await leave(tester, browser, FocusDirection.up);
      expect(_focused(), long.note);
      expect(await press(tester, LogicalKeyboardKey.arrowUp), anyOf('Retry', 'Close', 'Done'));
      expect(await press(tester, LogicalKeyboardKey.arrowDown), long.note);

      var presses = 0;
      while (_focused() == long.note && presses < 30) {
        if (inSight(tester, long.help!)) break;
        await press(tester, LogicalKeyboardKey.arrowDown);
        presses++;
      }
      expect(_focused(), long.note, reason: 'the last words are read before the D-pad goes on');
      expect(inSight(tester, long.help!), isTrue);
      while (_focused() == long.note && presses < 30) {
        await press(tester, LogicalKeyboardKey.arrowDown);
        presses++;
      }
      expect(_focused(), 'page');
    }, variant: desktop);

    testWidgets('desktop: Tab stops at the words, and only while they don\'t fit', (tester) async {
      final browser = await openLarge(tester, size: const Size(1280, 800));
      await leave(tester, browser, FocusDirection.forward);
      final stops = [_focused()];
      for (var i = 0; i < 4; i++) {
        stops.add(await press(tester, LogicalKeyboardKey.tab));
      }
      expect(stops, ['Close', 'Done', 'Retry', 'Full screen', long.note]);

      tester.platformDispatcher.textScaleFactorTestValue = 0.5;
      await tester.pumpAndSettle();
      expect(_focused(), 'Full screen', reason: 'the words fit: the focus goes back');
      expect(await press(tester, LogicalKeyboardKey.tab), 'page');
    }, variant: desktop);
  });

  for (final scale in [1.0, 2.0]) {
    testWidgets('a tablet 600 high, text ×$scale: the keyboard leaves the page its room, and Close and Done in sight', (
      tester,
    ) async {
      final browser = await ChallengeBrowser.create();
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await open(tester, browser, size: const Size(960, 600), strings: appStrings);
      Rect page() => tester.getRect(find.byType(ChallengeBrowserView));

      // Gboard on the tablet emulator.
      tester.view.viewInsets = const FakeViewPadding(bottom: 368);
      await tester.pumpAndSettle();
      printOnFailure('page ${page().height}');
      expect(page().height, greaterThanOrEqualTo(120));
      expect(page().bottom, lessThanOrEqualTo(600 - 368));
      expect(find.text(appStrings.note), findsNothing);
      for (final label in ['Retry', 'Full screen', 'Close', 'Done']) {
        expect(button(label).hitTestable(), findsOneWidget, reason: label);
        expect(tester.getRect(button(label)).overlaps(page()), isFalse, reason: label);
      }
      expect(find.byTooltip('Show menu'), findsNothing, reason: 'it would close the keyboard, and itself');

      await tester.tap(button('Full screen'));
      await tester.pumpAndSettle();
      expect(page().height, greaterThanOrEqualTo(120));
      expect(button('Exit full screen').hitTestable(), findsOneWidget);
      await tester.tap(button('Exit full screen'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }

  // Less space round the dialog gives it more room inside: it must not go back to all its words for that.
  testWidgets('a tablet 800 high: the words wait above its keyboard too', (tester) async {
    final browser = await ChallengeBrowser.create();
    await open(tester, browser, size: const Size(1280, 800), strings: appStrings);
    for (final keyboard in [330.0, 350.0]) {
      tester.view.viewInsets = FakeViewPadding(bottom: keyboard);
      await tester.pumpAndSettle();
      expect(find.text(appStrings.note), findsNothing, reason: 'keyboard $keyboard');
      expect(tester.getSize(find.byType(ChallengeBrowserView)).height, greaterThanOrEqualTo(300));
    }
  });

  testWidgets('a tablet put in split screen while the check is open keeps every button within reach', (tester) async {
    final browser = await ChallengeBrowser.create();
    await open(tester, browser, size: const Size(960, 600), strings: appStrings);
    // A half of its height, and a third of its width with the keyboard there.
    tester.view.physicalSize = const Size(600, 400);
    await tester.pumpAndSettle();
    expect(find.text(appStrings.note), findsOneWidget);
    for (final label in ['Retry', 'Full screen', 'Close', 'Done']) {
      expect(button(label).hitTestable(), findsOneWidget, reason: label);
    }
    expect(await more(tester), contains("Don't open this automatically"));
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();

    tester.view.physicalSize = const Size(330, 700);
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pumpAndSettle();
    for (final label in ['Close', 'Done']) {
      expect(button(label).hitTestable(), findsOneWidget, reason: label);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets("the keyboard's coming and going leaves a tablet's page as it is, and brings every button back", (
    tester,
  ) async {
    final browser = await ChallengeBrowser.create();
    await open(tester, browser, size: const Size(960, 600), strings: appStrings);
    final view = tester.state(find.byType(ChallengeBrowserView));
    for (final keyboard in [368.0, 0.0]) {
      tester.view.viewInsets = FakeViewPadding(bottom: keyboard);
      // The dialog moves for some frames, and what is in it fits in each.
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 10));
        expect(tester.takeException(), isNull, reason: 'keyboard $keyboard, frame $i');
      }
      await tester.pumpAndSettle();
      expect(tester.state(find.byType(ChallengeBrowserView)), same(view), reason: 'keyboard $keyboard');
    }
    for (final label in ['Retry', 'Full screen', "Don't open this automatically", 'Close', 'Done']) {
      expect(button(label).hitTestable(), findsOneWidget, reason: label);
    }
  });

  testWidgets('full screen has room for every button in one line', (tester) async {
    final browser = await ChallengeBrowser.create();
    await open(tester, browser, strings: appStrings);
    await tester.tap(button('Full screen'));
    await tester.pumpAndSettle();
    for (final label in ['Retry', 'Exit full screen', "Don't open this automatically", 'Close', 'Done']) {
      expect(find.text(label).hitTestable(), findsOneWidget, reason: label);
    }
    expect(find.byTooltip('Show menu'), findsNothing);
  }, variant: desktop);

  testWidgets('phone: a bottom sheet that leaves focus alone, which Done closes', (tester) async {
    final browser = await ChallengeBrowser.create();
    final result = await open(tester, browser, size: const Size(400, 800));
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(host.callsOf('focus'), isEmpty);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(await result, ChallengeSheetResult.done);
  });

  // A bottom sheet takes a vertical drag for itself: the page under the finger never scrolled, and a drag
  // down took the whole sheet away. As Linux: Android's page is empty in a test, with nothing to drag.
  testWidgets('phone: a drag on the page is the page\'s, and never moves the sheet', (tester) async {
    final browser = await ChallengeBrowser.create();
    var closed = false;
    unawaited((await open(tester, browser, size: const Size(400, 800))).then((_) => closed = true));
    await tester.drag(find.byType(ChallengeBrowserView), const Offset(0, 400));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(closed, isFalse);
  }, variant: desktop);

  testWidgets('phone: the page claims its own drags, ahead of anything around it', (tester) async {
    final browser = await ChallengeBrowser.create();
    await open(tester, browser, size: const Size(400, 800));
    final view = tester.widget<ChallengeBrowserView>(find.byType(ChallengeBrowserView));
    final made = [for (final factory in view.gestureRecognizers) factory.constructor()];
    addTearDown(() {
      for (final recognizer in made) {
        recognizer.dispose();
      }
    });
    expect(made, contains(isA<EagerGestureRecognizer>()));
  });

  testWidgets('phone: the handle still pulls the sheet down', (tester) async {
    final browser = await ChallengeBrowser.create();
    final result = await open(tester, browser, size: const Size(400, 800));
    final sheet = tester.getRect(find.byType(BottomSheet));
    await tester.dragFrom(Offset(sheet.center.dx, sheet.top + 12), const Offset(0, 600));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    expect(await result, ChallengeSheetResult.closed);
  });

  testWidgets('phone: opened from a tab, the sheet is over the app\'s bottom bar', (tester) async {
    final browser = await ChallengeBrowser.create();
    await open(tester, browser, size: const Size(400, 800), inTab: true);
    expect(find.byKey(const Key('bottom bar')), findsOneWidget);
    expect(find.byKey(const Key('bottom bar')).hitTestable(), findsNothing, reason: 'under the sheet and its barrier');
  });

  testWidgets('phone: Close and Done clear the system\'s navigation bar', (tester) async {
    final browser = await ChallengeBrowser.create();
    await open(tester, browser, size: const Size(400, 800), systemBar: 48);
    for (final label in ['Close', 'Done']) {
      expect(tester.getRect(find.text(label)).bottom, lessThanOrEqualTo(800 - 48), reason: label);
    }
  });

  testWidgets('phone: the page and its buttons stay above the keyboard', (tester) async {
    final browser = await ChallengeBrowser.create();
    await open(tester, browser, size: const Size(400, 800), keyboard: 300);
    for (final label in ['Close', 'Done']) {
      expect(tester.getRect(find.text(label)).bottom, lessThanOrEqualTo(800 - 300), reason: label);
    }
    expect(tester.getRect(find.byType(ChallengeBrowserView)).bottom, lessThanOrEqualTo(800 - 300));
    expect(tester.takeException(), isNull);
  });

  testWidgets('TV: the whole screen, the D-pad goes up from the page to the buttons and back, Back closes', (
    tester,
  ) async {
    final browser = await ChallengeBrowser.create();
    final result = await open(tester, browser, size: const Size(960, 540), tv: true);
    expect(tester.getSize(_card), const Size(960, 540));
    expect(find.text('Full screen'), findsNothing);
    expect(_focused(), 'page', reason: 'the D-pad starts in the page');

    // The buttons sit above the page: up leaves a challenge's frame in a press or two.
    await leave(tester, browser, FocusDirection.up);
    expect(['Retry', 'Close', 'Done'], contains(_focused()));
    final across = [_focused()];
    for (var i = 0; i < 2; i++) {
      across.add(await press(tester, LogicalKeyboardKey.arrowRight));
    }
    for (var i = 0; i < 2; i++) {
      across.add(await press(tester, LogicalKeyboardKey.arrowLeft));
    }
    expect(across, ['Retry', 'Close', 'Done', 'Close', 'Retry']);
    expect(await press(tester, LogicalKeyboardKey.arrowDown), 'page');
    expect(host.callsOf('focus').last, [browser.id, true]);

    // Back.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(await result, ChallengeSheetResult.closed);
  }, variant: desktop);

  testWidgets('TV: only the button with the focus is white, Done too', (tester) async {
    final browser = await ChallengeBrowser.create();
    await open(tester, browser, size: const Size(960, 540), tv: true, strings: appStrings);
    final colors = Theme.of(tester.element(button('Done'))).colorScheme;
    ({Color? fill, Color? words}) look(String label) => (
      fill: tester.widget<Material>(find.descendant(of: button(label), matching: find.byType(Material)).first).color,
      words: tester
          .renderObject<RenderParagraph>(find.descendant(of: button(label), matching: find.text(label)))
          .text
          .style
          ?.color,
    );
    final resting = (fill: colors.surfaceContainerHighest, words: colors.onSurface);

    const labels = ['Retry', "Don't open this automatically", 'Close', 'Done'];
    for (final label in labels) {
      expect(look(label), resting, reason: '$label, with the D-pad in the page');
    }
    await leave(tester, browser, FocusDirection.up);
    for (var i = 0; i < labels.length && _focused() != labels.first; i++) {
      await press(tester, LogicalKeyboardKey.arrowLeft);
    }
    for (final focused in labels) {
      await tester.pumpAndSettle();
      expect(_focused(), focused);
      for (final label in labels) {
        expect(
          look(label),
          label == focused ? (fill: colors.onSurface, words: colors.surface) : resting,
          reason: '$label, with $focused focused',
        );
      }
      await press(tester, LogicalKeyboardKey.arrowRight);
    }
  }, variant: desktop);

  testWidgets('a cleared check shows Verified, then closes by itself', (tester) async {
    final browser = await ChallengeBrowser.create();
    final cleared = Completer<void>();
    final result = await open(tester, browser, cleared: cleared.future);
    expect(find.text('Verified'), findsNothing);
    cleared.complete();
    await tester.pump();
    await tester.pump();
    expect(find.text('Verified'), findsOneWidget);
    expect(find.text(strings.note), findsNothing);
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(find.byType(Dialog), findsNothing);
    expect(await result, ChallengeSheetResult.verified);
  }, variant: desktop);

  // On a desktop Flutter puts its focus away while another app is in front, to give it back later: to a
  // node the sheet took with it, if the check cleared meanwhile.
  for (final opened in ['before', 'while']) {
    testWidgets('opened $opened another app is in front and closed behind it, the keys reach the app again', (
      tester,
    ) async {
      FocusManager.instance.listenToApplicationLifecycleChangesIfSupported();
      addTearDown(() => tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed));
      final browser = await ChallengeBrowser.create();
      final cleared = Completer<void>();
      if (opened == 'while') tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      final result = await open(tester, browser, cleared: cleared.future);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      cleared.complete();
      await tester.pump();
      await tester.pumpAndSettle(const Duration(seconds: 1));
      expect(await result, ChallengeSheetResult.verified);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(await press(tester, LogicalKeyboardKey.tab), 'Open');
    }, variant: desktop);
  }

  testWidgets('the button with the focus has a ring round it, clear of its own edge, and no other has', (tester) async {
    final browser = await ChallengeBrowser.create();
    await open(tester, browser, strings: appStrings);
    BorderSide sideOf(String label) {
      final material = find.descendant(of: button(label), matching: find.byType(Material)).first;
      return (tester.widget<Material>(material).shape! as OutlinedBorder).side;
    }

    const labels = ['Retry', 'Full screen', "Don't open this automatically", 'Close', 'Done'];
    for (final label in labels) {
      expect(sideOf(label).style, BorderStyle.none, reason: '$label, with the keys in the page');
    }
    final surface = Theme.of(tester.element(button('Done'))).colorScheme.onSurface;
    final seen = <String>{};
    await leave(tester, browser, FocusDirection.forward);
    for (var i = 0; i < labels.length; i++) {
      // The button's shape changes over a moment.
      await tester.pumpAndSettle();
      final focused = _focused();
      seen.add(focused);
      final ring = sideOf(focused);
      expect(ring.color, surface, reason: focused);
      expect(ring.width, greaterThanOrEqualTo(2), reason: focused);
      // Done is as light as its ring: a gap keeps the two apart.
      expect((ring.strokeOffset - ring.width) / 2, greaterThanOrEqualTo(2), reason: focused);
      for (final other in labels) {
        if (other != focused) expect(sideOf(other).style, BorderStyle.none, reason: '$other beside $focused');
      }
      await press(tester, LogicalKeyboardKey.tab);
    }
    expect(seen, labels.toSet());
  }, variant: desktop);

  testWidgets('without Done, a sign-in sheet offers only Close, and its redirect closes it', (tester) async {
    final redirected = Completer<void>();
    final result = await open(
      tester,
      await ChallengeBrowser.create(),
      cleared: redirected.future,
      strings: const ChallengeSheetStrings(
        note: 'Sign in to continue.',
        retry: 'Retry',
        fullScreen: 'Full screen',
        exitFullScreen: 'Exit full screen',
        close: 'Close',
        verified: 'Signed in',
      ),
    );
    expect(find.text('Done'), findsNothing);
    expect(find.text('Close'), findsOneWidget);
    redirected.complete();
    await tester.pumpAndSettle(const Duration(seconds: 2));
    expect(await result, ChallengeSheetResult.verified);
  });

  testWidgets('Full screen takes the whole window, and gives it back', (tester) async {
    final browser = await ChallengeBrowser.create();
    await open(tester, browser);
    await tester.tap(button('Full screen'));
    await tester.pumpAndSettle();
    expect(tester.getSize(_card), const Size(1280, 800));
    await tester.tap(find.text('Exit full screen'));
    await tester.pumpAndSettle();
    expect(tester.getSize(_card), const Size(480, 640));
  }, variant: desktop);

  testWidgets('the address shows the page\'s site, with a lock for https, and the load\'s progress', (tester) async {
    final browser = await ChallengeBrowser.create();
    await open(tester, browser);
    await host.emit(
      browser.id,
      PageEvent(kind: PageEventKind.pageStarted, url: 'https://example.com/cdn-cgi/challenge-platform'),
    );
    await tester.pump();
    expect(find.text('example.com'), findsOneWidget);
    expect(find.byIcon(Icons.lock_outline), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    await host.emit(browser.id, PageEvent(kind: PageEventKind.pageFinished, url: 'https://example.com/'));
    await tester.pump();
    expect(find.byType(LinearProgressIndicator), findsNothing);
  }, variant: desktop);

  // The sheet asks where the page is as it opens. An answer that never comes must leave the
  // address to the page's next event, not throw from the sheet.
  testWidgets('a page that never answers where it is still shows its check', (tester) async {
    host.evaluateHangs = true;
    final browser = await ChallengeBrowser.create();
    await open(tester, browser);
    await tester.pump(const Duration(seconds: 11));
    await host.emit(browser.id, PageEvent(kind: PageEventKind.pageFinished, url: 'https://example.com/'));
    await tester.pump();
    expect(find.text('example.com'), findsOneWidget);
  }, variant: desktop);

  testWidgets('a page whose answer about where it is can\'t be read still shows its check', (tester) async {
    host.evaluateReply = 'not json';
    final browser = await ChallengeBrowser.create();
    await open(tester, browser);
    await host.emit(browser.id, PageEvent(kind: PageEventKind.pageFinished, url: 'https://example.com/'));
    await tester.pump();
    expect(find.text('example.com'), findsOneWidget);
  }, variant: desktop);

  testWidgets('Retry reloads the page where it is', (tester) async {
    final browser = await ChallengeBrowser.create();
    await open(tester, browser);
    await tester.tap(button('Retry'));
    await tester.pumpAndSettle();
    expect(host.callsOf('evaluate').map((args) => args.last), contains('location.reload()'));
  }, variant: desktop);
}

/// The sheet's visible card.
final _card = find.descendant(of: find.byType(Dialog), matching: find.byType(Material)).first;

/// The focused control's label, or its tooltip: "page" for the page.
String _focused() {
  final node = FocusManager.instance.primaryFocus;
  final context = node?.context;
  if (node == null || context == null) return '-';
  if (context.findAncestorWidgetOfExactType<ChallengeBrowserView>() != null) return 'page';
  String? text;
  void visit(Element element) {
    if (text != null) return;
    final widget = element.widget;
    if (widget is Text) {
      text = widget.data;
      return;
    }
    element.visitChildren(visit);
  }

  (context as Element).visitChildren(visit);
  return text ?? context.findAncestorWidgetOfExactType<Tooltip>()?.message ?? node.debugLabel ?? '-';
}
