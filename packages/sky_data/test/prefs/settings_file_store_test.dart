import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart'
    show TargetPlatform, debugDefaultTargetPlatformOverride;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
// It comes with shared_preferences_linux.
// ignore: depend_on_referenced_packages
import 'package:path_provider_linux/path_provider_linux.dart';
import 'package:shared_preferences_linux/shared_preferences_linux.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';
import 'package:sky_data/sky_data.dart';

import '../support/full_disk.dart';

/// Linux' own folder for the app, wherever the test wants it.
class _Paths extends PathProviderLinux {
  _Paths(this.support);
  final String support;

  @override
  Future<String?> getApplicationSupportPath() async => support;
}

const _all = <String, Object>{
  'a_text': 'words, and "quotes"\nಕನ್ನಡ',
  'a_yes': true,
  'a_count': -7,
  'a_part': 0.25,
  'a_whole_part': 2.0,
  'a_list': ['one', 'two'],
};

void main() {
  late Directory dir;
  late File file;
  late File besides;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('settings_file_store_');
    addTearDown(() {
      if (!Platform.isWindows) {
        Process.runSync('chmod', ['-R', 'u+rwx', dir.path]);
      }
      dir.deleteSync(recursive: true);
    });
    file = File(p.join(dir.path, 'skystream_preferences.json'));
    besides = File('${file.path}.new');
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final before = SharedPreferencesAsyncPlatform.instance;
    addTearDown(() => SharedPreferencesAsyncPlatform.instance = before);
  });

  /// The settings as the next launch opens them.
  Future<Preferences> launch() {
    SharedPreferencesAsyncPlatform.instance = SettingsFileStore(
      () async => dir,
    );
    return Preferences.open();
  }

  /// The settings as a build with the plugin's own store opens them.
  Future<Preferences> withThePlugin() {
    SharedPreferencesAsyncPlatform.instance = SharedPreferencesAsyncLinux()
      ..pathProvider = _Paths(dir.path);
    return Preferences.open();
  }

  Map<String, Object?> saved() =>
      jsonDecode(file.readAsStringSync()) as Map<String, Object?>;

  void expectAll(Preferences prefs, [Map<String, Object> all = _all]) {
    expect(prefs.names, all.keys.toSet());
    for (final MapEntry(:key, :value) in all.entries) {
      expect(prefs.peekRaw(key), value, reason: key);
      expect(prefs.peekRaw(key).runtimeType, value.runtimeType, reason: key);
    }
  }

  test('keeps every kind of value, and nothing but the one file', () async {
    final prefs = await launch();
    expect(prefs.names, isEmpty);
    expect(file.existsSync(), isFalse, reason: 'nothing to keep yet');
    for (final MapEntry(:key, :value) in _all.entries) {
      await prefs.setRaw(key, value);
    }
    expectAll(await launch());
    expect(dir.listSync().map((it) => it.path), [file.path]);

    await prefs.setRaw('a_text', null);
    expectAll(await launch(), {..._all}..remove('a_text'));
  });

  test("reads what the plugin wrote, and the plugin what it wrote", () async {
    final before = await withThePlugin();
    for (final MapEntry(:key, :value) in _all.entries) {
      await before.setRaw(key, value);
    }
    final prefs = await launch();
    expectAll(prefs);
    await prefs.setRaw('a_count', 8);
    expectAll(await withThePlugin(), {..._all, 'a_count': 8});
  });

  test('makes the folder that is not there yet', () async {
    dir = Directory(p.join(dir.path, 'a', 'b'));
    addTearDown(() => dir = dir.parent.parent);
    await (await launch()).setRaw('a_count', 1);
    expect((await launch()).peekRaw('a_count'), 1);
  });

  test('on a full disk a change fails and the file stays whole; with room '
      'again the next one takes it along', () async {
    final disk = FullDisk();
    await disk.run(() async {
      final prefs = await launch();
      await prefs.setRaw('first', 1);
      disk.isFull = true;
      await expectLater(
        prefs.setRaw('second', 2),
        throwsA(predicate<Object>(isNoRoom)),
      );
      expect(saved(), {'first': 1});
      expect(besides.existsSync(), isFalse, reason: 'its room is needed');
      expectAll(await launch(), {'first': 1});

      disk.isFull = false;
      await prefs.setRaw('third', 3);
      expect(saved(), {'first': 1, 'second': 2, 'third': 3});
    });
    expect(disk.written.toSet(), {p.basename(besides.path)});
  });

  test("where the file can't be replaced it is written over, and the new one "
      'stays beside it until that is done', () async {
    final disk = FullDisk();
    await disk.run(() async {
      final prefs = await launch();
      await prefs.setRaw('first', 1);
      disk.isHeld = true;
      await prefs.setRaw('second', 2);
      expect(saved(), {'first': 1, 'second': 2});
      expect(besides.existsSync(), isFalse, reason: 'a sign-in may be in it');

      disk.isFullFor = p.basename(file.path);
      await expectLater(
        prefs.setRaw('third', 3),
        throwsA(predicate<Object>(isNoRoom)),
      );
      expect(saved, throwsFormatException);
      expectAll(await launch(), {'first': 1, 'second': 2, 'third': 3});
    });
  });

  test('a number that no file can hold fails alone', () async {
    final prefs = await launch();
    await expectLater(prefs.setRaw('odd', double.nan), throwsArgumentError);
    await prefs.setRaw('first', 1);
    expectAll(await launch(), {'first': 1});
  });

  test('changes that are asked for at once are saved in one go, all of them or '
      'none', () async {
    final disk = FullDisk();
    await disk.run(() async {
      final prefs = await launch();
      await prefs.setAll(_all);
      expect(disk.written, hasLength(1));
      expectAll(await launch());

      disk.isFull = true;
      await expectLater(
        prefs.setAll({'a_count': 8, 'more': 'x'}),
        throwsA(predicate<Object>(isNoRoom)),
      );
      expectAll(await launch());

      disk.isFull = false;
      await prefs.setRaw('a_part', null);
      expectAll(
        await launch(),
        {..._all, 'a_count': 8, 'more': 'x'}..remove('a_part'),
      );
    });
  });

  group('after a cut', () {
    for (final (what, text) in [
      ('empty', ''),
      ('torn', '{"first":1,"sec'),
      ('full of zeros', '\u0000' * 20),
      ('of something else', '[1]'),
    ]) {
      test('a new one that is $what counts for nothing', () async {
        file.writeAsStringSync('{"first":1}');
        besides.writeAsStringSync(text);
        final prefs = await launch();
        expectAll(prefs, {'first': 1});
        await prefs.setRaw('second', 2);
        expectAll(await launch(), {'first': 1, 'second': 2});
      });

      test('a file that is $what gives way to the new one', () async {
        file.writeAsStringSync(text);
        besides.writeAsStringSync('{"first":1}');
        expectAll(await launch(), {'first': 1});
      });

      test(
        'a file that is $what gives way to the new one for good: a save that '
        'is cut off costs nothing',
        () async {
          file.writeAsStringSync(text);
          besides.writeAsStringSync('{"first":1}');
          final prefs = await launch();
          // The next save writes a new one over that.
          besides.writeAsStringSync('{"fir');
          expectAll(await launch(), {'first': 1});
          await prefs.setRaw('second', 2);
          expectAll(await launch(), {'first': 1, 'second': 2});
        },
      );

      test('a file that is $what, with no other, is no reason not to '
          'start', () async {
        file.writeAsStringSync(text);
        final prefs = await launch();
        expect(prefs.names, isEmpty);
        await prefs.setRaw('first', 1);
        expectAll(await launch(), {'first': 1});
        expect(dir.listSync(), hasLength(1), reason: 'nothing is left of it');
      });
    }

    test('the new one alone is the file', () async {
      besides.writeAsStringSync('{"first":1}');
      expectAll(await launch(), {'first': 1});
    });

    test('a value of nothing is none', () async {
      file.writeAsStringSync('{"first":1,"second":null}');
      expectAll(await launch(), {'first': 1});
    });
  });

  test('a file that the system refuses to read fails the start, and is not '
      'written over', () async {
    file.writeAsStringSync('{"first":1}');
    Process.runSync('chmod', ['000', file.path]);
    await expectLater(launch(), throwsA(isA<FileSystemException>()));
    Process.runSync('chmod', ['644', file.path]);
    expectAll(await launch(), {'first': 1});
  }, skip: Platform.isWindows ? 'it goes by chmod' : false);

  test('names, values and a clearing go by the names that are asked '
      'for', () async {
    const options = SharedPreferencesLinuxOptions(fileName: 'other');
    final store = SettingsFileStore(() async => dir);
    for (final name in ['a', 'b', 'c']) {
      await store.setString(name, 'of $name', options);
    }
    const some = PreferencesFilters(allowList: {'a', 'c', 'z'});
    expect(
      await store.getPreferences(
        const GetPreferencesParameters(filter: some),
        options,
      ),
      {'a': 'of a', 'c': 'of c'},
    );
    expect(
      await store.getKeys(
        const GetPreferencesParameters(filter: PreferencesFilters()),
        options,
      ),
      {'a', 'b', 'c'},
    );
    await store.clear(const ClearPreferencesParameters(filter: some), options);
    expect(
      jsonDecode(File(p.join(dir.path, 'other.json')).readAsStringSync()),
      {'b': 'of b'},
    );
    expect(await store.getString('b', options), 'of b');
    expect(await store.getInt('a', options), isNull);
    expect(file.existsSync(), isFalse, reason: 'another file');
  });

  test('changes that come while one is being saved are saved after it, together; '
      'and all of them are waited for', () async {
    final disk = FullDisk();
    await disk.run(() async {
      final prefs = await launch();
      final first = prefs.setRaw('first', 1);
      await pumpEventQueue(times: 1);
      expect(disk.written, hasLength(1));
      final others = [
        for (var i = 0; i < 20; i++) prefs.setRaw('second', i),
        prefs.setRaw('third', 3),
      ];
      await prefs.saved();
      expect(saved(), {'first': 1, 'second': 19, 'third': 3});
      expect(disk.written, hasLength(2));
      await Future.wait([first, ...others]);

      // One that fails is over as well, and holds up neither the app's end nor
      // the next one.
      disk.isFull = true;
      final lost = prefs.setRaw('fourth', 4);
      final failed = expectLater(lost, throwsA(predicate<Object>(isNoRoom)));
      await prefs.saved();
      await failed;
      disk.isFull = false;
      await prefs.setRaw('fifth', 5);
      expect(saved(), hasLength(5));
    });
  });

  test('opening the settings again keeps the store that has the file: what an '
      'earlier one of them saves late takes nothing back', () async {
    SettingsFileStore.useHere(() async => dir);
    final first = await Preferences.open();
    await first.setRaw('first', 1);
    SettingsFileStore.useHere(() async => dir);
    final second = await Preferences.open();
    await second.setRaw('second', 2);
    await first.setRaw('late', 3);
    expectAll(await launch(), {'first': 1, 'second': 2, 'late': 3});
  });

  test('a file that a reset has deleted since is not kept in mind', () async {
    SettingsFileStore.useHere(() async => dir);
    await (await Preferences.open()).setRaw('first', 1);
    file.deleteSync();
    SettingsFileStore.useHere(() async => dir);
    final prefs = await Preferences.open();
    expect(prefs.names, isEmpty);
    await prefs.setRaw('second', 2);
    expectAll(await launch(), {'second': 2});
  });

  test('one that could not read the file is replaced', () async {
    SettingsFileStore.useHere(() async => throw const FileSystemException());
    await expectLater(Preferences.open(), throwsA(isA<FileSystemException>()));
    file.writeAsStringSync('{"first":1}');
    SettingsFileStore.useHere(() async => dir);
    expectAll(await Preferences.open(), {'first': 1});
  });

  test("takes the plugin's place on Windows and Linux alone", () {
    for (final platform in TargetPlatform.values) {
      debugDefaultTargetPlatformOverride = platform;
      final plugin = SharedPreferencesAsyncPlatform.instance =
          InMemorySharedPreferencesAsync.empty();
      SettingsFileStore.useHere(() async => dir);
      expect(SharedPreferencesAsyncPlatform.instance, switch (platform) {
        TargetPlatform.windows ||
        TargetPlatform.linux => isA<SettingsFileStore>(),
        _ => same(plugin),
      }, reason: platform.name);
    }
  });
}
