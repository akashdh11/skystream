import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The languages that still lack texts, whose screens are partly in English.
/// Whoever adds a text and can't write it in a language puts that language here,
/// and it leaves the list when its last text is written.
const Set<String> _waiting = {};

/// The plural forms without which a whole number reads wrong. A form that isn't
/// named here may be missing where the words don't change: `other` stands in.
const Map<String, Set<String>> _forms = {
  'ar': {'two', 'few', 'many'},
  'ar_apc': {'two', 'few', 'many'},
  'be': {'few'},
  'cs': {'few'},
  'hr': {'few'},
  'pl': {'few'},
  'ro': {'few'},
  'ru': {'few'},
  'uk': {'few'},
};

/// Words that are the same in every language: a text of nothing else may be
/// the English one.
const Set<String> _names = {
  'AdGuard', 'AllDebrid', 'AniList', 'AnimeSkip', 'Canadian', 'Cloudflare', //
  'CloudStream', 'Debrid', 'Del', 'Discord', 'DNS', 'E', 'Enter', 'GB',
  'Google', 'ID', 'IMDb', 'IntroDB', 'KB', 'MB', 'Mullvad', 'MyAnimeList',
  'Nuvio', 'OK', 'OpenSubtitles', 'P', 'PiP', 'Quad', 'Real', 'S', 's',
  'SB', 'SDH', 'Shield', 'Simkl', 'SkyStream', 'Stremio', 'SubDL',
  'SubSource', 'Telegram', 'TMDB', 'TorBox', 'Trakt', 'Watch',
};

/// The texts whose English word a language uses as its own, one and many, as its
/// other texts do: "Nessun add-on", "Geen provider". They stay as in English.
const Map<String, Set<String>> _borrowed = {
  'titleFiller': {
    'az',
    'cs',
    'de',
    'el',
    'fr',
    'hr',
    'hu',
    'id',
    'it',
    'nl',
    'pl',
    'pt',
    'pt_BR',
    'ro',
    'sv',
    'tr',
    'vi',
  },
  'addonGeneric': {'el', 'fr', 'id', 'it', 'nl', 'ro', 'sv', 'vi'},
  'titleDetailAddon': {'el', 'fr', 'id', 'it', 'nl', 'ro', 'sv', 'vi'},
  'nuvioScraperCount': {'es', 'nl'},
  'extCountScrapers': {'es', 'nl'},
  'extCountProviders': {'nl'},
  'searchStatusProviders': {'nl'},
  'libraryNoticeCount': {'nl'},
  'playerSeeders': {'nl'},
  'seedsPeers': {'nl'},
  'githubProxy': {'hr', 'hu'},
  'sync': {'de'},
  'syncComputer': {'de', 'it', 'nl', 'ro'},
  'syncTablet': {
    'cs',
    'de',
    'el',
    'hr',
    'id',
    'it',
    'nl',
    'pl',
    'pt',
    'pt_BR',
    'tr',
  },
  'syncTv': {
    'es',
    'fr',
    'hr',
    'id',
    'it',
    'ko',
    'lv',
    'pt',
    'pt_BR',
    'tr',
    'vi',
  },
};

/// A plural or a select: its placeholder and its forms by name.
typedef _Choice = ({String name, bool isPlural, Map<String, _Text> forms});

/// A text taken apart: the placeholders and choices of its own level, and the
/// words between them.
final class _Text {
  _Text(this.names, this.choices, this.words);

  final Set<String> names;
  final List<_Choice> choices;
  final String words;

  Set<String> get allNames => {
    ...names,
    for (final choice in choices) ...{
      choice.name,
      for (final form in choice.forms.values) ...form.allNames,
    },
  };

  Iterable<_Choice> get allChoices sync* {
    for (final choice in choices) {
      yield choice;
      for (final form in choice.forms.values) {
        yield* form.allChoices;
      }
    }
  }

  /// Every word a person can read in it, of all forms.
  String get allWords => [
    words,
    for (final choice in choices)
      for (final form in choice.forms.values) form.allWords,
  ].join(' ');

  /// How many letters its longest reading has.
  int get length =>
      words.replaceAll(RegExp(r'[\s\p{P}\p{Nd}]', unicode: true), '').length +
      choices.fold(
        0,
        (sum, choice) =>
            sum +
            choice.forms.values.fold(
              0,
              (most, form) => form.length > most ? form.length : most,
            ),
      );
}

/// Takes [text] apart. A [FormatException] says what the generator would
/// stumble over.
_Text _read(String text) {
  final names = <String>{};
  final choices = <_Choice>[];
  final words = StringBuffer();
  final open = RegExp(r'\{\s*(\w+)\s*(?:(\})|,\s*(plural|select)\s*,)');
  var at = 0;
  while (at < text.length) {
    if (text[at] == '}') throw const FormatException('a } without its {');
    if (text[at] != '{') {
      words.write(text[at++]);
      continue;
    }
    final head = open.matchAsPrefix(text, at);
    if (head == null) {
      throw const FormatException('a { that opens no placeholder');
    }
    at = head.end;
    words.write(' ');
    if (head[2] != null) {
      names.add(head[1]!);
      continue;
    }
    final forms = <String, _Text>{};
    while (true) {
      final end = RegExp(r'\s*\}').matchAsPrefix(text, at);
      if (end != null) {
        at = end.end;
        break;
      }
      final form = RegExp(r'\s*(=?\w+)\s*\{').matchAsPrefix(text, at);
      if (form == null) throw const FormatException('a form was expected');
      var depth = 1;
      var stop = form.end;
      for (; depth > 0; stop++) {
        if (stop >= text.length) {
          throw const FormatException('a { that is never closed');
        }
        if (text[stop] == '{') depth++;
        if (text[stop] == '}') depth--;
      }
      if (forms.containsKey(form[1])) {
        throw FormatException('the form ${form[1]} is there twice');
      }
      forms[form[1]!] = _read(text.substring(form.end, stop - 1));
      at = stop;
    }
    choices.add((name: head[1]!, isPlural: head[3] == 'plural', forms: forms));
  }
  return _Text(names, choices, words.toString());
}

/// The form [name] is, by the generator's rule: `=1` and `one` are the same.
String _formOf(String name) => switch (name) {
  '=0' => 'zero',
  '=1' => 'one',
  '=2' => 'two',
  _ => name,
};

/// What is wrong with [text], which stands for [english] in [language].
List<String> _faults(String language, String english, String text) {
  if (text.trim().isEmpty) return ['is empty'];
  final _Text read;
  try {
    read = _read(text);
  } on FormatException catch (e) {
    return [e.message];
  }
  final source = _read(english);
  Map<String, Set<String>> selects(_Text of) => {
    for (final choice in of.allChoices)
      if (!choice.isPlural) choice.name: choice.forms.keys.toSet(),
  };
  final wantedSelects = selects(source);
  final foundSelects = selects(read);
  final length = source.length;
  return [
    if (text != text.trim() && english == english.trim())
      'begins or ends with a space',
    if (text.contains('\n') != english.contains('\n'))
      'has other line breaks than English',
    if (!_same(read.allNames, source.allNames))
      'has the placeholders ${read.allNames}, English ${source.allNames}',
    if (!_same(foundSelects.keys.toSet(), wantedSelects.keys.toSet()) ||
        foundSelects.keys.any(
          (name) => !_same(foundSelects[name]!, wantedSelects[name]!),
        ))
      'has other cases than English',
    for (final choice in read.allChoices)
      if (!choice.forms.containsKey('other'))
        '${choice.name} has no form "other"'
      else if (choice.isPlural) ...[
        if ({for (final form in choice.forms.keys) _formOf(form)}.length <
            choice.forms.length)
          '${choice.name} has a form twice, by its name and by its number',
        for (final form in _forms[language] ?? const <String>{})
          if (!choice.forms.keys.map(_formOf).contains(form))
            '${choice.name} has no form "$form"',
      ],
    // No button and no row is drawn for more. German and Finnish need about
    // 1.4 times English, single words up to 3 times.
    if (read.length > length * 2 + 20)
      'has ${read.length} letters, English $length',
  ];
}

bool _same(Set<String> a, Set<String> b) =>
    a.length == b.length && a.containsAll(b);

/// Whether [english] left as it is counts as not translated: it has two words
/// or more that aren't names.
bool _needsTranslation(String english) =>
    RegExp(r'[A-Za-z]+')
        .allMatches(_read(english).allWords)
        .where((word) => !_names.contains(word[0]))
        .length >=
    2;

void main() {
  final languages = {
    for (final file in Directory('lib/l10n').listSync().whereType<File>())
      if (RegExp(r'app_(\w+)\.arb$').firstMatch(file.path) case final name?)
        name[1]!: {
          for (final MapEntry(:key, :value) in (jsonDecode(
            file.readAsStringSync(),
          ) as Map<String, Object?>).entries)
            if (!key.startsWith('@') && value is String) key: value,
        },
  };
  final english = languages.remove('en')!;

  test('the faults are found', () {
    const count = '{count, plural, =1{{count} film} other{{count} films}}';
    expect(_faults('de', count, count), isEmpty);
    expect(_faults('de', 'Hello {name}', 'Hallo {name}'), isEmpty);
    for (final (language, source, text, fault) in [
      ('de', 'Hello', ' ', 'is empty'),
      ('de', 'Hello', 'Hallo ', 'begins or ends with a space'),
      ('de', 'Hello', 'Hal\nlo', 'has other line breaks than English'),
      (
        'de',
        'Hello {name}',
        'Hallo',
        'has the placeholders {}, English {name}',
      ),
      ('de', 'Hello {name}', 'Hallo {name', 'a { that opens no placeholder'),
      ('de', 'Hello {name}', 'Hallo name}', 'a } without its {'),
      ('de', count, '{count, plural, =1{1}}', 'count has no form "other"'),
      (
        'de',
        count,
        '{count, plural, =1{a} one{b} other{{count}}}',
        'count has a form twice, by its name and by its number',
      ),
      ('ru', count, count, 'count has no form "few"'),
      (
        'de',
        '{kind, select, a{A} other{B}}',
        '{kind, select, b{A} other{B}}',
        'has other cases than English',
      ),
      ('de', 'Play', 'a' * 29, 'has 29 letters, English 4'),
    ]) {
      expect(_faults(language, source, text), [fault], reason: text);
    }
    expect(_needsTranslation('Search add-ons'), isTrue);
    expect(_needsTranslation('Trakt · {name}'), isFalse);
  });

  test('every text is well formed in every language', () {
    expect(languages, hasLength(42));
    final faults = [
      for (final MapEntry(key: language, value: texts) in languages.entries)
        for (final MapEntry(:key, value: text) in texts.entries)
          if (english[key] case final source?)
            for (final fault in _faults(language, source, text))
              'app_$language.arb $key $fault',
    ];
    expect(faults, isEmpty, reason: faults.join('\n'));
  });

  test('every language has every text, and none of them in English', () {
    final gaps = {
      for (final MapEntry(key: language, value: texts) in languages.entries)
        language: [
          for (final MapEntry(:key, value: source) in english.entries)
            if (!texts.containsKey(key))
              '$key is missing'
            else if (texts[key] == source &&
                _needsTranslation(source) &&
                !(_borrowed[key]?.contains(language) ?? false))
              '$key is still English',
        ],
    };
    final wrong = [
      for (final MapEntry(key: language, value: found) in gaps.entries)
        if (!_waiting.contains(language))
          for (final gap in found) 'app_$language.arb $gap',
    ];
    expect(wrong, isEmpty, reason: wrong.join('\n'));
    expect(
      {
        for (final language in _waiting)
          if (gaps[language]?.isEmpty ?? true) language,
      },
      isEmpty,
      reason: 'these are complete: take them out of _waiting',
    );
  });
}
