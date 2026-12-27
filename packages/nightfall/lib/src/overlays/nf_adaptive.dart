import 'package:flutter/widgets.dart'
    show BuildContext, FocusNode, Widget, WidgetBuilder;

import '../adaptive/adaptive_types.dart' show OverlayIntent, OverlayKind;
import '../adaptive/form_factor.dart' show FormFactor;
import 'nf_presenters.dart';

/// Opens the overlay that suits the device for [intent] (IX-17): the surface
/// `FormFactor.overlayFor` picks, with [builder]'s content, and completes with
/// the value that pops it, or with null when it is dismissed.
///
/// A TV gets a panel, or the whole screen for a browse surface. Elsewhere a
/// browse surface is a sheet while the window's shortest side is under 600 dp
/// and a dialog from there. Any other intent is a sheet on a phone or in a
/// compact window; otherwise a form or a picker is a dialog, a detail is a side
/// sheet and a menu is a popover.
///
/// [title] names the sheet, the dialog, the side sheet and the TV panel, and
/// they draw it, with [subtitle] right under it (Ruling 3C-23). A popover draws
/// neither, and the title names it for a screen reader all the same (1C Ruling
/// 125); a full screen has none. [initialFocus] is the node that takes focus
/// when the overlay opens. A popover opens under the control that has focus,
/// or else under the control [context] belongs to. It is as wide as a menu,
/// `NfSizes.menuWidth`, or [popoverWidth] when that is given: `menuWidthWide`
/// for rows with a line under their label.
///
/// [end] is a control at the end of the heading that always stands, as the close
/// button of a window does (`showNfWindow`). A sheet, a dialog, a TV panel and a
/// full screen have a place for it, so it is for a form or a picker. A full
/// screen that has one draws the title too.
///
/// [dismissible] and [scrollable] go to the presenter, whichever it is (1C
/// Ruling 153): with [dismissible] false a tap on the scrim, or a drag, closes
/// nothing, and Back and Esc still close it; with [scrollable] false the
/// surface gives the content a bounded box and the content brings its own
/// scroll view, such as a lazy list. See `NfOverlayRoute` for how every overlay
/// closes and what it does with focus.
Future<T?> showNfAdaptive<T>(
  BuildContext context, {
  required OverlayIntent intent,
  required WidgetBuilder builder,
  String? title,
  String? subtitle,
  Widget? end,
  FocusNode? initialFocus,
  double? popoverWidth,
  bool dismissible = true,
  bool scrollable = true,
}) => switch (FormFactor.of(context).overlayFor(intent)) {
  OverlayKind.bottomSheet => showNfSheet<T>(
    context,
    builder: builder,
    title: title,
    subtitle: subtitle,
    end: end,
    initialFocus: initialFocus,
    dismissible: dismissible,
    scrollable: scrollable,
  ),
  OverlayKind.popover => showNfPopover<T>(
    context,
    builder: builder,
    width: popoverWidth,
    title: title,
    initialFocus: initialFocus,
    dismissible: dismissible,
    scrollable: scrollable,
  ),
  OverlayKind.dialog560 => showNfDialog<T>(
    context,
    builder: builder,
    title: title,
    subtitle: subtitle,
    end: end,
    initialFocus: initialFocus,
    dismissible: dismissible,
    scrollable: scrollable,
  ),
  OverlayKind.sideSheet400 => showNfSideSheet<T>(
    context,
    builder: builder,
    title: title,
    subtitle: subtitle,
    initialFocus: initialFocus,
    dismissible: dismissible,
    scrollable: scrollable,
  ),
  OverlayKind.tvPanel720 => showNfTvPanel<T>(
    context,
    builder: builder,
    title: title,
    subtitle: subtitle,
    end: end,
    initialFocus: initialFocus,
    dismissible: dismissible,
    scrollable: scrollable,
  ),
  OverlayKind.fullScreen => showNfFullScreen<T>(
    context,
    builder: builder,
    title: end == null ? null : title,
    end: end,
    initialFocus: initialFocus,
    dismissible: dismissible,
    scrollable: scrollable,
  ),
};
