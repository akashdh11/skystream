import 'dart:async' show unawaited;
import 'dart:math' as math;

import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';

import '../support/kit_harness.dart';
import '../support/overlay_support.dart';

/// How long the windows of these tests wait before they can be forced.
const Duration _patience = Duration(seconds: 3);

/// A name as long as somebody else may give one.
const String _longTitle =
    'The settings of a window that somebody else has given a very long name';

/// What a window was asked, and what it is told.
final class _Window {
  /// Whether it was asked to close and still stands.
  final ValueNotifier<bool> closing = ValueNotifier<bool>(false);

  /// What it is asked: `close`, `force` and `back`.
  final List<String> asked = [];

  /// Whether the inside has a use for Back.
  bool takesBack = false;
}

/// Opens a window by Enter on a control.
Future<_Window> _open(
  WidgetTester tester, {
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  bool fullScreen = false,
  TextDirection direction = TextDirection.ltr,
  double textScale = 1,
  bool reduceMotion = false,
  String title = 'Kestrel',
  String label = 'Close',
  String forceLabel = 'Force close',
  WidgetBuilder builder = body,
}) async {
  final window = _Window();
  await openWith(
    tester,
    (context) => unawaited(
      showNfWindow<void>(
        context,
        title: title,
        fullScreen: fullScreen,
        exit: NfWindowExit(
          label: label,
          forceLabel: forceLabel,
          closing: window.closing,
          forceAfter: _patience,
          onClose: () {
            window.asked.add('close');
            window.closing.value = true;
          },
          onForce: () => window.asked.add('force'),
          onBack: () {
            window.asked.add('back');
            return window.takesBack;
          },
        ),
        builder: builder,
      ),
    ),
    preset: preset,
    direction: direction,
    textScale: textScale,
    reduceMotion: reduceMotion,
  );
  return window;
}

/// The button, whichever face it has.
Finder get _button => find.byWidgetPredicate(
  (widget) =>
      (widget is NfIconButton && widget.stopId == 'window.close') ||
      (widget is NfButton && widget.stopId == 'window.close'),
  description: 'the button of the window',
);

final Finder _force = find.widgetWithText(NfButton, 'Force close');

/// The forms a window has, each by the surface that draws it.
const List<(FormFactorPreset, bool, Type)> _forms = [
  (FormFactorPreset.phonePortrait, false, NfSheetSurface),
  (FormFactorPreset.phoneLandscape, false, NfSheetSurface),
  (FormFactorPreset.desktopNarrow, false, NfSheetSurface),
  (FormFactorPreset.tabletLandscape, false, NfDialogSurface),
  (FormFactorPreset.desktop, false, NfDialogSurface),
  (FormFactorPreset.tv, false, NfTvPanelSurface),
  (FormFactorPreset.phonePortrait, true, NfFullScreenSurface),
  (FormFactorPreset.phoneLandscape, true, NfFullScreenSurface),
  (FormFactorPreset.desktop, true, NfFullScreenSurface),
  (FormFactorPreset.tv, true, NfFullScreenSurface),
];

/// Forty lines of somebody else's, which scroll by themselves in a full screen.
Widget _long(BuildContext context) {
  final lines = Column(
    mainAxisSize: MainAxisSize.min,
    children: [for (var i = 0; i < 40; i++) Text('Line $i')],
  );
  return context.findAncestorWidgetOfExactType<NfFullScreenSurface>() == null
      ? lines
      : SingleChildScrollView(child: lines);
}

/// What the screen reader was told since the last look.
List<String> _said(WidgetTester tester) => [
  for (final one in tester.takeAnnouncements()) one.message,
];

void main() {
  group('at 200 % text', () {
    for (final (preset, fullScreen, surface) in _forms) {
      for (final direction in TextDirection.values) {
        testWidgets('the button of a $surface on ${preset.name}, '
            '${direction.name}, stands whole at the end of the heading '
            'whatever is under it, and so does "Force close"', (tester) async {
          final window = await _open(
            tester,
            preset: preset,
            fullScreen: fullScreen,
            direction: direction,
            textScale: 2,
            title: _longTitle,
            builder: _long,
          );
          final frame = find.byType(surface);
          expect(frame, findsOneWidget);
          final screen = Offset.zero & preset.logicalSize;

          void stands() {
            final button = tester.getRect(_button);
            // A sheet is 640 wide at the most, in the middle.
            final all = tester.getRect(frame);
            final box = Rect.fromCenter(
              center: all.center,
              width: surface == NfSheetSurface
                  ? math.min(all.width, 640)
                  : all.width,
              height: all.height,
            );
            expect(tester.takeException(), isNull);
            expect(_button.hitTestable(), findsOneWidget);
            expect(box.intersect(screen).contains(button.topLeft), isTrue);
            expect(box.intersect(screen).contains(button.bottomRight), isTrue);
            final toEnd = direction == TextDirection.ltr
                ? box.right - button.right
                : button.left - box.left;
            expect(toEnd, lessThanOrEqualTo(56), reason: 'at the end edge');
            if (preset == FormFactorPreset.tv && fullScreen) {
              expect(button.top, greaterThanOrEqualTo(27), reason: 'overscan');
              expect(toEnd, greaterThanOrEqualTo(48), reason: 'overscan');
            }
          }

          stands();
          if (preset != FormFactorPreset.tv) {
            expect(
              tester.getSize(_button).shortestSide,
              greaterThanOrEqualTo(48),
            );
          }
          final at = tester.getRect(_button);
          await tester.drag(
            find.text('Line 0'),
            const Offset(0, -4000),
            warnIfMissed: false,
          );
          await tester.pumpAndSettle();
          expect(find.text('Line 39').hitTestable(), findsOneWidget);
          expect(tester.getRect(_button), at, reason: 'it is not scrolled');
          stands();

          window.closing.value = true;
          await tester.pump(_patience);
          await tester.pump();
          stands();
          expect(_force, findsOneWidget);
          final words = tester.renderObject<RenderParagraph>(
            find.descendant(
              of: find.text('Force close'),
              matching: find.byType(RichText),
            ),
          );
          expect(words.didExceedMaxLines, isFalse, reason: 'it is not cut');
          expect(
            words.size.width,
            greaterThanOrEqualTo(words.getMaxIntrinsicWidth(double.infinity)),
          );
        });
      }
    }

    testWidgets('a "Force close" as long as the heading leaves the title to a '
        'screen reader, and is not cut', (tester) async {
      await withSemantics(tester, () async {
        final window = await _open(
          tester,
          textScale: 2,
          forceLabel: 'Close it by force',
        );
        expect(find.text('Kestrel'), findsOneWidget);
        window.closing.value = true;
        await tester.pump(_patience);
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(find.widgetWithText(NfButton, 'Close it by force'), findsOne);
        expect(
          find.bySemanticsLabel('Kestrel'),
          findsOneWidget,
          reason: 'the window still has its name',
        );
      });
    });
  });

  testWidgets('a dialog is 640 high at the most, and 560 wide', (tester) async {
    await _open(tester, preset: FormFactorPreset.desktop, builder: _long);
    expect(tester.getSize(find.byType(NfDialogSurface)), const Size(560, 640));
  });

  group('the button', () {
    testWidgets('asks once, and forces only once the window has stood for as '
        'long as the caller says', (tester) async {
      final window = await _open(tester);
      await tester.tap(_button);
      await tester.tap(_button);
      expect(window.asked, ['close']);
      await tester.pump(_patience - const Duration(milliseconds: 1));
      expect(_force, findsNothing);
      await tester.tap(_button);
      expect(window.asked, ['close'], reason: 'it has been asked');
      await tester.pump(const Duration(milliseconds: 1));
      await tester.pump();
      expect(_force, findsOneWidget);
      expect(find.byType(NfIconButton), findsNothing);
      await tester.tap(_button);
      expect(window.asked, ['close', 'force']);
    });

    testWidgets('has its clock from the moment the window was asked, whoever '
        'asked, and puts it back when that is over', (tester) async {
      final window = await _open(tester);
      window.closing.value = true;
      await tester.pump(const Duration(seconds: 2));
      window.closing.value = false;
      await tester.pump(const Duration(seconds: 2));
      expect(_force, findsNothing);
      window.closing.value = true;
      await tester.pump(const Duration(seconds: 2));
      expect(_force, findsNothing, reason: 'anew from the second time');
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(_force, findsOneWidget);
      window.closing.value = false;
      await tester.pump();
      expect(_force, findsNothing);
      expect(window.asked, isEmpty);
    });
  });

  group('Back', () {
    for (final (preset, fullScreen, surface) in _forms) {
      testWidgets('does what the button does in a $surface on ${preset.name}: '
          'it asks, then nothing, then it forces', (tester) async {
        final window = await _open(
          tester,
          preset: preset,
          fullScreen: fullScreen,
        );
        await press(tester, 'B');
        expect(window.asked, ['back', 'close']);
        await press(tester, 'B');
        expect(window.asked, ['back', 'close', 'back']);
        await tester.pump(_patience);
        await tester.pump();
        await press(tester, 'B');
        expect(window.asked.last, 'force');
        expect(find.byType(surface), findsOneWidget, reason: 'its owner’s');
      });
    }

    testWidgets('goes to the inside first when that has a use for it', (
      tester,
    ) async {
      final window = await _open(tester);
      window.takesBack = true;
      await press(tester, 'B');
      expect(window.asked, ['back']);
      window.takesBack = false;
      await press(tester, 'B');
      expect(window.asked, ['back', 'back', 'close']);
    });

    testWidgets('is Esc on a keyboard, and a tap outside is nothing', (
      tester,
    ) async {
      final window = await _open(tester, preset: FormFactorPreset.desktop);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(window.asked, isEmpty);
      expect(find.byType(NfDialogSurface), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      expect(window.asked, ['back', 'close']);
    });
  });

  group('the focus', () {
    for (final (preset, fullScreen) in [
      (FormFactorPreset.tv, false),
      (FormFactorPreset.tv, true),
      (FormFactorPreset.desktop, false),
    ]) {
      final where = '${preset.name}${fullScreen ? ', full screen' : ''}';

      testWidgets('starts inside, gets to the button by ↑ and stays on it as '
          'it changes · $where', (tester) async {
        final window = await _open(
          tester,
          preset: preset,
          fullScreen: fullScreen,
        );
        expect(focusedStopId(), 'one');
        await press(tester, 'D');
        expect(focusedStopId(), 'two');
        await press(tester, 'UU');
        expect(focusedStopId(), 'window.close');
        await press(tester, 'D');
        expect(focusedStopId(), 'one', reason: 'and back in');
        await press(tester, 'U');
        await press(tester, 'O');
        expect(window.asked, ['close']);
        await tester.pump(_patience);
        await tester.pump();
        expect(_force, findsOneWidget);
        expect(focusedStopId(), 'window.close');
        await press(tester, 'O');
        expect(window.asked, ['close', 'force']);
      });

      testWidgets('stays inside as the button changes, and gets to it then · '
          '$where', (tester) async {
        final window = await _open(
          tester,
          preset: preset,
          fullScreen: fullScreen,
        );
        await press(tester, 'D');
        window.closing.value = true;
        await tester.pump(_patience);
        await tester.pump();
        expect(_force, findsOneWidget);
        expect(focusedStopId(), 'two');
        await press(tester, 'UU');
        expect(focusedStopId(), 'window.close');
        await press(tester, 'O');
        expect(window.asked, ['force']);
      });
    }

    /// A window whose inside is [inside]'s value.
    Future<_Window> opened(
      WidgetTester tester,
      ValueNotifier<List<String>> inside,
    ) {
      addTearDown(inside.dispose);
      return _open(
        tester,
        preset: FormFactorPreset.tv,
        builder: (_) => ValueListenableBuilder(
          valueListenable: inside,
          builder: (_, ids, _) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Please wait'),
              for (final id in ids)
                NfButton(
                  key: ValueKey(id),
                  label: id,
                  stopId: id,
                  onPressed: () {},
                ),
            ],
          ),
        ),
      );
    }

    testWidgets('waits on the button until there is a control inside, a key '
        'that led nowhere or not', (tester) async {
      final inside = ValueNotifier<List<String>>([]);
      await opened(tester, inside);
      expect(focusedStopId(), 'window.close');
      await press(tester, 'D');
      await tester.pump();
      expect(focusedStopId(), 'window.close', reason: 'nowhere to go');
      inside.value = ['first', 'second'];
      await tester.pumpAndSettle();
      expect(focusedStopId(), 'first');
      // The same again, once the inside has nothing for a while.
      inside.value = [];
      await tester.pumpAndSettle();
      expect(focusedStopId(), 'window.close');
      inside.value = ['third'];
      await tester.pumpAndSettle();
      expect(focusedStopId(), 'third');
    });

    testWidgets('stays on the button when the person went there', (
      tester,
    ) async {
      final inside = ValueNotifier<List<String>>(['first']);
      await opened(tester, inside);
      await press(tester, 'U');
      expect(focusedStopId(), 'window.close');
      inside.value = ['first', 'second'];
      await tester.pumpAndSettle();
      expect(focusedStopId(), 'window.close');
    });

    testWidgets('stays on the button once the window was asked to close', (
      tester,
    ) async {
      final inside = ValueNotifier<List<String>>([]);
      final window = await opened(tester, inside);
      await press(tester, 'O');
      expect(window.asked, ['close']);
      inside.value = ['first'];
      await tester.pump(_patience);
      await tester.pump();
      expect(focusedStopId(), 'window.close');
      expect(_force, findsOneWidget);
    });

    testWidgets('of a window opened by touch is on nothing', (tester) async {
      final closing = ValueNotifier<bool>(false);
      addTearDown(closing.dispose);
      await pumpKit(
        tester,
        Builder(
          builder: (context) => TextButton(
            onPressed: () => unawaited(
              showNfWindow<void>(
                context,
                title: 'Kestrel',
                exit: NfWindowExit(
                  label: 'Close',
                  forceLabel: 'Force close',
                  closing: closing,
                  forceAfter: _patience,
                  onClose: () {},
                  onForce: () {},
                ),
                builder: body,
              ),
            ),
            child: const Text('Open'),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(find.byType(NfSheetSurface), findsOneWidget);
      expect(focusedStopId(), isNull);
    });
  });

  group('for a screen reader', () {
    for (final (preset, fullScreen, surface) in _forms) {
      testWidgets('a $surface on ${preset.name} has its title for a name, and '
          'its button one', (tester) async {
        await withSemantics(tester, () async {
          await _open(tester, preset: preset, fullScreen: fullScreen);
          expect(
            tester.getSemantics(find.text('Kestrel')),
            isSemantics(label: 'Kestrel', isHeader: true, namesRoute: true),
          );
          expect(
            nodesWhere(tester, (label) => label == 'Kestrel'),
            1,
            reason: 'once',
          );
          expect(
            tester.getSemantics(_button),
            isSemantics(label: 'Close', isButton: true, hasTapAction: true),
          );
        });
      });
    }

    testWidgets(
      '"Force close" is live as it comes, on the same node, which the '
      'reader stays on, and is told of in no other way',
      (tester) async {
        await withSemantics(tester, () async {
          final window = await _open(tester);
          final node = tester.getSemantics(_button).id;
          expect(
            tester.getSemantics(_button),
            isSemantics(label: 'Close', isLiveRegion: false),
          );
          window.closing.value = true;
          await tester.pump(_patience);
          await tester.pump();
          expect(tester.getSemantics(_button).id, node);
          expect(
            tester.getSemantics(_button),
            isSemantics(
              label: 'Force close',
              isButton: true,
              hasTapAction: true,
              isLiveRegion: true,
            ),
          );
          expect(_said(tester), isEmpty, reason: 'it would be heard twice');
        });
      },
    );

    testWidgets('a window that has gone says nothing', (tester) async {
      final window = await _open(tester);
      window.closing.value = true;
      await tester.pump(_patience - const Duration(milliseconds: 20));
      tester.state<NavigatorState>(find.byType(Navigator).first).pop();
      await tester.pumpAndSettle();
      expect(find.byType(NfSheetSurface), findsNothing);
      await tester.pump(_patience);
      expect(_said(tester), isEmpty);
    });
  });

  testWidgets('with Reduce Motion the window fades in where it rests, and '
      'works the same', (tester) async {
    for (final (preset, surface) in [
      (FormFactorPreset.phonePortrait, NfSheetSurface),
      (FormFactorPreset.tv, NfTvPanelSurface),
    ]) {
      final window = await _open(tester, preset: preset, reduceMotion: true);
      expect(carried(tester, surface), Offset.zero);
      tester.state<NavigatorState>(find.byType(Navigator).first).pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(carried(tester, surface), Offset.zero, reason: 'as it goes');
      await tester.pumpAndSettle();

      final again = await _open(tester, preset: preset, reduceMotion: true);
      await press(tester, 'B');
      await tester.pump(_patience);
      await tester.pump();
      expect(_force, findsOneWidget);
      expect(
        tester.hasRunningAnimations,
        isFalse,
        reason: 'it changes at once',
      );
      await tester.tap(_button);
      expect(again.asked.last, 'force');
      expect(window.asked, isEmpty);
    }
  });

  for (final preset in const [
    FormFactorPreset.phonePortrait,
    FormFactorPreset.desktop,
    FormFactorPreset.tv,
  ]) {
    for (final direction in TextDirection.values) {
      testWidgets('the golden specimen is drawn on ${preset.name}, '
          '${direction.name}, whole', (tester) async {
        await pumpSpecimen(
          tester,
          const _WindowSpecimen(),
          preset: preset,
          direction: direction,
        );
        expect(tester.takeException(), isNull);
        expect(find.byType(NfIconButton), findsNWidgets(2));
        expect(_force, findsNWidgets(2));
      });
    }
  }

  // The form of the device and a full screen, each with its × and with
  // "Force close" in its place.
  kitGolden('nf_window', () => const _WindowSpecimen());
}

/// Windows as an open route holds them, without its scrim.
class _WindowSpecimen extends StatelessWidget {
  const _WindowSpecimen();

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final content = Text(
      'What somebody else draws.',
      style: tokens.typography.body.copyWith(color: tokens.colors.text2),
    );
    const close = NfIconButton(
      icon: NfIcons.close,
      tooltip: 'Close',
      onPressed: _noop,
    );
    const force = NfButton(
      label: 'Force close',
      danger: true,
      onPressed: _noop,
    );
    Widget form(Widget end) => switch (tokens.device) {
      DeviceClass.phone => NfSheetSurface(
        title: 'Kestrel',
        end: end,
        child: content,
      ),
      DeviceClass.tv => SizedBox(
        height: 200,
        child: NfTvPanelSurface(title: 'Kestrel', end: end, child: content),
      ),
      _ => NfDialogSurface(title: 'Kestrel', end: end, child: content),
    };
    Widget whole(Widget end) => SizedBox(
      height: 200,
      child: NfFullScreenSurface(
        title: 'Kestrel',
        end: end,
        child: Padding(
          padding: EdgeInsetsDirectional.symmetric(
            horizontal: tokens.spacing.gutter,
          ),
          child: content,
        ),
      ),
    );
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: SizedBox(
        width: 600,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: tokens.spacing.s16,
          children: [form(close), form(force), whole(close), whole(force)],
        ),
      ),
    );
  }
}

void _noop() {}
