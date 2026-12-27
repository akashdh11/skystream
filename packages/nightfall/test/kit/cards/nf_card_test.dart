import 'dart:ui' as ui;

import 'package:flutter/gestures.dart'
    show PointerDeviceKind, kSecondaryMouseButton;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart'
    show
        ContainerLayer,
        Layer,
        OffsetLayer,
        PictureLayer,
        RenderParagraph,
        RenderRepaintBoundary;
import 'package:flutter/services.dart'
    show
        HardwareKeyboard,
        KeyDownEvent,
        KeyUpEvent,
        LogicalKeyboardKey,
        PhysicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show
        FocusStop,
        FormFactor,
        InputModalityScope,
        NfButton,
        NfButtonSize,
        NfIconButton,
        NfIconButtonStyle,
        NfIcons,
        NfInteractive,
        NfLettersFeet,
        kFocusRevealCurve,
        nfCaps;
import 'package:nightfall/src/kit/cards/nf_caption_lines.dart';
import 'package:nightfall/src/kit/cards/nf_card.dart';
import 'package:nightfall/src/kit/cards/nf_card_badge.dart';
import 'package:nightfall/src/kit/interaction/nf_focus_ring.dart'
    show NfFocusRing, NfRingPlacement;
import 'package:nightfall/src/tokens/nf_type.dart' show scaledLineHeight;
import 'package:sky_test/sky_test.dart';

import '../../support/kit_harness.dart';
import '../../support/probes.dart';

const art = ColoredBox(
  color: Color(0xFF335577),
); // the artwork slot; 1F's NfArtwork.expand goes here
Finder artBox() => find.byKey(const ValueKey('nf.art'));
void main() {
  testWidgets(
    'fixed art sizes per device; the ring wraps the art only; focus never scales; nothing clips the ring',
    (tester) async {
      for (final (preset, size) in [
        (FormFactorPreset.phonePortrait, const Size(112, 168)),
        (FormFactorPreset.desktop, const Size(176, 264)),
        (FormFactorPreset.tv, const Size(112, 168)),
      ]) {
        await pumpKit(
          tester,
          NfPosterCard(artwork: art, title: 'Low Orbit', onTap: () {}),
          preset: preset,
        );
        expect(tester.getSize(artBox()), size, reason: preset.name);
      }
      await pumpKit(
        tester,
        NfPosterCard(
          artwork: art,
          title: 'Low Orbit',
          onTap: () {},
          autofocus: true,
        ),
        preset: FormFactorPreset.desktop,
      );
      await press(tester, 'R');
      expect(
        [
          ringVisible(tester, find.byType(NfPosterCard)),
          visualScale(tester, artBox()),
        ],
        [true, 1.0],
      );
      expect(
        find.descendant(of: find.byType(NfFocusRing), matching: artBox()),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(NfFocusRing),
          matching: find.text('Low Orbit'),
        ),
        findsNothing,
      );
      expect(
        find.ancestor(
          of: find.byType(NfFocusRing),
          matching: find.byType(ClipRRect),
        ),
        findsNothing,
      );
      expect(
        (tester.widget<InkWell>(find.byType(InkWell)).customBorder!
                as NfArtInkBorder)
            .artHeight,
        264,
      ); // IX-07
    },
  );
  testWidgets(
    'hover: posters ×1.05, 16:9 ×1.03, pointer only (IX-23); TV: caption #CCCCCC → #F5F5F5 and no hover scale (IX-14)',
    (tester) async {
      await pumpKit(
        tester,
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            NfPosterCard(artwork: art, title: 'A', onTap: () {}),
            NfWideCard(artwork: art, title: 'B', onTap: () {}),
          ],
        ),
        preset: FormFactorPreset.desktop,
      );
      await hover(tester, find.byType(NfPosterCard));
      await tester.pumpAndSettle();
      expect(
        visualScale(
          tester,
          find.descendant(of: find.byType(NfPosterCard), matching: artBox()),
        ),
        1.05,
      );
      await hover(tester, find.byType(NfWideCard));
      await tester.pumpAndSettle();
      expect(
        visualScale(
          tester,
          find.descendant(of: find.byType(NfWideCard), matching: artBox()),
        ),
        1.03,
      );
      await pumpKit(
        tester,
        Center(
          child: NfPosterCard(artwork: art, title: 'Low Orbit', onTap: () {}),
        ),
        preset: FormFactorPreset.tv,
      ); // a bare card fills the screen under the earlier mouse (1C Ruling 86)
      expect(
        tester.widget<Text>(find.text('Low Orbit')).style!.color,
        const Color(0xFFCCCCCC),
      );
      await pumpKit(
        tester,
        NfPosterCard(
          artwork: art,
          title: 'Low Orbit',
          onTap: () {},
          autofocus: true,
        ),
        preset: FormFactorPreset.tv,
      );
      await tester.pumpAndSettle();
      expect(
        [
          tester.widget<Text>(find.text('Low Orbit')).style!.color,
          ringVisible(tester, find.byType(NfPosterCard)),
        ],
        [const Color(0xFFF5F5F5), true],
      );
      await hover(tester, find.byType(NfPosterCard));
      expect(visualScale(tester, artBox()), 1.0);
    },
  );
  testWidgets('progress bar on the art; sizes of the wide variants', (
    tester,
  ) async {
    await pumpKit(
      tester,
      NfWideCard(
        artwork: art,
        title: 'Glass Harbor',
        progress: .34,
        onTap: () {},
        size: NfWideCardSize.continueWatching,
      ),
    );
    expect(tester.getSize(artBox()), const Size(232, 130));
    final track = tester.getRect(find.byKey(const ValueKey('nf.bar'))),
        fill = tester.getRect(find.byKey(const ValueKey('nf.barFill')));
    expect(
      [
        track.height,
        track.left - tester.getRect(artBox()).left,
        fill.width / track.width,
      ],
      [4, 0, closeTo(.34, .01)],
    );
    expect(
      tester.widget<ColoredBox>(find.byKey(const ValueKey('nf.barFill'))).color,
      const Color(0xFFE6E6E6),
    );
  });
  testWidgets(
    'right click passes the pointer (IX-20); one labelled button; Reduce Motion drops the hover scale',
    (tester) async {
      final handle = tester.ensureSemantics();
      Offset? at;
      await pumpKit(
        tester,
        NfPosterCard(
          artwork: art,
          title: 'Low Orbit',
          subtitle: '2024',
          onTap: () {},
          onOptions: (p) => at = p,
        ),
        preset: FormFactorPreset.desktop,
        reduceMotion: true,
      );
      await tester.tapAt(
        tester.getCenter(artBox()),
        buttons: kSecondaryMouseButton,
        kind: PointerDeviceKind.mouse,
      ); // the art sits under the ink (1C Ruling 58)
      expect(at, tester.getCenter(artBox()));
      expect(
        tester.getSemantics(find.byType(NfPosterCard)),
        isSemantics(
          isButton: true,
          label: 'Low Orbit\n2024',
          hasTapAction: true,
          hasLongPressAction: true,
        ),
      );
      await hover(tester, find.byType(NfPosterCard));
      await tester.pumpAndSettle();
      expect(visualScale(tester, artBox()), 1.0);
      handle.dispose();
    },
  );
  kitGolden(
    'nf_card',
    () => const _CardSpecimen(),
  ); // poster and wide: rest, keyboard focus, TV focus, progress, long titles

  // Plan 3C, Task 3C-3 (Rulings 3C-17 and 3C-34): badges, the ⋯, the hover
  // line, a width and caption lines.

  testWidgets(
    "badges sit in a row at the art's top start, inset by cardBarInset and 4 dp apart, and at the top right in RTL",
    (tester) async {
      for (final (preset, inset, gap) in [
        (FormFactorPreset.phonePortrait, 10.0, 4.0),
        (FormFactorPreset.desktop, 12.0, 4.0),
        (FormFactorPreset.tv, 9.0, 3.0), // tvPx(18) and tvPx(6)
      ]) {
        for (final direction in TextDirection.values) {
          final why = '${preset.name} ${direction.name}';
          await pumpKit(
            tester,
            Center(
              child: NfPosterCard(
                artwork: art,
                title: 'Low Orbit',
                badges: const [
                  NfCardBadge(label: 'New'),
                  NfCardBadge(label: '4K'),
                ],
                onTap: () {},
              ),
            ),
            preset: preset,
            direction: direction,
          );
          final badges = find.byType(NfCardBadge);
          expect(badges, findsNWidgets(2), reason: why);
          final drawn = tester.getRect(artBox());
          final first = tester.getRect(badges.at(0));
          final second = tester.getRect(badges.at(1));
          expect(
            [first.top - drawn.top, second.top - drawn.top],
            [inset, inset],
            reason: why,
          );
          expect(
            direction == TextDirection.ltr
                ? [first.left - drawn.left, second.left - first.right]
                : [drawn.right - first.right, first.left - second.right],
            [inset, gap],
            reason: why,
          );
          // On the art, in its clip and its scale, as the card bar is.
          expect(
            find.ancestor(of: badges.first, matching: artBox()),
            findsOneWidget,
            reason: why,
          );
        }
      }
    },
  );
  testWidgets(
    'a badge longer than its art is drawn smaller before it is cut, and never runs past the art; one after it keeps its size',
    (tester) async {
      Future<(Rect, Rect, double)> pump(
        List<NfCardBadge> badges,
        TextDirection direction,
        FormFactorPreset preset,
        double width,
      ) async {
        await pumpKit(
          tester,
          Center(
            child: NfPosterCard(
              artwork: art,
              title: 'Low Orbit',
              width: width,
              badges: badges,
              onTap: () {},
            ),
          ),
          preset: preset,
          direction: direction,
        );
        final first = find.byType(NfCardBadge).first;
        final word = tester.renderObject<RenderParagraph>(
          find.descendant(of: first, matching: find.byType(RichText)),
        );
        expect(tester.takeException(), isNull);
        return (
          tester.getRect(artBox()),
          tester.getRect(first),
          // Across: the depth of a drawing keeps its scale of 1.
          word.didExceedMaxLines ? 0.0 : word.getTransformTo(null).entry(0, 0),
        );
      }

      for (final (preset, width) in [
        (FormFactorPreset.phonePortrait, 100.0),
        (FormFactorPreset.tv, 90.0),
      ]) {
        for (final direction in TextDirection.values) {
          final why = '${preset.name} ${direction.name}';
          final (_, short, whole) = await pump(
            const [NfCardBadge(label: 'New')],
            direction,
            preset,
            width,
          );
          // From a poster with room for it to one far too narrow.
          final sizes = <double>[];
          for (var narrow = 160.0; narrow >= 40; narrow -= 4) {
            final (drawn, long, size) = await pump(
              const [NfCardBadge(label: 'Finished today')],
              direction,
              preset,
              narrow,
            );
            expect(long.height, short.height, reason: '$why $narrow');
            expect(long.left, greaterThan(drawn.left), reason: '$why $narrow');
            expect(long.right, lessThan(drawn.right), reason: '$why $narrow');
            sizes.add(size / whole);
          }
          expect(sizes.first, 1, reason: why);
          expect(sizes.last, 0, reason: '$why: cut');
          expect(
            sizes,
            [...sizes]..sort((a, b) => b.compareTo(a)),
            reason: '$why: never larger where there is less room',
          );
          final smaller = [
            for (final size in sizes)
              if (size > 0 && size < 1) size,
          ];
          expect(smaller.length, greaterThan(2), reason: why);
          expect(smaller.last, inInclusiveRange(.62, .72), reason: why);
          final (drawn, cut, none) = await pump(
            const [
              NfCardBadge(label: 'Finished a long time ago'),
              NfCardBadge(label: '4K'),
            ],
            direction,
            preset,
            width,
          );
          expect(none, 0, reason: '$why: cut, and not smaller still');
          final second = tester.getRect(find.byType(NfCardBadge).last);
          expect(cut.overlaps(second), isFalse, reason: why);
          expect(second.left, greaterThan(drawn.left), reason: why);
          expect(second.right, lessThan(drawn.right), reason: why);
        }
      }
    },
  );

  // Plan 3S, Task 3S-1a (H5): the type badge of a hero's meta row.
  testWidgets(
    "an outlined badge has a neutral one's label and size, no fill, and a hairline in white at 32 %",
    (tester) async {
      for (final (preset, line) in [
        (FormFactorPreset.phonePortrait, 1.0),
        (FormFactorPreset.desktop, 1.0),
        (FormFactorPreset.tv, 0.75), // tvPx(1.5)
      ]) {
        final why = preset.name;
        await pumpKit(
          tester,
          const Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                NfCardBadge(label: 'Movie'),
                NfCardBadge(label: 'Movie', tone: NfCardBadgeTone.outlined),
              ],
            ),
          ),
          preset: preset,
        );
        final neutral = find.byType(NfCardBadge).first;
        final outlined = find.byType(NfCardBadge).last;
        expect(
          [
            surfaceColor(tester, outlined),
            surfaceBorder(tester, outlined),
            surfaceBorder(tester, neutral),
          ],
          [
            null,
            // badgeLineArt
            Border.all(color: const Color(0x52FFFFFF), width: line),
            null,
          ],
          reason: why,
        );
        expect(tester.getSize(outlined), tester.getSize(neutral), reason: why);
        final [filled, bare] = tester
            .widgetList<Text>(find.text('MOVIE'))
            .toList();
        expect(bare.style, filled.style, reason: why);
        expect(bare.style!.color, const Color(0xFFF5F5F5), reason: why);
      }
    },
  );
  testWidgets(
    'a badge reads its label through nfCaps; a live badge is danger with liveText',
    (tester) async {
      final handle = tester.ensureSemantics();
      final neutral = find.widgetWithText(NfCardBadge, 'NEW');
      final live = find.widgetWithText(NfCardBadge, 'LIVE');
      for (final (preset, size, radius, across, down) in [
        (FormFactorPreset.phonePortrait, 12.0, 8.0, 6.0, 2.0),
        (FormFactorPreset.desktop, 13.0, 8.0, 6.0, 2.0),
        // tvPx(8) × tvPx(3), at the TV's badge radius of 12 px.
        (FormFactorPreset.tv, 10.0, 6.0, 4.0, 1.5),
      ]) {
        await pumpKit(
          tester,
          const Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 8,
              children: [
                NfCardBadge(label: 'New'),
                NfCardBadge(label: 'Live', tone: NfCardBadgeTone.live),
              ],
            ),
          ),
          preset: preset,
        );
        final why = preset.name;
        // Drawn in capitals through nfCaps, never as given.
        expect(
          [
            find.text(nfCaps('New')).evaluate().length,
            find.text(nfCaps('Live')).evaluate().length,
            find.text('New').evaluate().length,
            find.text('Live').evaluate().length,
          ],
          [1, 1, 0, 0],
          reason: why,
        );
        TextStyle style(String text) =>
            tester.widget<Text>(find.text(text)).style!;
        expect(
          [
            style('NEW').fontSize,
            style('NEW').fontWeight,
            style('NEW').color,
            style('LIVE').fontWeight,
            style('LIVE').color,
          ],
          [
            size,
            FontWeight.w700,
            const Color(0xFFF5F5F5), // text-1
            FontWeight.w700,
            const Color(0xFF1A0505), // liveText
          ],
          reason: why,
        );
        expect(
          [surfaceColor(tester, neutral), surfaceColor(tester, live)],
          [
            const Color(0xFF141414), // surface2
            const Color(0xFFFF5D5D), // danger
          ],
          reason: why,
        );
        final decoration =
            tester
                    .widget<DecoratedBox>(
                      find.descendant(
                        of: neutral,
                        matching: find.byKey(const ValueKey('nf.surface')),
                      ),
                    )
                    .decoration
                as BoxDecoration;
        expect(decoration.borderRadius, BorderRadius.circular(radius));
        final label = tester.getRect(find.text('NEW'));
        final badge = tester.getRect(neutral);
        expect(
          [
            label.left - badge.left,
            badge.right - label.right,
            label.top - badge.top,
            badge.bottom - label.bottom,
          ],
          [across, across, down, down],
          reason: why,
        );
      }
      // The capitals are for the eye: a screen reader hears the label as it
      // is written.
      expect(tester.getSemantics(find.text('NEW')), isSemantics(label: 'New'));
      handle.dispose();
    },
  );
  testWidgets('a badge that says a name leaves its letters as they are', (
    tester,
  ) async {
    await pumpKit(
      tester,
      const Column(
        children: [
          NfCardBadge(label: 'Nimbus', caps: false),
          NfCardBadge(label: 'Movie'),
        ],
      ),
    );
    expect(find.text('Nimbus'), findsOneWidget);
    expect(find.text('MOVIE'), findsOneWidget);
    expect(
      tester.getSize(find.byType(NfCardBadge).first).height,
      tester.getSize(find.byType(NfCardBadge).last).height,
    );
  });

  testWidgets(
    'the ⋯ shows while a pointer is over the card, and on keyboard focus, when the form factor has a pointer',
    (tester) async {
      final handle = tester.ensureSemantics();
      final more = find.byType(NfIconButton);
      Widget page({bool autofocus = false}) => _Beside(
        child: NfPosterCard(
          artwork: art,
          title: 'Low Orbit',
          moreLabel: 'More options',
          onOptions: (_) {},
          onTap: () {},
          autofocus: autofocus,
        ),
      );
      await pumpKit(tester, page(), preset: FormFactorPreset.desktop);
      expect(more, findsNothing, reason: 'at rest');
      await hover(tester, find.byType(NfPosterCard));
      expect(more, findsOneWidget, reason: 'a pointer over the card');
      final button = tester.widget<NfIconButton>(more);
      expect(
        [button.icon, button.tooltip, button.style, button.size, button.stopId],
        [
          NfIcons.more,
          'More options',
          NfIconButtonStyle.floating,
          NfButtonSize.s,
          null,
        ],
      );
      // Outside the card's own control, whose ink well takes every pointer in
      // its box (nf_interactive.dart:225).
      expect(
        find.ancestor(of: more, matching: find.byType(NfInteractive)),
        findsNothing,
      );
      expect(
        tester.getSemantics(more),
        isSemantics(label: 'More options', isButton: true, hasTapAction: true),
      );
      await hover(tester, find.byKey(const ValueKey('away')));
      expect(more, findsNothing, reason: 'the pointer has left');
      // Keyboard focus: the ⋯ shows once focus does, and goes when a press
      // hides it.
      await pumpKit(
        tester,
        page(autofocus: true),
        preset: FormFactorPreset.desktop,
      );
      expect(more, findsNothing, reason: 'focus has not shown yet');
      await press(tester, 'R');
      expect(ringVisible(tester, find.byType(NfPosterCard)), isTrue);
      expect(more, findsOneWidget, reason: 'keyboard focus');
      await tester.tapAt(tester.getCenter(find.byKey(const ValueKey('away'))));
      await tester.pump();
      expect(more, findsNothing, reason: 'a press hid focus');
      // A phone with a mouse has a pointer too.
      await pumpKit(tester, page(), preset: FormFactorPreset.phonePortrait);
      expect(
        FormFactor.of(tester.element(find.byType(NfPosterCard))).hasPointer,
        isTrue,
        reason: 'the test mouse is connected',
      );
      await hover(tester, find.byType(NfPosterCard));
      await tester.pump();
      expect(more, findsOneWidget, reason: 'a phone with a mouse');
      handle.dispose();
    },
  );
  testWidgets(
    'the ⋯ never shows on a TV or without a pointer, and is never a focus stop',
    (tester) async {
      final more = find.byType(NfIconButton);
      Widget card({String? stopId, bool autofocus = false}) => NfPosterCard(
        artwork: art,
        title: stopId ?? 'Low Orbit',
        moreLabel: 'More options',
        onOptions: (_) {},
        onTap: () {},
        stopId: stopId,
        autofocus: autofocus,
      );
      // A phone with no mouse: keyboard focus shows, and no ⋯ is built.
      await pumpKit(
        tester,
        Center(child: card(autofocus: true)),
        preset: FormFactorPreset.phonePortrait,
      );
      await press(tester, 'R');
      expect(
        [
          FormFactor.of(tester.element(find.byType(NfPosterCard))).hasPointer,
          ringVisible(tester, find.byType(NfPosterCard)),
        ],
        [false, true],
      );
      expect(more, findsNothing, reason: 'no pointer');
      // A TV: focus shows from the first frame, and an air mouse is a pointer,
      // and neither builds one.
      await pumpKit(
        tester,
        Center(child: card(autofocus: true)),
        preset: FormFactorPreset.tv,
      );
      await tester.pumpAndSettle();
      await hover(tester, find.byType(NfPosterCard));
      await tester.pump();
      expect(
        FormFactor.of(tester.element(find.byType(NfPosterCard))).hasPointer,
        isTrue,
      );
      expect(more, findsNothing, reason: 'a TV');
      // A desktop: the ⋯ under the pointer is no stop, and neither Tab nor the
      // arrows ever reach it.
      await pumpKit(
        tester,
        Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 24,
            children: [
              card(stopId: 'a', autofocus: true),
              card(stopId: 'b'),
            ],
          ),
        ),
        preset: FormFactorPreset.desktop,
      );
      await hover(tester, find.widgetWithText(NfPosterCard, 'a'));
      expect(more, findsOneWidget, reason: 'the pointer is over a');
      expect(
        find.descendant(of: more, matching: find.byType(FocusStop)),
        findsNothing,
      );
      bool onMore() =>
          FocusManager.instance.primaryFocus?.context
              ?.findAncestorWidgetOfExactType<NfIconButton>() !=
          null;
      for (var i = 0; i < 6; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        expect(onMore(), isFalse, reason: 'Tab $i');
      }
      for (final key in ['R', 'L', 'U', 'D', 'R', 'L']) {
        await press(tester, key);
        expect(
          [onMore(), focusedStopId()],
          [
            false,
            isIn(['a', 'b']),
          ],
          reason: key,
        );
      }
    },
  );
  testWidgets(
    "a click on the ⋯ calls onOptions with its bottom-start corner, and the card's tap is not called",
    (tester) async {
      for (final direction in TextDirection.values) {
        Offset? at;
        var taps = 0;
        await pumpKit(
          tester,
          Center(
            child: NfPosterCard(
              artwork: art,
              title: 'Low Orbit',
              moreLabel: 'More options',
              onOptions: (p) => at = p,
              onTap: () => taps++,
            ),
          ),
          preset: FormFactorPreset.desktop,
          direction: direction,
        );
        await hover(tester, find.byType(NfPosterCard));
        final disc = tester.getRect(
          find.descendant(
            of: find.byType(NfIconButton),
            matching: find.byKey(const ValueKey('nf.surface')),
          ),
        );
        await tester.tapAt(disc.center, kind: PointerDeviceKind.mouse);
        await tester.pumpAndSettle();
        expect(
          [at, taps],
          [
            direction == TextDirection.ltr ? disc.bottomLeft : disc.bottomRight,
            0,
          ],
          reason: direction.name,
        );
      }
    },
  );
  testWidgets(
    "the hover line takes the subtitle's place under a pointer, and the card keeps its size",
    (tester) async {
      const line = 'Series · 2025 · ★ 7.4';
      final card = find.byType(NfPosterCard);
      await pumpKit(
        tester,
        _Beside(
          child: NfPosterCard(
            artwork: art,
            title: 'Low Orbit',
            subtitle: '2025',
            hoverLine: line,
            onTap: () {},
          ),
        ),
        preset: FormFactorPreset.desktop,
      );
      final rest = tester.getSize(card);
      final subtitle = tester.getRect(find.text('2025'));
      expect(find.text(line), findsNothing, reason: 'at rest');
      await hover(tester, card);
      await tester.pumpAndSettle();
      expect(
        [
          find.text('2025').evaluate().length,
          tester.getTopLeft(find.text(line)),
          tester.getSize(card),
        ],
        [0, subtitle.topLeft, rest],
        reason: 'under the pointer',
      );
      // In the subtitle's own style: caption, text-2.
      final style = tester.widget<Text>(find.text(line)).style!;
      expect(
        [
          style.fontSize,
          style.color,
          tester.widget<Text>(find.text(line)).maxLines,
        ],
        [13, const Color(0xFFABABAB), 1],
      );
      await hover(tester, find.byKey(const ValueKey('away')));
      await tester.pumpAndSettle();
      expect(
        [
          find.text('2025').evaluate().length,
          find.text(line).evaluate().length,
        ],
        [1, 0],
        reason: 'the pointer has left',
      );
      // With no subtitle, the line keeps its room at rest: the card is as high
      // under the pointer as it was.
      await pumpKit(
        tester,
        _Beside(
          child: NfPosterCard(
            artwork: art,
            title: 'Low Orbit',
            hoverLine: line,
            onTap: () {},
          ),
        ),
        preset: FormFactorPreset.desktop,
      );
      final bare = tester.getSize(card);
      expect(bare.height, 264 + 8 + 20 + 18, reason: 'two lines at rest');
      await hover(tester, card);
      await tester.pumpAndSettle();
      expect(
        [find.text(line).evaluate().length, tester.getSize(card)],
        [1, bare],
      );
      // A TV's air mouse gives the TV look, and never the hover line.
      await pumpKit(
        tester,
        _Beside(
          child: NfPosterCard(
            artwork: art,
            title: 'Low Orbit',
            subtitle: '2025',
            hoverLine: line,
            onTap: () {},
          ),
        ),
        preset: FormFactorPreset.tv,
      );
      await hover(tester, card);
      await tester.pumpAndSettle();
      expect(
        [
          find.text('2025').evaluate().length,
          find.text(line).evaluate().length,
        ],
        [1, 0],
        reason: 'a TV',
      );
    },
  );
  testWidgets(
    'a poster card given a width draws 2:3 art at that width, with its captions as wide as the art',
    (tester) async {
      for (final preset in [FormFactorPreset.desktop, FormFactorPreset.tv]) {
        await pumpKit(
          tester,
          Center(
            child: NfPosterCard(
              artwork: art,
              title: _long,
              subtitle: '$_long, again',
              width: 120,
              onTap: () {},
            ),
          ),
          preset: preset,
        );
        final why = preset.name;
        final drawn = tester.getRect(artBox());
        expect(
          [drawn.size, tester.getSize(find.byType(NfPosterCard)).width],
          [const Size(120, 180), 120],
          reason: why,
        );
        for (final line in [_long, '$_long, again']) {
          final text = tester.getRect(find.text(line));
          expect(
            [text.left >= drawn.left - .01, text.right <= drawn.right + .01],
            [true, true],
            reason: '$why: $line at $text, the art at $drawn',
          );
          expect(
            tester.renderObject<RenderParagraph>(find.text(line)).size.width,
            120,
            reason: '$why: $line',
          );
        }
        // The ink fills that art.
        final ink =
            tester.widget<InkWell>(find.byType(InkWell)).customBorder!
                as NfArtInkBorder;
        expect([ink.artWidth, ink.artHeight], [120, 180], reason: why);
      }
      // A pointer grows it as it grows any poster.
      await pumpKit(
        tester,
        Center(
          child: NfPosterCard(
            artwork: art,
            title: 'Low Orbit',
            width: 120,
            onTap: () {},
          ),
        ),
        preset: FormFactorPreset.desktop,
      );
      await hover(tester, find.byType(NfPosterCard));
      await tester.pumpAndSettle();
      expect(tester.getRect(artBox()).width, closeTo(120 * 1.05, .01));
    },
  );
  testWidgets(
    'a card under NfCaptionLines(lines: 1) draws no subtitle and no hover line',
    (tester) async {
      const line = 'Series · 2024 · ★ 6.9';
      Widget card({int? lines}) {
        final card = NfPosterCard(
          artwork: art,
          title: 'Low Orbit',
          subtitle: '2024',
          hoverLine: line,
          onTap: () {},
        );
        return _Beside(
          child: lines == null
              ? card
              : NfCaptionLines(lines: lines, child: card),
        );
      }

      await pumpKit(tester, card(lines: 1), preset: FormFactorPreset.desktop);
      final size = tester.getSize(find.byType(NfPosterCard));
      expect(
        [
          find.text('Low Orbit').evaluate().length,
          find.text('2024').evaluate().length,
          size.height,
        ],
        [1, 0, 264 + 8 + 20],
        reason: 'the title alone',
      );
      await hover(tester, find.byType(NfPosterCard));
      await tester.pumpAndSettle();
      expect(
        [
          find.text(line).evaluate().length,
          find.text('2024').evaluate().length,
          tester.getSize(find.byType(NfPosterCard)),
        ],
        [0, 0, size],
        reason: 'under the pointer',
      );
      // Two lines, and none above, draw the subtitle, with the pointer away.
      await hover(tester, find.byKey(const ValueKey('away')));
      for (final lines in [2, null]) {
        await pumpKit(
          tester,
          card(lines: lines),
          preset: FormFactorPreset.desktop,
        );
        expect(
          [
            find.text('2024').evaluate().length,
            NfCaptionLines.of(tester.element(find.byType(NfPosterCard))),
          ],
          [1, 2],
          reason: '$lines',
        );
      }
    },
  );
  testWidgets(
    'under Reduce Motion a pointer over a card with badges and a ⋯ grows nothing',
    (tester) async {
      await pumpKit(
        tester,
        Center(
          child: NfPosterCard(
            artwork: art,
            title: 'Low Orbit',
            subtitle: '2025',
            badges: const [
              NfCardBadge(label: 'New'),
              NfCardBadge(label: 'Live', tone: NfCardBadgeTone.live),
            ],
            moreLabel: 'More options',
            onOptions: (_) {},
            onTap: () {},
          ),
        ),
        preset: FormFactorPreset.desktop,
        reduceMotion: true,
      );
      final badges = find.byType(NfCardBadge);
      expect(badges, findsNWidgets(2));
      List<Rect> drawn() => [
        tester.getRect(artBox()),
        tester.getRect(badges.at(0)),
        tester.getRect(badges.at(1)),
      ];
      final rest = drawn();
      await hover(tester, find.byType(NfPosterCard));
      expect(find.byType(NfIconButton), findsOneWidget, reason: 'the ⋯');
      final disc = find.descendant(
        of: find.byType(NfIconButton),
        matching: find.byKey(const ValueKey('nf.surface')),
      );
      final more = tester.getRect(disc);
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 50));
        expect(drawn(), rest, reason: 'frame $i');
        expect(tester.getRect(disc), more, reason: 'frame $i');
      }
      expect(
        [visualScale(tester, artBox()), visualScale(tester, disc)],
        [1.0, 1.0],
      );
      // On the ⋯ itself, still nothing.
      await hover(tester, disc);
      await tester.pump(const Duration(milliseconds: 200));
      expect([drawn(), tester.getRect(disc)], [rest, more]);
      for (final scale in tester.widgetList<AnimatedScale>(
        find.byType(AnimatedScale),
      )) {
        expect(scale.duration, Duration.zero);
      }
    },
  );
  kitGolden('nf_card_badges', () => const _BadgeSpecimen()); // a poster with two badges and a ⋯, focused; a live 16:9 card; a poster of a cell's width

  // Beyond the brief.

  group('size and look', () {
    testWidgets(
      'the 16:9 sizes on every device (CARD-02, CARD-03), and both grow ×1.03',
      (tester) async {
        for (final (preset, landscape, continuing) in [
          (
            FormFactorPreset.phonePortrait,
            const Size(200, 113),
            const Size(232, 130),
          ),
          (
            FormFactorPreset.desktop,
            const Size(300, 169),
            const Size(304, 171),
          ),
          (FormFactorPreset.tv, const Size(192, 108), const Size(200, 112.5)),
        ]) {
          await pumpKit(
            tester,
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  NfWideCard(artwork: art, title: 'Landscape', onTap: () {}),
                  NfWideCard(
                    artwork: art,
                    title: 'Continue',
                    onTap: () {},
                    size: NfWideCardSize.continueWatching,
                  ),
                ],
              ),
            ),
            preset: preset,
          );
          expect(
            [
              tester.getSize(
                _artOf(find.widgetWithText(NfWideCard, 'Landscape')),
              ),
              tester.getSize(
                _artOf(find.widgetWithText(NfWideCard, 'Continue')),
              ),
            ],
            [landscape, continuing],
            reason: preset.name,
          );
        }
        await pumpKit(
          tester,
          Center(
            child: NfWideCard(
              artwork: art,
              title: 'Continue',
              onTap: () {},
              size: NfWideCardSize.continueWatching,
            ),
          ),
          preset: FormFactorPreset.desktop,
        );
        await hover(tester, find.byType(NfWideCard));
        await tester.pumpAndSettle();
        expect(visualScale(tester, artBox()), 1.03);
      },
    );

    testWidgets(
      'as wide as the art; a title of two lines and a subtitle of one, each cut with an ellipsis; title label 600 text-1, subtitle caption text-2, captionGap under the art',
      (tester) async {
        await pumpKit(
          tester,
          Center(
            child: NfPosterCard(
              artwork: art,
              title: _long,
              subtitle: '$_long, again',
              onTap: () {},
            ),
          ),
          preset: FormFactorPreset.desktop,
        );
        final title = tester.widget<Text>(find.text(_long));
        final subtitle = tester.widget<Text>(find.text('$_long, again'));
        expect(
          [
            for (final text in [title, subtitle])
              (text.maxLines, text.softWrap, text.overflow),
          ],
          [(2, true, TextOverflow.ellipsis), (1, false, TextOverflow.ellipsis)],
        );
        expect(
          [
            title.style!.fontSize,
            title.style!.fontWeight,
            title.style!.color,
            subtitle.style!.fontSize,
            subtitle.style!.fontWeight,
            subtitle.style!.color,
          ],
          [
            14,
            FontWeight.w600,
            const Color(0xFFF5F5F5),
            13,
            FontWeight.w500,
            const Color(0xFFABABAB),
          ],
        );
        expect(tester.getSize(find.byType(NfPosterCard)).width, 176);
        expect(
          tester
              .renderObject<RenderParagraph>(find.text(_long))
              .didExceedMaxLines,
          isTrue,
        );
        expect(
          tester.getTopLeft(find.text(_long)).dy -
              tester.getBottomLeft(artBox()).dy,
          8,
        );
        expect(
          tester.getTopLeft(find.text('$_long, again')).dy,
          tester.getBottomLeft(find.text(_long)).dy,
        );
        // On a TV the gap is 6 dp (12 px).
        await pumpKit(
          tester,
          Center(
            child: NfPosterCard(artwork: art, title: 'A', onTap: () {}),
          ),
          preset: FormFactorPreset.tv,
        );
        expect(
          tester.getTopLeft(find.text('A')).dy -
              tester.getBottomLeft(artBox()).dy,
          6,
        );
      },
    );

    testWidgets(
      'no overflow at 200 % text: the card keeps its width and grows taller',
      (tester) async {
        await pumpKit(
          tester,
          Center(
            child: NfPosterCard(
              artwork: art,
              title: _long,
              subtitle: '2024',
              onTap: () {},
            ),
          ),
          textScale: 2.0,
        );
        expect(tester.takeException(), isNull);
        // Phone: label 13 / 18, two lines of it, and caption 12 / 16, both at
        // twice the size.
        expect(
          tester.getSize(find.byType(NfPosterCard)),
          const Size(112, 168 + 8 + 2 * 36 + 32),
        );
      },
    );

    testWidgets(
      'off a TV a title has two lines, at every text size: a long one is cut after the second, and the subtitle follows a short one at once, in every script',
      (tester) async {
        for (final (preset, scale, lines) in [
          (FormFactorPreset.phonePortrait, 1.0, 2),
          (FormFactorPreset.phonePortrait, 1.3, 2),
          (FormFactorPreset.phonePortrait, 2.0, 2),
          (FormFactorPreset.tabletPortrait, 1.0, 2),
          (FormFactorPreset.desktop, 1.0, 2),
          (FormFactorPreset.desktop, 2.0, 2),
          (FormFactorPreset.tv, 1.0, 1),
          (FormFactorPreset.tv, 2.0, 1),
        ]) {
          for (final (title, taken) in [
            (_long, lines),
            ('Tide', 1),
            // Two words that need a line each, in letters of other fonts.
            ('ಲೈಟ್‌ಹೌಸ್ ಲೈಟ್‌ಹೌಸ್ ಲೈಟ್‌ಹೌಸ್ ಲೈಟ್‌ಹೌಸ್ ಲೈಟ್‌ಹೌಸ್', lines),
            ('المنارة المنارة المنارة المنارة المنارة المنارة', lines),
          ]) {
            final why = '${preset.name} at $scale: $title';
            await pumpKit(
              tester,
              Center(
                child: NfPosterCard(
                  artwork: art,
                  title: title,
                  subtitle: '2024',
                  onTap: () {},
                ),
              ),
              preset: preset,
              textScale: scale,
            );
            expect(tester.takeException(), isNull, reason: why);
            final context = tester.element(find.byType(NfPosterCard));
            expect(NfPosterCard.titleLinesOf(context), lines, reason: why);
            final style = tester.widget<Text>(find.text(title)).style!;
            final line = scaledLineHeight(
              MediaQuery.textScalerOf(context),
              style,
            );
            // What the card counts: a cut text's own box is higher, for the feet of
            // its letters.
            final words = tester.getRect(
              find
                  .ancestor(
                    of: find.text(title),
                    matching: find.byType(NfLettersFeet),
                  )
                  .first,
            );
            expect(
              words.height,
              inInclusiveRange(taken * line - 2, taken * line),
              reason: why,
            );
            expect(
              tester.getRect(find.text('2024')).top - words.bottom,
              inInclusiveRange(0, 2),
              reason: why,
            );
            final drawn = tester.renderObject<RenderParagraph>(
              find.descendant(
                of: find.text(title),
                matching: find.byType(RichText),
              ),
            );
            expect(drawn.didExceedMaxLines, title != 'Tide', reason: why);
          }
        }
      },
    );

    testWidgets(
      'in large text the line under the title is drawn smaller before it is cut, down to its size at 100 %, and the card is as high as before',
      (tester) async {
        for (final (scale, subtitle, drawn, cut) in [
          (2.0, '2016', 2.0, false),
          (1.94, 'Series · 2016', null, false),
          (2.0, 'S1 E4 · The Night the Lamp Went Out', 1.0, true),
          (1.0, 'Series · 2016', 1.0, false),
        ]) {
          final why = '$subtitle at $scale';
          Future<Size> sizeWith(String subtitle) async {
            await pumpKit(
              tester,
              Center(
                child: NfPosterCard(
                  artwork: art,
                  title: 'Tide',
                  subtitle: subtitle,
                  onTap: () {},
                ),
              ),
              textScale: scale,
            );
            expect(tester.takeException(), isNull, reason: why);
            return tester.getSize(find.byType(NfPosterCard));
          }

          final short = await sizeWith('A');
          expect(await sizeWith(subtitle), short, reason: why);
          final line = tester.renderObject<RenderParagraph>(
            find.descendant(
              of: find.text(subtitle),
              matching: find.byType(RichText),
            ),
          );
          expect(
            line.textScaler.scale(1) * line.getTransformTo(null).entry(0, 0),
            drawn == null ? inExclusiveRange(1, scale) : closeTo(drawn, .001),
            reason: why,
          );
          expect(line.didExceedMaxLines, cut, reason: why);
        }
      },
    );

    testWidgets(
      'the bar: 4 dp along the lower edge from side to side on every device, square, on its grey track; held between 0 and 1, and never less than the corner hides; at the start in RTL',
      (tester) async {
        Rect bar() => tester.getRect(find.byKey(const ValueKey('nf.bar')));
        Rect fill() => tester.getRect(find.byKey(const ValueKey('nf.barFill')));
        Future<void> card(
          double progress, {
          FormFactorPreset preset = FormFactorPreset.desktop,
          TextDirection direction = TextDirection.ltr,
        }) => pumpKit(
          tester,
          Center(
            child: NfWideCard(
              artwork: art,
              title: 'Glass Harbor',
              progress: progress,
              onTap: () {},
              size: NfWideCardSize.continueWatching,
            ),
          ),
          preset: preset,
          direction: direction,
        );
        for (final (preset, corner) in [
          (FormFactorPreset.desktop, 12.0),
          (FormFactorPreset.tv, 9.0),
        ]) {
          await card(.5, preset: preset);
          final artRect = tester.getRect(artBox());
          expect(
            [
              bar().height,
              bar().left - artRect.left,
              artRect.right - bar().right,
              artRect.bottom - bar().bottom,
            ],
            [4, 0, 0, 0],
            reason: preset.name,
          );
          Color colorOf(String key) =>
              tester.widget<ColoredBox>(find.byKey(ValueKey(key))).color;
          expect(
            [colorOf('nf.bar'), colorOf('nf.barFill')],
            const [Color(0xCC646464), Color(0xFFE6E6E6)],
            reason: preset.name,
          );
          await card(.01, preset: preset);
          expect(fill().width, moreOrLessEquals(corner), reason: preset.name);
        }
        for (final (progress, watched) in [
          (1.4, 1.0),
          (-0.2, 0.0),
          (double.nan, 0.0),
        ]) {
          await card(progress);
          expect(fill().width / bar().width, watched, reason: '$progress');
        }
        await card(.25, direction: TextDirection.rtl);
        final artRect = tester.getRect(artBox());
        expect(
          [
            artRect.right - bar().right,
            bar().right - fill().right,
            fill().width / bar().width,
          ],
          [0, 0, .25],
        );
      },
    );
  });

  testWidgets(
    'the art as the brief builds it: an anti-aliased clip of the card radius, in the ring\'s rounded box, in the hover scale over 200 ms ease-in-out',
    (tester) async {
      for (final (preset, radius) in [
        (FormFactorPreset.desktop, 12.0),
        (FormFactorPreset.tv, 9.0),
      ]) {
        await pumpKit(
          tester,
          Center(
            child: NfPosterCard(artwork: art, title: 'Low Orbit', onTap: () {}),
          ),
          preset: preset,
        );
        final corners = BorderRadius.circular(radius);
        final clip = tester.widget<ClipRRect>(
          find.ancestor(of: artBox(), matching: find.byType(ClipRRect)),
        );
        final ring = tester.widget<NfFocusRing>(find.byType(NfFocusRing));
        final scale = tester.widget<AnimatedScale>(
          find
              .ancestor(of: artBox(), matching: find.byType(AnimatedScale))
              .first,
        );
        expect(
          [
            clip.borderRadius,
            clip.clipBehavior,
            ring.shape,
            scale.duration,
            scale.curve,
            scale.alignment,
          ],
          [
            corners,
            Clip.antiAlias,
            RoundedRectangleBorder(borderRadius: corners),
            const Duration(milliseconds: 200),
            Curves.easeInOut,
            Alignment.center,
          ],
          reason: preset.name,
        );
      }
    },
  );

  testWidgets(
    'the bar is drawn over the art: the accent where it is watched, the grey track over the art beyond',
    (tester) async {
      final frame = GlobalKey();
      await pumpKit(
        tester,
        Center(
          child: RepaintBoundary(
            key: frame,
            child: ColoredBox(
              color: const Color(0xFF000000),
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: NfWideCard(
                  artwork: art,
                  title: 'Glass Harbor',
                  progress: .5,
                  onTap: () {},
                  size: NfWideCardSize.continueWatching,
                ),
              ),
            ),
          ),
        ),
        preset: FormFactorPreset.desktop,
      );
      final origin = tester.getTopLeft(find.byKey(frame));
      final track = tester.getRect(find.byKey(const ValueKey('nf.bar')));
      final fill = tester.getRect(find.byKey(const ValueKey('nf.barFill')));
      expectColor(
        await _pixel(tester, frame, fill.center - origin),
        0xFFE6E6E6,
      );
      expectColor(
        await _pixel(
          tester,
          frame,
          Offset((fill.right + track.right) / 2, track.center.dy) - origin,
        ),
        Color.alphaBlend(const Color(0xCC646464), art.color).toARGB32(),
      );
    },
  );

  group('states', () {
    testWidgets(
      'a pointer grows the art alone: the captions and the card\'s box stay where they are (IX-23)',
      (tester) async {
        await pumpKit(
          tester,
          Center(
            child: NfPosterCard(
              artwork: art,
              title: 'Low Orbit',
              subtitle: '2024',
              onTap: () {},
            ),
          ),
          preset: FormFactorPreset.desktop,
        );
        List<Rect> still() => [
          tester.getRect(find.byType(NfPosterCard)),
          tester.getRect(find.text('Low Orbit')),
          tester.getRect(find.text('2024')),
        ];
        final rest = still(), before = tester.getRect(artBox());
        await hover(tester, find.byType(NfPosterCard));
        await tester.pumpAndSettle();
        expect(still(), rest);
        final grown = tester.getRect(artBox());
        expect(
          [grown.center.dx, grown.center.dy, grown.width, grown.height],
          [
            closeTo(before.center.dx, .01),
            closeTo(before.center.dy, .01),
            closeTo(176 * 1.05, .01),
            closeTo(264 * 1.05, .01),
          ],
        );
      },
    );

    testWidgets(
      'Reduce Motion turned on under a resting pointer puts the art back at once',
      (tester) async {
        await pumpKit(
          tester,
          Center(
            child: NfPosterCard(artwork: art, title: 'Low Orbit', onTap: () {}),
          ),
          preset: FormFactorPreset.desktop,
        );
        await hover(tester, find.byType(NfPosterCard));
        await tester.pumpAndSettle();
        expect(tester.getSize(artBox()).width, 176, reason: 'its layout');
        expect(tester.getRect(artBox()).width, closeTo(176 * 1.05, .01));
        final now = tester.platformDispatcher.accessibilityFeatures;
        tester.platformDispatcher.accessibilityFeaturesTestValue =
            FakeAccessibilityFeatures(
              accessibleNavigation: now.accessibleNavigation,
              invertColors: now.invertColors,
              boldText: now.boldText,
              highContrast: now.highContrast,
              onOffSwitchLabels: now.onOffSwitchLabels,
              supportsAnnounce: now.supportsAnnounce,
              autoPlayAnimatedImages: now.autoPlayAnimatedImages,
              autoPlayVideos: now.autoPlayVideos,
              deterministicCursor: now.deterministicCursor,
              disableAnimations: true,
              reduceMotion: true,
            );
        await tester.pump();
        expect(tester.getRect(artBox()).width, closeTo(176, .01));
      },
    );

    testWidgets('a finger never grows the art; a key never does', (
      tester,
    ) async {
      await pumpKit(
        tester,
        Center(
          child: NfPosterCard(
            artwork: art,
            title: 'Low Orbit',
            onTap: () {},
            autofocus: true,
          ),
        ),
        preset: FormFactorPreset.desktop,
      );
      final finger = await tester.startGesture(tester.getCenter(artBox()));
      await tester.pump(const Duration(milliseconds: 100));
      expect(visualScale(tester, artBox()), 1.0, reason: 'pressed');
      await finger.up();
      await press(tester, 'R');
      expect(
        [
          ringVisible(tester, find.byType(NfPosterCard)),
          visualScale(tester, artBox()),
        ],
        [true, 1.0],
        reason: 'keyboard focus',
      );
    });

    testWidgets(
      'the ink lies on the art as it is drawn: it grows and shrinks with it, in either direction, in a box wider than the art (1C Ruling 58)',
      (tester) async {
        for (final direction in TextDirection.values) {
          await pumpKit(
            tester,
            Align(
              alignment: AlignmentDirectional.topStart,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // A slot wider than the art: the art lies at its start.
                  SizedBox(
                    width: 300,
                    child: NfPosterCard(
                      artwork: art,
                      title: 'Low Orbit',
                      onTap: () {},
                    ),
                  ),
                  const SizedBox(
                    key: ValueKey('away'),
                    width: 100,
                    height: 100,
                  ),
                ],
              ),
            ),
            preset: FormFactorPreset.desktop,
            direction: direction,
          );
          final slot = tester.getRect(find.byType(NfPosterCard));
          final rest = tester.getRect(artBox());
          expect(
            [
              slot.width,
              direction == TextDirection.ltr
                  ? rest.left - slot.left
                  : slot.right - rest.right,
            ],
            [300, 0],
            reason: 'the art lies at the start of a wider box',
          );
          final widths = <double>{};
          void same(String when) {
            final ink = tester
                .widget<InkWell>(find.byType(InkWell))
                .customBorder!
                .getOuterPath(
                  tester.getRect(find.byType(InkWell)),
                  textDirection: direction,
                )
                .getBounds();
            final drawn = tester.getRect(artBox());
            for (final (side, a, b) in [
              ('left', ink.left, drawn.left),
              ('top', ink.top, drawn.top),
              ('right', ink.right, drawn.right),
              ('bottom', ink.bottom, drawn.bottom),
            ]) {
              expect(a, closeTo(b, .01), reason: '$direction, $when, $side');
            }
            widths.add(drawn.width);
          }

          same('at rest');
          await hover(tester, find.byType(NfPosterCard));
          for (var i = 1; i <= 5; i++) {
            await tester.pump(const Duration(milliseconds: 45));
            same('growing, ${i * 45} ms');
          }
          await hover(tester, find.byKey(const ValueKey('away')));
          for (var i = 1; i <= 5; i++) {
            await tester.pump(const Duration(milliseconds: 45));
            same('shrinking, ${i * 45} ms');
          }
          expect(
            widths.where((w) => w > 176.01 && w < 176 * 1.05 - .01),
            isNotEmpty,
            reason: 'it was compared while the art grew',
          );
        }
      },
    );

    testWidgets(
      'a press lays the ink on the art and none on the captions (IX-07); a press on the grown art covers it to its edges, and a press outside the box misses',
      (tester) async {
        final frame = GlobalKey();
        var taps = 0;
        await pumpKit(
          tester,
          Center(
            child: RepaintBoundary(
              key: frame,
              child: ColoredBox(
                color: const Color(0xFF000000),
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: NfPosterCard(
                    artwork: art,
                    title: 'Low Orbit',
                    subtitle: '2024',
                    onTap: () => taps++,
                  ),
                ),
              ),
            ),
          ),
          preset: FormFactorPreset.desktop,
        );
        final origin = tester.getTopLeft(find.byKey(frame));
        final artRect = tester.getRect(artBox()).shift(-origin);
        final gap = artRect.bottomLeft + const Offset(20, 4);
        final besideTitle =
            tester.getTopRight(find.text('Low Orbit')) -
            origin +
            const Offset(20, 5);
        final finger = await tester.startGesture(
          origin + artRect.topLeft + const Offset(30, 30),
        );
        for (var i = 0; i < 4; i++) {
          await tester.pump(const Duration(milliseconds: 50));
        }
        final onArt = await _pixel(
          tester,
          frame,
          artRect.bottomRight - const Offset(20, 20),
        );
        expect(onArt, isNot(art.color), reason: 'the layer is on the art');
        expectColor(await _pixel(tester, frame, gap), 0xFF000000);
        expectColor(await _pixel(tester, frame, besideTitle), 0xFF000000);
        await finger.up();
        await tester.pumpAndSettle();
        expect(taps, 1);
        // The grown art reaches past the card's box, above it and beside it:
        // a press there is not the card's.
        final box = tester.getRect(find.byType(NfPosterCard));
        final centre = tester.getCenter(artBox());
        await tester.tapAt(Offset(centre.dx, box.top - 3));
        await tester.tapAt(Offset(box.left - 2.5, centre.dy));
        await tester.pumpAndSettle();
        expect(taps, 1, reason: 'outside the box');
        // A mouse press on the grown art covers it to its edges, past the
        // card's box above it and at each side (1C Ruling 84), and stops at
        // the art.
        await hover(tester, find.byType(NfPosterCard));
        await tester.pumpAndSettle();
        final grown = tester.getRect(artBox()).shift(-origin);
        final mouse = await tester.startGesture(
          centre,
          kind: PointerDeviceKind.mouse,
        );
        for (var i = 0; i < 4; i++) {
          await tester.pump(const Duration(milliseconds: 50));
        }
        final rest = box.shift(-origin);
        for (final (where, at) in [
          (
            '3 dp below the art at rest',
            Offset(artRect.center.dx, artRect.bottom + 3),
          ),
          ('3 dp above the card', Offset(artRect.center.dx, rest.top - 3)),
          (
            '2.5 dp before the card',
            Offset(rest.left - 2.5, artRect.center.dy),
          ),
          (
            '2.5 dp after the card',
            Offset(rest.right + 2.5, artRect.center.dy),
          ),
        ]) {
          final colour = await _pixel(tester, frame, at);
          expect(
            [colour, colour],
            [isNot(art.color), isNot(const Color(0xFF000000))],
            reason: 'the grown art $where, under the ink',
          );
        }
        expectColor(
          await _pixel(
            tester,
            frame,
            Offset(artRect.center.dx, grown.top - 1.5),
          ),
          0xFF000000,
        );
        await mouse.up();
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'no layer on the art for keyboard focus or a pointer over it: the ring and the scale show those (1C Rulings 83, 85)',
      (tester) async {
        final frame = GlobalKey();
        await pumpKit(
          tester,
          Center(
            child: RepaintBoundary(
              key: frame,
              child: ColoredBox(
                color: const Color(0xFF000000),
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: NfPosterCard(
                    artwork: art,
                    title: 'Low Orbit',
                    onTap: () {},
                    autofocus: true,
                  ),
                ),
              ),
            ),
          ),
          preset: FormFactorPreset.desktop,
        );
        final origin = tester.getTopLeft(find.byKey(frame));
        final centre = tester.getCenter(artBox()) - origin;
        await press(tester, 'R');
        await tester.pumpAndSettle();
        expect(ringVisible(tester, find.byType(NfPosterCard)), isTrue);
        expectColor(await _pixel(tester, frame, centre), 0xFF335577);
        await hover(tester, find.byType(NfPosterCard));
        await tester.pumpAndSettle();
        expect(visualScale(tester, artBox()), 1.05);
        expectColor(await _pixel(tester, frame, centre), 0xFF335577);
      },
    );

    testWidgets(
      'the ink follows the art after the card\'s parent builds it anew',
      (tester) async {
        final generation = ValueNotifier<int>(0);
        addTearDown(generation.dispose);
        await pumpKit(
          tester,
          Center(
            child: ValueListenableBuilder<int>(
              valueListenable: generation,
              builder: (context, value, _) => NfPosterCard(
                artwork: art,
                title: 'Low Orbit $value',
                onTap: () {},
              ),
            ),
          ),
          preset: FormFactorPreset.desktop,
        );
        await hover(tester, find.byType(NfPosterCard));
        await tester.pumpAndSettle();
        generation.value++;
        await tester.pump();
        final ink = tester
            .widget<InkWell>(find.byType(InkWell))
            .customBorder!
            .getOuterPath(
              tester.getRect(find.byType(InkWell)),
              textDirection: TextDirection.ltr,
            )
            .getBounds();
        final drawn = tester.getRect(artBox());
        expect(drawn.width, closeTo(176 * 1.05, .01), reason: 'grown');
        for (final (side, a, b) in [
          ('left', ink.left, drawn.left),
          ('top', ink.top, drawn.top),
          ('right', ink.right, drawn.right),
          ('bottom', ink.bottom, drawn.bottom),
        ]) {
          expect(a, closeTo(b, .01), reason: side);
        }
      },
    );

    testWidgets(
      'in a slot wider than the art the captions keep to the art\'s width, at its start',
      (tester) async {
        for (final direction in TextDirection.values) {
          await pumpKit(
            tester,
            Align(
              alignment: AlignmentDirectional.topStart,
              child: SizedBox(
                width: 300,
                child: NfPosterCard(
                  artwork: art,
                  title: _long,
                  subtitle: '$_long, again',
                  onTap: () {},
                ),
              ),
            ),
            preset: FormFactorPreset.desktop,
            direction: direction,
          );
          final artRect = tester.getRect(artBox());
          for (final line in [_long, '$_long, again']) {
            final drawn = tester.getRect(find.text(line));
            expect(
              [
                drawn.left >= artRect.left - .01,
                drawn.right <= artRect.right + .01,
              ],
              [true, true],
              reason: '$direction: $line at $drawn, the art at $artRect',
            );
          }
        }
      },
    );

    testWidgets(
      'one ring, round the art, on every device; a TV mounts it before focus (1C Ruling 51)',
      (tester) async {
        for (final preset in [
          FormFactorPreset.phonePortrait,
          FormFactorPreset.desktop,
          FormFactorPreset.tv,
        ]) {
          await pumpKit(
            tester,
            Center(
              child: NfPosterCard(
                artwork: art,
                title: 'Low Orbit',
                onTap: () {},
              ),
            ),
            preset: preset,
          );
          final rings = tester.widgetList<NfFocusRing>(
            find.byType(NfFocusRing),
          );
          expect(
            [rings.length, rings.single.placement, rings.single.visible],
            [1, NfRingPlacement.artwork, false],
            reason: preset.name,
          );
        }
      },
    );

    testWidgets(
      'the artwork is built once: focus, the ring, a pointer, the TV look and a bar that comes and goes never build it anew',
      (tester) async {
        var built = 0;
        final progress = ValueNotifier<double?>(null);
        addTearDown(progress.dispose);
        Widget card(String title, {bool autofocus = false}) =>
            ValueListenableBuilder<double?>(
              valueListenable: progress,
              builder: (context, value, _) => NfPosterCard(
                artwork: _Counted(onInit: () => built++),
                title: title,
                progress: value,
                stopId: title,
                onTap: () {},
                autofocus: autofocus,
              ),
            );
        for (final preset in [FormFactorPreset.desktop, FormFactorPreset.tv]) {
          built = 0;
          progress.value = null;
          await pumpKit(
            tester,
            Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  card('a', autofocus: true),
                  const SizedBox(width: 24),
                  card('b'),
                ],
              ),
            ),
            preset: preset,
          );
          await press(tester, 'R L');
          await hover(tester, find.widgetWithText(NfPosterCard, 'b'));
          await tester.pumpAndSettle();
          progress.value = .5;
          await tester.pump();
          progress.value = null;
          await tester.pumpAndSettle();
          expect(built, 2, reason: preset.name);
        }
      },
    );

    testWidgets(
      'a tap anywhere on the card is the card\'s; a long press passes where it was',
      (tester) async {
        var taps = 0;
        Offset? at;
        await pumpKit(
          tester,
          Center(
            child: NfPosterCard(
              artwork: art,
              title: 'Low Orbit',
              subtitle: '2024',
              onTap: () => taps++,
              onOptions: (p) => at = p,
            ),
          ),
        );
        await tester.tapAt(tester.getCenter(artBox()));
        // Below the art, on the subtitle's line.
        await tester.tapAt(
          tester.getBottomLeft(find.byType(NfPosterCard)) + const Offset(4, -4),
        );
        await tester.pumpAndSettle();
        expect(taps, 2);
        await tester.longPressAt(tester.getCenter(artBox()));
        await tester.pumpAndSettle();
        expect(at, tester.getCenter(artBox()));
      },
    );

    testWidgets(
      'stops: the card registers its stopId at its order, and the D-pad moves card to card',
      (tester) async {
        await pumpKit(
          tester,
          Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                NfPosterCard(
                  artwork: art,
                  title: 'A',
                  onTap: () {},
                  stopId: 'card.0',
                  order: 0,
                  autofocus: true,
                ),
                const SizedBox(width: 16),
                NfWideCard(
                  artwork: art,
                  title: 'B',
                  onTap: () {},
                  stopId: 'card.1',
                  order: 1,
                ),
              ],
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        expect(focusedStopId(), 'card.0');
        await press(tester, 'R');
        expect(focusedStopId(), 'card.1');
        final stop = tester.widget<FocusStop>(
          find.descendant(
            of: find.byType(NfWideCard),
            matching: find.byType(FocusStop),
          ),
        );
        expect([stop.id, stop.order], ['card.1', 1]);
      },
    );
  });

  group('TV', () {
    testWidgets(
      'captions rest at #CCCCCC and #808080 and brighten to #F5F5F5 and #ABABAB over 150 ms, once a change; an air mouse gives the look and never a scale (IX-14)',
      (tester) async {
        await pumpKit(
          tester,
          Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                NfPosterCard(
                  artwork: art,
                  title: 'A',
                  subtitle: 'One',
                  onTap: () {},
                  stopId: 'a',
                  autofocus: true,
                ),
                const SizedBox(width: 16),
                NfPosterCard(
                  artwork: art,
                  title: 'B',
                  subtitle: 'Two',
                  onTap: () {},
                  stopId: 'b',
                ),
              ],
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        await tester.pumpAndSettle();
        Color colour(String text) =>
            tester.widget<Text>(find.text(text)).style!.color!;
        expect(
          [colour('A'), colour('One'), colour('B'), colour('Two')],
          const [
            Color(0xFFF5F5F5),
            Color(0xFFABABAB),
            Color(0xFFCCCCCC),
            Color(0xFF808080),
          ],
        );
        // A frame that a timer asks for in this time stays scheduled; a read
        // straight after pumpAndSettle could see none (1C Ruling 158).
        await tester.binding.delayed(const Duration(seconds: 2));
        expect(tester.binding.hasScheduledFrame, isFalse, reason: 'at rest');
        // The captions' fade, which holds them (the ring's own fade does
        // not): tvScale on the standard curve.
        final fade = tester.widget<TweenAnimationBuilder<double>>(
          find
              .ancestor(
                of: find.text('B'),
                matching: find.byType(TweenAnimationBuilder<double>),
              )
              .first,
        );
        expect(
          [fade.duration, fade.curve],
          [const Duration(milliseconds: 150), same(kFocusRevealCurve)],
        );
        await press(tester, 'R', between: Duration.zero);
        await tester.pump(const Duration(milliseconds: 30));
        final red = (colour('B').r * 255).round();
        expect(red, inExclusiveRange(0xCC, 0xF5), reason: 'mid-way');
        await tester.pump(const Duration(milliseconds: 150));
        expect(
          [colour('A'), colour('One'), colour('B'), colour('Two')],
          const [
            Color(0xFFCCCCCC),
            Color(0xFF808080),
            Color(0xFFF5F5F5),
            Color(0xFFABABAB),
          ],
        );
        await tester.pump(const Duration(milliseconds: 16));
        expect(tester.binding.hasScheduledFrame, isFalse, reason: 'done');
        final a = find.widgetWithText(NfPosterCard, 'A');
        await hover(tester, a);
        await tester.pumpAndSettle();
        expect(
          [
            colour('A'),
            ringVisible(tester, a),
            visualScale(tester, find.descendant(of: a, matching: artBox())),
          ],
          [const Color(0xFFF5F5F5), true, 1.0],
        );
      },
    );
  });

  group('semantics and cost', () {
    testWidgets(
      'one button named by its captions: the artwork\'s own semantics and the bar add nothing',
      (tester) async {
        final handle = tester.ensureSemantics();
        await pumpKit(
          tester,
          Center(
            child: NfPosterCard(
              artwork: Semantics(label: 'Poster art', child: art),
              title: 'Low Orbit',
              progress: .5,
              onTap: () {},
            ),
          ),
          preset: FormFactorPreset.desktop,
        );
        expect(
          tester.getSemantics(find.byType(NfPosterCard)),
          isSemantics(
            isButton: true,
            label: 'Low Orbit',
            hasTapAction: true,
            hasLongPressAction: false,
          ),
        );
        expect(find.semantics.byLabel('Poster art'), findsNothing);
        handle.dispose();
      },
    );

    testWidgets(
      'one sign of a TV for the whole card, the input\'s, as a button\'s: a TV\'s input never grows the art and its captions are a TV\'s, and a pointer\'s grows it, whatever the tokens say (1C Rulings 158 and 163)',
      (tester) async {
        Finder artOf() => find.descendant(
          of: find.byType(NfPosterCard),
          matching: find.byKey(const ValueKey('nf.art')),
        );
        Color? title() =>
            tester.widget<Text>(find.text('Low Orbit')).style!.color;
        for (final (preset, television) in [
          (FormFactorPreset.desktop, true),
          (FormFactorPreset.tv, false),
        ]) {
          await pumpKit(
            tester,
            InputModalityScope(
              television: television,
              child: Center(
                child: NfPosterCard(
                  artwork: art,
                  title: 'Low Orbit',
                  subtitle: '2024',
                  onTap: () {},
                ),
              ),
            ),
            preset: preset,
          );
          await tester.pumpAndSettle();
          final reason = '${preset.name}, television: $television';
          // At rest: a TV's captions are dimmed, the page's are not.
          expect(
            title(),
            television ? const Color(0xFFCCCCCC) : const Color(0xFFF5F5F5),
            reason: reason,
          );
          // The ink reaches past the card only where a pointer grows the art.
          expect(
            tester.widget<NfInteractive>(find.byType(NfInteractive)).inkOutset,
            television ? isNull : isNotNull,
            reason: reason,
          );
          await hover(tester, find.byType(NfPosterCard));
          await tester.pumpAndSettle();
          expect(
            visualScale(tester, artOf()),
            television ? 1.0 : greaterThan(1.0),
            reason: reason,
          );
        }
      },
    );

    testWidgets(
      'a semanticLabel names the card in place of its captions, which say nothing then; a wide card too (1C Ruling 152)',
      (tester) async {
        final handle = tester.ensureSemantics();
        for (final card in <Widget>[
          NfPosterCard(
            artwork: art,
            title: 'Glass Harbor',
            subtitle: 'Series · S1E3',
            progress: .34,
            semanticLabel: 'Glass Harbor, 34 % watched',
            onTap: () {},
          ),
          NfWideCard(
            artwork: art,
            title: 'Glass Harbor',
            subtitle: 'Series · S1E3',
            size: NfWideCardSize.continueWatching,
            progress: .34,
            semanticLabel: 'Glass Harbor, 34 % watched',
            onTap: () {},
          ),
        ]) {
          await pumpKit(
            tester,
            Center(child: card),
            preset: FormFactorPreset.desktop,
          );
          expect(
            tester.getSemantics(find.byWidget(card)),
            isSemantics(
              isButton: true,
              label: 'Glass Harbor, 34 % watched',
              hasTapAction: true,
            ),
          );
          // Said once: the captions add no node and no label of their own.
          expect(
            [
              for (final node
                  in tester.semantics.simulatedAccessibilityTraversal())
                node.label,
            ],
            ['Glass Harbor, 34 % watched'],
          );
        }
        handle.dispose();
      },
    );

    testWidgets(
      'nothing composites: at rest, hovered or focused a card adds no layer, its clip a canvas clip; nothing animates at rest',
      (tester) async {
        final boundary = GlobalKey();
        for (final preset in [FormFactorPreset.desktop, FormFactorPreset.tv]) {
          await pumpKit(
            tester,
            Center(
              child: RepaintBoundary(
                key: boundary,
                child: NfPosterCard(
                  artwork: art,
                  title: 'Low Orbit',
                  subtitle: '2024',
                  progress: .5,
                  onTap: () {},
                  autofocus: true,
                ),
              ),
            ),
            preset: preset,
          );
          await tester.pumpAndSettle();
          // A frame that a timer asks for in this time stays scheduled; a
          // read straight after pumpAndSettle could see none (1C Ruling 158).
          await tester.binding.delayed(const Duration(seconds: 2));
          expect(
            tester.binding.hasScheduledFrame,
            isFalse,
            reason: '${preset.name} at rest',
          );
          expect(_layers(tester, boundary), [
            OffsetLayer,
            PictureLayer,
          ], reason: '${preset.name} at rest');
          await press(tester, 'R', between: Duration.zero);
          await hover(tester, find.byType(NfPosterCard));
          await tester.pump(const Duration(milliseconds: 60));
          expect(_layers(tester, boundary), [
            OffsetLayer,
            PictureLayer,
          ], reason: '${preset.name} while the ring grows and the art scales');
          await tester.pumpAndSettle();
        }
      },
    );

    // c19 (plan 3C, Ruling 3C-13): the card's own build asks whether the
    // device is a TV and nothing else of the input. Its `NfInteractive` still
    // rebuilds when focus starts or stops showing, which is inherent (1C-8).
    testWidgets('a focus-visibility flip rebuilds no card built before', (
      tester,
    ) async {
      // `builtOnce` is true only for an element first built while
      // `debugPrintRebuildDirtyWidgets` was on, so it is on before the cards
      // are, and the lines it prints are dropped.
      final printBefore = debugPrint;
      debugPrint = (message, {wrapWidth}) {};
      debugPrintRebuildDirtyWidgets = true;
      try {
        for (final preset in [
          FormFactorPreset.phonePortrait,
          FormFactorPreset.tv,
        ]) {
          await pumpKit(
            tester,
            Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  NfPosterCard(artwork: art, title: 'Low Orbit', onTap: () {}),
                  NfPosterCard(artwork: art, title: 'Iron Choir', onTap: () {}),
                ],
              ),
            ),
            preset: preset,
          );
          var rebuilds = 0;
          debugOnRebuildDirtyWidget = (element, builtOnce) {
            if (builtOnce && element.widget is NfPosterCard) rebuilds++;
          };
          // An arrow shows focus, on a TV it shows already, and a pointer
          // press hides it. The strategy follows the scope.
          await press(tester, 'R');
          expect(
            FocusManager.instance.highlightStrategy,
            FocusHighlightStrategy.alwaysTraditional,
            reason: '${preset.name}: focus shows',
          );
          await tester.tapAt(const Offset(4, 4));
          await tester.pump();
          expect(
            FocusManager.instance.highlightStrategy,
            FocusHighlightStrategy.alwaysTouch,
            reason: '${preset.name}: focus is hidden',
          );
          expect(rebuilds, 0, reason: preset.name);
          // The count sees a card that is rebuilt.
          tester.element(find.byType(NfPosterCard).first).markNeedsBuild();
          await tester.pump();
          expect(rebuilds, 1, reason: '${preset.name}: a card marked dirty');
          debugOnRebuildDirtyWidget = null;
        }
      } finally {
        debugOnRebuildDirtyWidget = null;
        debugPrintRebuildDirtyWidgets = false;
        debugPrint = printBefore;
      }
    });
  });

  testWidgets(
    'the specimen fits each preset, its focused card ringed, the TV look on a TV',
    (tester) async {
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.desktop,
        FormFactorPreset.tv,
      ]) {
        for (final direction in TextDirection.values) {
          final shot = await pumpSpecimen(
            tester,
            const _CardSpecimen(),
            preset: preset,
            direction: direction,
          );
          expect(tester.takeException(), isNull);
          final size = tester.getSize(shot);
          expect(
            size.width <= preset.logicalSize.width &&
                size.height <= preset.logicalSize.height,
            isTrue,
            reason: '${preset.name} $direction: $size',
          );
          final focused = find.widgetWithText(NfPosterCard, 'Kettle & Crow');
          expect(ringVisible(tester, focused), isTrue, reason: preset.name);
          expect(
            tester.widget<Text>(find.text('Kettle & Crow')).style!.color,
            const Color(0xFFF5F5F5),
          );
          expect(
            tester.widget<Text>(find.text('Low Orbit')).style!.color,
            preset == FormFactorPreset.tv
                ? const Color(0xFFCCCCCC)
                : const Color(0xFFF5F5F5),
          );
        }
      }
    },
  );

  group('NfArtInkBorder', () {
    const box = Rect.fromLTWH(20, 30, 80, 300);

    test(
      'the art at the top of the box, as wide as it, with round corners',
      () {
        final path = const NfArtInkBorder(
          artHeight: 100,
          radius: 10,
        ).getOuterPath(box);
        expect(path.getBounds(), const Rect.fromLTWH(20, 30, 80, 100));
        expect(
          [
            path.contains(const Offset(60, 80)),
            path.contains(const Offset(60, 200)),
            path.contains(const Offset(21, 31)),
          ],
          [true, false, false],
          reason: 'the middle of the art; a caption; a corner',
        );
      },
    );

    test('artWidth at the start edge: left in LTR, right in RTL', () {
      const border = NfArtInkBorder(artHeight: 100, radius: 10, artWidth: 50);
      expect(
        [
          border
              .getOuterPath(box, textDirection: TextDirection.ltr)
              .getBounds(),
          border
              .getOuterPath(box, textDirection: TextDirection.rtl)
              .getBounds(),
          border.getOuterPath(box).getBounds(),
        ],
        const [
          Rect.fromLTWH(20, 30, 50, 100),
          Rect.fromLTWH(50, 30, 50, 100),
          Rect.fromLTWH(20, 30, 50, 100),
        ],
      );
    });

    test('artScale grows it about the art\'s centre, read each time, corners and all', () {
      var scale = 1.1;
      final border = NfArtInkBorder(
        artHeight: 100,
        radius: 10,
        artWidth: 50,
        artScale: () => scale,
      );
      final grown = border.getOuterPath(box).getBounds();
      expect(
        [grown.center.dx, grown.center.dy, grown.width, grown.height],
        [
          closeTo(45, 1e-9),
          closeTo(80, 1e-9),
          closeTo(55, 1e-9),
          closeTo(110, 1e-9),
        ],
      );
      // A corner of 11: the point 3 in from the corner on each axis is out.
      final path = border.getOuterPath(box);
      expect(path.contains(Offset(grown.left + 3, grown.top + 3)), isFalse);
      expect(path.contains(Offset(grown.left + 3, grown.top + 11)), isTrue);
      scale = 1.0;
      expect(
        border.getOuterPath(box).getBounds(),
        const Rect.fromLTWH(20, 30, 50, 100),
      );
    });

    test('an outset is taken off the box first, at its start, top, end and bottom (1C Ruling 84)', () {
      const border = NfArtInkBorder(
        artHeight: 100,
        radius: 10,
        artWidth: 50,
        outset: EdgeInsetsDirectional.only(start: 5, top: 6, end: 7, bottom: 8),
      );
      expect(
        [
          border
              .getOuterPath(box, textDirection: TextDirection.ltr)
              .getBounds(),
          border
              .getOuterPath(box, textDirection: TextDirection.rtl)
              .getBounds(),
        ],
        const [
          Rect.fromLTWH(20 + 5.0, 30 + 6.0, 50, 100),
          Rect.fromLTWH(100 - 5 - 50.0, 30 + 6.0, 50, 100),
        ],
      );
    });

    test('no dimensions; the inner path is the outer; scale; equality', () {
      double grow() => 1.05;
      const outset = EdgeInsetsDirectional.only(
        start: 2,
        top: 3,
        end: 4,
        bottom: 5,
      );
      final border = NfArtInkBorder(
        artHeight: 100,
        radius: 10,
        artWidth: 50,
        artScale: grow,
        outset: outset,
      );
      expect(border.dimensions, EdgeInsets.zero);
      expect(
        border.getInnerPath(box).getBounds(),
        border.getOuterPath(box).getBounds(),
      );
      expect(
        border.scale(2),
        NfArtInkBorder(
          artHeight: 200,
          radius: 20,
          artWidth: 100,
          artScale: grow,
          outset: const EdgeInsetsDirectional.only(
            start: 4,
            top: 6,
            end: 8,
            bottom: 10,
          ),
        ),
      );
      expect(
        const NfArtInkBorder(artHeight: 10, radius: 2).scale(.5),
        const NfArtInkBorder(artHeight: 5, radius: 1),
      );
      final same = NfArtInkBorder(
        artHeight: 100,
        radius: 10,
        artWidth: 50,
        artScale: grow,
        outset: outset,
      );
      expect([same == border, same.hashCode == border.hashCode], [true, true]);
      for (final other in [
        NfArtInkBorder(
          artHeight: 99,
          radius: 10,
          artWidth: 50,
          artScale: grow,
          outset: outset,
        ),
        NfArtInkBorder(
          artHeight: 100,
          radius: 9,
          artWidth: 50,
          artScale: grow,
          outset: outset,
        ),
        NfArtInkBorder(
          artHeight: 100,
          radius: 10,
          artScale: grow,
          outset: outset,
        ),
        const NfArtInkBorder(
          artHeight: 100,
          radius: 10,
          artWidth: 50,
          outset: outset,
        ),
        NfArtInkBorder(
          artHeight: 100,
          radius: 10,
          artWidth: 50,
          artScale: grow,
        ),
      ]) {
        expect(other == border, isFalse, reason: '$other');
      }
    });
  });

  group('badges, the ⋯ and caption lines', () {
    testWidgets(
      'the pointer on the ⋯ is still over the card: the art stays grown, and the hover line and the ⋯ stay',
      (tester) async {
        const line = 'Series · 2025 · ★ 7.4';
        await pumpKit(
          tester,
          _Beside(
            child: NfPosterCard(
              artwork: art,
              title: 'Low Orbit',
              subtitle: '2025',
              hoverLine: line,
              moreLabel: 'More options',
              onOptions: (_) {},
              onTap: () {},
            ),
          ),
          preset: FormFactorPreset.desktop,
        );
        List<Object> look() => [
          visualScale(tester, artBox()),
          find.text(line).evaluate().length,
          find.byType(NfIconButton).evaluate().length,
        ];
        await hover(tester, find.byType(NfPosterCard));
        await tester.pumpAndSettle();
        expect(look(), [1.05, 1, 1], reason: 'over the art');
        // The ⋯'s box takes the pointer from the card's own control, and the
        // card still counts it.
        await hover(
          tester,
          find.descendant(
            of: find.byType(NfIconButton),
            matching: find.byKey(const ValueKey('nf.surface')),
          ),
        );
        await tester.pumpAndSettle();
        expect(look(), [1.05, 1, 1], reason: 'on the ⋯');
        await hover(tester, find.byKey(const ValueKey('away')));
        await tester.pumpAndSettle();
        expect(look(), [1.0, 0, 0], reason: 'the pointer has left');
      },
    );

    // Fix round 1, m3: the name never follows the pointer.
    testWidgets(
      'the hover line is for the eye: a screen reader hears the title and the subtitle, at rest and under a pointer, and the room the hover line keeps says nothing',
      (tester) async {
        final handle = tester.ensureSemantics();
        const line = 'Series · 2025 · ★ 7.4';
        for (final (subtitle, name) in [
          ('2025', 'Low Orbit\n2025'),
          (null, 'Low Orbit'),
        ]) {
          await pumpKit(
            tester,
            _Beside(
              child: NfPosterCard(
                artwork: art,
                title: 'Low Orbit',
                subtitle: subtitle,
                hoverLine: line,
                onTap: () {},
              ),
            ),
            preset: FormFactorPreset.desktop,
          );
          final button = find.descendant(
            of: find.byType(NfPosterCard),
            matching: find.byType(NfInteractive),
          );
          expect(
            tester.getSemantics(button),
            isSemantics(label: name, isButton: true, hasTapAction: true),
            reason: 'at rest, subtitle $subtitle',
          );
          await hover(tester, find.byType(NfPosterCard));
          await tester.pumpAndSettle();
          expect(find.text(line), findsOneWidget, reason: 'it shows');
          expect(
            tester.getSemantics(button),
            isSemantics(label: name, isButton: true, hasTapAction: true),
            reason: 'under the pointer, subtitle $subtitle',
          );
          await hover(tester, find.byKey(const ValueKey('away')));
        }
        handle.dispose();
      },
    );

    // c19 (Ruling 3C-13) with the ⋯: the ⋯ follows focus that shows from a
    // wrapper of its own, so the card's own build still depends on nothing
    // that a flip changes. The wrapper asks whether focus shows once its card
    // has had focus, and Flutter keeps that aspect for the element's life, so
    // a flip rebuilds the wrapper of each card that has had focus, and of no
    // other (fix round 1, m5).
    testWidgets(
      'a focus-visibility flip rebuilds no card with a ⋯ built before, though its ⋯ comes and goes, and only the wrappers of the cards that have had focus',
      (tester) async {
        final printBefore = debugPrint;
        debugPrint = (message, {wrapWidth}) {};
        debugPrintRebuildDirtyWidgets = true;
        try {
          await pumpKit(
            tester,
            Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 24,
                children: [
                  for (final (title, first) in [
                    ('a', true),
                    ('b', false),
                    ('c', false),
                  ])
                    NfPosterCard(
                      artwork: art,
                      title: title,
                      stopId: title,
                      moreLabel: 'More options',
                      onOptions: (_) {},
                      onTap: () {},
                      autofocus: first,
                    ),
                ],
              ),
            ),
            preset: FormFactorPreset.desktop,
          );
          Future<void> steer() async {
            // A game controller's Y steers and moves nothing: focus shows
            // where it is.
            await tester.sendKeyEvent(
              LogicalKeyboardKey.gameButtonY,
              physicalKey: PhysicalKeyboardKey.gameButtonY,
            );
            await tester.pump();
          }

          Finder moreOf(String card) => find.descendant(
            of: find.widgetWithText(NfPosterCard, card),
            matching: find.byType(NfIconButton),
          );
          // Focus shows on a, and then moves to b: a and b have had focus.
          await steer();
          expect(moreOf('a'), findsOneWidget, reason: "a's ⋯ on focus");
          await press(tester, 'R');
          expect(focusedStopId(), 'b');
          var rebuilds = 0;
          final wrappers = <String>[];
          debugOnRebuildDirtyWidget = (element, builtOnce) {
            if (!builtOnce) return;
            if (element.widget is NfPosterCard) rebuilds++;
            if (element.widget.runtimeType.toString() == 'NfCardMore') {
              wrappers.add(
                element.findAncestorWidgetOfExactType<NfPosterCard>()!.title,
              );
            }
          };
          await tester.tapAt(const Offset(4, 4));
          await tester.pump();
          expect(
            find.byType(NfIconButton),
            findsNothing,
            reason: 'focus is hidden',
          );
          await steer();
          expect(moreOf('b'), findsOneWidget, reason: 'focus shows again');
          expect(rebuilds, 0);
          expect(wrappers..sort(), ['a', 'a', 'b', 'b'], reason: 'never c');
          tester.element(find.byType(NfPosterCard).first).markNeedsBuild();
          await tester.pump();
          expect(rebuilds, 1, reason: 'a card marked dirty');
        } finally {
          debugOnRebuildDirtyWidget = null;
          debugPrintRebuildDirtyWidgets = false;
          debugPrint = printBefore;
        }
      },
    );

    test('a ⋯ needs onOptions, which its click calls; a width is more than 0; NfCaptionLines holds one line or two', () {
      NfPosterCard poster({
        String? moreLabel,
        void Function(Offset? at)? onOptions,
        double? width,
      }) => NfPosterCard(
        artwork: art,
        title: 'Low Orbit',
        moreLabel: moreLabel,
        onOptions: onOptions,
        width: width,
      );
      NfWideCard wide({String? moreLabel}) =>
          NfWideCard(artwork: art, title: 'Glass Harbor', moreLabel: moreLabel);
      expect(() => poster(moreLabel: 'More options'), throwsAssertionError);
      expect(() => wide(moreLabel: 'More options'), throwsAssertionError);
      expect(
        () => poster(moreLabel: 'More options', onOptions: (_) {}),
        returnsNormally,
      );
      expect(() => poster(width: 0), throwsAssertionError);
      expect(() => poster(width: 120), returnsNormally);
      for (final lines in [0, 3]) {
        expect(
          () => NfCaptionLines(lines: lines, child: const SizedBox()),
          throwsAssertionError,
          reason: '$lines',
        );
      }
    });

    testWidgets(
      'the badges specimen fits each preset: its focused poster wears the ⋯ on a desktop alone, and the narrow poster is 120 dp',
      (tester) async {
        for (final preset in [
          FormFactorPreset.phonePortrait,
          FormFactorPreset.desktop,
          FormFactorPreset.tv,
        ]) {
          for (final direction in TextDirection.values) {
            final why = '${preset.name} ${direction.name}';
            final shot = await pumpSpecimen(
              tester,
              const _BadgeSpecimen(),
              preset: preset,
              direction: direction,
            );
            expect(tester.takeException(), isNull, reason: why);
            final size = tester.getSize(shot);
            expect(
              size.width <= preset.logicalSize.width &&
                  size.height <= preset.logicalSize.height,
              isTrue,
              reason: '$why: $size',
            );
            expect(find.byType(NfCardBadge), findsNWidgets(4), reason: why);
            expect(
              ringVisible(
                tester,
                find.widgetWithText(NfPosterCard, 'Low Orbit'),
              ),
              isTrue,
              reason: why,
            );
            expect(
              find.byType(NfIconButton),
              preset == FormFactorPreset.desktop
                  ? findsOneWidget
                  : findsNothing,
              reason: why,
            );
            expect(
              tester.getSize(
                _artOf(find.widgetWithText(NfPosterCard, 'Iron Choir')),
              ),
              const Size(120, 180),
              reason: why,
            );
          }
        }
      },
    );
  });

  // Fix round 1 (Ruling 3C-46): the ⋯'s wrapper is there for every card with
  // a ⋯ off a TV, and it, not the card, asks whether there is a pointer; and
  // the presses on the ⋯.
  group('the ⋯ on every device but a TV, and the presses on it', () {
    testWidgets(
      'a stylus tap on a card with a ⋯ lands, and builds nothing anew, whether the pen is removed as it lifts (iOS) or stays (Android)',
      (tester) async {
        for (final (platform, removed) in [('iOS', true), ('Android', false)]) {
          for (final withMore in [true, false]) {
            final why = '$platform, with a ⋯: $withMore';
            var built = 0;
            var taps = 0;
            await pumpKit(
              tester,
              Center(
                child: NfPosterCard(
                  artwork: _Counted(onInit: () => built++),
                  title: 'Low Orbit',
                  moreLabel: withMore ? 'More options' : null,
                  onOptions: (_) {},
                  onTap: () => taps++,
                ),
              ),
              preset: FormFactorPreset.tabletLandscape,
            );
            final at = tester.getCenter(find.byType(NfPosterCard));
            // The tracker counts a stylus as a mouse while it is in range, so
            // the tablet has a pointer from its first contact.
            final pen = await tester.createGesture(
              kind: PointerDeviceKind.stylus,
            );
            await pen.addPointer(location: at);
            await pen.down(at);
            for (var i = 0; i < 6; i++) {
              await tester.pump(const Duration(milliseconds: 16));
            }
            await pen.up();
            if (removed) await pen.removePointer();
            await tester.pumpAndSettle();
            expect([taps, built], [1, 1], reason: why);
            if (!removed) {
              await pen.removePointer();
              await tester.pumpAndSettle();
            }
          }
        }
      },
    );

    testWidgets(
      'a mouse plugged into a tablet, and unplugged, builds no card anew: the ⋯ comes and goes alone',
      (tester) async {
        var built = 0;
        await pumpKit(
          tester,
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              NfButton(
                label: 'Above',
                onPressed: () {},
                stopId: 'above',
                autofocus: true,
              ),
              const SizedBox(height: 24),
              NfPosterCard(
                artwork: _Counted(onInit: () => built++),
                title: 'Low Orbit',
                moreLabel: 'More options',
                onOptions: (_) {},
                onTap: () {},
                stopId: 'a',
              ),
            ],
          ),
          preset: FormFactorPreset.tabletLandscape,
        );
        await press(tester, 'D D');
        final more = find.byType(NfIconButton);
        expect(
          [focusedStopId(), more.evaluate().length, built],
          ['a', 0, 1],
          reason: 'keyboard focus, and no pointer',
        );
        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        await mouse.addPointer(location: const Offset(1, 1));
        await tester.pump();
        expect(
          [focusedStopId(), more.evaluate().length, built],
          ['a', 1, 1],
          reason: 'a mouse is plugged in',
        );
        await mouse.removePointer();
        await tester.pump();
        expect(
          [focusedStopId(), more.evaluate().length, built],
          ['a', 0, 1],
          reason: 'it is unplugged',
        );
      },
    );

    testWidgets(
      'a window that changes size, or its safe area, rebuilds no card and no card control, with a ⋯ or without',
      (tester) async {
        final printBefore = debugPrint;
        debugPrint = (message, {wrapWidth}) {};
        debugPrintRebuildDirtyWidgets = true;
        try {
          await pumpKit(
            tester,
            Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 24,
                children: [
                  NfPosterCard(
                    artwork: art,
                    title: 'with',
                    moreLabel: 'More options',
                    onOptions: (_) {},
                    onTap: () {},
                  ),
                  NfPosterCard(
                    artwork: art,
                    title: 'without',
                    onOptions: (_) {},
                    onTap: () {},
                  ),
                ],
              ),
            ),
            preset: FormFactorPreset.desktop,
          );
          final cards = <String>[];
          var controls = 0;
          debugOnRebuildDirtyWidget = (element, builtOnce) {
            if (!builtOnce) return;
            final widget = element.widget;
            if (widget is NfPosterCard) cards.add(widget.title);
            if (widget is NfInteractive) controls++;
          };
          final size = tester.view.physicalSize;
          final ratio = tester.view.devicePixelRatio;
          for (var i = 1; i <= 3; i++) {
            tester.view.physicalSize = Size(
              size.width - 10 * i * ratio,
              size.height,
            );
            await tester.pump();
          }
          addTearDown(tester.view.resetViewPadding);
          tester.view.viewPadding = FakeViewPadding(top: 24 * ratio);
          await tester.pump();
          expect([cards, controls], [isEmpty, 0]);
          // The count sees a card that is rebuilt.
          tester
              .element(find.widgetWithText(NfPosterCard, 'with'))
              .markNeedsBuild();
          await tester.pump();
          expect(cards, ['with'], reason: 'a card marked dirty');
        } finally {
          debugOnRebuildDirtyWidget = null;
          debugPrintRebuildDirtyWidgets = false;
          debugPrint = printBefore;
        }
      },
    );

    testWidgets(
      "a finger's tap on a ⋯ that keyboard focus shows lands on it: the press keeps the ⋯, though it hides focus",
      (tester) async {
        final options = <Offset?>[];
        var taps = 0;
        await pumpKit(
          tester,
          Center(
            child: NfPosterCard(
              artwork: art,
              title: 'Low Orbit',
              moreLabel: 'More options',
              onOptions: options.add,
              onTap: () => taps++,
              autofocus: true,
            ),
          ),
          // A desktop with a touch screen: a pointer, and a finger.
          preset: FormFactorPreset.desktop,
        );
        await tester.sendKeyEvent(
          LogicalKeyboardKey.gameButtonY,
          physicalKey: PhysicalKeyboardKey.gameButtonY,
        );
        await tester.pump();
        final disc = find.descendant(
          of: find.byType(NfIconButton),
          matching: find.byKey(const ValueKey('nf.surface')),
        );
        expect(disc, findsOneWidget, reason: 'keyboard focus shows it');
        final corner = tester.getRect(disc).bottomLeft;
        // A real finger: frames between its going down and its coming up.
        final finger = await tester.startGesture(tester.getCenter(disc));
        await tester.pump(const Duration(milliseconds: 16));
        expect(disc, findsOneWidget, reason: 'the press keeps it');
        await tester.pump(const Duration(milliseconds: 16));
        await tester.pump(const Duration(milliseconds: 16));
        await finger.up();
        await tester.pumpAndSettle();
        expect(
          [
            options,
            taps,
            ringVisible(tester, find.byType(NfPosterCard)),
            find.byType(NfIconButton).evaluate().length,
          ],
          [
            [corner],
            0,
            false,
            0,
          ],
          reason: 'the options, at its corner; focus hidden, and the ⋯ gone',
        );
      },
    );

    testWidgets(
      'a press on the ⋯ whose card leaves the tree before the press lifts throws nothing',
      (tester) async {
        final shown = ValueNotifier<bool>(true);
        addTearDown(shown.dispose);
        await pumpKit(
          tester,
          Center(
            child: ValueListenableBuilder<bool>(
              valueListenable: shown,
              builder: (context, on, _) => on
                  ? NfPosterCard(
                      artwork: art,
                      title: 'Low Orbit',
                      moreLabel: 'More options',
                      onOptions: (_) {},
                      onTap: () {},
                      autofocus: true,
                    )
                  : const SizedBox.shrink(),
            ),
          ),
          preset: FormFactorPreset.desktop,
        );
        await tester.sendKeyEvent(
          LogicalKeyboardKey.gameButtonY,
          physicalKey: PhysicalKeyboardKey.gameButtonY,
        );
        await tester.pump();
        final finger = await tester.startGesture(
          tester.getCenter(
            find.descendant(
              of: find.byType(NfIconButton),
              matching: find.byKey(const ValueKey('nf.surface')),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 16));
        // The card goes, as a lazy row lets go of one scrolled far away.
        shown.value = false;
        await tester.pump();
        expect(find.byType(NfPosterCard), findsNothing);
        // The lift goes to what the press hit, the card gone or not.
        await finger.up();
        await tester.pump();
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      "a right click on the ⋯ asks for the card's options at the pointer, as a right click anywhere on the card does (IX-20)",
      (tester) async {
        final calls = <Offset?>[];
        var taps = 0;
        await pumpKit(
          tester,
          Center(
            child: NfPosterCard(
              artwork: art,
              title: 'Low Orbit',
              moreLabel: 'More options',
              onOptions: calls.add,
              onTap: () => taps++,
            ),
          ),
          preset: FormFactorPreset.desktop,
        );
        await hover(tester, find.byType(NfPosterCard));
        final disc = find.descendant(
          of: find.byType(NfIconButton),
          matching: find.byKey(const ValueKey('nf.surface')),
        );
        // On the disc, off its centre: where the pointer is.
        final at = tester.getCenter(disc) + const Offset(5, 7);
        await tester.tapAt(
          at,
          kind: PointerDeviceKind.mouse,
          buttons: kSecondaryMouseButton,
        );
        await tester.pumpAndSettle();
        expect(
          [calls, taps],
          [
            [at],
            0,
          ],
        );
      },
    );

    testWidgets(
      'the ⋯ stays still and paints above the art as the art grows under a pointer, never covered by it',
      (tester) async {
        final frame = GlobalKey();
        await pumpKit(
          tester,
          Center(
            child: RepaintBoundary(
              key: frame,
              child: ColoredBox(
                color: const Color(0xFF000000),
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: NfPosterCard(
                    artwork: art,
                    title: 'Low Orbit',
                    moreLabel: 'More options',
                    onOptions: (_) {},
                    onTap: () {},
                  ),
                ),
              ),
            ),
          ),
          preset: FormFactorPreset.desktop,
        );
        final rest = tester.getRect(artBox());
        // Its disc 6 dp in from the top end of the grown art, from the start.
        final grown = Rect.fromCenter(
          center: rest.center,
          width: rest.width * 1.05,
          height: rest.height * 1.05,
        );
        final still = Rect.fromLTWH(
          grown.right - 6 - 32,
          grown.top + 6,
          32,
          32,
        );
        final disc = find.descendant(
          of: find.byType(NfIconButton),
          matching: find.byKey(const ValueKey('nf.surface')),
        );
        final origin = tester.getTopLeft(find.byKey(frame));
        // On the disc, below its glyph, where the grown art lies beneath it.
        final onDisc = still.center + const Offset(0, 10) - origin;
        await hover(tester, find.byType(NfPosterCard));
        for (final when in ['growing', 'grown']) {
          if (when == 'growing') {
            await tester.pump(const Duration(milliseconds: 100));
          } else {
            await tester.pumpAndSettle();
          }
          final drawn = tester.getRect(artBox());
          expect(
            [drawn.width > rest.width, drawn.contains(onDisc + origin)],
            [true, true],
            reason: '$when: the art grows under the ⋯',
          );
          expect(
            tester.getRect(disc),
            rectMoreOrLessEquals(still, epsilon: .01),
            reason: '$when: it stays still',
          );
          expectColor(
            await _pixel(tester, frame, onDisc),
            0xFF141414,
            reason: '$when: the disc, over the art',
          );
        }
      },
    );
  });
}

/// A title too long for any card's line.
const String _long = 'The Extraordinarily Long Voyage of the Midnight Ferry';

/// The art of the card that [card] finds.
Finder _artOf(Finder card) => find.descendant(of: card, matching: artBox());

/// The kinds of layer under the repaint boundary [boundary], in tree order.
List<Type> _layers(WidgetTester tester, GlobalKey boundary) {
  final kinds = <Type>[];
  void visit(Layer layer) {
    kinds.add(layer.runtimeType);
    if (layer is ContainerLayer) {
      for (
        var child = layer.firstChild;
        child != null;
        child = child.nextSibling
      ) {
        visit(child);
      }
    }
  }

  visit(
    (boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary)
        .debugLayer!,
  );
  return kinds;
}

/// The colour of the pixel at [at], in the coordinates of the repaint
/// boundary [frame], as it is drawn now.
Future<Color> _pixel(WidgetTester tester, GlobalKey frame, Offset at) async {
  final boundary =
      frame.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  late Color colour;
  await tester.runAsync(() async {
    final image = await boundary.toImage();
    final data = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    final offset = (at.dy.round() * image.width + at.dx.round()) * 4;
    colour = Color.fromARGB(
      data.getUint8(offset + 3),
      data.getUint8(offset),
      data.getUint8(offset + 1),
      data.getUint8(offset + 2),
    );
    image.dispose();
  });
  return colour;
}

/// An artwork that counts the times it is built anew.
class _Counted extends StatefulWidget {
  const _Counted({required this.onInit});

  final VoidCallback onInit;

  @override
  State<_Counted> createState() => _CountedState();
}

class _CountedState extends State<_Counted> {
  @override
  void initState() {
    super.initState();
    widget.onInit();
  }

  @override
  Widget build(BuildContext context) => art;
}

void _none() {}

/// Poster and 16:9 cards at rest, one with focus, two with the card bar and two
/// with titles too long for their line.
///
/// The focused card wears its keyboard ring off a TV and the TV look on a TV.
/// Focus shows on a TV from the first frame, and elsewhere after a key that
/// steers: after its first frame the specimen sends a game controller's Y,
/// which steers and moves nothing.
class _CardSpecimen extends StatefulWidget {
  const _CardSpecimen();

  @override
  State<_CardSpecimen> createState() => _CardSpecimenState();
}

class _CardSpecimenState extends State<_CardSpecimen> {
  @override
  void initState() {
    super.initState();
    _steerAfterFirstFrame(this);
  }

  @override
  Widget build(BuildContext context) => const Padding(
    // Room for the ring, which reaches 5 dp past the art.
    padding: EdgeInsets.all(12),
    child: Wrap(
      spacing: 12,
      runSpacing: 16,
      children: [
        NfPosterCard(
          artwork: ColoredBox(color: Color(0xFF335577)),
          title: 'Low Orbit',
          subtitle: '2024',
          onTap: _none,
        ),
        NfPosterCard(
          artwork: ColoredBox(color: Color(0xFF5B3A29)),
          title: 'Kettle & Crow',
          subtitle: 'Series · 2025',
          onTap: _none,
          autofocus: true,
        ),
        NfPosterCard(
          artwork: ColoredBox(color: Color(0xFF2E4A3B)),
          title: 'Iron Choir',
          progress: .62,
          onTap: _none,
        ),
        NfPosterCard(
          artwork: ColoredBox(color: Color(0xFF4A2E4F)),
          title: _long,
          subtitle: 'Movie · An add-on catalogue with a long name',
          onTap: _none,
        ),
        NfWideCard(
          artwork: ColoredBox(color: Color(0xFF2B3F5C)),
          title: 'Glass Harbor',
          subtitle: 'Series · 2023',
          onTap: _none,
        ),
        NfWideCard(
          artwork: ColoredBox(color: Color(0xFF5C2B3F)),
          title: 'Glass Harbor',
          subtitle: 'S1 E4 · The Lighthouse',
          progress: .34,
          size: NfWideCardSize.continueWatching,
          onTap: _none,
        ),
        NfWideCard(
          artwork: ColoredBox(color: Color(0xFF3F5C2B)),
          title: _long,
          subtitle: 'S12 E104 · An episode whose title runs long',
          onTap: _none,
        ),
      ],
    ),
  );
}

/// After the first frame of [state]'s widget, sends a game controller's Y,
/// which steers and moves nothing, so focus shows off a TV as it does on one.
void _steerAfterFirstFrame(State<StatefulWidget> state) {
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!state.mounted) return;
    HardwareKeyboard.instance
      ..handleKeyEvent(
        const KeyDownEvent(
          physicalKey: PhysicalKeyboardKey.gameButtonY,
          logicalKey: LogicalKeyboardKey.gameButtonY,
          timeStamp: Duration.zero,
        ),
      )
      ..handleKeyEvent(
        const KeyUpEvent(
          physicalKey: PhysicalKeyboardKey.gameButtonY,
          logicalKey: LogicalKeyboardKey.gameButtonY,
          timeStamp: Duration.zero,
        ),
      );
  });
}

void _noOptions(Offset? at) {}

/// Card badges, the ⋯ and a card's width (Ruling 3C-17): a poster with two
/// badges and a ⋯, which has focus; a 16:9 card with a live badge; and a
/// poster of a grid cell's width, 120 dp, with one badge.
///
/// The focused poster wears its ring and its ⋯ on a desktop, its ring alone on
/// a phone, which has no pointer, and the TV look on a TV, which has no ⋯.
/// Focus shows after a key that steers, as in [_CardSpecimen].
class _BadgeSpecimen extends StatefulWidget {
  const _BadgeSpecimen();

  @override
  State<_BadgeSpecimen> createState() => _BadgeSpecimenState();
}

class _BadgeSpecimenState extends State<_BadgeSpecimen> {
  @override
  void initState() {
    super.initState();
    _steerAfterFirstFrame(this);
  }

  @override
  Widget build(BuildContext context) => const Padding(
    // Room for the ring, which reaches 5 dp past the art.
    padding: EdgeInsets.all(12),
    child: Wrap(
      spacing: 12,
      runSpacing: 16,
      children: [
        NfPosterCard(
          artwork: ColoredBox(color: Color(0xFF335577)),
          title: 'Low Orbit',
          subtitle: 'Movie · 2025',
          badges: [
            NfCardBadge(label: 'New'),
            NfCardBadge(label: '4K'),
          ],
          moreLabel: 'More options',
          onOptions: _noOptions,
          onTap: _none,
          autofocus: true,
        ),
        NfWideCard(
          artwork: ColoredBox(color: Color(0xFF5C2B3F)),
          title: 'Lumen News',
          subtitle: 'Live channel',
          badges: [NfCardBadge(label: 'Live', tone: NfCardBadgeTone.live)],
          onTap: _none,
        ),
        NfPosterCard(
          artwork: ColoredBox(color: Color(0xFF2E4A3B)),
          title: 'Iron Choir',
          subtitle: 'Series · 2024',
          badges: [NfCardBadge(label: 'HDR')],
          width: 120,
          onTap: _none,
        ),
      ],
    ),
  );
}

/// [child] at the top start of the page, 40 dp in, and beside it an empty box
/// keyed `away`, for a pointer to leave the card for.
class _Beside extends StatelessWidget {
  const _Beside({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Align(
    alignment: AlignmentDirectional.topStart,
    child: Padding(
      padding: const EdgeInsets.all(40),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 40,
        children: [
          child,
          const SizedBox(key: ValueKey('away'), width: 100, height: 100),
        ],
      ),
    ),
  );
}
