/// What the card that opened a title page showed, handed to that page (plan
/// 4A, contract 4), so that its first frame shows the same.
library;

import 'package:flutter/foundation.dart' show immutable;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart'
    show MultimediaContentType, TitleTarget, TmdbKind;
import 'package:sky_data/sky_data.dart' show Bookmark, HistoryEntry;
import 'package:skystream/common/browse/browse_item.dart';
import 'package:skystream/common/browse/left_place.dart';
import 'package:skystream/common/metadata/title_ids.dart' show KnownTitle;
import 'package:skystream/common/tracking/synced_item.dart' show SyncedItem;

part 'title_seeds.g.dart';

/// What a card knew of the title it opened: its [item], and what a card of the
/// history or of the synced row knows beside it.
///
/// A target travels in the page's location and so carries no art (see
/// [TitleTarget]). This does, and stays in memory.
///
/// A hand-written value (Ruling 2J-11): equal by every field. [toString] names
/// the [item] as it names itself, by title and target, and nothing else.
@immutable
final class TitleSeed {
  const TitleSeed(
    this.item, {
    this.episode,
    this.isAsked = false,
    this.left,
    this.tmdbId,
    this.imdbId,
    this.known,
  });

  /// What a card of the watch history shows: [row], opened at [target].
  ///
  /// A blank address or id is none, and a type the app doesn't know is none.
  /// The row's episode isn't taken: the page reads the history itself, which
  /// may have moved on since the card was drawn.
  factory TitleSeed.ofHistory(HistoryEntry row, TitleTarget target) =>
      TitleSeed(
        BrowseItem(
          title: row.title,
          target: target,
          posterUrl: _given(row.posterUrl),
          backdropUrl: _given(row.bannerUrl),
          type: _contentTypes[row.contentType],
        ),
        tmdbId: row.tmdbId,
        imdbId: _given(row.imdbId),
      );

  /// What a card of the bookmarks shows: [bookmark], opened at [target].
  ///
  /// A blank address is none, and a type the app doesn't know is none.
  factory TitleSeed.ofBookmark(Bookmark bookmark, TitleTarget target) =>
      TitleSeed(
        BrowseItem(
          title: bookmark.title,
          target: target,
          posterUrl: _given(bookmark.posterUrl),
          backdropUrl: _given(bookmark.bannerUrl),
          type: _contentTypes[bookmark.contentType],
        ),
      );

  /// What a card of the synced row shows, with the episode Trakt holds when
  /// [synced] names both its season and its number: this device's own history
  /// may not know it.
  factory TitleSeed.ofSynced(SyncedItem synced) {
    final SyncedItem(:target, :season, :episode) = synced;
    return TitleSeed(
      BrowseItem(
        title: synced.title,
        target: target,
        posterUrl: _given(synced.posterUrl),
        type: switch (target.kind) {
          TmdbKind.movie => MultimediaContentType.movie,
          TmdbKind.tv => MultimediaContentType.series,
        },
      ),
      episode: season == null || episode == null
          ? null
          : (season: season, episode: episode),
      tmdbId: target.id,
      imdbId: synced.imdbId,
    );
  }

  /// The title as its card showed it: its name, its art, its type, its year
  /// and its score, as far as the card knew them.
  final BrowseItem item;

  /// The episode the card stands for, which Play goes on with, or null when it
  /// stands for the title.
  final ({int season, int episode})? episode;

  /// Whether somebody asked for exactly this, from another device say: a page
  /// opened to play then plays [episode], or the film where that is null, whatever
  /// the history says; and nothing where the title hasn't that.
  final bool isAsked;

  /// Where the one who asked for it had left it, on a phone say: it begins there,
  /// unless it was watched here since. Null where they had not begun it.
  final LeftPlace? left;

  /// This one, [left] there by whoever asks for it.
  TitleSeed leftAt(LeftPlace? left) => TitleSeed(
    item,
    episode: episode,
    isAsked: isAsked,
    left: left,
    tmdbId: tmdbId,
    imdbId: imdbId,
    known: known,
  );

  /// The title's TMDB id, or null when the card didn't know it.
  final int? tmdbId;

  /// The title's IMDb id, or null when the card didn't know it.
  final String? imdbId;

  /// The title of TMDB's on whose page the card stood, for an extension's: what is played
  /// there goes under its number, where it is surely that title (`idsOfKnown`).
  final KnownTitle? known;

  @override
  bool operator ==(Object other) =>
      other is TitleSeed &&
      other.item == item &&
      other.episode == episode &&
      other.isAsked == isAsked &&
      other.left == left &&
      other.tmdbId == tmdbId &&
      other.imdbId == imdbId &&
      other.known == known;

  @override
  int get hashCode =>
      Object.hash(item, episode, isAsked, left, tmdbId, imdbId, known);

  @override
  String toString() => 'TitleSeed($item)';
}

/// The seed of the title page that opens next: whoever opens a title puts the
/// card's here just before, and the page takes it as it is first built.
///
/// ```dart
/// ref.read(titleSeedsProvider).put(TitleSeed(item));
/// ref.read(appNavigatorProvider).openTitle(item.target);
/// ```
///
/// One at a time, the last: a seed put replaces the one before. A page that
/// comes back from its location after a restart finds none, and shows the
/// target's name until its details are there.
final class TitleSeeds {
  /// The seed held, or null for none.
  TitleSeed? _seed;

  /// The target of [_seed] as its page will read it: a location leaves out
  /// what is blank ([TitleTarget.toQuery]), so it can differ from the card's.
  /// Null too for a target no location carries, whose page never opens.
  TitleTarget? _target;

  /// Holds [seed] for the page of its item's target, in place of any seed held
  /// before.
  void put(TitleSeed seed) {
    _seed = seed;
    _target = TitleTarget.fromQuery(seed.item.target.toQuery());
  }

  /// The seed held for [target], the page's own as its location gave it, let
  /// go as it is given; null for any other target, the seed held kept for its
  /// own.
  TitleSeed? take(TitleTarget target) {
    if (_target != target) return null;
    final seed = _seed;
    _seed = null;
    _target = null;
    return seed;
  }
}

/// The app's title seeds, for the session (keep-alive): a seed put before a
/// page opens is there when the page is built.
@Riverpod(keepAlive: true)
TitleSeeds titleSeeds(Ref ref) => TitleSeeds();

/// The content types by name, as a history row stores them.
final Map<String, MultimediaContentType> _contentTypes = MultimediaContentType
    .values
    .asNameMap();

/// [text], or null for none: a blank address is none, which the kit would
/// fetch, and so is a blank id, which a row that came from v2 can hold.
String? _given(String? text) =>
    text == null || text.trim().isEmpty ? null : text;
