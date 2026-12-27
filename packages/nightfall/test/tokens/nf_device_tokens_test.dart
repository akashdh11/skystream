import 'package:flutter/foundation.dart'
    show debugDefaultTargetPlatformOverride;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/src/adaptive/adaptive_types.dart';
import 'package:nightfall/src/theme/nf_fonts.dart';
import 'package:nightfall/src/tokens/nf_colors.dart';
import 'package:nightfall/src/tokens/nf_elevation.dart';
import 'package:nightfall/src/tokens/nf_motion.dart';
import 'package:nightfall/src/tokens/nf_radii.dart';
import 'package:nightfall/src/tokens/nf_sizes.dart';
import 'package:nightfall/src/tokens/nf_spacing.dart';
import 'package:nightfall/src/tokens/nf_states.dart';
import 'package:nightfall/src/tokens/nf_tokens.dart';
import 'package:nightfall/src/tokens/nf_type.dart';
import 'package:nightfall/src/tokens/nf_units.dart' show tvPx;

List<T> per<T>(T Function(DeviceClass d) f) => [
  for (final d in DeviceClass.values) f(d),
];
NfType ty(DeviceClass d) => NfType.forDevice(d);
NfSizes sz(DeviceClass d) => NfSizes.forDevice(d);
void main() {
  test('type ramp (Foundations: TV px ÷ 2)', () {
    expect(per((d) => ty(d).display.fontSize), [34, 44, 44, 30]);
    expect(per((d) => ty(d).titleL.fontSize), [24, 28, 28, 20]);
    expect(per((d) => ty(d).titleM.fontSize), [17, 20, 20, 15]);
    expect(per((d) => ty(d).body.fontSize), [15, 16, 16, 12]);
    expect(per((d) => ty(d).label.fontSize), [13, 14, 14, 11]);
    expect(per((d) => ty(d).caption.fontSize), [12, 13, 13, 10]);
    expect(
      per(
        (d) => [
          ty(d).buttonL.fontSize,
          ty(d).buttonM.fontSize,
          ty(d).buttonS.fontSize,
        ],
      ),
      [
        [15, 14, 13],
        [16, 14, 13],
        [16, 14, 13],
        [12, 11, 10],
      ],
    );
    double line(TextStyle s) => s.fontSize! * s.height!;
    expect(
      per(
        (d) => [
          for (final s in [
            ty(d).titleL,
            ty(d).titleM,
            ty(d).body,
            ty(d).label,
            ty(d).caption,
          ])
            line(s),
        ],
      ),
      [
        [30, 24, 22, 18, 16],
        [34, 28, 24, 20, 18],
        [34, 28, 24, 20, 18],
        [24, 20, 18, 15, 14],
      ].map((r) => [for (final x in r) closeTo(x, .01)]).toList(),
    );
    final p = ty(DeviceClass.phone);
    expect(
      [
        p.display,
        p.titleL,
        p.titleM,
        p.body,
        p.label,
        p.caption,
        p.buttonM,
      ].map((s) => s.fontWeight),
      const [
        FontWeight.w600,
        FontWeight.w600,
        FontWeight.w600,
        FontWeight.w400,
        FontWeight.w600,
        FontWeight.w500,
        FontWeight.w600,
      ],
    );
    expect(
      [p.display.height, p.body.fontFamily],
      [1.1, NfFonts.qualifiedFamily],
    );
  });
  test('spacing, gutters, TV gaps (TV 96 px gutter = 48 dp; 24 px control gap = 12 dp)', () {
    final s = NfSpacing.forDevice(DeviceClass.phone);
    expect(
      [s.s4, s.s8, s.s12, s.s16, s.s24, s.s32, s.s48, s.s64],
      [4, 8, 12, 16, 24, 32, 48, 64],
    );
    expect(per((d) => NfSpacing.forDevice(d).gutter), [20, 32, 48, 48]);
    expect(per((d) => NfSpacing.forDevice(d).headerToCards), [14, 14, 14, 12]);
    expect(per((d) => NfSpacing.forDevice(d).rowGap), [20, 24, 28, 28]);
    expect(NfSpacing.forDevice(DeviceClass.tv).tvControlGap, 12);
  });
  test(
    'radii (TV boards draw ×1.5: card 18, group 24, toast 32, dialog 42 px)',
    () {
      NfRadii r(DeviceClass d) => NfRadii.forDevice(d);
      expect(
        per(
          (d) => [
            r(d).badge,
            r(d).card,
            r(d).group,
            r(d).toast,
            r(d).dialog,
            r(d).downloadPoster,
            r(d).skeletonText,
          ],
        ),
        [
          [8, 12, 16, 16, 28, 8, 6],
          [8, 12, 16, 16, 28, 8, 6],
          [8, 12, 16, 16, 28, 8, 6],
          [6, 9, 12, 16, 21, 6, 4.5],
        ],
      );
      final tv = r(DeviceClass.tv);
      expect(
        [tv.popoverRow, tv.popover, tv.sheet, tv.tvRowTile, tv.tvPanelRow],
        [10, 16, 28, 12, 9],
      );
    },
  );
  test('the only four shadows; TV values are the board px ÷ 2; side panels mirror in RTL', () {
    final e = NfElevation.forDevice(DeviceClass.desktop),
        tv = NfElevation.forDevice(DeviceClass.tv);
    expect(e.popover, const [
      BoxShadow(
        color: Color(0x8C000000),
        offset: Offset(0, 16),
        blurRadius: 40,
      ),
    ]);
    expect(e.toast, e.popover);
    expect(e.dialog, const [
      BoxShadow(
        color: Color(0x73000000),
        offset: Offset(0, 24),
        blurRadius: 60,
      ),
    ]);
    expect(e.sheet, const [
      BoxShadow(
        color: Color(0x80000000),
        offset: Offset(0, -12),
        blurRadius: 32,
      ),
    ]);
    expect(tv.popover, const [
      BoxShadow(
        color: Color(0x8C000000),
        offset: Offset(0, 12),
        blurRadius: 30,
      ),
    ]); // rail hint 0 24 60 px
    expect(tv.toast, e.toast); // FB-TOAST TV 0 32 80 px
    expect(tv.dialog, const [
      BoxShadow(
        color: Color(0x73000000),
        offset: Offset(0, 18),
        blurRadius: 45,
      ),
    ]);
  });
  test('controls (Kit-Controls-1 size table)', () {
    expect(per((d) => [sz(d).buttonL, sz(d).buttonM, sz(d).buttonS]), [
      [48, 40, 32],
      [52, 40, 32],
      [52, 40, 32],
      [36, 30, 24],
    ]);
    expect(
      per((d) => [sz(d).buttonIconL, sz(d).buttonIconM, sz(d).buttonIconS]),
      [
        [20, 18, 16],
        [20, 18, 16],
        [20, 18, 16],
        [15, 13, 12],
      ],
    );
    expect(per((d) => [sz(d).iconGlyphL, sz(d).iconGlyphM, sz(d).iconGlyphS]), [
      [22, 20, 16],
      [22, 20, 16],
      [22, 20, 16],
      [16, 14, 12],
    ]);
    expect(per((d) => sz(d).touchTarget), [48, 48, 48, 0]);
    expect(
      per(
        (d) => [
          sz(d).chip,
          sz(d).chipPadding,
          sz(d).chipGap,
          sz(d).check,
          sz(d).hairline,
        ],
      ),
      [
        [32, 14, 8, 18, 1],
        [32, 14, 8, 18, 1],
        [32, 14, 8, 18, 1],
        [28, 12, 6, 12.5, 0.75],
      ],
    );
    expect(per((d) => [sz(d).field, sz(d).searchField, sz(d).fieldIcon]), [
      [48, 48, 20],
      [48, 48, 20],
      [44, 44, 20],
      [36, 44, 15],
    ]);
    expect(per((d) => [sz(d).listRow1, sz(d).listRow2, sz(d).menuRow]), [
      [56, 72, 56],
      [56, 72, 48],
      [56, 72, 40],
      [42, 54, 42],
    ]);
    expect(
      per(
        (d) => [
          sz(d).spinnerXs,
          sz(d).spinnerS,
          sz(d).spinnerM,
          sz(d).spinnerL,
        ],
      ),
      [
        [16, 20, 32, 48],
        [16, 20, 32, 48],
        [16, 20, 32, 48],
        [12, 15, 24, 36],
      ],
    );
    expect(
      per(
        (d) => [
          sz(d).spinnerStrokeXs,
          sz(d).spinnerStrokeS,
          sz(d).spinnerStrokeM,
          sz(d).spinnerStrokeL,
        ],
      ),
      [
        [2, 2.4, 3, 4],
        [2, 2.4, 3, 4],
        [2, 2.4, 3, 4],
        [1.5, 1.5, 2, 2.5],
      ],
    );
    final s = sz(DeviceClass.tv);
    expect(
      [
        s.ringGap,
        s.ringWidth,
        s.tvControlScale,
        s.tvControlReach,
        s.transportScale,
        s.clearDisc,
        s.menuWidth,
        s.menuWidthWide,
      ],
      // The TV-Search board's clear disc, 56 px (1C Ruling 41).
      [2, 3, 1.1, 8, 1.05, 28, 248, 300],
    );
    expect(per((d) => sz(d).clearDisc), [32, 32, 32, 28]);
  });
  // Plan 3T, Task 3T-1 (Ruling 3T-3): the letter grid's key, square. Six keys
  // 12 dp apart make U3's keyboard column, 276 dp, on a TV.
  test(
    'letterKey is 36 dp on a TV and 40 dp on a phone, a tablet and a desktop',
    () {
      expect(per((d) => sz(d).letterKey), [40, 40, 40, 36]);
      expect(sz(DeviceClass.tv).letterKey, tvPx(72));
      expect(
        6 * sz(DeviceClass.tv).letterKey +
            5 * NfSpacing.forDevice(DeviceClass.tv).tvControlGap,
        276,
      );
    },
  );
  test('a toast\'s hairline is 1 dp on every device: the TV board draws it at 2 px, and not at the hairline\'s 0.75 dp (FB-TOAST; 1C Ruling 163)', () {
    expect(per((d) => sz(d).toastHairline), [1, 1, 1, 1]);
    expect(sz(DeviceClass.tv).toastHairline, tvPx(2));
  });

  test('one hairline: 1 dp, and 0.75 dp on a TV, the board\'s 1.5 px (1C Ruling 158)', () {
    expect(per((d) => sz(d).hairline), [1, 1, 1, 0.75]);
  });
  test('a menu row\'s glyph: 24 on a phone, 20 on a tablet and a desktop, 15 dp on a TV; its check is buttonIconL (1C Rulings 128, 136)', () {
    expect(per((d) => sz(d).menuGlyph), [24, 20, 20, 15]);
    expect(per((d) => sz(d).buttonIconL), [20, 20, 20, 15]);
  });
  // Lifted from NfIconButton in 1C-15 (1C Ruling 67), so that the icon button
  // and the navigation badge (KC-ICONBUTTONS Badge, KC-NAV) draw one dot.
  test('the badge dot: 8 dp and 6 on a TV, 6 dp in from its corner (5 on a TV), cut out by 2 dp on every device', () {
    expect(per((d) => [sz(d).badgeDot, sz(d).badgeDotInset]), [
      [8, 6],
      [8, 6],
      [8, 6],
      [6, 5],
    ]);
    // The board gives the cut-out in dp, so a TV does not halve it.
    expect(per((d) => sz(d).badgeDotCutOut), [2, 2, 2, 2]);
  });
  test('a line at a text scale is the kit\'s one reading: rounded up to a whole dp, and a whole one kept whole (1C Ruling 158)', () {
    final phone = NfType.forDevice(DeviceClass.phone);
    final desktop = NfType.forDevice(DeviceClass.desktop);
    TextScaler at(double scale) => TextScaler.linear(scale);
    // The phone's label, 13 on 18: 19.8 at 110 % takes 20, and 36 at 200 %.
    expect(scaledLineHeight(at(1.1), phone.label), 20);
    expect(scaledLineHeight(at(2.0), phone.label), 36);
    expect(scaledLineHeight(at(1.0), phone.caption), 16);
    // The desktop's label, 14 on 20, is 22 at 110 %, which the doubles make
    // 22.000000000000004: still 22, not 23 (precisionErrorTolerance).
    expect(14 * 1.1 * (20 / 14), greaterThan(22));
    expect(scaledLineHeight(at(1.1), desktop.label), 22);
    expect(scaledLineHeight(at(1.6), desktop.label), 32);
  });
  // Plan 6A, Task 6A-1 (§4): the settings row and what goes with it.
  test("a settings row's sizes (plan 6A §4)", () {
    expect(per((d) => sz(d).row), [64, 64, 60, 48]);
    expect(per((d) => sz(d).rowPadding), const [
      EdgeInsetsDirectional.fromSTEB(12, 10, 12, 10),
      EdgeInsetsDirectional.fromSTEB(12, 10, 12, 10),
      EdgeInsetsDirectional.fromSTEB(12, 10, 12, 10),
      EdgeInsetsDirectional.fromSTEB(18, 7.5, 18, 7.5),
    ]);
    expect(per((d) => [sz(d).rowPartGap, sz(d).rowTextGap]), [
      [14, 2],
      [14, 2],
      [14, 2],
      [12, 1.5],
    ]);
    expect(
      per(
        (d) => [
          sz(d).rowTile,
          sz(d).rowTileRadius,
          sz(d).rowTileIcon,
          sz(d).rowEndIcon,
        ],
      ),
      [
        [36, 10, 20, 18],
        [36, 10, 20, 18],
        [36, 10, 20, 18],
        [27, 7.5, 14, 13.5],
      ],
    );
  });
  test("a group's card, the distances the page keeps, and the line between two rows (plan 6A §4)", () {
    expect(
      per((d) => [sz(d).groupPadding, sz(d).groupsApart, sz(d).rowsApart]),
      [
        [4, 24, 0],
        [4, 24, 0],
        [4, 24, 0],
        // A TV's rows are cards of their own, so their group has none.
        [0, 18, 6],
      ],
    );
    // 66 at the start is a row's padding, its tile, the gap after it and this.
    final phone = sz(DeviceClass.phone);
    expect(phone.rowDividerInset, 4);
    expect(
      phone.rowPadding.start +
          phone.rowTile +
          phone.rowPartGap +
          phone.rowDividerInset,
      66,
    );
  });
  test('the switch, the caption over a group and the note (plan 6A §4)', () {
    expect(per((d) => sz(d).switchTrack), const [
      Size(52, 32),
      Size(52, 32),
      Size(52, 32),
      Size(39, 24),
    ]);
    expect(
      per(
        (d) => [sz(d).switchThumbOn, sz(d).switchThumbOff, sz(d).switchBorder],
      ),
      [
        [24, 16, 2],
        [24, 16, 2],
        [24, 16, 2],
        [18, 12, 1.5],
      ],
    );
    expect(per((d) => sz(d).rowCaptionPadding), const [
      EdgeInsetsDirectional.fromSTEB(4, 0, 4, 8),
      EdgeInsetsDirectional.fromSTEB(4, 0, 4, 8),
      EdgeInsetsDirectional.fromSTEB(4, 0, 4, 8),
      EdgeInsetsDirectional.fromSTEB(3, 0, 3, 6),
    ]);
    // A TV's note: the panel board's 20 · 28 px, 16 px and 30 px.
    expect(per((d) => sz(d).notePadding), const [
      EdgeInsetsDirectional.fromSTEB(16, 12, 16, 12),
      EdgeInsetsDirectional.fromSTEB(16, 12, 16, 12),
      EdgeInsetsDirectional.fromSTEB(16, 12, 16, 12),
      EdgeInsetsDirectional.fromSTEB(14, 10, 14, 10),
    ]);
    expect(per((d) => [sz(d).noteGap, sz(d).noteIcon]), [
      [12, 20],
      [12, 20],
      [12, 20],
      [8, 15],
    ]);
  });
  test('the box of a code to type (plan 6E §5)', () {
    // A TV's: 84 px, 24 px, 15 px, 30 px and 48 px.
    expect(per((d) => sz(d).codeBox), [56, 56, 56, 42]);
    expect(per((d) => sz(d).codePadding), [16, 16, 16, 12]);
    expect(per((d) => sz(d).codeGap), [10, 10, 10, 7.5]);
    expect(per((d) => sz(d).codeIcon), [20, 20, 20, 15]);
    expect(per((d) => sz(d).codeText), [26, 26, 26, 24]);
  });

  test('the slider, the stepper and the swatch (plan 6B §5)', () {
    // A TV's: 24 px, 152 px, 36 px and 12 px.
    expect(per((d) => sz(d).swatch), [22, 22, 22, 12]);
    for (final sizes in per(sz)) {
      expect(
        [
          sizes.slider,
          sizes.sliderTrack,
          sizes.sliderThumb,
          sizes.sliderThumbActive,
          sizes.sliderHalo,
          sizes.sliderDot,
        ],
        [48, 4, 20, 24, 8, 2],
      );
      expect(
        [sizes.stepperSlot, sizes.stepperChevron, sizes.stepperGap],
        [76, 18, 6],
      );
    }
  });
  test('cards and rails (Kit-Cards-1 size table)', () {
    expect(per((d) => sz(d).poster), const [
      Size(112, 168),
      Size(140, 210),
      Size(176, 264),
      Size(112, 168),
    ]);
    expect(per((d) => sz(d).wide), const [
      Size(200, 113),
      Size(240, 135),
      Size(300, 169),
      Size(192, 108),
    ]);
    expect(per((d) => sz(d).continueCard), const [
      Size(232, 130),
      Size(264, 148),
      Size(304, 171),
      Size(200, 112.5),
    ]);
    expect(
      per((d) => [sz(d).railGapPoster, sz(d).railGapWide, sz(d).captionGap]),
      [
        [10, 12, 8],
        [14, 14, 8],
        [16, 16, 8],
        [16, 16, 6],
      ],
    );
    expect(
      per(
        (d) => [
          sz(d).cardBar,
          sz(d).cardBarInset,
          sz(d).railHeading,
          sz(d).endTileWidth,
        ],
      ),
      [
        [4, 10, 28, 112],
        [4, 12, 32, 140],
        [4, 12, 32, 176],
        [4, 9, 0, 112],
      ],
    );
    expect(sz(DeviceClass.desktop).railArrow, 40);
  });
  test('a progress bar and its caption (CARD-13)', () {
    expect(per((d) => [sz(d).progressBar, sz(d).progressGap]), [
      [4, 6],
      [4, 6],
      [4, 6],
      [3, 4.5],
    ]);
  });
  test(
    'the row with art, two lines, a status, a bar and its actions (CARD-13)',
    () {
      expect(per((d) => sz(d).mediaRowArt), const [
        Size(64, 96),
        Size(72, 108),
        Size(72, 108),
        Size(48, 72),
      ]);
      expect(
        per(
          (d) => [
            sz(d).mediaRowPadding,
            sz(d).mediaRowSpace,
            sz(d).mediaRowActionsGap,
            sz(d).mediaRowLineGap,
            sz(d).mediaRowProgressGap,
            sz(d).mediaRowGap,
          ],
        ),
        [
          [10, 14, 12, 4, 8, 8],
          [10, 14, 12, 4, 8, 10],
          [10, 14, 12, 4, 8, 10],
          [7.5, 10.5, 9, 3, 6, 6],
        ],
      );
      expect(per((d) => [sz(d).statusGlyph, sz(d).statusGap]), [
        [14, 5],
        [15, 5],
        [15, 5],
        [11.5, 4],
      ]);
      expect(per((d) => [sz(d).compactRowInset, sz(d).compactRowGap]), [
        [24, 4],
        [24, 4],
        [24, 4],
        [18, 3],
      ]);
      final onTv = sz(DeviceClass.tv);
      expect([onTv.tvChevronBox, onTv.tvChevron], [24, 15]);
    },
  );
  test('the round check (CARD-13)', () {
    expect(
      per(
        (d) => [sz(d).roundCheck, sz(d).roundCheckGlyph, sz(d).roundCheckRing],
      ),
      [
        [24, 15, 2],
        [24, 15, 2],
        [24, 15, 2],
        [18, 11, 1.5],
      ],
    );
  });
  test(
    'the bar at a page\'s top is 56 dp high: right under the status bar over '
    'the bottom pill, and on the top pill\'s line in every other window, with '
    'Back as far from the side as from the top',
    () {
      for (final device in DeviceClass.values) {
        final sizes = sz(device);
        if (device == DeviceClass.tv) {
          expect(() => sizes.barMiddle(NavChrome.tvRail), throwsArgumentError);
          continue;
        }
        expect(
          {
            for (final chrome in NavChrome.values)
              if (chrome != NavChrome.tvRail)
                chrome: [
                  sizes.barTop(chrome),
                  sizes.barMiddle(chrome),
                  sizes.barFoot(chrome),
                  sizes.barSide(chrome, gutter: 20),
                  sizes.barSide(chrome, gutter: 20, safe: 24),
                  sizes.barSide(chrome, gutter: 20, safe: 59),
                  sizes.barGap(chrome),
                ],
          },
          {
            NavChrome.bottomPill: [0, 28, 56, 20, 44, 79, 12],
            NavChrome.landscapeTopPill: [24, 52, 80, 32, 32, 59, 16],
            NavChrome.iconTopPill: [24, 52, 80, 32, 32, 59, 16],
            NavChrome.labelledTopPill: [24, 52, 80, 32, 32, 59, 16],
          },
          reason: device.name,
        );
      }
    },
  );
  test(
    'under a window\'s own buttons, on Windows and Linux, that bar starts 42 dp '
    'from the window\'s edge, whatever they take; nowhere else does it move',
    () {
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final sizes = sz(DeviceClass.desktop);
      for (final platform in TargetPlatform.values) {
        debugDefaultTargetPlatformOverride = platform;
        final hasButtons =
            platform == TargetPlatform.windows ||
            platform == TargetPlatform.linux;
        for (final chrome in [
          NavChrome.landscapeTopPill,
          NavChrome.iconTopPill,
          NavChrome.labelledTopPill,
        ]) {
          for (final strip in [32.0, 40.0]) {
            final top = hasButtons ? 42 : strip + 24;
            expect(strip + sizes.barTop(chrome, safe: strip), top);
            expect(strip + sizes.barMiddle(chrome, safe: strip), top + 28);
            expect(strip + sizes.barFoot(chrome, safe: strip), top + 56);
          }
          // In full screen there are none.
          expect(sizes.barTop(chrome), 24);
        }
        expect(sizes.barTop(NavChrome.bottomPill, safe: 40), 0);
        expect(sizes.barSide(NavChrome.labelledTopPill, gutter: 48), 32);
      }
    },
  );
  test('the bottom pill stands 21 dp above the window\'s edge on iOS, whatever '
      'the system keeps there, and everywhere else on the room it keeps, never '
      'nearer to the edge than 8 dp', () {
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    for (final platform in TargetPlatform.values) {
      debugDefaultTargetPlatformOverride = platform;
      for (final device in DeviceClass.values) {
        expect(
          // No bar or a Home button, gesture lines of three phones, an iPad's
          // home indicator among them, and an iPhone's, Android's three buttons.
          [0.0, 16.0, 24.0, 32.0, 34.0, 48.0].map(sz(device).bottomLift),
          platform == TargetPlatform.iOS
              ? [21, 21, 21, 21, 21, 21]
              : [8, 16, 24, 32, 34, 48],
          reason: '${platform.name}, ${device.name}',
        );
      }
    }
  });
  test('nav chromes, overlays, toasts and empty states', () {
    final s = sz(DeviceClass.phone);
    expect(
      [s.bottomPill, s.bottomPillCompact, s.bottomItem, s.grabber],
      const [Size(232, 60), Size(164, 44), Size(55, 48), Size(36, 4)],
    );
    expect(
      [
        s.bottomItemCompact,
        s.bottomGlyph,
        s.bottomGlyphCompact,
        s.bottomPadding,
        s.searchButton,
        s.searchButtonCompact,
        s.bottomGap,
        s.shrinkAfter,
      ],
      [36, 24, 20, 5, 60, 44, 8, 24],
    );
    expect(
      [
        s.topPillIcon,
        s.topItemIcon,
        s.topGlyphIcon,
        s.topPillLabelled,
        s.topItemLabelled,
        s.topGlyphLabelled,
        s.topLabelGap,
        s.topItemPaddingStart,
        s.topItemPaddingEnd,
      ],
      [52, 40, 22, 56, 44, 20, 8, 14, 18],
    );
    expect(
      [
        s.tvRailWidth,
        s.tvRailInset,
        s.tvRailPadding,
        s.tvRailItem,
        s.tvRailGlyph,
        s.tvRailGap,
        s.tvHintHeight,
        s.tvHintPadding,
        s.tvHintOffset,
      ],
      [36, 20, 6, 28, 14, 7, 24, 10, 52],
    );
    expect([s.dialogWidth, s.sideSheetWidth, s.tvPanelWidth], [560, 400, 360]);
    expect(per((d) => sz(d).alertWidth), [312, 400, 440, 420]);
    expect(per((d) => sz(d).alertPadding), const [
      EdgeInsetsDirectional.fromSTEB(24, 24, 24, 20),
      EdgeInsetsDirectional.fromSTEB(28, 28, 28, 24),
      EdgeInsetsDirectional.fromSTEB(28, 28, 28, 24),
      EdgeInsetsDirectional.all(28),
    ]);
    expect(
      [s.dialogPadding, s.sheetPadding, s.sidePanelPadding, s.tvPanelPadding],
      const [
        EdgeInsetsDirectional.fromSTEB(28, 28, 28, 24),
        EdgeInsetsDirectional.fromSTEB(20, 0, 20, 20),
        EdgeInsetsDirectional.fromSTEB(20, 24, 20, 24),
        EdgeInsetsDirectional.fromSTEB(24, 28, 24, 24),
      ],
    );
    expect(per((d) => [sz(d).toastMinWidth, sz(d).toastMaxWidth]), [
      [200, 350],
      [240, 400],
      [280, 440],
      [240, 360],
    ]);
    expect(per((d) => sz(d).toastPadding), const [
      EdgeInsetsDirectional.fromSTEB(10, 10, 14, 10),
      EdgeInsetsDirectional.fromSTEB(12, 12, 16, 12),
      EdgeInsetsDirectional.fromSTEB(12, 12, 16, 12),
      EdgeInsetsDirectional.fromSTEB(12, 12, 16, 12),
    ]);
    expect([s.toastDisc, s.toastIcon, s.toastGap], [32, 18, 12]);
    expect(per((d) => [sz(d).emptyDisc, sz(d).emptyIcon, sz(d).emptyBodyMax]), [
      [64, 28, 300],
      [72, 32, 420],
      [80, 36, 440],
      [60, 26, 400],
    ]);
    expect(
      per(
        (d) => [
          sz(d).emptyGapDisc,
          sz(d).emptyGapTitle,
          sz(d).emptyGapBody,
          sz(d).emptyGapButtons,
        ],
      ),
      [
        [16, 8, 24, 12],
        [20, 8, 28, 12],
        [20, 8, 28, 12],
        [16, 6, 20, 12],
      ],
    );
    expect(s.emptyStackWidth, 280);
  });
  testWidgets('context.nf reads the bundle and fails loudly without one', (
    tester,
  ) async {
    late NfTokens seen;
    await tester.pumpWidget(
      Theme(
        data: ThemeData(extensions: [NfTokens.forDevice(DeviceClass.tv)]),
        child: Builder(
          builder: (c) {
            seen = c.nf;
            return const SizedBox();
          },
        ),
      ),
    );
    expect(
      [
        seen.device,
        seen.typography.body.fontSize,
        seen.sizes.buttonM,
        seen.spacing.gutter,
      ],
      [DeviceClass.tv, 12, 30, 48],
    );
    await tester.pumpWidget(
      Builder(
        builder: (c) => Text('${c.nf}', textDirection: TextDirection.ltr),
      ),
    );
    expect(tester.takeException(), isA<FlutterError>());
  });

  // Beyond the brief's tests above: what its step 3 and the 1C-1 review's
  // carry ask for and they do not reach.
  test('forDevice hands out one shared instance per device, and the bundle holds that device\'s own parts', () {
    for (final d in DeviceClass.values) {
      final t = NfTokens.forDevice(d);
      expect(identical(t, NfTokens.forDevice(d)), isTrue, reason: '$d');
      expect(t.device, d);
      expect(t.colors, const NfColors());
      expect(identical(t.states, const NfStates()), isTrue);
      expect(identical(t.motion, const NfMotion()), isTrue);
      for (final (part, again) in [
        (NfSpacing.forDevice(d), NfSpacing.forDevice(d)),
        (NfRadii.forDevice(d), NfRadii.forDevice(d)),
        (NfType.forDevice(d), NfType.forDevice(d)),
        (NfElevation.forDevice(d), NfElevation.forDevice(d)),
        (NfSizes.forDevice(d), NfSizes.forDevice(d)),
      ]) {
        expect(
          identical(part, again),
          isTrue,
          reason: '$d ${part.runtimeType}',
        );
      }
      expect(
        [
          identical(t.spacing, NfSpacing.forDevice(d)),
          identical(t.radii, NfRadii.forDevice(d)),
          identical(t.typography, NfType.forDevice(d)),
          identical(t.elevation, NfElevation.forDevice(d)),
          identical(t.sizes, NfSizes.forDevice(d)),
        ],
        everyElement(isTrue),
        reason: '$d',
      );
    }
    expect(
      identical(
        NfTokens.forDevice(DeviceClass.phone),
        NfTokens.forDevice(DeviceClass.tablet),
      ),
      isFalse,
    );
  });
  test('NfTokens is equal by device and colours alone; copyWith swaps the colours and nothing else', () {
    const red = Color(0xFFFF0000);
    // Built at run time, so not a shared constant.
    NfColors withAccent(Color accent) => NfColors(accent: accent);
    final tv = NfTokens.forDevice(DeviceClass.tv);
    final tvRed = tv.copyWith(colors: withAccent(red));
    expect(tvRed, isNot(tv));
    expect([tvRed.device, tvRed.colors.accent], [DeviceClass.tv, red]);
    expect([
      identical(tvRed.spacing, tv.spacing),
      identical(tvRed.radii, tv.radii),
      identical(tvRed.typography, tv.typography),
      identical(tvRed.elevation, tv.elevation),
      identical(tvRed.sizes, tv.sizes),
      identical(tvRed.states, tv.states),
      identical(tvRed.motion, tv.motion),
    ], everyElement(isTrue));
    final again = tv.copyWith(colors: withAccent(red));
    expect(identical(again, tvRed), isFalse);
    expect([again, again.hashCode], [tvRed, tvRed.hashCode]);
    // Nothing to change: the same object.
    expect(identical(tv.copyWith(), tv), isTrue);
    expect(
      identical(tv.copyWith(colors: withAccent(const Color(0xFFE6E6E6))), tv),
      isTrue,
    );
    // Another device, or another accent, is another bundle.
    final phoneRed = NfTokens.forDevice(DeviceClass.phone)
        .copyWith(colors: withAccent(red));
    expect(phoneRed, isNot(tvRed));
    expect(tvRed.copyWith(colors: const NfColors()), tv);
  });
  test('themes built from the same tokens are equal, so a rebuild repaints nothing', () {
    const blue = Color(0xFF3366FF);
    // Built at run time, so not a shared constant.
    NfColors withAccent(Color accent) => NfColors(accent: accent);
    ThemeData theme(DeviceClass d, {Color? accent}) {
      final tokens = NfTokens.forDevice(d);
      return ThemeData(
        extensions: [
          accent == null ? tokens : tokens.copyWith(colors: withAccent(accent)),
        ],
      );
    }

    for (final d in DeviceClass.values) {
      expect(
        [theme(d), theme(d).hashCode],
        [theme(d), theme(d).hashCode],
        reason: '$d',
      );
      expect(
        [theme(d, accent: blue), theme(d, accent: blue).hashCode],
        [theme(d, accent: blue), theme(d, accent: blue).hashCode],
      );
      expect(theme(d, accent: blue), isNot(theme(d)));
    }
    expect(theme(DeviceClass.phone), isNot(theme(DeviceClass.tv)));
  });
  testWidgets(
    'context.nf is the bundle the theme carries; a dependent rebuilds when the tokens differ and not otherwise',
    (tester) async {
      const blue = Color(0xFF3366FF);
      // Built at run time, so not a shared constant.
      NfColors withAccent(Color accent) => NfColors(accent: accent);
      // The same widget each time, so only a change the theme announces
      // rebuilds it.
      var builds = 0;
      late NfTokens seen;
      final probe = Builder(
        builder: (c) {
          builds++;
          seen = c.nf;
          return const SizedBox();
        },
      );
      Widget under(NfTokens tokens) => Theme(
        data: ThemeData(extensions: [tokens]),
        child: probe,
      );
      final phone = NfTokens.forDevice(DeviceClass.phone);
      final blueTokens = phone.copyWith(colors: withAccent(blue));
      await tester.pumpWidget(under(blueTokens));
      expect([builds, identical(seen, blueTokens)], [1, true]);
      // The app theme is built again, from another bundle of the same device and
      // accent: equal, so nothing is told.
      final again = phone.copyWith(colors: withAccent(blue));
      expect(identical(again, blueTokens), isFalse);
      await tester.pumpWidget(under(again));
      expect(builds, 1);
      await tester.pumpWidget(under(phone));
      expect([builds, identical(seen, phone)], [2, true]);
      await tester.pumpWidget(under(NfTokens.forDevice(DeviceClass.tv)));
      expect([builds, seen.device], [3, DeviceClass.tv]);
    },
  );
  testWidgets(
    'NfTokens.of fails with the plan\'s message, without a theme and with a theme that has no tokens',
    (tester) async {
      const message =
          'NfTokens: no Nightfall theme above this widget; build the app theme with NfTheme.build';
      Widget reads() => Builder(
        builder: (c) {
          NfTokens.of(c);
          return const SizedBox();
        },
      );
      await tester.pumpWidget(reads());
      expect(
        tester.takeException(),
        isA<FlutterError>().having((e) => e.message, 'message', message),
      );
      await tester.pumpWidget(
        Theme(
          data: ThemeData(extensions: const [NfColors()]),
          child: reads(),
        ),
      );
      expect(
        tester.takeException(),
        isA<FlutterError>().having((e) => e.message, 'message', message),
      );
    },
  );
  test('they step at halfway instead of blending, and keep themselves without a counterpart', () {
    void steps<T extends ThemeExtension<T>>(T phone, T tv) {
      expect(identical(phone.copyWith(), phone), isTrue, reason: '$T');
      expect(identical(phone.lerp(tv, 0.49), phone), isTrue, reason: '$T');
      expect(identical(phone.lerp(tv, 0.5), tv), isTrue, reason: '$T');
      expect(identical(phone.lerp(null, 0.9), phone), isTrue, reason: '$T');
    }

    steps(
      NfSpacing.forDevice(DeviceClass.phone),
      NfSpacing.forDevice(DeviceClass.tv),
    );
    steps(
      NfRadii.forDevice(DeviceClass.phone),
      NfRadii.forDevice(DeviceClass.tv),
    );
    steps(
      NfType.forDevice(DeviceClass.phone),
      NfType.forDevice(DeviceClass.tv),
    );
    steps(
      NfElevation.forDevice(DeviceClass.phone),
      NfElevation.forDevice(DeviceClass.tv),
    );
    steps(
      NfSizes.forDevice(DeviceClass.phone),
      NfSizes.forDevice(DeviceClass.tv),
    );
    steps(
      NfTokens.forDevice(DeviceClass.phone),
      NfTokens.forDevice(DeviceClass.tv),
    );
  });
  test('every device types in Instrument Sans with the same weights, a line height and no colour; a tablet uses the desktop ramp', () {
    for (final d in DeviceClass.values) {
      final t = ty(d);
      final styles = [
        t.display,
        t.titleL,
        t.titleM,
        t.body,
        t.label,
        t.caption,
        t.buttonL,
        t.buttonM,
        t.buttonS,
      ];
      expect(
        [for (final s in styles) s.fontFamily],
        everyElement(NfFonts.qualifiedFamily),
        reason: '$d',
      );
      expect(
        [for (final s in styles) s.fontFamilyFallback],
        everyElement(NfFonts.fallback),
        reason: "$d: the device's own fonts",
      );
      expect(
        [for (final s in styles) s.fontWeight],
        const [
          FontWeight.w600,
          FontWeight.w600,
          FontWeight.w600,
          FontWeight.w400,
          FontWeight.w600,
          FontWeight.w500,
          FontWeight.w600,
          FontWeight.w600,
          FontWeight.w600,
        ],
        reason: '$d',
      );
      expect(
        [for (final s in styles) s.color],
        everyElement(isNull),
        reason: '$d',
      );
      expect(
        [for (final s in styles) s.height],
        everyElement(isNotNull),
        reason: '$d',
      );
      expect(
        [
          t.display.height,
          t.buttonL.height,
          t.buttonM.height,
          t.buttonS.height,
        ],
        [1.1, 1.2, 1.2, 1.2],
        reason: '$d',
      );
    }
    final tablet = ty(DeviceClass.tablet), desktop = ty(DeviceClass.desktop);
    expect(
      [
        tablet.display,
        tablet.titleL,
        tablet.titleM,
        tablet.body,
        tablet.label,
        tablet.caption,
        tablet.buttonL,
        tablet.buttonM,
        tablet.buttonS,
      ],
      [
        desktop.display,
        desktop.titleL,
        desktop.titleM,
        desktop.body,
        desktop.label,
        desktop.caption,
        desktop.buttonL,
        desktop.buttonM,
        desktop.buttonS,
      ],
    );
  });
  test('the TV\'s shadows cannot be changed', () {
    final tv = NfElevation.forDevice(DeviceClass.tv);
    for (final shadows in [tv.popover, tv.toast, tv.dialog, tv.sheet]) {
      expect(() => shadows.add(const BoxShadow()), throwsUnsupportedError);
    }
  });
  test('phone, tablet and desktop share the shadows and radii the boards draw once, and the toast and sheet shadows are every device\'s', () {
    final e = [for (final d in DeviceClass.values) NfElevation.forDevice(d)];
    for (final d in [DeviceClass.tablet, DeviceClass.desktop]) {
      final other = NfElevation.forDevice(d);
      expect(
        [other.popover, other.dialog],
        [e[0].popover, e[0].dialog],
        reason: '$d',
      );
    }
    expect([for (final x in e) x.toast], everyElement(e[0].toast));
    expect([for (final x in e) x.sheet], everyElement(e[0].sheet));
  });
  test('what the boards draw once is one value on all four devices, though the brief reads it on one', () {
    // Spacing: the 4-pt scale and the TV control gap.
    List<double> spacing(NfSpacing s) => [
      s.s4,
      s.s8,
      s.s12,
      s.s16,
      s.s24,
      s.s32,
      s.s48,
      s.s64,
      s.tvControlGap,
    ];
    // Radii the TV pins and the others do not.
    List<double> radii(NfRadii r) => [
      r.popoverRow,
      r.popover,
      r.sheet,
      r.tvRowTile,
      r.tvPanelRow,
    ];
    List<Object> sizes(NfSizes s) => [
      s.ringGap,
      s.ringWidth,
      s.tvControlScale,
      s.tvControlReach,
      s.transportScale,
      s.menuWidth,
      s.menuWidthWide,
      s.railArrow,
      s.railArrowGlyph,
      s.badgeDotCutOut,
      s.bottomPill,
      s.bottomPillCompact,
      s.bottomItem,
      s.bottomItemCompact,
      s.bottomGlyph,
      s.bottomGlyphCompact,
      s.bottomPadding,
      s.searchButton,
      s.searchButtonCompact,
      s.bottomGap,
      s.shrinkAfter,
      s.topPillIcon,
      s.topItemIcon,
      s.topGlyphIcon,
      s.topPillLabelled,
      s.topItemLabelled,
      s.topGlyphLabelled,
      s.topLabelGap,
      s.topItemPaddingStart,
      s.topItemPaddingEnd,
      s.tvRailWidth,
      s.tvRailInset,
      s.tvRailPadding,
      s.tvRailItem,
      s.tvRailGlyph,
      s.tvRailGap,
      s.tvHintHeight,
      s.tvHintPadding,
      s.tvHintOffset,
      s.grabber,
      s.dialogWidth,
      s.sideSheetWidth,
      s.tvPanelWidth,
      s.dialogPadding,
      s.sheetPadding,
      s.sidePanelPadding,
      s.tvPanelPadding,
      s.toastDisc,
      s.toastIcon,
      s.toastGap,
      s.emptyStackWidth,
      s.rowDividerInset,
    ];
    for (final d in DeviceClass.values) {
      expect(
        spacing(NfSpacing.forDevice(d)),
        spacing(NfSpacing.forDevice(DeviceClass.phone)),
        reason: '$d',
      );
      expect(radii(NfRadii.forDevice(d)), [10, 16, 28, 12, 9], reason: '$d');
      expect(sizes(sz(d)), sizes(sz(DeviceClass.phone)), reason: '$d');
      // An end tile is as wide as a poster.
      expect(sz(d).endTileWidth, sz(d).poster.width, reason: '$d');
    }
  });

  // Fix round 1 (1C Ruling 38): a field named `type` would override
  // ThemeExtension.type, the key a ThemeData files an extension under.
  test('a theme files the bundle under NfTokens, so extension<NfTokens>() returns that very bundle', () {
    const blue = Color(0xFF3366FF);
    // Built at run time, so not a shared constant.
    NfColors withAccent(Color accent) => NfColors(accent: accent);
    for (final d in DeviceClass.values) {
      final tokens = NfTokens.forDevice(d);
      final theme = ThemeData(extensions: [tokens]);
      expect(
        identical(theme.extension<NfTokens>(), tokens),
        isTrue,
        reason: '$d',
      );
      expect(theme.extensions.keys.toList(), [NfTokens], reason: '$d');
      // A bundle with the person's own accent is filed the same way.
      final tweaked = tokens.copyWith(colors: withAccent(blue));
      expect(
        identical(
          ThemeData(extensions: [tweaked]).extension<NfTokens>(),
          tweaked,
        ),
        isTrue,
        reason: '$d',
      );
    }
  });
  test('the bundle and its eight parts are each filed under their own class, as the app theme installs them', () {
    for (final d in DeviceClass.values) {
      final t = NfTokens.forDevice(d), ramp = NfType.forDevice(d);
      final theme = ThemeData(
        extensions: [
          t,
          t.colors,
          t.states,
          t.spacing,
          t.radii,
          ramp,
          t.elevation,
          t.motion,
          t.sizes,
        ],
      );
      expect(theme.extensions.keys.toSet(), {
        NfTokens,
        NfColors,
        NfStates,
        NfSpacing,
        NfRadii,
        NfType,
        NfElevation,
        NfMotion,
        NfSizes,
      }, reason: '$d');
      expect(identical(theme.extension<NfTokens>(), t), isTrue, reason: '$d');
      expect(identical(theme.extension<NfType>(), ramp), isTrue, reason: '$d');
    }
  });
  test('tracking and leading as the boards draw them: display −0.02 em, titleL −0.01 em, the rest 0, '
      'every style on CSS half-leading (1C Ruling 39)', () {
    expect(per((d) => ty(d).display.letterSpacing), [
      -0.68,
      -0.88,
      -0.88,
      -0.6,
    ]);
    expect(per((d) => ty(d).titleL.letterSpacing), [-0.24, -0.28, -0.28, -0.2]);
    for (final d in DeviceClass.values) {
      final t = ty(d);
      expect(
        [
          t.titleM,
          t.body,
          t.label,
          t.caption,
          t.buttonL,
          t.buttonM,
          t.buttonS,
        ].map((s) => s.letterSpacing),
        everyElement(0),
        reason: '$d',
      );
      expect(
        [
          t.display,
          t.titleL,
          t.titleM,
          t.body,
          t.label,
          t.caption,
          t.buttonL,
          t.buttonM,
          t.buttonS,
        ].map((s) => s.leadingDistribution),
        everyElement(TextLeadingDistribution.even),
        reason: '$d',
      );
    }
  });
}
