import 'package:flutter/painting.dart'
    show BorderDirectional, BorderSide, BoxDecoration, EdgeInsetsDirectional;
import 'package:flutter/widgets.dart'
    show
        BuildContext,
        Column,
        CrossAxisAlignment,
        DecoratedBox,
        Expanded,
        FontWeight,
        MainAxisSize,
        MediaQuery,
        MergeSemantics,
        Padding,
        Row,
        SizedBox,
        StatelessWidget,
        Text,
        Widget;

import '../../adaptive/adaptive_types.dart' show DeviceClass;
import '../../tokens/nf_tokens.dart' show NfContext;
import '../../tokens/nf_units.dart' show tvPx;

/// One line of an [NfFactList]: "Version" and "3.2.0".
typedef NfLabelledFact = ({String label, String value});

/// What is known about a thing, one fact under the other (EXT-DETAIL, Facts):
/// its label at the start, its value beside that, and a hairline below.
///
/// The labels have a column of their own, 112 dp wide (90 on a TV), that grows
/// with the text. From 150 % text a value stands under its label, or it would
/// have no room left. Both wrap and neither is ever cut.
///
/// A screen reader hears a label and its value in one go. The list draws and
/// does nothing else: no stop, no tap. A line of facts under a title is
/// `NfFactsRow`.
class NfFactList extends StatelessWidget {
  /// A list of [facts], in their order.
  const NfFactList(this.facts, {super.key});

  /// What the list says. It is a parameter because the kit holds no strings.
  final List<NfLabelledFact> facts;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final colors = tokens.colors;
    final tv = tokens.device == DeviceClass.tv;
    final scaler = MediaQuery.textScalerOf(context);
    final under = tokens.typography.isLarge(scaler);
    final style = tokens.typography.label;
    final size = style.fontSize!;
    final width = (tv ? tvPx(180) : 112.0) * scaler.scale(size) / size;
    final across = tv ? tvPx(18) : 12.0;
    final apart = tv ? tvPx(10) : 7.0;
    Widget fact(NfLabelledFact fact) {
      final label = Text(
        fact.label,
        style: style.copyWith(
          fontWeight: FontWeight.w400,
          color: tv ? colors.tvCaption : colors.text3,
        ),
      );
      final value = Text(
        fact.value,
        style: style.copyWith(fontWeight: FontWeight.w500, color: colors.text1),
      );
      return MergeSemantics(
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: BorderDirectional(
              bottom: BorderSide(
                color: colors.hairline,
                width: tokens.sizes.hairline,
              ),
            ),
          ),
          child: Padding(
            padding: EdgeInsetsDirectional.symmetric(vertical: apart),
            child: under
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [label, value],
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: across,
                    children: [
                      SizedBox(width: width, child: label),
                      Expanded(child: value),
                    ],
                  ),
          ),
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [for (final entry in facts) fact(entry)],
    );
  }
}
