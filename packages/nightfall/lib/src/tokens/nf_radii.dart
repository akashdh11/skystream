import 'package:flutter/foundation.dart' show immutable;
import 'package:material_ui/material_ui.dart' show ThemeExtension;

import '../adaptive/adaptive_types.dart' show DeviceClass;
import 'nf_units.dart' show tvPx;

/// Nightfall's corner radii (System-Foundations).
///
/// The phone, tablet and desktop boards draw one set of radii. The TV boards
/// draw most of them at ×1.5 in board px (a card 18, a group 24 and a dialog
/// 42 px), so a TV's value is that px halved ([tvPx]). Pills and chips are
/// fully round and have no token.
///
/// Each device has one instance, and [NfRadii.forDevice] hands out that same
/// instance every time.
@immutable
class NfRadii extends ThemeExtension<NfRadii> {
  const NfRadii._({
    required this.badge,
    required this.card,
    required this.group,
    required this.toast,
    required this.dialog,
    required this.downloadPoster,
    required this.skeletonText,
  });

  /// The radii of [device].
  factory NfRadii.forDevice(DeviceClass device) => switch (device) {
    DeviceClass.phone => _phone,
    DeviceClass.tablet => _tablet,
    DeviceClass.desktop => _desktop,
    DeviceClass.tv => _tv,
  };

  static const NfRadii _phone = NfRadii._(
    badge: 8,
    card: 12,
    group: 16,
    toast: 16,
    dialog: 28,
    downloadPoster: 8,
    skeletonText: 6,
  );

  // The boards draw the same radii on all three.
  static const NfRadii _tablet = _phone;
  static const NfRadii _desktop = _phone;

  // The TV boards draw the badge at 12 px, the card at 18, the group at 24, the
  // toast at 32, the dialog at 42, the download poster at 12 and a text
  // skeleton at 9.
  static final NfRadii _tv = NfRadii._(
    badge: tvPx(12),
    card: tvPx(18),
    group: tvPx(24),
    toast: tvPx(32),
    dialog: tvPx(42),
    downloadPoster: tvPx(12),
    skeletonText: tvPx(9),
  );

  /// A badge (CARD-16): 8, and 6 dp on a TV (12 px).
  final double badge;

  /// A card, and what shares its corner: posters, stills, episode thumbnails,
  /// fields and a row's highlight: 12, and 9 dp on a TV (18 px).
  final double card;

  /// A group: 16, and 12 dp on a TV (24 px).
  final double group;

  /// A toast (FB-TOAST): 16 on every device, which is the TV board's 32 px.
  final double toast;

  /// A dialog or an alert (FB-DIALOG, FB-ALERT): 28, and 21 dp on a TV (42 px).
  final double dialog;

  /// A download's poster: 8, and 6 dp on a TV (12 px).
  final double downloadPoster;

  /// A bar of a text skeleton (FB-SKELETON): 6, and 4.5 dp on a TV (9 px).
  final double skeletonText;

  // The radii below are the same on every device.

  /// A row of a popover menu (KC-MENUS): 10.
  double get popoverRow => 10;

  /// A popover: 16.
  double get popover => 16;

  /// A sheet: 28. A phone sheet rounds its top corners only (FB-SHEET) and a
  /// side sheet its start corners (EXT-SIDESHEET).
  double get sheet => 28;

  /// A TV row's tile: 12 dp, the board's 24 px.
  double get tvRowTile => tvPx(24);

  /// A row of the TV side panel (FB-SIDE-PANEL): 9 dp, the board's 18 px.
  double get tvPanelRow => tvPx(18);

  @override
  NfRadii copyWith() => this;

  /// Nightfall themes never animate, so this steps instead of blending: it
  /// returns this set before halfway and [other] from there.
  @override
  NfRadii lerp(NfRadii? other, double t) =>
      other == null || t < 0.5 ? this : other;
}
