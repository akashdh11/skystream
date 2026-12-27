/// No sign-in is in a report (plan 6F, R4), although each may lie in the open
/// beside it: a store that refuses a password leaves it as a plain copy, among
/// the settings or in a file of its own (plan 6E, R5).
///
/// The first test has them all lie there and writes a report as the app does.
/// The second keeps what writes one away from every place they lie in. What is
/// taken out of a line of the log is packages/sky_core's log_cleaning_test's.
///
/// The texts are made up anew for each run, and a failure names the entry and
/// never what is in it.
library;

import 'dart:io';
import 'dart:math' show Random;

import 'package:flutter/foundation.dart'
    show TargetPlatform, debugDefaultTargetPlatformOverride;
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_core/sky_core.dart'
    show CrashKind, CrashRecord, DeviceFacts, FileCrashStore, LogFileSink;
import 'package:sky_data/sky_data.dart'
    show
        AppSecrets,
        CopiesFile,
        PrefKey,
        PrefKeys,
        SecretCopies,
        SecureKeys,
        SecureStore;
import 'package:skystream/common/app_info/app_version.dart'
    show keptAppVersionProvider;
import 'package:skystream/common/data/data_providers.dart'
    show appSupportDirectoryProvider, preferencesProvider;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show crashStoreProvider;
import 'package:skystream/common/diagnostics/report_writer.dart';
import 'package:skystream/core/logger/app_logger.dart'
    show attachLogFileSink, talker;

import '../../app/support/test_preferences.dart';
import '../../architecture/support/dart_sources.dart';

/// The settings that hold what only their owner may know.
const List<PrefKey<Object?>> _private = [
  PrefKeys.tmdbApiKey,
  PrefKeys.nuvioTmdbApiKey,
  PrefKeys.playerOsKey,
  PrefKeys.playerOsUser,
  PrefKeys.playerSsKey,
  PrefKeys.playerSubdlKey,
  PrefKeys.playerSubdlEmail,
];

/// A store that refuses every call, as the keychain does to an app without Apple's
/// signature.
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

void main() {
  test('a report holds none of the sign-ins that lie beside it', () async {
    final random = Random();
    String madeUp() =>
        [for (var i = 0; i < 6; i++) random.nextInt(1 << 32).toRadixString(36)]
            .join();
    final planted = <String, String>{};
    String plant(String entry) => planted[entry] = madeUp();

    final private = await Directory.systemTemp.createTemp('report_secrets');
    addTearDown(() => private.delete(recursive: true));
    final support = await Directory(p.join(private.path, 'files')).create();
    final logs = await Directory(p.join(support.path, 'diagnostics')).create();
    final settings = await testPreferences();
    for (final key in _private) {
      await settings.setRaw(key.name, plant('settings: ${key.name}'));
    }
    // Each sign-in as both kinds of copy: among the settings, and in the file.
    AppSecrets secrets(SecretCopies copies) => AppSecrets(
      store: _Refusing(),
      copies: copies,
      log: (_, message) => talker.warning(message),
    );
    final file = SecretCopies.androidFile(support);
    final stores = {
      'settings': secrets(SecretCopies.among(settings)),
      'file': secrets(
        SecretCopies.apart(() => CopiesFile.open(file), settings: settings),
      ),
    };
    final sink = LogFileSink(dir: logs);
    attachLogFileSink(sink);
    addTearDown(sink.close);
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    for (final MapEntry(key: place, value: store) in stores.entries) {
      debugDefaultTargetPlatformOverride = place == 'file'
          ? TargetPlatform.android
          : TargetPlatform.macOS;
      for (final name in SecureKeys.all) {
        final text = plant('$place: $name');
        if (place == 'file' && SecureKeys.copiedOnlyShutOut.contains(name)) {
          // Kept in the store only, so what the store refuses is kept nowhere.
          await expectLater(
            store.write(name, text),
            throwsA(isA<PlatformException>()),
            reason: '$place: $name',
          );
          continue;
        }
        await store.write(name, text);
        expect(await store.read(name) == text, isTrue, reason: '$place: $name');
      }
    }
    debugDefaultTargetPlatformOverride = null;
    expect(await file.exists(), isTrue);
    expect(settings.containsRaw(SecureKeys.syncSecret), isTrue);
    talker.info('the app went on');
    final crashes = FileCrashStore(logs);
    await crashes.record(
      CrashRecord(
        time: DateTime.utc(2026, 12, 22),
        kind: CrashKind.exit,
        message: 'nativeCrash: ',
      ),
    );

    final container = ProviderContainer.test(
      overrides: [
        preferencesProvider.overrideWithValue(settings),
        appSupportDirectoryProvider.overrideWithValue(support),
        crashStoreProvider.overrideWithValue(crashes),
        keptAppVersionProvider.overrideWith((ref) async => '3.0.0 +50'),
        deviceFactsProvider.overrideWithValue(
          const DeviceFacts(
            isTv: false,
            isDesktopOs: false,
            osLowRamFlag: false,
            is32BitUserland: false,
            totalRamMb: 4000,
          ),
        ),
      ],
    );
    final report = await container.read(reportWriterProvider).write();
    expect(report, contains('3.0.0 +50'));
    expect(report, contains('nativeCrash'));
    expect(report, contains('the app went on'), reason: "the file's log");
    expect(planted, hasLength(_private.length + 2 * SecureKeys.all.length));
    for (final MapEntry(key: entry, value: text) in planted.entries) {
      expect(report.contains(text), isFalse, reason: entry);
    }
  });

  test('nothing that writes a report knows where a sign-in lies', () {
    // Each of these reads the settings, their plain copies or the store.
    final closed = RegExp(
      'package:(sky_data|shared_preferences|flutter_secure_storage)|'
      'package:skystream/common/(data|settings|accounts)/',
    );
    const folder = 'lib/common/diagnostics';
    final files = loadSources([
      for (final file in dartFilesUnder(Directory(folder)))
        if (!file.endsWith('.g.dart')) '$folder/$file',
    ]);
    expect(
      files.map((file) => p.basename(file.path)),
      containsAll([
        'app_report.dart',
        'log_tail.dart',
        'report_outlets.dart',
        'report_writer.dart',
        'send_report.dart',
      ]),
    );
    expect([
      for (final file in files)
        for (final directive in directivesOf(file))
          if (closed.hasMatch(directive.uri)) '${file.path}: ${directive.uri}',
    ], isEmpty);
  });
}
