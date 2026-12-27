// The file that holds the plain copies on Android (plan 6E, task 6E-5c), on a
// real disk: a change is there when it has ended, whole or not at all, and the
// file lies where the system's backup takes nothing. Which copy lies in it and
// when is secret_copies_test.dart's. Every value is made up.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart'
    show TargetPlatform, debugDefaultTargetPlatformOverride;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:sky_data/sky_data.dart';

void main() {
  late Directory data;
  late File file;

  setUp(() {
    data = Directory.systemTemp.createTempSync('copies_file_');
    file = File(p.join(data.path, 'no_backup', 'copies'));
  });
  tearDown(() => data.deleteSync(recursive: true));

  /// What a launch that starts now would find.
  Object? onDisk() => jsonDecode(file.readAsStringSync());

  test('a file that is not there is an empty one, and nothing is made for a '
      'look', () async {
    final copies = await CopiesFile.open(file);
    expect(copies['a'], isNull);
    await copies.put('a', null);
    expect(data.listSync(), isEmpty);
  });

  test(
    'a change is on the disk when it has ended, for the next launch',
    () async {
      final copies = await CopiesFile.open(file);
      await copies.put('a', 'one');
      expect(onDisk(), {'a': 'one'});
      await copies.put('b', '');
      await copies.put('a', 'two ü "');
      expect(onDisk(), {'a': 'two ü "', 'b': ''});
      expect((copies['a'], copies['b']), ('two ü "', ''));

      final next = await CopiesFile.open(file);
      expect((next['a'], next['b']), ('two ü "', ''));
      await next.put('a', null);
      expect(onDisk(), {'b': ''});
      expect(next['a'], isNull);
      expect(
        file.parent.listSync(),
        hasLength(1),
        reason: 'no second file stays',
      );
    },
  );

  test('changes that nobody waits for land in their order', () async {
    final copies = await CopiesFile.open(file);
    final changes = [
      for (var i = 0; i < 20; i++) copies.put(i.isEven ? 'a' : 'b', '$i'),
    ];
    expect(copies['a'], isNull, reason: 'it shows what the file holds');
    await Future.wait(changes);
    expect(onDisk(), {'a': '18', 'b': '19'});
  });

  test(
    'a change that fails changes nothing, and the next one goes ahead',
    () async {
      final copies = await CopiesFile.open(file);
      await copies.put('a', 'old');
      // The second file can't be written while a folder has its name.
      final inTheWay = Directory('${file.path}.new')..createSync();
      final failed = copies.put('a', 'new');
      final after = copies.put('b', 'new too');
      await expectLater(failed, throwsA(isA<FileSystemException>()));
      await expectLater(after, throwsA(isA<FileSystemException>()));
      expect(copies['a'], 'old');
      expect(onDisk(), {'a': 'old'});

      inTheWay.deleteSync();
      await copies.put('a', 'newer');
      expect(onDisk(), {'a': 'newer'});
    },
  );

  test('an app killed in the middle of a change finds the old texts', () async {
    await (await CopiesFile.open(file)).put('a', 'old');
    File('${file.path}.new').writeAsStringSync('{"a":"ne');
    final copies = await CopiesFile.open(file);
    expect(copies['a'], 'old');
    expect(
      file.parent.listSync().map((entry) => entry.path),
      [file.path],
      reason: 'what was cut off is gone, though nothing is ever changed again',
    );
    await copies.put('a', 'newer');
    expect(onDisk(), {'a': 'newer'});
  });

  test(
    'a file that holds no texts is an empty one, and can be written',
    () async {
      file.parent.createSync();
      for (final (bytes, texts) in <(List<int>, Map<String, String>)>[
        (const [], {}),
        (utf8.encode('{"a":'), {}),
        (const [0xff, 0xfe, 0x00], {}),
        (utf8.encode('["a"]'), {}),
        (utf8.encode('{"a":1,"b":"kept","c":null}'), {'b': 'kept'}),
      ]) {
        file.writeAsBytesSync(bytes);
        final copies = await CopiesFile.open(file);
        expect(
          (copies['a'], copies['b'], copies['c']),
          (null, texts['b'], null),
        );
        await copies.put('d', 'new');
        expect(onDisk(), {...texts, 'd': 'new'});
      }
    },
  );

  test('a disk that fails is no empty file', () {
    Directory(file.path).createSync(recursive: true);
    expect(CopiesFile.open(file), throwsA(isA<FileSystemException>()));
  });

  test("on Android the copies lie in the folder that the system's backup never "
      'takes, beside the files, and not among the settings', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final plugin = SharedPreferencesAsyncPlatform.instance;
    addTearDown(() => SharedPreferencesAsyncPlatform.instance = plugin);
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    final settings = await Preferences.open();
    final support = Directory(p.join(data.path, 'files'))..createSync();
    final name = SecureKeys.all.first;

    final copies = SecretCopies.onThisPlatform(settings, support: support);
    await copies.open();
    await copies.put(name, 'made-up');
    final kept = SecretCopies.androidFile(support);
    expect(p.split(p.relative(kept.path, from: data.path)), [
      'no_backup',
      'skystream_plain_copies',
    ]);
    expect(kept.existsSync(), isTrue);
    expect(settings.containsRaw(name), isFalse);

    final next = SecretCopies.onThisPlatform(settings, support: support);
    await next.open();
    expect(next[name], 'made-up');
  });
}
