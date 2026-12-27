import 'package:drift/drift.dart';

/// One row per profile of this device, in the shared database alone (batch 1,
/// part 0). A device without a row has the first profile all the same, without a
/// name.
///
/// [pin] is a `PinRecord` as text: the lock's hash, and the tries that went
/// wrong here. It is never logged, and only the hash ever leaves the device.
@DataClassName('ProfileRow')
class Profiles extends Table {
  TextColumn get id => text()();
  TextColumn get name => text().nullable()();
  TextColumn get picture => text().nullable()();
  IntColumn get position => integer()();
  TextColumn get pin => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}
