import 'package:flutter/foundation.dart' show immutable;
import 'package:material_ui/material_ui.dart' show ThemeExtension;
import 'package:flutter/painting.dart' show BoxShadow, Color, Offset;

import '../adaptive/adaptive_types.dart' show DeviceClass;
import 'nf_units.dart' show tvPx;

/// Nightfall's shadows, the only three there are (System-Foundations): a
/// popover, which a toast shares, a dialog and a sheet. Nav pills and the TV rail
/// carry a hairline and no shadow, and a panel at the side neither.
///
/// Phone, tablet and desktop share one set. A TV's popover and dialog are the TV
/// board's px halved ([tvPx]); its toast comes out as the same dp, so it is shared
/// too. A TV has no sheets, and every device shares the sheet's.
///
/// Each device has one instance, and [NfElevation.forDevice] hands out that
/// same instance every time.
@immutable
class NfElevation extends ThemeExtension<NfElevation> {
  const NfElevation._({required this.popover, required this.dialog});

  /// The shadows of [device].
  factory NfElevation.forDevice(DeviceClass device) => switch (device) {
    DeviceClass.phone => _phone,
    DeviceClass.tablet => _tablet,
    DeviceClass.desktop => _desktop,
    DeviceClass.tv => _tv,
  };

  // Black at 55 %, 45 % and 50 %.
  static const Color _black55 = Color(0x8C000000);
  static const Color _black45 = Color(0x73000000);
  static const Color _black50 = Color(0x80000000);

  static const List<BoxShadow> _popover = [
    BoxShadow(color: _black55, offset: Offset(0, 16), blurRadius: 40),
  ];
  static const List<BoxShadow> _dialog = [
    BoxShadow(color: _black45, offset: Offset(0, 24), blurRadius: 60),
  ];
  static const List<BoxShadow> _sheet = [
    BoxShadow(color: _black50, offset: Offset(0, -12), blurRadius: 32),
  ];
  static const NfElevation _phone = NfElevation._(
    popover: _popover,
    dialog: _dialog,
  );

  // The boards draw the same shadows on all three.
  static const NfElevation _tablet = _phone;
  static const NfElevation _desktop = _phone;

  // The TV boards draw the popover (the rail's hint) as `0 24 60` and the dialog as
  // `0 36 90`, in px. The lists are unmodifiable, like the constant ones above.
  static final NfElevation _tv = NfElevation._(
    popover: List.unmodifiable(<BoxShadow>[
      BoxShadow(
        color: _black55,
        offset: Offset(0, tvPx(24)),
        blurRadius: tvPx(60),
      ),
    ]),
    dialog: List.unmodifiable(<BoxShadow>[
      BoxShadow(
        color: _black45,
        offset: Offset(0, tvPx(36)),
        blurRadius: tvPx(90),
      ),
    ]),
  );

  /// A popover (KC-MENUS): `0 16 40` at 55 %. A TV's, the rail's label hint, is
  /// `0 12 30` dp, the board's `0 24 60` px.
  final List<BoxShadow> popover;

  /// A toast (FB-TOAST): the popover's `0 16 40` at 55 %. The TV board draws it
  /// as `0 32 80` px, which is the same dp, so every device shares it.
  List<BoxShadow> get toast => _popover;

  /// A dialog or an alert (FB-DIALOG, FB-ALERT): `0 24 60` at 45 %. A TV's is
  /// `0 18 45` dp, the board's `0 36 90` px.
  final List<BoxShadow> dialog;

  /// A sheet (FB-SHEET): `0 -12 32` at 50 %. A TV has no sheets, so every
  /// device shares it.
  List<BoxShadow> get sheet => _sheet;

  @override
  NfElevation copyWith() => this;

  /// Nightfall themes never animate, so this steps instead of blending: it
  /// returns this set before halfway and [other] from there.
  @override
  NfElevation lerp(NfElevation? other, double t) =>
      other == null || t < 0.5 ? this : other;
}
