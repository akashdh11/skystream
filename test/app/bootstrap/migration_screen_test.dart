// Task 1G-12: the start-up screens, MigrationScreen and StartupFailureView.
//
// They stand above the router's navigator, where nothing of the shell is up:
// no Scaffold (a Scaffold in the tree means the shell is), no Material, and
// MaterialApp gives text there its yellow-underline error style. So the first
// tests are about what they show and when, and the later ones about what they
// leave out and where they put what they show. Right to left is the locale
// Arabic, never a direction of a test's own (1E Ruling 30).
//
// The pictures skip off Linux (skipGoldens). The kit-goldens workflow draws
// their masters, and runs only the tests whose names begin `golden:`.
import 'dart:io' show File;
import 'dart:typed_data' show ByteData;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart' show FontLoader, LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        FocusGroup,
        FocusGroupKind,
        InputModalityScope,
        NfButton,
        NfButtonStyle,
        NfColors,
        NfFonts,
        NfSpinner,
        NfTheme;
import 'package:sky_core/sky_core.dart' show kRedactedPlaceholder;
import 'package:sky_data/sky_data.dart' show ImportProgress, ImportStep;
import 'package:sky_test/sky_test.dart'
    show
        FormFactorPreset,
        expectFocus,
        focusedStopId,
        press,
        pumpNf,
        skipGoldens;
import 'package:skystream/app/bootstrap/migration_screen.dart';
import 'package:skystream/app/storage/reset_note.dart' show ResetUnfinished;
import 'package:skystream/common/diagnostics/error_display.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../support/app_golden.dart' show loadAppTestFonts;

final _l10n = AppLocalizationsEn();

/// Where the import is: the third of its steps, with 3 of its 10 rows done. The
/// screen counts steps, and never rows (decision 56).
final _step3 = ImportProgress(
  step: ImportStep.history,
  stepIndex: 2,
  stepCount: ImportStep.values.length,
  done: 3,
  total: 10,
);

const _title = 'Updating your library';
const _body =
    'This happens once after an update. Your history, bookmarks, downloads '
    'and settings come with you.';
const _failed = "Couldn't bring over your watch history.";
const _partHint = 'Try again, or skip this part. It stays on this device.';
const _stalledTitle = "Updating your library didn't finish the last two times.";
const _stoppedAgain = 'Try again, or skip the rest. It stays on this device.';
const _noRoom = "There's no room left on this device.";
const _noRoomHint =
    'Free some space, then try again. Or open SkyStream now: it tries again '
    'the next time it starts.';
const _notRead = "Updating your library didn't finish.";
const _notReadHint =
    'Try again. Or open SkyStream now: it tries again the next time it starts.';
const _newerTitle = 'This library is from a newer version of SkyStream';
const _newerBody =
    'Install the latest SkyStream to open it. Nothing on this device has been '
    'changed.';

/// Pumps [screen] as the home of an app laid out like a phone held upright, like
/// a TV when [tv] is set, or like [preset] when that is given. The home has no
/// `Material` and no `Scaffold`, as the place where the app puts the start-up
/// screens has none.
///
/// Right to left is the locale Arabic, as the app has it (1E Ruling 30); the
/// direction the harness sets is what that locale gives. Left to right is
/// English, or [language] when that is given. The preset is given
/// whole, and not left to the test view's 800 x 600 dp, which is a tablet's:
/// the screens read their device class from the theme.
Future<void> host(
  WidgetTester tester,
  Widget screen, {
  bool tv = false,
  FormFactorPreset? preset,
  TextDirection dir = TextDirection.ltr,
  String language = 'en',
  bool reduceMotion = false,
}) {
  final laidOut =
      preset ?? (tv ? FormFactorPreset.tv : FormFactorPreset.phonePortrait);
  return pumpNf(
    tester,
    screen,
    preset: laidOut,
    textDirection: dir,
    reduceMotion: reduceMotion,
    theme: NfTheme.build(device: laidOut.device),
    locale: Locale(dir == TextDirection.rtl ? 'ar' : language),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
  );
}

/// Pumps through the reveal, the fade and the focus a TV gives its first
/// button, so that the screen is at rest. The spinner turns for ever, so
/// `pumpAndSettle` would never return.
Future<void> atRest(WidgetTester tester) async {
  await tester.pump(MigrationScreen.revealDelay);
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// The button of the stop [id].
Finder button(String id) => find.byWidgetPredicate(
  (widget) => widget is NfButton && widget.stopId == id,
);

/// The fade that the content of the migration screen is under.
FadeTransition contentFade(WidgetTester tester) => tester.widget(
  find.descendant(
    of: find.byType(MigrationScreen),
    matching: find.byType(FadeTransition),
  ),
);

/// `screen` hosted under a media query with the given insets, as a window with
/// a notch would give it.
Widget withInsets(
  Widget screen, {
  EdgeInsets padding = EdgeInsets.zero,
  EdgeInsets viewPadding = EdgeInsets.zero,
}) => Builder(
  builder: (context) => MediaQuery(
    data: MediaQueryData.fromView(View.of(context))
        .copyWith(padding: padding, viewPadding: viewPadding),
    child: screen,
  ),
);

/// A case of plan 7A's table (Task 2): what the screen is given, and what it
/// says and offers. Each button is named by its stop.
typedef _Row = ({
  String name,
  MigrationScreen Function(List<String> calls) screen,
  String title,
  String line,
  List<(String stop, String label)> buttons,
});

const _tryAgain = ('migration-retry', 'Try again');
const _skipPart = ('migration-skip', 'Skip this part');
const _skipRest = ('migration-skip', 'Skip the rest');
const _notNow = ('migration-later', 'Not now');

/// A font of this machine that has the letters of both Hindi and Kannada. The
/// family that a style falls back on is one, and holds one font of a weight, so
/// a font for each of the two would hide one of them.
final File _indicFont = File(
  '/System/Library/Fonts/Supplemental/Arial Unicode.ttf',
);

final List<_Row> _rows = [
  (
    name: 'a step failed',
    screen: (calls) => MigrationScreen(
      error: StateError('x'),
      step: ImportStep.history,
      onRetry: () => calls.add('migration-retry'),
      onSkip: () => calls.add('migration-skip'),
    ),
    title: _failed,
    line: _partHint,
    buttons: [_tryAgain, _skipPart],
  ),
  (
    name: 'two launches ended',
    screen: (calls) => MigrationScreen(
      stalled: true,
      step: ImportStep.extensionData,
      onRetry: () => calls.add('migration-retry'),
      onSkip: () => calls.add('migration-skip'),
    ),
    title: _stalledTitle,
    line: 'It stopped at what your extensions had saved. $_partHint',
    buttons: [_tryAgain, _skipPart],
  ),
  (
    name: 'two more after a skip',
    screen: (calls) => MigrationScreen(
      stalled: true,
      step: ImportStep.history,
      again: true,
      onRetry: () => calls.add('migration-retry'),
      onSkip: () => calls.add('migration-skip'),
    ),
    title: _stalledTitle,
    line: _stoppedAgain,
    buttons: [_tryAgain, _skipRest],
  ),
  (
    name: 'no room',
    screen: (calls) => MigrationScreen(
      error: StateError('x'),
      step: ImportStep.history,
      noRoom: true,
      onRetry: () => calls.add('migration-retry'),
      onLater: () => calls.add('migration-later'),
    ),
    title: _noRoom,
    line: _noRoomHint,
    buttons: [_tryAgain, _notNow],
  ),
  (
    name: 'no room for the database',
    screen: (calls) => MigrationScreen(
      error: StateError('x'),
      noRoom: true,
      onRetry: () => calls.add('migration-retry'),
    ),
    title: _noRoom,
    line: 'Free some space, then try again.',
    buttons: [_tryAgain],
  ),
  (
    name: 'outside a step',
    screen: (calls) => MigrationScreen(
      error: StateError('x'),
      onRetry: () => calls.add('migration-retry'),
      onLater: () => calls.add('migration-later'),
    ),
    title: _notRead,
    line: _notReadHint,
    buttons: [_tryAgain, _notNow],
  ),
];

/// The paragraphs of the migration screen, from the top and the start.
Iterable<RenderParagraph> _paragraphs(WidgetTester tester) =>
    tester.renderObjectList<RenderParagraph>(
      find.descendant(
        of: find.byType(MigrationScreen),
        matching: find.byType(RichText),
      ),
    );

List<String> _textsOf(WidgetTester tester) => [
  for (final text in _paragraphs(tester)) text.text.toPlainText(),
];

/// The texts that lost their end for want of room.
List<String> _cut(WidgetTester tester) => [
  for (final text in _paragraphs(tester))
    if (text.didExceedMaxLines) text.text.toPlainText(),
];

/// Shows one screen after the other in the same place, as the gate does.
class _Turns extends StatefulWidget {
  const _Turns();

  @override
  State<_Turns> createState() => _TurnsState();
}

class _TurnsState extends State<_Turns> {
  Widget _screen = const MigrationScreen();

  void show(MigrationScreen screen) => setState(() => _screen = screen);

  @override
  Widget build(BuildContext context) => _screen;
}

void main() {
  // The goldens draw Instrument Sans and the Material icons, which the root
  // package's tests do not load (1E Rulings 27 and 44).
  setUpAll(loadAppTestFonts);

  group('MigrationScreen', () {
    testWidgets('nothing shows for 300 ms, then the title and progress', (
      tester,
    ) async {
      await host(tester, MigrationScreen(progress: _step3));
      await tester.pump(const Duration(milliseconds: 299));
      expect(find.text('Updating your library'), findsNothing);
      await tester.pump(const Duration(milliseconds: 151));
      expect(find.text('Updating your library'), findsOneWidget);
      expect(
        find.text('Step 3 of ${ImportStep.values.length}'),
        findsOneWidget,
      );
    });

    testWidgets(
      'a failure offers Try again and Skip this part, and each calls back',
      (tester) async {
        final calls = <String>[];
        await host(
          tester,
          MigrationScreen(
            error: StateError('x'),
            step: ImportStep.history,
            onRetry: () => calls.add('retry'),
            onSkip: () => calls.add('skip'),
          ),
        );
        await tester.pump(const Duration(milliseconds: 500));
        await tester.tap(find.widgetWithText(NfButton, 'Try again'));
        await tester.tap(find.widgetWithText(NfButton, 'Skip this part'));
        expect(calls, ['retry', 'skip']);
      },
    );

    testWidgets(
      'a stalled import offers Try again and Skip this part before running, with no spinner',
      (tester) async {
        final calls = <String>[];
        await host(
          tester,
          MigrationScreen(
            stalled: true,
            onRetry: () => calls.add('retry'),
            onSkip: () => calls.add('skip'),
          ),
        );
        await tester.pump(const Duration(milliseconds: 500));
        expect(
          find.text("Updating your library didn't finish the last two times."),
          findsOneWidget,
        );
        expect(find.byType(NfSpinner), findsNothing);
        await tester.tap(find.widgetWithText(NfButton, 'Skip this part'));
        expect(calls, ['skip']);
      },
    );

    for (final dir in TextDirection.values) {
      testWidgets(
        'on TV the remote starts on Try again and moves to Skip this part (${dir.name})',
        (tester) async {
          var skipped = false;
          await host(
            tester,
            MigrationScreen(
              error: StateError('x'),
              step: ImportStep.history,
              onRetry: () {},
              onSkip: () => skipped = true,
            ),
            tv: true,
            dir: dir,
          );
          await tester.pump(const Duration(milliseconds: 500));
          await tester.sendKeyEvent(
            dir == TextDirection.ltr
                ? LogicalKeyboardKey.arrowRight
                : LogicalKeyboardKey.arrowLeft,
          );
          await tester.sendKeyEvent(LogicalKeyboardKey.select);
          await tester.pumpAndSettle();
          expect(skipped, isTrue);
        },
      );
    }

    testWidgets('Reduce Motion shows the content without a fade', (
      tester,
    ) async {
      await host(tester, const MigrationScreen(), reduceMotion: true);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      expect(
        find.text('Updating your library'),
        findsOneWidget,
      ); // without it, an empty list of fades would pass
      final fades = tester.widgetList<FadeTransition>(
        find.ancestor(
          of: find.text('Updating your library'),
          matching: find.byType(FadeTransition),
        ),
      );
      expect(
        fades.every((f) => f.opacity.value == 1.0),
        isTrue,
      ); // fully shown in the first frame after the delay
    });

    testWidgets(
      'screen readers hear the title, and the progress is a live region',
      (tester) async {
        // The handle goes in the body: flutter_test checks for one before the
        // tear-downs run.
        final handle = tester.ensureSemantics();
        try {
          await host(tester, MigrationScreen(progress: _step3));
          await tester.pump(const Duration(milliseconds: 500));
          expect(
            tester.getSemantics(
              find.text('Step 3 of ${ImportStep.values.length}'),
            ),
            matchesSemantics(
              label: 'Step 3 of ${ImportStep.values.length}',
              isLiveRegion: true,
            ),
          );
        } finally {
          handle.dispose();
        }
      },
    );

    testWidgets(
      'the start-up screens build no Scaffold, so finding one still means the shell is up',
      (tester) async {
        for (final screen in [
          const MigrationScreen(),
          StartupFailureView(error: StateError('x'), onRetry: () {}),
        ]) {
          await host(tester, screen);
          await tester.pump(const Duration(milliseconds: 500));
          expect(find.byType(Scaffold), findsNothing);
        }
      },
    );

    group('before and while it shows', () {
      testWidgets(
        'for the first 300 ms it is the base colour and nothing else',
        (tester) async {
          await host(tester, MigrationScreen(progress: _step3));
          await tester.pump(const Duration(milliseconds: 299));
          expect(find.byType(Text), findsNothing);
          expect(find.byType(NfSpinner), findsNothing);
          final fill = tester.widget<ColoredBox>(
            find
                .descendant(
                  of: find.byType(MigrationScreen),
                  matching: find.byType(ColoredBox),
                )
                .first,
          );
          expect(fill.color, const NfColors().base);
          expect(
            tester.getSize(find.byType(MigrationScreen)),
            const Size(390, 844),
          );
        },
      );

      testWidgets(
        'the delay is 300 ms and the content then fades in over 150 ms',
        (tester) async {
          expect(
            MigrationScreen.revealDelay,
            const Duration(milliseconds: 300),
          );
          await host(tester, const MigrationScreen());
          await tester.pump(MigrationScreen.revealDelay);
          await tester.pump();
          expect(find.text(_title), findsOneWidget);
          expect(contentFade(tester).opacity.value, 0.0);
          await tester.pump(const Duration(milliseconds: 75));
          expect(contentFade(tester).opacity.value, inExclusiveRange(0.0, 1.0));
          await tester.pump(const Duration(milliseconds: 75));
          expect(contentFade(tester).opacity.value, 1.0);
          await tester.pump(const Duration(milliseconds: 500));
          expect(contentFade(tester).opacity.value, 1.0);
        },
      );

      testWidgets('a screen taken away before the delay leaves no timer behind', (
        tester,
      ) async {
        // A fresh install: the import finds nothing to do in milliseconds, and
        // the gate replaces the screen before it has shown. flutter_test fails
        // a test that ends with a timer pending.
        await host(tester, const MigrationScreen());
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 1));
        expect(find.byType(MigrationScreen), findsNothing);
      });
    });

    group('running', () {
      testWidgets('says what is going on, with a spinner and no buttons', (
        tester,
      ) async {
        await host(tester, MigrationScreen(progress: _step3));
        await atRest(tester);
        expect(find.text(_title), findsOneWidget);
        expect(find.text(_body), findsOneWidget);
        expect(find.byType(NfSpinner), findsOneWidget);
        expect(find.byType(NfButton), findsNothing);
      });

      testWidgets('counts steps, and never the rows of a step', (tester) async {
        // done 3 of total 10 in the third step: decision 56.
        await host(tester, MigrationScreen(progress: _step3));
        await atRest(tester);
        expect(
          find.text('Step 3 of ${ImportStep.values.length}'),
          findsOneWidget,
        );
        expect(find.textContaining('10'), findsNothing);
        expect(find.textContaining('%'), findsNothing);
      });

      testWidgets('shows no step until the first progress arrives', (
        tester,
      ) async {
        await host(tester, const MigrationScreen());
        await atRest(tester);
        expect(find.text(_title), findsOneWidget);
        expect(find.byType(NfSpinner), findsOneWidget);
        expect(find.textContaining('Step'), findsNothing);
      });

      testWidgets('the title is a heading to a screen reader', (tester) async {
        final handle = tester.ensureSemantics();
        try {
          await host(tester, MigrationScreen(progress: _step3));
          await atRest(tester);
          final title = tester.getSemantics(find.text(_title));
          expect(title, matchesSemantics(label: _title, isHeader: true));
          expect(title.getSemanticsData().headingLevel, 1);
        } finally {
          handle.dispose();
        }
      });
    });

    group('failed and stalled', () {
      testWidgets(
        'a failure says so, and what the buttons do, with no spinner',
        (tester) async {
          await host(
            tester,
            MigrationScreen(
              error: StateError('x'),
              step: ImportStep.history,
              onRetry: () {},
              onSkip: () {},
            ),
          );
          await atRest(tester);
          expect(find.text(_failed), findsOneWidget);
          expect(find.text(_partHint), findsOneWidget);
          expect(find.text(_title), findsNothing);
          expect(find.text(_body), findsNothing);
          expect(find.byType(NfSpinner), findsNothing);
          expect(find.textContaining('Step'), findsNothing);
        },
      );

      testWidgets(
        'a stalled import whose part is not known says so, and offers the way on',
        (tester) async {
          await host(
            tester,
            MigrationScreen(stalled: true, onRetry: () {}, onSkip: () {}),
          );
          await atRest(tester);
          expect(find.text(_stalledTitle), findsOneWidget);
          expect(find.text(_partHint), findsOneWidget);
          expect(find.text(_failed), findsNothing);
        },
      );

      // Every case of plan 7A's table, on each kind of device.
      for (final row in _rows) {
        for (final preset in [
          FormFactorPreset.phonePortrait,
          FormFactorPreset.tv,
          FormFactorPreset.desktop,
        ]) {
          testWidgets(
            '${row.name}, on ${preset.name}: its texts and its buttons',
            (tester) async {
              final calls = <String>[];
              await host(tester, row.screen(calls), preset: preset);
              await atRest(tester);
              expect(_textsOf(tester), [
                row.title,
                row.line,
                for (final (_, label) in row.buttons) label,
              ]);
              expect(_cut(tester), isEmpty);
              expect(find.byType(NfButton), findsNWidgets(row.buttons.length));
              for (final (stop, _) in row.buttons) {
                await tester.tap(button(stop));
              }
              expect(calls, [for (final (stop, _) in row.buttons) stop]);
            },
          );
        }
      }

      test(
        'every part has words of its own, in English, Hindi and Kannada',
        () {
          for (final language in ['en', 'hi', 'kn']) {
            final l10n = lookupAppLocalizations(Locale(language));
            for (final text in [
              l10n.migrationPartFailed,
              l10n.migrationStoppedAt,
            ]) {
              final said = {
                for (final step in ImportStep.values) text(step.name),
                text('nothing that is a part'),
              };
              expect(said, hasLength(ImportStep.values.length + 1));
            }
          }
        },
      );

      testWidgets(
        'a screen reader hears the title and the line, as they come and as they change',
        (tester) async {
          final semantics = tester.ensureSemantics();
          await host(tester, _rows.first.screen([]));
          await atRest(tester);
          for (final text in [_failed, _partHint]) {
            expect(
              tester.getSemantics(find.text(text)),
              isSemantics(label: text, isLiveRegion: true),
            );
          }
          expect(
            tester.getSemantics(find.text(_failed)),
            isSemantics(isHeader: true),
          );
          semantics.dispose();
        },
      );

      testWidgets(
        'Try again is the filled button and Skip this part the tonal one',
        (tester) async {
          await host(
            tester,
            MigrationScreen(
              error: StateError('x'),
              step: ImportStep.history,
              onRetry: () {},
              onSkip: () {},
            ),
          );
          await atRest(tester);
          expect(
            tester.widget<NfButton>(button('migration-retry')).label,
            'Try again',
          );
          expect(
            tester.widget<NfButton>(button('migration-retry')).style,
            NfButtonStyle.filled,
          );
          expect(
            tester.widget<NfButton>(button('migration-skip')).label,
            'Skip this part',
          );
          expect(
            tester.widget<NfButton>(button('migration-skip')).style,
            NfButtonStyle.tonal,
          );
        },
      );

      testWidgets('a stalled import also calls back from Try again', (
        tester,
      ) async {
        final calls = <String>[];
        await host(
          tester,
          MigrationScreen(
            stalled: true,
            onRetry: () => calls.add('retry'),
            onSkip: () => calls.add('skip'),
          ),
        );
        await atRest(tester);
        await tester.tap(find.widgetWithText(NfButton, 'Try again'));
        expect(calls, ['retry']);
      });

      testWidgets("the first half second of a new choice takes no press of the "
          "second button: that was the double tap's on the one before", (
        tester,
      ) async {
        final calls = <String>[];
        await host(tester, const _Turns());
        final turns = tester.state<_TurnsState>(find.byType(_Turns));
        void show(Object error, ImportStep step) => turns.show(
          MigrationScreen(
            error: error,
            step: step,
            onRetry: () => calls.add('retry'),
            onSkip: () => calls.add('skip ${step.name}'),
          ),
        );
        show(StateError('one'), ImportStep.history);
        await tester.pump();
        await atRest(tester);
        final skip = find.widgetWithText(NfButton, 'Skip this part');
        await tester.tap(skip);
        show(StateError('two'), ImportStep.library);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 150));
        await tester.tap(skip);
        expect(calls, ['skip history']);
        await tester.pump(MigrationScreen.settleDelay);
        await tester.tap(skip);
        expect(calls, ['skip history', 'skip library']);
      });

      testWidgets('the two buttons are one panel of focus, "startup"', (
        tester,
      ) async {
        await host(
          tester,
          MigrationScreen(
            error: StateError('x'),
            step: ImportStep.history,
            onRetry: () {},
            onSkip: () {},
          ),
        );
        await atRest(tester);
        final group = tester.widget<FocusGroup>(find.byType(FocusGroup));
        expect([group.id, group.kind], ['startup', FocusGroupKind.panel]);
        for (final id in ['migration-retry', 'migration-skip']) {
          expect(
            find.descendant(of: find.byType(FocusGroup), matching: button(id)),
            findsOneWidget,
            reason: id,
          );
        }
      });

      testWidgets('on a phone the buttons are stacked, Retry above', (
        tester,
      ) async {
        await host(
          tester,
          MigrationScreen(
            error: StateError('x'),
            step: ImportStep.history,
            onRetry: () {},
            onSkip: () {},
          ),
        );
        await atRest(tester);
        final retry = tester.getRect(button('migration-retry'));
        final skip = tester.getRect(button('migration-skip'));
        expect(retry.bottom, lessThanOrEqualTo(skip.top));
        expect(retry.center.dx, closeTo(skip.center.dx, 0.5));
        expect(retry.width, skip.width, reason: 'one width, as a stack');
      });

      for (final dir in TextDirection.values) {
        testWidgets(
          'on a TV the buttons lie side by side, Retry at the start (${dir.name})',
          (tester) async {
            await host(
              tester,
              MigrationScreen(
                error: StateError('x'),
                step: ImportStep.history,
                onRetry: () {},
                onSkip: () {},
              ),
              tv: true,
              dir: dir,
            );
            await atRest(tester);
            final retry = tester.getCenter(button('migration-retry'));
            final skip = tester.getCenter(button('migration-skip'));
            expect(retry.dy, closeTo(skip.dy, 0.5));
            expect(
              dir == TextDirection.ltr
                  ? retry.dx < skip.dx
                  : retry.dx > skip.dx,
              isTrue,
              reason: 'Retry at the start, $retry and $skip',
            );
          },
        );
      }
    });

    group('the row of choices, off a phone', () {
      // Two Flexibles gave each button half the free width, and a long second
      // label lost its end at 1x text on a tablet and a desktop (1G-12's
      // review). Only the last button is flexible: the first is as wide as its
      // label.
      for (final preset in [
        FormFactorPreset.tabletPortrait,
        FormFactorPreset.tabletLandscape,
        FormFactorPreset.desktop,
        FormFactorPreset.desktopNarrow,
        FormFactorPreset.tv,
      ]) {
        for (final (name, screen) in <(String, Widget)>[
          (
            'failed',
            MigrationScreen(
              error: StateError('x'),
              step: ImportStep.history,
              onRetry: () {},
              onSkip: () {},
            ),
          ),
          (
            'stalled',
            MigrationScreen(
              stalled: true,
              again: true,
              onRetry: () {},
              onSkip: () {},
            ),
          ),
        ]) {
          testWidgets(
            'on ${preset.name}, $name: both labels are whole at 1x text',
            (tester) async {
              await host(tester, screen, preset: preset);
              await atRest(tester);
              for (final (id, label) in [
                ('migration-retry', 'Try again'),
                (
                  'migration-skip',
                  name == 'failed' ? 'Skip this part' : 'Skip the rest',
                ),
              ]) {
                final text = tester.renderObject<RenderParagraph>(
                  find.descendant(of: button(id), matching: find.text(label)),
                );
                expect(
                  text.didExceedMaxLines,
                  isFalse,
                  reason: '"$label" is cut short',
                );
              }
            },
          );
        }
      }

      testWidgets('the check sees a label that is cut short', (tester) async {
        // Not vacuous: a window that cannot hold the label even at 100 %, for a
        // larger label is drawn smaller first (plan 7C, R5), and the same check
        // says so.
        await host(
          tester,
          MigrationScreen(
            stalled: true,
            again: true,
            onRetry: () {},
            onSkip: () {},
          ),
          preset: FormFactorPreset.desktopNarrow,
        );
        tester.view.physicalSize =
            const Size(150, 900) * tester.view.devicePixelRatio;
        await atRest(tester);
        final text = tester.renderObject<RenderParagraph>(
          find.descendant(
            of: button('migration-skip'),
            matching: find.text('Skip the rest'),
          ),
        );
        expect(text.didExceedMaxLines, isTrue);
      });
    });

    group('the remote of a TV', () {
      for (final dir in TextDirection.values) {
        testWidgets(
          'focus starts on Retry, and the arrow to the end goes to Skip this part (${dir.name})',
          (tester) async {
            // The brief's test would pass with focus on Skip this part from the start:
            // an arrow toward the end then stays there.
            await host(
              tester,
              MigrationScreen(
                error: StateError('x'),
                step: ImportStep.history,
                onRetry: () {},
                onSkip: () {},
              ),
              tv: true,
              dir: dir,
            );
            await atRest(tester);
            expectFocus('migration-retry');
            await press(tester, dir == TextDirection.ltr ? 'R' : 'L');
            expectFocus('migration-skip');
            await press(tester, dir == TextDirection.ltr ? 'L' : 'R');
            expectFocus('migration-retry');
          },
        );
      }

      testWidgets(
        'a stalled import starts on Retry too, and OK on it calls back',
        (tester) async {
          final calls = <String>[];
          await host(
            tester,
            MigrationScreen(
              stalled: true,
              onRetry: () => calls.add('retry'),
              onSkip: () => calls.add('skip'),
            ),
            tv: true,
          );
          await atRest(tester);
          expectFocus('migration-retry');
          await press(tester, 'O');
          expect(calls, ['retry']);
        },
      );

      testWidgets(
        'a running import has no stop, so the remote has nothing to land on',
        (tester) async {
          await host(tester, MigrationScreen(progress: _step3), tv: true);
          await atRest(tester);
          expect(focusedStopId(), isNull);
          // And no frame is asked for after the first one, which a stop that
          // never mounts would keep asking for to offer it focus.
          await tester.pump(const Duration(seconds: 1));
          expect(focusedStopId(), isNull);
        },
      );

      testWidgets(
        'the part of a stalled import that is found out leaves the focus where it is',
        (tester) async {
          await host(tester, const _Turns(), tv: true);
          final turns = tester.state<_TurnsState>(find.byType(_Turns));
          turns.show(
            MigrationScreen(stalled: true, onRetry: () {}, onSkip: () {}),
          );
          await atRest(tester);
          await press(tester, 'R');
          expectFocus('migration-skip');
          // The part is found out, and that a part was given up before.
          for (final (screen, line) in [
            (
              MigrationScreen(
                stalled: true,
                step: ImportStep.history,
                onRetry: () {},
                onSkip: () {},
              ),
              'It stopped at your watch history. $_partHint',
            ),
            (
              MigrationScreen(
                stalled: true,
                step: ImportStep.history,
                again: true,
                onRetry: () {},
                onSkip: () {},
              ),
              _stoppedAgain,
            ),
          ]) {
            turns.show(screen);
            await tester.pump();
            await tester.pump();
            expect(find.text(line), findsOneWidget);
            expectFocus('migration-skip');
          }
        },
      );

      testWidgets('off a TV nothing takes focus by itself', (tester) async {
        await host(
          tester,
          MigrationScreen(
            error: StateError('x'),
            step: ImportStep.history,
            onRetry: () {},
            onSkip: () {},
          ),
        );
        await atRest(tester);
        expect(focusedStopId(), isNull);
      });
    });

    group('where it puts what it shows', () {
      testWidgets(
        'text is the theme\'s, not the fallback with the yellow underline',
        (tester) async {
          // MaterialApp gives text with no Material above it a double yellow
          // underline, and these screens sit above the navigator, where there is
          // none (the pre-flight's F34).
          await host(tester, MigrationScreen(progress: _step3));
          await atRest(tester);
          for (final text in [
            _title,
            _body,
            'Step 3 of ${ImportStep.values.length}',
          ]) {
            final span =
                tester.renderObject<RenderParagraph>(find.text(text)).text
                    as TextSpan;
            expect(
              span.style?.decoration,
              anyOf(isNull, TextDecoration.none),
              reason: text,
            );
          }
        },
      );

      testWidgets(
        'its content is under a Material that paints nothing, so the base colour shows through',
        (tester) async {
          for (final screen in [
            MigrationScreen(progress: _step3),
            StartupFailureView(error: StateError('x'), onRetry: () {}),
          ]) {
            await host(tester, screen);
            await atRest(tester);
            final material = tester.widget<Material>(
              find
                  .descendant(
                    of: find.byWidget(screen),
                    matching: find.byType(Material),
                  )
                  .first,
            );
            expect(material.type, MaterialType.transparency);
          }
        },
      );

      testWidgets(
        'its content is in a focus scope of its own that takes focus, so that keys have a home with no router above',
        (tester) async {
          // The gate takes the router out of the tree, and with it the
          // navigator's own autofocused scope (1G-12's review).
          for (final screen in [
            MigrationScreen(progress: _step3),
            StartupFailureView(error: StateError('x')),
          ]) {
            await host(tester, screen);
            await atRest(tester);
            final scopes = find.descendant(
              of: find.byWidget(screen),
              matching: find.byType(FocusScope),
            );
            expect(scopes, findsOneWidget);
            final scope = tester.widget<FocusScope>(scopes);
            expect(scope.debugLabel, 'Start-up');
            expect(scope.autofocus, isTrue);
            expect(
              find.descendant(of: scopes, matching: find.byType(Material)),
              findsWidgets,
              reason: 'the Material is inside the scope',
            );
            expect(
              FocusManager.instance.primaryFocus?.debugLabel,
              'Start-up',
              reason: 'with no stop to take focus, the scope has it',
            );
          }
        },
      );

      testWidgets('it keeps to the view\'s padding, and not to the media\'s', (
        tester,
      ) async {
        // The view's padding is all that is ever taken at a window's edge
        // (contract 3.6; 1E Ruling 31).
        double titleTop() => tester.getTopLeft(find.text(_title)).dy;
        await host(tester, withInsets(const MigrationScreen()));
        await atRest(tester);
        final bare = titleTop();

        await host(
          tester,
          withInsets(
            const MigrationScreen(),
            viewPadding: const EdgeInsets.only(top: 200),
          ),
        );
        await atRest(tester);
        expect(titleTop(), closeTo(bare + 100, 1), reason: 'half of 200 dp');

        await host(
          tester,
          withInsets(
            const MigrationScreen(),
            padding: const EdgeInsets.only(top: 200),
          ),
        );
        await atRest(tester);
        expect(titleTop(), closeTo(bare, 1), reason: 'padding is not read');
      });

      testWidgets(
        'and keeps clear of the sides and the bottom of the view too',
        (tester) async {
          await host(
            tester,
            withInsets(
              MigrationScreen(
                error: StateError('x'),
                step: ImportStep.history,
                onRetry: () {},
                onSkip: () {},
              ),
              viewPadding: const EdgeInsets.fromLTRB(60, 0, 80, 120),
            ),
          );
          await atRest(tester);
          final rect = tester.getRect(find.text(_failed));
          expect(rect.left, greaterThanOrEqualTo(60));
          expect(rect.right, lessThanOrEqualTo(390 - 80));
          expect(
            tester.getRect(button('migration-skip')).bottom,
            lessThanOrEqualTo(844 - 120),
          );
        },
      );

      for (final (name, screen) in <(String, Widget)>[
        ('running', MigrationScreen(progress: _step3)),
        (
          'failed',
          MigrationScreen(
            error: StateError('x'),
            step: ImportStep.history,
            onRetry: () {},
            onSkip: () {},
          ),
        ),
        (
          'stalled',
          MigrationScreen(stalled: true, onRetry: () {}, onSkip: () {}),
        ),
      ]) {
        testWidgets(
          '$name, at 200 % text on a phone held sideways, scrolls and never overflows',
          (tester) async {
            tester.platformDispatcher.textScaleFactorTestValue = 2.0;
            addTearDown(
              tester.platformDispatcher.clearTextScaleFactorTestValue,
            );
            await host(tester, screen);
            tester.view.physicalSize = const Size(2532, 1170); // 844 x 390 dp
            await atRest(tester);
            expect(tester.takeException(), isNull);
            expect(find.byType(SingleChildScrollView), findsOneWidget);
            // The way out is reachable, wherever it was laid out.
            if (name != 'running') {
              await tester.ensureVisible(button('migration-skip'));
              expect(tester.takeException(), isNull);
            }
          },
        );
      }

      group('at 200 % text nothing is cut, and every button is reached:', () {
        setUpAll(() async {
          // The tests' own font has no letter of Hindi or Kannada: each would
          // be a square as wide as it is high. It takes the name of the family
          // that every style of the kit falls back on.
          if (!_indicFont.existsSync()) return;
          final bytes = ByteData.sublistView(_indicFont.readAsBytesSync());
          await (FontLoader(
            NfFonts.fallback.first,
          )..addFont(Future.value(bytes))).load();
        });

        // Upright, a phone is as wide as the preset's, or as the many that
        // have 360 dp, or as the narrowest, with 320: there the longest labels
        // have the least room.
        final upright = FormFactorPreset.phonePortrait.logicalSize;
        for (final (preset, size, language) in [
          for (final preset in [
            FormFactorPreset.phoneLandscape,
            FormFactorPreset.tv,
            FormFactorPreset.desktop,
          ])
            (preset, preset.logicalSize, 'en'),
          for (final language in ['en', 'hi', 'kn'])
            for (final width in [upright.width, 360.0, 320.0])
              (
                FormFactorPreset.phonePortrait,
                Size(width, upright.height),
                language,
              ),
        ]) {
          for (final row in _rows) {
            testWidgets('${row.name}, on ${preset.name}, ${size.width.round()} '
                'dp wide, in $language', (tester) async {
              if (language != 'en' && !_indicFont.existsSync()) {
                markTestSkipped('no font for $language on this machine');
                return;
              }
              tester.platformDispatcher.textScaleFactorTestValue = 2.0;
              addTearDown(
                tester.platformDispatcher.clearTextScaleFactorTestValue,
              );
              await host(
                tester,
                row.screen([]),
                preset: preset,
                language: language,
              );
              tester.view.physicalSize = size * tester.view.devicePixelRatio;
              await atRest(tester);
              expect(tester.takeException(), isNull);
              expect(_cut(tester), isEmpty);
              final page = Offset.zero & size;
              for (final (i, (stop, _)) in row.buttons.indexed) {
                if (preset.isTv) {
                  if (i > 0) await press(tester, 'R');
                  expectFocus(stop);
                } else {
                  await tester.sendKeyEvent(LogicalKeyboardKey.tab);
                }
                // The page glides to the button that has the focus.
                await tester.pump();
                await tester.pump(const Duration(milliseconds: 300));
                await tester.pump(const Duration(milliseconds: 300));
                expect(focusedStopId(), stop);
                final rect = tester.getRect(button(stop));
                expect(
                  page.contains(rect.topLeft) &&
                      page.contains(rect.bottomRight),
                  isTrue,
                  reason: '$stop lies at $rect of $page',
                );
              }
              if (preset.isTv) {
                // A remote can't scroll to what no button is beside.
                expect(tester.getRect(find.text(row.title)).top, isPositive);
              }
            });
          }
        }
      });
    });
  });

  group('StartupFailureView', () {
    testWidgets('a library from a newer version says so, and offers no Retry', (
      tester,
    ) async {
      await host(
        tester,
        StartupFailureView(error: StateError('x'), newerVersion: true),
      );
      expect(
        find.text('This library is from a newer version of SkyStream'),
        findsOneWidget,
      );
      expect(find.text('Retry'), findsNothing);
    });

    testWidgets(
      'a newer library gets its two lines, whatever onRetry is, and nothing to press',
      (tester) async {
        await host(
          tester,
          StartupFailureView(
            error: StateError('x'),
            newerVersion: true,
            onRetry: () {},
          ),
        );
        expect(find.text(_newerTitle), findsOneWidget);
        expect(find.text(_newerBody), findsOneWidget);
        expect(find.text(_l10n.startupError), findsNothing);
        expect(find.byType(NfButton), findsNothing);
      },
    );

    testWidgets(
      'a storage failure shows Startup Error, the redacted summary and Retry, and Retry calls back',
      (tester) async {
        var retried = 0;
        final error = Exception(
          'GET https://api.example.test/v1/x?api_key=supersecret123 failed with 500',
        );
        await host(
          tester,
          StartupFailureView(error: error, onRetry: () => retried++),
        );
        expect(find.text(_l10n.startupError), findsOneWidget);
        expect(find.textContaining('supersecret123'), findsNothing);
        expect(find.textContaining(kRedactedPlaceholder), findsOneWidget);
        expect(
          find.text(
            describeErrorForDisplay(FlutterErrorDetails(exception: error)),
          ),
          findsOneWidget,
          reason: 'the one-line summary the error panel shows',
        );
        expect(find.text(_newerTitle), findsNothing);
        await tester.tap(find.widgetWithText(NfButton, 'Retry'));
        expect(retried, 1);
      },
    );

    testWidgets('Retry is the filled button', (tester) async {
      await host(
        tester,
        StartupFailureView(error: StateError('x'), onRetry: () {}),
      );
      expect(tester.widget<NfButton>(button('startup-retry')).label, 'Retry');
      expect(
        tester.widget<NfButton>(button('startup-retry')).style,
        NfButtonStyle.filled,
      );
    });

    testWidgets(
      'its one button stands at its own width, and is not stretched across the column',
      (tester) async {
        await host(
          tester,
          StartupFailureView(error: StateError('x'), onRetry: () {}),
        );
        expect(tester.getSize(button('startup-retry')).width, lessThan(150));
      },
    );

    testWidgets('with no onRetry there is no Retry', (tester) async {
      await host(tester, StartupFailureView(error: StateError('x')));
      expect(find.text(_l10n.startupError), findsOneWidget);
      expect(find.text('Bad state: x'), findsOneWidget);
      expect(find.byType(NfButton), findsNothing);
    });

    testWidgets(
      'an error that cannot print itself still gets the title and Retry',
      (tester) async {
        // On a TV Retry is the only way out, so a failure to describe the
        // failure must not take it away (1G-10 left this call unguarded).
        await host(
          tester,
          StartupFailureView(error: _Unprintable(), onRetry: () {}),
        );
        expect(tester.takeException(), isNull);
        expect(find.text(_l10n.startupError), findsOneWidget);
        expect(find.text('_Unprintable'), findsOneWidget);
        expect(find.text('Retry'), findsOneWidget);

        await host(
          tester,
          StartupFailureView(
            error: _Unprintable(nameless: true),
            onRetry: () {},
          ),
        );
        expect(tester.takeException(), isNull);
        expect(find.text(_l10n.startupError), findsOneWidget);
        expect(find.text('Retry'), findsOneWidget);
      },
    );

    testWidgets(
      'Retry has focus from the first frame, in a tree with no focus engine',
      (tester) async {
        // 1G-14's StartupFailureApp has no FocusEngine above the view, and a TV
        // remote reaches Retry by autofocus alone.
        await tester.pumpWidget(
          MaterialApp(
            theme: NfTheme.build(device: DeviceClass.tv),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            builder: (context, child) =>
                InputModalityScope(television: true, child: child!),
            home: StartupFailureView(error: StateError('x'), onRetry: () {}),
          ),
        );
        await tester.pump();
        expectFocus('startup-retry');
      },
    );

    testWidgets(
      'on a TV with an engine, Retry has focus too, and OK presses it',
      (tester) async {
        var retried = 0;
        await host(
          tester,
          StartupFailureView(error: StateError('x'), onRetry: () => retried++),
          tv: true,
        );
        await tester.pump();
        expectFocus('startup-retry');
        await press(tester, 'O');
        expect(retried, 1);
      },
    );

    testWidgets('settings that are broken have two ways out under Retry, one '
        'column wide, and each is asked for with a context of the page', (
      tester,
    ) async {
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.desktop,
        FormFactorPreset.tv,
      ]) {
        final asked = <String>[];
        await host(
          tester,
          StartupFailureView(
            error: StateError('x'),
            onRetry: () => asked.add('retry'),
            onResetSettings: (context) {
              Navigator.of(context);
              asked.add('settings');
            },
            onFactoryReset: (context) {
              Navigator.of(context);
              asked.add('factory');
            },
          ),
          preset: preset,
        );
        await tester.pump();
        final places = [
          for (final id in [
            'startup-retry',
            'startup-settings',
            'startup-factory',
          ])
            tester.getRect(button(id)),
        ];
        expect(places[1].top, greaterThan(places[0].bottom), reason: '$preset');
        expect(places[2].top, greaterThan(places[1].bottom), reason: '$preset');
        expect({for (final place in places) place.width}, hasLength(1));
        expect(
          tester.widget<NfButton>(button('startup-factory')).danger,
          isTrue,
        );
        expectFocus('startup-retry');
        if (preset.isTv) {
          await press(tester, 'DO');
          await press(tester, 'DO');
        } else {
          await tester.tap(button('startup-settings'));
          await tester.tap(button('startup-factory'));
        }
        expect(asked, ['settings', 'factory']);
      }
    });

    testWidgets(
      'a newer library has Factory Reset last, and on a TV it has the '
      'focus only once somebody goes there',
      (tester) async {
        var asked = 0;
        await host(
          tester,
          StartupFailureView(
            error: StateError('x'),
            newerVersion: true,
            onRetry: () {},
            onFactoryReset: (_) => asked++,
          ),
          tv: true,
        );
        await tester.pump(const Duration(seconds: 1));
        expect(find.text(_newerBody), findsOneWidget);
        expect(find.byType(NfButton), findsOneWidget);
        expect(focusedStopId(), isNull);
        await press(tester, 'O');
        expect(asked, 0, reason: 'OK alone presses nothing');
        await press(tester, 'DO');
        expect(asked, 1);
      },
    );

    testWidgets(
      'a Factory Reset that could not be finished says so, over Retry '
      'alone',
      (tester) async {
        await host(
          tester,
          StartupFailureView(error: const ResetUnfinished(), onRetry: () {}),
        );
        expect(find.text(_l10n.startupError), findsNothing);
        expect(find.text(_l10n.factoryReset), findsOneWidget);
        expect(
          find.text(
            "SkyStream couldn't delete everything yet. Another app may still "
            'have a file open.',
          ),
          findsOneWidget,
        );
        expect(find.byType(NfButton), findsOneWidget);
      },
    );

    testWidgets('its one button is in the panel of focus "startup"', (
      tester,
    ) async {
      await host(
        tester,
        StartupFailureView(error: StateError('x'), onRetry: () {}),
      );
      final group = tester.widget<FocusGroup>(find.byType(FocusGroup));
      expect([group.id, group.kind], ['startup', FocusGroupKind.panel]);
      expect(
        find.descendant(
          of: find.byType(FocusGroup),
          matching: button('startup-retry'),
        ),
        findsOneWidget,
      );
    });

    testWidgets(
      'the title is a heading that is spoken as the page comes, and Retry is a button, to a screen reader',
      (tester) async {
        final handle = tester.ensureSemantics();
        try {
          await host(
            tester,
            StartupFailureView(error: StateError('x'), onRetry: () {}),
          );
          final title = tester.getSemantics(find.text(_l10n.startupError));
          expect(
            title,
            matchesSemantics(
              label: _l10n.startupError,
              isHeader: true,
              isLiveRegion: true,
            ),
          );
          expect(title.getSemanticsData().headingLevel, 1);
          expect(find.bySemanticsLabel('Retry'), findsOneWidget);
        } finally {
          handle.dispose();
        }
      },
    );

    testWidgets('text is the theme\'s, and it keeps to the view\'s padding', (
      tester,
    ) async {
      await host(
        tester,
        withInsets(
          StartupFailureView(error: StateError('x'), onRetry: () {}),
          viewPadding: const EdgeInsets.only(top: 200),
          padding: const EdgeInsets.only(top: 10),
        ),
      );
      final span =
          tester
                  .renderObject<RenderParagraph>(find.text(_l10n.startupError))
                  .text
              as TextSpan;
      expect(span.style?.decoration, anyOf(isNull, TextDecoration.none));

      final inset = tester.getTopLeft(find.text(_l10n.startupError)).dy;
      await host(
        tester,
        withInsets(StartupFailureView(error: StateError('x'), onRetry: () {})),
      );
      expect(
        inset,
        closeTo(tester.getTopLeft(find.text(_l10n.startupError)).dy + 100, 1),
      );
    });

    for (final (name, screen) in <(String, Widget)>[
      ('a failure', StartupFailureView(error: StateError('x'), onRetry: () {})),
      (
        'a newer library',
        StartupFailureView(error: StateError('x'), newerVersion: true),
      ),
      (
        'broken settings',
        StartupFailureView(
          error: StateError('x'),
          onRetry: () {},
          onResetSettings: (_) {},
          onFactoryReset: (_) {},
        ),
      ),
    ]) {
      testWidgets(
        '$name, at 200 % text on a phone held sideways, scrolls and never overflows',
        (tester) async {
          tester.platformDispatcher.textScaleFactorTestValue = 2.0;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          await host(tester, screen);
          tester.view.physicalSize = const Size(2532, 1170); // 844 x 390 dp
          await tester.pump();
          expect(tester.takeException(), isNull);
          expect(find.byType(SingleChildScrollView), findsOneWidget);
        },
      );
    }
  });

  for (final preset in [FormFactorPreset.phonePortrait, FormFactorPreset.tv]) {
    testWidgets('while a reset clears, the ${preset.name} says so, has nothing '
        'to press, and a Back changes nothing', (tester) async {
      final semantics = tester.ensureSemantics();
      await host(tester, const ClearingView(), preset: preset);
      await tester.pump(const Duration(milliseconds: 500));
      expect(
        tester.getSemantics(find.text('Clearing…')),
        isSemantics(label: 'Clearing…', isLiveRegion: true),
      );
      expect(find.byType(NfSpinner), findsOneWidget);
      expect(find.byType(NfButton), findsNothing);
      expect(await tester.binding.handlePopRoute(), isTrue);
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Clearing…'), findsOneWidget);
      semantics.dispose();
    });
  }

  testWidgets(
    'after a Factory Reset the page says that it is done, to a screen '
    'reader too, and a Back changes nothing',
    (tester) async {
      final semantics = tester.ensureSemantics();
      await host(tester, const ResetDoneView());
      await tester.pump();
      const done = 'Done. Open SkyStream again to start fresh.';
      expect(
        tester.getSemantics(find.text(done)),
        isSemantics(label: done, isLiveRegion: true),
      );
      expect(await tester.binding.handlePopRoute(), isTrue);
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text(done), findsOneWidget);
      semantics.dispose();
    },
  );

  // The pictures. A golden captures after a settle (1C Ruling 56), and the
  // running screen's spinner turns for ever, so the settle is `atRest`. Right to
  // left is the locale Arabic, so its Retry is Arabic and draws as squares in
  // the test fonts: the master checks the mirroring, not the glyphs (1E Ruling
  // 44).
  testWidgets('golden: the start-up screens, left to right and right to left', (
    tester,
  ) async {
    for (final (name, screen, tv) in [
      ('migration_progress', MigrationScreen(progress: _step3), false),
      (
        'migration_failed',
        MigrationScreen(
          error: StateError('x'),
          step: ImportStep.history,
          onRetry: () {},
          onSkip: () {},
        ),
        false,
      ),
      (
        'migration_failed_tv',
        MigrationScreen(
          error: StateError('x'),
          step: ImportStep.history,
          onRetry: () {},
          onSkip: () {},
        ),
        true,
      ),
      (
        'migration_stalled',
        MigrationScreen(stalled: true, onRetry: () {}, onSkip: () {}),
        false,
      ),
      (
        'startup_failure',
        StartupFailureView(error: StateError('x'), onRetry: () {}),
        false,
      ),
      (
        'startup_newer',
        StartupFailureView(error: StateError('x'), newerVersion: true),
        false,
      ),
      (
        'startup_settings',
        StartupFailureView(
          error: StateError('x'),
          onRetry: () {},
          onResetSettings: (_) {},
          onFactoryReset: (_) {},
        ),
        false,
      ),
      (
        'startup_settings_tv',
        StartupFailureView(
          error: StateError('x'),
          onRetry: () {},
          onResetSettings: (_) {},
          onFactoryReset: (_) {},
        ),
        true,
      ),
      ('clearing', const ClearingView(), false),
      ('clearing_tv', const ClearingView(), true),
    ]) {
      for (final dir in TextDirection.values) {
        await host(tester, screen, tv: tv, dir: dir);
        await atRest(tester);
        await expectLater(
          find.byWidget(screen),
          matchesGoldenFile('goldens/${name}_${dir.name}.png'),
        );
      }
    }
  }, skip: skipGoldens);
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
