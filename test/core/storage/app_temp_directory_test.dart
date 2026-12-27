import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:skystream/core/storage/app_temp_directory.dart';

/// The temporary directory of Linux (/tmp), macOS ($TMPDIR: the app isn't
/// sandboxed) and Windows (%TEMP%) is shared with every program the person
/// runs. Version 2 deleted that whole directory with its cache, and other
/// programs' sockets, locks and unfinished downloads went with it. The app
/// keeps its temporary files in a folder of its own, and `earlierTempFiles`
/// deletes only what is there.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory root;
  late Directory temp; // the platform's temporary directory
  late Directory cache; // the app's cache directory

  setUp(() {
    root = Directory.systemTemp.createTempSync('app_temp');
    temp = Directory(p.join(root.path, 'tmp'))..createSync();
    cache = Directory(p.join(root.path, 'cache'))..createSync();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (call) async => switch (call.method) {
            'getTemporaryDirectory' => temp.path,
            'getApplicationCacheDirectory' => cache.path,
            _ => p.join(root.path, 'other'),
          },
        );
  });

  tearDown(() {
    debugTempIsShared = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          null,
        );
    root.deleteSync(recursive: true);
  });

  test('on a desktop, the temporary files go to a folder of their own in the '
      "app's cache directory", () async {
    debugTempIsShared = true;

    expect((await appTempDirectory()).path, p.join(cache.path, 'temp'));
    expect(Directory(p.join(cache.path, 'temp')).existsSync(), isTrue);
    expect(temp.listSync(), isEmpty);
  });

  test("on Android and iOS the temporary directory is the app's own, and is "
      'used whole', () async {
    debugTempIsShared = false;

    expect((await appTempDirectory()).path, temp.path);
  });

  test(
    'lib/ reaches the temporary directory only through appTempDirectory',
    () {
      final lib = Directory('lib');
      expect(
        lib.existsSync(),
        isTrue,
        reason: 'run this from the package root',
      );
      final offenders = <String>[];
      for (final file in lib.listSync(recursive: true).whereType<File>()) {
        if (!file.path.endsWith('.dart') || file.path.endsWith('.g.dart')) {
          continue;
        }
        if (p.basename(file.path) == 'app_temp_directory.dart') continue;
        final source = file.readAsStringSync();
        if (source.contains('getTemporaryDirectory(') ||
            source.contains('Directory.systemTemp')) {
          offenders.add(file.path);
        }
      }
      expect(offenders, isEmpty);
    },
  );
}
