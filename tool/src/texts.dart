/// Reads the arb files and writes the texts as the app loads them: one language
/// at a time, by [makeTexts].
///
/// gen-l10n makes a class for each language, and a program that names them all
/// holds them all in memory. So the app names English's alone, and reads any
/// other language from a file of its texts. What gen-l10n writes stays what the
/// texts are checked against (test/l10n/loaded_texts_test.dart).
library;

import 'dart:convert';
import 'dart:io';

/// Where the arb files are, as l10n.yaml has it.
const String kArbFolder = 'lib/l10n';

/// Where the texts go, beside what gen-l10n writes.
const String kTextsFolder = 'lib/l10n/generated';

/// The language of the template: every text is in it, and its class stays in the
/// program.
const String _template = 'en';

/// A text that this tool can't write. It says where the text is and what is
/// wrong with it.
final class TextRefused implements Exception {
  const TextRefused(this.language, this.name, this.why);

  final String language;
  final String name;
  final String why;

  @override
  String toString() => 'app_$language.arb, $name: $why';
}

/// The arb files under [root], each by the name of its language, as in
/// `app_pt_BR.arb`.
Map<String, Map<String, Object?>> readArbs([String root = '.']) {
  final files = [
    for (final file in Directory('$root/$kArbFolder').listSync())
      if (_languageOf(file.uri.pathSegments.last) case final language?)
        (language, file as File),
  ]..sort((a, b) => a.$1.compareTo(b.$1));
  return {
    for (final (language, file) in files)
      language: jsonDecode(file.readAsStringSync()) as Map<String, Object?>,
  };
}

String? _languageOf(String file) =>
    RegExp(r'^app_(\w+)\.arb$').firstMatch(file)?.group(1);

/// What is written for [arbs]: the contents of each file by its path.
///
/// Every language gets every text. One that it lacks is that of the language it
/// is a variant of, and else English, as in gen-l10n's classes.
Map<String, String> makeTexts(Map<String, Map<String, Object?>> arbs) {
  final english = arbs[_template]!;
  final texts = [
    for (final name in english.keys)
      if (!name.startsWith('@')) _Text.of(name, english),
  ];
  final mark = _markOf(texts);
  return {
    '$kTextsFolder/loaded_localizations.dart': _class(texts, mark, {
      for (final MapEntry(key: language, value: arb) in arbs.entries)
        language: (arb['languageName'] ?? english['languageName'])! as String,
    }),
    '$kTextsFolder/every_text.dart': _everyText(texts),
    for (final language in arbs.keys)
      if (language != _template)
        '$kTextsFolder/texts/$language.json': _file([
          for (final text in texts) text.partsIn(language, arbs),
          mark,
        ]),
  };
}

/// What tells the files of one version from those of another: the names of all
/// texts and their places, in their order, as one short word (FNV-1a).
String _markOf(List<_Text> texts) {
  var mark = 0x811c9dc5;
  for (final _Text(:name, :places) in texts) {
    for (final unit in utf8.encode(
      '$name(${[for (final place in places) '${place.type} ${place.name} ${place.isNumber}'].join(', ')});',
    )) {
      mark = ((mark ^ unit) * 0x01000193) & 0xffffffff;
    }
  }
  return mark.toRadixString(16).padLeft(8, '0');
}

/// The places of each text that has some, by their names and types, as English
/// declares them: what the test fills.
Map<String, Map<String, String>> placesOf(Map<String, Object?> english) => {
  for (final name in english.keys)
    if (!name.startsWith('@'))
      if (_Text.of(name, english).places case final places
          when places.isNotEmpty)
        name: {for (final place in places) place.name: place.type},
};

/// One text to a line, so that a change of one is a change of one line.
String _file(List<Object> texts) =>
    '[\n${texts.map(jsonEncode).join(',\n')}\n]\n';

/// A text as English declares it.
final class _Text {
  const _Text(this.name, this.places);

  factory _Text.of(String name, Map<String, Object?> english) {
    final places = <_Place>[];
    if (english['@$name'] case {
      'placeholders': final Map<String, Object?> declared,
    }) {
      for (final MapEntry(key: place, value: how) in declared.entries) {
        places.add(_Place.of(place, how! as Map<String, Object?>, name));
      }
    }
    // gen-l10n takes what is counted for a number where nobody has said so.
    for (final counted in _counted.allMatches(english[name]! as String)) {
      final place = counted.group(1)!;
      if (places.any((it) => it.name == place)) continue;
      places.add(_Place(place, 'num', isNumber: false));
    }
    return _Text(name, places);
  }

  static final _counted = RegExp(r'\{\s*(\w+)\s*,\s*plural\s*,');

  final String name;
  final List<_Place> places;

  /// The text in [language], as [_Reader] gives it.
  Object partsIn(String language, Map<String, Map<String, Object?>> arbs) {
    final from = [
      language,
      language.split('_').first,
      _template,
    ].firstWhere((it) => arbs[it]?[name] != null);
    if (arbs[from]!['@$name']
        case {'placeholders': final Map<String, Object?> declared}
        when from != _template) {
      // gen-l10n lets a language write its numbers in a way of its own.
      for (final MapEntry(key: place, value: how) in declared.entries) {
        final own = _Place.of(place, how! as Map<String, Object?>, name, from);
        if (!places.contains(own)) {
          throw TextRefused(
            from,
            name,
            '{$place} is not declared as in English',
          );
        }
      }
    }
    final parts = _Reader(arbs[from]![name]! as String, this, from).read();
    if (places.isEmpty && parts is! String) {
      throw TextRefused(
        from,
        name,
        'it has a place, and English declares none',
      );
    }
    return parts;
  }

  /// The member of the class for the text with [number].
  String member(int number) => places.isEmpty
      ? '  @override\n  String get $name => _say($number);'
      : '  @override\n'
            '  String $name(${places.map((it) => '${it.type} ${it.name}').join(', ')}) => '
            '_fill($number, [${places.map((it) => it.name).join(', ')}]);';
}

/// A place in a text that the app fills.
final class _Place {
  const _Place(this.name, this.type, {required this.isNumber});

  factory _Place.of(
    String name,
    Map<String, Object?> how,
    String text, [
    String language = _template,
  ]) {
    const known = {'type', 'format', 'example', 'description'};
    final type = how['type'];
    final format = how['format'];
    if (!how.keys.every(known.contains) ||
        !const {'String', 'int', 'Object'}.contains(type) ||
        !(format == null || format == 'decimalPattern' && type == 'int')) {
      throw TextRefused(language, text, '{$name} is of an unknown kind: $how');
    }
    return _Place(name, type! as String, isNumber: format != null);
  }

  final String name;
  final String type;

  /// Whether it is written with the language's digits and separators.
  final bool isNumber;

  @override
  bool operator ==(Object other) =>
      other is _Place &&
      (other.name, other.type, other.isNumber) == (name, type, isNumber);

  @override
  int get hashCode => Object.hash(name, type, isNumber);
}

/// Reads one text the way gen-l10n does, and refuses what the app couldn't fill
/// ([fillText] in lib/common/l10n/fill_text.dart knows the same parts).
///
/// A text with no place is a string. Any other is a list of what stands in it,
/// one after another:
/// - a string as it is;
/// - the number of a place, whose value is written as it is;
/// - `{"number": 0}`: a place that is written as a number of the language;
/// - `{"plural": 0, "one": …, "other": …}`: the text for that many;
/// - `{"select": 0, "cases": {"yes": …, "other": …}}`: the text for that word.
final class _Reader {
  _Reader(this.source, this.text, this.language);

  /// gen-l10n gives `=1` the place of `one`.
  static const _amounts = {
    '=0': 'zero', '=1': 'one', '=2': 'two', //
    'zero': 'zero', 'one': 'one', 'two': 'two',
    'few': 'few', 'many': 'many', 'other': 'other',
  };

  final String source;
  final _Text text;
  final String language;
  int _at = 0;

  Object read() {
    final parts = _message();
    if (_at < source.length) _refuse('a } that closes nothing');
    return parts;
  }

  Never _refuse(String why) =>
      throw TextRefused(language, text.name, '$why, at $_at in "$source"');

  /// What stands from here to the end, or to the } that ends it.
  Object _message() {
    final parts = <Object>[];
    while (_at < source.length && source[_at] != '}') {
      if (source[_at] == '{') {
        parts.add(_place());
        continue;
      }
      final next = source.indexOf(RegExp('[{}]'), _at);
      final end = next < 0 ? source.length : next;
      parts.add(source.substring(_at, end));
      _at = end;
    }
    return switch (parts) {
      [] => '',
      [final String words] => words,
      _ => parts,
    };
  }

  Object _place() {
    _take('{');
    final name = _word();
    final place = text.places.indexWhere((it) => it.name == name);
    if (place < 0) _refuse('{$name} is not declared in English');
    if (_isNext('}')) {
      _take('}');
      return text.places[place].isNumber ? {'number': place} : place;
    }
    _take(',');
    final kind = _word();
    if (kind != 'plural' && kind != 'select') _refuse('no such form: $kind');
    _take(',');
    final type = text.places[place].type;
    if (kind == 'plural' && type != 'int' && type != 'num') {
      _refuse('{$name} is counted, and is no number');
    }
    final cases = <String, Object>{};
    while (!_isNext('}')) {
      final word = _word(isAmount: kind == 'plural');
      final which = kind == 'plural' ? _amounts[word] : word;
      if (which == null) _refuse('no such amount: $word');
      if (kind == 'select' && cases.containsKey(which)) _refuse('$word twice');
      _take('{');
      // The later of two wins, as in gen-l10n's.
      cases[which] = _message();
      _take('}');
    }
    _take('}');
    if (!cases.containsKey('other')) _refuse('{$name} has no "other"');
    return kind == 'plural'
        ? {
            'plural': place,
            for (final amount in _amounts.values.toSet())
              amount: ?cases[amount],
          }
        : {'select': place, 'cases': cases};
  }

  void _skipSpace() {
    while (_at < source.length && source[_at].trim().isEmpty) {
      _at++;
    }
  }

  bool _isNext(String sign) {
    _skipSpace();
    return source.startsWith(sign, _at);
  }

  void _take(String sign) {
    if (!_isNext(sign)) _refuse('no $sign');
    _at++;
  }

  String _word({bool isAmount = false}) {
    _skipSpace();
    final word = RegExp(isAmount ? r'=\d+|\w+' : r'\w+')
        .matchAsPrefix(source, _at)
        ?.group(0);
    if (word == null) _refuse('no name');
    _at += word.length;
    return word;
  }
}

String _class(List<_Text> texts, String mark, Map<String, String> names) =>
    '''
// Written by tool/texts.dart from the arb files. Never edit it: change those,
// then run `flutter gen-l10n` and `dart tool/texts.dart`.
// dart format off
// ignore_for_file: type=lint

import 'package:skystream/common/l10n/fill_text.dart' show fillText;

import 'app_localizations.dart';

/// The languages of the app, each by the name of its file, with what it calls
/// itself.
const Map<String, String> kLanguageNames = {
${[for (final MapEntry(:key, :value) in names.entries) "  '$key': ${_literal(value)},"].join('\n')}
};

/// How many texts each file has.
const int kTextCount = ${texts.length};

/// What stands after them in each file of this version of the app.
const String kTextsMark = '$mark';

/// The app in the language of one file, `texts/<name>.json`: each text by its
/// number there.
class LoadedLocalizations extends AppLocalizations {
  LoadedLocalizations(super.locale, this._texts);

  final List<Object?> _texts;

  @pragma('vm:never-inline')
  String _say(int text) => _texts[text]! as String;

  @pragma('vm:never-inline')
  String _fill(int text, List<Object> places) =>
      fillText(_texts[text]!, places, localeName);

${[for (final (number, text) in texts.indexed) text.member(number)].join('\n\n')}
}
''';

/// A way to call every text by its name, which only the test that compares the
/// texts needs: nothing in the app names this file.
String _everyText(List<_Text> texts) =>
    '''
// Written by tool/texts.dart from the arb files, for
// test/l10n/loaded_texts_test.dart. Nothing in the app names it.
// dart format off
// ignore_for_file: type=lint

import 'app_localizations.dart';

/// Each text by its name, with its places filled.
final Map<String, String Function(AppLocalizations l10n, List<Object> places)> everyText = {
${[
      for (final text in texts) "  '${text.name}': (l10n, places) => l10n.${text.name}${text.places.isEmpty ? '' : '(${[for (final (at, place) in text.places.indexed) 'places[$at]${place.type == 'Object' ? '' : ' as ${place.type}'}'].join(', ')})'},",
    ].join('\n')}
};
''';

String _literal(String text) =>
    "'${text.replaceAll(r'\', r'\\').replaceAll("'", r"\'").replaceAll(r'$', r'\$')}'";
