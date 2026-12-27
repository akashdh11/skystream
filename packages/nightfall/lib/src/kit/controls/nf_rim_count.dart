import 'dart:math' as math;
import 'dart:ui' show Clip, Color, Offset, Size, TextDirection;

import 'package:flutter/painting.dart'
    show BorderRadius, BoxDecoration, EdgeInsetsDirectional;
import 'package:flutter/rendering.dart'
    show BoxConstraints, SingleChildLayoutDelegate;
import 'package:flutter/widgets.dart'
    show
        BuildContext,
        CustomSingleChildLayout,
        DecoratedBox,
        Directionality,
        ExcludeSemantics,
        MediaQuery,
        Padding,
        Stack,
        StackFit,
        StatelessWidget,
        Widget;

import '../../tokens/nf_tokens.dart' show NfContext;
import 'nf_count_badge.dart' show NfCountBadge;

/// A round button, [disc], with a count on its rim, halfway between the top and
/// the end: a disc's (`NfIconButton.count`), and an action's of a page's pill
/// (`NfPagePill`), which draws no disc of its own.
///
/// It is as large as its host, and the count hangs over its edge. The count is
/// cut out of whatever it lies on in [cutOut], 2 dp round it.
///
/// Internal to the kit: the barrel does not export it.
class NfRimCount extends StatelessWidget {
  /// [disc] with [count] on its rim.
  const NfRimCount({
    super.key,
    required this.count,
    required this.cutOut,
    this.onWhite = false,
    this.said = true,
    this.grows = 1.3,
    required this.disc,
  });

  /// What is counted, 0 or more.
  final int count;

  /// The colour that the count lies on, or null for none.
  final Color? cutOut;

  /// Whether the disc is the white one of a TV's focus.
  final bool onWhite;

  /// Whether a screen reader reads the digits. A button that is named by words of
  /// its own says the count with them.
  final bool said;

  /// How many times as large as at 100 % the count grows with the text, at the most.
  /// The disc and its glyph keep their size, and a larger count would hide the glyph.
  final double grows;

  /// The button.
  final Widget disc;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final room = tokens.sizes.badgeDotCutOut;
    return Stack(
      clipBehavior: Clip.none,
      fit: StackFit.expand,
      children: [
        disc,
        CustomSingleChildLayout(
          delegate: _OnTheRim(Directionality.of(context)),
          child: ExcludeSemantics(
            excluding: !said,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: cutOut,
                borderRadius: BorderRadius.circular(tokens.radii.badge + room),
              ),
              child: Padding(
                padding: EdgeInsetsDirectional.all(room),
                child: MediaQuery.withClampedTextScaling(
                  maxScaleFactor: grows,
                  child: NfCountBadge(count: count, onWhite: onWhite),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Lays a disc's badge out at its own size, with its middle on the edge of the
/// disc, halfway between the top and the end.
class _OnTheRim extends SingleChildLayoutDelegate {
  const _OnTheRim(this.direction);

  /// Which way the end lies.
  final TextDirection direction;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      const BoxConstraints();

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final reach = size.width / 2 * math.sqrt1_2;
    final middle = size.center(
      Offset(direction == TextDirection.ltr ? reach : -reach, -reach),
    );
    return middle - childSize.center(Offset.zero);
  }

  @override
  bool shouldRelayout(_OnTheRim oldDelegate) =>
      direction != oldDelegate.direction;
}
