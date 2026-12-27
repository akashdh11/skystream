import 'package:drift/drift.dart';

/// One row per bookmarked title, keyed by the title's URL: v2's `library_box`
/// row, `{title, url, posterUrl, bannerUrl, description, type, provider}`
/// (`storage_service.dart:149-158`).
///
/// [legacyKey] is the key v2 stored the row under in Hive: the URL, or its md5
/// above 250 characters. v2 listed the library in the order of those keys, so
/// the importer brings each row's own key, and the order survives the move.
/// Two rows could share a key only if a v2 box were damaged, so it is indexed
/// but not unique.
///
/// [contentType] holds the string v2 wrote in `type` (`MultimediaContentType`'s
/// `name`, such as `'series'`), so a v2 map reads back unchanged. [addedAtMs]
/// is new: v2 kept no time.
///
/// [madeFrom] is the listing address of the card or slide the bookmark was
/// added from, a second key (schema 3, plan 3D): indexed, so that a browse
/// surface finds the bookmark of a title it lists by its own address, with
/// nothing loaded. Several bookmarks can share one. It is null for every
/// bookmark imported from v2, which kept none, and where no listing address
/// applies. It comes after the others because schema 3 added it with `ADD
/// COLUMN`.
///
/// [source], [addonType] and [addonRef] are schema 4's (plan 5A): what opens a
/// title that is no provider's. [source] is `MultimediaItem.source`: `'tmdb'`,
/// `'addon'` or `'anilist'`, and null for a provider's title and for every
/// bookmark imported from v2, whose key says less. [addonRef] names the add-on
/// without its address, which can hold a person's key.
@DataClassName('BookmarkRow')
@TableIndex(name: 'bookmarks_legacy_key', columns: {#legacyKey})
@TableIndex(name: 'bookmarks_made_from', columns: {#madeFrom})
class Bookmarks extends Table {
  TextColumn get url => text()();
  TextColumn get legacyKey => text()();
  TextColumn get title => text()();
  TextColumn get posterUrl => text()();
  TextColumn get bannerUrl => text().nullable()();
  TextColumn get description => text().nullable()();
  TextColumn get contentType => text()();
  TextColumn get provider => text().nullable()();
  IntColumn get addedAtMs => integer()();
  TextColumn get madeFrom => text().nullable()();
  TextColumn get source => text().nullable()();
  TextColumn get addonType => text().nullable()();
  TextColumn get addonRef => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {url};
}
