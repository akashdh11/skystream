import 'package:flutter/widgets.dart'
    show BuildContext, InheritedWidget, TextScaler;

import '../../adaptive/adaptive_types.dart' show DeviceClass;
import '../../tokens/nf_tokens.dart' show NfTokens;
import '../../tokens/nf_type.dart' show scaledLineHeight;

/// How many lines a card's title may take: 2, as "Harry Potter and the Deathly
/// Hallows" and its like are told apart by their ends. A TV keeps one, for its
/// rows.
int nfCardTitleLines(NfTokens tokens) =>
    tokens.device == DeviceClass.tv ? 1 : 2;

/// How high the captions of a card of [captionLines] are at the most, at the text
/// scale [scaler]: its title's lines ([nfCardTitleLines]) and with two caption
/// lines the subtitle's, each in whole dp (`scaledLineHeight`). A row of cards is
/// as high as this under its art, whatever their titles say, so that all its
/// cards have one height and nothing in it is measured.
double nfCaptionsHeight(NfTokens tokens, TextScaler scaler, int captionLines) {
  final type = tokens.typography;
  return nfCardTitleLines(tokens) * scaledLineHeight(scaler, type.label) +
      (captionLines == 2 ? scaledLineHeight(scaler, type.caption) : 0);
}

/// How many caption lines the cards below it draw (Ruling 3C-34): 2, the title
/// and the subtitle's line, which a pointer gives to the hover line, or 1, the
/// title alone. Off a TV the title's own is two high ([nfCardTitleLines]).
///
/// A row of cards sets it, since it is the row that is as high as its cards'
/// lines: `NfRail` puts every card it builds under one of its `captionLines`,
/// and the poster grid every cell. A row builds the caller's card and can pass
/// it nothing, so a card asks here instead ([of]). With none above, a card
/// draws two lines.
///
/// Internal to the kit: the barrel does not export it.
class NfCaptionLines extends InheritedWidget {
  /// Cards below [child] draw [lines] caption lines: 1 or 2.
  const NfCaptionLines({super.key, required this.lines, required super.child})
    : assert(lines == 1 || lines == 2, 'a card draws one caption line or two');

  /// How many caption lines the cards below draw: 1 or 2.
  final int lines;

  /// How many caption lines a card at [context] draws: the [lines] of the
  /// nearest scope above it, which it then depends on, or 2 with none.
  static int of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<NfCaptionLines>()?.lines ?? 2;

  @override
  bool updateShouldNotify(NfCaptionLines oldWidget) => lines != oldWidget.lines;
}
