// Plan 5D (Task 5D-7; R12).
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/common/downloads/streams_need_app.dart';

void main() {
  test('an iOS before 26 stops a stream with the app', () {
    for (final (version, needsApp) in [
      ('Version 15.6 (Build 19G71)', true),
      ('Version 18.5 (Build 22F76)', true),
      ('Version 26.0 (Build 23A341)', false),
      ('Version 27.1 (Build 24B80)', false),
      ('', false),
      ('unknown', false),
    ]) {
      expect(isIosWithoutProgress(version), needsApp, reason: version);
    }
  });
}
