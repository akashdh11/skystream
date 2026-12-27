/// Which answers of a search are the title a page is about (plan 4D, 4D-R6).
///
/// A site writes more than the name into a title: "Dune (2021) Hindi Dubbed
/// 1080p", "Attack on Titan Season 3", "Money Heist (La Casa de Papel) S01".
/// Here that comes off again. What is left has to be the name itself: a close
/// title stands first, and hands the page's own ids on, so a wrong one costs
/// more than one that is missed, which only stands further back.
///
/// Plain functions on texts: they know nothing of a page or of a search.
library;

import 'dart:isolate';

import 'package:clock/clock.dart' show clock;
import 'package:flutter/foundation.dart' show immutable;
import 'package:skystream/common/search/search_title_filter.dart'
    show keptTitles;
import 'package:skystream/common/search/search_words.dart'
    show answeredInOtherScripts, searchWords;

/// What a title is called.
@immutable
final class TitleNames {
  const TitleNames(
    this.name, {
    this.others = const [],
    this.entry,
    required this.isFilm,
  });

  /// The name it is searched by.
  final String name;

  /// Its other names, such as its original one: a site may write one of them
  /// instead of [name], or beside it in brackets.
  final List<String> others;

  /// The name of an anime's own entry, "Jujutsu Kaisen 2nd Season", where the
  /// title is the whole show's.
  final String? entry;

  final bool isFilm;
}

/// How near an answer is to a title.
enum Closeness {
  /// It is an anime's own entry: the same show and the same season.
  entry,

  /// It has the title's name, whatever its season or year.
  close,

  /// Only words of it.
  other,
}

/// Whether [hit], of [hitYear], is the title of [names], of [year].
///
/// A film's year decides too, where both have one: at most one apart, since a
/// film comes out in one country before another. A year that stands in [hit]
/// counts when the site gives none. A series' doesn't: a site gives the year of
/// the season as often as the show's.
bool isCloseTitle(
  String hit, {
  int? hitYear,
  required TitleNames names,
  int? year,
}) {
  final found = _Wanted(names).of(hit);
  if (found.closeness == Closeness.other) return false;
  final itsYear = hitYear ?? found.year;
  return !names.isFilm ||
      year == null ||
      itsYear == null ||
      (year - itsYear).abs() <= 1;
}

/// The most titles of one provider that a search for one title keeps. Search
/// itself keeps a hundred, for a person who browses them; here the closest come
/// first, and nobody looks for a title behind twenty others.
const int kClosestMax = 20;

/// The indices of the [titles] that a search for [query] keeps, at most [max]:
/// those that Search keeps itself ([keptTitles]), the closest to [names] first,
/// and each kind of them in the order they came.
///
/// For a name of one word the close ones alone: "It" is in hundreds of titles.
/// An answer in other scripts than the query's is kept as it came, as Search
/// does; nothing in it can be told to be close.
///
/// It goes by the words: a filter isn't told the years.
List<int> closeTitlesFirst(
  String query,
  List<String> titles,
  TitleNames names, {
  int max = kClosestMax,
}) {
  final kept = keptTitles(query, titles, max: titles.length);
  final words = searchWords(query);
  if (answeredInOtherScripts(titles, words)) return kept.take(max).toList();
  final wanted = _Wanted(names);
  final byCloseness = {for (final kind in Closeness.values) kind: <int>[]};
  for (final index in kept) {
    byCloseness[wanted.of(titles[index]).closeness]!.add(index);
  }
  return [
    ...byCloseness[Closeness.entry]!,
    ...byCloseness[Closeness.close]!,
    if (words.length > 1) ...byCloseness[Closeness.other]!,
  ].take(max).toList();
}

/// [closeTitlesFirst] in place for fewer than 30 titles, else through
/// [runInWorker], as Search's own filter does it (`keptTitlesOf`).
Future<List<int>> closeTitlesFirstOf(
  String query,
  List<String> titles,
  TitleNames names, {
  Future<List<int>> Function(List<int> Function() work) runInWorker =
      Isolate.run,
}) => titles.length < 30
    ? Future.value(closeTitlesFirst(query, titles, names))
    : runInWorker(() => closeTitlesFirst(query, titles, names));

/// [name] as a site is searched for it: a show without the season in its name,
/// since a site lists its seasons under names of its own, or all as one. A
/// film's name stays as it is.
String withoutSeason(String name, {required bool isFilm}) {
  if (isFilm) return name;
  final text = _Text.of(name, isFilm: false);
  return text.hasSeason ? text.words.join(' ') : name;
}

/// The year that stands beside the name in [hit], or null where there is none,
/// for a [hit] that has the name of [names]; null for any other.
///
/// This is [isCloseTitle] without its rule for the years, for whoever has one of
/// their own.
({int? year})? nameIn(String hit, TitleNames names) =>
    switch (_Wanted(names).of(hit)) {
      (closeness: Closeness.other, year: _) => null,
      (closeness: _, :final year) => (year: year),
    };

/// Whether [hit], of [hitYear], is the title of [names] and of [year], for whoever has no
/// other title to hold it against: no search brought the ones it could be as well.
///
/// So it is stricter than [isCloseTitle] and [surelyTheFilm]:
/// - The name stands first, and behind it nothing, the year or a file's facts. A
///   language there can be the name's own: "Johnny English" isn't "Johnny".
/// - Every year that is said is [year], and one is said.
/// - Neither says a season or an episode: what it plays is counted from there.
bool isTitleAlone(
  String hit, {
  int? hitYear,
  required TitleNames names,
  required int year,
}) {
  final found = _Wanted(names).aloneIn(hit);
  if (found == null) return false;
  final said = {if (hitYear != null && hitYear > 0) hitYear, ?found.year};
  return said.length == 1 && said.single == year;
}

/// Which of [hits] is the film of [names], of [year], so surely that a press may
/// play it without a look at it: its index, or null where none is.
///
/// Stricter than [isCloseTitle], which only puts a title in front. "Dune [4K UHD]
/// Part Two" and "Dune 1080p Sample" are close to "Dune", and something else: here
/// a file's facts are followed by more of them or by nothing. And a year that is
/// one off can be a namesake, "The Killer" of 2023 and of 2024.
///
/// One of [year] goes before one that says no year. A site, whose name [hits] hold
/// as `from`, that lists one title twice without a year has two films of the name
/// as likely as two copies of one: then none of its hits without a year is it.
int? surelyTheFilm(
  List<({String title, int? year, String from})> hits,
  TitleNames names, {
  int? year,
}) {
  final wanted = _Wanted(names);
  final withoutYear = <String, List<(int, String)>>{};
  for (final (index, hit) in hits.indexed) {
    final found = wanted.surelyIn(hit.title);
    if (found == null) continue;
    final years = {?hit.year, ?found.year};
    if (years.isEmpty) {
      final title = searchWords(hit.title).join(' ');
      (withoutYear[hit.from] ??= []).add((index, title));
    } else if (year == null || (years.length == 1 && years.single == year)) {
      return index;
    }
  }
  for (final itsOwn in withoutYear.values) {
    final titles = {for (final (_, title) in itsOwn) title};
    if (titles.length == itsOwn.length) return itsOwn.first.$1;
  }
  return null;
}

/// The season, or the part of one, that a site wrote into [title], a show's:
/// "Attack on Titan Season 3 Part 2" is 3 and 2. "The Final Season" is a season
/// below 0, since its number isn't said. Null when the title says neither.
({int? season, int? part})? seasonIn(String title) {
  final text = _Text.of(title, isFilm: false);
  return text.hasSeason ? (season: text.season, part: text.part) : null;
}

/// What a site wrote as [title], cut down to the name, to look it up by: "Dune
/// (2021) Hindi Dubbed 1080p WEB-DL" is "Dune".
///
/// Off come what stands in brackets behind the name, a show's season, a file's
/// facts and all that follows them, and at the end the words of a release and
/// the year it came out. A name made of nothing else stays: "Cam", "1917".
/// Empty where the title is a file's facts from the start, and no name.
String bareNameOf(String title, {required bool isFilm}) {
  final bare = title.replaceAll(_inBrackets, ' ').trim();
  final open = searchWords(bare).isEmpty ? title : bare;
  final words = [
    for (final word in withoutSeason(open, isFilm: isFilm).split(_space))
      if (searchWords(word).isNotEmpty) word,
  ];
  final facts = words.indexWhere((word) => searchWords(word).any(_isAFact));
  if (facts == 0) return '';
  var end = facts < 0 ? words.length : facts;
  var start = 0;
  while (end - start > 1) {
    final last = searchWords(words[end - 1]);
    final before = searchWords(words[end - 2]).last;
    if (last.last == 'movie' && before == 'full' && end - start > 2) {
      end -= 2;
    } else if (last.every(_isAdded) &&
        // "The English" is a name, and "The" alone finds nothing.
        !(end - start == 2 && _articles.contains(before))) {
      end--;
    } else {
      break;
    }
  }
  while (end - start > 1 && searchWords(words[start]).every(_isBefore)) {
    start++;
  }
  return words.sublist(start, end).join(' ');
}

bool _isAFact(String word) => _startsFacts.hasMatch(word);

bool _isBefore(String word) => _goesBefore.hasMatch(word);

/// Whether [word], at the end of a title, is one that a site adds. A year still
/// to come is part of the name: "Blade Runner 2049".
bool _isAdded(String word) => _year.hasMatch(word)
    ? int.parse(word) <= clock.now().year + 1
    : _releaseWords.contains(word);

final _space = RegExp(r'\s+');

/// Brackets and what is in them, but for those a title begins with, as "(500)
/// Days of Summer" does.
final _inBrackets = RegExp(r'(?<=\S\s*)[(\[{][^)\]}]*[)\]}]');

const _articles = {'the', 'a', 'an'};

/// Whether [name] is worth a search of its own after one for [than]: other
/// words, all in Latin letters, as nearly every site writes its titles.
bool isOtherLatinName(String name, {required String than}) {
  final words = searchWords(name);
  return words.isNotEmpty &&
      !_otherScript.hasMatch(name) &&
      words.join() != searchWords(than).join();
}

/// A letter that isn't a Latin one.
final _otherScript = RegExp(r'(?!\p{Script=Latin})\p{L}', unicode: true);

/// The names of a title, made ready once for all the answers they are held
/// against.
final class _Wanted {
  _Wanted(TitleNames names)
    : _isFilm = names.isFilm,
      _names = [
        for (final name in {names.name, ...names.others, ?names.entry})
          _Text.of(name.replaceAll(_yearInBrackets, ' '), isFilm: names.isFilm),
      ],
      _entry = switch (names.entry) {
        final entry? => _Text.of(entry, isFilm: names.isFilm),
        null => null,
      };

  final bool _isFilm;
  final List<_Text> _names;
  final _Text? _entry;

  ({Closeness closeness, int? year}) of(String hit) {
    final text = _Text.of(hit, isFilm: _isFilm);
    if (_entry case final entry? when text.isSameSeasonAs(entry)) {
      if (_foundIn(text, entry) case final found?) {
        return (closeness: Closeness.entry, year: found.year);
      }
    }
    for (final name in _names) {
      if (_foundIn(text, name) case final found?) {
        return (closeness: Closeness.close, year: found.year);
      }
    }
    return (closeness: Closeness.other, year: null);
  }

  /// The year in [hit], where all that stands round the name in it is known to be
  /// no word of another title ([surelyTheFilm]). A size becomes a whole number
  /// first: of "Part 2 1.4 GB" the words alone don't tell which numbers belong
  /// together.
  ({int? year})? surelyIn(String hit) {
    final text = _Text.of(hit.replaceAll(_size, ' 1000mb '), isFilm: _isFilm);
    for (final name in _names) {
      if (_foundIn(text, name, surely: true) case final found?) return found;
    }
    return null;
  }

  /// The year in [hit], where it is one of the names with nothing behind it but a year
  /// and a file's facts ([isTitleAlone]).
  ({int? year})? aloneIn(String hit) {
    final text = _Text.of(hit.replaceAll(_size, ' 1000mb '), isFilm: _isFilm);
    if (text.hasMarks) return null;
    for (final name in _names) {
      final rest = name.hasMarks ? null : text.without(name);
      if (rest == null || rest.before.isNotEmpty) continue;
      final next = rest.after.firstOrNull;
      if (next != null && !_year.hasMatch(next) && !_isAFact(next)) continue;
      if (_yearOfRest(rest, surely: true) case final found?) return found;
    }
    return null;
  }

  /// Whether [text] is [name] and nothing that makes it another title; if so,
  /// the year that stands beside it.
  ({int? year})? _foundIn(_Text text, _Text name, {bool surely = false}) {
    final rest = text.without(name);
    return rest == null ? null : _yearOfRest(rest, surely: surely);
  }

  /// The year in what a site wrote round the name, or null when it wrote
  /// something that makes it another title. [surely] looks at what stands behind
  /// a file's facts as well, and at a word directly behind the name that may go
  /// on with it ([_goesOn]).
  ({int? year})? _yearOfRest(
    ({List<String> before, List<String> after}) rest, {
    required bool surely,
  }) {
    if (!rest.before.every(_goesBefore.hasMatch)) return null;
    var after = rest.after;
    for (final name in _names) {
      after = _withoutRun(after, name.words);
    }
    if (after.any(_extras.contains)) return null;
    int? year;
    for (final (i, word) in after.indexed) {
      final next = i + 1 < after.length ? after[i + 1] : null;
      if (surely && i == 0 && _goesOn(word, next)) return null;
      // Behind the first of these stand only a file's facts and who made it.
      if (_startsFacts.hasMatch(word)) {
        if (!surely) break;
        final facts = _factsOf(after.sublist(i));
        if (facts == null) return null;
        final its = facts.year;
        if (year != null && its != null && year != its) return null;
        return (year: year ?? its);
      }
      if (_year.hasMatch(word)) {
        final its = int.parse(word);
        if (surely && year != null && year != its) return null;
        year ??= its;
      } else if (word == 'full') {
        // "House Full Movie" is "House"; "House Full" is a film of its own.
        if (next == null) return null;
      } else if (_isFilm && word == 'the' && next == 'movie') {
        // "F1 The Movie" is "F1", but "Scary Movie" isn't "Scary".
        continue;
      } else if (word == 'movie') {
        final last = i == 0 ? null : after[i - 1];
        if (last != 'full' && !(_isFilm && last == 'the')) return null;
      } else if (!_releaseWords.contains(word) &&
          (_isFilm || !_showWords.contains(word))) {
        return null;
      }
    }
    return (year: year);
  }
}

/// Whether [word], directly behind a name and before [next], may be the end of
/// another: "Red Line", "Night Watch", "Rough Cut", "Born Free" and "Madame Web"
/// are no copies of "Red", "Night", "Rough", "Born" and "Madame". What stands
/// behind it says when it is a site's.
bool _goesOn(String word, String? next) => switch (word) {
  'cut' => true,
  'line' => next != 'audio',
  'watch' => next != 'online' && next != 'free',
  'free' => next != 'download',
  'web' => next != 'dl' && next != 'rip',
  _ => false,
};

/// The year among [words], a file's facts, or null where one of them is none.
({int? year})? _factsOf(List<String> words) {
  int? year;
  for (final word
      in words.join(' ').replaceAll(_factsInParts, ' ').split(' ')) {
    if (word.isEmpty || _releaseWords.contains(word)) continue;
    if (_startsFacts.hasMatch(word)) continue;
    if (!_year.hasMatch(word)) return null;
    final its = int.parse(word);
    if (year != null && year != its) return null;
    year = its;
  }
  return (year: year);
}

/// A title's words as they are compared, and the season that was among them.
final class _Text {
  _Text._(this.words, this.season, this.part, {this.hasMarks = false});

  /// The words of [text] ([searchWords]) without "and", which a site writes as
  /// "&" or leaves out, and without the marks of a season.
  ///
  /// A film has none of those. "Part Two" is a number of its name, written as
  /// "2" on many sites, and "Part One" is what a site adds once there is a
  /// second.
  factory _Text.of(String text, {required bool isFilm}) {
    final all = [
      for (final word in searchWords(text))
        if (word != 'and') word == 'volume' ? 'vol' : word,
    ];
    final left = <String>[];
    int? season, part;
    for (var i = 0; i < all.length; i++) {
      final word = all[i];
      final next = i + 1 < all.length ? all[i + 1] : null;
      final number = next == null ? null : _numberOf(next);
      if (word == 'part' && number != null) {
        i++;
        if (!isFilm) {
          part = number;
        } else if (number > 1) {
          left.add('$number');
        }
      } else if (isFilm) {
        left.add(word);
      } else if (_seasonWords.contains(word) && number != null) {
        season ??= number;
        i++;
        // "Season 1-4".
        while (i + 1 < all.length && _shortNumber.hasMatch(all[i + 1])) {
          i++;
        }
      } else if (_partWords.contains(word) && number != null) {
        if (word == 'cour') part = number;
        i++;
        while (i + 1 < all.length && _shortNumber.hasMatch(all[i + 1])) {
          i++;
        }
      } else if (_ordinals[word] ?? _ordinalOf(word) case final nth?
          when next == 'season' || next == 'cour' || next == 'part') {
        next == 'season' ? season ??= nth : part = nth;
        i++;
      } else if (word == 'final' &&
          next == 'season' &&
          // A show may be called that, and "The Final Season 1" is the first
          // season of a show called "The Final".
          left.any((before) => before != 'the') &&
          !(i + 2 < all.length && _shortNumber.hasMatch(all[i + 2]))) {
        season ??= _finalSeason;
        i++;
        if (left.isNotEmpty && left.last == 'the') left.removeLast();
      } else if (_seasonCode.firstMatch(word) case final code?) {
        season ??= int.tryParse(code[1] ?? '');
      } else {
        left.add(word);
      }
    }
    // A name that is all marks, such as "Part 1" or "S1", keeps them.
    return left.isEmpty
        ? _Text._(all, null, null)
        : _Text._(
            left,
            season,
            part,
            hasMarks: !isFilm && left.length < all.length,
          );
  }

  final List<String> words;
  final int? season;
  final int? part;

  /// Whether a show's season, part or episode was among them, said or not.
  final bool hasMarks;

  bool get hasSeason => season != null || part != null;

  late final String _joined = words.join();

  /// A title without a number is its first season.
  bool isSameSeasonAs(_Text other) =>
      (season ?? 1) == (other.season ?? 1) && (part ?? 1) == (other.part ?? 1);

  /// What stands before and after [name] in this, or null when it isn't in it.
  ///
  /// Letters are compared and not words, so that "Spider-Man" is "Spiderman"
  /// and "Grey's" is "Greys", but the name starts and ends where a word does.
  ({List<String> before, List<String> after})? without(_Text name) {
    final wanted = name._joined;
    if (wanted.isEmpty || _joined.length < wanted.length) return null;
    for (var start = 0; start < words.length; start++) {
      var length = 0;
      for (var end = start; end < words.length; end++) {
        if (!wanted.startsWith(words[end], length)) break;
        length += words[end].length;
        if (length == wanted.length) {
          return (
            before: words.sublist(0, start),
            after: words.sublist(end + 1),
          );
        }
      }
    }
    return null;
  }
}

/// [words] without the first run of them that is [run].
List<String> _withoutRun(List<String> words, List<String> run) {
  if (run.isEmpty) return words;
  for (var start = 0; start + run.length <= words.length; start++) {
    var i = 0;
    while (i < run.length && words[start + i] == run[i]) {
      i++;
    }
    if (i == run.length) {
      return [...words.take(start), ...words.skip(start + run.length)];
    }
  }
  return words;
}

/// "2", "02", "two" or "ii" as 2, up to three digits: more is a year.
int? _numberOf(String word) => _shortNumber.hasMatch(word)
    ? int.parse(word)
    : switch (_numberWords.indexOf(word)) {
        -1 => switch (_romans.indexOf(word)) {
          -1 => null,
          final at => at + 1,
        },
        final at => at + 1,
      };

/// "2nd" as 2.
int? _ordinalOf(String word) =>
    int.tryParse(_ordinal.firstMatch(word)?[1] ?? '');

final _shortNumber = RegExp(r'^\d{1,3}$');
final _ordinal = RegExp(r'^(\d{1,2})(?:st|nd|rd|th)$');

/// "s2", "s01e05", "s01ep05", "e05", "ep05".
final _seasonCode = RegExp(r'^(?:s(\d{1,2})(?:ep?\d{1,4})?|ep?\d{1,4})$');

/// "The Final Season", whose number its name doesn't say.
const _finalSeason = -1;

const _seasonWords = {'season', 'seasons'};
const _partWords = {'episode', 'episodes', 'ep', 'eps', 'cour'};
const _ordinals = {'first': 1, 'second': 2, 'third': 3, 'fourth': 4};
const _numberWords = [
  'one', 'two', 'three', 'four', 'five', //
  'six', 'seven', 'eight', 'nine', 'ten',
];
const _romans = ['i', 'ii', 'iii', 'iv', 'v', 'vi', 'vii', 'viii', 'ix', 'x'];

/// A year of a film or a show. In the name itself, as in "Blade Runner 2049",
/// it is a word like any other, and has to be in the hit.
final _year = RegExp(r'^(?:19|20)\d{2}$');

/// The year in "Fruits Basket (2019)", which tells two shows apart and isn't
/// said by every site.
final _yearInBrackets = RegExp(r'[(\[]\s*(?:19|20)\d{2}\s*[)\]]');

/// What stands before a name on a site, and is no word of another: "Watch
/// Dune Online". Others there make a title of their own: "Full House" isn't
/// "House", nor "French Kiss" "Kiss".
final _goesBefore = RegExp(r'^(?:watch|download|\d{3,4}p|[48]k|u?hd)$');

/// A picture's height, where a copy is from, how it is packed, or its size.
final _startsFacts = RegExp(
  r'^(?:\d{3,4}p|[48]k|uhd|bluray|b[dr]rip|dvdrip|dvdscr|web(?:rip|dl)|hdrip'
  r'|hdtv|hdcam|hdtc|hdts|camrip|predvd|remux|[xh]26[45]|hevc|xvid|divx'
  r'|\d+(?:mb|gb)'
  r'|ddp?\d|aac\d|e?ac3|dts|truehd|atmos)$',
);

/// The facts of a file that are more than one word: "5.1" and "DDP5.1", "H.264",
/// "Blu-Ray", "Dolby Vision", and "Full Movie" behind the others.
///
/// The "2 1" of "Part.2.1.4GB" is no sound: a size that [_size] doesn't know
/// stands behind it.
final _factsInParts = RegExp(
  r'(?<=^| )(?:(?:ddp?|aac)[257] [01]|[257] [01](?! \d{1,3}[mg]b)|h 26[45]'
  r'|blu ray|full movie|dolby (?:vision|atmos|digital))(?= |$)',
);

/// "700 MB", "2.1GB", "1,4 GB". Not where a point or a letter stands before it,
/// as in "Part.2.1.4GB" and "x264.700MB", nor with three digits behind a point:
/// the "1984" of "1984.700MB" is a year.
final _size = RegExp(
  r'(?<![a-z\d.,])(?:\d{1,4}|\d{1,3}[.,]\d{1,2})\s*(?:mb|gi?b)\b',
  caseSensitive: false,
);

/// What is about a title and isn't the title, also behind a file's facts:
/// "Dune [4K UHD] Trailer 2".
const _extras = {
  'trailer', 'trailers', 'teaser', 'teasers', 'promo', 'featurette', //
  'soundtrack', 'ost', 'reaction',
};

/// What sites add to a series alone.
const _showWords = {
  'all', 'season', 'seasons', 'episode', 'episodes', //
  'series', 'tv', 'show',
};

/// Words of a release: resolution, source, codec, sound and subtitles. A site
/// adds them, and TMDB never does.
///
/// v2's list (`_junkTokens`), with more languages. Technical words only, by
/// intent: "Scary Movie" and "The Post" are titles too. "Full" and "movie" are
/// judged where they stand.
const _releaseWords = {
  // The picture and the file.
  'hd', 'fhd', 'sd', 'hq', 'hdr', 'hdr10', 'sdr', 'dv', 'web', 'dl', 'cam',
  'ts', 'tc', 'rip', 'proper', 'repack', 'avc', '10bit', '8bit', 'bit', 'bd',
  'imax', 'uncut', 'extended', 'remastered', 'unrated', 'uncensored',
  'directors', 'cut', 'mb', 'gb', 'amzn', 'nf',
  // The sound.
  'aac', 'ddp', 'dd', 'dual', 'multi', 'audio', 'org', 'line',
  // The language and the subtitles.
  'hindi', 'english', 'tamil', 'telugu', 'malayalam', 'kannada', 'bengali',
  'marathi', 'punjabi', 'gujarati', 'bhojpuri', 'urdu', 'korean', 'japanese',
  'chinese', 'spanish', 'french', 'german', 'italian', 'portuguese', 'turkish',
  'russian', 'arabic', 'thai', 'indonesian', 'vietnamese', 'latino', 'vostfr',
  'vf', 'truefrench',
  'dubbed', 'dub', 'subbed', 'sub', 'subs', 'subtitles', 'esub', 'esubs',
  'msub', 'msubs',
  // The site.
  'download', 'watch', 'online', 'free', 'complete',
};
