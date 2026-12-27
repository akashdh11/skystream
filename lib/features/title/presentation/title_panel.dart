/// Where the lists of a title's page open: its sources, the links to pick from and
/// its episodes.
library;

import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart'
    show
        FormFactor,
        NfContext,
        NfSizes,
        OverlayIntent,
        OverlayKind,
        showNfSheet,
        showNfSideSheet,
        showNfTvPanel;

/// The place of such a list, which its sizes go by.
enum TitlePanelPlace {
  /// From below: on an upright phone, and in every narrow window.
  sheet,

  /// At the side: on a tablet, a desktop and a phone held sideways.
  side,

  /// A TV's panel.
  tv;

  /// The room that the words keep to the panel's edges, but for what the system's
  /// bar covers.
  EdgeInsetsDirectional paddingOf(NfSizes sizes) => switch (this) {
    sheet => sizes.sheetPadding,
    side => sizes.sidePanelPadding,
    tv => sizes.tvPanelPadding,
  };

  /// The room under the last row of the list at [context], which goes on to the
  /// panel's lower edge.
  double footIn(BuildContext context) =>
      paddingOf(context.nf.sizes).bottom + MediaQuery.paddingOf(context).bottom;
}

/// The narrowest window that has the panel at the side, as over a film
/// (`PanelMetrics`), and how wide it is on a phone.
const double _leastBeside = 600;
const double _onPhone = 340;

/// Opens a list of the title's page, with [title] and [subtitle] over it unless it
/// has a heading of its own, and completes with what was picked.
///
/// It has the panel's whole room, and keeps clear of its edges itself
/// ([TitlePanelPlace.paddingOf], [TitlePanelPlace.footIn]).
Future<T?> showTitlePanel<T>(
  BuildContext context, {
  String? title,
  String? subtitle,
  required Widget Function(TitlePanelPlace place) builder,
}) {
  final form = FormFactor.of(context);
  final kind = form.overlayFor(OverlayIntent.detail);
  // From below a phone held sideways would show one row of the list.
  final isLying =
      kind == OverlayKind.bottomSheet && form.windowSize.width >= _leastBeside;
  return switch (kind) {
    OverlayKind.tvPanel720 => showNfTvPanel<T>(
      context,
      title: title,
      subtitle: subtitle,
      scrollable: false,
      toSides: true,
      builder: (_) => builder(TitlePanelPlace.tv),
    ),
    OverlayKind.bottomSheet when !isLying => showNfSheet<T>(
      context,
      title: title,
      subtitle: subtitle,
      scrollable: false,
      toSides: true,
      builder: (_) => builder(TitlePanelPlace.sheet),
    ),
    _ => showNfSideSheet<T>(
      context,
      title: title,
      subtitle: subtitle,
      width: isLying ? _onPhone : null,
      scrollable: false,
      toSides: true,
      builder: (_) => builder(TitlePanelPlace.side),
    ),
  };
}
