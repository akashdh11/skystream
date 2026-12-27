import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/src/osd_host/mpv_keys.dart';
import 'package:sky_player_mpv/src/osd_host/viewer_keyboard.dart';

/// The player's shortcuts that are one character.
const _keys = [
  MpvKeys.fullscreen,
  MpvKeys.mute,
  MpvKeys.next,
  MpvKeys.previous,
  MpvKeys.subtitleTrack,
  MpvKeys.audioTrack,
  MpvKeys.subtitleEarlier,
  MpvKeys.subtitleLater,
  MpvKeys.audioEarlier,
  MpvKeys.audioLater,
  MpvKeys.frameStep,
  MpvKeys.showTime,
  MpvKeys.slower,
  MpvKeys.faster,
  MpvKeys.normalSpeed,
];

/// What other layouts type with [_keys], key by key, without Shift and with it.
/// From the Windows layouts in Unicode's CLDR; Urdu's and those of India below
/// Hindi's from xkeyboard-config. A space: no letter of their own, or one that
/// the layout has on two keys.
const _layouts = {
  'ru': ['аьтзмипролуехъ ', 'АЬТЗМИПРОЛУЕХЪ '],
  'uk': ['аьтзмипролуехї ', 'АЬТЗМИПРОЛУЕХЇ '],
  'be': ['аьтзміпролуех  ', 'АЬТЗМІПРОЛУЕХ  '],
  'bg': ['опхзэфжгтнешц  ', 'ОПХЗЭФЖГТНЕШЦ  '],
  'mk': ['фмнпвбгхјкетшѓ ', 'ФМНПВБГХЈКЕТШЃ '],
  'sr': ['фмнпвбгхјкетшђ ', 'ФМНПВБГХЈКЕТШЂ '],
  'el': ['φμνπωβγηξκετ   ', 'ΦΜΝΠΩΒΓΗΞΚΕΤ   '],
  'he': [
    '\u05DB\u05E6\u05DE\u05E4\u05D4\u05E0\u05E2\u05D9\u05D7\u05DC\u05E7\u05D0'
        '   ',
  ],
  // The key B types two characters there, and X11 has one that stands for both.
  'ar': [
    '\u0628\u0629\u0649\u062D\u0631\uFEFB\u0644\u0627\u062A\u0646\u062B\u0641'
        '\u062C\u062F ',
    '  \u0622  \uFEF5\uFEF7\u0623\u0640 \u064F\uFEF9   ',
  ],
  'fa': [
    '\u0628\u067E\u062F\u062D\u0631\u0630\u0644\u0627\u062A\u0646\u062B\u0641'
        '\u062C\u0686 ',
    '\u0625\u0621\u0654 \u0670 \u0623\u0622\u0629 \u064D\u064F   ',
  ],
  'ur': [
    '\u0641\u0645\u0646\u067E\u0637\u0628\u06AF\u062D\u062C\u06A9\u0639\u062A'
        '   ',
    '\u0651\u0658\u06BA\u064F\u0638 \u063A\u06BE\u0636\u062E\u0670\u0679   ',
  ],
  'hi': [
    '\u093F\u0938\u0932\u091C\u0928\u0935\u0941\u092A\u0930\u0915\u093E\u0942'
        '\u0921\u093C\u0943',
    '\u0907\u0936\u0933\u091D\u0929\u0934\u0909\u092B\u0931\u0916\u0906\u090A'
        '\u0922\u091E\u090B',
  ],
  'bn': [
    '\u09BF\u09B8\u09B2\u099C\u09A8 \u09C1\u09AA\u09B0\u0995\u09BE\u09C2'
        '\u09A1\u09BC ',
    '\u0987\u09B6 \u099D  \u0989\u09AB \u0996\u0986\u098A'
        '\u09A2\u099E ',
  ],
  'pa': [
    '\u0A3F\u0A38\u0A32\u0A1C\u0A28\u0A35\u0A41\u0A2A\u0A30\u0A15\u0A3E\u0A42'
        '\u0A21\u0A3C ',
    '\u0A07\u0A36\u0A33\u0A1D  \u0A09\u0A2B \u0A16\u0A06\u0A0A'
        '\u0A22\u0A1E ',
  ],
  'gu': [
    '\u0ABF\u0AB8\u0AB2\u0A9C\u0AA8\u0AB5\u0AC1\u0AAA\u0AB0\u0A95\u0ABE\u0AC2'
        '\u0AA1\u0ABC ',
    '\u0A87\u0AB6\u0AB3\u0A9D  \u0A89\u0AAB \u0A96\u0A86\u0A8A'
        '\u0AA2\u0A9E ',
  ],
  'ta': [
    '\u0BBF\u0BB8\u0BB2\u0B9C\u0BA8\u0BB5\u0BC1\u0BAA\u0BB0\u0B95\u0BBE\u0BC2'
        '   ',
    '\u0B87\u0BB6\u0BB3 \u0BA9\u0BB4\u0B89 \u0BB1 \u0B86\u0B8A'
        '   ',
  ],
  'te': [
    '\u0C3F\u0C38\u0C32\u0C1C\u0C28\u0C35\u0C41\u0C2A\u0C30\u0C15\u0C3E\u0C42'
        '\u0C21 \u0C43',
    '\u0C07\u0C36\u0C33\u0C1D  \u0C09\u0C2B\u0C31\u0C16\u0C06\u0C0A'
        '\u0C22 \u0C0B',
  ],
  'kn': [
    '\u0CBF\u0CB8\u0CB2\u0C9C\u0CA8\u0CB5\u0CC1\u0CAA\u0CB0\u0C95\u0CBE\u0CC2'
        '\u0CA1\u0CBC\u0CC3',
    '\u0C87\u0CB6\u0CB3\u0C9D \u0CB4\u0C89\u0CAB\u0CB1\u0C96\u0C86\u0C8A'
        '\u0CA2\u0C9E\u0C8B',
  ],
  'ml': [
    '\u0D3F\u0D38\u0D32\u0D1C\u0D28\u0D35\u0D41\u0D2A\u0D30\u0D15\u0D3E\u0D42'
        '\u0D21 \u0D43',
    '\u0D07\u0D36\u0D33\u0D1D \u0D34\u0D09\u0D2B\u0D31\u0D16\u0D06\u0D0A'
        '\u0D22\u0D1E\u0D0B',
  ],
};

/// Expects the letters of [language] on their own keys.
void _expectPlaces(KnownLayouts keyboard, String language) {
  for (final (row, letters) in _layouts[language]!.indexed) {
    expect(letters, hasLength(_keys.length));
    for (final (i, letter) in letters.split('').indexed) {
      if (letter == ' ') continue;
      expect(
        keyboard.usKeyOf(keyboard.wholeText(letter) ?? letter),
        row == 0 ? _keys[i] : _keys[i].toUpperCase(),
        reason: '$language: U+${letter.codeUnitAt(0).toRadixString(16)}',
      );
    }
  }
}

void main() {
  for (final language in _layouts.keys) {
    test("on a system in $language that language's letters are on their own "
        'keys', () {
      _expectPlaces(KnownLayouts('${language}_XX.UTF-8'), language);
    });
  }

  test('on any other system the layouts most people use count first', () {
    for (final locale in ['en_US.UTF-8', 'C', '', 'POSIX', 'ru']) {
      final keyboard = KnownLayouts(locale);
      for (final language in ['ru', 'uk', 'el', 'he', 'ar', 'hi']) {
        _expectPlaces(keyboard, language);
      }
      // Letters that only the others have: Macedonian, Bulgarian, Persian.
      expect(keyboard.usKeyOf('љ'), 'q');
      expect(keyboard.usKeyOf('ѝ'), 'A');
      expect(keyboard.usKeyOf('\u0686'), ']');
    }
  });

  test("the scripts of India need no system in their language", () {
    final keyboard = KnownLayouts('en_IN.UTF-8');
    for (final language in ['hi', 'bn', 'pa', 'gu', 'ta', 'te', 'kn', 'ml']) {
      _expectPlaces(keyboard, language);
    }
  });

  test('a Greek capital sigma is the S, the final one the W', () {
    final keyboard = KnownLayouts('el_GR.UTF-8');
    expect(keyboard.usKeyOf('σ'), 's');
    expect(keyboard.usKeyOf('Σ'), 'S');
    expect(keyboard.usKeyOf('ς'), 'w');
  });

  test('what is on no list has no key', () {
    final keyboard = KnownLayouts('ru_RU.UTF-8');
    for (final text in ['a', 'é', '1', ' ', '', '日', 'SPACE', 'аб']) {
      expect(keyboard.usKeyOf(text), isNull, reason: text);
    }
  });

  test('an Arabic character for two letters types the two', () {
    final keyboard = KnownLayouts('ar_EG.UTF-8');
    expect(keyboard.wholeText('\uFEFB'), '\u0644\u0627');
    expect(keyboard.wholeText('\uFEF7'), '\u0644\u0623');
    expect(keyboard.wholeText('\uFEF9'), '\u0644\u0625');
    expect(keyboard.wholeText('\uFEF5'), '\u0644\u0622');
    expect(keyboard.wholeText('\u0627'), isNull);
  });

  test('accents are left to the system', () {
    expect(KnownLayouts('de_DE.UTF-8').isDead('´'), isFalse);
  });
}
