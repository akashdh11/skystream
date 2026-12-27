import 'dart:ui' show Tristate;

import 'package:flutter/gestures.dart'
    show PointerDeviceKind, kSecondaryMouseButton;
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';

import '../../support/contrast.dart';
import '../../support/kit_harness.dart';
import '../../support/probes.dart';

const phone = FormFactorPreset.phonePortrait;
const tablet = FormFactorPreset.tabletPortrait;
const desktop = FormFactorPreset.desktop;
const tv = FormFactorPreset.tv;

NfExtensionControl install([VoidCallback? onPressed]) => NfExtensionControl(
  label: 'Install',
  name: 'Install Nimbus',
  icon: NfIcons.download,
  onPressed: onPressed ?? () {},
);
const installing = NfExtensionControl.busy(name: 'Installing Nimbus');

/// Row [i] of a list.
NfExtensionRow row(
  int i, {
  NfExtensionControl? control,
  NfExtensionControl? toggle,
  VoidCallback? onTap,
  void Function(Offset? at)? onOptions,
  List<NfExtensionBadge> badges = const [],
  NfExtensionLine? line = const NfExtensionLine('Nimbus Official · Films'),
  NfExtensionLine? note,
  Widget? picture,
  String? monogram = 'N',
  bool dimmed = false,
  bool open = false,
  bool? chosen,
  String? count,
  String? countLabel,
  NfRowPlace place = NfRowPlace.only,
  NfRowFrame frame = NfRowFrame.group,
  NfExtensionHandle? handle,
  bool leavesAtEnd = false,
  bool autofocus = false,
}) => NfExtensionRow(
  name: 'Nimbus $i',
  version: '3.2.0',
  badges: badges,
  picture: picture,
  monogram: monogram,
  line: line,
  note: note,
  control: control,
  toggle: toggle,
  dimmed: dimmed,
  open: open,
  chosen: chosen,
  count: count,
  countLabel: countLabel,
  place: place,
  frame: frame,
  handle: handle,
  onTap: onTap ?? () {},
  onOptions: onOptions,
  stopId: 'r$i',
  order: i,
  leavesAtEnd: leavesAtEnd,
  autofocus: autofocus || i == 0,
);

/// [rows] one under the other, [width] wide, as one group for the arrows.
Widget list(List<Widget> rows, {double? width}) => FocusGroup(
  id: 'rows',
  kind: FocusGroupKind.list,
  child: Align(
    alignment: Alignment.topCenter,
    child: SizedBox(
      width: width,
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: rows,
        ),
      ),
    ),
  ),
);

/// How wide a list is on [preset]: the page inside its gutters.
double pageWidth(FormFactorPreset preset) =>
    preset.logicalSize.width -
    2 * NfTokens.forDevice(preset.device).spacing.gutter;

Finder partOf(int i, String part) => find.byKey(ValueKey('r$i.$part'));

/// The paragraph of [i]'s [part].
RenderParagraph words(WidgetTester tester, int i, String part) =>
    tester.renderObject(
      find.descendant(of: partOf(i, part), matching: find.byType(RichText)),
    );

void main() {
  group('two stops', () {
    testWidgets(
      'the end direction goes to the control and stays there, the start comes back, in both reading directions',
      (tester) async {
        for (final direction in TextDirection.values) {
          for (final preset in [tv, desktop]) {
            final (end, start) = direction == TextDirection.ltr
                ? ('R', 'L')
                : ('L', 'R');
            await pumpKit(
              tester,
              list([row(0, control: install())]),
              preset: preset,
              direction: direction,
            );
            expectFocus('r0');
            await press(tester, end);
            expectFocus('r0.control');
            await press(tester, end);
            expectFocus('r0.control');
            await press(tester, start);
            expectFocus('r0');
            // It stands where the direction says.
            final control = tester.getCenter(findStop('r0.control')).dx;
            final name = tester.getCenter(partOf(0, 'name')).dx;
            expect(control > name, direction == TextDirection.ltr);
          }
        }
      },
    );

    testWidgets(
      'the end direction goes on to what stands beside the list where the row says so, in both reading directions',
      (tester) async {
        for (final direction in TextDirection.values) {
          for (final leaves in [true, false]) {
            final (end, start) = direction == TextDirection.ltr
                ? ('R', 'L')
                : ('L', 'R');
            await pumpKit(
              tester,
              FocusGroup(
                id: 'halves',
                kind: FocusGroupKind.band,
                child: Row(
                  children: [
                    Expanded(
                      child: list([
                        row(0, control: install(), leavesAtEnd: leaves),
                        row(1, leavesAtEnd: leaves),
                      ]),
                    ),
                    Expanded(
                      child: FocusGroup(
                        id: 'beside',
                        kind: FocusGroupKind.list,
                        child: NfButton(
                          label: 'Beside',
                          stopId: 'beside.button',
                          onPressed: () {},
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              preset: desktop,
              direction: direction,
            );
            expectFocus('r0');
            await press(tester, end);
            expectFocus('r0.control');
            await press(tester, end);
            expectFocus(leaves ? 'beside.button' : 'r0.control');
            if (!leaves) continue;
            await press(tester, start);
            expectFocus('r0.control');
            // A row without a control goes there at once.
            await press(tester, 'D$end');
            expectFocus('beside.button');
          }
        }
      },
    );

    testWidgets(
      'a control that can\'t be used keeps its place, takes no press, and is no stop',
      (tester) async {
        for (final preset in [phone, tv, desktop]) {
          for (final label in [
            'Install',
            'A word that a row has no room for',
          ]) {
            var opened = 0;
            NfExtensionRow one({required bool on}) => row(
              0,
              onTap: () => opened++,
              control: NfExtensionControl(
                label: label,
                name: 'Install Nimbus',
                icon: NfIcons.download,
                onPressed: on ? () {} : null,
              ),
            );
            await pumpKit(tester, list([one(on: true)]), preset: preset);
            final place = tester.getRect(findStop('r0.control'));
            await pumpKit(tester, list([one(on: false)]), preset: preset);
            expect(tester.getRect(findStop('r0.control')), place);
            expect(stopNode('r0.control')!.canRequestFocus, isFalse);
            expectFocus('r0');
            await press(tester, 'R');
            expectFocus('r0');
            await tester.tapAt(place.center);
            await tester.pump();
            expect(opened, 0, reason: '${preset.name}, $label');
          }
        }
      },
    );

    testWidgets(
      'Up and Down stay in their column where the next row has a control, else go to the row',
      (tester) async {
        await pumpKit(
          tester,
          list([
            row(0, control: install()),
            row(1, control: installing),
            row(2),
            row(3, control: install()),
          ]),
          preset: tv,
        );
        Future<void> walk(String keys, List<String> stops) async {
          for (final (i, key) in keys.split('').indexed) {
            await press(tester, key);
            expectFocus(stops[i]);
          }
        }

        await walk('DDDUUU', ['r1', 'r2', 'r3', 'r2', 'r1', 'r0']);
        await walk('RDDD', ['r0.control', 'r1.control', 'r2', 'r3']);
        await walk('RUDUU', ['r3.control', 'r2', 'r3', 'r2', 'r1']);
        await walk('RUL', ['r1.control', 'r0.control', 'r0']);
      },
    );
  });

  group('work keeps the focus', () {
    /// Three rows, of which the middle one's control is [control]'s.
    Future<void> pumpRows(
      WidgetTester tester,
      ValueNotifier<NfExtensionControl?> control,
      FormFactorPreset preset,
    ) async {
      addTearDown(control.dispose);
      await pumpKit(
        tester,
        ValueListenableBuilder(
          valueListenable: control,
          builder: (_, control, _) => list([
            row(0, control: install()),
            row(1, control: control),
            row(2, control: install()),
          ]),
        ),
        preset: preset,
      );
    }

    testWidgets(
      'a button that becomes a spinner and a button again keeps it, and when the control goes its row takes it',
      (tester) async {
        var presses = 0;
        final control = ValueNotifier<NfExtensionControl?>(null);
        control.value = install(() {
          presses++;
          control.value = installing;
        });
        await pumpRows(tester, control, tv);
        // Down the controls' column, so the one before it is a neighbour's.
        await press(tester, 'RD');
        expectFocus('r1.control');
        await press(tester, 'O');
        expect(presses, 1);
        expectFocus('r1.control');
        expect(find.byType(NfSpinner), findsOneWidget);
        // A spinner takes no press.
        await press(tester, 'O');
        expect(presses, 1);
        control.value = install();
        await tester.pump();
        expectFocus('r1.control');
        expect(find.byType(NfSpinner), findsNothing);
        control.value = installing;
        await tester.pump();
        control.value = null;
        await tester.pump();
        expectFocus('r1');
        await tester.pump(const Duration(seconds: 1));
        expectFocus('r1');
      },
    );

    testWidgets(
      'its row takes it on a phone too, where no focus shows, and focus elsewhere never moves',
      (tester) async {
        final control = ValueNotifier<NfExtensionControl?>(install());
        await pumpRows(tester, control, phone);
        for (final stop in ['r0.control', 'r1.control']) {
          stopNode(stop)!.requestFocus();
          await tester.pump();
        }
        control.value = installing;
        await tester.pump();
        expectFocus('r1.control');
        control.value = null;
        await tester.pump();
        await tester.pump();
        expectFocus('r1');

        for (final stop in ['r2', 'r0.control']) {
          stopNode(stop)!.requestFocus();
          for (final next in [install(), installing, null]) {
            control.value = next;
            await tester.pump();
            await tester.pump();
            expectFocus(stop);
          }
        }
      },
    );

    testWidgets(
      'a control that goes under a dialog leaves the dialog its focus, and its row takes it as the dialog closes',
      (tester) async {
        final control = ValueNotifier<NfExtensionControl?>(install());
        await pumpRows(tester, control, tv);
        await press(tester, 'RD');
        expectFocus('r1.control');
        showNfDialog<void>(
          tester.element(findStop('r1')),
          builder: (_) => NfButton(
            label: 'OK',
            onPressed: () {},
            autofocus: true,
            stopId: 'ok',
          ),
        ).ignore();
        await tester.pumpAndSettle();
        expectFocus('ok');
        control.value = installing;
        await tester.pump();
        control.value = null;
        await tester.pumpAndSettle();
        expectFocus('ok');
        await press(tester, 'B');
        await tester.pumpAndSettle();
        expectFocus('r1');
        // One that comes back is reached as before.
        control.value = install();
        await tester.pumpAndSettle();
        expectFocus('r1');
        await press(tester, 'R');
        expectFocus('r1.control');
      },
    );
  });

  testWidgets(
    'a press opens the row and presses the control, and each way to ask for options asks on both',
    (tester) async {
      final calls = <String>[];
      void Function(Offset? at) options(String name) =>
          (at) => calls.add(at == null ? '$name key' : '$name pointer');
      Future<void> pump(FormFactorPreset preset, NfExtensionControl control) =>
          pumpKit(
            tester,
            list([
              row(
                0,
                control: control,
                onTap: () => calls.add('open'),
                onOptions: options('options'),
              ),
            ]),
            preset: preset,
          );
      Future<void> expectCalls(List<String> expected, String reason) async {
        await tester.pumpAndSettle();
        expect(calls, expected, reason: reason);
        calls.clear();
      }

      await pump(tv, install(() => calls.add('install')));
      for (final (stop, action) in [
        ('r0', 'open'),
        ('r0.control', 'install'),
      ]) {
        expectFocus(stop);
        await press(tester, 'O');
        await expectCalls([action], '$stop OK');
        await hold(tester, 'O', repeats: 1);
        await expectCalls(['options key'], '$stop OK held');
        await press(tester, 'M');
        await expectCalls(['options key'], '$stop Menu');
        await press(tester, 'R');
      }

      for (final control in [install(() => calls.add('install')), installing]) {
        final busy = control.label == null;
        await pump(desktop, control);
        for (final stop in ['r0', 'r0.control']) {
          final reason = '$stop${busy ? ' busy' : ''}';
          stopNode(stop)!.requestFocus();
          await tester.pump();
          await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
          await tester.sendKeyEvent(LogicalKeyboardKey.f10);
          await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
          await tester.pump();
          expect(calls, ['options key'], reason: '$reason Shift+F10');
          calls.clear();
          final at = tester.getCenter(findStop(stop));
          await tester.tapAt(
            at,
            buttons: kSecondaryMouseButton,
            kind: PointerDeviceKind.mouse,
          );
          await tester.pump();
          expect(calls, ['options pointer'], reason: '$reason right click');
          calls.clear();
        }
        await pump(phone, control);
        for (final stop in ['r0', 'r0.control']) {
          final reason = '$stop${busy ? ' busy' : ''}';
          final at = stop == 'r0'
              ? tester.getCenter(partOf(0, 'name'))
              : tester.getCenter(findStop(stop));
          await tester.longPressAt(at);
          await tester.pump();
          expect(calls, ['options pointer'], reason: '$reason long press');
          calls.clear();
          await tester.tapAt(at);
          await tester.pump(const Duration(seconds: 1));
          expect(calls, [
            if (stop == 'r0') 'open' else if (!busy) 'install',
          ], reason: '$reason tap');
          calls.clear();
        }
      }
    },
  );

  group('height', () {
    testWidgets(
      'a row is as high as extentOf says, whatever it holds, in every window and at every text size',
      (tester) async {
        for (final preset in [phone, tablet, desktop, tv]) {
          for (final scale in [1.0, 1.3, 2.0]) {
            for (final badges in [0, 1, 3]) {
              for (final notes in [0, 1, 2]) {
                for (final control in [null, install()]) {
                  final tile = notes != 1;
                  final reason =
                      '${preset.name} $scale $badges $notes ${control?.name}';
                  await pumpKit(
                    tester,
                    list([
                      for (final (i, place) in NfRowPlace.values.indexed)
                        row(
                          i,
                          place: place,
                          monogram: tile ? 'N' : null,
                          badges: [
                            for (var b = 0; b < badges; b++)
                              const NfExtensionBadge('Beta'),
                          ],
                          note: notes == 0
                              ? null
                              : NfExtensionLine(
                                  'Films ' * 40,
                                  lines: notes,
                                  tone: NfExtensionTone.failed,
                                ),
                          control: control,
                        ),
                    ], width: pageWidth(preset)),
                    preset: preset,
                    textScale: scale,
                  );
                  expect(tester.takeException(), isNull, reason: reason);
                  final context = tester.element(findStop('r0'));
                  final rows = find.byType(NfExtensionRow);
                  for (final (i, place) in NfRowPlace.values.indexed) {
                    expect(
                      tester.getSize(rows.at(i)).height,
                      NfExtensionRow.extentOf(
                        tokens: NfTokens.forDevice(preset.device),
                        scaler: MediaQuery.textScalerOf(context),
                        window: FormFactor.of(context).window,
                        place: place,
                        tile: tile,
                        badges: badges,
                        noteLines: notes,
                        control: control != null,
                      ),
                      reason: '$reason ${place.name}',
                    );
                  }
                }
              }
            }
          }
        }
      },
    );

    testWidgets(
      'a line or a note without a text keeps its room: the words stand in the middle, and neither the tile nor the control moves',
      (tester) async {
        const line = NfExtensionLine('Nimbus Official');
        const note = NfExtensionLine('Installed');
        const none = NfExtensionLine('');
        for (final preset in [phone, tablet, desktop, tv]) {
          Future<({double row, double tile, double control, double words})> at(
            NfExtensionLine line,
            NfExtensionLine note,
          ) async {
            await pumpKit(
              tester,
              list([row(0, line: line, note: note, control: install())]),
              preset: preset,
            );
            final box = tester.getRect(find.byType(NfExtensionRow));
            final last = switch ((line.text, note.text)) {
              (_, != '') => partOf(0, 'note'),
              (!= '', _) => partOf(0, 'line'),
              _ => partOf(0, 'name'),
            };
            final words =
                (tester.getRect(partOf(0, 'name')).top +
                    tester.getRect(last).bottom) /
                2;
            double middle(Finder one) => tester.getRect(one).center.dy;
            return (
              row: box.height,
              tile: middle(partOf(0, 'tile')) - box.top,
              control: middle(find.byType(NfButton)) - box.top,
              words: words - box.top,
            );
          }

          final full = await at(line, note);
          for (final (line, note) in [
            (line, none),
            (none, note),
            (none, none),
          ]) {
            final low = await at(line, note);
            expect(low.row, full.row, reason: preset.name);
            expect(low.tile, full.tile, reason: preset.name);
            expect(low.control, full.control, reason: preset.name);
            expect(low.words, moreOrLessEquals(full.words, epsilon: 1));
            expect(tester.takeException(), isNull);
          }
        }
      },
    );

    test(
      'of two and of three lines at 100 %: 72 and 92, on a desktop 64 and 84, '
      'and on a TV what the lines need',
      () {
        double extent(FormFactorPreset preset, int notes) {
          final tokens = NfTokens.forDevice(preset.device);
          return NfExtensionRow.extentOf(
                tokens: tokens,
                scaler: TextScaler.noScaling,
                window: preset == phone
                    ? WindowClass.compact
                    : WindowClass.expanded,
                place: NfRowPlace.middle,
                noteLines: notes,
                control: true,
              ) -
              (preset == tv ? 0 : tokens.sizes.hairline);
        }

        for (final (preset, two, three) in [
          (phone, 72, 92),
          (tablet, 72, 92),
          (desktop, 64, 84),
          (tv, 57.5, 73),
        ]) {
          expect(extent(preset, 0), two, reason: preset.name);
          expect(extent(preset, 1), three, reason: preset.name);
        }
      },
    );

    testWidgets(
      'a sentence of two lines is read whole beside its button on a small phone, and a name on a small tablet at 200 %',
      (tester) async {
        final verify = NfExtensionControl(
          label: 'Verify',
          name: 'Verify Nimbus',
          icon: NfIcons.refresh,
          onPressed: () {},
        );
        for (final (host, scales) in [
          ('nimbus.example', [1.0, 1.15, 1.3, 1.45, 1.5, 2.0]),
          ('mirror-of-nimbus-official.test', [1.0]),
        ]) {
          for (final scale in scales) {
            await pumpKit(
              tester,
              list([
                row(
                  0,
                  control: verify,
                  note: NfExtensionLine('$host needs a quick check', lines: 2),
                ),
              ], width: 320),
              textScale: scale,
            );
            expect(find.text('Verify'), findsOneWidget, reason: '$scale');
            expect(
              words(tester, 0, 'note').didExceedMaxLines,
              isFalse,
              reason: '$host at $scale',
            );
          }
        }

        await pumpKit(
          tester,
          list([
            row(
              0,
              control: verify,
              badges: const [NfExtensionBadge('Beta'), NfExtensionBadge('New')],
            ),
          ], width: 552),
          preset: tablet,
          textScale: 2,
        );
        expect(words(tester, 0, 'name').didExceedMaxLines, isFalse);
      },
    );

    testWidgets(
      'at 200 % on a phone a long name keeps its size where only its version has no room, and else is set smaller, not under the lines below it, before it is cut',
      (tester) async {
        // The size of the lines below the name, against the name's own.
        const least = 2 * 12 / 15;
        for (final (name, width, scale, drawn, whole) in [
          ('Nimbus', 288.0, 2.0, 2.0, true),
          ('Nimbus Documentaries', 288.0, 1.0, 1.0, true),
          ('Nimbus Documentaries', 332.0, 2.0, 2.0, true),
          (
            'Nimbus Documentaries',
            288.0,
            2.0,
            inExclusiveRange(least, 2),
            true,
          ),
          // With its dots it fills the second line to the last half dp.
          (
            'Documentaries World Archive',
            288.0,
            2.0,
            inExclusiveRange(least, 2),
            true,
          ),
          // Its one word asks for less.
          (
            'Internationalization',
            288.0,
            2.0,
            inExclusiveRange(1, least),
            true,
          ),
          ('Nimbus Documentaries ' * 6, 328.0, 2.0, least, false),
        ]) {
          for (final version in [null, 'v1.0.0', 'v2026.12.25-nightly']) {
            await pumpKit(
              tester,
              list([
                NfExtensionRow(
                  name: name,
                  version: version,
                  monogram: 'N',
                  line: const NfExtensionLine('Movies'),
                  onTap: () {},
                  stopId: 'r0',
                ),
              ], width: width),
              textScale: scale,
            );
            final text = words(tester, 0, 'name');
            final its = '$name $version in $width at $scale';
            expect(
              text.textScaler.scale(15) / 15,
              drawn is double ? closeTo(drawn, .001) : drawn,
              reason: its,
            );
            if (!whole) {
              expect(text.didExceedMaxLines, isTrue, reason: its);
              continue;
            }
            // Each word on one line, to its last letter.
            for (final word in name.split(' ')) {
              final start = name.indexOf(word);
              for (final part in [
                TextSelection(
                  baseOffset: start,
                  extentOffset: start + word.length,
                ),
                TextSelection(
                  baseOffset: start + word.length - 1,
                  extentOffset: start + word.length,
                ),
              ]) {
                expect(
                  text.getBoxesForSelection(part),
                  hasLength(1),
                  reason: '$word in $its',
                );
              }
            }
          }
        }
      },
    );

    testWidgets(
      'Hindi and Kannada at 100, 130 and 200 %: nothing overflows, no letter is cut at its head or foot, and only the version, the line and the description lose words',
      (tester) async {
        // The tests' fonts lack these letters, and draw each sign of a word a
        // whole em wide, about twice what a phone's fonts make of it. The words
        // are as long as that makes the English ones' translations.
        for (final (name, badges, line, state, retry) in [
          (
            'निंबस',
            ['बंद', 'नया'],
            'निंबस ऑफ़िशियल · फ़िल्में, सीरीज़ · हिन्दी, अंग्रेज़ी · मीरा · 48 KB',
            'nimbus.example को जाँच चाहिए',
            'फिर कोशिश करें',
          ),
          (
            'ನಿಂಬಸ್',
            ['ಆಫ್', 'ಹೊಸ'],
            'ನಿಂಬಸ್ ಅಫಿಶಿಯಲ್ · ಚಿತ್ರಗಳು, ಸರಣಿಗಳು · ಕನ್ನಡ, ಇಂಗ್ಲಿಷ್ · ಮೀರಾ · 48 KB',
            'nimbus.example ಗೆ ಪರಿಶೀಲನೆ ಬೇಕು',
            'ಮತ್ತೆ ಪ್ರಯತ್ನಿಸಿ',
          ),
        ]) {
          for (final preset in [phone, tablet, desktop, tv]) {
            for (final scale in [1.0, 1.3, 2.0]) {
              for (final direction in TextDirection.values) {
                final reason = '$name ${preset.name} $scale ${direction.name}';
                await pumpKit(
                  tester,
                  list([
                    NfExtensionRow(
                      name: name,
                      version: '3.2.0',
                      badges: [for (final b in badges) NfExtensionBadge(b)],
                      monogram: 'नि',
                      line: NfExtensionLine(line),
                      note: NfExtensionLine(
                        state,
                        lines: 2,
                        tone: NfExtensionTone.waiting,
                      ),
                      control: NfExtensionControl(
                        label: retry,
                        name: '$retry $name',
                        icon: NfIcons.refresh,
                        onPressed: () {},
                      ),
                      onTap: () {},
                      stopId: 'r0',
                    ),
                  ], width: pageWidth(preset)),
                  preset: preset,
                  direction: direction,
                  textScale: scale,
                );
                expect(tester.takeException(), isNull, reason: reason);
                final paragraphs = tester
                    .renderObjectList<RenderParagraph>(
                      find.descendant(
                        of: find.byType(NfExtensionRow),
                        matching: find.byType(RichText),
                      ),
                    )
                    .toList();
                for (final p in paragraphs) {
                  final text = p.text.toPlainText();
                  final its = '$reason "$text"';
                  if (text == '$name  3.2.0') {
                    // Its version may go, its last letter may not: the letter
                    // with its signs, for a sign alone has no box.
                    final last = TextSelection(
                      baseOffset: name.length - name.characters.last.length,
                      extentOffset: name.length,
                    );
                    expect(
                      p.getBoxesForSelection(last),
                      isNotEmpty,
                      reason: its,
                    );
                  } else if (text != line) {
                    expect(p.didExceedMaxLines, isFalse, reason: its);
                  }
                  expect(
                    p
                        .getDryLayout(
                          BoxConstraints(maxWidth: p.constraints.maxWidth),
                        )
                        .height,
                    lessThanOrEqualTo(p.size.height),
                    reason: its,
                  );
                }
                // The text keeps clear of the control.
                final control = tester.getRect(
                  find.descendant(
                    of: findStop('r0.control'),
                    matching: find.byKey(const ValueKey('nf.surface')),
                  ),
                );
                for (final part in ['name', 'line', 'note']) {
                  expect(
                    tester.getRect(partOf(0, part)).overlaps(control),
                    isFalse,
                    reason: '$reason $part',
                  );
                }
              }
            }
          }
        }
      },
    );

    testWidgets(
      'a word that would leave the text no room gives way to a disc with its glyph, still called by its name',
      (tester) async {
        for (final (width, labelled) in [(372.0, true), (230.0, false)]) {
          await pumpKit(
            tester,
            list([row(0, control: install())], width: width),
          );
          expect(
            find.text('Install'),
            labelled ? findsOneWidget : findsNothing,
            reason: '$width',
          );
          expect(find.byIcon(NfIcons.download), findsOneWidget);
          expect(find.bySemanticsLabel('Install Nimbus'), findsOneWidget);
        }
      },
    );
  });

  testWidgets(
    'the badges stand beside the name; in a compact window under it, two to a line, when there are several or a control',
    (tester) async {
      const beta = NfExtensionBadge('Beta'), fresh = NfExtensionBadge('New');
      for (final (preset, badges, control, under) in [
        (desktop, [beta, fresh, beta], install(), false),
        (phone, [beta], null, false),
        (phone, [beta], install(), true),
        (phone, [beta, fresh, beta], null, true),
      ]) {
        await pumpKit(
          tester,
          list([
            row(0, badges: badges, control: control),
          ], width: pageWidth(preset)),
          preset: preset,
        );
        final name = tester.getRect(partOf(0, 'name'));
        final drawn = [
          for (final e in find.byType(NfBadge).evaluate())
            tester.getRect(find.byWidget(e.widget)),
        ];
        final reason = '${preset.name} ${badges.length} $control';
        if (under) {
          expect(drawn.first.top, greaterThan(name.bottom), reason: reason);
          expect(drawn.first.left, name.left, reason: reason);
        } else {
          for (final badge in drawn) {
            expect(badge.center.dy, name.center.dy, reason: reason);
            expect(badge.left, greaterThan(name.left), reason: reason);
          }
        }
        if (drawn.length == 3) {
          expect(
            [for (final badge in drawn) badge.top == drawn.first.top],
            [true, true, !under],
            reason: reason,
          );
        }
      }
    },
  );

  group('a screen reader', () {
    testWidgets(
      'hears the row as one button with its lines and the control as another; a dimmed row is pressed and read as any other',
      (tester) async {
        final handle = tester.ensureSemantics();
        for (final dimmed in [false, true]) {
          await pumpKit(
            tester,
            list([
              NfExtensionRow(
                name: 'Nimbus',
                version: '3.2.0',
                badges: const [NfExtensionBadge('Down')],
                monogram: 'N',
                picture: Semantics(label: 'logo', child: const SizedBox()),
                line: const NfExtensionLine('Nimbus Official'),
                note: const NfExtensionLine('Off'),
                count: '2 new',
                chevron: true,
                control: install(),
                dimmed: dimmed,
                onTap: () {},
                onOptions: (_) {},
                stopId: 'r0',
              ),
            ]),
          );
          final buttons = find.byType(NfInteractive);
          expect(buttons, findsNWidgets(2));
          expect(
            tester.getSemantics(buttons.first),
            isSemantics(
              label: 'Nimbus  3.2.0\nDown\nNimbus Official\nOff\n2 new',
              isButton: true,
              hasEnabledState: true,
              isEnabled: true,
              hasTapAction: true,
              hasLongPressAction: true,
            ),
          );
          expect(
            tester.getSemantics(buttons.last),
            isSemantics(
              label: 'Install Nimbus',
              isButton: true,
              hasEnabledState: true,
              isEnabled: true,
              hasTapAction: true,
              hasLongPressAction: true,
            ),
          );
        }
        handle.dispose();
      },
    );

    testWidgets('is told of a line that is live, and of no other', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      for (final live in [false, true]) {
        await pumpKit(
          tester,
          list([row(0, note: NfExtensionLine('Installing', live: live))]),
        );
        expect(
          tester
              .getSemantics(find.byType(NfInteractive).first)
              .flagsCollection
              .isLiveRegion,
          live,
        );
        expect(
          tester
              .getSemantics(find.byType(NfInteractive).first)
              .flagsCollection
              .isEnabled,
          Tristate.isTrue,
        );
      }
      handle.dispose();
    });
  });

  group('look', () {
    testWidgets('a symbol on the tile turns dark with the row on a TV', (
      tester,
    ) async {
      await pumpKit(
        tester,
        list([
          for (var i = 0; i < 2; i++) row(i, picture: const Icon(NfIcons.add)),
        ]),
        preset: tv,
      );
      await tester.pumpAndSettle();
      const colors = NfColors();
      Color? ink(int i) => IconTheme.of(
        tester.element(
          find.descendant(of: partOf(i, 'tile'), matching: find.byType(Icon)),
        ),
      ).color;
      expect([ink(0), ink(1)], [colors.onWhite1, colors.text1]);
      await press(tester, 'D');
      await tester.pumpAndSettle();
      expect([ink(0), ink(1)], [colors.text1, colors.onWhite1]);
    });

    testWidgets(
      'on a TV focus fills the row white with everything on it turned, and focus on its control leaves the row a step lighter',
      (tester) async {
        await pumpKit(
          tester,
          list([
            row(
              0,
              badges: const [
                NfExtensionBadge('Down', tone: NfBadgeTone.danger),
              ],
              note: const NfExtensionLine(
                'Update to v12 failed',
                tone: NfExtensionTone.failed,
              ),
              control: install(),
            ),
            row(1),
          ]),
          preset: tv,
        );
        await tester.pumpAndSettle();
        const colors = NfColors();
        Color? fill(int i) =>
            (tester.widget<DecoratedBox>(partOf(i, 'fill')).decoration
                    as BoxDecoration)
                .color;
        Color? ink(String part) => words(tester, 0, part).text.style!.color;
        NfBadge badge() => tester.widget(find.byType(NfBadge));

        expect(fill(0), colors.text1);
        expect(fill(1), colors.surface1);
        expect(ink('name'), colors.onWhite1);
        expect(ink('line'), colors.onWhite2);
        expect(ink('note'), colors.dangerOnWhite);
        expect(badge().onWhite, isTrue);
        expect(
          surfaceColor(tester, findStop('r0.control')),
          colors.veilOnWhite,
        );

        await press(tester, 'R');
        await tester.pumpAndSettle();
        expect(fill(0), colors.surface3);
        expect(ink('name'), colors.text1);
        expect(ink('note'), colors.dangerText);
        expect(badge().onWhite, isFalse);
        expect(surfaceColor(tester, findStop('r0.control')), colors.text1);

        await press(tester, 'D');
        await tester.pumpAndSettle();
        expect([fill(0), fill(1)], [colors.surface1, colors.text1]);
      },
    );

    testWidgets(
      'a line says by its colour what it is, only the tile of an extension that is off shows at 60 %, and a row whose menu is open is tinted',
      (tester) async {
        const colors = NfColors();
        for (final (tone, color) in [
          (NfExtensionTone.quiet, colors.text2),
          (NfExtensionTone.work, colors.accent),
          (NfExtensionTone.waiting, colors.text1),
          (NfExtensionTone.failed, colors.dangerText),
        ]) {
          for (final dimmed in [false, true]) {
            await pumpKit(
              tester,
              list([
                row(
                  0,
                  badges: const [NfExtensionBadge('Beta')],
                  note: NfExtensionLine('Off', tone: tone),
                  dimmed: dimmed,
                  open: dimmed,
                ),
              ]),
            );
            expect(
              words(tester, 0, 'note').text.style!.color,
              dimmed && tone == NfExtensionTone.quiet ? colors.text3 : color,
            );
            Finder fades(Finder part) => find.descendant(
              of: find.byType(NfExtensionRow),
              matching: find.ancestor(
                of: part,
                matching: find.byType(FadeTransition),
              ),
            );
            expect(
              tester
                  .widget<FadeTransition>(fades(partOf(0, 'tile')))
                  .opacity
                  .value,
              dimmed ? .6 : 1.0,
            );
            expect(fades(find.byType(NfBadge)), findsNothing);
            final tint =
                tester.widget<DecoratedBox>(partOf(0, 'tint')).decoration
                    as BoxDecoration;
            expect(tint.color, dimmed ? colors.accentTint : null);
          }
        }
      },
    );

    testWidgets(
      'every word of an extension that is off has a contrast of 4.5:1, on a TV with the focus too, and its name is never the quietest',
      (tester) async {
        const colors = NfColors();
        for (final preset in [phone, tv]) {
          await pumpKit(
            tester,
            list([
              for (var i = 0; i < 2; i++)
                row(i, note: const NfExtensionLine('Off'), dimmed: true),
            ]),
            preset: preset,
          );
          await tester.pumpAndSettle();
          for (final (i, ground) in [
            (0, preset == tv ? colors.text1 : colors.surface1),
            (1, colors.surface1),
          ]) {
            final name = words(tester, i, 'name').text as TextSpan;
            final inks = [
              name.style!.color!,
              // Its version, after it.
              (name.children!.single as TextSpan)
                  .children!
                  .single
                  .style!
                  .color!,
              for (final part in ['line', 'note'])
                words(tester, i, part).text.style!.color!,
            ];
            for (final ink in inks) {
              expect(contrastRatio(ink, ground), greaterThanOrEqualTo(4.5));
              expect(
                contrastRatio(ink, ground),
                lessThanOrEqualTo(contrastRatio(inks.first, ground)),
              );
            }
          }
        }
      },
    );

    testWidgets(
      'the tile holds the picture it is given, else the letter, which keeps its size at 200 %; a repository has neither',
      (tester) async {
        for (final (preset, side) in [
          (phone, 44.0),
          (tablet, 44.0),
          (desktop, 40.0),
          (tv, 33.0),
        ]) {
          await pumpKit(
            tester,
            list([
              row(0, picture: const Placeholder()),
              row(1),
              row(2, monogram: null),
            ]),
            preset: preset,
            textScale: 2,
          );
          expect(tester.getSize(partOf(0, 'tile')), Size.square(side));
          expect(find.byType(Placeholder), findsOneWidget);
          expect(tester.getSize(find.byType(Placeholder)), Size.square(side));
          expect(find.text('N'), findsOneWidget);
          expect(
            tester.renderObject<RenderParagraph>(find.text('N')).textScaler,
            TextScaler.noScaling,
          );
          expect(partOf(2, 'tile'), findsNothing);
          expect(
            tester.getTopLeft(partOf(2, 'name')).dx,
            tester.getTopLeft(partOf(1, 'tile')).dx,
          );
        }
      },
    );
  });

  group('a switch', () {
    NfExtensionControl toggle(bool value, [ValueChanged<bool>? onChanged]) =>
        NfExtensionControl.toggle(
          name: 'Nimbus',
          value: value,
          onChanged: onChanged,
        );
    NfSwitch drawn(WidgetTester tester) => tester.widget(find.byType(NfSwitch));

    testWidgets(
      'a press asks for the other value and opens nothing, and the switch moves once it is given that',
      (tester) async {
        for (final preset in [phone, desktop, tv]) {
          final asked = <bool>[];
          var opened = 0;
          final value = ValueNotifier(false);
          addTearDown(value.dispose);
          await pumpKit(
            tester,
            ValueListenableBuilder(
              valueListenable: value,
              builder: (_, value, _) => list([
                row(
                  0,
                  control: toggle(value, asked.add),
                  onTap: () => opened++,
                ),
              ]),
            ),
            preset: preset,
          );
          Future<void> flip() async {
            if (preset == phone) {
              await tester.tap(findStop('r0.control'));
              await tester.pumpAndSettle();
            } else {
              if (asked.isEmpty) await press(tester, 'R');
              expectFocus('r0.control');
              await press(tester, 'O');
            }
          }

          await flip();
          expect(asked, [true], reason: preset.name);
          expect(drawn(tester).value, isFalse);
          value.value = true;
          await tester.pumpAndSettle();
          expect(drawn(tester).value, isTrue);
          await flip();
          expect(asked, [true, false], reason: preset.name);
          expect(opened, 0);
        }
      },
    );

    testWidgets('it is read by its name as on or off, and never as a button', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      for (final (value, on) in [(true, true), (false, true), (true, false)]) {
        await pumpKit(
          tester,
          list([row(0, control: toggle(value, on ? (_) {} : null))]),
        );
        final data = tester
            .getSemantics(findStop('r0.control'))
            .getSemanticsData();
        expect(data.label, 'Nimbus');
        final flags = data.flagsCollection;
        expect(flags.isToggled, value ? Tristate.isTrue : Tristate.isFalse);
        expect(flags.isEnabled, on ? Tristate.isTrue : Tristate.isFalse);
        expect(flags.isButton, isFalse);
      }
      handle.dispose();
    });

    testWidgets(
      'one that can\'t be used keeps its place, is dimmed, takes no press, and is no stop',
      (tester) async {
        for (final preset in [phone, tv, desktop]) {
          var opened = 0;
          Future<void> pump(ValueChanged<bool>? onChanged) => pumpKit(
            tester,
            list([
              row(0, control: toggle(true, onChanged), onTap: () => opened++),
            ]),
            preset: preset,
          );
          await pump((_) {});
          final place = tester.getRect(findStop('r0.control'));
          expect(drawn(tester).enabled, isTrue);
          await pump(null);
          expect(tester.getRect(findStop('r0.control')), place);
          expect(drawn(tester).enabled, isFalse);
          expect(stopNode('r0.control')!.canRequestFocus, isFalse);
          await press(tester, 'R');
          expectFocus('r0');
          await tester.tapAt(place.center);
          await tester.pump();
          expect(opened, 0, reason: preset.name);
        }
      },
    );

    testWidgets(
      'it stands at the end of the row in both reading directions, beside a sentence of two lines too, with room for a finger',
      (tester) async {
        for (final direction in TextDirection.values) {
          for (final preset in [phone, tablet, desktop, tv]) {
            for (final scale in [1.0, 1.3, 2.0]) {
              for (final notes in [1, 2]) {
                final reason =
                    '${direction.name} ${preset.name} $scale $notes lines';
                await pumpKit(
                  tester,
                  list([
                    row(
                      0,
                      control: toggle(true, (_) {}),
                      note: NfExtensionLine('Films ' * 40, lines: notes),
                    ),
                  ], width: pageWidth(preset)),
                  preset: preset,
                  direction: direction,
                  textScale: scale,
                );
                expect(tester.takeException(), isNull, reason: reason);
                final context = tester.element(findStop('r0'));
                expect(
                  tester.getSize(find.byType(NfExtensionRow)).height,
                  NfExtensionRow.extentOf(
                    tokens: NfTokens.forDevice(preset.device),
                    scaler: MediaQuery.textScalerOf(context),
                    window: FormFactor.of(context).window,
                    place: NfRowPlace.only,
                    noteLines: notes,
                    control: true,
                    toggle: true,
                  ),
                  reason: reason,
                );
                final at = tester.getRect(findStop('r0.control'));
                final note = tester.getRect(partOf(0, 'note'));
                final track = tester.getRect(find.byType(NfSwitch));
                if (preset == phone && scale == 2) {
                  expect(track.top, greaterThan(note.bottom), reason: reason);
                } else {
                  expect(
                    direction == TextDirection.ltr
                        ? track.left >= note.right
                        : track.right <= note.left,
                    isTrue,
                    reason: reason,
                  );
                }
                final most = NfTokens.forDevice(preset.device)
                    .sizes
                    .touchTarget;
                expect(at.height, greaterThanOrEqualTo(most), reason: reason);
                expect(at.width, greaterThanOrEqualTo(most), reason: reason);
              }
            }
          }
        }
      },
    );

    testWidgets(
      'on a TV it is dark on the white of its row, and in a white box of its own when it has the focus',
      (tester) async {
        await pumpKit(
          tester,
          list([row(0, control: toggle(true, (_) {}))]),
          preset: tv,
        );
        Color? box() =>
            (tester.widget<DecoratedBox>(partOf(0, 'switch')).decoration
                    as ShapeDecoration)
                .color;
        expectFocus('r0');
        expect(drawn(tester).onWhite, isTrue);
        expect(box(), isNull);
        await press(tester, 'R');
        expectFocus('r0.control');
        expect(drawn(tester).onWhite, isTrue);
        expect(box(), const NfColors().text1);
      },
    );

    testWidgets('it keeps the focus as it turns into a spinner and back', (
      tester,
    ) async {
      final control = ValueNotifier<NfExtensionControl?>(toggle(true, (_) {}));
      addTearDown(control.dispose);
      await pumpKit(
        tester,
        ValueListenableBuilder(
          valueListenable: control,
          builder: (_, control, _) => list([row(0, control: control)]),
        ),
        preset: tv,
      );
      await press(tester, 'R');
      for (final next in [
        installing,
        toggle(false, (_) {}),
        install(),
        toggle(true, (_) {}),
      ]) {
        control.value = next;
        await tester.pump();
        expectFocus('r0.control');
      }
      control.value = null;
      await tester.pump();
      expectFocus('r0');
    });
  });

  group('a grip', () {
    NfExtensionHandle grip([List<Offset>? taken]) =>
        NfExtensionHandle(onTake: (event) => taken?.add(event.position));

    testWidgets(
      'stands at the start of the row in both reading directions, with room for a finger, and tells of the pointer that comes down on it alone',
      (tester) async {
        for (final direction in TextDirection.values) {
          for (final preset in [phone, desktop]) {
            for (final scale in [1.0, 2.0]) {
              final taken = <Offset>[];
              var opened = 0, asked = 0;
              Widget at({required bool withGrip}) => list([
                row(
                  0,
                  control: install(),
                  note: const NfExtensionLine('Answered 2 h ago'),
                  onTap: () => opened++,
                  onOptions: (_) => asked++,
                  handle: withGrip ? grip(taken) : null,
                ),
              ]);
              final why = '${preset.name} ${direction.name} $scale';
              await pumpKit(
                tester,
                at(withGrip: false),
                preset: preset,
                direction: direction,
                textScale: scale,
              );
              final height = tester.getSize(partOf(0, 'fill')).height;
              await pumpKit(
                tester,
                at(withGrip: true),
                preset: preset,
                direction: direction,
                textScale: scale,
              );
              expect(tester.takeException(), isNull, reason: why);
              expect(
                tester.getSize(partOf(0, 'fill')).height,
                height,
                reason: why,
              );
              final box = tester.getRect(partOf(0, 'handle'));
              final tile = tester.getRect(partOf(0, 'tile'));
              final glyph = tester.getRect(find.byIcon(NfIcons.dragHandle));
              final isLtr = direction == TextDirection.ltr;
              expect(
                isLtr ? glyph.right < tile.left : glyph.left > tile.right,
                isTrue,
                reason: why,
              );
              expect(box.width, greaterThanOrEqualTo(48), reason: why);
              expect(box.height, greaterThanOrEqualTo(48), reason: why);

              await tester.tapAt(glyph.center);
              await tester.longPressAt(glyph.center);
              await tester.tapAt(
                glyph.center,
                buttons: kSecondaryMouseButton,
                kind: PointerDeviceKind.mouse,
              );
              await tester.pump(const Duration(seconds: 1));
              expect(taken, List.filled(3, glyph.center), reason: why);
              expect((opened, asked), (0, 0), reason: why);
              await tester.tap(partOf(0, 'name'));
              expect((opened, taken.length), (1, 3), reason: why);
            }
          }
        }
      },
    );

    testWidgets('a TV has none', (tester) async {
      await pumpKit(tester, list([row(0, handle: grip())]), preset: tv);
      expect(partOf(0, 'handle'), findsNothing);
      expect(find.byIcon(NfIcons.dragHandle), findsNothing);
      final tile = tester.getRect(partOf(0, 'tile'));
      await pumpKit(tester, list([row(0)]), preset: tv);
      expect(tester.getRect(partOf(0, 'tile')), tile);
    });

    testWidgets(
      'one that has no other place has no grip, and its tile stands under the others',
      (tester) async {
        await pumpKit(
          tester,
          list([
            row(0, handle: grip()),
            row(1, handle: const NfExtensionHandle(onTake: null)),
          ]),
        );
        expect(partOf(0, 'handle'), findsOneWidget);
        expect(partOf(1, 'handle'), findsNothing);
        expect(find.byIcon(NfIcons.dragHandle), findsOneWidget);
        expect(
          tester.getRect(partOf(1, 'tile')).left,
          tester.getRect(partOf(0, 'tile')).left,
        );
      },
    );

    testWidgets(
      'it is no stop and says nothing to a screen reader, and the focus stays as it comes, as the row is taken and as it goes',
      (tester) async {
        final semantics = tester.ensureSemantics();
        final handle = ValueNotifier<NfExtensionHandle?>(null);
        addTearDown(handle.dispose);
        await pumpKit(
          tester,
          ValueListenableBuilder(
            valueListenable: handle,
            builder: (_, handle, _) =>
                list([row(0, control: install(), handle: handle)]),
          ),
          preset: desktop,
        );
        await press(tester, 'R');
        final stops = find.byType(FocusStop).evaluate().length;
        final says = tester.getSemantics(partOf(0, 'name')).label;
        for (final now in [
          grip(),
          NfExtensionHandle(onTake: (_) {}, isTaken: true),
          grip(),
          null,
        ]) {
          handle.value = now;
          await tester.pump();
          expectFocus('r0.control');
          expect(find.byType(FocusStop).evaluate(), hasLength(stops));
          expect(tester.getSemantics(partOf(0, 'name')).label, says);
        }
        semantics.dispose();
      },
    );

    testWidgets(
      'a row that is taken leaves its part of the card empty, and one on its way is drawn beside its place, with no row built for it',
      (tester) async {
        var painted = 0;
        final slide = ValueNotifier<double>(0);
        addTearDown(slide.dispose);
        Widget at({required bool isTaken}) => list([
          row(
            0,
            picture: CustomPaint(painter: _Counter(() => painted++)),
            handle: NfExtensionHandle(
              onTake: (_) {},
              isTaken: isTaken,
              slide: slide,
            ),
          ),
        ]);
        await pumpKit(tester, at(isTaken: true));
        final card = tester.getRect(partOf(0, 'fill'));
        expect(painted, 0);
        await pumpKit(tester, at(isTaken: false));
        expect(painted, 1);
        expect(tester.getRect(partOf(0, 'fill')), card);

        final name = tester.getRect(partOf(0, 'name'));
        final built = tester.widget(partOf(0, 'name'));
        for (final by in [40.0, -12.5, 0.0]) {
          slide.value = by;
          await tester.pump();
          expect(tester.getRect(partOf(0, 'name')), name.translate(0, by));
          expect(tester.getRect(partOf(0, 'fill')), card);
          expect(tester.widget(partOf(0, 'name')), same(built));
        }
      },
    );
  });

  group('a switch after a button', () {
    NfExtensionControl toggle([ValueChanged<bool>? onChanged]) =>
        NfExtensionControl.toggle(
          name: 'Nimbus',
          value: true,
          onChanged: onChanged ?? (_) {},
        );
    NfExtensionControl update([VoidCallback? onPressed]) => NfExtensionControl(
      label: 'Update',
      name: 'Update Nimbus',
      icon: NfIcons.download,
      onPressed: onPressed ?? () {},
      asks: true,
    );

    testWidgets(
      'the end direction goes to the button and then to the switch, the start comes back, and each does its own',
      (tester) async {
        for (final direction in TextDirection.values) {
          for (final preset in [tv, desktop]) {
            final (end, start) = direction == TextDirection.ltr
                ? ('R', 'L')
                : ('L', 'R');
            final done = <String>[];
            await pumpKit(
              tester,
              list([
                row(
                  0,
                  control: update(() => done.add('update')),
                  toggle: toggle((on) => done.add('$on')),
                  onTap: () => done.add('open'),
                ),
              ]),
              preset: preset,
              direction: direction,
            );
            expectFocus('r0');
            await press(tester, end);
            expectFocus('r0.control');
            await press(tester, 'O');
            await press(tester, end);
            expectFocus('r0.toggle');
            await press(tester, 'O');
            await press(tester, end);
            expectFocus('r0.toggle');
            await press(tester, start);
            expectFocus('r0.control');
            await press(tester, start);
            expectFocus('r0');
            expect(done, ['update', 'false'], reason: preset.name);
          }
        }
      },
    );

    testWidgets(
      'up and down stay on the switch, whatever stands before it in the next row, and go to the button of a row that has none',
      (tester) async {
        await pumpKit(
          tester,
          list([
            row(0, toggle: toggle()),
            row(1, control: update(), toggle: toggle()),
            row(2, control: install()),
          ]),
          preset: tv,
        );
        await press(tester, 'R');
        expectFocus('r0.toggle');
        await press(tester, 'D');
        expectFocus('r1.toggle');
        await press(tester, 'D');
        expectFocus('r2.control');
        await press(tester, 'U');
        expectFocus('r1.control');
      },
    );

    testWidgets(
      'a button that ends in a switch hands its focus to the row, so that a second press switches nothing',
      (tester) async {
        final at = ValueNotifier<(NfExtensionControl?, bool)>((
          install(),
          false,
        ));
        addTearDown(at.dispose);
        var changes = 0;
        await pumpKit(
          tester,
          ValueListenableBuilder(
            valueListenable: at,
            builder: (_, at, _) => list([
              row(
                0,
                control: at.$1,
                toggle: at.$2 ? toggle((_) => changes++) : null,
              ),
            ]),
          ),
          preset: tv,
        );
        await press(tester, 'R');
        at.value = (installing, false);
        await tester.pump();
        expectFocus('r0.control');
        at.value = (null, true);
        await tester.pump();
        expectFocus('r0');
        await press(tester, 'O');
        expect(changes, 0);

        // And the switch, once it goes with what it switched.
        await press(tester, 'R');
        expectFocus('r0.toggle');
        at.value = (install(), false);
        await tester.pump();
        expectFocus('r0');
      },
    );

    testWidgets(
      'a switch that goes under a dialog leaves the dialog its focus, and its row takes it as the dialog closes',
      (tester) async {
        final hasSwitch = ValueNotifier(true);
        addTearDown(hasSwitch.dispose);
        await pumpKit(
          tester,
          ValueListenableBuilder(
            valueListenable: hasSwitch,
            builder: (_, hasSwitch, _) => list([
              row(0, toggle: toggle()),
              row(
                1,
                control: hasSwitch ? null : install(),
                toggle: hasSwitch ? toggle() : null,
              ),
              row(2),
            ]),
          ),
          preset: tv,
        );
        // Down the column of the switches: its own row never had the focus.
        await press(tester, 'RD');
        expectFocus('r1.toggle');
        showNfDialog<void>(
          tester.element(findStop('r1')),
          builder: (_) => NfButton(
            label: 'OK',
            onPressed: () {},
            autofocus: true,
            stopId: 'ok',
          ),
        ).ignore();
        await tester.pumpAndSettle();
        expectFocus('ok');
        hasSwitch.value = false;
        await tester.pumpAndSettle();
        expectFocus('ok');
        await press(tester, 'B');
        await tester.pumpAndSettle();
        expectFocus('r1');
        // One that comes back is reached as before.
        hasSwitch.value = true;
        await tester.pumpAndSettle();
        expectFocus('r1');
        await press(tester, 'R');
        expectFocus('r1.toggle');
      },
    );

    testWidgets(
      'both stand at the end of the row, a gap apart and clear of its text, in a row as high as it says it is',
      (tester) async {
        for (final direction in TextDirection.values) {
          for (final preset in [phone, tablet, desktop, tv]) {
            for (final scale in [1.0, 1.3, 2.0]) {
              final reason = '${direction.name} ${preset.name} $scale';
              await pumpKit(
                tester,
                list([
                  row(
                    0,
                    control: update(),
                    toggle: toggle(),
                    note: NfExtensionLine('Films ' * 40),
                  ),
                ], width: pageWidth(preset)),
                preset: preset,
                direction: direction,
                textScale: scale,
              );
              expect(tester.takeException(), isNull, reason: reason);
              final context = tester.element(findStop('r0'));
              expect(
                tester.getSize(find.byType(NfExtensionRow)).height,
                NfExtensionRow.extentOf(
                  tokens: NfTokens.forDevice(preset.device),
                  scaler: MediaQuery.textScalerOf(context),
                  window: FormFactor.of(context).window,
                  place: NfRowPlace.only,
                  noteLines: 1,
                  control: true,
                ),
                reason: reason,
              );
              Rect drawn(String stop) => tester.getRect(
                find.descendant(
                  of: findStop(stop),
                  matching: find.byKey(const ValueKey('nf.surface')),
                ),
              );
              final button = drawn('r0.control');
              final track = tester.getRect(partOf(0, 'switch'));
              final note = tester.getRect(partOf(0, 'note'));
              final isLtr = direction == TextDirection.ltr;
              expect(
                isLtr ? track.left - button.right : button.left - track.right,
                moreOrLessEquals(
                  NfTokens.forDevice(preset.device).sizes.mediaRowActionsGap,
                ),
                reason: reason,
              );
              final isUnder = preset == phone && scale == 2;
              expect(
                isUnder
                    ? button.top >= note.bottom
                    : isLtr
                    ? button.left >= note.right
                    : button.right <= note.left,
                isTrue,
                reason: reason,
              );
              // A TV has no finger, and a mouse needs no more than what is drawn.
              final most = preset == phone || preset == tablet
                  ? NfTokens.forDevice(preset.device).sizes.touchTarget
                  : 0.0;
              for (final stop in ['r0.control', 'r0.toggle']) {
                final size = tester.getSize(findStop(stop));
                expect(size.height, greaterThanOrEqualTo(most), reason: reason);
                expect(size.width, greaterThanOrEqualTo(most), reason: reason);
              }
            }
          }
        }
      },
    );

    testWidgets('the button that asks for a press is white, but not on a TV', (
      tester,
    ) async {
      for (final (preset, width) in [
        (phone, null),
        // No room for its word: a disc.
        (phone, 280.0),
        (tv, null),
      ]) {
        await pumpKit(
          tester,
          list([
            row(0),
            row(1, control: update(), toggle: toggle()),
          ], width: width),
          preset: preset,
        );
        expect(
          surfaceColor(tester, findStop('r1.control')),
          preset == tv ? const NfColors().surface4 : const NfColors().text1,
          reason: '${preset.name} $width',
        );
      }
    });
  });

  group('in a card that is the page\'s', () {
    /// Three rows as one group, with [frame].
    List<Widget> three(NfRowFrame frame, {int? chosen}) => [
      for (final (i, place) in const [
        NfRowPlace.first,
        NfRowPlace.middle,
        NfRowPlace.last,
      ].indexed)
        row(
          i,
          place: place,
          frame: frame,
          chosen: chosen == null ? null : i == chosen,
        ),
    ];

    testWidgets(
      'a row draws no card of its own, and is as high as it says it is',
      (tester) async {
        for (final frame in NfRowFrame.values) {
          await pumpKit(tester, list(three(frame)), preset: desktop);
          final isOwn = frame == NfRowFrame.group;
          for (final (i, place) in const [
            NfRowPlace.first,
            NfRowPlace.middle,
            NfRowPlace.last,
          ].indexed) {
            final why = '${frame.name} $i';
            expect(
              partOf(i, 'fill'),
              isOwn ? findsOneWidget : findsNothing,
              reason: why,
            );
            expect(
              tester.getSize(find.byType(NfExtensionRow).at(i)).height,
              NfExtensionRow.extentOf(
                tokens: NfTokens.forDevice(desktop.device),
                scaler: TextScaler.noScaling,
                window: WindowClass.expanded,
                place: place,
                frame: frame,
              ),
              reason: why,
            );
          }
        }
      },
    );

    testWidgets('has the line to the next row, and none in a list to choose '
        'from', (tester) async {
      final line = find.byWidgetPredicate(
        (widget) =>
            widget is ColoredBox && widget.color == const NfColors().rowDivider,
      );
      for (final (frame, lines) in [
        (NfRowFrame.group, 2),
        (NfRowFrame.line, 2),
        (NfRowFrame.none, 0),
      ]) {
        await pumpKit(tester, list(three(frame)), preset: desktop);
        expect(line, findsNWidgets(lines), reason: frame.name);
      }
    });

    testWidgets('the chosen row alone is filled, and heard as selected', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      Color? tint(int i) =>
          (tester.widget<DecoratedBox>(partOf(i, 'tint')).decoration
                  as BoxDecoration)
              .color;
      Tristate selected(int i) => tester
          .getSemantics(findStop('r$i'))
          .getSemanticsData()
          .flagsCollection
          .isSelected;
      await pumpKit(
        tester,
        list(three(NfRowFrame.none, chosen: 1)),
        preset: desktop,
      );
      expect(
        [for (var i = 0; i < 3; i++) tint(i)],
        [null, const NfColors().accentTint, null],
      );
      expect(
        [for (var i = 0; i < 3; i++) selected(i)],
        [Tristate.isFalse, Tristate.isTrue, Tristate.isFalse],
      );
      // One that has nothing beside it is no choice.
      await pumpKit(tester, list(three(NfRowFrame.group)), preset: desktop);
      expect(selected(1), Tristate.none);
      handle.dispose();
    });

    testWidgets('a number alone is heard with what it counts', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpKit(tester, list([row(0, count: '2', countLabel: '2 new')]));
      expect(find.text('2'), findsOneWidget);
      expect(
        tester.getSemantics(findStop('r0')).getSemanticsData().label,
        contains('2 new'),
      );
      handle.dispose();
    });
  });

  testWidgets(
    'at rest it asks for no frame, a turning spinner paints nothing of its row again, and a row that changes paints itself alone',
    (tester) async {
      final painted = [0, 0];
      final control = ValueNotifier<NfExtensionControl?>(install());
      addTearDown(control.dispose);
      final other = CustomPaint(painter: _Counter(() => painted[1]++));
      final mine = CustomPaint(painter: _Counter(() => painted[0]++));
      await pumpKit(
        tester,
        ListView.builder(
          itemCount: 2,
          itemBuilder: (_, i) => i == 1
              ? row(1, picture: other)
              : ValueListenableBuilder(
                  valueListenable: control,
                  builder: (_, control, _) =>
                      row(0, picture: mine, control: control),
                ),
        ),
        preset: desktop,
      );
      await tester.pumpAndSettle();
      expect(tester.binding.hasScheduledFrame, isFalse);
      final rest = painted[1];

      control.value = installing;
      await tester.pump();
      final busy = painted[0];
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(tester.binding.hasScheduledFrame, isTrue);
      expect(painted, [busy, rest]);

      // Held still, for a weak TV.
      control.value = const NfExtensionControl.busy(
        name: 'Installing Nimbus',
        spins: false,
      );
      await tester.pumpAndSettle();
      expect(find.byType(NfSpinner), findsOneWidget);
      expect(tester.binding.hasScheduledFrame, isFalse);

      control.value = null;
      await tester.pumpAndSettle();
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(painted[1], rest);
    },
  );

  kitGolden('nf_extension_row', () => const _Specimen());
}

class _Counter extends CustomPainter {
  const _Counter(this.onPaint);

  final VoidCallback onPaint;

  @override
  void paint(Canvas canvas, Size size) => onPaint();

  @override
  bool shouldRepaint(_Counter oldDelegate) => false;
}

/// The rows of EXT-ROW and EXT-REPO-ROW: one group of four and one of two, and
/// on a TV the first row in focus.
class _Specimen extends StatelessWidget {
  const _Specimen();

  static void _nothing() {}

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final tv = tokens.device == DeviceClass.tv;
    final width = MediaQuery.sizeOf(context).width;
    return SizedBox(
      width: tv ? 588 : (width - 2 * tokens.spacing.gutter).clamp(0, 760),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: tokens.sizes.rowsApart,
        children: const [
          NfExtensionRow(
            name: 'Nimbus',
            version: 'v3.2.0',
            badges: [NfExtensionBadge('Down', tone: NfBadgeTone.danger)],
            monogram: 'N',
            line: NfExtensionLine(
              'Nimbus Official · Films, Series · EN · Mira',
            ),
            note: NfExtensionLine(
              'Update to v12 failed',
              tone: NfExtensionTone.failed,
            ),
            control: NfExtensionControl(
              label: 'Retry',
              name: 'Retry Nimbus',
              icon: NfIcons.refresh,
              onPressed: _nothing,
            ),
            place: NfRowPlace.first,
            onTap: _nothing,
            stopId: 'nimbus',
            autofocus: true,
          ),
          NfExtensionRow(
            name: 'Ember',
            version: 'v1.0.3',
            badges: [NfExtensionBadge('New'), NfExtensionBadge('Beta')],
            monogram: 'E',
            line: NfExtensionLine('Nimbus Official · EN, FR · Tove'),
            note: NfExtensionLine('Installing…', tone: NfExtensionTone.work),
            control: NfExtensionControl.busy(name: 'Installing Ember'),
            place: NfRowPlace.middle,
            onTap: _nothing,
            stopId: 'ember',
          ),
          NfExtensionRow(
            name: 'Lumen',
            version: 'v2.1.0',
            badges: [NfExtensionBadge('Slow')],
            picture: ColoredBox(color: Color(0xFF335577)),
            line: NfExtensionLine('Community Picks · EN · Ash'),
            note: NfExtensionLine(
              'lumen.example needs a quick check',
              icon: NfIcons.shieldCheck,
              tone: NfExtensionTone.waiting,
              lines: 2,
            ),
            control: NfExtensionControl(
              label: 'Verify',
              name: 'Verify Lumen',
              icon: NfIcons.shieldCheck,
              onPressed: _nothing,
            ),
            open: true,
            place: NfRowPlace.middle,
            onTap: _nothing,
            stopId: 'lumen',
          ),
          NfExtensionRow(
            name: 'Orbit',
            version: 'v1.8.2',
            monogram: 'O',
            line: NfExtensionLine('Orbit Anime · JA, EN · Juno, Kai'),
            note: NfExtensionLine('Off'),
            dimmed: true,
            place: NfRowPlace.last,
            onTap: _nothing,
            stopId: 'orbit',
          ),
          SizedBox(height: 8),
          NfExtensionRow(
            name: 'Nimbus Official',
            line: NfExtensionLine(
              '3 providers · 1 installed · checked 2 h ago',
            ),
            count: '2 new',
            chevron: true,
            place: NfRowPlace.first,
            onTap: _nothing,
            stopId: 'official',
          ),
          NfExtensionRow(
            name: 'Orbit Anime',
            line: NfExtensionLine(
              "Couldn't load · checked 2 h ago",
              tone: NfExtensionTone.failed,
            ),
            note: NfExtensionLine('From Universe'),
            chevron: true,
            control: NfExtensionControl(
              label: 'Retry',
              name: 'Retry Orbit Anime',
              icon: NfIcons.refresh,
              onPressed: _nothing,
            ),
            place: NfRowPlace.last,
            onTap: _nothing,
            stopId: 'anime',
          ),
        ],
      ),
    );
  }
}
