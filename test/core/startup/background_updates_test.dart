import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/core/startup/background_updates.dart';

void main() {
  test('the launch updates in the background unless the define says not '
      'to', () {
    expect(backgroundUpdatesWanted(noBackgroundUpdates: false), isTrue);
    expect(backgroundUpdatesWanted(noBackgroundUpdates: true), isFalse);
  });

  test('the define is off unless a build passes it', () {
    // `flutter test` passes no define: a viewer's build updates as ever.
    expect(kNoBackgroundUpdates, isFalse);
  });

  // A source guard, and honest about it. v2's main.dart started the app's
  // update check and the extensions' updates behind this gate. Phase 1's
  // start-up (lib/main.dart and lib/app/) starts neither, so the guard pins
  // that: an update a later phase starts at launch names the gate in the file
  // that starts it.
  test('the launch starts no update outside the gate', () {
    final starts = RegExp(
      r'checkAppUpdates|checkExtensionsUpdates|checkForUpdates|'
      r'updateAllExtensions|runExtensionUpdates',
    );
    final files = [
      File('lib/main.dart'),
      ...Directory('lib/app')
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'))
          .where((f) => !f.path.endsWith('.g.dart')),
    ];
    expect(files.length, greaterThan(1), reason: 'the start-up was scanned');
    for (final file in files) {
      final source = file.readAsStringSync();
      if (!starts.hasMatch(source)) continue;
      expect(
        source,
        contains('backgroundUpdatesWanted('),
        reason: '${file.path} starts an update at launch without the gate',
      );
    }
  });
}
