import 'package:flutter/painting.dart'
    show TextOverflow, TextScaler, TextSpan, TextStyle;
import 'package:flutter/rendering.dart' show BoxConstraints;
import 'package:flutter/widgets.dart'
    show BuildContext, ConstrainedBox, Key, Text, Widget;

import '../../tokens/nf_type.dart' show lineStrut;
import 'nf_letters_feet.dart' show NfLettersFeet;
import 'nf_own_way.dart' show NfOwnWay;

/// [text] on [lines] lines at most, each [line] high, cut with an ellipsis: a
/// line of a row whose height is known before it is built, a media row's or an
/// extension's. [scaler] sets it smaller than the page does. A name alone is cut at
/// its own end ([NfOwnWay]), a title without marks too, which [isName]. Where a title
/// has more after it, as an extension's version, [name] is the title, and the line goes
/// its way.
///
/// Internal to the kit: the barrel does not export it.
Widget nfCutText(
  BuildContext context,
  TextSpan text,
  TextStyle style, {
  Key? key,
  required double line,
  int lines = 1,
  TextScaler? scaler,
  bool isName = false,
  String? name,
}) {
  final said = name ?? text.toPlainText();
  final way = isName || name != null
      ? NfOwnWay.ofName(context, said)
      : NfOwnWay.of(context, said);
  return ConstrainedBox(
    key: key,
    // One line fills its box, as a card's caption does, whatever the text engine
    // makes of it. Two may be one.
    constraints: BoxConstraints(
      minHeight: lines == 1 ? line : 0,
      maxHeight: lines * line,
    ),
    child: NfLettersFeet(
      child: Text.rich(
        text,
        textDirection: way.textDirection,
        textAlign: way.textAlign,
        style: style,
        strutStyle: lineStrut(style),
        textScaler: scaler,
        maxLines: lines,
        softWrap: lines > 1,
        overflow: TextOverflow.ellipsis,
      ),
    ),
  );
}
