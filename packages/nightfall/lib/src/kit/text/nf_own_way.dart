import 'dart:ui' show TextAlign, TextDirection;

import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter/widgets.dart' show BuildContext, Directionality;

/// The marks that set a part of a text apart, LRI, RLI and FSI, and the one that
/// ends such a part, PDI.
const int _lri = 0x2066, _rli = 0x2067, _fsi = 0x2068, _pdi = 0x2069;

/// What gives a text its direction: a letter, or LRM, RLM or ALM, which count as
/// one. Digits, signs and emoji give none.
const String _letters = r'[\p{L}\u200E\u200F\u061C]';

/// Where those lie that go from right to left: Hebrew, Arabic, Syriac, Thaana,
/// N'Ko and what Unicode has after them, their presentation forms, and the old
/// and small scripts of its second plane.
const String _rightToLeftPlaces =
    r'[\u0590-\u08FF\u200F\uFB1D-\uFDFF\uFE70-\uFEFF'
    r'\u{10800}-\u{10FFF}\u{1E800}-\u{1EFFF}]';

/// What a name without marks has none of: marks that set a part of it apart, and
/// the end of a line.
const String _parts = r'[\u202A-\u202E\u2066-\u2069\n\v\f\r\u0085\u2028\u2029]';

final RegExp _letter = RegExp(_letters, unicode: true);
final RegExp _rightToLeft = RegExp(_rightToLeftPlaces, unicode: true);

/// What keeps a name without marks as it is in a page from right to left, and in
/// one from left to right: a letter that goes the page's way, or [_parts].
final RegExp _staysInRtl = RegExp(
  '(?=$_rightToLeftPlaces)$_letters|$_parts',
  unicode: true,
);
final RegExp _staysInLtr = RegExp(
  '(?!$_rightToLeftPlaces)$_letters|$_parts',
  unicode: true,
);

/// How a name is set that goes the other way than its page, so that it is cut at
/// its own end: an English name in Arabic is "A long name of…", and not
/// "…ong name of a film".
///
/// The text engine cuts a line at the end of its paragraph, which is the left in
/// a page from right to left, and there an English name begins. So the paragraph
/// takes the direction of the name, and stays at the start of the page:
///
/// ```dart
/// final way = NfOwnWay.of(context, name);
/// Text(name, textDirection: way.textDirection, textAlign: way.textAlign)
/// ```
///
/// [NfOwnWay.of] is for any text, a caption or a message, which may be several
/// parts in the order of the page. It turns a name that comes in marks alone: one
/// that begins with FSI and ends with the PDI of that, as the app wraps what the
/// page's language did not write.
///
/// [NfOwnWay.ofName] is for a title. It turns a text without marks too, where all
/// its letters go the other way than the page. A sentence of the app has letters
/// of the page's own language, and so stays.
///
/// Two names in one text, a text that goes on past the marks, one of several lines
/// and one with no letter stay as they are in both. For those, and for a name that
/// goes the page's way, both values are null, and the `Text` is what it is without
/// them.
///
/// Where a text is measured before it is drawn, the measure takes the same
/// direction ([directionOf]).
@immutable
final class NfOwnWay {
  const NfOwnWay._(this.textDirection, this.textAlign);

  /// How [text] is set in the page that [context] is in.
  factory NfOwnWay.of(BuildContext context, String text) =>
      switch (_directionOf(text)) {
        null => _asThePage,
        final own => NfOwnWay._from(own, Directionality.of(context)),
      };

  /// How [text] is set in a [page] that isn't a widget.
  factory NfOwnWay.on(TextDirection page, String text) =>
      NfOwnWay._from(_directionOf(text), page);

  /// How [text], a title, is set in the page that [context] is in.
  factory NfOwnWay.ofName(BuildContext context, String text) =>
      NfOwnWay.onName(Directionality.of(context), text);

  /// How [text], a title, is set in a [page] that isn't a widget.
  factory NfOwnWay.onName(TextDirection page, String text) =>
      NfOwnWay._from(_directionOfName(text, page), page);

  factory NfOwnWay._from(TextDirection? own, TextDirection page) =>
      own == null || own == page ? _asThePage : NfOwnWay._(own, TextAlign.end);

  /// The direction [text] is measured in, in the page that [context] is in,
  /// before it is drawn as [NfOwnWay.of] says, or [NfOwnWay.ofName] where it
  /// [isName].
  static TextDirection directionOf(
    BuildContext context,
    String text, {
    bool isName = false,
  }) {
    final page = Directionality.of(context);
    return (isName ? _directionOfName(text, page) : _directionOf(text)) ?? page;
  }

  static const NfOwnWay _asThePage = NfOwnWay._(null, null);

  /// The direction of the paragraph, the name's own, or null for the page's.
  final TextDirection? textDirection;

  /// The side the paragraph stands at, or null for the one it has. The end of a
  /// turned paragraph is the start of its page, so this goes with
  /// [textDirection] and never without it. A text in the middle of its room takes
  /// [textDirection] alone, and stays there.
  final TextAlign? textAlign;

  /// The direction of the title [text] in a [page], or null where it is the page's
  /// or none. Cards ask for it while a list moves, so a text without marks costs
  /// two searches at the most, and one where it begins in the page's own letters.
  static TextDirection? _directionOfName(String text, TextDirection page) {
    if (text.isEmpty) return null;
    if (text.codeUnitAt(0) == _fsi) return _directionOf(text);
    final (stays, other) = switch (page) {
      TextDirection.rtl => (_staysInRtl, TextDirection.ltr),
      TextDirection.ltr => (_staysInLtr, TextDirection.rtl),
    };
    return !stays.hasMatch(text) && _letter.hasMatch(text) ? other : null;
  }

  /// The direction of the one name that [text] is, or null where it is none: that
  /// of its first letter, as the text engine reads it after FSI. A part in marks
  /// of its own gives none.
  static TextDirection? _directionOf(String text) {
    // Most texts have no marks, and a card on a TV is built in every frame of a
    // fade.
    if (text.isEmpty || text.codeUnitAt(0) != _fsi) return null;
    TextDirection? own;
    var open = 0, read = 0;
    for (final rune in text.runes) {
      read += rune > 0xFFFF ? 2 : 1;
      switch (rune) {
        case _lri || _rli || _fsi:
          open++;
        case _pdi:
          open--;
          if (open == 0) return read == text.length ? own : null;
        // The end of a line ends every mark before it.
        case 0x0A || 0x0D || 0x85 || 0x2029:
          return null;
        case _ when own == null && open == 1:
          final sign = String.fromCharCode(rune);
          if (!_letter.hasMatch(sign)) continue;
          own = _rightToLeft.hasMatch(sign)
              ? TextDirection.rtl
              : TextDirection.ltr;
      }
    }
    return null;
  }
}
