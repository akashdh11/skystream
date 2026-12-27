import 'package:flutter/foundation.dart' show internal;
import 'package:flutter/widgets.dart';

import '../adaptive/adaptive_types.dart' show OverlayKind;
import '../tokens/nf_tokens.dart' show NfContext;
import 'nf_overlay_route.dart';

/// All of [padding] but its top, over which the title stands.
EdgeInsetsDirectional _toEdges(EdgeInsetsDirectional padding) =>
    padding.copyWith(top: 0);

// What every presenter takes, besides its content:
//
// - `initialFocus`, the node that takes focus when the overlay opens;
// - `dismissible`: whether a tap on the scrim, and a drag on a sheet or a side
//   sheet, close the overlay. Back and Esc always do;
// - `scrollable`: whether the surface holds the content in a scroll view of its
//   own, so a content taller than the room scrolls inside it. With false, the
//   surface gives the content a bounded box, with the same padding and the same
//   room for focus round its edges, and builds no scroll view: the content
//   brings its own, such as a lazy list of a thousand rows, which a scroll view
//   of the surface's would have to build whole (1C Ruling 153).
//
// A sheet, a dialog, a TV panel and a full screen take one more:
//
// - `end`: a control at the end of the heading that always stands, as the close
//   button of a window (`showNfWindow`) does. It is no part of the content.
//
// A sheet, a side sheet and a TV panel take another:
//
// - `toSides`: whether the content has the surface's whole width, and goes on to
//   its lower edge. It keeps clear of the sides itself then, by the surface's own
//   padding, which the title keeps to as ever, and below by that and by what
//   `MediaQuery.paddingOf` says: for a list that a finger takes hold of at the very
//   edge and that scrolls out there, and a row of chips that does.
//
// See [NfOverlayRoute] for how every overlay closes and what it does with
// focus.

/// Opens the bottom sheet of a phone (FB-SHEET) with [builder]'s content under
/// [title] and [subtitle], and completes with the value that pops it, or null
/// when it is dismissed.
///
/// [initialFocus] is the node that takes focus when it opens. A tap on the scrim
/// and a drag down close it unless [dismissible] is false; Back and Esc always
/// do. With [scrollable] false the content brings its own scroll view, and the
/// sheet is as tall as the room lets it be. With [toSides] the content has the
/// sheet's whole room, and keeps clear of `NfSizes.sheetPadding` itself. See
/// [NfOverlayRoute].
Future<T?> showNfSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  String? title,
  String? subtitle,
  Widget? end,
  FocusNode? initialFocus,
  bool dismissible = true,
  bool scrollable = true,
  bool toSides = false,
}) => NfOverlayRoute.open<T>(
  context,
  NfOverlayRoute<T>(
    kind: OverlayKind.bottomSheet,
    builder: builder,
    title: title,
    subtitle: subtitle,
    end: end,
    initialFocus: initialFocus,
    dismissible: dismissible,
    scrollable: scrollable,
    bleed: toSides ? _toEdges(context.nf.sizes.sheetPadding) : null,
  ),
);

/// Opens the dialog (FB-DIALOG) with [builder]'s content under [title] and
/// [subtitle], and completes with the value that pops it, or null when it is
/// dismissed.
///
/// [width] and [padding] are the dialog's own, 560 and 28 with 24 at the bottom,
/// unless they are given: a card as small as a decision alert has
/// `NfSizes.alertWidth` and `alertPadding`, as `confirmNf` does.
///
/// [initialFocus] is the node that takes focus when it opens. A tap on the scrim
/// closes it unless [dismissible] is false; Back and Esc always do. With
/// [scrollable] false the content brings its own scroll view, and the dialog is
/// as tall as the room lets it be. See [NfOverlayRoute].
Future<T?> showNfDialog<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  String? title,
  String? subtitle,
  Widget? end,
  double? width,
  EdgeInsetsGeometry? padding,
  FocusNode? initialFocus,
  bool dismissible = true,
  bool scrollable = true,
}) => NfOverlayRoute.open<T>(
  context,
  NfOverlayRoute<T>(
    kind: OverlayKind.dialog560,
    builder: builder,
    title: title,
    subtitle: subtitle,
    end: end,
    width: width,
    padding: padding,
    initialFocus: initialFocus,
    dismissible: dismissible,
    scrollable: scrollable,
  ),
);

/// Opens the side sheet of a tablet or a desktop (EXT-SIDESHEET) with
/// [builder]'s content under [title] and [subtitle], and completes with the
/// value that pops it, or null when it is dismissed.
///
/// [width] is `NfSizes.sideSheetWidth`, 400, unless it is given.
///
/// [initialFocus] is the node that takes focus when it opens. A tap on the scrim
/// and a drag toward the end edge close it unless [dismissible] is false; Back
/// and Esc always do. With [scrollable] false the content brings its own scroll
/// view. With [toSides] the content has the sheet's whole room, and keeps clear
/// of `NfSizes.sidePanelPadding` itself. See [NfOverlayRoute].
Future<T?> showNfSideSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  String? title,
  String? subtitle,
  double? width,
  FocusNode? initialFocus,
  bool dismissible = true,
  bool scrollable = true,
  bool toSides = false,
}) => NfOverlayRoute.open<T>(
  context,
  NfOverlayRoute<T>(
    kind: OverlayKind.sideSheet400,
    builder: builder,
    title: title,
    subtitle: subtitle,
    width: width,
    initialFocus: initialFocus,
    dismissible: dismissible,
    scrollable: scrollable,
    bleed: toSides ? _toEdges(context.nf.sizes.sidePanelPadding) : null,
  ),
);

/// Opens the side panel of a TV (FB-SIDE-PANEL) with [builder]'s content under
/// [title] and [subtitle], and completes with the value that pops it, or null
/// when it is dismissed.
///
/// [initialFocus] is the node that takes focus when it opens, else its first
/// stop does. Back closes it, and the arrows never do (TVN-41); a tap on the
/// scrim, from an air mouse, closes it unless [dismissible] is false. With
/// [scrollable] false the content brings its own scroll view, such as a lazy
/// list of providers. With [toSides] the content has the panel's whole room,
/// and keeps clear of `NfSizes.tvPanelPadding` itself. See [NfOverlayRoute].
Future<T?> showNfTvPanel<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  String? title,
  String? subtitle,
  Widget? end,
  FocusNode? initialFocus,
  bool dismissible = true,
  bool scrollable = true,
  bool toSides = false,
}) => NfOverlayRoute.open<T>(
  context,
  NfOverlayRoute<T>(
    kind: OverlayKind.tvPanel720,
    builder: builder,
    title: title,
    subtitle: subtitle,
    end: end,
    initialFocus: initialFocus,
    dismissible: dismissible,
    scrollable: scrollable,
    bleed: toSides ? _toEdges(context.nf.sizes.tvPanelPadding) : null,
  ),
);

/// Opens a popover (KC-MENUS) with [builder]'s content, [width] wide, and
/// completes with the value that pops it, or null when it is dismissed.
///
/// [width] is `NfSizes.menuWidth`, 248, unless it is given.
///
/// ## Where it opens
///
/// The first of these that there is (1C Ruling 150), in the window's
/// coordinates, wherever the navigator sits in the window:
/// 1. [at], a point, for a pointer: the popover's start corner is there;
/// 2. [anchor], a box, for a button that opens it: the popover is under the
///    box, its start edge on the box's;
/// 3. the control that has focus, for a key or a screen reader, as a card's
///    Menu key or OK held asks: under its box, when it is on the page
///    [context] is on;
/// 4. the box [context] is drawn in.
///
/// Under a box the popover goes above it where there is no room below it, and
/// at a point it flips to the other side of the point where it would leave the
/// window. It is kept inside the window less its safe area and 12 dp.
///
/// [title] names the popover for a screen reader, which announces it as the name
/// of the route; it is never drawn. [initialFocus] is the node that takes focus
/// when it opens. A tap anywhere else closes it unless [dismissible] is false.
/// With [scrollable] false the content brings its own scroll view. See
/// [NfOverlayRoute].
Future<T?> showNfPopover<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  Offset? at,
  Rect? anchor,
  double? width,
  String? title,
  FocusNode? initialFocus,
  bool dismissible = true,
  bool scrollable = true,
}) => NfOverlayRoute.open<T>(
  context,
  NfOverlayRoute<T>(
    kind: OverlayKind.popover,
    builder: builder,
    title: title,
    initialFocus: initialFocus,
    dismissible: dismissible,
    scrollable: scrollable,
    anchor: at,
    anchorRect: at == null ? popoverAnchorOf(context, anchor) : null,
    width: width,
  ),
);

/// Opens a surface over the whole window (the TV's extension windows) with
/// [builder]'s content, and completes with the value that pops it, or null when
/// it is dismissed.
///
/// It has nothing of its own over the content, unless it is given a [title], or
/// a control for the [end] of the line along the top (`NfFullScreenSurface`).
///
/// The page below stops painting once it is up. [initialFocus] is the node that
/// takes focus when it opens. Back and Esc close it.
///
/// A full screen gives its content the whole window, a bounded box, and builds
/// no scroll view of its own whatever [scrollable] says: what fills a window
/// brings its own. [dismissible] is for the barrier, which a full screen hides.
/// They are here so that every presenter takes the same options
/// (`showNfAdaptive` passes them on). See [NfOverlayRoute].
Future<T?> showNfFullScreen<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  String? title,
  Widget? end,
  FocusNode? initialFocus,
  bool dismissible = true,
  bool scrollable = true,
}) => NfOverlayRoute.open<T>(
  context,
  NfOverlayRoute<T>(
    kind: OverlayKind.fullScreen,
    builder: builder,
    title: title,
    end: end,
    initialFocus: initialFocus,
    dismissible: dismissible,
    scrollable: scrollable,
  ),
);

/// The box that a popover opened from [context] with no point opens at: [anchor]
/// when it is given, else the box of the control that has focus, else the one
/// [context] is drawn in (1C Ruling 150; see [showNfPopover]).
///
/// Internal to the kit: the barrel does not export it. It is for a presenter
/// that needs the route of its popover, as `showNfPicker` does.
@internal
Rect? popoverAnchorOf(BuildContext context, Rect? anchor) =>
    anchor ?? _focusedOnPageOf(context) ?? _boxOf(context);

/// The box [context] is drawn in, in the window's coordinates; null when that
/// box is not on screen, or [context] draws no box (a sliver, say).
Rect? _boxOf(BuildContext context) {
  final box = context.findRenderObject();
  if (box is! RenderBox || !box.attached || !box.hasSize) return null;
  return box.localToGlobal(Offset.zero) & box.size;
}

/// The box of the control that has focus, in the window's coordinates, when it
/// is on the page [context] is on: the control that a key or a screen reader
/// asked from. Null when nothing has focus but a scope, whose box is a whole
/// page, when the control is on another page, or when its box is not laid out.
///
/// A page is a focus scope: the control is on [context]'s page when the scope
/// round [context] is round the control too. It is read from the focus tree,
/// so [context] comes to depend on nothing: a presenter is called from a
/// callback, and a route of its own would rebuild the screen as it opens.
Rect? _focusedOnPageOf(BuildContext context) {
  final node = FocusManager.instance.primaryFocus;
  if (node == null || node is FocusScopeNode) return null;
  final near = Focus.maybeOf(context, scopeOk: true, createDependency: false);
  final page = near is FocusScopeNode ? near : near?.enclosingScope;
  if (page == null || !node.ancestors.contains(page)) return null;
  final box = node.context?.findRenderObject();
  if (box is! RenderBox || !box.attached || !box.hasSize) return null;
  return node.rect;
}
