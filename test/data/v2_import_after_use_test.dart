import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:sky_data/sky_data.dart';
import 'package:skystream/common/extensions/debrid_settings.dart'
    show DebridMark;
import 'package:skystream/common/tracking/tracker.dart';
import 'package:skystream/common/tracking/tracker_marks.dart';

// The importer knows a sign-in of v3's by the marks that the app keeps of it
// (plan 7A, R1). `sky_data` can't see who writes them, so their names are held
// together here. Its own tests are in sky_data's test/import.

/// What v2 kept of each service's sign-in, all of it made up.
const Map<Tracker, Map<String, String>> _ofV2 = {
  Tracker.trakt: {
    SecureKeys.traktAccessToken: 'made-up-1',
    SecureKeys.traktRefreshToken: 'made-up-2',
    SecureKeys.traktTokenExpiresAt: '1750000000000',
  },
  Tracker.simkl: {
    SecureKeys.simklAccessToken: 'made-up-3',
    SecureKeys.simklRefreshToken: 'made-up-4',
    SecureKeys.simklTokenExpiresAt: '1750000000000',
  },
  Tracker.myAnimeList: {
    SecureKeys.malAccessToken: 'made-up-5',
    SecureKeys.malRefreshToken: 'made-up-6',
  },
  Tracker.aniList: {SecureKeys.anilistAccessToken: 'made-up-7'},
};

const Map<String, String> _debridOfV2 = {
  SecureKeys.debridProvider: 'made-up-8',
  SecureKeys.debridApiKey: 'made-up-9',
  SecureKeys.debridUsername: 'made-up-10',
};

class _Secure implements SecureStore {
  final Map<String, String> values = {};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;

  @override
  Future<void> delete(String key) async => values.remove(key);
}

void main() {
  late Directory dir;
  late AppDatabase db;
  late Preferences prefs;
  late _Secure secure;

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('v2_import_after_use_');
    addTearDown(() => dir.deleteSync(recursive: true));
    db = AppDatabase.memory();
    addTearDown(db.close);
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    prefs = await Preferences.open();
    secure = _Secure();
    Hive.init(dir.path);
    await (await Hive.openBox<dynamic>(
      'settings_box',
    )).putAll({for (final secrets in _ofV2.values) ...secrets, ..._debridOfV2});
    await Hive.close();
  });

  Future<V2Importer> imported() async {
    final importer = V2Importer(
      db: db,
      prefs: prefs,
      secure: secure,
      copies: SecretCopies.among(prefs),
      v2Directory: dir,
    );
    await importer.run();
    return importer;
  }

  test('nobody touched a sign-in in v3: all of v2 come', () async {
    final importer = await imported();

    expect(secure.values, {
      for (final secrets in _ofV2.values) ...secrets,
      ..._debridOfV2,
    });
    expect((await importer.missing()).isEmpty, isTrue);
  });

  for (final tracker in Tracker.values) {
    for (final (what, write) in <(String, Future<void> Function(TrackerMarks))>[
      ('made', (marks) => marks.setAccount(TrackerMark.connected)),
      ('ended', (marks) => marks.setAccount(TrackerMark.left)),
      ('that nobody had', (marks) => marks.setAccount(TrackerMark.none)),
      ('whose account is known', (marks) => marks.setOwner('made-up')),
    ]) {
      test("a sign-in at ${tracker.title} $what in v3 is not v2's any "
          'more', () async {
        final store = TrackerSyncStore(db);
        await store.warm();
        await write(TrackerMarks(store, tracker));

        final importer = await imported();

        expect(secure.values, {
          for (final MapEntry(key: other, value: secrets) in _ofV2.entries)
            if (other != tracker) ...secrets,
          ..._debridOfV2,
        });
        expect((await importer.missing()).isEmpty, isTrue);
      });
    }
  }

  // By itself v3 marks debrid as off only once the import is over (tested with
  // debrid's settings), so either mark is a person's word.
  for (final (what, mark) in const [
    ('set up', DebridMark.setUp()),
    ('switched off', DebridMark.off()),
  ]) {
    test("debrid $what in v3 is not v2's any more", () async {
      await prefs.set(PrefKeys.debridMark, mark.text);

      final importer = await imported();

      expect(secure.values, {for (final secrets in _ofV2.values) ...secrets});
      expect((await importer.missing()).isEmpty, isTrue);
    });
  }
}
