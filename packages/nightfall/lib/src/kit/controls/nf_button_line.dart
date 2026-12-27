import 'dart:math' as math;

import 'package:flutter/foundation.dart' show VoidCallback, immutable;
import 'package:flutter/widgets.dart'
    show
        BuildContext,
        FocusNode,
        IconData,
        MainAxisSize,
        Row,
        SizedBox,
        StatelessWidget,
        ValueKey,
        Widget;

import '../../input/input_modality.dart' show InputModality;
import '../../tokens/nf_tokens.dart' show NfContext;
import 'nf_button.dart' show NfButton, NfButtonStyle;
import 'nf_icon_button.dart' show NfIconButton, NfIconButtonStyle;

/// What stands in an [NfButtonLine]: [child], how wide it is drawn, and how far
/// its box reaches past that at each side.
@immutable
class NfLineButton {
  /// A [child] that is drawn [width] wide in a box [reach] wider at each side.
  const NfLineButton(this.child, {required this.width, this.reach = 0});

  /// The M button of an action: a disc with [icon], named [label], or where
  /// [showLabel] says so a pill with both. A pill of a [style] other than
  /// tonal has no fill, as a text button. [dangerFill] is the disc's, as
  /// `NfIconButton.dangerFill`: a pill's fill is red with [danger] alone.
  /// [busy] is either's. [focusNode] is the disc's own, or null for one it makes
  /// itself.
  factory NfLineButton.action(
    BuildContext context, {
    required IconData icon,
    required String label,
    required VoidCallback? onPressed,
    FocusNode? focusNode,
    required String stopId,
    int? order,
    NfIconButtonStyle style = NfIconButtonStyle.tonal,
    bool danger = false,
    bool dangerFill = false,
    bool showLabel = false,
    bool focusableWhenOff = false,
    bool busy = false,
  }) {
    final key = ValueKey<String>(stopId);
    if (showLabel) {
      final pill = style == NfIconButtonStyle.tonal
          ? NfButtonStyle.tonal
          : NfButtonStyle.text;
      return NfLineButton(
        NfButton(
          key: key,
          label: label,
          icon: icon,
          onPressed: onPressed,
          style: pill,
          danger: danger,
          focusableWhenOff: focusableWhenOff,
          busy: busy,
          stopId: stopId,
          order: order,
        ),
        width: NfButton.widthOf(context, label, style: pill, icon: true),
      );
    }
    final sizes = context.nf.sizes;
    return NfLineButton(
      NfIconButton(
        key: key,
        icon: icon,
        tooltip: label,
        onPressed: onPressed,
        style: style,
        danger: danger,
        dangerFill: dangerFill,
        busy: busy,
        focusNode: focusNode,
        stopId: stopId,
        order: order,
      ),
      width: sizes.buttonM,
      // A TV has no tap target.
      reach: math.max(0, sizes.touchTarget - sizes.buttonM) / 2,
    );
  }

  /// What stands in the line.
  final Widget child;

  /// How wide it is drawn.
  final double width;

  /// How far its box reaches past that at each side, for a finger.
  final double reach;
}

/// The M buttons at the end of a media row or a toolbar, side by side: 8 dp
/// between what is drawn of two, which lets the 48 dp boxes of two discs touch
/// and never overlap, and on a TV `NfSpacing.tvControlGap`, 12 dp.
///
/// The host takes the first's and the last's [NfLineButton.reach] back from
/// what it leaves beside the line, so the discs' edges lie where it wants them.
///
/// Internal to the kit: the barrel does not export it.
class NfButtonLine extends StatelessWidget {
  /// [buttons], from the start to the end.
  const NfButtonLine(this.buttons, {super.key});

  /// What stands in the line.
  final List<NfLineButton> buttons;

  /// The gap between what is drawn of two buttons.
  static double gapOf(BuildContext context) =>
      InputModality.televisionOf(context)
      ? context.nf.spacing.tvControlGap
      : context.nf.spacing.s8;

  /// The least part of the line they share that a labelled button leaves the
  /// row's text.
  static const double _textShare = 2 / 5;

  /// Whether buttons drawn [buttons] wide, with their labels, fit a line [line]
  /// wide: beside a row's text, [gap] from it, where that keeps its part, or
  /// [alone] under it.
  static bool labelsFit(
    double buttons, {
    required double line,
    required double gap,
    bool alone = false,
  }) => buttons + (alone ? 0 : gap + _textShare * line) <= line;

  /// How wide [buttons] are drawn, from the first's edge to the last's.
  static double widthOf(BuildContext context, List<NfLineButton> buttons) =>
      buttons.fold(
        math.max(0, buttons.length - 1) * gapOf(context),
        (sum, button) => sum + button.width,
      );

  @override
  Widget build(BuildContext context) {
    final gap = gapOf(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (i, button) in buttons.indexed) ...[
          if (i > 0)
            if (gap - buttons[i - 1].reach - button.reach case final room
                when room > 0)
              SizedBox(width: room),
          button.child,
        ],
      ],
    );
  }
}
