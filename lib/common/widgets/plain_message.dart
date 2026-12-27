import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart' show NfAction, NfEmptyState;

/// A plain screen's message in place of what it shows otherwise (plan 2J): an
/// empty state ([NfEmptyState]), centred in the room it has, which scrolls
/// where that room is shorter than it, as the tab placeholders' does. Search's
/// messages and the title page's states show through it, so a change to it
/// reaches both (the final review's M4).
///
/// [padding] is the room round it: clear of the chrome and the system's bars,
/// as its screen keeps clear of them.
///
/// On a TV the empty state gives its primary first focus, unless the screen
/// names that stop itself with an `InitialFocus` of its own and passes
/// [claimFocus] false, as Search does for its states (plan 3G, Ruling 3G-17).
class PlainMessage extends StatelessWidget {
  const PlainMessage({
    super.key,
    required this.icon,
    required this.title,
    required this.padding,
    this.body,
    this.primary,
    this.secondary,
    this.error = false,
    this.claimFocus = true,
  });

  /// The empty state's icon.
  final IconData icon;

  /// What it says first.
  final String title;

  /// The room round it.
  final EdgeInsetsDirectional padding;

  /// A line or two under [title], or null for none.
  final String? body;

  /// Its main action, or null for none.
  final NfAction? primary;

  /// The other one, or null for none.
  final NfAction? secondary;

  /// Whether it says something went wrong.
  final bool error;

  /// Whether the empty state claims a TV's first focus for its primary
  /// (`NfEmptyState.claimFocus`).
  final bool claimFocus;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => SingleChildScrollView(
      padding: padding,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minHeight: constraints.hasBoundedHeight
              ? math.max(0.0, constraints.maxHeight - padding.vertical)
              : 0.0,
        ),
        child: Center(
          child: NfEmptyState(
            icon: icon,
            title: title,
            body: body,
            primary: primary,
            secondary: secondary,
            error: error,
            claimFocus: claimFocus,
          ),
        ),
      ),
    ),
  );
}
