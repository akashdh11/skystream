import 'package:drift/drift.dart';

/// One row per Home provider whose home was kept, so that Home can show it on
/// the next start before the provider answers again (plan 3D, Ruling 3D-2).
///
/// [providerId] is the key: the provider's id in the Home-providers view.
/// [plugin] is the `ExtensionId.key` of the plugin that serves it.
/// [savedAtMs] is when the home was saved, in milliseconds since the epoch,
/// and [version] names the encoding of [body], the home's sections as the
/// snapshot store wrote them.
///
/// **The body is the last column, on purpose,** as in `HttpCacheEntries`: a
/// body of more than about 4 KiB continues on overflow pages, and a column
/// declared after it could only be reached by following them.
///
/// The table holds four rows at most, so it has no index but its key.
@DataClassName('HomeSnapshotRow')
class HomeSnapshots extends Table {
  TextColumn get providerId => text()(); // the Home-providers view's id
  TextColumn get plugin => text()(); // its plugin's ExtensionId.key
  IntColumn get savedAtMs => integer()();
  IntColumn get version => integer()(); // the body's encoding
  BlobColumn get body => blob()(); // last: the large column

  @override
  Set<Column<Object>> get primaryKey => {providerId};
}
