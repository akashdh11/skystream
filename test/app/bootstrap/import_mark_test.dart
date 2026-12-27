// The mark of an import that is running (plan 7A, R4): a file, so that a start
// after a full device knows whether the last run was cut off.
library;

import 'dart:async' show unawaited;
import 'dart:io';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:skystream/app/bootstrap/import_mark.dart';

void main() {
  late Directory support;

  setUp(() {
    support = Directory.systemTemp.createTempSync('import_mark_test_');
    addTearDown(() => support.deleteSync(recursive: true));
  });

  test('it is there from put to take, for whoever asks later', () async {
    final mark = ImportMark(support);
    expect(mark.isThere, isFalse);
    await mark.put();
    await mark.put();
    expect(ImportMark(support).isThere, isTrue);
    expect(File(p.join(support.path, 'v2_import_running')).lengthSync(), 0);
    await mark.take();
    await mark.take();
    expect(ImportMark(support).isThere, isFalse);
    expect(support.listSync(), isEmpty);
  });

  test('they come in the order they were asked for', () async {
    final mark = ImportMark(support);
    unawaited(mark.put());
    await mark.take();
    expect(mark.isThere, isFalse);
    unawaited(mark.take());
    await mark.put();
    expect(mark.isThere, isTrue);
  });

  test('a folder that refuses fails nobody', () async {
    final printing = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {};
    addTearDown(() => debugPrint = printing);
    final mark = ImportMark(Directory(p.join(support.path, 'gone')));
    await mark.put();
    expect(mark.isThere, isFalse);
    await mark.take();
  });
}
