/// The viewer's keyboard, for what mpv doesn't tell of it.
abstract interface class ViewerKeyboard {
  /// Whether the key that types [accent] is a dead one in the layout in use: it
  /// types nothing yet, and the next letter gets the accent.
  bool isDead(String accent);

  /// All that the key which has just gone down types, where that is more than
  /// [character], the one mpv tells. Null for any other key.
  String? wholeText(String character);

  /// What a US keyboard types with the key that types [text] in the layout in
  /// use: `f` for the Russian `а`. Null where nobody knows.
  String? usKeyOf(String text);
}

/// The layouts this package knows by itself. Linux has no one place that tells
/// the one in use, so that of the system's language counts first.
///
/// A language's other layouts, such as Bangladesh's own, Tamil 99 and the
/// phonetic ones, aren't known: with them a letter may be taken for the key
/// that has it in the usual layout.
final class KnownLayouts implements ViewerKeyboard {
  /// [locale] is the system's, such as `mk_MK.UTF-8`.
  KnownLayouts(String locale) {
    final own = _letters[RegExp('^[a-z]+').stringMatch(locale)];
    final withShift = _usKeys.toUpperCase();
    for (final rows in [?own, ..._letters.values]) {
      _add(rows.first, _usKeys);
      if (rows.length > 1) _add(rows.last, withShift);
      _add(rows.first.toUpperCase(), withShift);
    }
    // India's other scripts have the same places (InScript), and Unicode's
    // blocks for them have the same order, from Bengali to Malayalam.
    final [plain, shifted] = _letters['hi']!;
    for (var block = 0x80; block <= 0x400; block += 0x80) {
      String moved(String letters) => String.fromCharCodes([
        for (final letter in letters.codeUnits) letter + block,
      ]);
      _add(moved(plain), _usKeys);
      _add(moved(shifted), withShift);
    }
  }

  final _keys = <String, String>{};

  void _add(String letters, String keys) {
    for (final (i, letter) in letters.split('').indexed) {
      if (letter != ' ') {
        _keys.putIfAbsent(_pairs[letter] ?? letter, () => keys[i]);
      }
    }
  }

  /// mpv leaves accents to the system there.
  @override
  bool isDead(String accent) => false;

  @override
  String? wholeText(String character) => _pairs[character];

  @override
  String? usKeyOf(String text) => _keys[text];

  /// Arabic layouts have one character for two letters that share a key. Other
  /// programs type the two, as X11's compose table says.
  static const _pairs = {
    '\uFEFB': '\u0644\u0627',
    '\uFEF7': '\u0644\u0623',
    '\uFEF9': '\u0644\u0625',
    '\uFEF5': '\u0644\u0622',
  };
}

const _usKeys = 'abcdefghijklmnopqrstuvwxyz[]=';

/// The letters other layouts have on [_usKeys], key by key, from the default
/// layout of each language in xkeyboard-config 2.44. A second row is for Shift,
/// where that types more than the capitals of the first. A space: no letter of
/// its own. A letter that two layouts have elsewhere is where the first has it.
const _letters = {
  'ru': ['фисвуапршолдьтщзйкыегмцчняхъ '],
  'uk': ['фисвуапршолдьтщзйкіегмцчняхї '],
  'be': ['фісвуапршолдьтўзйкыегмцчнях  '],
  'bg': ['ьфъаеожгстнвпхдз ияшкэуйщюц  ', 'ѝ               ы            '],
  'mk': ['абцдефгхијклмнопљрстувњџѕзшѓ '],
  'sr': ['абцдефгхијклмнопљрстувњџзжшђ '],
  'el': ['αβψδεφγηιξκλμνοπ ρστθωςχυζ   '],
  'he': [
    '\u05E9\u05E0\u05D1\u05D2\u05E7\u05DB\u05E2\u05D9\u05DF\u05D7\u05DC'
        '\u05DA\u05E6\u05DE\u05DD\u05E4 \u05E8\u05D3\u05D0\u05D5\u05D4'
        ' \u05E1\u05D8\u05D6   ',
  ],
  'ar': [
    '\u0634\uFEFB\u0624\u064A\u062B\u0628\u0644\u0627\u0647\u062A\u0646'
        '\u0645\u0629\u0649\u062E\u062D\u0636\u0642\u0633\u0641\u0639\u0631'
        '\u0635\u0621\u063A\u0626\u062C\u062F ',
    '\u0650\uFEF5  \u064F \uFEF7\u0623 \u0640 '
        '  \u0622  \u064E\u064C\u064D\uFEF9  '
        '\u064B\u0652\u0625    ',
  ],
  'fa': [
    '\u0634\u0630\u0632\u06CC\u062B\u0628\u0644\u0627\u0647\u062A\u0646'
        '\u0645\u067E\u062F\u062E\u062D\u0636\u0642\u0633\u0641\u0639\u0631'
        '\u0635\u0637\u063A\u0638\u062C\u0686 ',
    '\u0624 \u0698\u064A\u064D\u0625\u0623\u0622\u0651\u0629 '
        ' \u0621\u0654  \u0652\u064B\u0626\u064F\u064E\u0670'
        '\u064C\u0653\u0650\u0643   ',
  ],
  'ur': [
    '\u0627\u0628\u0686\u062F\u0639\u0641\u06AF\u062D\u06CC\u062C\u06A9'
        '\u0644\u0645\u0646\u06C1\u067E\u0642\u0631\u0633\u062A\u0621\u0637'
        '\u0648\u0634\u06D2\u0632   ',
    '\u0622 \u062B\u0688\u0670\u0651\u063A\u06BE\u0650\u0636\u062E'
        '\u0654\u0658\u06BA\u06C3\u064F\u0652\u0691\u0635\u0679\u0626\u0638'
        '\u0624\u0698\u064E\u0630   ',
  ],
  'hi': [
    '\u094B\u0935\u092E\u094D\u093E\u093F\u0941\u092A\u0917\u0930\u0915'
        '\u0924\u0938\u0932\u0926\u091C\u094C\u0940\u0947\u0942\u0939\u0928'
        '\u0948\u0902\u092C\u0946\u0921\u093C\u0943',
    '\u0913\u0934\u0923\u0905\u0906\u0907\u0909\u092B\u0918\u0931\u0916'
        '\u0925\u0936\u0933\u0927\u091D\u0914\u0908\u090F\u090A\u0919\u0929'
        '\u0910\u0901\u092D\u090E\u0922\u091E\u090B',
  ],
};
