import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';

/// One `{count, plural, …}` of a text: its placeholder and its forms by name
/// (`=0`, `=1`, `one`, `other`).
typedef _Plural = ({String placeholder, Map<String, String> forms});

/// Every plural of [text], those inside another one's forms too.
List<_Plural> _pluralsOf(String text) {
  final found = <_Plural>[];
  for (final head in RegExp(r'\{\s*(\w+)\s*,\s*plural\s*,').allMatches(text)) {
    final forms = <String, String>{};
    var at = head.end;
    while (true) {
      final name = RegExp(r'\s*(=?\w+)\s*\{').matchAsPrefix(text, at);
      if (name == null) break;
      var depth = 1;
      var end = name.end;
      while (depth > 0) {
        if (text[end] == '{') depth++;
        if (text[end] == '}') depth--;
        end++;
      }
      forms[name[1]!] = text.substring(name.end, end - 1);
      at = end;
    }
    found.add((placeholder: head[1]!, forms: forms));
  }
  return found;
}

/// Which numbers up to 200 each form stands for in [locale]: by the call the
/// generated code makes, where `=1` and `one` are the same.
Map<String, List<int>> _numbersOf(Iterable<String> forms, String locale) {
  String? given(String exact, String name) => forms.contains(exact)
      ? exact
      : forms.contains(name)
      ? name
      : null;
  final numbers = <String, List<int>>{};
  for (var n = 0; n <= 200; n++) {
    final form = Intl.pluralLogic<String>(
      n,
      locale: locale,
      zero: given('=0', 'zero'),
      one: given('=1', 'one'),
      two: given('=2', 'two'),
      few: given('few', 'few'),
      many: given('many', 'many'),
      other: 'other',
    );
    (numbers[form] ??= []).add(n);
  }
  return numbers;
}

void main() {
  final languages = {
    for (final file in Directory('lib/l10n').listSync().whereType<File>())
      if (RegExp(r'app_(\w+)\.arb$').firstMatch(file.path) case final name?)
        name[1]!: jsonDecode(file.readAsStringSync()) as Map<String, Object?>,
  };

  test('the forms are read, and "one" is not only 1', () {
    expect(languages, hasLength(greaterThan(40)));
    final (:placeholder, :forms) = _pluralsOf(
      '{a}, {n, plural, =1{1 x} other{{n} {b}}} · {c}',
    ).single;
    expect(placeholder, 'n');
    expect(forms, {'=1': '1 x', 'other': '{n} {b}'});
    expect(_numbersOf(['=1', 'other'], 'en')['=1'], [1]);
    expect(_numbersOf(['=1', 'other'], 'hi')['=1'], [0, 1]);
    expect(_numbersOf(['one', 'few', 'other'], 'ru')['one'], contains(21));
  });

  // `=1` is generated as the language's own "one", which is 0 and 1 in Hindi
  // and 1, 21, 31 … in Russian: "1 серия" for a series of 21 episodes. A form
  // for 0 and 1 that writes no figure ("Nouveau dépôt") may stay: what counts
  // nothing isn't said.
  //
  // What a language hasn't translated is said in English, but by the language's
  // own rule: "1 seeder" for 21 of them in Russian. So the English texts count
  // for every language that lacks them. There only a false figure is looked for:
  // the player's "The only source would not play" is left to its lane.
  test('a form that stands for several numbers shows which one it is', () {
    final figure = RegExp(r'\p{Nd}', unicode: true);
    final wrong = [
      for (final MapEntry(key: locale, value: own) in languages.entries)
        for (final MapEntry(:key, :value) in {
          ...languages['en']!,
          ...own,
        }.entries)
          if (!key.startsWith('@') && value is String)
            for (final (:placeholder, :forms) in _pluralsOf(value))
              if (forms['other']!.contains('{$placeholder}'))
                for (final MapEntry(key: form, value: numbers) in _numbersOf(
                  forms.keys,
                  locale,
                ).entries)
                  if (forms[form]! case final text
                      when !text.contains('{$placeholder}') &&
                          numbers.length > 1 &&
                          (figure.hasMatch(text) ||
                              numbers.last > 1 && own.containsKey(key)))
                    'app_$locale.arb $key: "$text" is also what '
                        '${numbers.firstWhere((n) => n != 1)} reads',
    ];
    expect(wrong, isEmpty, reason: wrong.join('\n'));
  });
}
