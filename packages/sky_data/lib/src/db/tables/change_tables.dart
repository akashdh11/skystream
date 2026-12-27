import 'package:drift/drift.dart';

/// One row per thing of a person's that was changed or deleted on this device,
/// or that a sync brought: what a backup and a sync need to know besides the
/// thing itself (batch 1, part 0). `ChangeLog` alone writes it, in the
/// transaction that changes the thing.
///
/// What was there before schema 6 and hasn't changed since has none: its own row
/// says when it was changed, as well as anything does. Pruning takes a thing's
/// mark with it, and an import, a reset and a "Clear cache" make none.
///
/// [seq] is new with each write of a row and grows for good, so "changed since"
/// is a number, whatever the clock did. [kind] is a `PortableKind`'s name, and
/// [key] a record's key.
///
/// [changedAtMs] decides which of two devices' changes stands. [merged] says that
/// another device's stands here: it isn't sent back.
///
/// [seen] is for what is shared and has no marks of its own making, as the
/// settings: a hash of what it was at the last look.
///
/// [backup] says that the last backup did this, and nobody has touched it since
/// (`BackupNote`).
@DataClassName('ChangeMarkRow')
class ChangeMarks extends Table {
  IntColumn get seq => integer().autoIncrement()();
  TextColumn get kind => text()();
  TextColumn get key => text()();
  IntColumn get changedAtMs => integer()();
  BoolColumn get deleted => boolean()();
  BoolColumn get merged => boolean().withDefault(const Constant(false))();
  TextColumn get seen => text().nullable()();
  TextColumn get backup => text().nullable()();

  @override
  List<Set<Column<Object>>> get uniqueKeys => [
    {kind, key},
  ];
}
