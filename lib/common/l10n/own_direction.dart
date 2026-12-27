import 'package:flutter/foundation.dart' show Unicode;
import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart' show Bidi;

/// [text] in the direction it is read in itself, that of its first letter,
/// where it has letters that go the other way than the page.
///
/// For what the page's language did not write: a file's name, its size, a
/// title. In a page that goes from right to left "18.4 GB" would stand there as
/// "GB 18.4", and "1080p+" as "+1080p". Android's own texts and the web's
/// `dir="auto"` do the same.
///
/// In a page that goes from right to left a text with most of its words in the
/// page's own letters goes with the page, though a name in Latin letters begins
/// it: "nimbus.example refuses to answer" in Arabic is read from the right.
String inOwnDirection(BuildContext context, String text) =>
    keptInOwnDirection(text, page: Directionality.of(context));

/// The same in a [page] that isn't a widget.
String keptInOwnDirection(String text, {required TextDirection page}) {
  final goesOtherWay = switch (page) {
    TextDirection.rtl => Bidi.hasAnyLtr(text),
    TextDirection.ltr => Bidi.hasAnyRtl(text),
  };
  if (!goesOtherWay) return text;
  final isThePagesOwn =
      page == TextDirection.rtl &&
      Bidi.startsWithLtr(text) &&
      Bidi.detectRtlDirectionality(text);
  // The first letter gives the direction, which this mark counts as.
  final first = isThePagesOwn ? Unicode.RLM : '';
  return '${Unicode.FSI}$first$text${Unicode.PDI}';
}

/// [text] with each of its lines in the direction it is read in itself, as
/// [inOwnDirection] has it, which ends where a line does.
String linesInOwnDirection(BuildContext context, String text) =>
    [for (final line in text.split('\n')) inOwnDirection(context, line)]
        .join('\n');
