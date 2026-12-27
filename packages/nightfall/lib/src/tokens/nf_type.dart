import 'package:flutter/foundation.dart'
    show immutable, precisionErrorTolerance;
import 'package:material_ui/material_ui.dart' show ThemeExtension;
import 'package:flutter/painting.dart'
    show FontWeight, StrutStyle, TextLeadingDistribution, TextScaler, TextStyle;

import '../adaptive/adaptive_types.dart' show DeviceClass;
import '../theme/nf_fonts.dart' show NfFonts;
import 'nf_units.dart' show tvPx;

/// Nightfall's type ramp, in Instrument Sans (System-Foundations, Type).
///
/// Every style names [NfFonts.qualifiedFamily], with [NfFonts.fallback] behind
/// it. None carries a colour: the caller adds the one the surface needs. The
/// weights are the same on every device and stop at 700.
///
/// A line height is the board's line divided by its size, so a style typesets
/// in exactly the line the board gives: display's is 1.1 on the board. The
/// button labels have no line on the board, so each takes a ratio of its size.
/// A tablet uses the desktop ramp. The TV boards give the sizes in board px,
/// and a TV lays out in native dp, so each TV size is that px halved ([tvPx]):
/// 60 px is 30 dp.
///
/// Every style sets its own tracking and leading, so none takes Material's
/// (bodyMedium's 0.25, say). Display tracks −0.02 em of its size and titleL
/// −0.01 em, as the System-Foundations TYPE specimen draws them; every other
/// style tracks 0. Every style splits the extra leading of its line evenly
/// above and below the text, the half-leading of CSS that the boards are drawn
/// with (1C Ruling 39).
///
/// Each device has one instance, and [NfType.forDevice] hands out that same
/// instance every time.
@immutable
class NfType extends ThemeExtension<NfType> {
  const NfType._({
    required this.display,
    required this.titleL,
    required this.titleM,
    required this.body,
    required this.label,
    required this.caption,
    required this.buttonL,
    required this.buttonM,
    required this.buttonS,
  });

  /// The type ramp of [device].
  factory NfType.forDevice(DeviceClass device) => switch (device) {
    DeviceClass.phone => _phone,
    DeviceClass.tablet => _tablet,
    DeviceClass.desktop => _desktop,
    DeviceClass.tv => _tv,
  };

  // Each style below reads size, line, weight, tracking (em of the size, times
  // the size) and leading. Display's line is the board's 1.1, a few words at a
  // large size. The button labels give no line, so each takes a ratio of its
  // size, 1.2, which at 200 % text still fits the 32 dp small button
  // (13 x 2 x 1.2 = 31.2 dp).

  static const NfType _phone = NfType._(
    display: TextStyle(
      fontFamily: NfFonts.qualifiedFamily,
      fontFamilyFallback: NfFonts.fallback,
      fontSize: 34,
      height: 1.1,
      fontWeight: FontWeight.w600,
      letterSpacing: -0.02 * 34,
      leadingDistribution: TextLeadingDistribution.even,
    ),
    titleL: TextStyle(
      fontFamily: NfFonts.qualifiedFamily,
      fontFamilyFallback: NfFonts.fallback,
      fontSize: 24,
      height: 30 / 24,
      fontWeight: FontWeight.w600,
      letterSpacing: -0.01 * 24,
      leadingDistribution: TextLeadingDistribution.even,
    ),
    titleM: TextStyle(
      fontFamily: NfFonts.qualifiedFamily,
      fontFamilyFallback: NfFonts.fallback,
      fontSize: 17,
      height: 24 / 17,
      fontWeight: FontWeight.w600,
      letterSpacing: 0,
      leadingDistribution: TextLeadingDistribution.even,
    ),
    body: TextStyle(
      fontFamily: NfFonts.qualifiedFamily,
      fontFamilyFallback: NfFonts.fallback,
      fontSize: 15,
      height: 22 / 15,
      fontWeight: FontWeight.w400,
      letterSpacing: 0,
      leadingDistribution: TextLeadingDistribution.even,
    ),
    label: TextStyle(
      fontFamily: NfFonts.qualifiedFamily,
      fontFamilyFallback: NfFonts.fallback,
      fontSize: 13,
      height: 18 / 13,
      fontWeight: FontWeight.w600,
      letterSpacing: 0,
      leadingDistribution: TextLeadingDistribution.even,
    ),
    caption: TextStyle(
      fontFamily: NfFonts.qualifiedFamily,
      fontFamilyFallback: NfFonts.fallback,
      fontSize: 12,
      height: 16 / 12,
      fontWeight: FontWeight.w500,
      letterSpacing: 0,
      leadingDistribution: TextLeadingDistribution.even,
    ),
    buttonL: TextStyle(
      fontFamily: NfFonts.qualifiedFamily,
      fontFamilyFallback: NfFonts.fallback,
      fontSize: 15,
      height: 1.2,
      fontWeight: FontWeight.w600,
      letterSpacing: 0,
      leadingDistribution: TextLeadingDistribution.even,
    ),
    buttonM: TextStyle(
      fontFamily: NfFonts.qualifiedFamily,
      fontFamilyFallback: NfFonts.fallback,
      fontSize: 14,
      height: 1.2,
      fontWeight: FontWeight.w600,
      letterSpacing: 0,
      leadingDistribution: TextLeadingDistribution.even,
    ),
    buttonS: TextStyle(
      fontFamily: NfFonts.qualifiedFamily,
      fontFamilyFallback: NfFonts.fallback,
      fontSize: 13,
      height: 1.2,
      fontWeight: FontWeight.w600,
      letterSpacing: 0,
      leadingDistribution: TextLeadingDistribution.even,
    ),
  );

  static const NfType _desktop = NfType._(
    display: TextStyle(
      fontFamily: NfFonts.qualifiedFamily,
      fontFamilyFallback: NfFonts.fallback,
      fontSize: 44,
      height: 1.1,
      fontWeight: FontWeight.w600,
      letterSpacing: -0.02 * 44,
      leadingDistribution: TextLeadingDistribution.even,
    ),
    titleL: TextStyle(
      fontFamily: NfFonts.qualifiedFamily,
      fontFamilyFallback: NfFonts.fallback,
      fontSize: 28,
      height: 34 / 28,
      fontWeight: FontWeight.w600,
      letterSpacing: -0.01 * 28,
      leadingDistribution: TextLeadingDistribution.even,
    ),
    titleM: TextStyle(
      fontFamily: NfFonts.qualifiedFamily,
      fontFamilyFallback: NfFonts.fallback,
      fontSize: 20,
      height: 28 / 20,
      fontWeight: FontWeight.w600,
      letterSpacing: 0,
      leadingDistribution: TextLeadingDistribution.even,
    ),
    body: TextStyle(
      fontFamily: NfFonts.qualifiedFamily,
      fontFamilyFallback: NfFonts.fallback,
      fontSize: 16,
      height: 24 / 16,
      fontWeight: FontWeight.w400,
      letterSpacing: 0,
      leadingDistribution: TextLeadingDistribution.even,
    ),
    label: TextStyle(
      fontFamily: NfFonts.qualifiedFamily,
      fontFamilyFallback: NfFonts.fallback,
      fontSize: 14,
      height: 20 / 14,
      fontWeight: FontWeight.w600,
      letterSpacing: 0,
      leadingDistribution: TextLeadingDistribution.even,
    ),
    caption: TextStyle(
      fontFamily: NfFonts.qualifiedFamily,
      fontFamilyFallback: NfFonts.fallback,
      fontSize: 13,
      height: 18 / 13,
      fontWeight: FontWeight.w500,
      letterSpacing: 0,
      leadingDistribution: TextLeadingDistribution.even,
    ),
    buttonL: TextStyle(
      fontFamily: NfFonts.qualifiedFamily,
      fontFamilyFallback: NfFonts.fallback,
      fontSize: 16,
      height: 1.2,
      fontWeight: FontWeight.w600,
      letterSpacing: 0,
      leadingDistribution: TextLeadingDistribution.even,
    ),
    buttonM: TextStyle(
      fontFamily: NfFonts.qualifiedFamily,
      fontFamilyFallback: NfFonts.fallback,
      fontSize: 14,
      height: 1.2,
      fontWeight: FontWeight.w600,
      letterSpacing: 0,
      leadingDistribution: TextLeadingDistribution.even,
    ),
    buttonS: TextStyle(
      fontFamily: NfFonts.qualifiedFamily,
      fontFamilyFallback: NfFonts.fallback,
      fontSize: 13,
      height: 1.2,
      fontWeight: FontWeight.w600,
      letterSpacing: 0,
      leadingDistribution: TextLeadingDistribution.even,
    ),
  );

  // Tablet uses the desktop ramp (Appendix A, 1.3).
  static const NfType _tablet = _desktop;

  // A TV style as its board gives it: the size in board px, a line height as a
  // multiple of the size, the weight, and the tracking in em of the size.
  static TextStyle _tvStyle(
    double px,
    double height,
    FontWeight weight, {
    double tracking = 0,
  }) => TextStyle(
    fontFamily: NfFonts.qualifiedFamily,
    fontFamilyFallback: NfFonts.fallback,
    fontSize: tvPx(px),
    height: height,
    fontWeight: weight,
    letterSpacing: tracking * tvPx(px),
    leadingDistribution: TextLeadingDistribution.even,
  );

  static final NfType _tv = NfType._(
    display: _tvStyle(60, 1.1, FontWeight.w600, tracking: -0.02),
    titleL: _tvStyle(40, 48 / 40, FontWeight.w600, tracking: -0.01),
    titleM: _tvStyle(30, 40 / 30, FontWeight.w600),
    body: _tvStyle(24, 36 / 24, FontWeight.w400),
    label: _tvStyle(22, 30 / 22, FontWeight.w600),
    caption: _tvStyle(20, 28 / 20, FontWeight.w500),
    buttonL: _tvStyle(24, 1.2, FontWeight.w600),
    buttonM: _tvStyle(22, 1.2, FontWeight.w600),
    buttonS: _tvStyle(20, 1.2, FontWeight.w600),
  );

  /// The largest role, 600: 34 on a phone, 44 on a tablet and a desktop, and
  /// 30 dp on a TV (60 px). The line is 1.1 times the size. The tracking is
  /// −0.02 em: −0.68 on a phone, −0.88 on a tablet and a desktop, and −0.6 dp
  /// on a TV.
  final TextStyle display;

  /// A page's title, 600: 24 on a phone with a line of 30, 28 / 34 on a tablet
  /// and a desktop, and 20 / 24 dp on a TV (40 / 48 px, the title of a pushed
  /// page and of the side panel). The tracking is −0.01 em: −0.24 on a phone,
  /// −0.28 on a tablet and a desktop, and −0.2 dp on a TV.
  final TextStyle titleL;

  /// A section's title, 600: 17 / 24 on a phone, 20 / 28 on a tablet and a
  /// desktop, and 15 / 20 dp on a TV (30 / 40 px).
  final TextStyle titleM;

  /// Running text, 400: 15 / 22 on a phone, 16 / 24 on a tablet and a desktop,
  /// and 12 / 18 dp on a TV (24 / 36 px).
  final TextStyle body;

  /// A label, 600: 13 / 18 on a phone, 14 / 20 on a tablet and a desktop, and
  /// 11 / 15 dp on a TV (22 / 30 px). A card's title and a navigation item's
  /// label are in it.
  final TextStyle label;

  /// Small print, 500: 12 / 16 on a phone, 13 / 18 on a tablet and a desktop,
  /// and 10 / 14 dp on a TV (20 / 28 px). A card's subtitle is in it.
  final TextStyle caption;

  /// The label of a large button (KC-BUTTONS), 600: 15 on a phone, 16 on a
  /// tablet and a desktop, and 12 dp on a TV (24 px). The line is 1.2 times the
  /// size.
  final TextStyle buttonL;

  /// The label of a medium button (KC-BUTTONS), 600: 14 on a phone, a tablet
  /// and a desktop, and 11 dp on a TV (22 px). The line is 1.2 times the size.
  final TextStyle buttonM;

  /// The label of a small button (KC-BUTTONS), 600: 13 on a phone, a tablet and
  /// a desktop, and 10 dp on a TV (20 px). The line is 1.2 times the size.
  final TextStyle buttonS;

  @override
  NfType copyWith() => this;

  /// Nightfall themes never animate, so this steps instead of blending: it
  /// returns this set before halfway and [other] from there.
  @override
  NfType lerp(NfType? other, double t) =>
      other == null || t < 0.5 ? this : other;

  /// Whether [scaler] sets text so large, as a setting of 150 % and more does,
  /// that a line holds a word or two: buttons go under a row's text then, and a
  /// name gets another line.
  ///
  /// It asks at the size of [body]. Android 14 scales small text by the whole
  /// setting and large text by less and less: at 150 % a tablet's 16 dp become
  /// 23, 1.44 times as large, and 100 dp stay 100 at any setting.
  bool isLarge(TextScaler scaler) {
    final size = body.fontSize!;
    return scaler.scale(size) >= 1.4 * size;
  }
}

/// How high one line of [style] is at the text scale [scaler], rounded up to a
/// whole dp: the text engine sets a line in whole dp, the nearest to its size
/// times its height (a 19.8 dp line at 110 % takes 20), and a box a fraction
/// shorter than its text would overflow it. At 100 %, 150 % and 200 % the
/// kit's lines are whole already.
///
/// It is the kit's one reading of a line's height (1C Ruling 158): a chip and
/// a rail's heading grow by it at large text, and a rail's row is as high as its
/// cards' caption lines by it. The barrel does not export it.
double scaledLineHeight(TextScaler scaler, TextStyle style) =>
    (scaler.scale(style.fontSize!) * style.height! - precisionErrorTolerance)
        .ceilToDouble();

/// The strut that keeps a line of [style] to its [scaledLineHeight] in every
/// script. Where the letters come from another font than the spaces and the
/// digits, as in Hindi, Kannada and Arabic, a line without it is up to a sixth
/// higher, and a box as high as its lines cuts it at the foot.
StrutStyle lineStrut(TextStyle style) =>
    StrutStyle.fromTextStyle(style, forceStrutHeight: true);
