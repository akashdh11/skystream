import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_test/goldens.dart' show NearGoldenComparator;

import 'flutter_test_config.dart';

/// What a test that draws a picture calls. It never stands here with its
/// bracket: tool/goldens.sh would take this file for one of them.
const _draws = 'matchesGoldenFile';

void main() {
  test("the app's goldens are compared nearly, beside their test file", () {
    expect(
      goldenFileComparator,
      isA<NearGoldenComparator>().having(
        (comparator) => comparator.basedir,
        'basedir',
        Directory('test').absolute.uri,
      ),
    );
  });

  // They are skipped unless someone draws them, so nothing else would show it.
  test("the player's pictures keep Flutter's own comparator", () async {
    final pictures = Directory('test/features/player')
        .listSync(recursive: true)
        .whereType<File>()
        .where(
          (file) =>
              file.path.endsWith('_test.dart') &&
              file.readAsStringSync().contains('$_draws('),
        );
    expect(pictures, isNotEmpty);

    final mine = goldenFileComparator;
    addTearDown(() => goldenFileComparator = mine);
    for (final file in pictures) {
      final flutters = LocalFileComparator(file.absolute.uri);
      goldenFileComparator = flutters;
      GoldenFileComparator? during;
      await testExecutable(() => during = goldenFileComparator);
      expect(during, same(flutters), reason: file.path);
    }
  });
}
