import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// The room the navigation chrome takes from the page it sits over: the
/// chrome's footprint, published by the shell to the content under it.
///
/// A page that draws under the chrome keeps its own content clear of the
/// footprint with these insets: the bottom pill's room is at the bottom, a top
/// pill's at the top, and the TV rail's at the start. A pushed page has no
/// chrome, so its insets are zero. The footprint holds still while the page
/// scrolls.
///
/// Where the shell publishes it, it tells the focus engine of its top and
/// bottom as well, with the kit's `RevealInsets`, so a stop that focus moves
/// to is brought clear of the pill, and a page does nothing for that itself.
///
/// The insets are directional, so the rail's room is on the right in
/// right-to-left. They are the whole footprint the chrome takes, measured from
/// the window's edge, and so they include the system bar that the chrome floats
/// clear of: the bottom pill's bottom inset has the bottom safe inset under the
/// pill in it, and a top pill's top inset has the top padding above its header.
/// A page adds nothing of its own on an edge where it clears these insets, or
/// it would clear the bar twice. An edge with no chrome on it has no inset
/// here, and the page keeps clear of the system bar there by the view's
/// padding, as a pushed page does on every edge. At the sides, [sidesOf] gives
/// a page the larger of the two.
///
/// While the on-screen keyboard is up, the bottom pill is under it and the page
/// lies above it, so the bottom inset is only the part of the pill that the
/// keyboard leaves uncovered: the footprint less the keyboard's height, and
/// never less than 0. It shrinks as the keyboard rises.
///
/// A widget that reads the whole footprint ([of]) is rebuilt when any edge of
/// it changes. One that reads the sides alone ([sidesOf]) is rebuilt when the
/// start or the end changes, and when the view's padding does, and not as the
/// top or the bottom moves (Ruling 3F-81). So a keyboard rising over a
/// phone's page rebuilds the rails that take their inset from it in its first
/// frames alone, while it covers the bottom safe inset, which the shell's
/// body takes out of its bottom edge: 3 frames of the rise's 15, against 5
/// when the rails read the whole footprint (Ruling 3F-83).
class ShellInsets extends InheritedModel<_Aspect> {
  /// Publishes [insets] to [child] and everything under it.
  const ShellInsets({super.key, required this.insets, required super.child});

  /// The chrome's footprint.
  final EdgeInsetsDirectional insets;

  /// The footprint of the chrome over [context], or zero when no shell has
  /// published one above it. A widget that asks is rebuilt when it changes.
  static EdgeInsetsDirectional of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ShellInsets>()?.insets ??
      EdgeInsetsDirectional.zero;

  /// A page's room at its sides over [context]: at the start and at the end,
  /// the larger of the chrome's footprint there and the view's padding at
  /// that side, a cutout's or a system bar's. It has no top or bottom.
  ///
  /// The view's padding, not the media's (1E Ruling 31): a widget above the
  /// page may have taken the media's padding up. The sides are directional,
  /// as the footprint is, so the start is the view's left in left-to-right
  /// and its right in right-to-left.
  ///
  /// A page keeps its header, its rows and its states this far in from its
  /// sides, and its gutter past that. A rail takes them as its inset
  /// (`NfRail.inset`), so its view still runs the page's width and a card
  /// scrolled under the chrome is drawn on to the window's edge. Every page
  /// reads its sides here, and none works them out again (Task 3F-13c,
  /// Ruling 3F-79).
  ///
  /// It makes [context] depend on the footprint's start and end, and not its
  /// top or bottom, which a rising keyboard moves at each frame (Ruling
  /// 3F-81); on the view's padding; and on the text's direction.
  static EdgeInsetsDirectional sidesOf(BuildContext context) {
    final insets =
        InheritedModel.inheritFrom<ShellInsets>(
          context,
          aspect: _Aspect.sides,
        )?.insets ??
        EdgeInsetsDirectional.zero;
    final safe = MediaQuery.viewPaddingOf(context);
    final ltr = Directionality.of(context) == TextDirection.ltr;
    return EdgeInsetsDirectional.only(
      start: math.max(insets.start, ltr ? safe.left : safe.right),
      end: math.max(insets.end, ltr ? safe.right : safe.left),
    );
  }

  @override
  bool updateShouldNotify(ShellInsets oldWidget) => insets != oldWidget.insets;

  /// A reader of the sides is told of a change at the start or the end, and
  /// of none at the top or the bottom. The sides are the only aspect. The
  /// set is typed as `MediaQuery`'s is, so the private aspect stays out of
  /// the public API.
  @override
  bool updateShouldNotifyDependent(
    ShellInsets oldWidget,
    Set<Object> dependencies,
  ) =>
      insets.start != oldWidget.insets.start ||
      insets.end != oldWidget.insets.end;
}

/// What a reader of [ShellInsets] can depend on short of the whole footprint:
/// its sides, the start and the end ([ShellInsets.sidesOf]).
enum _Aspect { sides }
