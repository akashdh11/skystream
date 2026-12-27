/// Whose a subtitle file is that a search by name found, as far as its own name
/// says it.
///
/// A source that doesn't know the title gives the files of the nearest one it has.
/// The titles are held against each other as everywhere in the app ([nameIn]); here
/// a file's name is cut down to its title first.
library;

import '../../../common/search/search_words.dart'
    show answeredInOtherScripts, searchWords;
import '../../../common/search/title_closeness.dart'
    show TitleNames, bareNameOf, nameIn;

/// What a file's name says, the ones to list first ahead.
enum FileTitle {
  /// It bears the title that was asked for.
  asked,

  /// It bears none, or one that can't be told from it: "S01E03.720p", an
  /// uploader's own words, a title in other letters, or one of the two names in the
  /// other, such as "Star Wars Andor" for "Andor".
  unsaid,

  /// It plainly bears another one.
  other,
}

/// The title that a person searched for, ready to be held against many files.
final class AskedTitle {
  /// The [words] of the search, which may be the name of a file themselves.
  /// [isFilm] is null where nobody knows what it is.
  factory AskedTitle(String words, {bool? isFilm}) {
    final asked = searchWords(words.trim().replaceFirst(_extension, ''));
    final bare = bareNameOf(
      asked.take(_episodeIn(asked) ?? asked.length).join(' '),
      isFilm: isFilm ?? true,
    );
    return AskedTitle._(words.trim(), asked, bare, isFilm);
  }

  AskedTitle._(this._text, this._words, this._bare, this._isFilm);

  final String _text;
  final List<String> _words;

  /// Without what is about a file. Empty where nothing else is there.
  final String _bare;
  final bool? _isFilm;

  late final List<String> _names = {
    for (final name in [_words, searchWords(_bare)])
      if (name.isNotEmpty) _spaced(name),
  }.toList();

  late final Map<bool, TitleNames> _titles = {
    for (final isFilm in const [true, false])
      isFilm: TitleNames(
        _text,
        others: [if (_bare.isNotEmpty && _names.length > 1) _bare],
        isFilm: isFilm,
      ),
  };

  /// What was read already: the files of one source are asked about again as those of
  /// the next one come.
  final Map<String, FileTitle> _read = {};

  /// Whose [file] is, by its name.
  FileTitle of(String file) => _read[file] ??= _of(file);

  FileTitle _of(String file) {
    // A source that has no name for a file gives it the words of the search.
    if (_words.isEmpty || file.trim() == _text) return FileTitle.unsaid;
    final bare = file.trim().replaceFirst(_extension, '');
    final numbered = _isFilm ?? false
        ? bare
        : bare.replaceFirstMapped(_dashedNumber, (at) => ' e${at[1]} ');
    var words = searchWords(numbered);
    if (_isAsked(words)) return FileTitle.asked;
    final made = _group.firstMatch(numbered);
    if (made != null && made.end < numbered.length) {
      words = searchWords(numbered.substring(made.end));
      if (_isAsked(words)) return FileTitle.asked;
    }
    return _isOther(words) ? FileTitle.other : FileTitle.unsaid;
  }

  /// Whether the title stands in [words] up to where the episode, or a year, says
  /// that it is over. A year can be a part of it: "Blade Runner 2049".
  bool _isAsked(List<String> words) {
    final episode = _episodeIn(words);
    final title = words.sublist(0, episode ?? words.length);
    final names = _titles[_isFilm ?? episode == null]!;
    bool isIt(List<String> title) =>
        title.isNotEmpty && nameIn(title.join(' '), names) != null;
    if (isIt(title)) return true;
    for (final (i, word) in title.indexed) {
      if (i == 0 || !_year.hasMatch(word)) continue;
      if (isIt(title.sublist(0, i)) || isIt(title.sublist(0, i + 1))) {
        return true;
      }
    }
    return !names.isFilm &&
        title.length > 1 &&
        _countries.contains(title.last) &&
        isIt(title.sublist(0, title.length - 1));
  }

  /// Whether a title stands in [words] with an episode or a year behind it, which
  /// has nothing of the one asked for.
  bool _isOther(List<String> words) {
    var end = _episodeIn(words) ?? words.length;
    final year = words.indexWhere(_year.hasMatch, 1);
    if (year > 0 && year < end) end = year;
    if (end == words.length) return false;
    final title = bareNameOf(words.take(end).join(' '), isFilm: true);
    if (!title.contains(_letter) || answeredInOtherScripts([title], _words)) {
      return false;
    }
    final its = _spaced(searchWords(title));
    return !_names.any((name) => its.contains(name) || name.contains(its));
  }

  /// Where [words] begin to say an episode or a season, or null where they don't.
  static int? _episodeIn(List<String> words) {
    for (final (i, word) in words.indexed) {
      if (_episodeCode.hasMatch(word) ||
          i + 1 < words.length &&
              _episodeWords.contains(word) &&
              _number.hasMatch(words[i + 1])) {
        return i;
      }
    }
    return null;
  }

  /// [words] as a text in which another's are found whole. "And" is written as "&"
  /// too, or left out.
  static String _spaced(List<String> words) =>
      ' ${words.where((word) => word != 'and').join(' ')} ';
}

/// Of a film's file, or a subtitle's.
final _extension = RegExp(
  r'\.(?:mkv|mp4|m4v|avi|mov|webm|ts|srt|ass|ssa|vtt|sub|txt|zip)$',
  caseSensitive: false,
);

/// "s01", "s01e05", "s01e05e06", "e05", "ep05", "1x05".
final _episodeCode = RegExp(
  r'^(?:s\d{1,2}(?:ep?\d{1,4})*|ep?\d{1,4}|\d{1,2}x\d{1,3})$',
);
const _episodeWords = {'season', 'seasons', 'episode', 'episodes', 'ep', 'eps'};
final _number = RegExp(r'^\d{1,4}$');
final _year = RegExp(r'^(?:19|20)\d\d$');
final _letter = RegExp(r'\p{L}', unicode: true);

/// The number of an episode as anime is named: "Show - 07v2 [1080p]".
final _dashedNumber = RegExp(r' - (\d{2,4})(?:v\d)?(?=[ ._\[(]|$)');

/// Who made the file, ahead of its name: "[Group] Show - 07".
final _group = RegExp(r'^\s*(?:\[[^\]]*\]\s*)+');

/// What stands behind the name of a show that another country has too.
const _countries = {'us', 'uk', 'au', 'nz', 'ca'};
