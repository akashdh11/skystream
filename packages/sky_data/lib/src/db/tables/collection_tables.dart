import 'package:drift/drift.dart';

/// One row per collection that a person made of their bookmarks (batch 1, part
/// 12). [id] is made at random, so that two devices never give the same.
/// [position] is its place among them.
@DataClassName('CollectionRow')
class Collections extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  IntColumn get position => integer()();
  IntColumn get madeAtMs => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// One row per title in a collection, by its bookmark's address ([titleUrl]).
/// [position] is the title's place in it.
///
/// There is no foreign key: a sync may bring the title before its collection or
/// its bookmark. The store shows neither a title without a bookmark nor one whose
/// collection isn't there, and takes both out in code.
@DataClassName('CollectionTitleRow')
@TableIndex(name: 'collection_titles_title_url', columns: {#titleUrl})
class CollectionTitles extends Table {
  TextColumn get collectionId => text()();
  TextColumn get titleUrl => text()();
  IntColumn get position => integer()();
  IntColumn get addedAtMs => integer()();

  @override
  Set<Column<Object>> get primaryKey => {collectionId, titleUrl};
}
