import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart' show ImportMissing, ImportStep;
import 'package:skystream/common/app_info/left_in_v2.dart';

void main() {
  test('names what is missing in the order of the import, then what has to be '
      'installed again and what the system had lost', () {
    expect(wordsForMissing(const ImportMissing()), isEmpty);
    expect(
      wordsForMissing(
        const ImportMissing(
          steps: {ImportStep.downloads, ImportStep.history},
          extensionsToInstall: 3,
          signInsLost: true,
        ),
      ),
      [
        'watch history',
        'downloads',
        'extensions to install again: 3',
        'sign-ins that the system had lost',
      ],
    );
  });

  test('has a word of its own for each part', () {
    final words = wordsForMissing(
      ImportMissing(steps: ImportStep.values.toSet()),
    );
    expect(words.toSet(), hasLength(ImportStep.values.length));
  });
}
