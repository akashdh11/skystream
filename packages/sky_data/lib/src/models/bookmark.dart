import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:meta/meta.dart';
import 'package:sky_core/sky_core.dart' show redactAddresses;

/// A bookmarked title: what v2's `addToLibrary` stored in `library_box`
/// (`storage_service.dart:149-158`), with the time it was added and the
/// address it was made from.
///
/// The caller stamps [addedAtMs]; the store never reads a clock. Equality
/// covers every field.
@immutable
class Bookmark {
  /// A bookmark of [url]. [legacyKey] is the key v2 would store it under,
  /// [legacyKeyFor] of [url] unless the importer brings the key the Hive box
  /// really held.
  Bookmark({
    required this.url,
    required this.title,
    required this.posterUrl,
    this.bannerUrl,
    this.description,
    required this.contentType,
    this.provider,
    required this.addedAtMs,
    String? legacyKey,
    this.madeFrom,
    this.source,
    this.addonType,
    this.addonRef,
  }) : legacyKey = legacyKey ?? legacyKeyFor(url);

  /// The most characters v2 kept a URL whole as its key. Hive allows keys of up
  /// to 255, and v2 stopped at 250.
  static const int _longestKey = 250;

  /// The key v2 stored a bookmark of [url] under (`_getKey`,
  /// `storage_service.dart:141-144`): the URL itself when it is 250 characters
  /// or fewer, else its md5 in hex. Characters are UTF-16 code units, which is
  /// what `String.length` counts, not code points and not UTF-8 bytes.
  static String legacyKeyFor(String url) => url.length <= _longestKey
      ? url
      : md5.convert(utf8.encode(url)).toString();

  /// The title's URL in full: the key of the bookmark, v2's `url`.
  final String url;

  /// v2's Hive key for the row. v2 listed the library in the order of these
  /// keys.
  final String legacyKey;
  final String title;
  final String posterUrl;
  final String? bannerUrl;
  final String? description;

  /// The string v2 wrote in `type`, `MultimediaContentType.name` (such as
  /// `'series'`), kept as it is.
  final String contentType;
  final String? provider;

  /// When the bookmark was added, in milliseconds since the epoch. v2 kept no
  /// time, so bookmarks imported from v2 share one.
  final int addedAtMs;

  /// The listing address of the card or slide the bookmark was added from: a
  /// second key, by which a browse surface finds the bookmark of a title it
  /// lists (`BookmarkStore.watchMadeFrom`). Null where no listing address
  /// applies, and for a bookmark imported from v2, which kept none, until its
  /// title is opened from a card (`BookmarkStore.noteMadeFrom`).
  final String? madeFrom;

  /// `MultimediaItem.source` of a title that is no provider's: `'tmdb'`,
  /// `'addon'` or `'anilist'`. Null for a provider's title, and for a bookmark
  /// from v2, which kept none.
  final String? source;

  /// The type an add-on lists its title by, as it wrote it.
  final String? addonType;

  /// Which add-on the title was listed by: a ref, never its address, which can
  /// hold a person's key.
  final String? addonRef;

  @override
  bool operator ==(Object other) =>
      other is Bookmark &&
      other.url == url &&
      other.legacyKey == legacyKey &&
      other.title == title &&
      other.posterUrl == posterUrl &&
      other.bannerUrl == bannerUrl &&
      other.description == description &&
      other.contentType == contentType &&
      other.provider == provider &&
      other.addedAtMs == addedAtMs &&
      other.madeFrom == madeFrom &&
      other.source == source &&
      other.addonType == addonType &&
      other.addonRef == addonRef;

  @override
  int get hashCode => Object.hash(
    url,
    legacyKey,
    title,
    posterUrl,
    bannerUrl,
    description,
    contentType,
    provider,
    addedAtMs,
    madeFrom,
    source,
    addonType,
    addonRef,
  );

  /// Every field, with every address in it cut to its host: a title's or a
  /// listing's address can carry a key in its path, which a log's own
  /// redaction cannot see (plan 3D, Ruling 3D-26). [legacyKey] is the URL
  /// itself when it is short, so it is cut too.
  @override
  String toString() => redactAddresses(
    'Bookmark(url: $url, legacyKey: $legacyKey, title: $title, '
    'posterUrl: $posterUrl, bannerUrl: $bannerUrl, '
    'description: $description, contentType: $contentType, '
    'provider: $provider, addedAtMs: $addedAtMs, madeFrom: $madeFrom, '
    'source: $source, addonType: $addonType, addonRef: $addonRef)',
  );
}
