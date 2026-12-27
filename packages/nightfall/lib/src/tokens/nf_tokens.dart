import 'package:flutter/foundation.dart' show FlutterError, immutable;
import 'package:material_ui/material_ui.dart' show Theme, ThemeExtension;
import 'package:flutter/widgets.dart' show BuildContext;

import '../adaptive/adaptive_types.dart' show DeviceClass;
import 'nf_colors.dart' show NfColors;
import 'nf_elevation.dart' show NfElevation;
import 'nf_motion.dart' show NfMotion;
import 'nf_radii.dart' show NfRadii;
import 'nf_sizes.dart' show NfSizes;
import 'nf_spacing.dart' show NfSpacing;
import 'nf_states.dart' show NfStates;
import 'nf_type.dart' show NfType;

/// Every Nightfall token of one device, in one object: what a component reads
/// through [NfContext.nf].
///
/// Everything but [colors] is fixed by [device], so a bundle is its [device]
/// and its [colors], and two bundles with the same pair are equal. A `ThemeData`
/// compares its extensions with `==`, and `Theme` rebuilds its dependents when
/// the data differ, so an app theme built again for the same device and accent
/// leaves every control as it is.
///
/// [NfTokens.forDevice] hands out one shared bundle per device, with the
/// default accent. [copyWith] gives the bundle of a person's own accent.
@immutable
class NfTokens extends ThemeExtension<NfTokens> {
  NfTokens._(this.device, this.colors)
    : states = const NfStates(),
      spacing = NfSpacing.forDevice(device),
      radii = NfRadii.forDevice(device),
      typography = NfType.forDevice(device),
      elevation = NfElevation.forDevice(device),
      motion = const NfMotion(),
      sizes = NfSizes.forDevice(device);

  /// The tokens of [device], with the default accent.
  ///
  /// The same object comes back every time.
  factory NfTokens.forDevice(DeviceClass device) => switch (device) {
    DeviceClass.phone => _phone,
    DeviceClass.tablet => _tablet,
    DeviceClass.desktop => _desktop,
    DeviceClass.tv => _tv,
  };

  static final NfTokens _phone = NfTokens._(
    DeviceClass.phone,
    const NfColors(),
  );
  static final NfTokens _tablet = NfTokens._(
    DeviceClass.tablet,
    const NfColors(),
  );
  static final NfTokens _desktop = NfTokens._(
    DeviceClass.desktop,
    const NfColors(),
  );
  static final NfTokens _tv = NfTokens._(DeviceClass.tv, const NfColors());

  /// The tokens that [context]'s theme carries.
  ///
  /// Throws a [FlutterError] when no Nightfall theme is above [context]; the
  /// app builds its theme with `NfTheme.build`.
  static NfTokens of(BuildContext context) {
    final tokens = Theme.of(context).extension<NfTokens>();
    if (tokens == null) {
      throw FlutterError(
        'NfTokens: no Nightfall theme above this widget; build the app theme with NfTheme.build',
      );
    }
    return tokens;
  }

  /// The kind of device these tokens are for.
  final DeviceClass device;

  /// The colours, with the person's accent.
  final NfColors colors;

  /// The state-layer and scrim alphas.
  final NfStates states;

  /// The spacing scale and page rhythm.
  final NfSpacing spacing;

  /// The corner radii.
  final NfRadii radii;

  /// The type ramp.
  ///
  /// It is not called `type`: that is the name of [ThemeExtension.type], the
  /// getter `ThemeData` files an extension under, and a field of that name
  /// would file this bundle under its ramp, so that
  /// `ThemeData.extension<NfTokens>()` found nothing.
  final NfType typography;

  /// The shadows.
  final NfElevation elevation;

  /// The durations and curves of motion.
  final NfMotion motion;

  /// The component sizes.
  final NfSizes sizes;

  /// These tokens with [colors] replaced, so that the person's own accent
  /// reaches every component. Everything else stays that of [device].
  @override
  NfTokens copyWith({NfColors? colors}) =>
      colors == null || colors == this.colors
      ? this
      : NfTokens._(device, colors);

  /// Nightfall themes never animate, so this steps instead of blending: it
  /// returns these tokens before halfway and [other] from there.
  @override
  NfTokens lerp(NfTokens? other, double t) =>
      other == null || t < 0.5 ? this : other;

  @override
  bool operator ==(Object other) =>
      other is NfTokens && other.device == device && other.colors == colors;

  @override
  int get hashCode => Object.hash(NfTokens, device, colors);
}

/// The Nightfall tokens through a [BuildContext].
extension NfContext on BuildContext {
  /// The tokens of the Nightfall theme above this widget ([NfTokens.of]).
  ///
  /// Throws a [FlutterError] when there is none.
  NfTokens get nf => NfTokens.of(this);
}
