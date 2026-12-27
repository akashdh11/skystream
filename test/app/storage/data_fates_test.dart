// Everything stored has a fate (plan 6F, task 6F-8a): each table, each setting,
// each sign-in, and each file or folder. Whoever adds one decides here what
// becomes of it when a person starts over, in `lib/app/storage/data_fates.dart`.
import 'dart:io';

import 'package:analyzer/dart/ast/token.dart' show Token;
import 'package:drift/drift.dart' show TableOrViewStatements;
import 'package:flutter/foundation.dart' show TargetPlatform;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart';
import 'package:skystream/app/storage/data_fates.dart';

import '../../architecture/support/dart_sources.dart';

/// The ways to a folder of the system's or of the app's, by which something is
/// stored: the plugin's functions, and what the app hands on.
const _waysToAFolder = {
  'getApplicationSupportDirectory',
  'getApplicationDocumentsDirectory',
  'getApplicationCacheDirectory',
  'getTemporaryDirectory',
  'getLibraryDirectory',
  'getDownloadsDirectory',
  'getExternalStorageDirectory',
  'getExternalStorageDirectories',
  'getExternalCacheDirectories',
  'appSupportDirectoryProvider',
  'systemTemp',
  'appTempDirectory',
};

/// The files that take one of [_waysToAFolder], each with what it stores there:
/// names of [storedFiles], or in words why there is none.
const _askers = <String, Set<String>>{
  'lib/app/bootstrap/app_startup.dart': {'– it asks whether there is room'},
  'lib/app/bootstrap/bootstrap.dart': {
    'diagnostics',
    'instance.lock',
    'focus.request',
    'skystream_plain_copies',
    'skystream.db*',
    'skystream_preferences.json*',
  },
  'lib/app/bootstrap/import_mark.dart': {'v2_import_running'},
  'lib/app/bootstrap/settings_folder.dart': {'– it closes the folder'},
  'lib/app/desktop/desktop_engine.dart': {'temp'},
  'lib/app/desktop/graphics_loss.dart': {'come_back.json*'},
  'lib/app/diagnostics/diagnostics_directory.dart': {'diagnostics'},
  'lib/app/storage/app_caches.dart': {'– it clears what others keep there'},
  'lib/app/storage/app_reset.dart': {
    'library_box.hive*',
    'history_box.hive*',
    'settings_box.hive*',
    'skystream-*.db*',
  },
  'lib/app/storage/old_player_leftover.dart': {
    '– it deletes what the player of v2 left',
  },
  'lib/app/storage/own_files.dart': {'– it deletes them all'},
  'lib/common/data/data_providers.dart': {
    'skystream.db*',
    'skystream-*.db*',
    '*.hive',
  },
  'lib/common/data/v2_download_folders.dart': {"– it looks for v2's films"},
  'lib/common/diagnostics/report_outlets.dart': {'shared-report', 'share_plus'},
  'lib/common/downloads/engine_home.dart': {'download_engine'},
  'lib/common/downloads/ios_downloads.dart': {'download_engine'},
  'lib/common/downloads/left_films.dart': {'v2_parts'},
  'lib/common/downloads/package_downloader.dart': {'backgroundDownloader*'},
  'lib/common/downloads/saved_files.dart': {'– what the person saves'},
  'lib/common/downloads/v2_arrivals.dart': {'– it takes films over'},
  'lib/common/downloads/v2_tasks.dart': {'backgroundDownloader*'},
  'lib/common/files/user_files.dart': {'user-file-*'},
  'lib/common/extensions/cloudstream_providers.dart': {
    'extensions/cloudstream',
  },
  'lib/common/extensions/extension_providers.dart': {
    'extensions/plugin',
    'extensions/cache/js',
  },
  'lib/common/extensions/nuvio_providers.dart': {'nuvio_plugins'},
  'lib/common/storage/earlier_loader_files.dart': {'loader'},
  'lib/common/updates/update_download.dart': {'update'},
  'lib/core/network/clearance/clearance.dart': {'clearance'},
  'lib/core/storage/app_temp_directory.dart': {'temp'},
  'lib/core/services/torrent_service.dart': {'torrent-link-*'},
  'lib/features/player/application/subtitle_folder.dart': {'subtitles-*'},
  'lib/features/player/application/subtitle_search_provider.dart': {'temp'},
  'packages/flutter_torrent_server/lib/torrserver_binary.dart': {
    'TorrServer*',
    'config.db',
  },
  'packages/sky_player_mpv/lib/src/engine/subtitle_fetch.dart': {
    '– it deletes its own when the film ends',
  },
};

/// The words of the code in [file], its comments left out.
Iterable<String> _wordsOf(SourceFile file) sync* {
  Token? token = file.unit.beginToken;
  while (token != null && !token.isEof) {
    yield token.lexeme;
    token = token.next;
  }
}

/// Puts a row into the table [name], with something in every column that has to
/// have it.
Future<void> _fill(AppDatabase db, String name) async {
  final columns = await db.customSelect('PRAGMA table_info("$name")').get();
  final values = {
    for (final column in columns)
      column.read<String>('name'):
          column.read<String>('type').toUpperCase() == 'TEXT' ? "'x'" : '1',
  };
  await db.customStatement(
    'INSERT INTO "$name" (${values.keys.map((c) => '"$c"').join(', ')}) '
    'VALUES (${values.values.join(', ')})',
  );
}

void main() {
  test('each table has a fate, and the clear does what it says', () async {
    final db = AppDatabase.memory();
    addTearDown(db.close);
    final tables = {for (final table in db.allTables) table.actualTableName};
    expect(tableFates.keys.toSet(), tables, reason: 'decide it in data_fates');
    for (final name in tables) {
      await _fill(db, name);
    }

    await clearUserData(db);
    for (final table in db.allTables) {
      final name = table.actualTableName;
      expect(
        await table.count().getSingle(),
        tableFates[name] == Fate.cleared ? 0 : 1,
        reason: name,
      );
    }
  });

  test('each setting has one fate', () {
    final cleared = [for (final key in clearedSettings) key.name];
    final kept = [for (final key in keptSettings) key.name];
    expect(
      [...cleared, ...kept],
      unorderedEquals([for (final key in PrefKeys.all) key.name]),
      reason: 'decide it in data_fates: cleared or kept',
    );
  });

  test('some settings stay, each for a reason that stands beside it', () {
    expect(
      [for (final key in keptSettings) key.name],
      unorderedEquals([
        PrefKeys.downloadDirectory.name,
        PrefKeys.cloudStreamEnabled.name,
        PrefKeys.nuvioEnabled.name,
        PrefKeys.stremioCinemetaHelps.name,
        PrefKeys.cloudStreamHomeProvider.name,
        PrefKeys.debridMark.name,
        PrefKeys.lastDeviceIsTv.name,
        PrefKeys.lastDeviceIsDesktopOs.name,
        PrefKeys.lastDeviceTotalRamMb.name,
        PrefKeys.v2SettingsBrought.name,
        PrefKeys.v2ImportTold.name,
        PrefKeys.hasLaunched.name,
        PrefKeys.profilesToErase.name,
        PrefKeys.v2ImportInterruptedLaunches.name,
        PrefKeys.v2ImportVersion.name,
      ]),
    );
  });

  test('each box of v2 has a fate, and the table of files says the same', () {
    expect(v2BoxFates.keys.toSet(), V2Box.values.toSet());
    for (final MapEntry(key: box, value: fate) in v2BoxFates.entries) {
      expect(
        storedFiles.any((file) => file.name == '${box.fileName}.hive*'),
        fate == Fate.cleared,
        reason: '${box.name}: what stays is under *.hive',
      );
    }
  });

  test('each secret has a fate, and only the two passwords of the subtitle '
      'services and the sync’s go', () {
    expect(secretFates.keys.toSet(), SecureKeys.all);
    expect(
      [
        for (final MapEntry(:key, :value) in secretFates.entries)
          if (value != Fate.kept) (key, value),
      ],
      unorderedEquals([
        (SecureKeys.playerOsPass, Fate.cleared),
        (SecureKeys.playerSubdlPass, Fate.cleared),
        (SecureKeys.syncSecret, Fate.cleared),
      ]),
    );
  });

  group('Reset Data writes over the settings', () {
    final names = {
      for (final key in PrefKeys.all) key.name,
      ...SecureKeys.all,
      SecretCopies.overtakenName,
      '${PrefKeys.customBaseUrlPrefix}some.extension',
      'doh_enabled',
      'doh_provider',
      'doh_custom_url',
      'nobody.knows',
    };
    final stays = {
      for (final key in keptSettings) key.name,
      ...SecureKeys.all,
      SecretCopies.overtakenName,
    };

    for (final platform in TargetPlatform.values) {
      final apple =
          platform == TargetPlatform.iOS || platform == TargetPlatform.macOS;
      test('on ${platform.name}', () {
        final writes = settingsAfterReset({
          ...names,
          if (apple) ...{
            'flutter.doh_custom_url',
            'flutter.some_setting_of_v2',
            'AppleLanguages',
          },
        }, platform: platform);
        expect(writes, {
          for (final name in names.difference(stays))
            if (!apple || name != 'nobody.knows') name: null,
          if (apple) 'flutter.doh_custom_url': null,
          'doh_enabled': false,
        });
      });
    }

    test(
      "another profile's go everywhere, but for a deletion of a sign-in that "
      'the store still owes',
      () {
        final id = '1' * 32;
        final signIn = ProfileNames.own(id, SecureKeys.traktAccessToken);
        final setting = ProfileNames.own(id, PrefKeys.playerAudioLanguage.name);
        for (final platform in TargetPlatform.values) {
          expect(settingsAfterReset({signIn, setting}, platform: platform), {
            setting: null,
            'doh_enabled': false,
          });
        }
        expect([isKeptCopy(signIn), isKeptCopy(setting)], [true, false]);
      },
    );

    test('and DNS over HTTPS is off also where nothing was stored', () {
      expect(settingsAfterReset({}, platform: TargetPlatform.android), {
        'doh_enabled': false,
      });
    });
  });

  test('each file and folder has a fate: who takes a way to a folder is known, '
      'with what it stores there', () {
    final askers = <String>{};
    for (final path in dartFilesUnder(Directory.current)) {
      if (path.endsWith('.g.dart')) continue;
      if (!path.startsWith('lib/') &&
          !RegExp(r'^packages/[a-z0-9_]+/lib/').hasMatch(path)) {
        continue;
      }
      final text = File(path).readAsStringSync();
      if (!_waysToAFolder.any(text.contains)) continue;
      if (_wordsOf(parseSource(path, text)).any(_waysToAFolder.contains)) {
        askers.add(path);
      }
    }
    expect(
      askers,
      _askers.keys.toSet(),
      reason: 'give what it stores a fate in data_fates.dart, and name it here',
    );
    final stored = {for (final file in storedFiles) file.name};
    for (final MapEntry(key: path, value: names) in _askers.entries) {
      for (final name in names) {
        if (name.startsWith('–')) continue;
        expect(stored, contains(name), reason: path);
      }
    }
  });
}
