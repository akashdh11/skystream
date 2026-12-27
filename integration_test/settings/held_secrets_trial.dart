/// The secure store on Windows while somebody else holds its file: what the
/// plugin alone does with it, and that the app's store keeps every value
/// ([platformSecureStoreProvider], an [OneFileSecureStore] there).
/// Windows only, under a test identity's folder:
/// `flutter test integration_test/settings/held_secrets_trial.dart -d windows`.
/// It has no `_test` in its name, since CI's smoke runs every test of this
/// folder on every system.
///
/// **A real kill takes two launches** of one build, told apart by a define:
/// `--dart-define=HELD_SECRETS_CUT=write` (or `delete`) kills itself after the
/// plugin has emptied its file and before it writes it, and `=check` after it
/// has to find every value.
///
/// Its values are made up, under names of the app's own.
@Timeout(Duration(minutes: 2))
library;

import 'dart:async';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart'
    show getApplicationSupportDirectory;
import 'package:sky_data/sky_data.dart'
    show FlutterSecureStore, OneFileSecureStore, SecureKeys, SecureStore;
import 'package:skystream/common/data/data_providers.dart'
    show platformSecureStoreProvider;

/// Whether this launch is one of the two of a real kill, and which.
const String _launch = String.fromEnvironment('HELD_SECRETS_CUT');

/// The end of an app while the plugin writes its file: [left] bytes of what it
/// writes are there, and from then on nothing is done and nothing answers.
class _Cut {
  _Cut(this.left, {this.kill});

  /// How many bytes, of so many.
  final int Function(int all) left;
  final void Function()? kill;
  final Completer<void> _off = Completer();

  /// Runs [act] until it has answered or the app is cut off.
  Future<void> run(Future<Object?> Function() act) => IOOverrides.runZoned(
    () => Future.any([act(), _off.future]),
    createFile: (path) {
      final file = Zone.root.run(() => File(path));
      final name = p.basename(path).toLowerCase();
      return name.startsWith(OneFileSecureStore.windowsFileName)
          ? _CutFile(file, this)
          : file;
    },
  );

  Future<T> unlessOff<T>(Future<T> Function() act) =>
      _off.isCompleted ? Completer<T>().future : act();
}

class _CutFile implements File {
  _CutFile(this._file, this._cut);

  final File _file;
  final _Cut _cut;

  @override
  String get path => _file.path;

  @override
  Directory get parent => _file.parent;

  @override
  bool existsSync() => _file.existsSync();

  @override
  Future<bool> exists() => _cut.unlessOff(_file.exists);

  @override
  Future<File> create({bool recursive = false, bool exclusive = false}) async {
    await _cut.unlessOff(() => _file.create(recursive: recursive));
    return this;
  }

  @override
  Future<RandomAccessFile> open({FileMode mode = FileMode.read}) =>
      _cut.unlessOff(() => _file.open(mode: mode));

  @override
  Future<Uint8List> readAsBytes() => _cut.unlessOff(_file.readAsBytes);

  @override
  Future<File> writeAsBytes(
    List<int> bytes, {
    FileMode mode = FileMode.write,
    bool flush = false,
  }) async {
    if (path.endsWith(OneFileSecureStore.keptEnding)) {
      return _cut.unlessOff(() => _file.writeAsBytes(bytes, flush: flush));
    }
    _file.writeAsBytesSync(
      bytes.sublist(0, _cut.left(bytes.length)),
      flush: true,
    );
    _cut._off.complete();
    _cut.kill?.call();
    // Not a failure of the file, which the plugin would try again for ever.
    throw StateError('cut off');
  }

  @override
  Future<FileSystemEntity> delete({bool recursive = false}) =>
      _cut.unlessOff(_file.delete);

  @override
  Future<File> rename(String newPath) =>
      _cut.unlessOff(() => _file.rename(newPath));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Somebody else who has the file open, by a handle of their own. What a handle
/// shares goes for every other one, whichever process has it: so this one stands
/// for another process, and none has to be started, which took a busy machine
/// longer than a test may last.
class _Holder {
  _Holder._(this._handle);

  int? _handle;

  /// Opens [file], sharing what [share] says (.NET's `FileShare`). Null when
  /// Windows refuses it. It is let go at the end of the test at the latest: the
  /// next one begins with deleting the files.
  static Future<_Holder?> take(File file, {String share = 'None'}) async {
    final units = file.path.codeUnits;
    final name = _allocate(2 * (units.length + 1)).cast<Uint16>();
    name.asTypedList(units.length + 1)
      ..setAll(0, units)
      ..last = 0;
    final handle = _createFile(
      name,
      0x80000000, // GENERIC_READ
      switch (share) {
        'None' => 0,
        'Read' => 1, // FILE_SHARE_READ
        _ => throw ArgumentError.value(share),
      },
      nullptr,
      3, // OPEN_EXISTING
      0x80, // FILE_ATTRIBUTE_NORMAL
      0,
    );
    _free(name.cast());
    if (handle == -1) return null;
    final holder = _Holder._(handle);
    addTearDown(holder.letGo);
    return holder;
  }

  Future<void> letGo() async {
    final handle = _handle;
    _handle = null;
    if (handle != null) expect(_closeHandle(handle), isNot(0));
  }

  static final _kernel = DynamicLibrary.open('kernel32.dll');
  static final _ole = DynamicLibrary.open('ole32.dll');

  static final _createFile = _kernel
      .lookupFunction<
        IntPtr Function(
          Pointer<Uint16>,
          Uint32,
          Uint32,
          Pointer<Void>,
          Uint32,
          Uint32,
          IntPtr,
        ),
        int Function(Pointer<Uint16>, int, int, Pointer<Void>, int, int, int)
      >('CreateFileW');
  static final _closeHandle = _kernel
      .lookupFunction<Int32 Function(IntPtr), int Function(int)>('CloseHandle');
  static final _allocate = _ole
      .lookupFunction<
        Pointer<Void> Function(IntPtr),
        Pointer<Void> Function(int)
      >('CoTaskMemAlloc');
  static final _free = _ole
      .lookupFunction<
        Void Function(Pointer<Void>),
        void Function(Pointer<Void>)
      >('CoTaskMemFree');
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  const first = SecureKeys.debridUsername;
  const second = SecureKeys.debridProvider;
  final plugin = FlutterSecureStore();

  late File file;
  late File kept;
  late SecureStore store;

  setUpAll(() async {
    // It spoils the store it runs on, so never one that somebody uses.
    final company = Platform.isWindows
        ? p.basename((await getApplicationSupportDirectory()).parent.path)
        : Platform.operatingSystem;
    if (!RegExp(r'^dev\.akash\.skystream\.[a-z0-9]+$').hasMatch(company)) {
      stderr.writeln('held_secrets: not under $company');
      exit(2);
    }
  });

  /// The store as another launch has it: the app's own is one for a process.
  SecureStore launch() =>
      OneFileSecureStore(plugin, () async => File(file.path));

  setUp(() async {
    final support = await getApplicationSupportDirectory();
    file = File(p.join(support.path, OneFileSecureStore.windowsFileName));
    kept = File('${file.path}${OneFileSecureStore.keptEnding}');
    final app = ProviderContainer();
    addTearDown(app.dispose);
    store = app.read(platformSecureStoreProvider);
    expect(store, isA<OneFileSecureStore>());
    if (_launch == 'check') return;
    if (kept.existsSync()) kept.deleteSync();
    await plugin.write(first, 'one');
    await plugin.write(second, 'two');
  });

  switch (_launch) {
    case 'write' || 'delete':
      test('it is killed in the middle of a $_launch', () async {
        await _Cut((_) => 0, kill: () => Process.killPid(pid)).run(
          () => _launch == 'write'
              ? store.write(first, 'new')
              : store.delete(first),
        );
        fail('it still runs');
      });
      return;
    case 'check':
      test('the launch after a kill has every value', () async {
        expect(file.lengthSync(), 0, reason: 'as the kill left it');
        expect(kept.existsSync(), isTrue);
        expect(await store.read(first), 'one');
        expect(await store.read(second), 'two');
        expect(kept.existsSync(), isFalse);
      });
      return;
  }

  for (final (what, change, after) in [
    ('write', (SecureStore it) => it.write(first, 'new'), 'new'),
    ('deletion', (SecureStore it) => it.delete(first), null),
  ]) {
    for (final (where, left) in [
      ('before the first byte', (int _) => 0),
      ('half way', (int all) => all ~/ 2),
      ('after the last one', (int all) => all),
    ]) {
      test('a $what that is cut off $where loses nothing', () async {
        for (final beginsWithAWrite in [false, true]) {
          await plugin.write(first, 'one');
          await _Cut(left).run(() => change(launch()));
          expect(kept.existsSync(), isTrue);
          final next = launch();
          if (beginsWithAWrite) await next.write(second, 'two');
          expect(await next.read(first), left(10) == 10 ? after : 'one');
          expect(await next.read(second), 'two');
          expect(kept.existsSync(), isFalse);
          await next.write(first, 'later');
          expect(await plugin.read(first), 'later');
          expect(await plugin.read(second), 'two');
          expect(kept.existsSync(), isFalse);
        }
      });
    }
  }

  for (final share in ['None', 'Read']) {
    test('a kept file that is held (shared: $share) is put back once it is '
        'let go', () async {
      await file.copy(kept.path);
      await file.writeAsBytes(const [], flush: true);
      final holder = await _Holder.take(kept, share: share);
      expect(holder, isNotNull);
      final next = launch();
      await expectLater(next.read(first), throwsA(isA<FileSystemException>()));
      expect(file.lengthSync(), 0);
      await holder!.letGo();
      expect(await next.read(first), 'one');
      expect(await next.read(second), 'two');
      expect(kept.existsSync(), isFalse);
    });
  }

  test('a kept file beside a whole one goes once it is let go, and brings '
      'nothing back', () async {
    await file.copy(kept.path);
    await plugin.delete(first);
    final holder = await _Holder.take(kept, share: 'Read');
    expect(holder, isNotNull);
    final next = launch();
    expect(await next.read(first), isNull);
    expect(await next.read(second), 'two');
    expect(kept.existsSync(), isTrue);
    await holder!.letGo();
    expect(await next.read(first), isNull);
    expect(kept.existsSync(), isFalse);
  });

  test('a file that is held says nothing about it: both stay', () async {
    await file.copy(kept.path);
    final holder = await _Holder.take(file);
    expect(holder, isNotNull);
    final next = launch();
    await expectLater(next.read(first), throwsA(isA<FileSystemException>()));
    expect(kept.existsSync(), isTrue);
    await holder!.letGo();
    expect(await next.read(first), 'one');
    expect(kept.existsSync(), isFalse);
  });

  test('the file is where the plugin keeps it', () {
    expect(file.existsSync(), isTrue);
  });

  test('the plugin alone loses the other values', () async {
    final holder = await _Holder.take(file);
    expect(holder, isNotNull);
    expect(await plugin.read(first), isNull, reason: 'it says there is none');
    final writing = plugin.write(first, 'new');
    await Future<void>.delayed(const Duration(milliseconds: 500));
    await holder!.letGo();
    await writing;
    expect(await plugin.read(first), 'new');
    expect(await plugin.read(second), isNull);
  });

  for (final share in ['None', 'Read']) {
    test('a change is refused while the file is held (shared: $share), and '
        'nothing is lost', () async {
      final holder = await _Holder.take(file, share: share);
      expect(holder, isNotNull);
      final read = store.read(second);
      await (share == 'None'
          ? expectLater(read, throwsA(isA<FileSystemException>()))
          : expectLater(read, completion('two')));
      await expectLater(
        store.write(first, 'new'),
        throwsA(isA<FileSystemException>()),
      );
      await expectLater(
        store.delete(first),
        throwsA(isA<FileSystemException>()),
      );
      await holder!.letGo();
      expect(await store.read(first), 'one');
      expect(await store.read(second), 'two');
    });
  }

  test('a file that is held for a moment is waited for', () async {
    final holder = await _Holder.take(file);
    expect(holder, isNotNull);
    final writing = store.write(first, 'new');
    await Future<void>.delayed(const Duration(milliseconds: 200));
    await holder!.letGo();
    await writing;
    expect(await store.read(first), 'new');
    expect(await store.read(second), 'two');
  });

  test('nobody gets the file for himself while it is open here, nor keeps '
      'others from writing it', () async {
    for (final (mode, share) in [
      (FileMode.read, 'None'),
      (FileMode.append, 'None'),
      (FileMode.append, 'Read'),
    ]) {
      final open = await file.open(mode: mode);
      try {
        expect(await _Holder.take(file, share: share), isNull, reason: share);
      } finally {
        await open.close();
      }
    }
  });

  test('a file that cannot be decrypted goes, and the store works '
      'again', () async {
    await file.writeAsBytes(List.filled(300, 7), flush: true);
    await expectLater(store.read(first), throwsA(anything));
    expect(file.existsSync(), isFalse);
    await store.write(first, 'new');
    expect(await store.read(first), 'new');
  });

  test('so it does with many calls at once', () async {
    await file.writeAsBytes(List.filled(300, 7), flush: true);
    await Future.wait([
      for (var i = 0; i < 16; i++)
        store.read(first).then<void>((_) {}, onError: (Object _) {}),
    ]);
    await store.write(first, 'new');
    expect(await store.read(first), 'new');
  });
}
