// The passwords of Nuvio's scrapers as the app is wired (plan 6G, 6G-R1): the
// vault over the app's own secure store (6E-R5), with a database on the disk and
// a secure store that outlive a launch, as they do on a phone.
//
// Every value is made up, and compared as a truth value.

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId;
import 'package:sky_data/sky_data.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:skystream/common/data/data_providers.dart';
import 'package:skystream/common/extensions/nuvio_providers.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;

import '../../../packages/sky_data/test/support/rows_text.dart';
import '../../support/memory_secure_store.dart';

const _keyName = SecureKeys.extensionValuesKey;

/// A scraper's settings as v2 left them.
const _values = <String, Object?>{
  'debridApiKey': 'made-up-key-3a7',
  'pin': 739,
  'quality': '1080p',
};

/// How a Mac's protected keychain answers a build without the entitlement for
/// it: every call, always.
final class _Refusing implements SecureStore {
  Never _refuse() => throw PlatformException(
    code: 'Unexpected security result code',
    details: -34018,
  );

  @override
  Future<String?> read(String key) async => _refuse();

  @override
  Future<void> write(String key, String value) async => _refuse();

  @override
  Future<void> delete(String key) async => _refuse();
}

final class _Device {
  _Device() {
    addTearDown(() async {
      await quit();
      folder.deleteSync(recursive: true);
    });
  }

  final folder = Directory.systemTemp.createTempSync('nuvio_passwords_');
  final settings = InMemorySharedPreferencesAsync.empty();
  final keychain = MemorySecureStore();

  /// What stands behind the app's secure store.
  late SecureStore store = keychain;

  final _closes = DatabaseCloses();
  ProviderContainer? _app;
  late Preferences prefs;

  Future<ProviderContainer> launch([List<Override> and = const []]) async {
    await quit();
    SharedPreferencesAsyncPlatform.instance = settings;
    prefs = await Preferences.open();
    return _app = ProviderContainer(
      overrides: [
        appSupportDirectoryProvider.overrideWithValue(folder),
        preferencesProvider.overrideWithValue(prefs),
        databaseClosesProvider.overrideWithValue(_closes),
        platformSecureStoreProvider.overrideWithValue(store),
        ...and,
      ],
    );
  }

  Future<void> quit() async {
    _app?.dispose();
    _app = null;
    await _closes.settle(const Duration(seconds: 10));
  }
}

const _repo = 'https://repo.example.test/manifest.json';

ExtensionId _id(String scraper) => ExtensionIds.nuvio(_repo, scraper);

/// What v2 left of the scraper [id], and its repository, as the import writes
/// them.
Future<void> _leave(ProviderContainer app, String id) async {
  await app.read(appDatabaseProvider).customStatement(
    'INSERT OR IGNORE INTO extension_repositories '
    '(system, url, kind, state, added_at_ms) '
    "VALUES ('nuvio', ?, 'repository', 'active', 0)",
    [_repo],
  );
  await app
      .read(extensionDataStoreProvider)
      .setOwned('nuvio/$id', jsonEncode(_values), owner: 'nuvio/$id');
}

Future<bool> _liesOpen(ProviderContainer app, String id) async {
  final (row: _, value: row) = await app
      .read(nuvioSettingsStoreProvider)
      .read(_id(id));
  return row!.contains('made-up-key') ||
      // As the row has it in the clear. The digits alone come up in encrypted
      // text now and then.
      row.contains(':739');
}

Future<void> _expectWhole(ProviderContainer app, String id, String when) async {
  final saved = await app.read(nuvioSettingsVaultProvider).open(_id(id));
  expect(saved.state, NuvioSettingsState.fine, reason: when);
  expect(
    jsonEncode(saved.values) == jsonEncode(_values),
    isTrue,
    reason: '$when: a run would get other values',
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    final platform = SharedPreferencesAsyncPlatform.instance;
    addTearDown(() => SharedPreferencesAsyncPlatform.instance = platform);
    final printing = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {};
    addTearDown(() => debugPrint = printing);
    talker.cleanHistory();
    addTearDown(talker.cleanHistory);
  });

  test('two launches in a row encrypt what v2 left, once, the key is in the '
      'secure store and nowhere else, and no table and no setting holds a '
      'password', () async {
    final phone = _Device();
    var app = await phone.launch();
    await _leave(app, 'a');
    await _leave(app, 'b');
    expect(phone.keychain.reads, 0, reason: 'nobody has needed the key');
    await app.read(nuvioSettingsVaultProvider).moveAll();
    for (final launch in ['the first', 'the second']) {
      for (final id in ['a', 'b']) {
        expect(await _liesOpen(app, id), isFalse, reason: '$launch, $id');
        await _expectWhole(app, id, '$launch, $id');
      }
      final hidden = _values['debridApiKey']! as String;
      final columns = await columnsHolding(
        app.read(appDatabaseProvider),
        hidden,
      );
      expect(columns, isEmpty, reason: launch);
      for (final one in PrefKeys.all) {
        final isHere = '${phone.prefs.peek(one)}'.contains(hidden);
        expect(isHere, isFalse, reason: '$launch, ${one.name}');
      }
      expect(phone.keychain.writes, 1, reason: launch);
      expect(phone.keychain.entries.keys, [_keyName]);
      expect(phone.prefs.containsRaw(_keyName), isFalse, reason: launch);
      final secrets = app.read(secureStoreProvider) as AppSecrets;
      expect(secrets.unprotected, isFalse, reason: launch);
      app = await phone.launch();
      await app.read(nuvioSettingsVaultProvider).moveAll();
    }
  });

  test(
    'a store that refuses every call: a password can be saved, with the note '
    'that it is not protected, and is there in the next launch; the key moves '
    'into the store once that takes it',
    () async {
      final mac = _Device()..store = _Refusing();
      var app = await mac.launch();
      await _leave(app, 'a');
      final vault = app.read(nuvioSettingsVaultProvider);
      await vault.moveAll();
      await vault.save(_id('b'), _values);
      AppSecrets secrets() => app.read(secureStoreProvider) as AppSecrets;
      expect(secrets().unprotected, isTrue);
      for (final launch in ['this launch', 'the next one']) {
        for (final id in ['a', 'b']) {
          expect(await _liesOpen(app, id), isFalse, reason: launch);
          await _expectWhole(app, id, '$launch, $id');
        }
        app = await mac.launch();
      }

      mac.store = mac.keychain;
      app = await mac.launch();
      await _expectWhole(app, 'a', 'the store works');
      await secrets().settle();
      expect(secrets().unprotected, isFalse);
      expect(mac.prefs.containsRaw(_keyName), isFalse);
      expect(mac.keychain.entries.keys, [_keyName]);
      await _expectWhole(await mac.launch(), 'b', 'the key has moved');
    },
  );

  test('a store that refuses later: unreadable, and whole when it is '
      'back', () async {
    final phone = _Device();
    await _leave(await phone.launch(), 'a');
    await (await phone.launch()).read(nuvioSettingsVaultProvider).moveAll();
    phone.store = _Refusing();
    final app = await phone.launch();
    final vault = app.read(nuvioSettingsVaultProvider);
    expect((await vault.open(_id('a'))).state, NuvioSettingsState.unreadable);
    await expectLater(
      vault.save(_id('b'), _values),
      throwsA(isA<NuvioKeyUnreadable>()),
    );
    // What it is told to do anyway, it can: the copy is the key from now on.
    await vault.save(_id('b'), _values, anyway: true);
    await _expectWhole(app, 'b', 'saved anyway');
    expect((await vault.open(_id('a'))).state, NuvioSettingsState.missing);
    await _expectWhole(await phone.launch(), 'b', 'the next launch');
  });

  test('plain copies that do not open: no key is no answer, and none is made '
      'over it', () async {
    final phone = _Device()..store = _Refusing();
    final shelf = _Shelf();
    List<Override> file({required bool opens}) => [
      secretCopiesProvider.overrideWith(
        (ref) => SecretCopies.apart(
          () async => opens ? shelf : throw const FileSystemException('no'),
          settings: ref.watch(preferencesProvider),
        ),
      ),
    ];
    var app = await phone.launch(file(opens: true));
    await app.read(nuvioSettingsVaultProvider).save(_id('a'), _values);
    expect(shelf.texts.keys, [_keyName]);

    // The store works from here on, and has never heard of the key.
    phone.store = phone.keychain;
    app = await phone.launch(file(opens: false));
    final vault = app.read(nuvioSettingsVaultProvider);
    expect((await vault.open(_id('a'))).state, NuvioSettingsState.unreadable);
    await expectLater(
      vault.save(_id('b'), _values),
      throwsA(isA<NuvioKeyUnreadable>()),
    );
    expect(phone.keychain.entries, isEmpty);

    app = await phone.launch(file(opens: true));
    await _expectWhole(app, 'a', 'the copies open again');
  });

  // Android's store answers before it has written, so an app that is killed at
  // once would leave a password whose key was never kept.
  test('on Android nothing is encrypted with a new key for a second', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final phone = _Device();
    final app = await phone.launch();
    await _leave(app, 'a');
    final watch = Stopwatch()..start();
    await app.read(nuvioSettingsVaultProvider).moveAll();
    expect(await _liesOpen(app, 'a'), isFalse);
    expect(watch.elapsed, greaterThanOrEqualTo(const Duration(seconds: 1)));
  });

  test('there is one for the app, and it says nothing secret', () async {
    final phone = _Device();
    final app = await phone.launch();
    final vault = app.read(nuvioSettingsVaultProvider);
    app.invalidate(nuvioRuntimeProvider);
    expect(identical(app.read(nuvioSettingsVaultProvider), vault), isTrue);
    await vault.save(_id('a'), _values);
    phone.store = _Refusing();
    final next = await phone.launch();
    await next.read(nuvioSettingsVaultProvider).open(_id('a'));
    final said = [
      for (final line in talker.history) line.generateTextMessage(),
    ];
    for (final secret in [
      'made-up-key-3a7',
      '739',
      phone.keychain.entries[_keyName]!,
      _keyName,
    ]) {
      expect(said.any((line) => line.contains(secret)), isFalse);
    }
  });
}

final class _Shelf implements CopiesShelf {
  final texts = <String, String>{};

  @override
  Iterable<String> get names => texts.keys;

  @override
  String? operator [](String name) => texts[name];

  @override
  Future<void> put(String name, String? text) async =>
      text == null ? texts.remove(name) : texts[name] = text;
}
