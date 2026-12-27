/// The order in which the titles of several lists stand for one search,
/// whichever list answered first.
///
/// An add-on has a list of films and one of series, and each answers when it
/// likes. Here they become one list: the titles nearest to what was searched
/// for first, and among equally near ones as their own lists rank them.
///
/// Plain functions on texts and places: they know nothing of an add-on.
library;

import 'package:skystream/common/search/search_words.dart'
    show searchWords, umlautWords, unspacedScript;

/// How long the first list of a search waits for the others before it shows.
/// One that takes longer goes to the end, so that nothing that shows moves.
const Duration kOtherListsWait = Duration(seconds: 1);

/// How near a title is to what was searched for, the nearest first.
enum TitleNearness {
  /// It has the name, and the year where the search says one.
  same,

  /// It has the name, and came out a year before or after the one searched
  /// for: a film comes out in one country before another.
  sameNearYear,

  /// It has the name, and another year than the one searched for, or none.
  sameOtherYear,

  /// Its name begins with what was searched for.
  begins,

  /// It holds what was searched for further on, or all its words.
  holds,

  /// Anything else that a list found, as by an actor or in another language.
  other,
}

/// What was searched for, made ready once for all the titles it is held
/// against.
final class SearchedTitle {
  factory SearchedTitle(String query) {
    final words = _wordsOf(query);
    final bare = _startsWithArticle(query, words) ? words.sublist(1) : words;
    final year = bare.length > 1 && _year.hasMatch(bare.last)
        ? int.parse(bare.last)
        : null;
    final end = year == null ? 0 : 1;
    return SearchedTitle._(
      bare.sublist(0, bare.length - end),
      {bare.join(), words.join()},
      {
        bare.sublist(0, bare.length - end).join(),
        words.sublist(0, words.length - end).join(),
      },
      year,
    );
  }

  SearchedTitle._(this._words, this._wholes, this._names, this._yearWanted);

  /// The words of the name, without an article at the front and a year at the
  /// end.
  final List<String> _words;

  /// All of it, run together, without the article at its front and with it:
  /// "Blade Runner 2049" is a name with its number, "a team" is "The A-Team".
  final Set<String> _wholes;

  /// The same without a year at its end.
  final Set<String> _names;

  final int? _yearWanted;

  /// How near [title], which came out in [year] if that is known, is to it.
  ///
  /// It goes by the words as search compares them, so "Spiderman" is
  /// "Spider-Man" and "fuer" is "für"; "and" and an article at the front don't
  /// count. A year in brackets at its end, as some add-ons write it, is when it
  /// came out, and no part of its name.
  TitleNearness nearnessOf(String title, {int? year}) {
    if (_words.isEmpty) return TitleNearness.other;
    final dated = _yearAtEnd.firstMatch(title);
    final name = dated == null ? title : title.substring(0, dated.start);
    final came = dated == null ? year : int.parse(dated[1]!);
    final near = _nearnessOf(name, _wordsOf(name), came);
    final spelledOut = umlautWords(name);
    if (spelledOut == null) return near;
    final other = _nearnessOf(name, _withoutAnd(spelledOut), came);
    return other.index < near.index ? other : near;
  }

  /// [nearnessOf] a [title] whose words are [words], in one spelling.
  TitleNearness _nearnessOf(String title, List<String> words, int? year) {
    // Where the name begins: at its article, and after it.
    final starts = _startsWithArticle(title, words) ? 2 : 1;
    final spellings = [
      for (var at = 0; at < starts; at++) words.sublist(at).join(),
    ];
    if (spellings.any(_wholes.contains)) return TitleNearness.same;
    if (spellings.any(_names.contains)) {
      // Only with a year that was searched for: else it is the whole.
      return switch (year == null ? null : (year - _yearWanted!).abs()) {
        0 => TitleNearness.same,
        1 => TitleNearness.sameNearYear,
        _ => TitleNearness.sameOtherYear,
      };
    }
    for (var at = 0; at < words.length; at++) {
      if (_names.any((name) => _runsFrom(words, at, name))) {
        return at < starts ? TitleNearness.begins : TitleNearness.holds;
      }
    }
    // A script without spaces has no words to go by.
    if (_names.any(unspacedScript.hasMatch)) {
      if (spellings.any((text) => _names.any(text.startsWith))) {
        return TitleNearness.begins;
      }
      if (_names.any(spellings.first.contains)) return TitleNearness.holds;
    }
    return _words.every(words.contains)
        ? TitleNearness.holds
        : TitleNearness.other;
  }

  /// Whether [name] is whole words of [words] from [at] on.
  static bool _runsFrom(List<String> words, int at, String name) {
    var length = 0;
    for (var i = at; i < words.length && length < name.length; i++) {
      if (!name.startsWith(words[i], length)) return false;
      length += words[i].length;
    }
    return length == name.length;
  }

  /// The words of [text], without "and", which is written as "&" as often.
  static List<String> _wordsOf(String text) => _withoutAnd(searchWords(text));

  static List<String> _withoutAnd(List<String> words) => [
    for (final word in words)
      if (word != 'and') word,
  ];

  /// Whether [text], whose words are [words], starts with an article, which
  /// people leave out: "The Office", but not "A.I." or "A-ha".
  static bool _startsWithArticle(String text, List<String> words) =>
      words.length > 1 && _article.hasMatch(text);

  static final _year = RegExp(r'^(?:19|20)\d\d$');

  /// "(2016)", "[2016]" or "(2008–2013)" behind a name.
  static final _yearAtEnd = RegExp(
    r'(?<=\S)\s*[(\[]((?:19|20)\d\d)(?:\s*[-–]\s*(?:(?:19|20)\d\d)?)?[)\]]\s*$',
  );

  static final _article = RegExp(r'^\s*(?:the|an?)\s', caseSensitive: false);
}

/// One list's answer to a search: its titles, each with how near it is.
///
/// What the list ranks first counts as near as a name that begins with what
/// was searched for: an add-on knows a title by its other names too, and gives
/// "Your Name." first for "kimi no na wa".
final class AnsweredList<T> {
  AnsweredList(
    SearchedTitle searched, {
    required this.place,
    required this.titles,
    required String Function(T title) nameOf,
    required int? Function(T title) yearOf,
  }) : _nearness = [
         for (final (rank, title) in titles.indexed)
           switch (searched.nearnessOf(nameOf(title), year: yearOf(title))) {
             TitleNearness.holds ||
             TitleNearness.other when rank == 0 => TitleNearness.begins,
             final near => near,
           },
       ];

  /// Its place among the lists that were asked, whenever it answered.
  final int place;

  /// Its titles, as it ranks them.
  final List<T> titles;

  final List<TitleNearness> _nearness;
}

/// The titles of [lists] in one order, the same whichever answered first: the
/// nearest first; of equally near ones the first of each list, then the second
/// of each; and of those by the lists' places.
List<T> nearestFirst<T>(List<AnsweredList<T>> lists) {
  final found =
      [
        for (final list in lists)
          for (var rank = 0; rank < list.titles.length; rank++)
            (near: list._nearness[rank].index, rank: rank, list: list),
      ]..sort((a, b) {
        final byNearness = a.near.compareTo(b.near);
        if (byNearness != 0) return byNearness;
        final byRank = a.rank.compareTo(b.rank);
        return byRank != 0 ? byRank : a.list.place.compareTo(b.list.place);
      });
  return [for (final (near: _, :rank, :list) in found) list.titles[rank]];
}
