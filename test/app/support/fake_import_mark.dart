import 'package:flutter_test/flutter_test.dart' show Fake;
import 'package:skystream/app/bootstrap/import_mark.dart';

/// The mark of a run of the v2 import, in memory: the app's is a file, and a
/// widget test's fake time never gets to a real file's answer.
final class FakeImportMark extends Fake implements ImportMark {
  FakeImportMark({required this.isThere});

  /// As a device has it whose earlier launches [prefs] count: they were cut off.
  FakeImportMark.of(Map<String, Object> prefs)
    : isThere = prefs.containsKey('v2_import_interrupted_launches');

  @override
  bool isThere;

  @override
  Future<void> put() async => isThere = true;

  @override
  Future<void> take() async => isThere = false;
}
