// What tool/texts.dart writes, against gen-l10n's own classes: the app loads the
// one, and the other is right by definition.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show Locale;

import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/common/l10n/app_texts.dart';
import 'package:skystream/common/l10n/fill_text.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';
import 'package:skystream/l10n/generated/every_text.dart';
import 'package:skystream/l10n/generated/loaded_localizations.dart';

import '../../tool/src/texts.dart';

/// What is counted. Between them they meet every plural rule of the languages.
const _amounts = [0, 1, 2, 3, 5, 6, 10, 11, 21, 100, 1000000];

/// A name that would break a text if it were taken for a part of it, and that
/// says at which [place] it belongs.
String _nameAt(String place) => 'It\'s "{count}", {0} \$name\nand \\n $place';

/// The words that a `select` over [place] knows, in any language.
Set<String> _wordsFor(String place, String name, Iterable<Object?> texts) => {
  for (final text in texts)
    if (text is String)
      for (final select in RegExp(
        '\\{\\s*$place\\s*,\\s*select\\s*,',
      ).allMatches(text))
        ..._casesFrom(text, select.end),
};

/// The names of the cases of a `select` whose cases begin at [at] in [text].
Iterable<String> _casesFrom(String text, int at) sync* {
  var depth = 0;
  final word = StringBuffer();
  for (var i = at; i < text.length; i++) {
    switch (text[i]) {
      case '{':
        if (depth++ == 0) {
          yield word.toString().trim();
          word.clear();
        }
      case '}':
        if (--depth < 0) return;
      case final sign when depth == 0:
        word.write(sign);
    }
  }
}

/// Every way to fill places that take [values], one after another.
Iterable<List<Object>> _fillings(List<List<Object>> values) => values.isEmpty
    ? [const []]
    : [
        for (final first in values.first)
          for (final rest in _fillings(values.sublist(1))) [first, ...rest],
      ];

void main() {
  final arbs = readArbs();
  final english = arbs['en']!;
  final names = [
    for (final name in english.keys)
      if (!name.startsWith('@')) name,
  ];

  test('what is committed is what the arb files say now', () {
    const how = 'run `flutter gen-l10n`, then `dart tool/texts.dart`';
    final made = makeTexts(arbs);
    for (final MapEntry(key: path, value: text) in made.entries) {
      // Said without the texts, which are long.
      expect(
        File(path).existsSync() && File(path).readAsStringSync() == text,
        isTrue,
        reason: '$path is old: $how',
      );
    }
    expect(
      {
        for (final file in Directory('$kTextsFolder/texts').listSync())
          file.path.replaceAll(r'\', '/'),
      },
      {
        for (final path in made.keys)
          if (path.endsWith('.json')) path,
      },
      reason: how,
    );
  });

  test('each language is there, by the name it gives itself', () {
    expect(everyText.keys, names);
    expect(names, hasLength(kTextCount));
    expect({
      for (final locale in AppLocalizations.supportedLocales) '$locale',
    }, kLanguageNames.keys.toSet());
    for (final locale in AppLocalizations.supportedLocales) {
      expect(
        languageNameIn(locale),
        lookupAppLocalizations(locale).languageName,
      );
    }
    expect(textsIn(const Locale('en')), isA<AppLocalizationsEn>());
  });

  group("every text is gen-l10n's:", () {
    final places = placesOf(english);
    final fillings = {
      for (final MapEntry(key: name, value: declared) in places.entries)
        name: _fillings([
          for (final MapEntry(key: place, value: type) in declared.entries)
            switch (type) {
              'int' || 'num' => _amounts,
              'Object' => [7, _nameAt(place)],
              _ => switch (_wordsFor(place, name, [
                for (final arb in arbs.values) arb[name],
              ])) {
                final words when words.isEmpty => [_nameAt(place)],
                final words => [...words, 'nobody knows it'],
              },
            },
        ]).toList(),
    };

    for (final locale in AppLocalizations.supportedLocales) {
      test('$locale', () {
        final theirs = lookupAppLocalizations(locale);
        final ours = textsIn(locale);
        if (locale != const Locale('en')) {
          expect(ours, isA<LoadedLocalizations>());
        }
        expect(ours.localeName, theirs.localeName);
        var compared = 0;
        for (final name in names) {
          final say = everyText[name]!;
          for (final places in fillings[name] ?? const [<Object>[]]) {
            final text = say(ours, places);
            if (text != say(theirs, places)) {
              fail('$name with $places: "$text", not "${say(theirs, places)}"');
            }
            compared++;
          }
        }
        expect(compared, greaterThan(6000));
      });
    }
  });

  group('of made-up texts,', () {
    const declared = {
      'placeholders': {
        'count': {'type': 'int', 'format': 'decimalPattern'},
        'who': {'type': 'String'},
      },
    };

    /// What the file of [language] says for the one text of [arbs].
    String say(
      Map<String, String?> texts,
      String language, [
      List<Object> places = const [5, 'Ann'],
    ]) {
      final files = makeTexts({
        for (final MapEntry(key: name, value: text) in texts.entries)
          name: {
            '@@locale': name,
            'text': ?text,
            if (name == 'en') ...{'languageName': 'English', '@text': declared},
          },
      });
      // The text, and before it the language's name.
      final file = jsonDecode(files['$kTextsFolder/texts/$language.json']!);
      return fillText((file as List)[0] as Object, places, language);
    }

    test('one that is missing is that of the language it is a variant of, and '
        'else English, by the rules of its own', () {
      const texts = {
        'en': '{count, plural, one{one} few{few} other{{count} of {who}}}',
        'pt': '{count, plural, other{pt {count}}}',
        'pt_BR': null,
        'ru': null,
        'hi': null,
      };
      expect(say(texts, 'pt_BR', [1234567, 'Ann']), 'pt 1.234.567');
      // Russian counts 3 as a few, which English never does.
      expect(say(texts, 'ru', [3, 'Ann']), 'few');
      expect(say(texts, 'ru', [21, 'Ann']), 'one');
      expect(say(texts, 'hi', [1234567, 'Ann']), '12,34,567 of Ann');
    });

    test('the later of two amounts that are one counts, and a quote is a '
        'quote', () {
      expect(
        say(
          {'en': 'x', 'de': "{count, plural, =1{'a'} one{'b'} other{o}}"},
          'de',
          [1, 'Ann'],
        ),
        "'b'",
      );
    });

    test('what the app could not fill is refused by name', () {
      const wrong = {
        '{who': 'no ,',
        'a } b': 'closes nothing',
        '{when}': 'not declared',
        '{who, date, short}': 'no such form: date',
        '{count, plural, one{a}}': 'no "other"',
        '{who, select, a{b}}': 'no "other"',
        '{who, plural, other{a}}': 'no number',
        '{count, plural, =7{a} other{b}}': 'no such amount: =7',
        '{count, plural, offset:1 other{b}}': 'no such amount: offset',
        '{who, select, a{b} a{c} other{d}}': 'a twice',
        '{count, plural, other{a}': 'no name',
        '{}': 'no name',
      };
      for (final MapEntry(key: text, value: why) in wrong.entries) {
        expect(
          () => say({'en': 'x', 'de': text}, 'de'),
          throwsA(
            isA<TextRefused>().having(
              (it) => '$it',
              'message',
              allOf(startsWith('app_de.arb, text: '), contains(why)),
            ),
          ),
          reason: text,
        );
      }
    });

    test('a kind of place that it does not know is refused', () {
      for (final how in const [
        {'type': 'DateTime', 'format': 'yMd'},
        {'type': 'double'},
        {'type': 'int', 'format': 'compact'},
        {
          'type': 'int',
          'format': 'decimalPattern',
          'optionalParameters': <String, Object?>{},
        },
        <String, Object?>{},
      ]) {
        expect(
          () => makeTexts({
            'en': {
              'languageName': 'English',
              'text': '{it}',
              '@text': {
                'placeholders': {'it': how},
              },
            },
          }),
          throwsA(isA<TextRefused>()),
          reason: '$how',
        );
      }
    });
  });
}
