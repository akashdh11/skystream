import 'dart:ui' show CheckedState;

import 'package:flutter/widgets.dart';

import '../../tokens/nf_tokens.dart' show NfContext;
import '../icons/nf_icons.dart' show NfIcons;
import '../interaction/nf_interactive.dart'
    show NfInteractionKind, NfInteractive;

/// The key of the box that paints the disc or the ring, which the kit's test
/// probes read (`surfaceColor`, `surfaceBorder`).
const ValueKey<String> _surfaceKey = ValueKey<String>('nf.surface');

/// What an [NfCheck] shows.
enum NfCheckValue {
  /// Not ticked: a ring.
  off,

  /// Ticked: the accent with a check.
  on,

  /// Partly ticked, a show some of whose episodes are: the accent with a dash.
  mixed,
}

/// The round check in front of a row while several are being picked
/// (CARD-13): `NfSizes.roundCheck` across, 24 dp and 18 on a TV.
///
/// It is a picture and no control: the row it stands in takes the press and
/// says its state to a screen reader, which hears nothing of the check.
class NfCheck extends StatelessWidget {
  /// A check that shows [value].
  const NfCheck({super.key, required this.value, this.onWhite = false});

  /// What it shows.
  final NfCheckValue value;

  /// Whether it stands on the white of a row that a remote is on, where the
  /// accent can't be told from the row: it is black there.
  final bool onWhite;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final sizes = tokens.sizes, colors = tokens.colors;
    final glyph = switch (value) {
      NfCheckValue.off => null,
      NfCheckValue.on => NfIcons.check,
      NfCheckValue.mixed => NfIcons.dash,
    };
    return SizedBox.square(
      dimension: sizes.roundCheck,
      child: DecoratedBox(
        key: _surfaceKey,
        decoration: glyph == null
            ? BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: onWhite ? colors.onWhite3 : colors.text3,
                  width: sizes.roundCheckRing,
                ),
              )
            : BoxDecoration(
                shape: BoxShape.circle,
                color: onWhite ? colors.onWhite1 : colors.accent,
              ),
        child: glyph == null
            ? null
            : Icon(
                glyph,
                size: sizes.roundCheckGlyph,
                color: onWhite ? colors.text1 : colors.surface1,
              ),
      ),
    );
  }
}

/// A sentence with a tick before it, for something a person agrees to in a form
/// (`NfForm`): the whole line takes the press.
///
/// It is for what counts once the form is taken. What counts at once is a
/// switch, `NfRow.toggle`.
///
/// The [label] is in the body style and wraps, with the tick at its first line.
/// The line is as high as a menu's row at the least. On a TV it fills white with
/// the focus, and never grows. A screen reader hears a check box.
class NfCheckRow extends StatelessWidget {
  /// A tick that says [label] and is on or not, by [value].
  const NfCheckRow({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.autofocus = false,
    this.stopId,
    this.order,
  });

  /// What is agreed to.
  final String label;

  /// Whether it is ticked.
  final bool value;

  /// Called with the other value at a press.
  final ValueChanged<bool> onChanged;

  /// Whether it takes the focus when it first builds.
  final bool autofocus;

  /// The id of its `FocusStop`, or null to register none.
  final String? stopId;

  /// The stop's place in its group.
  final int? order;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final sizes = tokens.sizes, spacing = tokens.spacing;
    final style = tokens.typography.body;
    // The tick stands in the middle of the first line, however large the text.
    final line =
        MediaQuery.textScalerOf(context).scale(style.fontSize!) *
        (style.height ?? 1);
    final lower = (line - sizes.roundCheck) / 2;
    final corners = BorderRadius.all(Radius.circular(tokens.radii.card));
    return NfInteractive(
      kind: NfInteractionKind.row,
      onTap: () => onChanged(!value),
      autofocus: autofocus,
      stopId: stopId,
      order: order,
      checked: value ? CheckedState.isTrue : CheckedState.isFalse,
      shape: RoundedRectangleBorder(borderRadius: corners),
      builder: (context, state) {
        final lit = state.tvFocus;
        return DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: corners,
            color: lit ? state.tvFill(tokens.colors) : null,
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: sizes.menuRow),
            child: Padding(
              padding: EdgeInsetsDirectional.symmetric(
                horizontal: spacing.s8,
                vertical: spacing.s8,
              ),
              // One line stands in the middle of the row, which is higher than it.
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                heightFactor: 1,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: EdgeInsetsDirectional.only(
                        top: lower > 0 ? lower : 0,
                      ),
                      child: NfCheck(
                        value: value ? NfCheckValue.on : NfCheckValue.off,
                        onWhite: lit,
                      ),
                    ),
                    SizedBox(width: spacing.s12),
                    Expanded(
                      child: Padding(
                        padding: EdgeInsetsDirectional.only(
                          top: lower < 0 ? -lower : 0,
                        ),
                        child: Text(
                          label,
                          style: style.copyWith(
                            color: lit
                                ? state.tvContent(tokens.colors)
                                : tokens.colors.text1,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
