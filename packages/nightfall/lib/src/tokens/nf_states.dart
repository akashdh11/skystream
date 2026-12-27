import 'package:flutter/foundation.dart' show immutable;
import 'package:material_ui/material_ui.dart' show ThemeExtension;

/// The alphas of Nightfall's state layers and overlay scrims (Kit-Focus).
///
/// A state is a layer of the content colour over the surface, never a new
/// surface, so these are opacities: 0 to 1, not colours.
@immutable
class NfStates extends ThemeExtension<NfStates> {
  const NfStates();

  /// The hover layer: 8 %, for a pointer only (IX-03, IX-06).
  double get hover => 0.08;

  /// The focus layer: 10 %, painted together with the focus ring (IX-03).
  double get focus => 0.10;

  /// The pressed layer: 10 %, with a bounded ripple. A press never scales
  /// (IX-03).
  double get pressed => 0.10;

  /// The dragged layer: 16 %, with the popover shadow, for a row that is being
  /// dragged to a new place. No row can be reordered by dragging today.
  double get dragged => 0.16;

  /// A disabled control's container: 12 %.
  double get disabledContainer => 0.12;

  /// A disabled control's content: 38 %.
  double get disabledContent => 0.38;

  /// The scrim behind a sheet or a dialog on a phone: black at 50 % (FB-SHEET,
  /// FB-DIALOG). Behind anything that opens, the page stays to be recognised
  /// (the owner, 26 December 2026); its own ground and edge set it apart.
  double get scrimPhone => 0.50;

  /// The scrim behind a sheet or a dialog on a tablet or a desktop: black at
  /// 45 % (FB-SHEET, FB-DIALOG).
  double get scrimLarge => 0.45;

  /// The scrim behind a side sheet: black at 25 % (EXT-SIDESHEET).
  double get scrimSideSheet => 0.25;

  /// The scrim behind a TV alert: black at 60 % (FB-ALERT).
  double get scrimTvAlert => 0.60;

  /// The scrim behind the TV side panel: black at 45 % (FB-SIDE-PANEL).
  double get scrimTvPanel => 0.45;

  @override
  NfStates copyWith() => this;

  /// Nightfall themes never animate, so this steps instead of blending: it
  /// returns this set before halfway and [other] from there.
  @override
  NfStates lerp(NfStates? other, double t) =>
      other == null || t < 0.5 ? this : other;
}
