import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_data/sky_data.dart';

/// A database file on its background isolate, as the app opens it, in a
/// temporary directory of its own named [name]. Call it inside a test: the
/// database is closed and the directory deleted when the test ends.
AppDatabase openFile(String name) {
  final dir = Directory.systemTemp.createTempSync('sky_data_test_');
  addTearDown(() => dir.deleteSync(recursive: true));
  final file = AppDatabase.open(File(p.join(dir.path, name)));
  addTearDown(file.close); // tear-downs run last first: closed, then deleted
  return file;
}
