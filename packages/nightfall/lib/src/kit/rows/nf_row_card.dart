import 'dart:ui' show Radius;

import 'package:flutter/painting.dart'
    show
        BorderDirectional,
        BorderRadius,
        BorderSide,
        BoxDecoration,
        EdgeInsetsDirectional;
import 'package:flutter/widgets.dart'
    show
        BuildContext,
        ColoredBox,
        Column,
        CrossAxisAlignment,
        DecoratedBox,
        Key,
        MainAxisSize,
        Padding,
        SizedBox,
        StatelessWidget,
        Widget;

import '../../tokens/nf_sizes.dart' show NfSizes;
import '../../tokens/nf_tokens.dart' show NfContext;
import 'nf_row_frame.dart' show NfRowFrame;

/// The part of its group's card that a row draws, off a TV, with the row in it
/// and the line that parts it from the next one: what a settings row (`NfRow`)
/// and an extension's row (`NfExtensionRow`) share, so that either may lie in
/// one card with the other.
///
/// Its corners, its sides and its line follow [opens] and [closes], and the
/// widgets are the same ones at each, so a row whose place changes, as when a
/// row under it comes or goes, keeps its focus and its state.
///
/// In a card that the page draws round all of its rows ([frame]) it is the line
/// alone, or nothing.
///
/// Internal to the kit: the barrel does not export it, but for [NfRowFrame].
class NfRowCard extends StatelessWidget {
  /// The part of a card round [child].
  const NfRowCard({
    super.key,
    this.fillKey,
    this.frame = NfRowFrame.group,
    required this.opens,
    required this.closes,
    required this.textStart,
    required this.child,
  });

  /// The key of the box that paints the card.
  final Key? fillKey;

  /// Whose card it is.
  final NfRowFrame frame;

  /// Whether this is the card's top.
  final bool opens;

  /// Whether this is the card's bottom, which has no line under it.
  final bool closes;

  /// How far the row's text starts from the row's edge, which the line under it
  /// starts after.
  final double textStart;

  /// The row.
  final Widget child;

  /// How far the rows lie inside the outer edge of their card.
  static double rimOf(NfSizes sizes) => sizes.hairline + sizes.groupPadding;

  /// How much higher than its row a part of a card is.
  static double heightOf(
    NfSizes sizes, {
    required bool opens,
    required bool closes,
    NfRowFrame frame = NfRowFrame.group,
  }) => switch (frame) {
    NfRowFrame.group =>
      (opens ? rimOf(sizes) : 0) + (closes ? rimOf(sizes) : sizes.hairline),
    NfRowFrame.line => closes ? 0 : sizes.hairline,
    NfRowFrame.none => 0,
  };

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final colors = tokens.colors;
    final sizes = tokens.sizes;
    final inner = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        child,
        if (!closes && frame != NfRowFrame.none)
          Padding(
            padding: EdgeInsetsDirectional.only(
              start: textStart + sizes.rowDividerInset,
              end: sizes.rowDividerInset,
            ),
            child: SizedBox(
              height: sizes.hairline,
              child: ColoredBox(color: colors.rowDivider),
            ),
          ),
      ],
    );
    if (frame != NfRowFrame.group) return inner;
    final edge = BorderSide(color: colors.hairline, width: sizes.hairline);
    final corner = Radius.circular(tokens.radii.group);
    final rim = rimOf(sizes);
    return DecoratedBox(
      key: fillKey,
      decoration: BoxDecoration(
        color: colors.surface1,
        border: BorderDirectional(
          top: opens ? edge : BorderSide.none,
          start: edge,
          end: edge,
          bottom: closes ? edge : BorderSide.none,
        ),
        // Null in the middle, and not zero: Flutter draws a border whose sides
        // differ on a round box or on one with no radius, and asserts on zero.
        borderRadius: opens || closes
            ? BorderRadius.vertical(
                top: opens ? corner : Radius.zero,
                bottom: closes ? corner : Radius.zero,
              )
            : null,
      ),
      child: Padding(
        padding: EdgeInsetsDirectional.only(
          start: rim,
          top: opens ? rim : 0,
          end: rim,
          bottom: closes ? rim : 0,
        ),
        child: inner,
      ),
    );
  }
}
