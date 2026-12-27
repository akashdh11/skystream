import 'package:drift/drift.dart' show QueryRow;

import 'dart:convert' show latin1;
import 'dart:io';

import 'package:sky_data/sky_data.dart';

/// The columns of the whole database that hold [text] anywhere, each once and
/// as `table.column`: what to say of an address that is where it mustn't be,
/// since the address itself is never shown.
///
/// It asks the file for its tables, so a new one is looked through too, and
/// takes bytes as text.
Future<Set<String>> columnsHolding(AppDatabase db, String text) async {
  final tables = await db
      .customSelect("SELECT name FROM sqlite_master WHERE type = 'table'")
      .get();
  bool holds(Object? value) => switch (value) {
    final String words => words.contains(text),
    final List<int> bytes => latin1.decode(bytes).contains(text),
    _ => false,
  };
  return {
    for (final QueryRow(data: {'name': String table}) in tables)
      for (final row in await db.customSelect('SELECT * FROM "$table"').get())
        for (final MapEntry(key: column, :value) in row.data.entries)
          if (holds(value)) '$table.$column',
  };
}

/// Every row of [table] as text, in the order of its key: to ask whether
/// anything changed. Compare two of them, and never print one.
Future<String> rowsText(AppDatabase db, String table) async => [
  for (final row
      in await db.customSelect('SELECT * FROM $table ORDER BY 1, 2').get())
    '${row.data}',
].join('\n');

/// Whether [db]'s file, or the log beside it, holds [text] in any byte of it,
/// also where no row is any more. [db] is one that a file lies under.
Future<bool> isOnDisk(AppDatabase db, String text) async {
  final names = await db.customSelect('PRAGMA database_list').get();
  final path = names.first.read<String>('file');
  return [path, '$path-wal']
      .map(File.new)
      .any(
        (file) =>
            file.existsSync() &&
            latin1.decode(file.readAsBytesSync()).contains(text),
      );
}
