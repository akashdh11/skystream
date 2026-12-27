import 'dart:async' show Completer;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart' show GestureBinding, PointerDeviceKind;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart'
    show RenderParagraph, RenderRepaintBoundary;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';

import '../../support/kit_harness.dart';
import '../../support/probes.dart';
import '../../support/three_fields.dart';

/// The outline that the ink and the ring of [control], a chip, follow, in the
/// coordinates of the chip's box.
Rect _outlineOf(WidgetTester tester, Finder control) {
  final box = tester.getSize(control);
  final ink = tester.widget<NfInteractive>(
    find.descendant(of: control, matching: find.byType(NfInteractive)),
  );
  return ink.shape
      .getOuterPath(Rect.fromLTWH(0, 0, box.width, box.height))
      .getBounds();
}

class _Entry implements TvTextEntry {
  String? next;
  @override
  Future<String?> edit(
    BuildContext context, {
    required String initial,
    String? hint,
    String? title,
    String? submitLabel,
    bool obscure = false,
    TextInputType? keyboardType,
    TextInputAction? textInputAction,
  }) async => next;
}

Finder chip(String t) => find.widgetWithText(NfChip, t);
void main() {
  testWidgets('a filled field lies on grey with no outline, until it has the '
      'focus or something is wrong', (tester) async {
    final text = TextEditingController();
    final node = FocusNode();
    addTearDown(text.dispose);
    addTearDown(node.dispose);
    final box = find.byType(NfTextField);
    for (final (preset, fill) in [
      (FormFactorPreset.phonePortrait, const Color(0xFF232323)),
      (FormFactorPreset.desktop, const Color(0xFF232323)),
      (FormFactorPreset.tv, const Color(0xFF1A1A1A)),
    ]) {
      Future<void> pump({String? error, bool enabled = true}) => pumpKit(
        tester,
        Center(
          child: SizedBox(
            width: 320,
            child: NfTextField(
              controller: text,
              focusNode: node,
              hint: 'Name of the film',
              filled: true,
              error: error,
              enabled: enabled,
            ),
          ),
        ),
        preset: preset,
      );
      final why = preset.name;
      await pump();
      expect(surfaceColor(tester, box), fill, reason: why);
      expect(surfaceBorder(tester, box), isNull, reason: why);
      expect(
        tester.widget<Text>(find.text('Name of the film')).style!.color,
        const Color(0xFFABABAB),
        reason: why,
      );
      await pump(enabled: false);
      expect(surfaceBorder(tester, box), isNull, reason: why);
      await pump(error: 'Nothing is called so');
      expect(surfaceBorder(tester, box), isNotNull, reason: why);
      await pump();
      node.requestFocus();
      await tester.pumpAndSettle();
      expect(
        surfaceBorder(tester, box),
        // A TV's focus is the white box itself.
        preset == FormFactorPreset.tv ? isNull : isNotNull,
        reason: why,
      );
      node.unfocus();
      await tester.pumpAndSettle();
    }
  });

  testWidgets('a filled chip has no outline anywhere: it lies on grey, and a '
      "TV's chosen one on a lighter grey, for white is its focus", (
    tester,
  ) async {
    const surface3 = Color(0xFF1A1A1A);
    const surface4 = Color(0xFF232323);
    const white = Color(0xFFF5F5F5);
    for (final (preset, rests, chosen) in [
      (FormFactorPreset.phonePortrait, surface4, white),
      (FormFactorPreset.desktop, surface4, white),
      (FormFactorPreset.tv, surface3, surface4),
    ]) {
      await pumpKit(
        tester,
        Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final (label, isOn) in [('All', true), ('4K', false)])
                NfChip(
                  label: label,
                  selected: isOn,
                  filled: true,
                  onSelected: (_) {},
                ),
            ],
          ),
        ),
        preset: preset,
      );
      expect(
        [surfaceColor(tester, chip('All')), surfaceColor(tester, chip('4K'))],
        [chosen, rests],
        reason: preset.name,
      );
      for (final label in ['All', '4K']) {
        expect(surfaceBorder(tester, chip(label)), isNull, reason: preset.name);
      }
      // A colour isn't all that tells them apart.
      expect(
        find.descendant(of: chip('All'), matching: find.byIcon(NfIcons.check)),
        findsOneWidget,
      );
      expect(find.byIcon(NfIcons.check), findsOneWidget);
    }
  });

  testWidgets(
    'in large text a label is drawn smaller before it is cut, down to its size at 100 %, with the check whole; at 100 % nothing changes',
    (tester) async {
      const label = 'Season 1: The Long Winter';
      for (final direction in TextDirection.values) {
        for (final (scale, room, drawn, cut) in [
          // Room for all of it, for some of its size, and not even for its own.
          (2.0, 600.0, 2.0, false),
          (2.0, 340.0, null, false),
          (2.0, 180.0, 1.0, true),
          (1.0, 180.0, 1.0, true),
        ]) {
          final why = '${direction.name}, x$scale in $room';
          await pumpKit(
            tester,
            Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: room),
                child: NfChip(label: label, selected: true, onSelected: (_) {}),
              ),
            ),
            direction: direction,
            textScale: scale,
          );
          expect(tester.takeException(), isNull, reason: why);
          final text = tester.renderObject<RenderParagraph>(
            find.descendant(
              of: find.text(label),
              matching: find.byType(RichText),
            ),
          );
          final size =
              text.textScaler.scale(1) * text.getTransformTo(null).entry(0, 0);
          expect(
            size,
            drawn == null ? inExclusiveRange(1, scale) : closeTo(drawn, .001),
            reason: why,
          );
          expect(text.didExceedMaxLines, cut, reason: why);
          // Label and check stay inside the chip, which is as high as ever.
          final box = tester.getRect(find.byType(NfChip));
          final check = tester.getRect(find.byIcon(NfIcons.check));
          expect(box.expandToInclude(check), box, reason: why);
          expect(check.width, 18, reason: why);
          expect(
            [
              tester.getRect(find.text(label)).left,
              tester.getRect(find.text(label)).right,
            ],
            everyElement(inInclusiveRange(box.left, box.right)),
            reason: why,
          );
          expect(box.height, 48, reason: why);
        }
      }
    },
  );

  testWidgets(
    'chips: outline at rest; selected white with an 18 dp black check; TV selected #232323 + accent check (IX-24)',
    (tester) async {
      await pumpKit(
        tester,
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            NfChip(label: 'Action', onSelected: (_) {}),
            NfChip(label: 'Drama', selected: true, onSelected: (_) {}),
          ],
        ),
      );
      expect(
        [
          tester
              .getSize(
                find.descendant(
                  of: chip('Action'),
                  matching: find.byKey(const ValueKey('nf.surface')),
                ),
              )
              .height, // the visual height (1C Ruling 76)
          surfaceBorder(tester, chip('Action')),
          surfaceColor(tester, chip('Drama')),
        ],
        [
          32,
          Border.all(color: const Color(0xFF3D3D3D)),
          const Color(0xFFF5F5F5),
        ],
      );
      expect(
        tester.getSize(
          find.descendant(
            of: chip('Drama'),
            matching: find.byIcon(NfIcons.check),
          ),
        ),
        const Size(18, 18),
      );
      await pumpKit(
        tester,
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            NfChip(label: 'Action', autofocus: true, onSelected: (_) {}),
            const SizedBox(width: 12),
            NfChip(label: 'Drama', selected: true, onSelected: (_) {}),
          ],
        ),
        preset: FormFactorPreset.tv,
      );
      await tester.pumpAndSettle();
      expect(
        [
          surfaceColor(tester, chip('Drama')),
          tester.widget<Icon>(find.byIcon(NfIcons.check)).color,
          visualScale(tester, chip('Action')),
        ],
        [const Color(0xFF232323), const Color(0xFFE6E6E6), 1.1],
      );
      await press(tester, 'R');
      await tester.pumpAndSettle();
      expect(
        [
          surfaceColor(tester, chip('Drama')),
          tester.widget<Icon>(find.byIcon(NfIcons.check)).color,
        ],
        [const Color(0xFFF5F5F5), const Color(0xFF000000)],
      );
    },
  );
  testWidgets(
    'chips toggle, announce selection, and survive 200 % text and RTL',
    (tester) async {
      final handle = tester.ensureSemantics();
      bool? got;
      await pumpKit(
        tester,
        NfChip(label: 'Drama', selected: true, onSelected: (v) => got = v),
        direction: TextDirection.rtl,
        textScale: 2.0,
      );
      await tester.tap(chip('Drama'));
      expect([got, tester.takeException()], [false, null]);
      expect(
        tester.getSemantics(chip('Drama')),
        isSemantics(
          isButton: true,
          hasSelectedState: true,
          isSelected: true,
          label: 'Drama',
          hasTapAction: true,
        ),
      );
      expect(
        tester.getCenter(find.byIcon(NfIcons.check)).dx,
        greaterThan(tester.getCenter(find.text('Drama')).dx),
      );
      handle.dispose();
    },
  );
  testWidgets(
    'stretched chips fill their columns, the label in the middle and smaller where it is too wide; the check stays on a TV alone',
    (tester) async {
      for (final (preset, checks) in [
        (FormFactorPreset.phonePortrait, 0),
        (FormFactorPreset.desktop, 0),
        (FormFactorPreset.tv, 1),
      ]) {
        await pumpKit(
          tester,
          Center(
            child: SizedBox(
              width: 200,
              child: Row(
                children: [
                  for (final label in ['1x', 'Far too long for it', '2x'])
                    Expanded(
                      child: NfChip(
                        label: label,
                        selected: label == '1x',
                        stretched: true,
                        onSelected: (_) {},
                      ),
                    ),
                ],
              ),
            ),
          ),
          preset: preset,
        );
        expect(tester.takeException(), isNull, reason: '$preset');
        expect(find.byIcon(NfIcons.check), findsNWidgets(checks));
        for (final label in ['1x', 'Far too long for it', '2x']) {
          final chip = tester.getRect(find.widgetWithText(NfChip, label));
          final text = tester.getRect(find.text(label));
          expect(chip.width, closeTo(200 / 3, 0.1), reason: '$preset $label');
          expect(text.left, greaterThanOrEqualTo(chip.left + 4));
          expect(text.right, lessThanOrEqualTo(chip.right - 4 + 0.01));
          if (label == '2x') {
            expect(text.center.dx, closeTo(chip.center.dx, 0.5));
          }
        }
      }
    },
  );

  testWidgets(
    'fields: 48/44/36 high; focus is a 2 dp outline inside the box with no ring and no shift; error 2 dp #FF8A8A (IX-25)',
    (tester) async {
      final c = TextEditingController();
      await pumpKit(
        tester,
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            NfTextField(controller: c, label: 'Repository address'),
            NfTextField(
              controller: TextEditingController(),
              error: 'Not a URL',
            ),
          ],
        ),
        preset: FormFactorPreset.desktop,
      );
      final before = tester.getRect(find.byType(TextField).first);
      expect(before.height, 44);
      await tester.tap(find.byType(TextField).first);
      await tester.pump();
      expect(
        [
          surfaceBorder(tester, find.byType(NfTextField).first),
          surfaceBorder(tester, find.byType(NfTextField).last),
        ],
        [
          Border.all(color: const Color(0xFFF5F5F5), width: 2),
          Border.all(color: const Color(0xFFFF8A8A), width: 2),
        ],
      );
      expect(
        [
          tester.getRect(find.byType(TextField).first),
          find.byType(NfFocusRing).evaluate().length,
        ],
        [before, 0],
      );
      expect(find.text('Not a URL'), findsOneWidget);
    },
  );
  testWidgets('the clear disc shows only with text and clears it', (
    tester,
  ) async {
    final c = TextEditingController();
    await pumpKit(tester, NfTextField(controller: c, clearLabel: 'Clear'));
    expect(find.byMaterialTooltip('Clear'), findsNothing);
    await tester.enterText(find.byType(TextField), 'lum');
    await tester.pump();
    await tester.tap(find.byMaterialTooltip('Clear'));
    expect(c.text, isEmpty);
  });
  testWidgets(
    'TV: focused field is white with black text and no ring; arrows leave it; OK edits through TvTextEntry',
    (tester) async {
      final c = TextEditingController(), entry = _Entry()..next = 'universe';
      await pumpKit(
        tester,
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            NfTextField(
              controller: c,
              autofocus: true,
              stopId: 'f',
              tvTextEntry: entry,
              hint: 'Repository address',
            ),
            NfButton(label: 'Add', onPressed: () {}, stopId: 'add'),
          ],
        ),
        preset: FormFactorPreset.tv,
      );
      await tester.pumpAndSettle();
      expect(
        [
          surfaceColor(tester, find.byType(NfTextField)),
          find
              .descendant(
                of: find.byType(NfTextField),
                matching: find.byType(NfFocusRing),
              )
              .evaluate()
              .length,
        ],
        [const Color(0xFFF5F5F5), 0],
      );
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expect(c.text, 'universe');
      await press(tester, 'D');
      expect(focusedStopId(), 'add');
    },
  );
  testWidgets('no overflow at 200 %; RTL puts the leading glyph on the right', (
    tester,
  ) async {
    await pumpKit(
      tester,
      NfTextField(
        controller: TextEditingController(),
        label: 'Repository address or shortcode',
        leading: NfIcons.search,
        helper: 'Paste a repository URL or a short link',
      ),
      textScale: 2.0,
      direction: TextDirection.rtl,
    );
    expect(tester.takeException(), isNull);
    expect(
      tester.getCenter(find.byIcon(NfIcons.search)).dx,
      greaterThan(tester.getCenter(find.byType(EditableText)).dx),
    );
  });
  testWidgets(
    'TV: a glide onto a field lands on the engine\'s keyline, not a caret reveal (1D-10 review)',
    (tester) async {
      await pumpKit(
        tester,
        FocusGroup(
          id: 'page',
          kind: FocusGroupKind.list,
          reveal: const RevealPolicy.browseKeyline(48),
          child: ListView(
            children: [
              NfButton(
                label: 'Top',
                stopId: 'top',
                autofocus: true,
                onPressed: () {},
              ),
              const SizedBox(height: 600),
              NfTextField(
                controller: TextEditingController(),
                stopId: 'field',
                hint: 'Address',
              ),
              const SizedBox(height: 1000),
            ],
          ),
        ),
        preset: FormFactorPreset.tv,
      );
      await press(tester, 'D', between: const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(
        [focusedStopId(), tester.getTopLeft(find.byType(NfTextField)).dy],
        ['field', closeTo(48, .5)],
      );
    },
  );
  kitGolden('nf_chip_field', () => const _ChipFieldSpecimen()); // chips: rest, selected, disabled; fields: rest, hover, focused, error, validating, TV focused

  // Beyond the brief: what its tests leave open, and the rulings and carries
  // of the dispatch.

  group('chips', () {
    testWidgets(
      'padding 14, an 18 dp glyph and a gap of 8; the label is 500, and 600 selected; the check takes the icon\'s place',
      (tester) async {
        await pumpKit(
          tester,
          Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                NfChip(label: 'Movies', icon: NfIcons.film, onSelected: (_) {}),
                NfChip(
                  label: 'Series',
                  icon: NfIcons.film,
                  selected: true,
                  onSelected: (_) {},
                ),
              ],
            ),
          ),
        );
        Finder glyph(String t, IconData icon) =>
            find.descendant(of: chip(t), matching: find.byIcon(icon));
        expect(glyph('Series', NfIcons.film), findsNothing);
        for (final (label, icon) in [
          ('Movies', NfIcons.film),
          ('Series', NfIcons.check),
        ]) {
          expect(tester.getSize(glyph(label, icon)), const Size(18, 18));
          expect(
            tester.getTopLeft(glyph(label, icon)).dx -
                tester.getTopLeft(chip(label)).dx,
            14,
          );
          expect(
            tester.getTopLeft(find.text(label)).dx -
                tester.getTopRight(glyph(label, icon)).dx,
            8,
          );
          expect(
            tester.getTopRight(chip(label)).dx -
                tester.getTopRight(find.text(label)).dx,
            14,
          );
        }
        expect(
          [
            tester.widget<Text>(find.text('Movies')).style!.fontWeight,
            tester.widget<Text>(find.text('Series')).style!.fontWeight,
          ],
          [FontWeight.w500, FontWeight.w600],
        );
      },
    );

    testWidgets(
      'disabled, by enabled or for want of onSelected: outline or fill white 12 %, content 38 %, and no tap',
      (tester) async {
        var taps = 0;
        await pumpKit(
          tester,
          Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                NfChip(
                  label: 'Anime',
                  enabled: false,
                  onSelected: (_) => taps++,
                ),
                const NfChip(label: 'Live', selected: true),
              ],
            ),
          ),
        );
        final anime = _outline(tester, chip('Anime'));
        expectColor(anime.color, 0x1FF5F5F5);
        expect([anime.width, surfaceColor(tester, chip('Anime'))], [1, null]);
        expectColor(surfaceColor(tester, chip('Live'))!, 0x1FF5F5F5);
        expect(surfaceBorder(tester, chip('Live')), isNull);
        expectColor(
          tester.widget<Text>(find.text('Anime')).style!.color!,
          0x61F5F5F5,
        );
        expectColor(
          tester.widget<Icon>(find.byIcon(NfIcons.check)).color!,
          0x61F5F5F5,
        );
        await tester.tap(chip('Anime'), warnIfMissed: false);
        expect(taps, 0);
      },
    );

    testWidgets(
      'TV: at rest a 0.75 dp #3D3D3D outline, selected #232323 with a 32 % outline (Kit-Focus); 28 dp high',
      (tester) async {
        await pumpKit(
          tester,
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              NfChip(label: 'Action', onSelected: (_) {}),
              const SizedBox(width: 12),
              NfChip(label: 'Drama', selected: true, onSelected: (_) {}),
            ],
          ),
          preset: FormFactorPreset.tv,
        );
        final rest = _outline(tester, chip('Action'));
        final selected = _outline(tester, chip('Drama'));
        expectColor(rest.color, 0xFF3D3D3D);
        expectColor(selected.color, 0x52F5F5F5);
        expect(
          [
            rest.width,
            selected.width,
            tester.getSize(chip('Action')).height,
            tester.widget<Text>(find.text('Drama')).style!.color,
          ],
          [0.75, 0.75, 28, const Color(0xFFF5F5F5)],
        );
      },
    );

    testWidgets(
      'a hover over a selected chip is black, so it shows on the white; over a chip at rest it is white (1C Ruling 58)',
      (tester) async {
        await pumpKit(
          tester,
          _framed(
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                NfChip(label: 'Action', onSelected: (_) {}),
                const SizedBox(width: 8),
                NfChip(label: 'Drama', selected: true, onSelected: (_) {}),
              ],
            ),
            width: 240,
          ),
          preset: FormFactorPreset.desktop,
        );
        // 8 dp in from the start of the chip, in the middle: no text is there.
        Future<Color> inside(String t) =>
            _pixel(tester, tester.getTopLeft(chip(t)) + const Offset(8, 16));
        expect(
          [await inside('Action'), await inside('Drama')],
          [const Color(0xFF000000), const Color(0xFFF5F5F5)],
        );
        await hover(tester, chip('Drama'));
        await tester.pump(const Duration(milliseconds: 100));
        expectColor(await inside('Drama'), 0xFFE1E1E1);
        expectColor(await inside('Action'), 0xFF000000);
        await hover(tester, chip('Action'));
        await tester.pump(const Duration(milliseconds: 100));
        expectColor(await inside('Action'), 0xFF141414);
        expectColor(await inside('Drama'), 0xFFF5F5F5);
      },
    );

    testWidgets(
      '200 %: a chip grows to its label\'s line rather than clip it',
      (tester) async {
        await pumpKit(
          tester,
          Center(
            child: NfChip(label: 'Comedy', onSelected: (_) {}),
          ),
          textScale: 2.0,
        );
        // 13 dp at 200 % on an 18 / 13 line: 36 dp, more than the board's 32.
        expect(
          [
            tester
                .getSize(
                  find.descendant(
                    of: chip('Comedy'),
                    matching: find.byKey(const ValueKey('nf.surface')),
                  ),
                )
                .height,
            tester
                .renderObject<RenderParagraph>(find.text('Comedy'))
                .size
                .height,
          ],
          [36, 36],
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'between the steps, a chip grows to its label\'s line in whole dp, as the text engine sets it (1C Ruling 158)',
      (tester) async {
        // 13 dp at 185 % on an 18 / 13 line: 33.3 dp, which the text sets in
        // 34: the pill is 34, never a fraction short of its label.
        await pumpKit(
          tester,
          Center(
            child: NfChip(label: 'Comedy', onSelected: (_) {}),
          ),
          textScale: 1.85,
        );
        expect(
          tester
              .getSize(
                find.descendant(
                  of: chip('Comedy'),
                  matching: find.byKey(const ValueKey('nf.surface')),
                ),
              )
              .height,
          34,
        );
        expect(tester.takeException(), isNull);
      },
    );

    // Plan 3S, Task 3S-9: a row that builds its chips as they come into view
    // has to know its height before it has built one.
    testWidgets(
      'heightOf is how high a chip is laid out, its tap target included, at every text size',
      (tester) async {
        for (final preset in FormFactorPreset.values) {
          for (final textScale in [1.0, 1.3, 2.0]) {
            await pumpKit(
              tester,
              Center(
                child: NfChip(label: 'Drama', onSelected: (_) {}),
              ),
              preset: preset,
              textScale: textScale,
            );
            expect(
              NfChip.heightOf(tester.element(find.byType(NfChip))),
              tester.getSize(find.byType(NfChip)).height,
              reason: '${preset.name} at ×$textScale',
            );
          }
        }
      },
    );

    testWidgets(
      'on a phone and a tablet a chip lies in a 48 dp tap target, the 32 dp pill in the middle of it, and passes the platform guidelines; a desktop keeps its 32 (1C Ruling 76)',
      (tester) async {
        final handle = tester.ensureSemantics();
        for (final (preset, box) in [
          (FormFactorPreset.phonePortrait, 48.0),
          (FormFactorPreset.tabletPortrait, 48.0),
          (FormFactorPreset.desktop, 32.0),
        ]) {
          await pumpKit(
            tester,
            Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  NfChip(label: 'Action', onSelected: (_) {}),
                  NfChip(label: 'Drama', selected: true, onSelected: (_) {}),
                  NfChip(
                    label: 'Movies',
                    icon: NfIcons.film,
                    onSelected: (_) {},
                  ),
                  // Two letters: under 48 dp wide by itself.
                  NfChip(label: 'TV', onSelected: (_) {}),
                ],
              ),
            ),
            preset: preset,
          );
          for (final t in ['Action', 'Drama', 'Movies', 'TV']) {
            final surface = find.descendant(
              of: chip(t),
              matching: find.byKey(const ValueKey('nf.surface')),
            );
            final reason = '${preset.name} $t';
            expect(
              [tester.getSize(chip(t)).height, tester.getSize(surface).height],
              [box, 32],
              reason: reason,
            );
            // The pill is as wide as the box: the ink and the ring follow it.
            expect(
              tester.getSize(surface).width,
              tester.getSize(chip(t)).width,
              reason: reason,
            );
            expect(
              _outlineOf(tester, chip(t)),
              tester.getRect(surface).shift(-tester.getTopLeft(chip(t))),
              reason: reason,
            );
            if (box == 48) {
              expect(
                tester.getSize(chip(t)).width,
                greaterThanOrEqualTo(48),
                reason: reason,
              );
            }
          }
          if (box == 48) {
            await expectLater(
              tester,
              meetsGuideline(androidTapTargetGuideline),
              reason: preset.name,
            );
            await expectLater(
              tester,
              meetsGuideline(iOSTapTargetGuideline),
              reason: preset.name,
            );
            await expectLater(
              tester,
              meetsGuideline(labeledTapTargetGuideline),
              reason: preset.name,
            );
          }
        }
        // At 200 % text the pill grows to its label's line, 36 dp, and the box
        // stays 48: the ink and the ring follow the 36 dp pill.
        await pumpKit(
          tester,
          Center(
            child: NfChip(label: 'Comedy', onSelected: (_) {}),
          ),
          textScale: 2.0,
        );
        final grown = find.descendant(
          of: chip('Comedy'),
          matching: find.byKey(const ValueKey('nf.surface')),
        );
        expect(
          [tester.getSize(chip('Comedy')).height, tester.getSize(grown).height],
          [48, 36],
        );
        expect(
          _outlineOf(tester, chip('Comedy')),
          tester.getRect(grown).shift(-tester.getTopLeft(chip('Comedy'))),
        );
        handle.dispose();
      },
    );

    testWidgets('Reduce Motion: a TV chip takes its ×1.1 at once', (
      tester,
    ) async {
      await pumpKit(
        tester,
        Center(
          child: NfChip(label: 'Action', autofocus: true, onSelected: (_) {}),
        ),
        preset: FormFactorPreset.tv,
        reduceMotion: true,
      );
      final scale = tester.widget<AnimatedScale>(
        find.descendant(
          of: chip('Action'),
          matching: find.byKey(const ValueKey<String>('nf.scale')),
        ),
      );
      expect([scale.scale, scale.duration], [1.1, Duration.zero]);
    });
  });

  group('fields', () {
    testWidgets(
      'TV: a focused field, read-only, draws no caret, so nothing blinks there at rest',
      (tester) async {
        await pumpKit(
          tester,
          Center(
            child: SizedBox(
              width: 300,
              child: NfTextField(
                controller: TextEditingController(),
                autofocus: true,
                hint: 'Name',
              ),
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        await tester.pumpAndSettle();
        expect(surfaceColor(tester, find.byType(NfTextField)), _white);
        final field = tester.state<EditableTextState>(
          find.byType(EditableText),
        );
        final caret = <bool>[];
        for (var i = 0; i < 4; i++) {
          caret.add(field.cursorCurrentlyVisible);
          await tester.pump(const Duration(milliseconds: 300));
        }
        expect(caret, everyElement(isFalse));
      },
    );

    testWidgets(
      'heights: 48 on a phone and a tablet, 44 on a desktop, 36 on a TV, for the TextField and its box alike',
      (tester) async {
        for (final (preset, height) in [
          (FormFactorPreset.phonePortrait, 48.0),
          (FormFactorPreset.tabletPortrait, 48.0),
          (FormFactorPreset.desktop, 44.0),
          (FormFactorPreset.tv, 36.0),
        ]) {
          await pumpKit(
            tester,
            Center(
              child: SizedBox(
                width: 300,
                child: NfTextField(
                  controller: TextEditingController(),
                  hint: 'Address',
                ),
              ),
            ),
            preset: preset,
          );
          expect(
            [
              tester.getSize(find.byType(TextField)).height,
              tester.getSize(_box(find.byType(NfTextField))).height,
            ],
            [height, height],
            reason: preset.name,
          );
        }
      },
    );

    testWidgets(
      'rest #141414 with an edge of #666666; hover 1 dp #F5F5F5 over an unchanged fill; focus wins over hover, an error over both',
      (tester) async {
        await pumpKit(
          tester,
          Center(
            child: SizedBox(
              width: 300,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  NfTextField(controller: TextEditingController()),
                  const SizedBox(height: 16),
                  NfTextField(
                    controller: TextEditingController(),
                    error: 'Not a URL',
                  ),
                ],
              ),
            ),
          ),
          preset: FormFactorPreset.desktop,
        );
        Finder field(int i) => find.byType(NfTextField).at(i);
        void outlined(int i, int argb, double width) {
          final o = _outline(tester, field(i));
          expectColor(o.color, argb);
          expect(o.width, width);
          expect(surfaceColor(tester, field(i)), const Color(0xFF141414));
        }

        outlined(0, 0xFF666666, 1);
        await hover(tester, field(0));
        outlined(0, 0xFFF5F5F5, 1);
        await tester.tap(find.byType(TextField).first);
        await tester.pump();
        outlined(0, 0xFFF5F5F5, 2);
        await hover(tester, field(1));
        outlined(1, 0xFFFF8A8A, 2);
        await tester.tap(find.byType(TextField).last);
        await tester.pump();
        outlined(1, 0xFFFF8A8A, 2);
        await pumpKit(
          tester,
          Center(
            child: SizedBox(
              width: 300,
              child: NfTextField(controller: TextEditingController()),
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        outlined(0, 0xFF666666, 0.75);
      },
    );

    testWidgets(
      'text and caret #F5F5F5, hint and glyph #808080; a TV\'s focused white takes black text and caret, a #5C5C5C hint and #3D3D3D glyphs',
      (tester) async {
        for (final (preset, focused, text, hint, glyph) in [
          (
            FormFactorPreset.phonePortrait,
            false,
            0xFFF5F5F5,
            0xFF808080,
            0xFF808080,
          ),
          (FormFactorPreset.tv, true, 0xFF000000, 0xFF5C5C5C, 0xFF3D3D3D),
        ]) {
          await pumpKit(
            tester,
            Center(
              child: SizedBox(
                width: 300,
                child: NfTextField(
                  controller: TextEditingController(),
                  hint: 'Address',
                  leading: NfIcons.search,
                  autofocus: focused,
                ),
              ),
            ),
            preset: preset,
          );
          await tester.pump();
          final editable = tester.widget<EditableText>(
            find.byType(EditableText),
          );
          expect(
            [
              editable.style.color,
              editable.cursorColor,
              tester
                  .widget<InputDecorator>(find.byType(InputDecorator))
                  .decoration
                  .hintStyle!
                  .color,
              tester.widget<Icon>(find.byIcon(NfIcons.search)).color,
            ],
            [Color(text), Color(text), Color(hint), Color(glyph)],
            reason: preset.name,
          );
        }
      },
    );

    testWidgets(
      'the theme\'s input defaults draw nothing inside the box: no second outline, no fill, no hover tint (1C-4 review)',
      (tester) async {
        await pumpKit(
          tester,
          _framed(
            SizedBox(
              width: 240,
              child: NfTextField(controller: TextEditingController()),
            ),
            width: 280,
          ),
          preset: FormFactorPreset.desktop,
        );
        final text = tester.getRect(find.byType(TextField));
        final editable = tester.getRect(find.byType(EditableText));
        final box = tester.getRect(_box(find.byType(NfTextField)));
        // A theme outline would hug the TextField's own box, at its end, and a
        // fill or a hover tint would cover its middle. Only the field's own
        // fill may show there. The decorator animates its border and its hover
        // tint, so each state is read once they have settled.
        Future<void> nothingInside() async {
          expectColor(
            await _pixel(tester, Offset(text.right - 1, text.center.dy)),
            0xFF141414,
          );
          expectColor(await _pixel(tester, text.center), 0xFF141414);
        }

        await nothingInside();
        await hover(tester, find.byType(TextField));
        await tester.pumpAndSettle();
        await nothingInside();
        await tester.tap(find.byType(TextField));
        await tester.pumpAndSettle();
        await nothingInside();
        // The field's own 2 dp outline is drawn, at the edge of its box, and
        // the text has not moved: a theme's outline would also have pushed it
        // in by its gap.
        expectColor(
          await _pixel(tester, Offset(box.left + 1, box.center.dy)),
          0xFFF5F5F5,
        );
        expect(tester.getRect(find.byType(EditableText)), editable);
      },
    );

    testWidgets(
      'TV: the focused box is white all through, with no fill of the theme\'s inside it',
      (tester) async {
        await pumpKit(
          tester,
          _framed(
            SizedBox(
              width: 240,
              child: NfTextField(
                controller: TextEditingController(),
                autofocus: true,
              ),
            ),
            width: 280,
          ),
          preset: FormFactorPreset.tv,
        );
        await tester.pumpAndSettle();
        final text = tester.getRect(find.byType(TextField));
        expectColor(await _pixel(tester, text.center), 0xFFF5F5F5);
        expectColor(
          await _pixel(tester, Offset(text.right - 1, text.center.dy)),
          0xFFF5F5F5,
        );
      },
    );

    testWidgets(
      'disabled: the fill stays #141414, the outline is white 12 % and the text 38 %; no clear disc, no focus (1C Ruling 70)',
      (tester) async {
        await pumpKit(
          tester,
          Center(
            child: SizedBox(
              width: 300,
              child: NfTextField(
                controller: TextEditingController(text: 'skystream'),
                label: 'Username',
                clearLabel: 'Clear',
                enabled: false,
              ),
            ),
          ),
        );
        final o = _outline(tester, find.byType(NfTextField));
        expectColor(o.color, 0x1FF5F5F5);
        expect(o.width, 1);
        expect(
          surfaceColor(tester, find.byType(NfTextField)),
          const Color(0xFF141414),
        );
        final editable = tester.widget<EditableText>(find.byType(EditableText));
        expectColor(editable.style.color!, 0x61F5F5F5);
        expect(find.byMaterialTooltip('Clear'), findsNothing);
        await tester.tap(find.byType(TextField), warnIfMissed: false);
        await tester.pump();
        expect(editable.focusNode.hasFocus, isFalse);
      },
    );

    testWidgets(
      'an error: an alert glyph #FF8A8A at the end, and its message, a live region, takes the helper\'s place',
      (tester) async {
        final handle = tester.ensureSemantics();
        await pumpKit(
          tester,
          Center(
            child: SizedBox(
              width: 300,
              child: NfTextField(
                controller: TextEditingController(text: 'not a url'),
                helper: 'Paste a link',
                error: 'Not a URL',
              ),
            ),
          ),
        );
        expect(find.text('Paste a link'), findsNothing);
        expect(
          [
            tester.widget<Icon>(find.byIcon(NfIcons.alert)).color,
            tester.widget<Text>(find.text('Not a URL')).style!.color,
          ],
          [const Color(0xFFFF8A8A), const Color(0xFFFF8A8A)],
        );
        expect(
          tester.getCenter(find.byIcon(NfIcons.alert)).dx,
          greaterThan(tester.getCenter(find.byType(EditableText)).dx),
        );
        expect(
          tester.getSemantics(find.text('Not a URL')),
          isSemantics(label: 'Not a URL', isLiveRegion: true),
        );
        // A screen reader's focus does not stop on the message: the field says
        // it as its hint (1C Ruling 72), so a swipe hears it once (1C-11
        // review). A helper is no live region, and the focus stops on it.
        expect(
          tester
              .getSemantics(find.text('Not a URL'))
              .flagsCollection
              .isAccessibilityFocusBlocked,
          isTrue,
        );
        await pumpKit(
          tester,
          Center(
            child: SizedBox(
              width: 300,
              child: NfTextField(
                controller: TextEditingController(text: 'not a url'),
                helper: 'Paste a link',
              ),
            ),
          ),
        );
        final helper = tester.getSemantics(find.text('Paste a link'));
        expect(helper, isSemantics(label: 'Paste a link', isLiveRegion: false));
        expect(helper.flagsCollection.isAccessibilityFocusBlocked, isFalse);
        handle.dispose();
      },
    );

    testWidgets(
      'validating: an extra-small spinner in place of the clear disc, black on a TV\'s white',
      (tester) async {
        await pumpKit(
          tester,
          Center(
            child: SizedBox(
              width: 300,
              child: NfTextField(
                controller: TextEditingController(text: '9f3c1a7e'),
                clearLabel: 'Clear',
                validating: true,
              ),
            ),
          ),
        );
        expect(find.byMaterialTooltip('Clear'), findsNothing);
        expect(
          [
            tester.widget<NfSpinner>(find.byType(NfSpinner)).size,
            tester.widget<NfSpinner>(find.byType(NfSpinner)).onWhite,
          ],
          [NfSpinnerSize.xs, false],
        );
        await pumpKit(
          tester,
          Center(
            child: SizedBox(
              width: 300,
              child: NfTextField(
                controller: TextEditingController(text: '9f3c1a7e'),
                autofocus: true,
                validating: true,
              ),
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        await tester.pump();
        expect(
          tester.widget<NfSpinner>(find.byType(NfSpinner)).onWhite,
          isTrue,
        );
      },
    );

    testWidgets(
      'the label sits above the box and names the field once; the helper sits below',
      (tester) async {
        final handle = tester.ensureSemantics();
        await pumpKit(
          tester,
          Center(
            child: SizedBox(
              width: 300,
              child: NfTextField(
                controller: TextEditingController(),
                label: 'Repository address',
                helper: 'Paste a link',
              ),
            ),
          ),
        );
        final box = tester.getRect(_box(find.byType(NfTextField)));
        expect(
          tester.getBottomLeft(find.text('Repository address')).dy,
          lessThan(box.top),
        );
        expect(
          tester.getTopLeft(find.text('Paste a link')).dy,
          greaterThan(box.bottom),
        );
        expect(
          tester.getSemantics(find.byType(EditableText)),
          isSemantics(isTextField: true, label: 'Repository address'),
        );
        expect(find.bySemanticsLabel('Repository address'), findsOneWidget);
        handle.dispose();
      },
    );

    testWidgets(
      'a search field is a pill as high as a form\'s field, 44 dp on a TV, its glyph and its words clear of the round ends and its clear disc as far from the end as from the edges; a form\'s field keeps the card radius (KC-SEARCH)',
      (tester) async {
        for (final preset in FormFactorPreset.values) {
          for (final direction in TextDirection.values) {
            // A TV's text keeps its size.
            for (final textScale in preset.isTv ? [1.0] : [1.0, 2.0]) {
              final why = '${preset.name} ${direction.name} at $textScale';
              await pumpKit(
                tester,
                Center(
                  child: SizedBox(
                    width: 320,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (final search in [true, false])
                          NfTextField(
                            key: ValueKey(search),
                            controller: TextEditingController(text: 'lum'),
                            leading: NfIcons.search,
                            search: search,
                            clearLabel: 'Clear',
                          ),
                      ],
                    ),
                  ),
                ),
                preset: preset,
                direction: direction,
                textScale: textScale,
              );
              expect(tester.takeException(), isNull, reason: why);
              ({Rect box, double radius, double glyph, double words, Rect disc})
              drawn({required bool search}) {
                final field = find.byKey(ValueKey(search));
                final surface = _box(field);
                final box = tester.getRect(surface);
                final decoration =
                    tester.widget<DecoratedBox>(surface).decoration
                        as BoxDecoration;
                double fromStart(Finder part) => direction == TextDirection.ltr
                    ? tester.getRect(part).left - box.left
                    : box.right - tester.getRect(part).right;
                Finder within(Finder part) =>
                    find.descendant(of: field, matching: part);
                return (
                  box: box,
                  radius: (decoration.borderRadius! as BorderRadius).topLeft.x,
                  glyph: fromStart(within(find.byIcon(NfIcons.search))),
                  words: fromStart(within(find.byType(EditableText))),
                  disc: tester.getRect(
                    within(
                      find.descendant(
                        of: find.byType(NfIconButton),
                        matching: find.byKey(const ValueKey('nf.surface')),
                      ),
                    ),
                  ),
                );
              }

              final pill = drawn(search: true), form = drawn(search: false);
              expect(pill.radius, pill.box.height / 2, reason: why);
              expect(form.radius, preset.isTv ? 9 : 12, reason: why);
              expect(pill.box.width, form.box.width, reason: why);
              expect(
                [pill.box.height, form.box.height],
                preset.isTv ? [44, 36] : [form.box.height, form.box.height],
                reason: why,
              );
              expect([pill.glyph, form.glyph], [16, 14], reason: why);
              expect(pill.words - pill.glyph, form.words - form.glyph);
              final end = direction == TextDirection.ltr
                  ? pill.box.right - pill.disc.right
                  : pill.disc.left - pill.box.left;
              // A desktop's box is lower than the disc's 48 dp tap target, which
              // ends where the box does: the 32 dp disc is 8 dp in, not 6.
              final above = pill.disc.top - pill.box.top;
              expect(
                end,
                closeTo(preset.isTv || above > 8 ? above : 8, .01),
                reason: why,
              );
            }
          }
        }
      },
    );

    testWidgets(
      'off a TV the TextField\'s own node takes remoteTextFieldKeys: Down and Up leave it, Select brings the keyboard back (1D-5)',
      (tester) async {
        await pumpKit(
          tester,
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              NfButton(label: 'Above', onPressed: () {}, stopId: 'above'),
              NfTextField(controller: TextEditingController(), stopId: 'f'),
              NfButton(label: 'Below', onPressed: () {}, stopId: 'below'),
            ],
          ),
          preset: FormFactorPreset.desktop,
        );
        expect(
          tester.widget<EditableText>(find.byType(EditableText)).readOnly,
          isFalse,
        );
        await tester.tap(find.byType(TextField));
        await tester.pump();
        expect(focusedStopId(), 'f');
        await press(tester, 'D');
        expect(focusedStopId(), 'below');
        await press(tester, 'U');
        expect(focusedStopId(), 'f');
        await press(tester, 'U');
        expect(focusedStopId(), 'above');
        await press(tester, 'D');
        tester.testTextInput.log.clear();
        // Select finds the field's EditableText from the node's own context.
        await press(tester, 'O');
        expect(focusedStopId(), 'f');
        expect(
          tester.testTextInput.log.map((call) => call.method),
          contains('TextInput.show'),
        );
      },
    );

    testWidgets(
      'TV direct edit: editable in place, Left and Right move the caret, Down leaves, and OK asks for the keyboard, not an entry',
      (tester) async {
        final entry = _Recording();
        final c = TextEditingController(text: 'abc');
        await pumpKit(
          tester,
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              NfTextField(
                controller: c,
                autofocus: true,
                stopId: 'f',
                tvTextEntry: entry,
                tvDirectEdit: true,
              ),
              NfButton(label: 'Add', onPressed: () {}, stopId: 'add'),
            ],
          ),
          preset: FormFactorPreset.tv,
        );
        await tester.pumpAndSettle();
        expect(
          tester.widget<EditableText>(find.byType(EditableText)).readOnly,
          isFalse,
        );
        final caret = c.selection.baseOffset;
        await press(tester, 'L');
        expect([focusedStopId(), c.selection.baseOffset], ['f', caret - 1]);
        await press(tester, 'R');
        expect([focusedStopId(), c.selection.baseOffset], ['f', caret]);
        tester.testTextInput.log.clear();
        await press(tester, 'O');
        expect(entry.calls, isEmpty);
        expect(
          tester.testTextInput.log.map((call) => call.method),
          contains('TextInput.show'),
        );
        await press(tester, 'D');
        expect(focusedStopId(), 'add');
      },
    );

    testWidgets(
      'TV: OK asks the entry once however long it is held (1D Ruling 13), and all four arrows leave the field',
      (tester) async {
        final entry = _Recording()..next = 'universe';
        await pumpKit(
          tester,
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              NfButton(label: 'Above', onPressed: () {}, stopId: 'above'),
              const SizedBox(height: 12),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  NfButton(label: 'Back', onPressed: () {}, stopId: 'back'),
                  const SizedBox(width: 12),
                  SizedBox(
                    width: 300,
                    child: NfTextField(
                      controller: TextEditingController(),
                      autofocus: true,
                      stopId: 'f',
                      tvTextEntry: entry,
                    ),
                  ),
                  const SizedBox(width: 12),
                  NfButton(label: 'Add', onPressed: () {}, stopId: 'add'),
                ],
              ),
            ],
          ),
          preset: FormFactorPreset.tv,
        );
        await tester.pumpAndSettle();
        await hold(tester, 'O', repeats: 3);
        expect(entry.calls, hasLength(1));
        final visited = <String?>[];
        for (final key in ['U', 'D', 'R', 'L', 'L']) {
          await press(tester, key);
          visited.add(focusedStopId());
        }
        expect(visited, ['above', 'f', 'add', 'f', 'back']);
      },
    );

    testWidgets(
      'TV: the entry of the scope above, given the text, hint and label; what it confirms goes to onChanged, a null changes nothing, and the field\'s own entry wins',
      (tester) async {
        final scope = _Recording()..next = 'universe';
        final changes = <String>[];
        final c = TextEditingController(text: 'multi');
        await pumpKit(
          tester,
          TvTextEntryScope(
            entry: scope,
            child: Center(
              child: SizedBox(
                width: 300,
                child: NfTextField(
                  controller: c,
                  autofocus: true,
                  label: 'Repository address',
                  hint: 'Address',
                  onChanged: changes.add,
                ),
              ),
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        await tester.pumpAndSettle();
        await press(tester, 'O');
        await tester.pumpAndSettle();
        expect(scope.calls, [
          (
            initial: 'multi',
            hint: 'Address',
            title: 'Repository address',
            obscure: false,
            keyboardType: null,
            textInputAction: null,
          ),
        ]);
        expect(
          [c.text, changes],
          [
            'universe',
            ['universe'],
          ],
        );
        scope.next = null;
        await press(tester, 'O');
        await tester.pumpAndSettle();
        expect(
          [c.text, changes, scope.calls.length],
          [
            'universe',
            ['universe'],
            2,
          ],
        );
        final own = _Recording()..next = 'own';
        await pumpKit(
          tester,
          TvTextEntryScope(
            entry: scope,
            child: Center(
              child: SizedBox(
                width: 300,
                child: NfTextField(
                  controller: c,
                  autofocus: true,
                  tvTextEntry: own,
                ),
              ),
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        await tester.pumpAndSettle();
        await press(tester, 'O');
        await tester.pumpAndSettle();
        expect([own.calls.length, scope.calls.length, c.text], [1, 2, 'own']);
      },
    );

    testWidgets(
      'TV: the field hands its entry the kind of text it holds: obscure, the keyboard type and the keyboard\'s action (1D Rulings 60 and 61)',
      (tester) async {
        final entry = _Recording()..next = 'universe';
        await pumpKit(
          tester,
          Center(
            child: SizedBox(
              width: 300,
              child: NfTextField(
                controller: TextEditingController(text: 'secret'),
                autofocus: true,
                obscure: true,
                keyboardType: TextInputType.url,
                textInputAction: TextInputAction.search,
                tvTextEntry: entry,
              ),
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        await tester.pumpAndSettle();
        await press(tester, 'O');
        await tester.pumpAndSettle();
        expect(entry.calls, [
          (
            initial: 'secret',
            hint: null,
            title: null,
            obscure: true,
            keyboardType: TextInputType.url,
            textInputAction: TextInputAction.search,
          ),
        ]);
      },
    );

    // What Flutter does in place with the keyboard's action, once an entry has
    // confirmed the text (1D Ruling 63): next and previous move focus on, and
    // then every action, none included, calls onSubmitted with the text. A field
    // with no action has done.
    for (final (action, focus) in <(TextInputAction?, String)>[
      (null, 'b'),
      (TextInputAction.done, 'b'),
      (TextInputAction.search, 'b'),
      (TextInputAction.go, 'b'),
      (TextInputAction.send, 'b'),
      (TextInputAction.none, 'b'),
      (TextInputAction.next, 'c'),
      (TextInputAction.previous, 'a'),
    ]) {
      testWidgets(
        'TV: an entry confirms a field whose action is ${action?.name ?? 'not given'}: onSubmitted gets the text, and focus is on $focus',
        (tester) async {
          final entry = _Recording()..next = 'universe';
          final c = TextEditingController();
          final submitted = <String>[], changes = <String>[];
          await pumpKit(
            tester,
            threeFields(
              NfTextField(
                controller: c,
                stopId: 'b',
                autofocus: true,
                textInputAction: action,
                tvTextEntry: entry,
                onChanged: changes.add,
                onSubmitted: submitted.add,
              ),
            ),
            preset: FormFactorPreset.tv,
          );
          await tester.pumpAndSettle();
          await press(tester, 'O');
          await tester.pumpAndSettle();
          expect(
            [c.text, changes, submitted, focusedStopId()],
            [
              'universe',
              ['universe'],
              ['universe'],
              focus,
            ],
          );
        },
      );
    }

    testWidgets(
      'TV: an entry that is left without confirming does nothing: no text, no submit, no move, whatever the action',
      (tester) async {
        for (final action in [
          TextInputAction.done,
          TextInputAction.search,
          TextInputAction.next,
          TextInputAction.previous,
        ]) {
          final entry = _Recording();
          final c = TextEditingController(text: 'multi');
          final submitted = <String>[], changes = <String>[];
          await pumpKit(
            tester,
            threeFields(
              NfTextField(
                controller: c,
                stopId: 'b',
                autofocus: true,
                textInputAction: action,
                tvTextEntry: entry,
                onChanged: changes.add,
                onSubmitted: submitted.add,
              ),
            ),
            preset: FormFactorPreset.tv,
          );
          await tester.pumpAndSettle();
          await press(tester, 'O');
          await tester.pumpAndSettle();
          expect(entry.calls, hasLength(1), reason: action.name);
          expect(
            [c.text, changes, submitted, focusedStopId()],
            ['multi', <String>[], <String>[], 'b'],
            reason: action.name,
          );
        }
      },
    );

    testWidgets(
      'TV: an entry that closes in no frame of its own still gets its action done: a frame is asked for',
      (tester) async {
        final entry = _Recording()..next = 'universe';
        final c = TextEditingController(text: 'universe');
        final submitted = <String>[];
        await pumpKit(
          tester,
          threeFields(
            NfTextField(
              controller: c,
              stopId: 'b',
              autofocus: true,
              textInputAction: TextInputAction.search,
              tvTextEntry: entry,
              onSubmitted: submitted.add,
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        await tester.pumpAndSettle();
        // The key goes down and the entry answers, with nothing drawn since:
        // the answer changes no text and opens no route, so nothing else asks
        // for a frame.
        await tester.sendKeyDownEvent(
          LogicalKeyboardKey.select,
          platform: 'android',
        );
        await tester.sendKeyUpEvent(
          LogicalKeyboardKey.select,
          platform: 'android',
        );
        expect([entry.calls.length, submitted], [1, <String>[]]);
        expect(tester.binding.hasScheduledFrame, isTrue);
        await tester.pump();
        expect(submitted, ['universe']);
      },
    );

    testWidgets(
      'TV: next and previous move focus on only from the field: an entry that leaves focus elsewhere has it stay there, and the text is submitted all the same',
      (tester) async {
        final side = FocusNode(debugLabel: 'side');
        addTearDown(side.dispose);
        for (final action in [TextInputAction.next, TextInputAction.previous]) {
          final entry = _Elsewhere(side)..next = 'universe';
          final submitted = <String>[];
          await pumpKit(
            tester,
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                threeFields(
                  NfTextField(
                    controller: TextEditingController(),
                    stopId: 'b',
                    autofocus: true,
                    textInputAction: action,
                    tvTextEntry: entry,
                    onSubmitted: submitted.add,
                  ),
                ),
                NfButton(
                  label: 'Side',
                  onPressed: () {},
                  stopId: 'side',
                  focusNode: side,
                ),
              ],
            ),
            preset: FormFactorPreset.tv,
          );
          await tester.pumpAndSettle();
          await press(tester, 'O');
          await tester.pumpAndSettle();
          expect(entry.calls, 1, reason: action.name);
          expect(focusedStopId(), 'side', reason: action.name);
          expect(submitted, ['universe'], reason: action.name);
        }
      },
    );

    testWidgets(
      'TV: the same text confirmed again is submitted again, and changes nothing (a search field asked for the same search)',
      (tester) async {
        final entry = _Recording()..next = 'universe';
        final c = TextEditingController(text: 'universe');
        final submitted = <String>[], changes = <String>[];
        await pumpKit(
          tester,
          threeFields(
            NfTextField(
              controller: c,
              stopId: 'b',
              autofocus: true,
              textInputAction: TextInputAction.search,
              tvTextEntry: entry,
              onChanged: changes.add,
              onSubmitted: submitted.add,
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        await tester.pumpAndSettle();
        await press(tester, 'O');
        await tester.pumpAndSettle();
        expect(
          [c.text, changes, submitted],
          [
            'universe',
            <String>[],
            ['universe'],
          ],
        );
      },
    );

    testWidgets(
      'TV with no entry at all: OK opens the system entry panel, whose own field asks for the keyboard; what it confirms lands in the field, which stays read-only and has focus back (1D-14)',
      (tester) async {
        final c = TextEditingController();
        final changes = <String>[];
        await pumpKit(
          tester,
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              NfTextField(
                controller: c,
                autofocus: true,
                stopId: 'f',
                label: 'Address',
                hint: 'Paste a link',
                onChanged: changes.add,
              ),
              NfButton(label: 'Add', onPressed: () {}, stopId: 'add'),
            ],
          ),
          preset: FormFactorPreset.tv,
        );
        await tester.pumpAndSettle();
        // The page's field is the first EditableText on screen, and once the
        // panel is up the panel's is the last.
        bool pageFieldReadOnly() => tester
            .widget<EditableText>(find.byType(EditableText).first)
            .readOnly;
        final panel = find.byType(NfTvPanelSurface);
        expect(pageFieldReadOnly(), isTrue);
        expect(panel, findsNothing);
        tester.testTextInput.log.clear();
        await press(tester, 'O');
        await tester.pumpAndSettle();
        // The question is the field's label and hint, in a panel over a page
        // whose field is still read-only.
        expect(panel, findsOneWidget);
        expect(
          find.descendant(of: panel, matching: find.text('Address')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: panel, matching: find.text('Paste a link')),
          findsOneWidget,
        );
        expect(pageFieldReadOnly(), isTrue);
        final inPanel = tester.widget<EditableText>(
          find.byType(EditableText).last,
        );
        expect([inPanel.readOnly, inPanel.focusNode.hasFocus], [false, true]);
        expect(
          tester.testTextInput.log.map((call) => call.method),
          contains('TextInput.show'),
        );
        await tester.enterText(find.byType(EditableText).last, 'abc');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();
        expect(panel, findsNothing);
        expect(
          [c.text, changes, focusedStopId(), pageFieldReadOnly()],
          [
            'abc',
            ['abc'],
            'f',
            true,
          ],
        );
        // Back leaves the text as it was, and focus where it was, whatever the
        // panel holds: it is given different text first.
        await press(tester, 'O');
        await tester.pumpAndSettle();
        expect(panel, findsOneWidget);
        await tester.enterText(find.byType(EditableText).last, 'xyz');
        await press(tester, 'B');
        await tester.pumpAndSettle();
        expect(panel, findsNothing);
        expect(
          [c.text, changes, focusedStopId()],
          [
            'abc',
            ['abc'],
            'f',
          ],
        );
        await press(tester, 'D');
        expect([focusedStopId(), pageFieldReadOnly()], ['add', true]);
      },
    );

    testWidgets(
      'TV: an air mouse\'s click on the field, or on its box beside the text, asks the entry as OK does',
      (tester) async {
        final entry = _Recording()..next = 'abc';
        final c = TextEditingController();
        await pumpKit(
          tester,
          Center(
            child: SizedBox(
              width: 300,
              child: NfTextField(
                controller: c,
                tvTextEntry: entry,
                leading: NfIcons.search,
              ),
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        await tester.tap(find.byType(TextField), kind: PointerDeviceKind.mouse);
        await tester.pumpAndSettle();
        expect([entry.calls.length, c.text], [1, 'abc']);
        await tester.tap(
          find.byIcon(NfIcons.search),
          kind: PointerDeviceKind.mouse,
        );
        await tester.pumpAndSettle();
        expect(entry.calls.length, 2);
      },
    );

    testWidgets(
      'a tap beside the text, on the leading glyph, focuses the field and asks for the keyboard',
      (tester) async {
        await pumpKit(
          tester,
          Center(
            child: SizedBox(
              width: 300,
              child: NfTextField(
                controller: TextEditingController(),
                leading: NfIcons.search,
              ),
            ),
          ),
        );
        tester.testTextInput.log.clear();
        await tester.tap(find.byIcon(NfIcons.search));
        await tester.pump();
        expect(
          tester
              .widget<EditableText>(find.byType(EditableText))
              .focusNode
              .hasFocus,
          isTrue,
        );
        expect(
          tester.testTextInput.log.map((call) => call.method),
          contains('TextInput.show'),
        );
      },
    );

    testWidgets(
      'the clear disc is stop <stopId>.clear: on a TV Right reaches it, and OK clears, puts focus back in the field and tells onChanged',
      (tester) async {
        final changes = <String>[];
        final c = TextEditingController();
        // The disc shows with the entry's text.
        await pumpKit(
          tester,
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 300,
                child: NfTextField(
                  controller: c,
                  autofocus: true,
                  stopId: 'f',
                  clearLabel: 'Clear',
                  tvTextEntry: _Recording()..next = 'lum',
                  onChanged: changes.add,
                ),
              ),
              NfButton(label: 'Add', onPressed: () {}, stopId: 'add'),
            ],
          ),
          preset: FormFactorPreset.tv,
        );
        await tester.pumpAndSettle();
        await press(tester, 'O');
        await tester.pumpAndSettle();
        await press(tester, 'R');
        await tester.pumpAndSettle();
        expect(focusedStopId(), 'f.clear');
        // Focused, the disc is a TV control: white, a black cross, ×1.1.
        expect(
          [
            surfaceColor(tester, _discSurface()),
            tester.widget<Icon>(find.byIcon(NfIcons.close)).color,
            visualScale(tester, _clearDisc()),
          ],
          [_white, const Color(0xFF000000), 1.1],
        );
        await press(tester, 'O');
        await tester.pumpAndSettle();
        expect(
          [c.text, focusedStopId(), changes],
          [
            '',
            'f',
            ['lum', ''],
          ],
        );
        // Hidden again, and still there, so its place in the order holds.
        expect(_clearDisc(), findsNothing);
        expect(_clearDisc(skipOffstage: false), findsOneWidget);
        // With no stop, which the engine's recovery would bring focus back
        // to, the field takes focus back itself.
        await pumpKit(
          tester,
          Center(
            child: SizedBox(
              width: 300,
              child: NfTextField(
                controller: TextEditingController(text: 'lum'),
                autofocus: true,
                clearLabel: 'Clear',
              ),
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        await tester.pumpAndSettle();
        FocusNode field() =>
            tester.widget<EditableText>(find.byType(EditableText)).focusNode;
        await press(tester, 'R');
        expect(field().hasFocus, isFalse);
        await press(tester, 'O');
        await tester.pumpAndSettle();
        expect(field().hasFocus, isTrue);
      },
    );

    testWidgets(
      'a desktop box stays 44 dp as the clear disc comes in: its 48 dp target overflows instead, and the 32 dp disc sits 14 dp from the end',
      (tester) async {
        final c = TextEditingController();
        await pumpKit(
          tester,
          Center(
            child: SizedBox(
              width: 300,
              child: NfTextField(controller: c, clearLabel: 'Clear'),
            ),
          ),
          preset: FormFactorPreset.desktop,
        );
        final box = _box(find.byType(NfTextField));
        expect(tester.getSize(box).height, 44);
        await tester.enterText(find.byType(TextField), 'lum');
        await tester.pump();
        final disc = _discSurface();
        expect(
          [
            tester.getSize(box).height,
            tester.getSize(_clearDisc()),
            tester.getSize(disc),
            tester.getRect(box).right - tester.getRect(disc).right,
          ],
          [44, const Size(48, 48), const Size(32, 32), 14],
        );
      },
    );

    testWidgets(
      'the clear disc keeps its place among ordered stops: in a row, text typed after mount gives f, f.clear, add, f.clear, f (1C Ruling 68)',
      (tester) async {
        await pumpKit(
          tester,
          Center(
            child: FocusGroup(
              id: 'g',
              kind: FocusGroupKind.row,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 300,
                    child: NfTextField(
                      controller: TextEditingController(),
                      stopId: 'f',
                      clearLabel: 'Clear',
                      autofocus: true,
                      tvTextEntry: _Recording()..next = 'lum',
                    ),
                  ),
                  const SizedBox(width: 12),
                  NfButton(label: 'Add', stopId: 'add', onPressed: () {}),
                ],
              ),
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        await tester.pumpAndSettle();
        // With no text the disc's stop is there, and takes no focus.
        await press(tester, 'R');
        expect(focusedStopId(), 'add');
        await press(tester, 'L');
        expect(focusedStopId(), 'f');
        await press(tester, 'O');
        await tester.pumpAndSettle();
        final visits = <String?>[focusedStopId()];
        for (final key in ['R', 'R', 'L', 'L']) {
          await press(tester, key);
          await tester.pumpAndSettle();
          visits.add(focusedStopId());
        }
        expect(visits, ['f', 'f.clear', 'add', 'f.clear', 'f']);
      },
    );

    testWidgets(
      'in a list the disc comes after its field, so Down from the last stop never reaches it (1C Ruling 68)',
      (tester) async {
        await pumpKit(
          tester,
          FocusGroup(
            id: 'page',
            kind: FocusGroupKind.list,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                NfButton(
                  label: 'Top',
                  stopId: 'top',
                  autofocus: true,
                  onPressed: () {},
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: 300,
                  child: NfTextField(
                    controller: TextEditingController(),
                    stopId: 'f',
                    clearLabel: 'Clear',
                    tvTextEntry: _Recording()..next = 'lum',
                  ),
                ),
                const SizedBox(height: 12),
                NfButton(label: 'Bottom', stopId: 'bottom', onPressed: () {}),
              ],
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        await tester.pumpAndSettle();
        await press(tester, 'D O');
        await tester.pumpAndSettle();
        final visits = <String?>[focusedStopId()];
        for (final key in ['D', 'D', 'D', 'U', 'U']) {
          await press(tester, key);
          await tester.pumpAndSettle();
          visits.add(focusedStopId());
        }
        expect(visits, ['f', 'f.clear', 'bottom', 'bottom', 'f.clear', 'f']);
      },
    );

    testWidgets(
      'the clear disc is an NfIconButton of the veil style, NfSizes.clearDisc across, 32 dp, white 8 % (#262626 on the field) with a 16 dp cross, and is mounted but hidden without text; on a TV, 28 dp with a 12 dp cross, on the white field it is black 8 % with a black cross (1C Rulings 41 and 68; 1C-11 review)',
      (tester) async {
        final c = TextEditingController();
        await pumpKit(
          tester,
          _framed(
            SizedBox(
              width: 280,
              child: NfTextField(controller: c, clearLabel: 'Clear'),
            ),
            width: 320,
          ),
          preset: FormFactorPreset.desktop,
        );
        expect(_clearDisc(), findsNothing);
        expect(_clearDisc(skipOffstage: false), findsOneWidget);
        // Hidden, it takes no room: the text runs to the box's 14 dp padding.
        expect(
          tester.getRect(_box(find.byType(NfTextField))).right -
              tester.getRect(find.byType(TextField)).right,
          14,
        );
        c.text = 'lum';
        await tester.pump();
        // The icon button's veil, named by the label (1C-11 review).
        final button = tester.widget<NfIconButton>(
          find.ancestor(of: _clearDisc(), matching: find.byType(NfIconButton)),
        );
        expect(
          [button.style, button.icon, button.tooltip, button.onWhite],
          [NfIconButtonStyle.veil, NfIcons.close, 'Clear', false],
        );
        final disc = _discSurface();
        expect(tester.getSize(disc), const Size(32, 32));
        expectColor(surfaceColor(tester, disc)!, 0x14FFFFFF);
        // 4 dp in from the disc's start, level with its middle: clear of the
        // cross.
        expectColor(
          await _pixel(tester, tester.getCenter(disc) - const Offset(12, 0)),
          0xFF262626,
        );
        expect(
          [
            tester.getSize(
              find.descendant(
                of: _clearDisc(),
                matching: find.byIcon(NfIcons.close),
              ),
            ),
            tester.widget<Icon>(find.byIcon(NfIcons.close)).color,
          ],
          [const Size(16, 16), const Color(0xFFF5F5F5)],
        );
        await pumpKit(
          tester,
          Center(
            child: SizedBox(
              width: 300,
              child: NfTextField(
                controller: TextEditingController(text: 'lum'),
                clearLabel: 'Clear',
                autofocus: true,
              ),
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        await tester.pumpAndSettle();
        // The TV-Search board's 56 px disc and the small cross, 24 px.
        expect(tester.getSize(_discSurface()), const Size(28, 28));
        expect(
          tester.getSize(
            find.descendant(
              of: _clearDisc(),
              matching: find.byIcon(NfIcons.close),
            ),
          ),
          const Size(12, 12),
        );
        expectColor(surfaceColor(tester, _discSurface())!, 0x14000000);
        expect(
          tester.widget<Icon>(find.byIcon(NfIcons.close)).color,
          const Color(0xFF000000),
        );
      },
    );

    testWidgets(
      'TV error: in the focused white box the outline and the glyph are #B3261E, and the message on the page stays #FF8A8A (1C Ruling 69)',
      (tester) async {
        for (final focused in [true, false]) {
          await pumpKit(
            tester,
            Center(
              child: SizedBox(
                width: 300,
                child: NfTextField(
                  controller: TextEditingController(text: 'not a url'),
                  error: 'Not a URL',
                  autofocus: focused,
                ),
              ),
            ),
            preset: FormFactorPreset.tv,
          );
          await tester.pumpAndSettle();
          final inBox = focused
              ? const Color(0xFFB3261E)
              : const Color(0xFFFF8A8A);
          final o = _outline(tester, find.byType(NfTextField));
          expect(
            [
              surfaceColor(tester, find.byType(NfTextField)),
              o.color,
              o.width,
              tester.widget<Icon>(find.byIcon(NfIcons.alert)).color,
              tester.widget<Text>(find.text('Not a URL')).style!.color,
            ],
            [
              focused ? _white : const Color(0xFF141414),
              inBox,
              2,
              inBox,
              const Color(0xFFFF8A8A),
            ],
            reason: focused ? 'focused' : 'at rest',
          );
        }
      },
    );

    testWidgets(
      "Enter on a hardware keyboard leaves the focus in a field that is done; an on-screen keyboard's key puts it away",
      (tester) async {
        addTearDown(tester.view.resetViewInsets);
        for (final (action, keyboard, stays) in [
          (TextInputAction.done, 0.0, true),
          (TextInputAction.done, 300.0, false),
          // A field that names no action has done.
          (null, 0.0, true),
          (null, 300.0, false),
        ]) {
          tester.view.viewInsets = FakeViewPadding(bottom: keyboard);
          final submitted = <String>[];
          final node = FocusNode();
          addTearDown(node.dispose);
          await pumpKit(
            tester,
            NfTextField(
              key: ValueKey((action, keyboard)),
              controller: TextEditingController(),
              focusNode: node,
              textInputAction: action,
              onSubmitted: submitted.add,
            ),
          );
          await tester.enterText(find.byType(EditableText), 'dns.example');
          await tester.testTextInput.receiveAction(TextInputAction.done);
          await tester.pump();
          expect(submitted, ['dns.example'], reason: '$action, $keyboard');
          expect(node.hasPrimaryFocus, stays, reason: '$action, $keyboard');
        }
      },
    );

    testWidgets(
      'an address runs from left to right in Arabic too, at the start of the field',
      (tester) async {
        for (final (type, direction, align) in [
          (TextInputType.url, TextDirection.ltr, TextAlign.end),
          (TextInputType.text, TextDirection.rtl, TextAlign.start),
        ]) {
          await pumpKit(
            tester,
            NfTextField(
              key: ValueKey(type),
              controller: TextEditingController(text: 'https://dns.example/'),
              hint: 'https://…',
              keyboardType: type,
            ),
            direction: TextDirection.rtl,
          );
          final text = tester.state<EditableTextState>(
            find.byType(EditableText),
          );
          expect(text.renderEditable.textDirection, direction, reason: '$type');
          expect(text.widget.textAlign, align, reason: '$type');
        }
      },
    );

    testWidgets(
      'autocorrect and suggestions are off for obscure fields and for url, email and visible-password keyboards (1C Ruling 71)',
      (tester) async {
        for (final (obscure, type, corrects) in [
          (false, null, true),
          (false, TextInputType.text, true),
          (true, null, false),
          (false, TextInputType.url, false),
          (false, TextInputType.emailAddress, false),
          (false, TextInputType.visiblePassword, false),
        ]) {
          await pumpKit(
            tester,
            Center(
              child: SizedBox(
                width: 300,
                child: NfTextField(
                  controller: TextEditingController(),
                  obscure: obscure,
                  keyboardType: type,
                ),
              ),
            ),
          );
          final field = tester.widget<TextField>(find.byType(TextField));
          expect(
            [field.autocorrect, field.enableSuggestions],
            [corrects, corrects],
            reason: 'obscure $obscure, keyboard $type',
          );
        }
      },
    );

    testWidgets(
      'the field\'s node carries its error: invalid, with the message as its hint (1C Ruling 72)',
      (tester) async {
        final handle = tester.ensureSemantics();
        for (final error in ['Not a URL', null]) {
          await pumpKit(
            tester,
            Center(
              child: SizedBox(
                width: 300,
                child: NfTextField(
                  controller: TextEditingController(text: 'x'),
                  label: 'Address',
                  error: error,
                ),
              ),
            ),
          );
          expect(
            tester.getSemantics(find.byType(EditableText)),
            isSemantics(
              isTextField: true,
              label: 'Address',
              hint: error ?? '',
              validationResult: error == null
                  ? ui.SemanticsValidationResult.none
                  : ui.SemanticsValidationResult.invalid,
            ),
            reason: '$error',
          );
        }
        handle.dispose();
      },
    );

    testWidgets(
      'TV: a read-only field offers a screen reader a tap, which opens the entry (1C Ruling 72)',
      (tester) async {
        final handle = tester.ensureSemantics();
        final entry = _Recording()..next = 'abc';
        final c = TextEditingController();
        await pumpKit(
          tester,
          Center(
            child: SizedBox(
              width: 300,
              child: NfTextField(
                controller: c,
                label: 'Address',
                stopId: 'f',
                tvTextEntry: entry,
              ),
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        expect(
          tester.getSemantics(find.byType(EditableText)),
          isSemantics(isTextField: true, isReadOnly: true, hasTapAction: true),
        );
        tester.semantics.tap(find.semantics.byLabel('Address'));
        await tester.pumpAndSettle();
        expect([entry.calls.length, c.text, focusedStopId()], [1, 'abc', 'f']);
        handle.dispose();
      },
    );

    testWidgets(
      'turning the label on and off keeps the EditableText, its focus and its keyboard (1C Ruling 72)',
      (tester) async {
        final label = ValueNotifier<String?>(null);
        addTearDown(label.dispose);
        final c = TextEditingController();
        await pumpKit(
          tester,
          Center(
            child: SizedBox(
              width: 300,
              child: ValueListenableBuilder<String?>(
                valueListenable: label,
                builder: (context, value, _) =>
                    NfTextField(controller: c, label: value),
              ),
            ),
          ),
        );
        await tester.tap(find.byType(TextField));
        await tester.pump();
        final before = tester.state<EditableTextState>(
          find.byType(EditableText),
        );
        for (final value in ['Address', null]) {
          label.value = value;
          await tester.pump();
          final after = tester.state<EditableTextState>(
            find.byType(EditableText),
          );
          expect(
            [identical(before, after), after.widget.focusNode.hasFocus],
            [true, true],
            reason: '$value',
          );
        }
      },
    );

    testWidgets(
      'TV: OK while the entry is open asks nothing more, so two in one frame open one entry, and the next OK after it closes asks again',
      (tester) async {
        final entry = _Pending();
        final c = TextEditingController();
        await pumpKit(
          tester,
          Center(
            child: SizedBox(
              width: 300,
              child: NfTextField(
                controller: c,
                autofocus: true,
                tvTextEntry: entry,
              ),
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        await tester.pumpAndSettle();
        for (var i = 0; i < 2; i++) {
          await tester.sendKeyDownEvent(
            LogicalKeyboardKey.select,
            platform: 'android',
          );
          await tester.sendKeyUpEvent(
            LogicalKeyboardKey.select,
            platform: 'android',
          );
        }
        expect(entry.asked, hasLength(1));
        entry.asked.single.complete('lum');
        await tester.pumpAndSettle();
        expect(c.text, 'lum');
        await press(tester, 'O');
        expect(entry.asked, hasLength(2));
      },
    );
  });
}

/// An entry that stays open until the test answers through [asked].
class _Pending implements TvTextEntry {
  final List<Completer<String?>> asked = [];
  @override
  Future<String?> edit(
    BuildContext context, {
    required String initial,
    String? hint,
    String? title,
    String? submitLabel,
    bool obscure = false,
    TextInputType? keyboardType,
    TextInputAction? textInputAction,
  }) {
    final answer = Completer<String?>();
    asked.add(answer);
    return answer.future;
  }
}

/// The clear disc of the field on screen: the control named by the clear
/// label. [skipOffstage] false finds it while it is hidden too.
Finder _clearDisc({bool skipOffstage = true}) => find.byWidgetPredicate(
  (w) => w is NfInteractive && w.tooltip == 'Clear',
  skipOffstage: skipOffstage,
);

/// The box that paints the clear disc.
Finder _discSurface() => find.descendant(
  of: _clearDisc(),
  matching: find.byKey(const ValueKey<String>('nf.surface')),
);

/// The white of a focused TV control.
const Color _white = Color(0xFFF5F5F5);

/// What a field asked its entry for.
typedef _Asked = ({
  String initial,
  String? hint,
  String? title,
  bool obscure,
  TextInputType? keyboardType,
  TextInputAction? textInputAction,
});

/// An entry that puts focus on [elsewhere] and then answers [next]: one that
/// leaves focus off the field that asked.
class _Elsewhere implements TvTextEntry {
  _Elsewhere(this.elsewhere);

  final FocusNode elsewhere;
  String? next;
  int calls = 0;

  @override
  Future<String?> edit(
    BuildContext context, {
    required String initial,
    String? hint,
    String? title,
    String? submitLabel,
    bool obscure = false,
    TextInputType? keyboardType,
    TextInputAction? textInputAction,
  }) async {
    calls++;
    elsewhere.requestFocus();
    return next;
  }
}

/// An entry that answers [next] and notes each question it is asked.
class _Recording implements TvTextEntry {
  String? next;
  final List<_Asked> calls = [];
  @override
  Future<String?> edit(
    BuildContext context, {
    required String initial,
    String? hint,
    String? title,
    String? submitLabel,
    bool obscure = false,
    TextInputType? keyboardType,
    TextInputAction? textInputAction,
  }) async {
    calls.add((
      initial: initial,
      hint: hint,
      title: title,
      obscure: obscure,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
    ));
    return next;
  }
}

/// The box that paints [field]'s fill and outline.
Finder _box(Finder field) => find
    .descendant(
      of: field,
      matching: find.byKey(const ValueKey<String>('nf.surface')),
    )
    .first;

/// The outline of [f]'s surface: one side all round, as `Border.all` draws it.
({Color color, double width}) _outline(WidgetTester tester, Finder f) {
  final border = surfaceBorder(tester, f)! as Border;
  expect(border.isUniform, isTrue);
  return (color: border.top.color, width: border.top.width);
}

/// The frame of the tests that read pixels: a black box with the control in
/// its middle.
final GlobalKey _frame = GlobalKey();

Widget _framed(Widget control, {double width = 200, double height = 100}) =>
    Center(
      child: RepaintBoundary(
        key: _frame,
        child: ColoredBox(
          color: const Color(0xFF000000),
          child: SizedBox(
            width: width,
            height: height,
            child: Center(child: control),
          ),
        ),
      ),
    );

/// The colour of the pixel of the frame that [at], a point of the screen, is
/// in, as it is drawn now.
Future<Color> _pixel(WidgetTester tester, Offset at) async {
  final boundary =
      _frame.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final local = at - tester.getTopLeft(find.byKey(_frame));
  late Color colour;
  await tester.runAsync(() async {
    final image = await boundary.toImage();
    final data = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    final index = (local.dy.floor() * image.width + local.dx.floor()) * 4;
    colour = Color.fromARGB(
      data.getUint8(index + 3),
      data.getUint8(index),
      data.getUint8(index + 1),
      data.getUint8(index + 2),
    );
    image.dispose();
  });
  return colour;
}

/// A node that says it has focus, so a still frame can show two focused
/// fields.
class _HeldFocus extends FocusNode {
  @override
  bool get hasFocus => true;
}

/// The golden's specimen.
///
/// - Chips: at rest, selected, with an icon, disabled, and disabled while
///   selected.
/// - Fields: at rest with a label, a leading glyph, a hint and a helper; under
///   a pointer; focused, with the clear disc; in error; validating; and
///   focused on a TV.
///
/// A golden is one still frame, and only one node can have focus and one mouse
/// be in one place. So the focused field takes focus as it builds, and after
/// the first frame a mouse of the specimen's own stays over the hovered field
/// until the test ends. The TV field sits in a scope that is a TV, on every
/// preset, and its node says it has focus. On the TV preset every field and
/// chip is a TV's.
class _ChipFieldSpecimen extends StatefulWidget {
  const _ChipFieldSpecimen();

  @override
  State<_ChipFieldSpecimen> createState() => _ChipFieldSpecimenState();
}

class _ChipFieldSpecimenState extends State<_ChipFieldSpecimen> {
  final GlobalKey _hovered = GlobalKey();
  final FocusNode _tvFocus = _HeldFocus();
  final List<TextEditingController> _texts = [
    for (final text in [
      '',
      '',
      'universe',
      'not a url',
      '9f3c1a7e5b2d',
      'universe',
    ])
      TextEditingController(text: text),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _hover());
  }

  @override
  void dispose() {
    _tvFocus.dispose();
    for (final text in _texts) {
      text.dispose();
    }
    super.dispose();
  }

  void _hover() {
    if (!mounted) return;
    final box = _hovered.currentContext!.findRenderObject()! as RenderBox;
    final at = box.localToGlobal(box.size.center(Offset.zero));
    final mouse = TestPointer(951, PointerDeviceKind.mouse, 951);
    final pointers = GestureBinding.instance
      ..handlePointerEvent(mouse.addPointer(location: at))
      ..handlePointerEvent(mouse.hover(at));
    addTearDown(() => pointers.handlePointerEvent(mouse.removePointer()));
  }

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 12);
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              NfChip(label: 'Action', onSelected: (_) {}),
              NfChip(label: 'Drama', selected: true, onSelected: (_) {}),
              NfChip(label: 'Movies', icon: NfIcons.film, onSelected: (_) {}),
              const NfChip(label: 'Anime', enabled: false),
              const NfChip(label: 'Live', selected: true, enabled: false),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: 320,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                NfTextField(
                  controller: _texts[0],
                  label: 'Repository address',
                  hint: 'Address or shortcode',
                  leading: NfIcons.search,
                  helper: 'Paste a repository URL',
                ),
                gap,
                NfTextField(
                  key: _hovered,
                  controller: _texts[1],
                  hint: 'Under a pointer',
                ),
                gap,
                NfTextField(
                  controller: _texts[2],
                  autofocus: true,
                  clearLabel: 'Clear',
                ),
                gap,
                NfTextField(controller: _texts[3], error: 'Not a URL'),
                gap,
                NfTextField(controller: _texts[4], validating: true),
                gap,
                InputModalityScope(
                  television: true,
                  child: NfTextField(
                    controller: _texts[5],
                    focusNode: _tvFocus,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
