import 'package:drift/drift.dart';

/// One row per step of the v2 import, keyed by the step's name
/// (`ImportStep.name`): how far the step got, at which [version] of the
/// importer.
///
/// [state] is `done` once the step has finished. A step writes its rows and
/// its `done` row in one transaction, so a step that was killed half-way has
/// neither, and runs again whole. Before that, the row records the step's
/// reads: `reading` from the start of a read of its box until a read
/// succeeds, `writing` once one has.
///
/// [parseAttempts] counts the reads of the step's box that were started and
/// never returned: the importer adds one before each read, puts it back to 0
/// when a read succeeds, and takes back only its own one when a read returns
/// a failure, so that a failed read followed by one that ends the app still
/// counts (1I Ruling 41). A read that ended the app (the system killed it, out
/// of memory) leaves it raised, and a step that starts with three such reads
/// is recorded `done`, unread, so that one box cannot stop every launch
/// (1I Rulings 34 and 39).
///
/// [outcome] is how the read of the box went (`BoxReadOutcome.name`), null
/// until it is known. The counts, [verified] and the notes are those of the
/// step's report, so a later run can report a step it did not run again.
///
/// [notesJson] is the report's notes as a JSON array of strings. It is the
/// last column, on purpose: SQLite keeps a row's columns in the order they are
/// declared, and a long text continues on overflow pages, so a column declared
/// after it can only be reached by following them (1I Ruling 29).
@DataClassName('ImportCheckpointRow')
class ImportCheckpoints extends Table {
  TextColumn get step => text()();
  IntColumn get version => integer()();
  TextColumn get state => text()();
  TextColumn get outcome => text().nullable()();
  IntColumn get readCount => integer()();
  IntColumn get writtenCount => integer()();
  IntColumn get skippedCount => integer()();
  IntColumn get prunedCount => integer()();
  BoolColumn get verified => boolean()();
  IntColumn get parseAttempts => integer().withDefault(const Constant(0))();
  IntColumn get updatedAtMs => integer()();
  TextColumn get notesJson => text()();

  @override
  Set<Column<Object>> get primaryKey => {step};
}
