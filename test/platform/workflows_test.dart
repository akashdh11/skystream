/// What `jobRuns` and `matrixPicker` read from a workflow, on fixture workflows
/// written to a scratch folder.
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'support/workflows.dart';

void main() {
  late Directory scratch;
  setUp(() => scratch = Directory.systemTemp.createTempSync('workflows_'));
  tearDown(() => scratch.deleteSync(recursive: true));

  /// Writes [yaml] as a workflow and returns its path.
  String workflow(String yaml) {
    final file = File('${scratch.path}/workflow.yml')..writeAsStringSync(yaml);
    return file.path;
  }

  group('jobRuns', () {
    test('returns each run and the emulator runner script, in step order', () {
      final path = workflow('''
jobs:
  build:
    steps:
      - uses: actions/checkout@v7
      - run: first
      - uses: reactivecircus/android-emulator-runner@v2
        with:
          script: second
      - name: Third
        run: third
  other:
    steps:
      - run: elsewhere
''');
      expect(jobRuns(path, 'build'), ['first', 'second', 'third']);
    });

    test('drops full-line shell comments and keeps the commands', () {
      final path = workflow(r'''
jobs:
  build:
    steps:
      - run: |
          # flutter build apk --flavor production
          flutter build apk # --flavor production
              # an indented comment
          abi="${f#app-}"
      - uses: reactivecircus/android-emulator-runner@v2
        with:
          script: |
            # flutter test --flavor preview
            flutter test
''');
      expect(jobRuns(path, 'build'), [
        'flutter build apk # --flavor production\n'
            r'abi="${f#app-}"'
            '\n',
        'flutter test\n',
      ]);
    });

    test(
      'throws for a job the workflow does not have, naming the ones it has',
      () {
        final path = workflow('''
jobs:
  a:
    steps: []
  b:
    steps: []
''');
        expect(
          () => jobRuns(path, 'c'),
          throwsA(
            isA<StateError>().having(
              (e) => e.message,
              'message',
              contains('its jobs are a, b'),
            ),
          ),
        );
      },
    );
  });

  group('matrixPicker', () {
    test('returns the one script that holds the matrix JSON', () {
      final path = workflow(r'''
jobs:
  changes:
    steps:
      - run: |
          # the matrix below has a "build": key for each platform
          echo picking
      - run: |
          ANDROID='{"name":"Android","build":"flutter build apk"}'
''');
      expect(matrixPicker(path), contains('"build":"flutter build apk"'));
    });

    test('throws unless exactly one script holds it', () {
      final path = workflow('''
jobs:
  changes:
    steps:
      - run: echo picking
''');
      expect(() => matrixPicker(path), throwsStateError);
    });
  });

  group('matrixEntry', () {
    test('decodes the entry assigned to the name, and no other', () {
      final path = workflow(r'''
jobs:
  changes:
    steps:
      - run: |
          MACOS='{"name":"macOS","build":"flutter build macos","out":"a"}'
          # MACOS='{"name":"commented out"}'
          MACOS_X64='{"name":"macOS-x64","build":"xcodebuild","out":"b"}'
          FULL="[$MACOS,$MACOS_X64]"
''');
      expect(matrixEntry(path, 'MACOS'), {
        'name': 'macOS',
        'build': 'flutter build macos',
        'out': 'a',
      });
      expect(matrixEntry(path, 'MACOS_X64')['build'], 'xcodebuild');
    });

    test('throws for a name the script does not assign', () {
      final path = workflow('''
jobs:
  changes:
    steps:
      - run: |
          MACOS='{"name":"macOS","build":"flutter build macos"}'
''');
      expect(
        () => matrixEntry(path, 'IOS'),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            contains('assign IOS once, found 0'),
          ),
        ),
      );
    });
  });
}
