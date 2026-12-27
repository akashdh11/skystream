import 'package:flutter/foundation.dart' show immutable;
import 'package:material_ui/material_ui.dart' show ThemeExtension;

import '../adaptive/adaptive_types.dart' show DeviceClass;
import 'nf_units.dart' show tvPx;

/// Nightfall's spacing: the 4-pt scale and the page rhythm of each device
/// (System-Foundations).
///
/// Phone, tablet and desktop lay out in the dp their boards are drawn in. A TV
/// lays out in native dp too, so each of its per-device values is the TV
/// board's px halved ([tvPx]).
///
/// Each device has one instance, and [NfSpacing.forDevice] hands out that same
/// instance every time.
@immutable
class NfSpacing extends ThemeExtension<NfSpacing> {
  const NfSpacing._({
    required this.gutter,
    required this.headerToCards,
    required this.rowGap,
  });

  /// The spacing of [device].
  factory NfSpacing.forDevice(DeviceClass device) => switch (device) {
    DeviceClass.phone => _phone,
    DeviceClass.tablet => _tablet,
    DeviceClass.desktop => _desktop,
    DeviceClass.tv => _tv,
  };

  static const NfSpacing _phone = NfSpacing._(
    gutter: 20,
    headerToCards: 14,
    rowGap: 20,
  );
  static const NfSpacing _tablet = NfSpacing._(
    gutter: 32,
    headerToCards: 14,
    rowGap: 24,
  );
  static const NfSpacing _desktop = NfSpacing._(
    gutter: 48,
    headerToCards: 14,
    rowGap: 28,
  );

  // The TV board draws the page edge 96 px in, the header 24 px above its
  // cards and a row 56 px below the one before it.
  static final NfSpacing _tv = NfSpacing._(
    gutter: tvPx(96),
    headerToCards: tvPx(24),
    rowGap: tvPx(56),
  );

  // The scale below is the same on every device: a TV's 8 dp is 16 board px.

  /// 4 dp, the unit of the grid.
  double get s4 => 4;

  /// 8 dp.
  double get s8 => 8;

  /// 12 dp.
  double get s12 => 12;

  /// 16 dp.
  double get s16 => 16;

  /// 24 dp.
  double get s24 => 24;

  /// 32 dp.
  double get s32 => 32;

  /// 48 dp.
  double get s48 => 48;

  /// 64 dp.
  double get s64 => 64;

  /// The page gutter: 20 on a phone, 32 on a tablet, 48 on a desktop, and
  /// 48 dp on a TV (the board's 96 px).
  final double gutter;

  /// The gap between a rail's header and its cards (CARD-06): 14, and 12 dp on
  /// a TV (24 px).
  final double headerToCards;

  /// The gap between one rail and the next: 20 on a phone, 24 on a tablet, 28
  /// on a desktop, and 28 dp on a TV (56 px). Off a TV the names of a rail have
  /// room for a second line, which counts as a part of the gap where they are
  /// short: 38, 44 and 48 dp in all.
  final double rowGap;

  /// The least gap between two TV controls, so that the ×1.1 growth of the
  /// focused one never touches its neighbour (IX-13): 12 dp, the board's
  /// 24 px.
  double get tvControlGap => tvPx(24);

  @override
  NfSpacing copyWith() => this;

  /// Nightfall themes never animate, so this steps instead of blending: it
  /// returns this set before halfway and [other] from there.
  @override
  NfSpacing lerp(NfSpacing? other, double t) =>
      other == null || t < 0.5 ? this : other;
}
