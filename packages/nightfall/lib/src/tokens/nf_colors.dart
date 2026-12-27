import 'package:flutter/foundation.dart' show immutable;
import 'package:material_ui/material_ui.dart' show ThemeExtension;
import 'package:flutter/painting.dart' show Color;

/// Nightfall's colours: one dark set for phone, tablet, desktop and TV
/// (System-Foundations). There is no light set.
///
/// Only [accent] varies, because the person may tweak it; [accentSoft] and
/// [accentTint] follow it. Every other colour is fixed.
@immutable
class NfColors extends ThemeExtension<NfColors> {
  /// The Nightfall colours with the person's [accent], which is `#E6E6E6`
  /// until they tweak it.
  const NfColors({this.accent = const Color(0xFFE6E6E6)});

  // [text3Surfaces] lists these four, so they are constants it can name.
  static const Color _base = Color(0xFF000000);
  static const Color _surface1 = Color(0xFF0D0D0D);
  static const Color _sheet = Color(0xFF101010);
  static const Color _surface2 = Color(0xFF141414);

  /// Screens: `#000000`.
  Color get base => _base;

  /// Cards, tiles, TV rows and groups: `#0D0D0D`.
  Color get surface1 => _surface1;

  /// Sheets, dialogs, menus and panels, drawn over a scrim: `#101010`.
  Color get sheet => _sheet;

  /// Navigation, pills, inputs and skeletons: `#141414`.
  Color get surface2 => _surface2;

  /// Icon discs, raised surfaces and toasts (FB-TOAST): `#1A1A1A`.
  Color get surface3 => const Color(0xFF1A1A1A);

  /// Tonal buttons and tracks: `#232323`.
  Color get surface4 => const Color(0xFF232323);

  /// The outline of chips and segments: `#3D3D3D` (Appendix A, `outline`).
  ///
  /// It is faint, 1.9:1 on [base], where WCAG 1.4.11 asks 3:1 of a line that a
  /// control is known by. So none may be known by it alone: what it goes round
  /// says what it is by its words, and that it is chosen by its fill. A control
  /// with neither takes a fill of its own, or an edge of 3:1 (`#5A5A5A` on
  /// [base]).
  Color get outline => const Color(0xFF3D3D3D);

  /// The edge of a text field at rest, `#666666`. Little else shows where an
  /// empty field is, so it keeps 3:1 (WCAG 1.4.11) on every surface up to
  /// surface-3, where [outline] has under 2:1.
  Color get fieldOutline => const Color(0xFF666666);

  /// Borders: white at 8 %.
  Color get hairline => const Color(0x14FFFFFF);

  /// The line between two rows of a group's card: white at 6 %, fainter than
  /// the card's own [hairline] (plan 6A §4).
  Color get rowDivider => const Color(0x0FFFFFFF);

  /// Text on every surface: `#F5F5F5`, 19:1 on [base]. It is also the white
  /// that a focused TV control fills with (IX-09, IX-11).
  Color get text1 => const Color(0xFFF5F5F5);

  /// Secondary text: `#ABABAB`, 9:1 on [base].
  Color get text2 => const Color(0xFFABABAB);

  /// The quietest text: `#808080`, 5:1 on [base].
  ///
  /// It clears AA text contrast (4.5:1) on the surfaces in [text3Surfaces]
  /// only. On [surface3] it measures 4.41:1 and on [surface4] 3.98:1, so on
  /// those two it is for icons alone, which need 3:1, and never for text,
  /// placeholder text included (1C Ruling 29).
  Color get text3 => const Color(0xFF808080);

  /// The surfaces [text3] may carry text on: [base], [surface1], [sheet] and
  /// [surface2].
  static const List<Color> text3Surfaces = [
    _base,
    _surface1,
    _sheet,
    _surface2,
  ];

  /// A TV card's title at rest: `#CCCCCC`. On focus it brightens to [text1]
  /// over 150 ms (IX-14).
  Color get tvCaption => const Color(0xFFCCCCCC);

  /// The person's accent, `#E6E6E6` by default.
  ///
  /// It marks progress, seek and download bars, the active tab capsule
  /// ([accentSoft]), the selected picker row ([accentTint]), Settings group
  /// titles and icon tiles, switches, radios, selected tracks, held player
  /// toggles, counts, new items and links. It is never the fill of a Play
  /// button and never a focus ring.
  final Color accent;

  /// [accent] at 16 %: the active tab capsule and the current navigation item
  /// (KC-NAV).
  Color get accentSoft => accent.withValues(alpha: 0.16);

  /// [accent] at 8 %: the selected row of a picker or menu.
  Color get accentTint => accent.withValues(alpha: 0.08);

  /// Ready and working: `#3DD68C`.
  Color get success => const Color(0xFF3DD68C);

  /// [success] at 14 %: the disc behind a success toast's icon (FB-TOAST).
  Color get successTint => const Color(0x243DD68C);

  /// Skip segments: `#FFC107`.
  Color get skip => const Color(0xFFFFC107);

  /// Live and destructive: `#FF5D5D`.
  Color get danger => const Color(0xFFFF5D5D);

  /// [danger] at 14 %: a danger-tonal button's fill (KC-BUTTONS), under a
  /// label in [dangerText].
  Color get dangerTonal => const Color(0x24FF5D5D);

  /// Destructive labels and error glyphs: `#FF8A8A`.
  Color get dangerText => const Color(0xFFFF8A8A);

  /// A destructive label on the TV white fill: `#B3261E` (IX-12). The fill
  /// never turns red.
  Color get dangerOnWhite => const Color(0xFFB3261E);

  /// The line round a danger badge on the TV white fill: [dangerOnWhite] at
  /// 40 %. The board fills the badge with it at 12 %, which leaves the label
  /// at 4.0 to 1 while the control is pressed; with a line it keeps 4.8.
  Color get dangerOutlineOnWhite => const Color(0x66B3261E);

  /// The text of the red LIVE badge and Go to live button, which sit on
  /// [danger]: `#1A0505` (Kit-Updates-10 §24, which draws the button so;
  /// Dialogs-Large draws the badge).
  Color get liveText => const Color(0xFF1A0505);

  /// Content on the TV white fill ([text1]): black.
  Color get onWhite1 => const Color(0xFF000000);

  /// Secondary text on the TV white fill: `#3D3D3D`.
  Color get onWhite2 => const Color(0xFF3D3D3D);

  /// Hints on the TV white fill: `#5C5C5C`.
  Color get onWhite3 => const Color(0xFF5C5C5C);

  /// The TV white fill while a pointer hovers it: `#E1E1E1`.
  Color get whiteHover => const Color(0xFFE1E1E1);

  /// The TV white fill while OK is held or a pointer presses it: `#DDDDDD`
  /// (IX-09).
  Color get whitePressed => const Color(0xFFDDDDDD);

  /// A progress track on a surface: white at 16 %.
  Color get barTrack => const Color(0x29FFFFFF);

  /// The track of the bar along a picture's lower edge: a grey that is the same
  /// on a dark picture as white at 32 %, and dark enough on a white one that the
  /// [accent] on it still stands out, 3 to 1.
  Color get barTrackArt => const Color(0xCC646464);

  /// The line round a badge that lies on artwork: white at 32 %.
  Color get badgeLineArt => const Color(0x52FFFFFF);

  /// The ring behind a spinner's arc: white at 12 % (FB-SPINNER).
  Color get spinnerRing => const Color(0x1FFFFFFF);

  /// The ring behind a spinner's arc on the TV white fill: black at 15 %
  /// (FB-SPINNER).
  Color get spinnerRingOnWhite => const Color(0x26000000);

  /// The line round an outlined badge: white at 32 %.
  Color get badgeOutline => const Color(0x52FFFFFF);

  /// The line round an outlined badge on the TV white fill: black at 28 %.
  Color get badgeOutlineOnWhite => const Color(0x47000000);

  /// A rail's scroll arrow, which lies over the cards: `#141414` at 90 %
  /// (KC-ARROWS).
  Color get scrollArrow => const Color(0xE6141414);

  /// The thumb beside a long list, which alone shows that the list goes on:
  /// white at 34 %, which has 3:1 against a [sheet] (WCAG 1.4.11). The boards of
  /// the settings' pickers draw it at 24 %, which has 2:1.
  Color get scrollThumb => const Color(0x57FFFFFF);

  /// A veil of white at 8 % over a surface: the disc that clears a field
  /// (KC-FIELDS).
  Color get veil => const Color(0x14FFFFFF);

  /// A veil on the TV white fill: black at 8 %, the clear disc of a focused TV
  /// field, the prototype's `rgba(0, 0, 0, .08)`.
  Color get veilOnWhite => const Color(0x14000000);

  /// The tile behind a row's glyph on the TV white fill: black at 8 %, a
  /// destructive row's too (plan 6A §4).
  Color get tileOnWhite => const Color(0x14000000);

  /// The solid track under a progress control: `#232323`, the value of
  /// [surface4], which Appendix A names for tonal buttons and tracks.
  Color get trackSurface => const Color(0xFF232323);

  @override
  NfColors copyWith({Color? accent}) => NfColors(accent: accent ?? this.accent);

  /// Nightfall themes never animate, so this steps instead of blending: it
  /// returns this set before halfway and [other] from there.
  @override
  NfColors lerp(NfColors? other, double t) =>
      other == null || t < 0.5 ? this : other;

  @override
  bool operator ==(Object other) => other is NfColors && other.accent == accent;

  @override
  int get hashCode => Object.hash(NfColors, accent);
}
