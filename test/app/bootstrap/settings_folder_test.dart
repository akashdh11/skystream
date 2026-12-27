// The folder that holds the settings is its owner's alone (plan 6E, the first
// condition of ruling 6E-R5): they can hold plain copies of secrets.
//
// It needs no device. Its cases work on real folders and with the system's own
// chmod, so each holds for the file system it runs on: this Mac's, and the
// Ubuntu VM's in a round. The last case asks the settings' own plugins, and
// runs on Linux only. A host test starts without the plugins that Flutter
// registers in an app, so it registers those two itself.
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
// It comes with path_provider, as in the app.
// ignore: depend_on_referenced_packages
import 'package:path_provider_linux/path_provider_linux.dart'
    show PathProviderLinux;
// It comes with shared_preferences, as in the app.
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_linux/shared_preferences_linux.dart'
    show SharedPreferencesLinux;
import 'package:sky_data/sky_data.dart' show Preferences;
import 'package:skystream/app/bootstrap/settings_folder.dart';
import 'package:skystream/common/data/data_providers.dart'
    show appSupportDirectoryProvider;
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:talker/talker.dart' show LogLevel;

import '../../support/test_logging.dart';

/// 0700, 0755 and 0775.
const int _private = 0x1C0;
const int _readable = 0x1ED;
const int _groupWritable = 0x1FD;

int _modeOf(Directory folder) => folder.statSync().mode & 0x1FF;

void _setMode(Directory folder, int mode) {
  final result = Process.runSync('chmod', [mode.toRadixString(8), folder.path]);
  expect(result.exitCode, 0);
  expect(_modeOf(folder), mode);
}

void main() {
  late Directory folder;

  setUp(() {
    final parent = Directory.systemTemp.createTempSync('settings_folder_');
    addTearDown(() => parent.deleteSync(recursive: true));
    // Made as the settings' plugin makes it, with the system's default mode.
    folder = Directory(p.join(parent.path, 'support'))..createSync();
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final printing = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {};
    addTearDown(() => debugPrint = printing);
    talker.cleanHistory();
    addTearDown(talker.cleanHistory);
  });

  /// What start-up does about the settings in [support].
  Future<void> startUp({Directory? support}) {
    final container = ProviderContainer(
      overrides: [
        if (support != null)
          appSupportDirectoryProvider.overrideWithValue(support),
      ],
    );
    addTearDown(container.dispose);
    return container.read(settingsFolderPrivateProvider.future);
  }

  group('the settings folder', () {
    for (final mode in [_readable, _groupWritable]) {
      test('of mode ${mode.toRadixString(8)} is private afterwards, and its '
          'files are as they were', () async {
        final file = File(p.join(folder.path, 'settings.json'))
          ..writeAsStringSync('as it was');
        _setMode(folder, mode);

        await startUp(support: folder);

        expect(_modeOf(folder), _private);
        expect(file.readAsStringSync(), 'as it was');
        file.writeAsStringSync('changed');
        expect(file.readAsStringSync(), 'changed');
        expect(talker.history, isEmpty);
      });
    }

    test("of the system's default mode is private afterwards", () async {
      await startUp(support: folder);
      expect(_modeOf(folder), _private);
      expect(talker.history, isEmpty);
    });

    test('that is private already starts no process', () async {
      _setMode(folder, _private);
      await keepFolderPrivate(
        folder,
        run: (_, _) => fail('a process was started'),
      );
      expect(_modeOf(folder), _private);
      expect(talker.history, isEmpty);
    });

    test('is made private by one process, once', () async {
      _setMode(folder, _readable);
      final started = <List<String>>[];
      Future<ProcessResult> run(String executable, List<String> arguments) {
        started.add([executable, ...arguments]);
        return Process.run(executable, arguments);
      }

      await keepFolderPrivate(folder, run: run);
      await keepFolderPrivate(folder, run: run);
      expect(started, [
        ['chmod', '700', folder.path],
      ]);
    });

    // What goes wrong, and the kind of failure the one warning names. Nothing
    // else comes of it, and the line says no path.
    final failures =
        <
          String,
          (
            String kind,
            Future<ProcessResult> Function(String, List<String>) run,
          )
        >{
          'that refuses': (
            'ProcessException',
            (_, _) async => ProcessResult(0, 1, '', 'not permitted'),
          ),
          'on a system without chmod': (
            'ProcessException',
            (executable, arguments) async =>
                throw ProcessException(executable, arguments, 'not found', 2),
          ),
          'on a file system without modes, which says yes and changes nothing':
              (
                'FileSystemException',
                (_, _) async => ProcessResult(0, 0, '', ''),
              ),
        };
    for (final MapEntry(key: what, value: (kind, run)) in failures.entries) {
      test('$what is a warning', () async {
        _setMode(folder, _readable);
        await keepFolderPrivate(folder, run: run);
        expect(loggedMessages(LogLevel.warning), [
          'Start-up: the settings folder is not private ($kind)',
        ]);
        expectLogHoldsNone([folder.path, 'not permitted']);
      });
    }

    test('that is gone is a warning, and starts no process', () async {
      folder.deleteSync();
      await keepFolderPrivate(
        folder,
        run: (_, _) => fail('a process was started'),
      );
      expect(loggedMessages(LogLevel.warning), [
        'Start-up: the settings folder is not private (FileSystemException)',
      ]);
      expectLogHoldsNone([folder.path]);
    });

    for (final platform in TargetPlatform.values) {
      if (platform == TargetPlatform.linux) continue;
      test("isn't looked at on ${platform.name}", () async {
        debugDefaultTargetPlatformOverride = platform;
        _setMode(folder, _readable);
        // Without the folder's override its provider throws when it is read.
        await startUp();
        await startUp(support: folder);
        expect(_modeOf(folder), _readable);
        expect(talker.history, isEmpty);
      });
    }
  }, skip: Platform.isWindows ? 'chmod has no effect on Windows' : false);

  test(
    "the settings' plugins put them in the folder that start-up gives the "
    'app, and it is private afterwards',
    () async {
      PathProviderLinux.registerWith();
      SharedPreferencesLinux.registerWith();
      // The folder and the settings as bootstrap gets them, from the plugins.
      final support = await getApplicationSupportDirectory();
      final file = File(p.join(support.path, 'skystream_preferences.json'));
      addTearDown(() {
        if (file.existsSync()) file.deleteSync();
      });
      _setMode(support, _groupWritable);
      final settings = await Preferences.open();
      await settings.setRaw('planted', 'before');
      expect(file.existsSync(), isTrue, reason: 'the same folder');

      await startUp(support: support);

      expect(_modeOf(support), _private);
      expect(talker.history, isEmpty);
      await settings.setRaw('planted', 'after');
      expect(file.readAsStringSync(), contains('after'));
      expect((await Preferences.open()).peekRaw('planted'), 'after');
    },
    // It works in the data home of whoever runs it, so that has to be one made
    // for the run, as a VM round's is.
    skip: !Platform.isLinux
        ? 'the folder of the Linux plugins'
        : !Platform.environment.containsKey('XDG_DATA_HOME')
        ? 'it needs a data home of its own, in XDG_DATA_HOME'
        : false,
  );
}
