// The store that Windows' plugin keeps in one file, asked only while the file
// can be read. The plugin is played by [_Plugin], which does with a real file
// what flutter_secure_storage_windows 4.2.2 does; the file is shut by its
// permissions, since only Windows can shut it by holding it open. What Windows
// does is tried there (integration_test/settings/held_secrets_trial.dart).
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:sky_data/sky_data.dart';

/// The plugin's way with its file.
class _Plugin implements SecureStore {
  _Plugin(this.file);

  final File file;

  /// The calls that reached it.
  final List<String> calls = [];

  /// Runs between its look at the file and its writing.
  void Function()? afterLoad;

  /// How often more Windows refuses to decrypt the file.
  int refusals = 0;

  /// While set, what it writes waits for this.
  Completer<void>? holdsWriting;

  Future<Map<String, String>> _load() async {
    if (!file.existsSync()) return {};
    final String text;
    try {
      text = await file.readAsString();
    } on FileSystemException {
      return {};
    } finally {
      afterLoad?.call();
    }
    try {
      if (refusals > 0) {
        refusals--;
        throw const FormatException('not now');
      }
      return (jsonDecode(text) as Map).cast<String, String>();
    } on FormatException {
      await file.delete();
      rethrow;
    }
  }

  Future<void> _save(Map<String, String> data) async {
    await holdsWriting?.future;
    await file.writeAsString(jsonEncode(data), flush: true);
  }

  @override
  Future<String?> read(String key) async {
    calls.add('read');
    return (await _load())[key];
  }

  @override
  Future<void> write(String key, String value) async {
    calls.add('write');
    await _save(
      await _load()
        ..[key] = value,
    );
  }

  @override
  Future<void> delete(String key) async {
    calls.add('delete');
    final data = await _load();
    if (data.remove(key) != null) await _save(data);
  }
}

void main() {
  const first = SecureKeys.traktAccessToken;
  const second = SecureKeys.debridApiKey;

  late Directory folder;
  late File file;
  late _Plugin plugin;
  late OneFileSecureStore store;

  void mode(String mode, FileSystemEntity of) {
    final done = Process.runSync('chmod', [mode, of.path]);
    expect(done.exitCode, 0);
  }

  Map<String, Object?> onDisk() =>
      jsonDecode(file.readAsStringSync()) as Map<String, Object?>;

  setUp(() {
    folder = Directory.systemTemp.createTempSync('one_file_');
    file = File(p.join(folder.path, OneFileSecureStore.windowsFileName))
      ..writeAsStringSync(jsonEncode({first: 'one', second: 'two'}));
    plugin = _Plugin(file);
    store = OneFileSecureStore(plugin, () async => file);
  });
  tearDown(() {
    if (file.existsSync()) mode('600', file);
    folder.deleteSync(recursive: true);
  });

  group('the plugin alone, on a file it may not read', () {
    setUp(() {
      mode('000', file);
      // Whoever held the file lets go of it between the look and the writing.
      plugin.afterLoad = () => mode('600', file);
    });

    test('loses every other value with one write', () async {
      await plugin.write(first, 'new');
      expect(onDisk(), {first: 'new'});
    });

    test('finds nothing, and deletes nothing without a word', () async {
      expect(await plugin.read(first), isNull);
      mode('000', file);
      await plugin.delete(first);
      expect(onDisk(), {first: 'one', second: 'two'});
    });
  });

  test('a file that can be read is asked as ever', () async {
    expect(await store.read(first), 'one');
    await store.write(first, 'new');
    await store.delete(second);
    expect(onDisk(), {first: 'new'});
  });

  test('a file that is not there yet is made', () async {
    file.deleteSync();
    expect(await store.read(first), isNull);
    expect(file.existsSync(), isFalse, reason: 'a read makes no file');
    await store.write(first, 'new');
    expect(onDisk(), {first: 'new'});
  });

  test('a file that stays shut is a refusal of every call, and the plugin is '
      'not asked', () async {
    mode('000', file);
    await Future.wait([
      expectLater(store.read(first), throwsA(isA<PathAccessException>())),
      expectLater(
        store.write(first, 'new'),
        throwsA(isA<PathAccessException>()),
      ),
      expectLater(store.delete(first), throwsA(isA<PathAccessException>())),
    ]);
    expect(plugin.calls, isEmpty);
    mode('600', file);
    expect(onDisk(), {first: 'one', second: 'two'});
  });

  test(
    'a file that can only be read answers a read and refuses a change',
    () async {
      mode('400', file);
      expect(await store.read(first), 'one');
      await expectLater(
        store.write(first, 'new'),
        throwsA(isA<PathAccessException>()),
      );
      expect(plugin.calls, ['read']);
      expect(onDisk(), {first: 'one', second: 'two'});
    },
  );

  test('a file that is shut for a moment is waited for', () async {
    mode('000', file);
    final writing = store.write(first, 'new');
    await Future<void>.delayed(OneFileSecureStore.pauses.first);
    mode('600', file);
    await writing;
    expect(onDisk(), {first: 'new', second: 'two'});
  });

  test('a folder that is gone is a refusal, not an empty store', () async {
    final away = OneFileSecureStore(
      plugin,
      () async => File(p.join(folder.path, 'server', 'store')),
    );
    await expectLater(
      away.write(first, 'new'),
      throwsA(isA<PathNotFoundException>()),
    );
    expect(plugin.calls, isEmpty);
  });

  test(
    'the file is open until the plugin has answered, and no longer',
    () async {
      for (final failure in [null, StateError('no')]) {
        final slow = _Slow();
        final watched = _WatchedFile(file);
        final call = OneFileSecureStore(
          slow,
          () async => watched,
        ).write(first, 'new');
        await slow.asked.future;
        expect(watched.handles, 1);
        if (failure == null) {
          slow.answer.complete();
          await call;
        } else {
          slow.answer.completeError(failure);
          await expectLater(call, throwsStateError);
        }
        expect(watched.handles, 0);
      }
    },
  );

  test('a file the plugin cannot make sense of goes, as it does without this '
      'class, though nobody can delete it while it is open', () async {
    file.writeAsStringSync('not json');
    final watched = _WatchedFile(file);
    final guarded = OneFileSecureStore(_Plugin(watched), () async => watched);
    await expectLater(guarded.write(first, 'new'), throwsFormatException);
    expect(file.existsSync(), isFalse);
    await guarded.write(first, 'new');
    expect(onDisk(), {first: 'new'});
  });

  test('a file that cannot be decrypted for a moment stays', () async {
    final watched = _WatchedFile(file);
    for (final ask in [
      (SecureStore it) => it.read(first),
      (SecureStore it) => it.write(first, 'one'),
    ]) {
      for (final left in [
        '',
        jsonEncode({second: 'older'}),
      ]) {
        final kept = File('${file.path}${OneFileSecureStore.keptEnding}')
          ..writeAsStringSync(left);
        final sick = _Plugin(watched)..refusals = 3;
        final next = OneFileSecureStore(sick, () async => watched);
        await ask(next).then((_) {}, onError: (Object _) {});
        expect(onDisk(), {first: 'one', second: 'two'}, reason: 'kept: $left');
        expect(await next.read(second), 'two');
        expect(kept.existsSync(), isFalse);
      }
    }
  });

  group('the file as it was, kept while a change runs:', () {
    late File kept;
    final before = jsonEncode({first: 'one', second: 'two'});

    setUp(() => kept = File('${file.path}${OneFileSecureStore.keptEnding}'));

    /// The next launch of the app, over what is on the disk.
    OneFileSecureStore launch() =>
        OneFileSecureStore(_Plugin(file), () async => file);

    test('it is there until the new one is written, to the letter, and a read '
        'that comes meanwhile leaves it alone', () async {
      final writing = plugin.holdsWriting = Completer();
      final change = store.write(first, 'new');
      while (!plugin.calls.contains('write')) {
        await pumpEventQueue(times: 1);
      }
      expect(kept.readAsStringSync(), before);
      String? read;
      final reading = store.read(first).then((value) => read = value);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(kept.existsSync(), isTrue);
      expect(read, isNull, reason: 'it waits');
      writing.complete();
      await Future.wait([change, reading]);
      expect(read, 'new');
      expect(kept.existsSync(), isFalse);
      expect(onDisk(), {first: 'new', second: 'two'});
    });

    for (final (what, change, after, begins, act) in [
      for (final (begins, act) in [
        ('a read', (SecureStore it) => it.read(second)),
        ('a write', (SecureStore it) => it.write(second, 'two')),
      ]) ...[
        (
          'a write',
          (SecureStore it) => it.write(first, 'new'),
          'new',
          begins,
          act,
        ),
        ('a deletion', (SecureStore it) => it.delete(first), null, begins, act),
      ],
    ]) {
      test('$what that is cut off anywhere loses nothing, nor does the launch '
          'after it, which begins with $begins, cut off anywhere', () async {
        final seen = <String>{};
        for (var steps = 0; ; steps++) {
          var isCut = false;
          for (var more = 0; ; more++) {
            file.writeAsStringSync(before);
            if (kept.existsSync()) kept.deleteSync();
            final power = _Power(steps);
            await power.run(file.path, change);
            isCut = power.isOff;
            final left = file.existsSync() ? file.readAsStringSync() : null;
            seen.add(switch (left) {
              null => 'none',
              '' => 'empty',
              _ when left == before => 'old',
              _ when left.endsWith('}') => 'new',
              _ => 'half',
            });
            final next = _Power(more);
            await next.run(file.path, act);

            final last = launch();
            expect(
              await last.read(first),
              isIn(['one', after]),
              reason: '$steps steps, then $more',
            );
            expect(await last.read(second), 'two', reason: '$steps, $more');
            expect(kept.existsSync(), isFalse, reason: '$steps, $more');
            await last.write(first, 'later');
            expect(onDisk(), {first: 'later', second: 'two'});
            if (!next.isOff) break;
          }
          if (!isCut) break;
        }
        expect(seen, containsAll(['old', 'empty', 'half', 'new']));
      });
    }

    for (final (what, spoil) in [
      ('missing', () => file.deleteSync()),
      ('empty', () => file.writeAsStringSync('')),
      ('spoilt', () => file.writeAsStringSync('not json')),
    ]) {
      test('it is put back when the other is $what', () async {
        kept.writeAsStringSync(before);
        spoil();
        final next = launch();
        final values = await Future.wait([
          for (var i = 0; i < 16; i++) next.read(i.isEven ? first : second),
        ]);
        expect(values, [for (var i = 0; i < 16; i++) i.isEven ? 'one' : 'two']);
        expect(kept.existsSync(), isFalse);
        expect(onDisk(), {first: 'one', second: 'two'});
      });
    }

    test('beside a whole file it goes, and what was deleted since stays '
        'deleted', () async {
      kept.writeAsStringSync(before);
      file.writeAsStringSync(jsonEncode({second: 'two'}));
      final next = launch();
      expect(await next.read(first), isNull);
      expect(kept.existsSync(), isFalse);
      expect(onDisk(), {second: 'two'});
    });

    test('with both spoilt the store fails once and starts anew', () async {
      for (final text in ['not json', '']) {
        kept.writeAsStringSync(text);
        file.writeAsStringSync('nor this');
        final next = launch();
        await next.read(first).then((_) {}, onError: (Object _) {});
        expect(kept.existsSync(), isFalse);
        await next.write(first, 'new');
        expect(onDisk(), {first: 'new'});
      }
    });

    test('a file that is held says nothing about it: both stay', () async {
      kept.writeAsStringSync(before);
      mode('000', file);
      final next = launch();
      await expectLater(next.read(first), throwsA(isA<PathAccessException>()));
      expect(kept.existsSync(), isTrue);
      mode('600', file);
      expect(await next.read(first), 'one');
      expect(kept.existsSync(), isFalse);
    });

    test('nor does a store that fails for another reason', () async {
      file.writeAsStringSync(jsonEncode({second: 'newer'}));
      kept.writeAsStringSync(before);
      final sick = _Plugin(file)
        ..afterLoad = () => throw StateError('no memory');
      final next = OneFileSecureStore(sick, () async => file);
      await expectLater(next.read(first), throwsStateError);
      await expectLater(next.write(first, 'new'), throwsStateError);
      expect(kept.readAsStringSync(), before);
      expect(onDisk(), {second: 'newer'});
      sick.afterLoad = null;
      expect(await next.read(second), 'newer');
      expect(await next.read(first), isNull);
      expect(kept.existsSync(), isFalse);
    });

    test(
      'a change that fails has the plugin read no whole file that is not '
      'held, since it would delete one it cannot decrypt just then',
      () async {
        final watched = _WatchedFile(file);
        final refuses = _Refuses(watched);
        final next = OneFileSecureStore(refuses, () async => watched);
        await expectLater(next.write(first, 'new'), throwsStateError);
        expect(refuses.held, isNotEmpty);
        expect(refuses.held, everyElement(isTrue));
        expect(kept.existsSync(), isFalse);
        expect(onDisk(), {first: 'one', second: 'two'});
      },
    );

    test('no change is made where it cannot be written', () async {
      expect(await store.read(first), 'one');
      mode('500', folder);
      addTearDown(() => mode('700', folder));
      await expectLater(
        store.write(first, 'new'),
        throwsA(isA<PathAccessException>()),
      );
      expect(plugin.calls, isNot(contains('write')));
      expect(onDisk(), {first: 'one', second: 'two'});
      mode('700', folder);
      await store.write(first, 'new');
      expect(onDisk(), {first: 'new', second: 'two'});
    });

    test('one that cannot be deleted goes with the next call', () async {
      addTearDown(() => mode('700', folder));
      var loads = 0;
      // The second look at the file is the one after the writing.
      plugin.afterLoad = () {
        if (++loads == 2) mode('500', folder);
      };
      await store.delete(first);
      expect(kept.existsSync(), isTrue);
      expect(await store.read(first), isNull, reason: 'it changes no answer');
      expect(kept.existsSync(), isTrue);
      mode('700', folder);
      expect(await store.read(first), isNull);
      expect(kept.existsSync(), isFalse);
      expect(onDisk(), {second: 'two'});
    });

    test('a new file that cannot be read back is a failure, and the one before '
        'is back', () async {
      final broken = _Breaks(file);
      final next = OneFileSecureStore(broken, () async => file);
      await expectLater(next.write(first, 'new'), throwsFormatException);
      expect(await next.read(first), 'one');
      expect(onDisk(), {first: 'one', second: 'two'});
      expect(kept.existsSync(), isFalse);
    });

    for (final (what, cut, left) in [
      ('the new file', false, 'new'),
      ('the one that was put back', true, 'one'),
    ]) {
      test('$what stays when it cannot be decrypted for a moment', () async {
        final watched = _WatchedFile(file);
        final writing = OneFileSecureStore(
          _ShutAfterWriting(watched, cut: cut),
          () async => watched,
        ).write(first, 'new');
        await (cut ? expectLater(writing, throwsStateError) : writing);
        expect(onDisk(), {first: left, second: 'two'});
        expect(kept.existsSync(), isFalse);
      });
    }
  });

  test('behind AppSecrets, a change made while the file is shut is kept, and '
      'moves in beside the others', () async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    final prefs = await Preferences.open();
    final secrets = AppSecrets(store: store, copies: SecretCopies.among(prefs));

    mode('000', file);
    await expectLater(
      secrets.read(second),
      throwsA(isA<PathAccessException>()),
    );
    await secrets.write(first, 'new');
    expect(secrets.unprotected, isTrue);
    expect(await secrets.read(first), 'new');

    mode('600', file);
    await secrets.settle();
    expect(secrets.unprotected, isFalse);
    expect(onDisk(), {first: 'new', second: 'two'});
  });
}

/// A store that answers when it is told to.
class _Slow implements SecureStore {
  final Completer<void> asked = Completer();
  final Completer<void> answer = Completer();

  @override
  Future<String?> read(String key) async => null;

  @override
  Future<void> write(String key, String value) {
    asked.complete();
    return answer.future;
  }

  @override
  Future<void> delete(String key) async {}
}

/// A file that counts how often it is open, and that can't be deleted
/// meanwhile, as on Windows.
class _WatchedFile implements File {
  _WatchedFile(this._file);

  final File _file;

  int handles = 0;

  @override
  String get path => _file.path;

  @override
  Future<bool> exists() => _file.exists();

  @override
  Directory get parent => _file.parent;

  @override
  Future<RandomAccessFile> open({FileMode mode = FileMode.read}) async {
    final handle = await _file.open(mode: mode);
    handles++;
    return _WatchedHandle(handle, () => handles--);
  }

  @override
  bool existsSync() => _file.existsSync();

  @override
  Future<String> readAsString({Encoding encoding = utf8}) =>
      _file.readAsString();

  @override
  Future<File> writeAsString(
    String contents, {
    FileMode mode = FileMode.write,
    Encoding encoding = utf8,
    bool flush = false,
  }) => _file.writeAsString(contents, flush: flush);

  @override
  Future<FileSystemEntity> delete({bool recursive = false}) async =>
      handles == 0
      ? await _file.delete()
      : throw PathAccessException(_file.path, const OSError('open', 32));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _WatchedHandle implements RandomAccessFile {
  _WatchedHandle(this._handle, this._closed);

  final RandomAccessFile _handle;
  final void Function() _closed;

  @override
  Future<int> length() => _handle.length();

  @override
  Future<Uint8List> read(int count) => _handle.read(count);

  @override
  Future<void> close() async {
    await _handle.close();
    _closed();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A plugin whose writes come out spoilt.
class _Breaks extends _Plugin {
  _Breaks(super.file);

  @override
  Future<void> _save(Map<String, String> data) =>
      file.writeAsString('spoilt', flush: true);
}

/// A plugin after whose write Windows refuses to decrypt the file for a moment.
/// A write that is [cut] leaves the file empty, and fails.
class _ShutAfterWriting extends _Plugin {
  _ShutAfterWriting(super.file, {required this.cut});

  final bool cut;

  @override
  Future<void> _save(Map<String, String> data) async {
    refusals = 3;
    if (!cut) return super._save(data);
    await file.writeAsString('', flush: true);
    throw StateError('no');
  }
}

/// A plugin that writes nothing, and notes whether its file was held whenever it
/// read it.
class _Refuses extends _Plugin {
  _Refuses(_WatchedFile super.file);

  final List<bool> held = [];

  @override
  Future<Map<String, String>> _load() {
    held.add((file as _WatchedFile).handles > 0);
    return super._load();
  }

  @override
  Future<void> _save(Map<String, String> data) async => throw StateError('no');
}

/// Ends an app after a number of steps on the disk: what it asks for later never
/// happens, and never answers.
class _Power {
  _Power(this._left);

  int _left;
  final Completer<void> _off = Completer();

  bool get isOff => _off.isCompleted;

  Future<void> step() {
    if (_left > 0) {
      _left--;
      return Future.value();
    }
    if (!isOff) _off.complete();
    return Completer<void>().future;
  }

  /// Runs [act] on a store over the file at [path], whose files take steps,
  /// until it has answered or the power is off.
  Future<void> run(
    String path,
    Future<Object?> Function(SecureStore store) act,
  ) => IOOverrides.runZoned(
    () => Future.any([
      act(OneFileSecureStore(_Plugin(File(path)), () async => File(path))),
      _off.future,
    ]),
    createFile: (path) => _SteppedFile(Zone.root.run(() => File(path)), this),
  );
}

/// A file each of whose changes is a step or more: a writing empties it, puts
/// half of the text there, and then the rest.
class _SteppedFile implements File {
  _SteppedFile(this._file, this._power);

  final File _file;
  final _Power _power;

  @override
  String get path => _file.path;

  @override
  Directory get parent => _file.parent;

  @override
  bool existsSync() => _file.existsSync();

  @override
  Future<bool> exists() => _file.exists();

  @override
  Future<RandomAccessFile> open({FileMode mode = FileMode.read}) =>
      _file.open(mode: mode);

  @override
  Future<String> readAsString({Encoding encoding = utf8}) =>
      _file.readAsString();

  @override
  Future<File> writeAsBytes(
    List<int> bytes, {
    FileMode mode = FileMode.write,
    bool flush = false,
  }) async {
    if (!flush) throw StateError('a power cut would leave less of it');
    for (final most in [0, bytes.length ~/ 2, bytes.length]) {
      await _power.step();
      _file.writeAsBytesSync(bytes.sublist(0, most));
    }
    await _power.step();
    return this;
  }

  @override
  Future<File> writeAsString(
    String contents, {
    FileMode mode = FileMode.write,
    Encoding encoding = utf8,
    bool flush = false,
  }) => writeAsBytes(utf8.encode(contents), flush: flush);

  @override
  Future<FileSystemEntity> delete({bool recursive = false}) async {
    await _power.step();
    _file.deleteSync();
    await _power.step();
    return this;
  }

  @override
  Future<File> rename(String newPath) async {
    await _power.step();
    _file.renameSync(newPath);
    await _power.step();
    return this;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
