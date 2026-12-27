import 'dart:math' as math;

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, immutable;
import 'package:material_ui/material_ui.dart' show ThemeExtension;
import 'package:flutter/painting.dart' show EdgeInsetsDirectional, Size;

import '../adaptive/adaptive_types.dart' show DeviceClass, NavChrome;
import 'nf_units.dart' show tvPx;

/// Nightfall's component sizes, in dp: controls, settings rows, cards and
/// rails, navigation, overlays, toasts and empty states.
///
/// The values come from the boards' size tables (Kit-Controls-1, Kit-Cards-1
/// and Kit-Feedback-7), from KC-NAV and, for a settings row, from the Settings
/// boards as plan 6A §4 lists them. Phone, tablet and desktop are drawn in
/// dp. A TV's boards are drawn in px at twice the dp, so each TV value is the
/// board's px halved ([tvPx]); where the boards give a size in dp, it stays dp
/// on a TV, as the focus ring's does.
///
/// A size that differs by device is a field. A size the boards draw once, for
/// every device, is a getter that gives the same value on all four, even where
/// only one device uses it (the TV rail, say, or the 560 dp dialog). One size
/// goes by the platform and the safe area: the bottom pill's lift
/// ([bottomLift]). The place of the bar at a page's top goes by the navigation
/// chrome ([barMiddle]).
///
/// Each device has one instance, and [NfSizes.forDevice] hands out that same
/// instance every time.
@immutable
class NfSizes extends ThemeExtension<NfSizes> {
  const NfSizes._({
    required this.buttonL,
    required this.buttonM,
    required this.buttonS,
    required this.buttonIconL,
    required this.buttonIconM,
    required this.buttonIconS,
    required this.iconGlyphL,
    required this.iconGlyphM,
    required this.iconGlyphS,
    required this.touchTarget,
    required this.badgeDot,
    required this.badgeDotInset,
    required this.chip,
    required this.chipPadding,
    required this.chipGap,
    required this.check,
    required this.hairline,
    required this.field,
    required this.searchField,
    required this.clearDisc,
    required this.fieldIcon,
    required this.letterKey,
    required this.listRow1,
    required this.listRow2,
    required this.menuRow,
    required this.menuGlyph,
    required this.row,
    required this.rowPadding,
    required this.rowPartGap,
    required this.rowTextGap,
    required this.rowTile,
    required this.rowTileRadius,
    required this.rowTileIcon,
    required this.rowEndIcon,
    required this.rowsApart,
    required this.groupPadding,
    required this.groupsApart,
    required this.rowCaptionPadding,
    required this.switchTrack,
    required this.switchThumbOn,
    required this.switchThumbOff,
    required this.switchBorder,
    required this.notePadding,
    required this.noteGap,
    required this.noteIcon,
    required this.swatch,
    required this.codeBox,
    required this.codePadding,
    required this.codeGap,
    required this.codeIcon,
    required this.codeText,
    required this.spinnerXs,
    required this.spinnerS,
    required this.spinnerM,
    required this.spinnerL,
    required this.spinnerStrokeXs,
    required this.spinnerStrokeS,
    required this.spinnerStrokeM,
    required this.spinnerStrokeL,
    required this.poster,
    required this.wide,
    required this.continueCard,
    required this.railGapPoster,
    required this.railGapWide,
    required this.captionGap,
    required this.cardBar,
    required this.cardBarInset,
    required this.railHeading,
    required this.endTileWidth,
    required this.progressBar,
    required this.progressGap,
    required this.roundCheck,
    required this.roundCheckGlyph,
    required this.roundCheckRing,
    required this.mediaRowArt,
    required this.mediaRowPadding,
    required this.mediaRowSpace,
    required this.mediaRowActionsGap,
    required this.mediaRowLineGap,
    required this.mediaRowProgressGap,
    required this.mediaRowGap,
    required this.statusGlyph,
    required this.statusGap,
    required this.compactRowInset,
    required this.compactRowGap,
    required this.alertWidth,
    required this.alertPadding,
    required this.toastMinWidth,
    required this.toastMaxWidth,
    required this.toastPadding,
    required this.emptyDisc,
    required this.emptyIcon,
    required this.emptyBodyMax,
    required this.emptyGapDisc,
    required this.emptyGapTitle,
    required this.emptyGapBody,
    required this.emptyGapButtons,
  });

  /// The sizes of [device].
  factory NfSizes.forDevice(DeviceClass device) => switch (device) {
    DeviceClass.phone => _phone,
    DeviceClass.tablet => _tablet,
    DeviceClass.desktop => _desktop,
    DeviceClass.tv => _tv,
  };

  static const NfSizes _phone = NfSizes._(
    buttonL: 48,
    buttonM: 40,
    buttonS: 32,
    buttonIconL: 20,
    buttonIconM: 18,
    buttonIconS: 16,
    iconGlyphL: 22,
    iconGlyphM: 20,
    iconGlyphS: 16,
    touchTarget: 48,
    badgeDot: 8,
    badgeDotInset: 6,
    chip: 32,
    chipPadding: 14,
    chipGap: 8,
    check: 18,
    hairline: 1,
    field: 48,
    searchField: 48,
    clearDisc: 32,
    fieldIcon: 20,
    letterKey: 40,
    listRow1: 56,
    listRow2: 72,
    menuRow: 56,
    menuGlyph: 24,
    row: 64,
    rowPadding: EdgeInsetsDirectional.fromSTEB(12, 10, 12, 10),
    rowPartGap: 14,
    rowTextGap: 2,
    rowTile: 36,
    rowTileRadius: 10,
    rowTileIcon: 20,
    rowEndIcon: 18,
    rowsApart: 0,
    groupPadding: 4,
    groupsApart: 24,
    rowCaptionPadding: EdgeInsetsDirectional.fromSTEB(4, 0, 4, 8),
    switchTrack: Size(52, 32),
    switchThumbOn: 24,
    switchThumbOff: 16,
    switchBorder: 2,
    notePadding: EdgeInsetsDirectional.fromSTEB(16, 12, 16, 12),
    noteGap: 12,
    noteIcon: 20,
    swatch: 22,
    codeBox: 56,
    codePadding: 16,
    codeGap: 10,
    codeIcon: 20,
    codeText: 26,
    spinnerXs: 16,
    spinnerS: 20,
    spinnerM: 32,
    spinnerL: 48,
    spinnerStrokeXs: 2,
    spinnerStrokeS: 2.4,
    spinnerStrokeM: 3,
    spinnerStrokeL: 4,
    poster: Size(112, 168),
    wide: Size(200, 113),
    continueCard: Size(232, 130),
    railGapPoster: 10,
    railGapWide: 12,
    captionGap: 8,
    cardBar: 4,
    cardBarInset: 10,
    railHeading: 28,
    endTileWidth: 112,
    progressBar: 4,
    progressGap: 6,
    roundCheck: 24,
    roundCheckGlyph: 15,
    roundCheckRing: 2,
    mediaRowArt: Size(64, 96),
    mediaRowPadding: 10,
    mediaRowSpace: 14,
    mediaRowActionsGap: 12,
    mediaRowLineGap: 4,
    mediaRowProgressGap: 8,
    mediaRowGap: 8,
    statusGlyph: 14,
    statusGap: 5,
    compactRowInset: 24,
    compactRowGap: 4,
    alertWidth: 312,
    alertPadding: EdgeInsetsDirectional.fromSTEB(24, 24, 24, 20),
    toastMinWidth: 200,
    toastMaxWidth: 350,
    toastPadding: EdgeInsetsDirectional.fromSTEB(10, 10, 14, 10),
    emptyDisc: 64,
    emptyIcon: 28,
    emptyBodyMax: 300,
    emptyGapDisc: 16,
    emptyGapTitle: 8,
    emptyGapBody: 24,
    emptyGapButtons: 12,
  );

  static const NfSizes _tablet = NfSizes._(
    buttonL: 52,
    buttonM: 40,
    buttonS: 32,
    buttonIconL: 20,
    buttonIconM: 18,
    buttonIconS: 16,
    iconGlyphL: 22,
    iconGlyphM: 20,
    iconGlyphS: 16,
    touchTarget: 48,
    badgeDot: 8,
    badgeDotInset: 6,
    chip: 32,
    chipPadding: 14,
    chipGap: 8,
    check: 18,
    hairline: 1,
    field: 48,
    searchField: 48,
    clearDisc: 32,
    fieldIcon: 20,
    letterKey: 40,
    listRow1: 56,
    listRow2: 72,
    menuRow: 48,
    menuGlyph: 20,
    row: 64,
    rowPadding: EdgeInsetsDirectional.fromSTEB(12, 10, 12, 10),
    rowPartGap: 14,
    rowTextGap: 2,
    rowTile: 36,
    rowTileRadius: 10,
    rowTileIcon: 20,
    rowEndIcon: 18,
    rowsApart: 0,
    groupPadding: 4,
    groupsApart: 24,
    rowCaptionPadding: EdgeInsetsDirectional.fromSTEB(4, 0, 4, 8),
    switchTrack: Size(52, 32),
    switchThumbOn: 24,
    switchThumbOff: 16,
    switchBorder: 2,
    notePadding: EdgeInsetsDirectional.fromSTEB(16, 12, 16, 12),
    noteGap: 12,
    noteIcon: 20,
    swatch: 22,
    codeBox: 56,
    codePadding: 16,
    codeGap: 10,
    codeIcon: 20,
    codeText: 26,
    spinnerXs: 16,
    spinnerS: 20,
    spinnerM: 32,
    spinnerL: 48,
    spinnerStrokeXs: 2,
    spinnerStrokeS: 2.4,
    spinnerStrokeM: 3,
    spinnerStrokeL: 4,
    poster: Size(140, 210),
    wide: Size(240, 135),
    continueCard: Size(264, 148),
    railGapPoster: 14,
    railGapWide: 14,
    captionGap: 8,
    cardBar: 4,
    cardBarInset: 12,
    railHeading: 32,
    endTileWidth: 140,
    progressBar: 4,
    progressGap: 6,
    roundCheck: 24,
    roundCheckGlyph: 15,
    roundCheckRing: 2,
    mediaRowArt: Size(72, 108),
    mediaRowPadding: 10,
    mediaRowSpace: 14,
    mediaRowActionsGap: 12,
    mediaRowLineGap: 4,
    mediaRowProgressGap: 8,
    mediaRowGap: 10,
    statusGlyph: 15,
    statusGap: 5,
    compactRowInset: 24,
    compactRowGap: 4,
    alertWidth: 400,
    alertPadding: EdgeInsetsDirectional.fromSTEB(28, 28, 28, 24),
    toastMinWidth: 240,
    toastMaxWidth: 400,
    toastPadding: EdgeInsetsDirectional.fromSTEB(12, 12, 16, 12),
    emptyDisc: 72,
    emptyIcon: 32,
    emptyBodyMax: 420,
    emptyGapDisc: 20,
    emptyGapTitle: 8,
    emptyGapBody: 28,
    emptyGapButtons: 12,
  );

  static const NfSizes _desktop = NfSizes._(
    buttonL: 52,
    buttonM: 40,
    buttonS: 32,
    buttonIconL: 20,
    buttonIconM: 18,
    buttonIconS: 16,
    iconGlyphL: 22,
    iconGlyphM: 20,
    iconGlyphS: 16,
    touchTarget: 48,
    badgeDot: 8,
    badgeDotInset: 6,
    chip: 32,
    chipPadding: 14,
    chipGap: 8,
    check: 18,
    hairline: 1,
    field: 44,
    searchField: 44,
    clearDisc: 32,
    fieldIcon: 20,
    letterKey: 40,
    listRow1: 56,
    listRow2: 72,
    menuRow: 40,
    menuGlyph: 20,
    row: 60,
    rowPadding: EdgeInsetsDirectional.fromSTEB(12, 10, 12, 10),
    rowPartGap: 14,
    rowTextGap: 2,
    rowTile: 36,
    rowTileRadius: 10,
    rowTileIcon: 20,
    rowEndIcon: 18,
    rowsApart: 0,
    groupPadding: 4,
    groupsApart: 24,
    rowCaptionPadding: EdgeInsetsDirectional.fromSTEB(4, 0, 4, 8),
    switchTrack: Size(52, 32),
    switchThumbOn: 24,
    switchThumbOff: 16,
    switchBorder: 2,
    notePadding: EdgeInsetsDirectional.fromSTEB(16, 12, 16, 12),
    noteGap: 12,
    noteIcon: 20,
    swatch: 22,
    codeBox: 56,
    codePadding: 16,
    codeGap: 10,
    codeIcon: 20,
    codeText: 26,
    spinnerXs: 16,
    spinnerS: 20,
    spinnerM: 32,
    spinnerL: 48,
    spinnerStrokeXs: 2,
    spinnerStrokeS: 2.4,
    spinnerStrokeM: 3,
    spinnerStrokeL: 4,
    poster: Size(176, 264),
    wide: Size(300, 169),
    continueCard: Size(304, 171),
    railGapPoster: 16,
    railGapWide: 16,
    captionGap: 8,
    cardBar: 4,
    cardBarInset: 12,
    railHeading: 32,
    endTileWidth: 176,
    progressBar: 4,
    progressGap: 6,
    roundCheck: 24,
    roundCheckGlyph: 15,
    roundCheckRing: 2,
    mediaRowArt: Size(72, 108),
    mediaRowPadding: 10,
    mediaRowSpace: 14,
    mediaRowActionsGap: 12,
    mediaRowLineGap: 4,
    mediaRowProgressGap: 8,
    mediaRowGap: 10,
    statusGlyph: 15,
    statusGap: 5,
    compactRowInset: 24,
    compactRowGap: 4,
    alertWidth: 440,
    alertPadding: EdgeInsetsDirectional.fromSTEB(28, 28, 28, 24),
    toastMinWidth: 280,
    toastMaxWidth: 440,
    toastPadding: EdgeInsetsDirectional.fromSTEB(12, 12, 16, 12),
    emptyDisc: 80,
    emptyIcon: 36,
    emptyBodyMax: 440,
    emptyGapDisc: 20,
    emptyGapTitle: 8,
    emptyGapBody: 28,
    emptyGapButtons: 12,
  );

  // Every TV value is written as its board's px, so the source reads like the
  // size tables.
  static final NfSizes _tv = NfSizes._(
    buttonL: tvPx(72),
    buttonM: tvPx(60),
    buttonS: tvPx(48),
    buttonIconL: tvPx(30),
    buttonIconM: tvPx(26),
    buttonIconS: tvPx(24),
    iconGlyphL: tvPx(32),
    iconGlyphM: tvPx(28),
    iconGlyphS: tvPx(24),
    touchTarget: 0,
    badgeDot: tvPx(12),
    badgeDotInset: tvPx(10),
    chip: tvPx(56),
    chipPadding: tvPx(24),
    chipGap: tvPx(12),
    check: tvPx(25),
    hairline: tvPx(1.5),
    field: tvPx(72),
    searchField: tvPx(88),
    // The TV-Search board's disc, 56 px (1C Ruling 41).
    clearDisc: tvPx(56),
    fieldIcon: tvPx(30),
    // The letter grid's key, 72 px (plan 3T, Ruling 3T-3).
    letterKey: tvPx(72),
    listRow1: tvPx(84),
    listRow2: tvPx(108),
    menuRow: tvPx(84),
    menuGlyph: tvPx(30),
    row: tvPx(96),
    rowPadding: EdgeInsetsDirectional.fromSTEB(
      tvPx(36),
      tvPx(15),
      tvPx(36),
      tvPx(15),
    ),
    rowPartGap: tvPx(24),
    rowTextGap: tvPx(3),
    rowTile: tvPx(54),
    rowTileRadius: tvPx(15),
    rowTileIcon: tvPx(28),
    rowEndIcon: tvPx(27),
    rowsApart: tvPx(12),
    // A TV's row is a card of its own, so its group has none.
    groupPadding: 0,
    groupsApart: tvPx(36),
    rowCaptionPadding: EdgeInsetsDirectional.fromSTEB(
      tvPx(6),
      0,
      tvPx(6),
      tvPx(12),
    ),
    switchTrack: Size(tvPx(78), tvPx(48)),
    switchThumbOn: tvPx(36),
    switchThumbOff: tvPx(24),
    switchBorder: tvPx(3),
    // The note of the TV's panels: 20 · 28 px, 16 px and 30 px.
    notePadding: EdgeInsetsDirectional.fromSTEB(
      tvPx(28),
      tvPx(20),
      tvPx(28),
      tvPx(20),
    ),
    noteGap: tvPx(16),
    noteIcon: tvPx(30),
    swatch: tvPx(24),
    codeBox: tvPx(84),
    codePadding: tvPx(24),
    codeGap: tvPx(15),
    codeIcon: tvPx(30),
    codeText: tvPx(48),
    spinnerXs: tvPx(24),
    spinnerS: tvPx(30),
    spinnerM: tvPx(48),
    spinnerL: tvPx(72),
    spinnerStrokeXs: tvPx(3),
    spinnerStrokeS: tvPx(3),
    spinnerStrokeM: tvPx(4),
    spinnerStrokeL: tvPx(5),
    poster: Size(tvPx(224), tvPx(336)),
    wide: Size(tvPx(384), tvPx(216)),
    continueCard: Size(tvPx(400), tvPx(225)),
    railGapPoster: tvPx(32),
    railGapWide: tvPx(32),
    captionGap: tvPx(12),
    cardBar: tvPx(8),
    cardBarInset: tvPx(18),
    railHeading: 0,
    endTileWidth: tvPx(224),
    progressBar: tvPx(6),
    progressGap: tvPx(9),
    roundCheck: tvPx(36),
    roundCheckGlyph: tvPx(22),
    roundCheckRing: tvPx(3),
    mediaRowArt: Size(tvPx(96), tvPx(144)),
    mediaRowPadding: tvPx(15),
    mediaRowSpace: tvPx(21),
    mediaRowActionsGap: tvPx(18),
    mediaRowLineGap: tvPx(6),
    mediaRowProgressGap: tvPx(12),
    mediaRowGap: tvPx(12),
    statusGlyph: tvPx(23),
    statusGap: tvPx(8),
    compactRowInset: tvPx(36),
    compactRowGap: tvPx(6),
    alertWidth: tvPx(840),
    alertPadding: EdgeInsetsDirectional.all(tvPx(56)),
    toastMinWidth: tvPx(480),
    toastMaxWidth: tvPx(720),
    toastPadding: EdgeInsetsDirectional.fromSTEB(
      tvPx(24),
      tvPx(24),
      tvPx(32),
      tvPx(24),
    ),
    emptyDisc: tvPx(120),
    emptyIcon: tvPx(52),
    emptyBodyMax: tvPx(800),
    emptyGapDisc: tvPx(32),
    emptyGapTitle: tvPx(12),
    emptyGapBody: tvPx(40),
    emptyGapButtons: tvPx(24),
  );

  // ---- Controls (Kit-Controls-1) -------------------------------------------

  /// The height of a large button (KC-BUTTONS): 48 on a phone, 52 on a tablet
  /// and a desktop, and 36 dp on a TV (72 px).
  final double buttonL;

  /// The height of a medium button (KC-BUTTONS): 40, and 30 dp on a TV (60 px).
  final double buttonM;

  /// The height of a small button (KC-BUTTONS): 32, and 24 dp on a TV (48 px).
  final double buttonS;

  /// The glyph inside a large button: 20, and 15 dp on a TV (30 px).
  final double buttonIconL;

  /// The glyph inside a medium button: 18, and 13 dp on a TV (26 px).
  final double buttonIconM;

  /// The glyph inside a small button: 16, and 12 dp on a TV (24 px).
  final double buttonIconS;

  /// The glyph of a large icon button (KC-ICONBUTTONS): 22, and 16 dp on a TV
  /// (32 px).
  final double iconGlyphL;

  /// The glyph of a medium icon button: 20, and 14 dp on a TV (28 px).
  final double iconGlyphM;

  /// The glyph of a small icon button: 16, and 12 dp on a TV (24 px).
  final double iconGlyphS;

  /// The least tap area of a control off a TV: 48. A TV has none (0): there the
  /// control is the whole target.
  final double touchTarget;

  /// The diameter of the accent dot of a badge (KC-ICONBUTTONS Badge, KC-NAV):
  /// 8, and 6 dp on a TV (12 px). An icon button and a navigation item draw the
  /// same dot.
  final double badgeDot;

  /// How far an icon button's dot sits in from the top and the end of its disc:
  /// 6, and 5 dp on a TV (10 px). A floating button measures it from inside its
  /// hairline.
  final double badgeDotInset;

  /// The height of a chip (KC-CHIPS): 32, and 28 dp on a TV (56 px).
  final double chip;

  /// A chip's padding at its start and its end: 14, and 12 dp on a TV (24 px).
  final double chipPadding;

  /// The gap between a chip's check and its label: 8, and 6 dp on a TV (12 px).
  final double chipGap;

  /// The check of a selected chip: 18, and 12.5 dp on a TV (25 px).
  final double check;

  /// The hairline of the kit (System-Foundations, `hairline`): 1, and 0.75 dp
  /// on a TV (1.5 px). It is the width of every hairline and outline at rest:
  /// a chip's outline, a field's, a floating icon button's, the pills', the TV
  /// rail's and its end tile's, and the surfaces' (1C Ruling 158).
  final double hairline;

  /// The height of a text field (KC-FIELDS): 48 on a phone and a tablet, 44 on
  /// a desktop, and 36 dp on a TV (72 px).
  final double field;

  /// The height of a field that searches (KC-SEARCH): a text field's, and 44 dp
  /// on a TV (88 px), as high as Search's pills beside it.
  final double searchField;

  /// The disc that clears a text field (KC-FIELDS): 32, and 28 dp on a TV, the
  /// TV-Search board's 56 px (1C Ruling 41).
  final double clearDisc;

  /// A text field's glyph: 20, and 15 dp on a TV (30 px).
  final double fieldIcon;

  /// The side of a key of the letter grid, which is square (R3-61; plan 3T,
  /// Ruling 3T-3): 40, and 36 dp on a TV (72 px). On a TV six keys
  /// `tvControlGap` apart make the grid 276 dp wide, U3's keyboard column.
  final double letterKey;

  /// The height of a list row with one line of text: 56, and 42 dp on a TV
  /// (84 px).
  final double listRow1;

  /// The height of a list row with two lines of text: 72, and 54 dp on a TV
  /// (108 px).
  final double listRow2;

  /// The height of a menu row (KC-MENUS): 56 on a phone, where a menu is a
  /// sheet, 48 on a tablet and 40 on a desktop, where it is a popover, and
  /// 42 dp on a TV (84 px), where it is a panel.
  final double menuRow;

  /// The glyph at the start of a menu row (KC-MENUS): 24 on a phone, whose sheet
  /// rows of 56 carry 24 glyphs, 20 on a tablet and a desktop, and 15 dp on a
  /// TV (30 px) (1C Ruling 128).
  final double menuGlyph;

  /// The diameter of the extra-small spinner (FB-SPINNER): 16, and 12 dp on a
  /// TV (24 px).
  final double spinnerXs;

  /// The diameter of the small spinner: 20, and 15 dp on a TV (30 px).
  final double spinnerS;

  /// The diameter of the medium spinner: 32, and 24 dp on a TV (48 px).
  final double spinnerM;

  /// The diameter of the large spinner: 48, and 36 dp on a TV (72 px).
  final double spinnerL;

  /// The stroke of the extra-small spinner: 2, and 1.5 dp on a TV (3 px).
  final double spinnerStrokeXs;

  /// The stroke of the small spinner: 2.4, and 1.5 dp on a TV (3 px).
  final double spinnerStrokeS;

  /// The stroke of the medium spinner: 3, and 2 dp on a TV (4 px).
  final double spinnerStrokeM;

  /// The stroke of the large spinner: 4, and 2.5 dp on a TV (5 px).
  final double spinnerStrokeL;

  /// The black gap between a focused control and its ring (Kit-Focus
  /// `focus.ring.tv`): 2 dp on every device. The boards give it in dp, so a TV
  /// does not halve it.
  double get ringGap => 2;

  /// The width of the focus ring (Kit-Focus `focus.ring.tv`): 3 dp on every
  /// device, as the gap.
  double get ringWidth => 3;

  /// How far a focused TV control grows (IX-09): ×1.1. Nothing off a TV scales
  /// on focus.
  double get tvControlScale => 1.1;

  /// The most by which a focused button on a TV reaches past its box at each end: 8 dp,
  /// so that 4 of the 12 of `NfSpacing.tvControlGap` stay however wide it is.
  double get tvControlReach => 8;

  /// How far a focused transport button of the player grows on a TV: ×1.05.
  double get transportScale => 1.05;

  /// The width of a menu (KC-MENUS): 248.
  double get menuWidth => 248;

  /// The width of a menu whose label would not fit in [menuWidth]: 300.
  double get menuWidthWide => 300;

  /// A rail's arrow button (KC-ARROWS): 40.
  double get railArrow => 40;

  /// The chevron of a rail's arrow (KC-ARROWS): 18.
  double get railArrowGlyph => 18;

  /// The width of the cut-out round a badge dot, in the colour of what it sits
  /// on: 2 dp on every device (the boards give it in dp, so a TV does not halve
  /// it).
  double get badgeDotCutOut => 2;

  // ---- Settings rows (KC-SETTINGS; plan 6A §4) ------------------------------

  /// The least height of a settings row (`NfRow`), which grows with its text:
  /// 64 on a phone and a tablet, 60 on a desktop, and 48 dp on a TV (96 px).
  final double row;

  /// The padding inside a settings row: 12 at the start and the end and 10 at
  /// the top and the bottom, and 18 and 7.5 dp on a TV (36 and 15 px).
  final EdgeInsetsDirectional rowPadding;

  /// The gap between a settings row's tile, its text and what stands at its
  /// end: 14, and 12 dp on a TV (24 px).
  final double rowPartGap;

  /// The gap between a settings row's title and the line under it: 2, and
  /// 1.5 dp on a TV (3 px).
  final double rowTextGap;

  /// The side of the tile behind a settings row's glyph: 36, and 27 dp on a TV
  /// (54 px).
  final double rowTile;

  /// The radius of that tile: 10, and 7.5 dp on a TV (15 px).
  final double rowTileRadius;

  /// The glyph in that tile: 20, and 14 dp on a TV (28 px).
  final double rowTileIcon;

  /// The glyph at a settings row's end, its chevron or its sign that the row
  /// leaves the app: 18, and 13.5 dp on a TV (27 px).
  final double rowEndIcon;

  /// The gap a page keeps between two rows of one group: none, for they lie in
  /// one card, and 6 dp on a TV (12 px), where each row is a card of its own.
  final double rowsApart;

  /// The gap between the hairline of a group's card and the rows in it: 4. A
  /// TV's group has no card (0).
  final double groupPadding;

  /// The gap a page keeps between a group and the next one's caption: 24, and
  /// 18 dp on a TV (36 px).
  final double groupsApart;

  /// How far the line between two rows of a card sits in, from the start of
  /// their text and from their end: 4. After a tile that is 66 from the row's
  /// start. A TV draws no such line.
  double get rowDividerInset => 4;

  /// The padding round a group's caption (`NfRowCaption`): 4 at the start and
  /// the end and 8 under it, and 3 and 6 dp on a TV (6 and 12 px).
  final EdgeInsetsDirectional rowCaptionPadding;

  /// The track of a switch (`NfSwitch`): 52 × 32, and 39 × 24 dp on a TV
  /// (78 × 48 px).
  final Size switchTrack;

  /// The thumb of a switch that is on: 24 across, and 18 dp on a TV (36 px).
  final double switchThumbOn;

  /// The thumb of a switch that is off: 16 across, and 12 dp on a TV (24 px).
  final double switchThumbOff;

  /// The outline of a switch that is off: 2, and 1.5 dp on a TV (3 px).
  final double switchBorder;

  /// The padding inside a note (`NfInfoNote`): 16 at the start and the end and
  /// 12 at the top and the bottom, and 14 and 10 dp on a TV (28 and 20 px).
  final EdgeInsetsDirectional notePadding;

  /// The gap between a note's glyph and its text: 12, and 8 dp on a TV (16 px).
  final double noteGap;

  /// A note's glyph: 20, and 15 dp on a TV (30 px).
  final double noteIcon;

  /// The disc that shows a setting's colour, in a row, a stepper and a picker's
  /// option: 22, and 12 dp on a TV (24 px; plan 6B §5).
  final double swatch;

  // ---- The code of a sign-in (plan 6E §5) -----------------------------------

  /// How high the box of a code (`NfCodeBox`) is at the least: 56, and 42 dp on
  /// a TV (84 px).
  final double codeBox;

  /// The padding of that box at its start and its end: 16, and 12 dp on a TV
  /// (24 px).
  final double codePadding;

  /// The gap between the code and the glyph for copying it: 10, and 7.5 dp on a
  /// TV (15 px).
  final double codeGap;

  /// That glyph: 20, and 15 dp on a TV (30 px).
  final double codeIcon;

  /// The code's text: 26, and 24 dp on a TV (48 px), where it is read, and
  /// typed over, from the sofa. The board has 19.5 there.
  final double codeText;

  // ---- Slider and stepper (KC-SLIDERS; plan 6B §5) --------------------------

  /// How high the box of a slider (`NfSlider`) is, all of which takes a press:
  /// 48 on every device. A TV has steppers in place of sliders.
  double get slider => 48;

  /// How high a slider's track is: 4.
  double get sliderTrack => 4;

  /// The thumb of a slider at rest: 20 across.
  double get sliderThumb => 20;

  /// The thumb while a pointer is over the slider or drags it: 24 across.
  double get sliderThumbActive => 24;

  /// How far the halo round that thumb reaches past it: 8.
  double get sliderHalo => 8;

  /// The dot at each step of a slider that has few: 2 across.
  double get sliderDot => 2;

  /// The least width of the slot that a stepper's value stands in
  /// (`NfStepperRow`): 76 (a TV's 152 px).
  double get stepperSlot => 76;

  /// Each of the chevrons beside that slot: 18 (a TV's 36 px).
  double get stepperChevron => 18;

  /// The gap between the slot and a chevron, and between a swatch and the
  /// value's text: 6 (a TV's 12 px).
  double get stepperGap => 6;

  // ---- Cards and rails (Kit-Cards-1; CARD-01, CARD-02, CARD-06) ------------

  /// The art of a poster card: 112 × 168 on a phone, 140 × 210 on a tablet,
  /// 176 × 264 on a desktop, and 112 × 168 dp on a TV (224 × 336 px).
  final Size poster;

  /// The art of a wide, 16:9 card: 200 × 113 on a phone, 240 × 135 on a tablet,
  /// 300 × 169 on a desktop, and 192 × 108 dp on a TV (384 × 216 px).
  final Size wide;

  /// The art of a continue-watching card: 232 × 130 on a phone, 264 × 148 on a
  /// tablet, 304 × 171 on a desktop, and 200 × 112.5 dp on a TV (400 × 225 px).
  final Size continueCard;

  /// The gap between two posters in a rail: 10 on a phone, 14 on a tablet, 16
  /// on a desktop, and 16 dp on a TV (32 px).
  final double railGapPoster;

  /// The gap between two wide cards in a rail: 12 on a phone, 14 on a tablet,
  /// 16 on a desktop, and 16 dp on a TV (32 px).
  final double railGapWide;

  /// The gap between a card's art and its caption: 8, and 6 dp on a TV (12 px).
  final double captionGap;

  /// The height of the progress bar along the lower edge of a picture: 4, on a
  /// TV too (8 px).
  final double cardBar;

  /// How far a badge lies in from the edges of the art: 10 on a phone, 12 on a
  /// tablet and a desktop, and 9 dp on a TV (18 px). The bar lies at the edge.
  final double cardBarInset;

  /// How high a rail's heading is at the least where it opens the row's page:
  /// 28 on a phone, 32 on a tablet and a desktop. A TV's opens none, and is as
  /// high as its title: 0.
  final double railHeading;

  /// The width of a rail's end tile (KC-VIEWALL), which is as wide as a poster
  /// of the device: 112, 140, 176, and 112 dp on a TV (224 px).
  final double endTileWidth;

  /// How high `NfProgressBar` is on a surface (CARD-13): 4, and 3 dp on a TV
  /// (6 px). For a row that knows its height before it builds.
  final double progressBar;

  /// The gap between a progress bar and the caption under it: 6, and 4.5 dp on
  /// a TV (9 px).
  final double progressGap;

  /// The round check of a row that can be picked (CARD-13): 24 across, and
  /// 18 dp on a TV (36 px).
  final double roundCheck;

  /// The glyph in a round check: 15, and 11 dp on a TV (22 px).
  final double roundCheckGlyph;

  /// The ring of a round check that isn't ticked: 2, and 1.5 dp on a TV
  /// (3 px).
  final double roundCheckRing;

  /// The art of a row with art (CARD-13): 64 × 96 on a phone, 72 × 108 on a
  /// tablet and a desktop, and 48 × 72 dp on a TV (96 × 144 px).
  final Size mediaRowArt;

  /// The padding inside such a row's box, on every side: 10, and 7.5 dp on a
  /// TV (15 px). A list lays its rows out by as much past the gutters, so the
  /// content lies on them.
  final double mediaRowPadding;

  /// The gap between a row's check, its art and its text: 14, and 10.5 dp on a
  /// TV (21 px).
  final double mediaRowSpace;

  /// The gap between a row's text and its actions: 12, and 9 dp on a TV
  /// (18 px).
  final double mediaRowActionsGap;

  /// The gap between two lines of a row's text: 4, and 3 dp on a TV (6 px).
  final double mediaRowLineGap;

  /// The gap between a row's text and the bar under it: 8, and 6 dp on a TV
  /// (12 px).
  final double mediaRowProgressGap;

  /// The gap between a row and the next: 8 on a phone, 10 on a tablet and a
  /// desktop, and 6 dp on a TV (12 px).
  final double mediaRowGap;

  /// The glyph before a row's status: 14 on a phone, 15 on a tablet and a
  /// desktop, and 11.5 dp on a TV (23 px).
  final double statusGlyph;

  /// The gap between that glyph and the status: 5, and 4 dp on a TV (8 px).
  final double statusGap;

  /// How far the line beside a show's episodes lies in from the show's art: 24,
  /// and 18 dp on a TV (36 px).
  final double compactRowInset;

  /// The gap between an episode's row and the next: 4, and 3 dp on a TV
  /// (6 px).
  final double compactRowGap;

  /// The box of the chevron at the end of a show's row on a TV: 24 dp (48 px).
  double get tvChevronBox => tvPx(48);

  /// That chevron: 15 dp (30 px).
  double get tvChevron => tvPx(30);

  // ---- The bar at a page's top ----------------------------------------------

  /// How high the bar at the top of every page is, off a TV: 56. What is in it,
  /// the page's name, its Back or its field, stands in its middle
  /// ([barMiddle]), and what of it stays as the page scrolls ends at its foot
  /// ([barFoot]) (the owner, 27 December 2026).
  ///
  /// It is as Android's own app bars are, and as high as the labelled top pill,
  /// whose line it shares in a wide window.
  double get barHeight => 56;

  /// How high the bar is that holds a line of [line] dp: [barHeight], and round a
  /// line that is higher, as in large text, 4 over it and under it, as a touch
  /// target has in the bar.
  double barHeightOf(double line) => line <= barHeight ? barHeight : line + 8;

  /// How far under the top the system leaves free the bar starts, in a window
  /// with the navigation [chrome]: 0 where the pill is at the bottom, as on a
  /// phone held upright, so the bar lies right under the status bar; and 24
  /// where it is at the top, in every wider window and on a phone held sideways.
  ///
  /// On Windows and Linux the app draws its window's buttons itself, in a strip
  /// that is all of [safe], what is left free at the top. There the bar starts 42
  /// from the window's edge, close under the buttons and at one place on both,
  /// though their strips aren't equally high (the owner, 29 December 2026). A
  /// window without them, as in full screen, leaves nothing free.
  double barTop(NavChrome chrome, {double safe = 0}) => switch (chrome) {
    NavChrome.bottomPill => 0,
    NavChrome.landscapeTopPill ||
    NavChrome.iconTopPill ||
    NavChrome.labelledTopPill =>
      safe > 0 && _drawsWindowButtons ? math.max(0, 42 - safe) : 24,
    NavChrome.tvRail => throw ArgumentError.value(
      chrome,
      'chrome',
      'a TV has no bar',
    ),
  };

  static bool get _drawsWindowButtons =>
      defaultTargetPlatform == TargetPlatform.windows ||
      defaultTargetPlatform == TargetPlatform.linux;

  /// How far under that top the bar's middle is: 28 with the pill at the bottom,
  /// and else 52, or less under a window's buttons ([barTop]). The top pill itself,
  /// a page's own pill beside it, the app's name, and Back and the name of a page
  /// that has no pill over it: all have their middle there.
  double barMiddle(NavChrome chrome, {double safe = 0}) =>
      barTop(chrome, safe: safe) + barHeight / 2;

  /// How far under that top the bar ends: 56 with the pill at the bottom, and
  /// else 80, or less under a window's buttons.
  double barFoot(NavChrome chrome, {double safe = 0}) =>
      barTop(chrome, safe: safe) + barHeight;

  /// How far from the window's side Back's disc stands in the bar, on a page with
  /// the gutter [gutter], where the system keeps [safe] of that side for itself:
  /// on the gutter with the pill at the bottom; and else 32, as far as the disc
  /// is from the top where nothing is kept there, or [safe] where that is more, as
  /// beside a phone's notch.
  double barSide(NavChrome chrome, {required double gutter, double safe = 0}) =>
      chrome == NavChrome.bottomPill
      ? safe + gutter
      : math.max(barMiddle(chrome) - buttonM / 2, safe);

  /// How far from Back's disc the page's name begins in the bar, or its field: 12
  /// with the pill at the bottom; and else 16, so 88 from the window's side.
  double barGap(NavChrome chrome) => chrome == NavChrome.bottomPill ? 12 : 16;

  // ---- Navigation (KC-NAV) --------------------------------------------------

  /// The floating bottom pill of a phone: 232 × 60.
  Size get bottomPill => const Size(232, 60);

  /// The bottom pill after it shrinks on a scroll down: 164 × 44.
  Size get bottomPillCompact => const Size(164, 44);

  /// One item of the bottom pill: 55 wide and 48 high.
  Size get bottomItem => const Size(55, 48);

  /// The height of an item of the shrunk bottom pill: 36.
  double get bottomItemCompact => 36;

  /// The glyph of the bottom pill: 24.
  double get bottomGlyph => 24;

  /// The glyph of the shrunk bottom pill: 20.
  double get bottomGlyphCompact => 20;

  /// The padding inside the bottom pill: 5.
  double get bottomPadding => 5;

  /// The Search button beside the bottom pill: 60.
  double get searchButton => 60;

  /// The Search button beside the shrunk bottom pill: 44.
  double get searchButtonCompact => 44;

  /// The gap between the bottom pill and the Search button: 8.
  double get bottomGap => 8;

  /// How far the bottom pill stands above the window's bottom edge, where the
  /// system keeps [safe] of that edge for itself: the bottom padding of the
  /// screen. The pill and the room a page leaves for it both go by this.
  ///
  /// - **iOS:** 21, whatever [safe] is. Apple's own floating tab bar stands
  ///   there, over a home indicator and on an iPhone with a Home button alike.
  ///   Over a home indicator the pill lies partly in the safe area, and clear
  ///   of the indicator itself.
  /// - **Everywhere else:** on [safe] itself, and never nearer to the edge than 8
  ///   (the owner, 27 December 2026). Android draws its gesture line in the middle
  ///   of that room, so there is as much over the line as under it, whatever the
  ///   phone; over three buttons the pill stands on their strip.
  ///
  /// [safe] alone does not tell the two apart: it is 0 on an iPhone with a Home
  /// button, and on an Android phone whose bar is hidden.
  double bottomLift(double safe) =>
      defaultTargetPlatform == TargetPlatform.iOS ? 21 : math.max(8, safe);

  /// How far the page scrolls down before the bottom pill shrinks, and up before
  /// it is full size again: 24.
  double get shrinkAfter => 24;

  /// The height of the icon top pill: 52.
  double get topPillIcon => 52;

  /// An item of the icon top pill: 40.
  double get topItemIcon => 40;

  /// The glyph of the icon top pill: 22.
  double get topGlyphIcon => 22;

  /// The height of the labelled top pill: 56.
  double get topPillLabelled => 56;

  /// An item of the labelled top pill: 44.
  double get topItemLabelled => 44;

  /// The glyph of the labelled top pill: 20.
  double get topGlyphLabelled => 20;

  /// The gap between an item's glyph and its label in the labelled top pill: 8.
  double get topLabelGap => 8;

  /// The padding at the start of a top pill's item: 14.
  double get topItemPaddingStart => 14;

  /// The padding at the end of a top pill's item: 18.
  double get topItemPaddingEnd => 18;

  /// The width of the TV rail (TVN-03): 36 dp, the board's 72 px.
  double get tvRailWidth => tvPx(72);

  /// How far the TV rail sits in from the start edge: 20 dp (40 px).
  double get tvRailInset => tvPx(40);

  /// The padding at the top and bottom of the TV rail: 6 dp (12 px).
  double get tvRailPadding => tvPx(12);

  /// An item of the TV rail: 28 dp (56 px).
  double get tvRailItem => tvPx(56);

  /// The glyph of the TV rail: 14 dp (28 px).
  double get tvRailGlyph => tvPx(28);

  /// The gap between two items of the TV rail: 7 dp (14 px).
  double get tvRailGap => tvPx(14);

  /// The height of the TV rail's label hint: 24 dp (48 px).
  double get tvHintHeight => tvPx(48);

  /// The padding at each end of the label hint: 10 dp (20 px).
  double get tvHintPadding => tvPx(20);

  /// How far the label hint's start edge lies from its item's start edge: 52 dp
  /// (104 px).
  double get tvHintOffset => tvPx(104);

  // ---- Overlays -------------------------------------------------------------

  /// A phone sheet's grabber (FB-SHEET): 36 × 4.
  Size get grabber => const Size(36, 4);

  /// The width of a dialog (FB-DIALOG): 560.
  double get dialogWidth => 560;

  /// The width of a side sheet (EXT-SIDESHEET): 400.
  double get sideSheetWidth => 400;

  /// The width of the TV side panel (FB-SIDE-PANEL): 360 dp, the board's
  /// 720 px.
  double get tvPanelWidth => tvPx(720);

  /// The padding inside a dialog: 28 at the start, top and end and 24 at the
  /// bottom.
  EdgeInsetsDirectional get dialogPadding =>
      const EdgeInsetsDirectional.fromSTEB(28, 28, 28, 24);

  /// The padding inside a sheet: 20 at the start, end and bottom and none at
  /// the top.
  EdgeInsetsDirectional get sheetPadding =>
      const EdgeInsetsDirectional.fromSTEB(20, 0, 20, 20);

  /// The padding inside a side sheet: 20 at the start and the end, where the words
  /// of a sheet begin too, and 24 at the top and the bottom.
  EdgeInsetsDirectional get sidePanelPadding =>
      const EdgeInsetsDirectional.fromSTEB(20, 24, 20, 24);

  /// The padding inside the TV side panel: 24 at the start and the end, 28 at
  /// the top and 24 at the bottom (the board's 48, 56 and 48 px).
  EdgeInsetsDirectional get tvPanelPadding => _tvPanelPadding;

  static final EdgeInsetsDirectional _tvPanelPadding =
      EdgeInsetsDirectional.fromSTEB(tvPx(48), tvPx(56), tvPx(48), tvPx(48));

  /// The width of a decision alert (FB-ALERT): 312 on a phone, 400 on a tablet,
  /// 440 on a desktop, and 420 dp on a TV (840 px).
  final double alertWidth;

  /// The padding inside a decision alert, as start, top, end and bottom: 24,
  /// 24, 24 and 20 on a phone, 28, 28, 28 and 24 on a tablet and a desktop, and
  /// 28 all round on a TV (56 px).
  final EdgeInsetsDirectional alertPadding;

  // ---- Toasts (FB-TOAST) ----------------------------------------------------

  /// The least width of a toast: 200 on a phone, 240 on a tablet, 280 on a
  /// desktop, and 240 dp on a TV (480 px).
  final double toastMinWidth;

  /// The greatest width of a toast: 350 on a phone, 400 on a tablet, 440 on a
  /// desktop, and 360 dp on a TV (720 px).
  final double toastMaxWidth;

  /// The padding inside a toast, as start, top, end and bottom: 10, 10, 14 and
  /// 10 on a phone, and 12, 12, 16 and 12 on a tablet, a desktop and a TV (the
  /// board's 24, 24, 32 and 24 px).
  final EdgeInsetsDirectional toastPadding;

  /// The disc behind a toast's icon: 32.
  double get toastDisc => 32;

  /// A toast's icon: 18.
  double get toastIcon => 18;

  /// The gap between a toast's disc and its text: 12.
  double get toastGap => 12;

  /// The hairline round a toast: 1 dp on every device. The TV board draws it
  /// at 2 px, which is 1 dp, and not at the [hairline] of a TV's other
  /// surfaces, 0.75 dp: a value of its own, stated (FB-TOAST; 1C Ruling 163).
  double get toastHairline => 1;

  // ---- Empty states (FB-EMPTY-STATE) ----------------------------------------

  /// The disc of an empty state: 64 on a phone, 72 on a tablet, 80 on a
  /// desktop, and 60 dp on a TV (120 px).
  final double emptyDisc;

  /// The icon in that disc: 28, 32, 36, and 26 dp on a TV (52 px).
  final double emptyIcon;

  /// The widest an empty state's body text may be: 300, 420, 440, and 400 dp on
  /// a TV (800 px). In large text it is wider (`NfEmptyState.textWidthOf`).
  final double emptyBodyMax;

  /// The gap between the disc and the title: 16 on a phone, 20 on a tablet and
  /// a desktop, and 16 dp on a TV (32 px).
  final double emptyGapDisc;

  /// The gap between the title and the body: 8, and 6 dp on a TV (12 px).
  final double emptyGapTitle;

  /// The gap between the body and the buttons: 24 on a phone, 28 on a tablet
  /// and a desktop, and 20 dp on a TV (40 px).
  final double emptyGapBody;

  /// The gap between two buttons: 12 dp on every device (a TV's 24 px).
  final double emptyGapButtons;

  /// The width an empty state's buttons stack at when they do not fit side by
  /// side: 280.
  double get emptyStackWidth => 280;

  @override
  NfSizes copyWith() => this;

  /// Nightfall themes never animate, so this steps instead of blending: it
  /// returns this set before halfway and [other] from there.
  @override
  NfSizes lerp(NfSizes? other, double t) =>
      other == null || t < 0.5 ? this : other;
}
