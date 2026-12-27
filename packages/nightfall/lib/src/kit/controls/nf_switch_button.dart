import 'package:flutter/foundation.dart' show ValueChanged;
import 'package:flutter/painting.dart' show StadiumBorder;
import 'package:flutter/widgets.dart'
    show BuildContext, StatelessWidget, Widget;

import '../../tokens/nf_tokens.dart' show NfContext;
import '../interaction/nf_interactive.dart'
    show NfInteractionKind, NfInteractive;
import '../interaction/nf_touch_target.dart' show NfTouchTarget;
import 'nf_switch.dart' show NfSwitch;

/// A switch that is a control by itself, for one beside the name of what it
/// switches: the extensions of a system, in the header of their page
/// (`NfPageHeader.titleEnd`). A setting in a list is a row (`NfRow.toggle`).
///
/// A press calls [onChanged] with what it would be then; the switch moves once it
/// is given that [value]. A screen reader calls it [name], which says what is
/// switched, for it may come to it without the words beside it, and hears whether
/// it is on.
///
/// It is as big as `NfSwitch` draws it, and lies in a finger's touch target on a
/// phone and a tablet.
class NfSwitchButton extends StatelessWidget {
  /// A switch that is on when [value] is true.
  const NfSwitchButton({
    super.key,
    required this.name,
    required this.value,
    required this.onChanged,
    required this.stopId,
    this.order,
  });

  /// What a screen reader calls it.
  final String name;

  /// Whether it is on.
  final bool value;

  /// Called when it is pressed. Null for one that can't be used now, which is
  /// dimmed, and no stop.
  final ValueChanged<bool>? onChanged;

  /// The id of its `FocusStop`, and its place in the group.
  final String stopId;
  final int? order;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final onChanged = this.onChanged;
    final track = tokens.sizes.switchTrack;
    return NfInteractive(
      kind: NfInteractionKind.control,
      onTap: onChanged == null ? null : () => onChanged(!value),
      enabled: onChanged != null,
      stopId: stopId,
      order: order,
      semanticLabel: name,
      toggled: value,
      shape: NfTouchTarget.shape(
        tokens,
        const StadiumBorder(),
        track.height,
        width: track.width,
      ),
      builder: (context, state) => NfTouchTarget.wrap(
        tokens,
        height: track.height,
        width: track.width,
        surface: NfSwitch(value, enabled: onChanged != null),
      ),
    );
  }
}
