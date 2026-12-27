import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter/widgets.dart' show FocusNode, IconData;

/// The dot that says an item of the navigation needs the person (KC-NAV): an
/// accent dot, 8 dp across and 6 on a TV, the same dot an icon button's badge
/// draws.
///
/// It is never a count: routine updates never light it. An item has a badge
/// while its dot shows and none while it does not, so a caller passes a badge
/// only when something needs the person.
@immutable
class NfNavBadge {
  /// A badge that names its item [semanticLabel] while the dot shows.
  const NfNavBadge({required this.semanticLabel});

  /// What a screen reader calls the item while the dot shows, "Settings, needs
  /// attention" say. It replaces the item's label, so it holds the label too.
  /// It is a parameter because the kit holds no strings.
  final String semanticLabel;
}

/// One destination of the navigation (KC-NAV): what `NfBottomPill`, `NfTopPill`
/// and the TV rail draw an item from.
///
/// An item holds no state of its own. The pill that draws it says whether it is
/// the current one, and calls back with its [id] when it is chosen.
@immutable
class NfNavItem {
  /// A destination called [label], drawn as [icon].
  const NfNavItem({
    required this.id,
    required this.icon,
    this.selectedIcon,
    required this.label,
    this.badge,
    this.focusNode,
  });

  /// The id of the destination, which the app maps from its own destinations.
  /// It names the item's focus stop, `nav.<id>` in a pill and `rail.<id>` on the
  /// TV rail, so it is unique among the items of one navigation.
  final String id;

  /// The glyph of the item at rest.
  final IconData icon;

  /// The glyph of the item while it is the current one. The boards draw the same
  /// line glyph in the accent, so it is [icon] when null.
  final IconData? selectedIcon;

  /// What the item is called: its tooltip where it shows no text, the text of a
  /// labelled pill, and its name for a screen reader while it has no [badge]. It
  /// is a parameter because the kit holds no strings.
  final String label;

  /// The dot on the item, or null for none.
  final NfNavBadge? badge;

  /// The focus node of the item, or null for one of its own. The caller owns it,
  /// so a rail that remembers its items' focus can hold the nodes.
  final FocusNode? focusNode;

  /// The glyph to draw: [selectedIcon] for the current item, else [icon].
  IconData glyph({required bool current}) =>
      current ? (selectedIcon ?? icon) : icon;

  /// What a screen reader calls the item: the badge's name while the dot shows,
  /// else the [label].
  String get semanticLabel => badge?.semanticLabel ?? label;
}
