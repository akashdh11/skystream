/// What "For you" is reckoned from (batch 2, part E): the titles that a profile
/// has finished, bookmarked, or watched past the middle, and how much each counts;
/// and what it knows already, which is never suggested.
library;

import 'dart:convert' show utf8;
import 'dart:math' as math;

import 'package:crypto/crypto.dart' show sha256;
import 'package:flutter/foundation.dart' show immutable;
import 'package:sky_core/sky_core.dart'
    show MultimediaContentType, TmdbKind, TmdbTitle;
import 'package:sky_data/sky_data.dart'
    show Bookmark, ForYouTitle, HistoryEntry;
import 'package:skystream/common/browse/saved_title_target.dart';
import 'package:skystream/common/search/search_words.dart' show searchWords;
import 'package:skystream/common/search/title_closeness.dart' show bareNameOf;

/// The most titles it is reckoned from.
const int kForYouSeeds = 20;

/// With fewer there is no row.
const int kForYouLeastSeeds = 3;

/// How much a title counts that was finished, bookmarked, or watched past the
/// middle: once, by the most it can.
const double _finished = 3;
const double _bookmarked = 2;
const double _pastTheMiddle = 1.5;

/// After so many days it counts half as much.
const double _halfAfterDays = 180;

/// A title that the profile's own data says somebody likes.
@immutable
final class ForYouSeed {
  const ForYouSeed(
    this.saved, {
    required this.kind,
    required this.weight,
    required this.fromHistory,
    this.tmdbId,
    this.imdbId,
  });

  final SavedTitle saved;

  /// A film or a series. An anime's is a guess ([isKindSure]): it can be a film.
  final TmdbKind kind;

  /// How much it counts.
  final double weight;

  /// Whether it stands in the history, and not among the bookmarks alone.
  final bool fromHistory;

  /// The ids that came with it, or null.
  final int? tmdbId;
  final String? imdbId;

  bool get isKindSure => saved.contentType != MultimediaContentType.anime.name;

  /// What tells it from another one, without its address or its name.
  String get mark =>
      sha256.convert(utf8.encode(saved.key)).toString().substring(0, 16);

  @override
  String toString() => 'ForYouSeed(${kind.name}, $weight)';
}

/// The titles to reckon from, those that count most first: [finished] and [begun]
/// are the history's, and [bookmarks] the profile's.
///
/// A title that is in both counts by what counts more. Neither a live channel nor
/// anything else that is no film and no series is among them.
List<ForYouSeed> forYouSeedsOf({
  required Iterable<HistoryEntry> finished,
  required Iterable<HistoryEntry> begun,
  required Iterable<Bookmark> bookmarks,
  required DateTime now,
}) {
  final seeds = <String, ForYouSeed>{};
  void add(ForYouSeed seed) {
    final other = seeds[seed.saved.key];
    if (other == null || other.weight < seed.weight) {
      seeds[seed.saved.key] = seed;
    }
  }

  double aged(double weight, int atMs) {
    final days =
        (now.millisecondsSinceEpoch - atMs) / Duration.millisecondsPerDay;
    return weight * math.pow(0.5, math.max(0, days) / _halfAfterDays);
  }

  final rows = <String, HistoryEntry>{};
  void watched(HistoryEntry row, double weight) {
    final kind = _kindOf(row.contentType);
    if (kind == null) return;
    add(
      ForYouSeed(
        SavedTitle.ofHistory(row),
        kind: kind,
        weight: aged(weight, row.updatedAtMs),
        fromHistory: true,
        tmdbId: row.tmdbId,
        imdbId: _imdbIdOf(row.imdbId, row.titleUrl),
      ),
    );
  }

  for (final row in finished) {
    rows[row.titleUrl] = row;
    watched(row, _finished);
  }
  for (final row in begun) {
    rows[row.titleUrl] = row;
    if (_isPastTheMiddle(row)) watched(row, _pastTheMiddle);
  }
  for (final bookmark in bookmarks) {
    final kind = _kindOf(bookmark.contentType);
    if (kind == null) continue;
    // A bookmark has no ids of its own.
    final row = rows[bookmark.url];
    add(
      ForYouSeed(
        SavedTitle.ofBookmark(bookmark),
        kind: kind,
        weight: aged(_bookmarked, bookmark.addedAtMs),
        fromHistory: false,
        tmdbId: row?.tmdbId,
        imdbId: _imdbIdOf(row?.imdbId, bookmark.url),
      ),
    );
  }
  return seeds.values.toList()..sort((a, b) {
    final byWeight = b.weight.compareTo(a.weight);
    return byWeight != 0 ? byWeight : a.saved.key.compareTo(b.saved.key);
  });
}

/// Whether somebody is past the middle of [row]'s film, or of a series' episode,
/// or further on than its first one.
bool _isPastTheMiddle(HistoryEntry row) =>
    (row.durationMs > 0 && row.positionMs * 2 >= row.durationMs) ||
    (_kindOf(row.contentType) == TmdbKind.tv &&
        ((row.season ?? 1) > 1 || (row.episode ?? 1) > 1));

/// [sent], else [address] where that is IMDb's id, as most add-ons name a title.
String? _imdbIdOf(String? sent, String address) {
  for (final id in [sent?.trim(), address]) {
    if (id != null && _imdbId.hasMatch(id)) return id;
  }
  return null;
}

final RegExp _imdbId = RegExp(r'^tt\d+$');

TmdbKind? _kindOf(String contentType) => switch (contentType) {
  'movie' => TmdbKind.movie,
  'series' || 'anime' => TmdbKind.tv,
  _ => null,
};

/// What a profile knows already: what it has watched or begun, and what it has
/// bookmarked.
///
/// By TMDB's id where one came with the title, and by its name: one left out that
/// only has the name of another costs nothing.
final class ForYouSeen {
  final Set<String> _keys = {};
  final Set<String> _names = {};

  void addRow(HistoryEntry row) =>
      _add(SavedTitle.ofHistory(row), tmdbId: row.tmdbId);

  void addBookmark(Bookmark bookmark) => _add(SavedTitle.ofBookmark(bookmark));

  /// Those of [keys], as [ForYouTitle.key] has them.
  void addKeys(Iterable<String> keys) => _keys.addAll(keys);

  void _add(SavedTitle saved, {int? tmdbId}) {
    if (savedTitleTarget(saved) case TmdbTitle(:final kind, :final id)) {
      _keys.add(ForYouTitle.keyOf(kind, id));
    }
    final kind = _kindOf(saved.contentType);
    if (kind == null) return;
    final isAnime = saved.contentType == MultimediaContentType.anime.name;
    for (final kind in isAnime ? TmdbKind.values : [kind]) {
      if (tmdbId != null) _keys.add(ForYouTitle.keyOf(kind, tmdbId));
      if (_nameOf(saved.title, kind) case final name?) _names.add(name);
    }
  }

  /// Whether it is the title that TMDB lists as [kind] and [id], by any of
  /// [names].
  bool knows(TmdbKind kind, int id, Iterable<String> names) =>
      _keys.contains(ForYouTitle.keyOf(kind, id)) ||
      _names.isNotEmpty &&
          names.any((name) {
            final its = _nameOf(name, kind);
            return its != null && _names.contains(its);
          });

  /// [title] as two writers of it both have it, or null when nothing is left.
  static String? _nameOf(String title, TmdbKind kind) {
    final words = searchWords(
      bareNameOf(title, isFilm: kind == TmdbKind.movie),
    );
    return words.isEmpty ? null : '${kind.name} ${words.join(' ')}';
  }
}
