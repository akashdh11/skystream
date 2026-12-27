// Task 1G-10: the app's error panel, and the error widget that mounts it in
// place of Flutter's red screen (debug) and grey box (release).
//
// The panel is ported from v2's AppErrorView, whose six cases open this file
// (test/core/widgets/app_error_boundary_test.dart:144-254 at f5523ae0). It
// stands where the widget that threw stood, which may be a 20 dp row, an
// unbounded column or the whole window, and which may be above the theme, the
// localisations and even the MaterialApp, so it needs none of them. It must
// never throw itself: a second exception would build another panel. The cases
// after those are the panel's own: its colours, its two forms, an error that
// cannot print itself, the stack it shows in a debug build, Reduce Motion, the
// TV remote, screen readers, right to left, and the pictures. Right to left
// comes from the locale Arabic, never from a Directionality of a test's own (1E
// Ruling 30).
//
// The pictures skip off Linux (skipGoldens). The kit-goldens workflow draws
// their masters, and runs only the tests whose names begin `golden:`.
import 'dart:async' show unawaited;

import 'package:flutter/foundation.dart'
    show FlutterErrorDetails, SynchronousFuture, kReleaseMode;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart'
    show RenderProxyBox, RenderSliverToBoxAdapter;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show DeviceClass, InputModalityScope, NfColors, NfIcons, NfTheme;
import 'package:sky_core/sky_core.dart' show kRedactedPlaceholder;
import 'package:sky_test/sky_test.dart' show skipGoldens;
import 'package:skystream/app/bootstrap/app_error_panel.dart';
import 'package:skystream/common/l10n/app_localizations_delegates.dart';
import 'package:skystream/core/utils/app_utils.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../support/app_golden.dart' show loadAppTestFonts;

void main() {
  // The goldens draw Instrument Sans and the Material icons, which the root
  // package's tests do not load (1E Rulings 27 and 44).
  setUpAll(loadAppTestFonts);

  group('AppErrorPanel', () {
    testWidgets('renders with no Directionality, Theme or Localizations above '
        'it', (tester) async {
      // The worst case: the exception came from above MaterialApp, so none of
      // the inherited widgets a normal screen relies on exist.
      await tester.pumpWidget(
        AppErrorPanel(details: _details, showDiagnostics: false),
      );

      expect(tester.takeException(), isNull);
      expect(find.text(_kSomethingWentWrong), findsOneWidget);
      expect(find.widgetWithText(FilledButton, _kRestartApp), findsOneWidget);
    });

    testWidgets('with no theme above it the panel is dark, in Nightfall\'s '
        'colours', (tester) async {
      // Material's own fallback is light, with a purple button, in an app that
      // has no light (1G-10's review).
      await tester.pumpWidget(
        AppErrorPanel(details: _details, showDiagnostics: false),
      );

      final inside = tester.element(find.byType(FilledButton));
      expect(Theme.of(inside).extension<NfColors>(), isNotNull);
      expect(Theme.of(inside).colorScheme.primary, const NfColors().accent);
      expect(
        tester
            .widget<Material>(
              find
                  .descendant(
                    of: find.byType(AppErrorPanel),
                    matching: find.byType(Material),
                  )
                  .first,
            )
            .color,
        const NfColors().base,
      );
    });

    testWidgets('offers no way back when there is nothing to pop', (
      tester,
    ) async {
      // No navigator above it at all.
      await tester.pumpWidget(
        AppErrorPanel(details: _details, showDiagnostics: false),
      );
      expect(find.text(_kGoBack), findsNothing);

      // A navigator whose only route is the one that holds the panel.
      await tester.pumpWidget(
        MaterialApp(
          home: AppErrorPanel(details: _details, showDiagnostics: false),
        ),
      );
      expect(find.text(_kGoBack), findsNothing);
    });

    testWidgets('offers a way back out of a pushed route, and it works', (
      tester,
    ) async {
      final nav = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        _app(const Text('under the error'), navigatorKey: nav),
      );

      unawaited(
        nav.currentState!.push(
          MaterialPageRoute<void>(
            builder: (context) => Scaffold(
              body: AppErrorPanel(details: _details, showDiagnostics: false),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(_kGoBack), findsOneWidget);
      await tester.tap(find.text(_kGoBack));
      await tester.pumpAndSettle();

      expect(find.text('under the error'), findsOneWidget);
      expect(find.text(_kSomethingWentWrong), findsNothing);
    });

    testWidgets('the restart action tears the tree down and rebuilds it', (
      tester,
    ) async {
      var restarted = false;
      AppUtils.setRestartFunction(([_]) => restarted = true);
      // A process static: leave no test's closure behind.
      addTearDown(() => AppUtils.setRestartFunction(([_]) {}));

      await tester.pumpWidget(
        _app(AppErrorPanel(details: _details, showDiagnostics: false)),
      );

      await tester.tap(find.widgetWithText(FilledButton, _kRestartApp));
      await tester.pump();
      await tester.pump();

      expect(restarted, isTrue);
    });

    testWidgets('shrinks to fit a slot too small for the full layout', (
      tester,
    ) async {
      // A widget deep in a list can fail, and the replacement inherits its
      // slot - here a 200x24 row. The full layout does not fit in that, and a
      // second overflow painted on top of the first helps nobody.
      await tester.pumpWidget(
        _app(
          Center(
            child: SizedBox(
              width: 200,
              height: 24,
              child: AppErrorPanel(details: _details, showDiagnostics: false),
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(find.byType(FilledButton), findsNothing);
      expect(find.text(_kSomethingWentWrong), findsOneWidget);
    });

    testWidgets('keeps credentials out of the text it shows the user', (
      tester,
    ) async {
      final leaky = FlutterErrorDetails(
        exception: Exception(
          'GET https://api.themoviedb.org/3/movie/550?api_key=supersecret123 '
          'failed with 401',
        ),
        stack: StackTrace.current,
      );

      await tester.pumpWidget(
        _app(AppErrorPanel(details: leaky, showDiagnostics: false)),
      );

      expect(find.textContaining('supersecret123'), findsNothing);
      expect(find.textContaining(kRedactedPlaceholder), findsOneWidget);
    });

    testWidgets('takes its colours and its glyph from the theme', (
      tester,
    ) async {
      // A scheme no constant in the panel can match by chance.
      const scheme = ColorScheme.dark(
        surface: Color(0xFF102030),
        onSurface: Color(0xFFA1B2C3),
        onSurfaceVariant: Color(0xFF334455),
        error: Color(0xFFAA1122),
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(colorScheme: scheme),
          home: AppErrorPanel(details: _details, showDiagnostics: false),
        ),
      );

      final panel = find.byType(AppErrorPanel);
      Finder inPanel(Finder finder) =>
          find.descendant(of: panel, matching: finder);
      expect(
        tester.widget<Material>(inPanel(find.byType(Material)).first).color,
        scheme.surface,
      );
      expect(
        tester.widget<Icon>(inPanel(find.byIcon(NfIcons.alert))).color,
        scheme.error,
      );
      expect(
        tester
            .widget<Text>(inPanel(find.text(_kSomethingWentWrong)))
            .style
            ?.color,
        scheme.onSurface,
      );
      expect(
        tester
            .widget<Text>(inPanel(find.textContaining('boom-in-details')))
            .style
            ?.color,
        scheme.onSurfaceVariant,
      );
    });

    testWidgets('is the full form from 260 x 200 and the compact form below '
        'either', (tester) async {
      for (final (width, height, full) in [
        (260.0, 200.0, true),
        (259.0, 200.0, false),
        (260.0, 199.0, false),
        (200.0, 400.0, false),
        (800.0, 150.0, false),
      ]) {
        await tester.pumpWidget(
          _app(
            Center(
              child: SizedBox(
                width: width,
                height: height,
                child: AppErrorPanel(details: _details, showDiagnostics: false),
              ),
            ),
          ),
        );
        expect(tester.takeException(), isNull, reason: '$width x $height');
        expect(
          find.byType(FilledButton),
          full ? findsOneWidget : findsNothing,
          reason: '$width x $height',
        );
        expect(
          find.text(_kSomethingWentWrong),
          findsOneWidget,
          reason: '$width x $height',
        );
      }
    });

    testWidgets('an unbounded slot gets the full form without a scroll view', (
      tester,
    ) async {
      // A scroll view cannot sit in an unbounded height, and a panel dropped
      // into a list or a column must not throw a second error.
      await tester.pumpWidget(
        _app(
          SingleChildScrollView(
            child: AppErrorPanel(details: _details, showDiagnostics: false),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(find.widgetWithText(FilledButton, _kRestartApp), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(AppErrorPanel),
          matching: find.byType(SingleChildScrollView),
        ),
        findsNothing,
      );
    });

    testWidgets('an error that cannot print itself still gets the title and '
        'Restart', (tester) async {
      // The summary is made on its own: an error whose text throws must not
      // take the buttons with it, which on TV leaves no way out.
      await tester.pumpWidget(
        _app(
          AppErrorPanel(
            details: FlutterErrorDetails(exception: _Unprintable()),
            showDiagnostics: false,
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(find.text(_kSomethingWentWrong), findsOneWidget);
      expect(find.widgetWithText(FilledButton, _kRestartApp), findsOneWidget);
      expect(
        find.text('_Unprintable'),
        findsOneWidget,
        reason: 'its type stands in for its text',
      );
    });

    testWidgets('an error that cannot even name its type still gets the title '
        'and Restart', (tester) async {
      await tester.pumpWidget(
        _app(
          AppErrorPanel(
            details: FlutterErrorDetails(
              exception: _Unprintable(nameless: true),
            ),
            showDiagnostics: false,
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(find.text(_kSomethingWentWrong), findsOneWidget);
      expect(find.widgetWithText(FilledButton, _kRestartApp), findsOneWidget);
    });

    testWidgets('the compact form never throws in a slot unbounded on either '
        'axis', (tester) async {
      // A column or a row gives a child no limit on one axis, and a horizontal
      // list gives each item none along it. The form is one line, as high as
      // 40 dp and as wide as 320 dp where the slot says nothing.
      for (final (name, slot, size)
          in <(String, Widget Function(Widget), Size)>[
            (
              'narrow, unbounded in height',
              (panel) => SizedBox(width: 150, child: Column(children: [panel])),
              const Size(150, 40),
            ),
            (
              'short, unbounded in width',
              (panel) => SizedBox(height: 40, child: Row(children: [panel])),
              const Size(320, 40),
            ),
            (
              'an item of a horizontal list',
              (panel) => SizedBox(
                height: 100,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [panel],
                ),
              ),
              const Size(320, 100),
            ),
          ]) {
        await tester.pumpWidget(_app(slot(AppErrorPanel(details: _details))));

        expect(tester.takeException(), isNull, reason: name);
        expect(find.text(_kSomethingWentWrong), findsOneWidget, reason: name);
        expect(find.byType(FilledButton), findsNothing, reason: name);
        expect(tester.getSize(find.byType(AppErrorPanel)), size, reason: name);
      }
    });

    // Backlog g29.
    testWidgets('the full form in a slot unbounded in width, and high enough '
        'for it, is no wider than 480 dp, and overflows nothing', (
      tester,
    ) async {
      // A tall item of a rail: a Row gives its child no limit along it.
      final details = FlutterErrorDetails(
        exception: StateError('a long message ' * 40),
        stack: StackTrace.current,
      );
      await tester.pumpWidget(
        _app(
          SizedBox(
            height: 400,
            child: Row(
              children: [
                AppErrorPanel(details: details, showDiagnostics: true),
              ],
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(find.widgetWithText(FilledButton, _kRestartApp), findsOneWidget);
      expect(
        tester.getSize(find.byType(AppErrorPanel)).width,
        lessThanOrEqualTo(480),
      );
    });

    // Backlog g30(b).
    testWidgets('the stack is cut without splitting a surrogate pair, and a '
        'lone half in it shows as U+FFFD', (tester) async {
      // The cut is at 2,000 units: the high half of the clapperboard is the
      // last unit before it.
      final details = FlutterErrorDetails(
        exception: StateError('boom'),
        stack: StackTrace.fromString('${'#' * 1999}🎬 and \uDC00 after'),
      );
      await tester.pumpWidget(
        _app(AppErrorPanel(details: details, showDiagnostics: true)),
      );

      final stack = tester
          .widgetList<Text>(find.byType(Text))
          .map((text) => text.data ?? '')
          .firstWhere((data) => data.startsWith('###'));
      expect(stack, '#' * 1999);
      expect(
        stack.runes.every((rune) => rune < 0xD800 || rune > 0xDFFF),
        isTrue,
      );
      final lone = FlutterErrorDetails(
        exception: StateError('boom'),
        stack: StackTrace.fromString('#0 \uDC00 there'),
      );
      await tester.pumpWidget(
        _app(AppErrorPanel(details: lone, showDiagnostics: true)),
      );
      expect(find.text('#0 \uFFFD there'), findsOneWidget);
    });

    testWidgets('shows the stack, redacted, only when diagnostics are on', (
      tester,
    ) async {
      final details = FlutterErrorDetails(
        exception: StateError('boom-in-details'),
        stack: StackTrace.fromString(
          '#0      fetch (https://example.test/a?api_key=supersecret123)\n'
          '#1      main (package:app/main.dart:1:1)\n',
        ),
      );

      await tester.pumpWidget(
        _app(AppErrorPanel(details: details, showDiagnostics: true)),
      );
      expect(find.textContaining('#1      main'), findsOneWidget);
      expect(find.textContaining('supersecret123'), findsNothing);

      await tester.pumpWidget(
        _app(AppErrorPanel(details: details, showDiagnostics: false)),
      );
      expect(find.textContaining('#1      main'), findsNothing);
      expect(
        AppErrorPanel(details: details).showDiagnostics,
        !kReleaseMode,
        reason: 'on in debug and profile builds, off in release',
      );
    });

    for (final (name, locale) in _directions) {
      testWidgets('$name: Go back and Restart sit in reading order', (
        tester,
      ) async {
        final nav = GlobalKey<NavigatorState>();
        await tester.pumpWidget(
          _app(const SizedBox(), navigatorKey: nav, locale: locale),
        );
        unawaited(
          nav.currentState!.push(
            MaterialPageRoute<void>(
              builder: (context) => Scaffold(
                body: AppErrorPanel(details: _details, showDiagnostics: false),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // By type: in Arabic the labels are Arabic.
        final goBack = tester.getCenter(find.byType(TextButton)).dx;
        final restart = tester.getCenter(find.byType(FilledButton)).dx;
        expect(
          name == 'ltr' ? goBack < restart : goBack > restart,
          isTrue,
          reason:
              'Go back first, then Restart; Go back at $goBack, Restart at '
              '$restart',
        );
        expect(tester.takeException(), isNull);
      });
    }

    // At rest only: after the first D-pad key Material draws its focus highlight
    // with a short fade, whatever Reduce Motion says (1G-10's review).
    testWidgets('nothing animates at rest, so Reduce Motion has nothing to '
        'stop', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: AppErrorPanel(details: _details),
          ),
        ),
      );
      // The first frame ends with the autofocus. The button rebuilds for it
      // inside the LayoutBuilder, which asks for one more frame, and that
      // frame callback counts as running until it has run. It is no animation.
      await tester.pump();

      expect(tester.hasRunningAnimations, isFalse);
      expect(
        MediaQuery.disableAnimationsOf(
          tester.element(find.byType(FilledButton)),
        ),
        isTrue,
        reason: 'the panel keeps the media query of the app above it',
      );
    });

    testWidgets('on TV the remote starts on Restart and OK restarts', (
      tester,
    ) async {
      var restarted = false;
      AppUtils.setRestartFunction(([_]) => restarted = true);
      // A process static: leave no test's closure behind.
      addTearDown(() => AppUtils.setRestartFunction(([_]) {}));

      await tester.pumpWidget(
        MaterialApp(
          home: InputModalityScope(
            television: true,
            child: AppErrorPanel(details: _details),
          ),
        ),
      );
      final restart = find.widgetWithText(FilledButton, _kRestartApp);
      expect(
        _focusIsIn(restart),
        isTrue,
        reason: 'the remote has nothing to move before OK',
      );

      // OK reaches onPressed as Flutter's ActivateIntent. It is called here
      // and not sent as a key: flutter_test's runApp replaces the tree inside
      // the press, so the 100 ms timer that InkResponse arms after onPressed
      // returns would run on a button that is gone, and fail the test. The
      // app's runApp replaces the tree a frame later, and disposing the button
      // cancels the timer. The key path is tested on Go back, below.
      tester.widget<FilledButton>(restart).onPressed!();
      await tester.pump();
      await tester.pump();

      expect(restarted, isTrue);
    });

    testWidgets('on TV the D-pad moves between Go back and Restart, and OK '
        'presses the one it is on', (tester) async {
      final nav = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: nav,
          builder: (context, child) =>
              InputModalityScope(television: true, child: child!),
          home: const Text('under the error'),
        ),
      );
      unawaited(
        nav.currentState!.push(
          MaterialPageRoute<void>(
            builder: (context) =>
                AppErrorPanel(details: _details, showDiagnostics: false),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final restart = find.widgetWithText(FilledButton, _kRestartApp);
      final goBack = find.widgetWithText(TextButton, _kGoBack);

      expect(_focusIsIn(restart), isTrue, reason: 'it starts on Restart');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump();
      expect(_focusIsIn(goBack), isTrue, reason: 'left is Go back');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(_focusIsIn(restart), isTrue, reason: 'right is Restart again');

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pumpAndSettle();

      expect(find.text('under the error'), findsOneWidget);
      expect(find.byType(AppErrorPanel), findsNothing);
    });

    testWidgets('every button has a label for screen readers', (tester) async {
      final handle = tester.ensureSemantics();
      try {
        final nav = GlobalKey<NavigatorState>();
        await tester.pumpWidget(_app(const SizedBox(), navigatorKey: nav));
        unawaited(
          nav.currentState!.push(
            MaterialPageRoute<void>(
              builder: (context) => AppErrorPanel(details: _details),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.bySemanticsLabel(_kRestartApp), findsOneWidget);
        expect(find.bySemanticsLabel(_kGoBack), findsOneWidget);
      } finally {
        handle.dispose();
      }
    });

    testWidgets('at 200 % text on a phone held sideways it scrolls instead of '
        'overflowing', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      tester.view
        ..physicalSize = const Size(2532, 1170)
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);

      // With the stack on, the tallest form there is.
      await tester.pumpWidget(_app(AppErrorPanel(details: _details)));

      expect(tester.takeException(), isNull);
      expect(find.widgetWithText(FilledButton, _kRestartApp), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(AppErrorPanel),
          matching: find.byType(SingleChildScrollView),
        ),
        findsOneWidget,
      );
    });

    // The pictures. A golden captures after a settle (1C Ruling 56), and right
    // to left is the locale Arabic (1E Ruling 30), so its words are Arabic and
    // draw as squares: the master checks the mirroring, not the glyphs (1E
    // Ruling 44).
    for (final (name, locale) in _directions) {
      testWidgets('golden: phone, $name', (tester) async {
        tester.view
          ..physicalSize = const Size(1170, 2532)
          ..devicePixelRatio = 3;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          MaterialApp(
            theme: NfTheme.build(device: DeviceClass.phone),
            locale: locale,
            localizationsDelegates: appLocalizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: AppErrorPanel(details: _details, showDiagnostics: false),
          ),
        );
        await tester.pumpAndSettle();

        await expectLater(
          find.byType(AppErrorPanel),
          matchesGoldenFile('goldens/app_error_panel_$name.png'),
        );
      }, skip: skipGoldens);
    }
  });

  group('installAppErrorWidget', () {
    test('hands build errors to the panel', () {
      final saved = ErrorWidget.builder;
      try {
        installAppErrorWidget();
        final built = ErrorWidget.builder(_details);
        expect(built, isA<AppErrorPanel>());
        expect((built as AppErrorPanel).details, same(_details));
      } finally {
        ErrorWidget.builder = saved;
      }
    });

    testWidgets('a widget that throws on build is replaced by the panel, '
        'in its place', (tester) async {
      // flutter_test checks ErrorWidget.builder after the body and before the
      // tear-downs, so the body restores it itself, and does so whatever the
      // expectations say.
      final saved = ErrorWidget.builder;
      try {
        installAppErrorWidget();

        await tester.pumpWidget(_app(const _ThrowsOnBuild()));

        expect(tester.takeException(), isA<StateError>());
        expect(find.byType(_ThrowsOnBuild), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(_ThrowsOnBuild),
            matching: find.byType(AppErrorPanel),
          ),
          findsOneWidget,
          reason: 'the panel stands where the widget that threw stood',
        );
        expect(find.text(_kSomethingWentWrong), findsOneWidget);
        expect(
          find.widgetWithText(FilledButton, _kRestartApp),
          findsOneWidget,
          reason: 'the person needs a way out of it',
        );
        expect(
          find.textContaining('boom-in-build'),
          findsOneWidget,
          reason: 'and something to quote in a bug report',
        );
      } finally {
        ErrorWidget.builder = saved;
      }
    });

    testWidgets('a failure the panel cannot guard is reported once, and what '
        'replaces it has Restart', (tester) async {
      // The stack is read in layout, inside the LayoutBuilder, where the
      // panel's catch round its build does not reach. It is reported, and the
      // panel stands without the stack: a dark box with no control would be a
      // dead end (1G-10's review).
      final saved = ErrorWidget.builder;
      try {
        installAppErrorWidget();

        await tester.pumpWidget(
          _app(
            AppErrorPanel(
              details: FlutterErrorDetails(
                exception: StateError('first'),
                stack: _UnprintableStack(),
              ),
            ),
          ),
        );

        expect(
          tester.takeException(),
          isA<StateError>().having(
            (error) => error.message,
            'message',
            'stack toString threw',
          ),
        );
        expect(
          find.widgetWithText(FilledButton, _kRestartApp),
          findsOneWidget,
          reason: 'the panel without the stack',
        );
        expect(find.byType(AppErrorPanel), findsOneWidget);
        expect(find.textContaining('first'), findsOneWidget);
      } finally {
        ErrorWidget.builder = saved;
      }
    });

    group('one panel, and the rest of the page stands:', () {
      for (final (place, page) in _pagesRound(const _ThrowsOnBuild())) {
        testWidgets(place, (tester) async {
          await _withPanel(() async {
            await tester.pumpWidget(page);
            await tester.pumpAndSettle();

            expect(tester.takeException(), isA<StateError>());
            expect(
              find.byType(AppErrorPanel, skipOffstage: false),
              findsOneWidget,
            );
            expect(
              find.text(_kSomethingWentWrong, skipOffstage: false),
              findsOneWidget,
            );
            for (final word in ['above', 'below']) {
              expect(
                find.text(word, skipOffstage: false),
                findsOneWidget,
                reason: word,
              );
            }
          });
        });
      }

      testWidgets('at the root, with nothing above it', (tester) async {
        await _withPanel(() async {
          await tester.pumpWidget(const _ThrowsOnBuild());

          expect(tester.takeException(), isA<StateError>());
          expect(find.byType(AppErrorPanel), findsOneWidget);
          expect(
            find.widgetWithText(FilledButton, _kRestartApp),
            findsOneWidget,
          );
        });
      });

      testWidgets('a place that takes neither a box nor a sliver gives the '
          'error to what is round it', (tester) async {
        await _withPanel(() async {
          await tester.pumpWidget(
            _app(
              Column(
                children: [
                  const Text('above'),
                  Builder(
                    builder: (_) =>
                        const _TakesNothing(child: _ThrowsOnBuild()),
                  ),
                  const Text('below'),
                ],
              ),
            ),
          );

          expect(tester.takeException(), isNotNull);
          expect(find.byType(AppErrorPanel), findsOneWidget);
          expect(find.byType(_TakesNothing), findsNothing);
          expect(find.text('above'), findsOneWidget);
          expect(find.text('below'), findsOneWidget);
        });
      });
    });

    testWidgets('as a sliver it is as high as it needs, and the page stays '
        'where it is scrolled to', (tester) async {
      await _withPanel(() async {
        for (final offset in [100.0, 300.0, 2000.0]) {
          final scroll = ScrollController(initialScrollOffset: offset);
          addTearDown(scroll.dispose);
          Widget page({required bool throws}) => _app(
            CustomScrollView(
              key: ValueKey(offset),
              controller: scroll,
              slivers: [
                const SliverToBoxAdapter(child: SizedBox(height: 400)),
                SliverPadding(
                  padding: const EdgeInsets.all(8),
                  sliver: _Maybe(throws: throws),
                ),
                const SliverToBoxAdapter(
                  child: SizedBox(height: 4000, child: Text('below')),
                ),
              ],
            ),
          );
          await tester.pumpWidget(page(throws: false));
          expect(scroll.offset, offset);
          await tester.pumpWidget(page(throws: true));
          await tester.pumpAndSettle();

          expect(tester.takeException(), isA<StateError>());
          expect(scroll.offset, offset);
          final panel = find.byType(AppErrorPanel, skipOffstage: false);
          final sliver = tester.renderObject<RenderSliverToBoxAdapter>(panel);
          final height = tester
              .getSize(
                find
                    .descendant(
                      of: panel,
                      matching: find.byType(Material, skipOffstage: false),
                    )
                    .first,
              )
              .height;
          expect(sliver.geometry!.scrollExtent, height);
          expect(height, inInclusiveRange(150, 400));
        }
      });
    });

    group('what goes wrong in the panel itself:', () {
      testWidgets('a button of it. The rest of the panel stands', (
        tester,
      ) async {
        await _withPanel(() async {
          await tester.pumpWidget(
            _app(
              FilledButtonTheme(
                data: FilledButtonThemeData(
                  style: ButtonStyle(
                    padding: WidgetStateProperty.resolveWith(
                      (_) => throw StateError('in the button'),
                    ),
                  ),
                ),
                child: const _ThrowsOnBuild(),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNotNull);
          expect(find.text(_kSomethingWentWrong), findsOneWidget);
          expect(find.text(_kRestartApp), findsNothing);
        });
      });

      testWidgets('all of it. A plain box is left, and no panel in it', (
        tester,
      ) async {
        await _withPanel(() async {
          await tester.pumpWidget(
            _app(
              Builder(
                builder: (context) => Localizations.override(
                  context: context,
                  delegates: const [_WordlessDelegate()],
                  child: const _ThrowsOnBuild(),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNotNull);
          expect(find.byType(Text), findsNothing);
          expect(
            tester.widgetList(find.byType(ColoredBox)).last,
            isA<ColoredBox>().having(
              (box) => box.color,
              'color',
              const Color(0xFF000000),
            ),
          );
        });
      });
    });

    testWidgets('a hundred of them in one frame read nothing of their errors, '
        'where they have no room to say it', (tester) async {
      final stack = _CountedStack();
      final error = _Counted();
      await tester.pumpWidget(
        _app(
          SingleChildScrollView(
            child: Column(
              children: [
                for (var i = 0; i < 100; i++)
                  SizedBox(
                    height: 40,
                    child: AppErrorPanel(
                      details: FlutterErrorDetails(
                        exception: error,
                        stack: stack,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(
        find.text(_kSomethingWentWrong, skipOffstage: false),
        findsNWidgets(100),
      );
      expect((error.read, stack.read), (0, 0));
    });

    testWidgets('an item of a horizontal rail that throws is replaced by the '
        'panel, and only its own error is reported', (tester) async {
      final saved = ErrorWidget.builder;
      try {
        installAppErrorWidget();

        await tester.pumpWidget(
          _app(
            SizedBox(
              height: 100,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: const [_ThrowsOnBuild()],
              ),
            ),
          ),
        );

        // One error, the item's own. A second, from the panel that replaces
        // it, would make this the text "Multiple exceptions (n) were
        // detected".
        expect(tester.takeException(), isA<StateError>());
        expect(find.byType(AppErrorPanel), findsOneWidget);
        expect(find.text(_kSomethingWentWrong), findsOneWidget);
      } finally {
        ErrorWidget.builder = saved;
      }
    });
  });
}

/// Runs [body] with the app's panel in the place of Flutter's error widget.
/// flutter_test looks at [ErrorWidget.builder] before the tear-downs, so it is
/// put back here, whatever the expectations say.
Future<void> _withPanel(Future<void> Function() body) async {
  final saved = ErrorWidget.builder;
  try {
    installAppErrorWidget();
    await body();
  } finally {
    ErrorWidget.builder = saved;
  }
}

/// A page round [throws] for every kind of place it can be in, with the words
/// "above" and "below" before and after it.
List<(String, Widget)> _pagesRound(Widget throws) {
  const above = Text('above'), below = Text('below');
  Widget scrolled(Widget sliver) => _app(
    CustomScrollView(
      slivers: [
        const SliverToBoxAdapter(child: above),
        sliver,
        const SliverToBoxAdapter(child: below),
      ],
    ),
  );
  return [
    ('a sliver of a scroll view', scrolled(throws)),
    (
      'a sliver with room round it',
      scrolled(SliverPadding(padding: const EdgeInsets.all(8), sliver: throws)),
    ),
    ('a group of slivers', scrolled(SliverMainAxisGroup(slivers: [throws]))),
    (
      'slivers side by side',
      scrolled(
        SliverCrossAxisGroup(
          slivers: [
            throws,
            const SliverToBoxAdapter(child: SizedBox()),
          ],
        ),
      ),
    ),
    ('an item of a list', scrolled(SliverList.list(children: [throws]))),
    (
      'a cell of a grid',
      scrolled(SliverGrid.count(crossAxisCount: 2, children: [throws])),
    ),
    ('a pinned header', scrolled(PinnedHeaderSliver(child: throws))),
    (
      'a pinned header of a fixed height',
      scrolled(SliverPersistentHeader(pinned: true, delegate: _Header(throws))),
    ),
    (
      'a box of a fixed size',
      _app(
        Column(
          children: [
            above,
            SizedBox(width: 300, height: 300, child: throws),
            below,
          ],
        ),
      ),
    ),
    ('a row, with no width set', _app(Row(children: [above, throws, below]))),
    (
      'a column, with no height set',
      _app(Column(children: [above, throws, below])),
    ),
  ];
}

/// A header 60 dp high.
class _Header extends SliverPersistentHeaderDelegate {
  const _Header(this.child);

  final Widget child;

  @override
  double get minExtent => 60;

  @override
  double get maxExtent => 60;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlaps) =>
      SizedBox.expand(child: child);

  @override
  bool shouldRebuild(_Header oldDelegate) => oldDelegate.child != child;
}

/// A sliver that throws as it is built, when it [throws].
class _Maybe extends StatelessWidget {
  const _Maybe({required this.throws});

  final bool throws;

  @override
  Widget build(BuildContext context) => throws
      ? throw StateError('boom-in-build')
      : const SliverToBoxAdapter(child: SizedBox(height: 300));
}

/// The app's words, of which none can be read.
class _Wordless extends AppLocalizationsEn {
  @override
  String get generalError => throw StateError('no words');
}

class _WordlessDelegate extends LocalizationsDelegate<AppLocalizations> {
  const _WordlessDelegate();

  @override
  bool isSupported(Locale locale) => true;

  @override
  Future<AppLocalizations> load(Locale locale) =>
      SynchronousFuture(_Wordless());

  @override
  bool shouldReload(_WordlessDelegate old) => false;
}

/// An error and a stack that count how often they are read.
class _Counted implements Exception {
  int read = 0;

  @override
  String toString() {
    read++;
    return 'counted';
  }
}

class _CountedStack implements StackTrace {
  int read = 0;

  @override
  String toString() {
    read++;
    return 'counted';
  }
}

/// A widget whose render object takes no child that a widget makes.
class _TakesNothing extends SingleChildRenderObjectWidget {
  const _TakesNothing({super.child});

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderTakesNothing();
}

class _RenderTakesNothing extends RenderProxyBox {
  @override
  bool debugValidateChild(RenderObject child) =>
      throw FlutterError('it takes nothing');
}

/// English, because the panel falls back to it when [Localizations] is missing
/// and these are the strings a person actually sees.
const String _kSomethingWentWrong = 'Something went wrong. Please try again.';
const String _kRestartApp = 'Restart app';
const String _kGoBack = 'Go back';

final FlutterErrorDetails _details = FlutterErrorDetails(
  exception: StateError('boom-in-details'),
  stack: StackTrace.current,
);

/// The two directions, each by the locale that gives it: right to left is
/// Arabic, as an Arabic user sees it (1E Ruling 30).
const _directions = [('ltr', Locale('en')), ('rtl', Locale('ar'))];

Widget _app(
  Widget child, {
  GlobalKey<NavigatorState>? navigatorKey,
  Locale? locale,
}) => MaterialApp(
  navigatorKey: navigatorKey,
  locale: locale,
  theme: NfTheme.build(device: DeviceClass.phone),
  localizationsDelegates: appLocalizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(body: child),
);

/// Whether the primary focus is inside the widget [finder] finds, which is one.
bool _focusIsIn(Finder finder) {
  final context = FocusManager.instance.primaryFocus?.context;
  if (context == null) return false;
  final target = finder.evaluate().single;
  var inside = false;
  context.visitAncestorElements((element) {
    inside = identical(element, target);
    return !inside;
  });
  return inside;
}

class _ThrowsOnBuild extends StatelessWidget {
  const _ThrowsOnBuild();

  @override
  Widget build(BuildContext context) => throw StateError('boom-in-build');
}

/// A stack that cannot say what it holds.
class _UnprintableStack implements StackTrace {
  @override
  String toString() => throw StateError('stack toString threw');
}

/// An error that cannot say what it is, and, when [nameless], cannot say what
/// type it is either.
class _Unprintable implements Exception {
  _Unprintable({this.nameless = false});

  final bool nameless;

  @override
  Type get runtimeType =>
      nameless ? throw StateError('runtimeType threw') : super.runtimeType;

  @override
  String toString() => throw StateError('toString threw');
}
