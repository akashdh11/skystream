import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';
import 'package:sky_data/sky_data.dart';

import '../support/hive_fixtures.dart';

// "Free some space, then try again" on iOS and macOS, in the launch in which the
// device was full (review A of plan 7A, I9). They take a setting, write it down
// later, and tell nobody when they can't.

class _Legacy implements LegacyPrefsSource {
  _Legacy(this.values);
  final Map<String, Object?> values;

  @override
  Future<Object?> get(String key) async => values[key];
}

class _Secure implements SecureStore {
  final Map<String, String> values = {};
  bool isFull = false;

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async {
    if (isFull) throw const FileSystemException('x');
    values[key] = value;
  }

  @override
  Future<void> delete(String key) async => values.remove(key);
}

/// `UserDefaults` on a device without room: a value that it can't write down is
/// gone at the next launch, without an error, and it doesn't come later either.
///
/// Whoever asks in the same launch isn't told of it, or is ([owns] up), as it was
/// measured on a small volume (macOS 27.3). Nobody has seen it on a phone.
base class _Defaults extends InMemorySharedPreferencesAsync {
  _Defaults({required this.owns}) : super.empty();

  final bool owns;
  bool isFull = false;

  /// The names that it doesn't take, for a reason of its own.
  Set<String> refuses = const {};

  /// Whether it answers no question for what it has.
  bool isSilent = false;
  final Set<String> _unwritten = {};

  Future<bool> _take(String key, Future<bool> Function() set) async {
    if (refuses.contains(key)) return true;
    if (!isFull) {
      _unwritten.remove(key);
      return set();
    }
    if (owns) return true;
    _unwritten.add(key);
    return set();
  }

  /// The app ends, and with it what was only in its memory.
  Future<void> endLaunch() async {
    for (final key in _unwritten.toList()) {
      await clear(
        ClearPreferencesParameters(
          filter: PreferencesFilters(allowList: {key}),
        ),
        const SharedPreferencesOptions(),
      );
    }
    _unwritten.clear();
  }

  @override
  Future<Map<String, Object>> getPreferences(
    GetPreferencesParameters parameters,
    SharedPreferencesOptions options,
  ) => isSilent
      ? throw StateError('no answer')
      : super.getPreferences(parameters, options);

  @override
  Future<bool> setString(String k, String v, SharedPreferencesOptions o) =>
      _take(k, () => super.setString(k, v, o));

  @override
  Future<bool> setBool(String k, bool v, SharedPreferencesOptions o) =>
      _take(k, () => super.setBool(k, v, o));

  @override
  Future<bool> setInt(String k, int v, SharedPreferencesOptions o) =>
      _take(k, () => super.setInt(k, v, o));

  @override
  Future<bool> setDouble(String k, double v, SharedPreferencesOptions o) =>
      _take(k, () => super.setDouble(k, v, o));

  @override
  Future<bool> setStringList(
    String k,
    List<String> v,
    SharedPreferencesOptions o,
  ) => _take(k, () => super.setStringList(k, v, o));
}

void main() {
  // More rows than the database may still grow by.
  const many = 3000;

  late Directory dir;
  late AppDatabase db;
  late _Defaults defaults;
  late _Secure secure;
  late Preferences prefs;
  late _Legacy legacy;

  Future<void> begin({required bool owns}) async {
    SharedPreferencesAsyncPlatform.instance = defaults = _Defaults(owns: owns);
    prefs = await Preferences.open();
  }

  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    dir = Directory.systemTemp.createTempSync('v2_importer_same_launch_');
    addTearDown(() => dir.deleteSync(recursive: true));
    db = AppDatabase.memory();
    addTearDown(db.close);
    secure = _Secure();
    legacy = _Legacy({'nuvio_tmdb_api_key': 'made-up'});
  });

  V2Importer importer() => V2Importer(
    db: db,
    prefs: prefs,
    secure: secure,
    copies: SecretCopies.among(prefs),
    v2Directory: dir,
    legacyPrefs: legacy,
    debugDelay: (_) async {},
    debugPatience: 1,
  );

  Future<void> roomInTheDatabase(int? pages) async {
    final now = (await db.customSelect('PRAGMA page_count').getSingle())
        .read<int>('page_count');
    await db.customStatement(
      'PRAGMA max_page_count = ${pages == null ? 1000000 : now + pages}',
    );
  }

  /// Runs the import on a device that is full from [from] on, and says in which
  /// step it failed, and why.
  Future<(ImportStep?, Object?)?> runFull({required ImportStep from}) async {
    try {
      await importer().run(
        onProgress: (it) => defaults.isFull = secure.isFull =
            defaults.isFull || it.step == from,
      );
      return null;
    } on V2ImportException catch (error) {
      return (error.step, error.reason);
    }
  }

  void freeSpace() => defaults.isFull = secure.isFull = false;

  Future<void> nextLaunch() async {
    await defaults.endLaunch();
    prefs = await Preferences.open();
  }

  Future<void> expectSettingsAtTheNextLaunch() async {
    expect((await importer().missing()).isEmpty, isTrue);
    expect(importer().peekDone(), isTrue);
    await nextLaunch();
    expect(
      (
        prefs.peek(PrefKeys.themeMode),
        prefs.peek(PrefKeys.nuvioTmdbApiKey) == 'made-up',
      ),
      ('dark', true),
      reason:
          "v2's settings at the next launch; the import is done, and "
          'nothing is told as missing',
    );
  }

  for (final owns in [true, false]) {
    group(owns ? 'a system that owns up' : 'a system that never tells', () {
      setUp(() => begin(owns: owns));

      for (final (step, from) in [
        (ImportStep.settings, ImportStep.settings),
        (ImportStep.history, ImportStep.settings),
        (ImportStep.extensions, ImportStep.extensions),
      ]) {
        test("has v2's settings for good after a Try again in the same launch, "
            'when the ${step.name} step had no room', () async {
          await writeHiveBox(dir, 'settings_box', {
            'theme_mode': 'dark',
            if (step == ImportStep.settings)
              'episode_watch_overrides_v1':
                  '{${[for (var i = 0; i < many; i++) '"mark-$i-${'x' * 40}":true'].join(',')}}',
          });
          if (step == ImportStep.history) {
            await writeHiveBox(dir, 'history_box', {
              for (var i = 0; i < many; i++)
                'https://site.test/title/$i': historyRow(i),
            });
          }
          if (step == ImportStep.extensions) {
            legacy.values['extension_repo_urls'] = [
              for (var i = 0; i < many; i++) 'https://repo-$i.test/index.json',
            ];
          }
          await roomInTheDatabase(8);
          // One that owns up is caught in the step that it refused. The disk of
          // this test has room, and that is what is asked about it.
          expect(
            await runFull(from: from),
            owns
                ? (from, V2ImportTrouble.other)
                : (step, V2ImportTrouble.noRoom),
          );

          // The person frees some space, and tries again.
          freeSpace();
          await roomInTheDatabase(null);
          await importer().run();

          await expectSettingsAtTheNextLaunch();
        });
      }

      test("has v2's settings after a new launch, too", () async {
        await writeHiveBox(dir, 'settings_box', {'theme_mode': 'dark'});
        await runFull(from: ImportStep.settings);

        freeSpace();
        await nextLaunch();
        await importer().run();

        await expectSettingsAtTheNextLaunch();
      });

      // The keychain has no room either, and the plain copy goes among the
      // settings, where nobody hears that it wasn't written down (I11).
      for (final inTheSameLaunch in [true, false]) {
        test(
          'has a sign-in that neither store took, after a Try again '
          '${inTheSameLaunch ? 'in the same' : 'at the next'} launch',
          () async {
            await writeHiveBox(dir, 'settings_box', {
              'trakt_access_token': 'made-up',
            });
            await writeHiveBox(dir, 'history_box', {
              for (var i = 0; i < many; i++)
                'https://site.test/title/$i': historyRow(i),
            });
            await roomInTheDatabase(8);
            expect(
              await runFull(from: ImportStep.secrets),
              owns
                  ? (ImportStep.secrets, V2ImportTrouble.other)
                  : (ImportStep.history, V2ImportTrouble.noRoom),
            );

            freeSpace();
            await roomInTheDatabase(null);
            if (!inTheSameLaunch) await nextLaunch();
            await importer().run();

            await nextLaunch();
            expect(secure.values, {SecureKeys.traktAccessToken: 'made-up'});
            expect(importer().peekDone(), isTrue);
            expect((await importer().missing()).isEmpty, isTrue);
          },
        );
      }

      test('has a sign-in for good that only the settings took', () async {
        await writeHiveBox(dir, 'settings_box', {
          'trakt_access_token': 'made-up',
        });
        secure.isFull = true;
        await importer().run();

        await nextLaunch();
        expect(secure.values, isEmpty);
        expect(prefs.peekRaw(SecureKeys.traktAccessToken), 'made-up');
        expect(importer().peekDone(), isTrue);
      });
    });
  }

  // "Not now" on a full device opens the app, whose root may be built anew in the
  // same process, after an error or a reset. Its importer is another one, over
  // the same settings (I10).
  test('a system that tells is believed in the same launch: what the person took '
      'back since stays away', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    await begin(owns: false);
    await writeHiveBox(dir, 'settings_box', {
      'theme_mode': 'dark',
      'episode_watch_overrides_v1':
          '{${[for (var i = 0; i < many; i++) '"mark-$i-${'x' * 40}":true'].join(',')}}',
    });
    await roomInTheDatabase(8);
    await expectLater(importer().run(), throwsA(isA<V2ImportException>()));
    expect(prefs.peek(PrefKeys.themeMode), 'dark');

    await prefs.setRaw(PrefKeys.themeMode.name, null);
    await roomInTheDatabase(null);
    await importer().run();

    expect(prefs.containsRaw(PrefKeys.themeMode.name), isFalse);
    expect(importer().peekDone(), isTrue);
  });

  // Failed, the step would be named on the page, and "Skip this part" would give
  // up the next one that isn't done (review A's last look, b).
  for (final isSilent in [false, true]) {
    test(
      'settings that ${isSilent ? 'can not be checked' : 'are refused although there is room'} '
      'are told as missing, and the import ends all the same',
      () async {
        await begin(owns: true);
        await writeHiveBox(dir, 'settings_box', {'theme_mode': 'dark'});
        await writeHiveBox(dir, 'history_box', {
          for (var i = 0; i < many; i++)
            'https://site.test/title/$i': historyRow(i),
        });
        // The settings came, and their mark was lost with the launch.
        await roomInTheDatabase(8);
        await expectLater(importer().run(), throwsA(isA<V2ImportException>()));
        for (final name in [
          PrefKeys.themeMode.name,
          PrefKeys.v2SettingsBrought.name,
        ]) {
          await prefs.setRaw(name, null);
        }
        await nextLaunch();
        await roomInTheDatabase(null);

        if (isSilent) {
          defaults.isSilent = true;
        } else {
          defaults.refuses = {PrefKeys.themeMode.name};
        }
        await importer().run(
          // The extensions have settings to check as well, and aren't done.
          onProgress: (it) =>
              defaults.isSilent &= it.step.index < ImportStep.history.index,
        );

        expect(importer().peekDone(), isTrue);
        expect((await importer().missing()).steps, {ImportStep.settings});
      },
    );
  }

  // The step's note says for good that copies were left, so the mark has to be
  // there for good as well (review A's last look, a).
  test('sign-ins that came over at the second start are not brought a third '
      'time: a password that the person took out stays out', () async {
    await begin(owns: false);
    await writeHiveBox(dir, 'settings_box', {'player_subdl_pass': 'made-up'});
    await writeHiveBox(dir, 'history_box', {
      for (var i = 0; i < many; i++)
        'https://site.test/title/$i': historyRow(i),
    });
    await roomInTheDatabase(8);
    expect(await runFull(from: ImportStep.secrets), (
      ImportStep.history,
      V2ImportTrouble.noRoom,
    ));

    // The keychain takes them now, and the history still finds no room.
    freeSpace();
    await nextLaunch();
    await expectLater(importer().run(), throwsA(isA<V2ImportException>()));
    expect(secure.values, {SecureKeys.playerSubdlPass: 'made-up'});
    importer().postpone();
    secure.values.clear();

    await nextLaunch();
    await roomInTheDatabase(null);
    await importer().run();

    expect(secure.values, isEmpty);
    expect(prefs.containsRaw(SecureKeys.playerSubdlPass), isFalse);
    expect(importer().peekDone(), isTrue);
  });

  test(
    'a system that takes everything is believed: nothing is written twice',
    () async {
      await begin(owns: true);
      await writeHiveBox(dir, 'settings_box', {'theme_mode': 'dark'});
      final report = await importer().run();
      expect(report.verified, isTrue);
      await expectSettingsAtTheNextLaunch();
    },
  );
}
