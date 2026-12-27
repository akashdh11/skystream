// v2's import with 1,000 downloads, on a device (plan 5A, task 5A-11). The files
// that v2 and its downloader leave behind are written into a folder of the
// suite's own: 1,000 record files with their headers, the box with their titles,
// Android's preferences with those that ran, 40 parts, and a small file for each
// finished one. Then the app's importer brings them into a new database. No app
// starts, and the preview app's own data isn't touched.
//
// The import runs up to three times, each into a database of its own, and stops at
// the first run that holds the UI isolate for less than a frame:
// - library_import.ui_max_gap_ms: the longest the UI isolate was held in the best
//   of them, as a busy host makes the others worse;
// - library_import.seconds: how long the slowest took, reported and not judged. It
//   goes on behind start-up's migration screen, which counts the downloads.
//
// The driver, test_driver/perf_driver.dart, writes the reported metrics to
// build/perf/ for tool/perf/compare.dart. The live binding's default timeout is
// Timeout.none, so the test passes its own.
//
// It runs only through `flutter drive`, with the flags of library_idle_test:
//
// ```
// flutter drive --profile --flavor preview \
//   --dart-define=SKYSTREAM_CHANNEL=preview --no-dds --keep-app-running \
//   --driver test_driver/perf_driver.dart \
//   --target integration_test/perf/library_import_test.dart -d SERIAL
// adb -s SERIAL shell am force-stop dev.akash.skystream.preview
// ```

import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter/widgets.dart' show SizedBox;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart' show getTemporaryDirectory;
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:sky_core/sky_core.dart' show DownloadPhase;
import 'package:sky_data/sky_data.dart'
    show
        AppDatabase,
        DownloadRecordStore,
        ImportStep,
        Preferences,
        SecretCopies,
        V2DownloadFolders,
        V2Importer,
        V2TaskStatus;
import 'package:sky_test/sky_test.dart' show lowestMaxGap;

import '../../packages/sky_data/test/support/hive_fixtures.dart'
    show writeHiveBox;
import '../../packages/sky_data/test/support/v2_downloads.dart';
import '../support/memory_secure_store.dart';
import 'support/perf_binding.dart';
import 'support/perf_report.dart';

const _count = 1000;
const _runs = 3;

void main() {
  final binding = PerfBinding.ensureInitialized();

  testWidgets("v2's import with 1,000 downloads leaves the app free", (
    tester,
  ) async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final root = Directory(
      p.join((await getTemporaryDirectory()).path, 'library_import'),
    );
    if (root.existsSync()) root.deleteSync(recursive: true);
    root.createSync(recursive: true);
    // Nothing is drawn while it runs, but the device has to be set up as for
    // every other suite.
    await tester.pumpWidget(const SizedBox.shrink());
    expectAnimationsOn(tester, find.byType(SizedBox));
    final before = SharedPreferencesAsyncPlatform.instance;
    final databases = <AppDatabase>[];
    try {
      final folders = await _writeV2(root);
      // Each run imports into a database of its own, open as the app's is.
      for (var i = 0; i < _runs; i++) {
        final database = AppDatabase.open(File(p.join(root.path, 'new_$i.db')));
        databases.add(database);
        await database.customSelect('SELECT 1').get();
      }
      var ran = 0;
      var slowest = Duration.zero;
      final gap = await lowestMaxGap(() async {
        SharedPreferencesAsyncPlatform.instance =
            InMemorySharedPreferencesAsync.empty();
        final prefs = await Preferences.open();
        final importer = V2Importer(
          db: databases[ran++],
          prefs: prefs,
          secure: MemorySecureStore(),
          copies: SecretCopies.among(prefs),
          v2Directory: Directory(folders.support),
          downloadFolders: () async => folders,
          log: (_, _) {},
        );
        final clock = Stopwatch()..start();
        final step = (await importer.run()).steps[ImportStep.downloads]!;
        if (clock.elapsed > slowest) slowest = clock.elapsed;
        expect((step.read, step.skipped, step.verified), (_count, 0, true));
      }, attempts: _runs);
      final done = [
        for (final row in await DownloadRecordStore(databases[ran - 1]).all())
          if (row.phase == DownloadPhase.done) row.taskId,
      ];
      expect(done, hasLength(_count ~/ V2TaskStatus.values.length));
      reportPerf(binding, 'library_import', {
        'ui_max_gap_ms': gap.inMicroseconds / 1000,
        'seconds': slowest.inMilliseconds / 1000,
      });
    } finally {
      SharedPreferencesAsyncPlatform.instance = before;
      for (final database in databases) {
        await database.close();
      }
      root.deleteSync(recursive: true);
    }
  }, timeout: const Timeout(Duration(minutes: 10)));
}

/// Writes what v2 leaves of [_count] downloads into [root], the eight states of
/// its downloader in turn, and gives the folders they are in.
Future<V2DownloadFolders> _writeV2(Directory root) async {
  final films = p.join(root.path, 'Download');
  final data = p.join(root.path, 'dev.example.v2');
  final folders = androidFolders(data: data, downloads: [films]);
  Directory(p.join(data, 'cache')).createSync(recursive: true);
  Directory(folders.support).createSync(recursive: true);
  final running = <String, Map<String, Object?>>{};
  final records = <Map<String, Object?>>[];
  final box = <String, Object?>{};
  for (var i = 0; i < _count; i++) {
    final path = p.join(films, 'Skystream', 'Film $i', 'Film $i.mkv');
    final task = v2Task(
      '$i',
      path: path,
      more: {
        'headers': {'Cookie': 'made-up=${'x' * 400}'},
      },
    );
    final status = V2TaskStatus.values[i % V2TaskStatus.values.length];
    records.add(v2Record(task, status));
    if (status == V2TaskStatus.running) running['$i'] = task;
    if (status == V2TaskStatus.complete) v2File(path);
    box['$i'] = v2BoxFilm('Film $i');
  }
  writeV2Files(folders, records: records);
  File(folders.preferences!)
    ..createSync(recursive: true)
    ..writeAsStringSync(v2Preferences(running: running));
  for (var i = 0; i < 40; i++) {
    v2File(p.join(data, 'cache', v2Part(i)));
  }
  await writeHiveBox(Directory(folders.support), 'download_metadata_box', box);
  return folders;
}
