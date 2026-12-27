// The secrets a person had in v2, on a computer whose secure store refuses
// them (plan 6E, ruling 6E-R5): what the import leaves, what everybody who
// reads a secret gets from it, launch after launch, and that nothing else the
// app writes holds one.
//
// A test runs the app's own providers on a _Computer: v2's boxes, written by
// v2's own V2StorageService, the settings and a secure store of the test's. All
// three outlive a launch. Every secret is made up, and a comparison says only
// whether two are the same: a failure prints none.
import 'dart:async';
import 'dart:convert' show latin1;
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart' show Hive;
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart'
    show SharedPreferences;
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';
import 'package:sky_core/sky_core.dart' show FileCrashStore, LogFileSink;
import 'package:sky_data/sky_data.dart';
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:skystream/app/diagnostics/error_capture.dart';
import 'package:skystream/app/diagnostics/exit_reason_reader.dart';
import 'package:skystream/app/diagnostics/safe_start.dart';
import 'package:skystream/app/diagnostics/unclean_exit_marker.dart';
import 'package:skystream/common/data/data_providers.dart';
import 'package:skystream/common/extensions/debrid_service.dart';
import 'package:skystream/common/tracking/tracker.dart' show Tracker;
import 'package:skystream/common/tracking/tracker_sessions.dart'
    show trackerSessionsProvider;
import 'package:skystream/core/logger/app_logger.dart';
import 'package:skystream/core/storage/secure_token_storage.dart';
import 'package:skystream/features/settings/presentation/player_settings_provider.dart';

import '../../app/support/fake_diagnostics.dart' show QuietLogFileSink;
import '../../data/v2_fixtures.dart' show V2Fixture;
import '../../support/test_logging.dart';
import '../../support/v2/v2_storage_service.dart';

/// What the person had saved in v2, under all 14 names.
final Map<String, String> _saved = {
  for (final (place, name) in SecureKeys.v2.indexed) name: 'made-up-$place',
  SecureKeys.debridProvider: DebridProvider.realDebrid.id,
  SecureKeys.traktTokenExpiresAt: '4102444800000',
  SecureKeys.simklTokenExpiresAt: '4102444800000',
};

/// The platform's secure store.
final class _Store implements SecureStore {
  final Map<String, String> entries = {};

  /// What a call fails with, or null when the store takes it.
  Object? Function(String call, String name, String? value) refusal = (
    _,
    _,
    _,
  ) => null;

  Future<T> _asked<T>(
    String call,
    String name,
    T Function() answer, [
    String? value,
  ]) async {
    final error = refusal(call, name, value);
    if (error != null) throw error;
    return answer();
  }

  @override
  Future<String?> read(String key) => _asked('read', key, () => entries[key]);

  @override
  Future<void> write(String key, String value) =>
      _asked('write', key, () => entries[key] = value, value);

  @override
  Future<void> delete(String key) =>
      _asked('delete', key, () => entries.remove(key));
}

/// How a Mac's protected keychain answers a build without the entitlement for
/// it, as ours is: every call, always.
Object? _macRefuses(String call, String name, String? value) =>
    PlatformException(code: 'Unexpected security result code', details: -34018);

/// The settings on the disk.
base class _Settings extends InMemorySharedPreferencesAsync {
  _Settings() : super.empty();

  /// The name of everything that was written or removed.
  final List<String> written = [];

  /// What writing a text fails with, or null when it is taken.
  Object? Function(String name, String value) refusal = (_, _) => null;

  @override
  Future<bool> setString(
    String key,
    String value,
    SharedPreferencesOptions options,
  ) async {
    written.add(key);
    final error = refusal(key, value);
    if (error != null) throw error;
    return super.setString(key, value, options);
  }

  @override
  Future<bool> setBool(
    String key,
    bool value,
    SharedPreferencesOptions options,
  ) {
    written.add(key);
    return super.setBool(key, value, options);
  }

  @override
  Future<bool> setInt(String key, int value, SharedPreferencesOptions options) {
    written.add(key);
    return super.setInt(key, value, options);
  }

  @override
  Future<bool> setDouble(
    String key,
    double value,
    SharedPreferencesOptions options,
  ) {
    written.add(key);
    return super.setDouble(key, value, options);
  }

  @override
  Future<bool> setStringList(
    String key,
    List<String> value,
    SharedPreferencesOptions options,
  ) {
    written.add(key);
    return super.setStringList(key, value, options);
  }

  @override
  Future<bool> clear(
    ClearPreferencesParameters parameters,
    SharedPreferencesOptions options,
  ) {
    written.addAll(parameters.filter.allowList ?? const {});
    return super.clear(parameters, options);
  }
}

final class _Computer {
  _Computer._(this.folder);

  /// One that v2 left [secrets] on, in its own box, as it did where its secure
  /// store refused them.
  static Future<_Computer> withV2(Map<String, String> secrets) async {
    final computer = _Computer.empty();
    V2Fixture.mockPathProvider(computer.folder);
    final v2 = V2StorageService();
    await v2.init();
    for (final MapEntry(:key, :value) in secrets.entries) {
      await v2.setString(key, value);
    }
    await Hive.close();
    return computer;
  }

  /// One without v2.
  static _Computer empty() {
    final folder = Directory.systemTemp.createTempSync('plain_copies_');
    final computer = _Computer._(folder);
    addTearDown(() async {
      await computer.quit();
      folder.deleteSync(recursive: true);
    });
    return computer;
  }

  /// The app's support folder: v2's boxes and the database.
  final Directory folder;
  final _Store store = _Store();
  final _Settings settings = _Settings();

  final DatabaseCloses _closes = DatabaseCloses();
  ProviderContainer? _app;
  late Preferences _prefs;

  /// Starts the app anew, as start-up does: the import runs when it hasn't.
  Future<ProviderContainer> launch() async {
    await quit();
    SharedPreferencesAsyncPlatform.instance = settings;
    _prefs = await Preferences.open();
    final app = _app = ProviderContainer(
      overrides: [
        appSupportDirectoryProvider.overrideWithValue(folder),
        preferencesProvider.overrideWithValue(_prefs),
        databaseClosesProvider.overrideWithValue(_closes),
        platformSecureStoreProvider.overrideWithValue(store),
        debridServiceProvider.overrideWith(_AcceptsEveryKey.new),
      ],
    );
    await app.read(dataReadyProvider.future);
    return app;
  }

  Future<void> quit() async {
    _app?.dispose();
    _app = null;
    await _closes.settle(const Duration(seconds: 10));
  }

  /// The names that have a plain copy, the empty copies among them.
  Set<String> get copies => SecureKeys.all.where(_prefs.containsRaw).toSet();

  /// Waits for the store to have taken every copy, for 5 s at most.
  Future<void> untilNoCopies() async {
    final deadline = DateTime.now().add(const Duration(seconds: 5));
    while (copies.isNotEmpty && DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
  }
}

/// The debrid service, which has no network here: every key is good.
class _AcceptsEveryKey extends DebridService {
  _AcceptsEveryKey(super.ref);

  @override
  Future<DebridChecked> verify({
    required DebridProvider provider,
    required String apiKey,
    required CallScope scope,
  }) async => const DebridAccount(name: 'made-up-name');
}

/// Whether each part of the app that keeps a secret finds the person signed
/// in, with what they have in [secrets].
Future<Map<String, bool>> _signedIn(
  ProviderContainer app,
  Map<String, String> secrets,
) async {
  final debrid = await app.read(debridSettingsProvider.future);
  // Each session sends its own token, and none of these needs a new one first.
  Future<bool> sends(Tracker tracker, String name) => app
      .read(trackerSessionsProvider)
      .of(tracker)
      .call((access) async => access.token == secrets[name])
      .catchError(
        (Object _) => false,
        test: (error) => error is TrackerFailure,
      );
  // The two passwords come after the rest of the player's settings.
  bool passwords() {
    final player = app.read(playerSettingsProvider).requireValue;
    return player.osPassword == (secrets[SecureKeys.playerOsPass] ?? '') &&
        player.subdlPassword == (secrets[SecureKeys.playerSubdlPass] ?? '');
  }

  final deadline = DateTime.now().add(const Duration(seconds: 5));
  while (!passwords() && DateTime.now().isBefore(deadline)) {
    await Future<void>.delayed(const Duration(milliseconds: 1));
  }
  // As its feed reads it: a read that throws is signed out.
  final homeRow = await app
      .read(secureStoreProvider)
      .read(SecureKeys.traktAccessToken)
      .catchError((_) => null);
  return {
    'debrid':
        debrid.provider.id == secrets[SecureKeys.debridProvider] &&
        debrid.apiKey == secrets[SecureKeys.debridApiKey] &&
        debrid.username == secrets[SecureKeys.debridUsername],
    'Trakt': await sends(Tracker.trakt, SecureKeys.traktAccessToken),
    'Simkl': await sends(Tracker.simkl, SecureKeys.simklAccessToken),
    'MyAnimeList': await sends(Tracker.myAnimeList, SecureKeys.malAccessToken),
    'AniList': await sends(Tracker.aniList, SecureKeys.anilistAccessToken),
    'the subtitle accounts': passwords(),
    "Home's row from Trakt": homeRow == secrets[SecureKeys.traktAccessToken],
  };
}

Matcher get _everywhere => everyElement(isTrue);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    // v2's own preferences, which the import looks into for extensions.
    SharedPreferences.setMockInitialValues({});
    final platform = SharedPreferencesAsyncPlatform.instance;
    addTearDown(() => SharedPreferencesAsyncPlatform.instance = platform);
    final printing = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {};
    addTearDown(() => debugPrint = printing);
    talker.cleanHistory();
    addTearDown(talker.cleanHistory);
  });

  group(
    'a Mac whose keychain refuses every call, after the update from v2',
    () {
      test('has every sign-in of v2, at each launch', () async {
        final mac = await _Computer.withV2(_saved);
        mac.store.refusal = _macRefuses;

        for (final launch in ['the one with the import', 'the next one']) {
          final app = await mac.launch();
          final signedIn = await _signedIn(app, _saved);
          expect(signedIn.values, _everywhere, reason: '$launch: $signedIn');
          expect(mac.copies, SecureKeys.v2, reason: launch);
          final secrets = app.read(secureStoreProvider) as AppSecrets;
          expect(secrets.unprotected, isTrue, reason: launch);
        }
      });

      test('keeps a new debrid key, and a sign-out', () async {
        final mac = await _Computer.withV2(_saved);
        mac.store.refusal = _macRefuses;
        var app = await mac.launch();
        final debrid = app.read(debridSettingsProvider.notifier);
        final saved = await debrid.save(
          DebridProvider.allDebrid,
          'made-up-new',
          scope: CallScope(),
        );
        expect(saved, isA<DebridKept>());

        app = await mac.launch();
        final kept = await app.read(debridSettingsProvider.future);
        expect(kept.provider, DebridProvider.allDebrid);
        expect(kept.apiKey == 'made-up-new', isTrue);
        await app.read(debridSettingsProvider.notifier).clear();

        app = await mac.launch();
        final gone = await app.read(debridSettingsProvider.future);
        expect(gone.isConfigured, isFalse);
        expect(gone.username, isNull);
      });

      test('moves them into the keychain once that takes them, with everybody '
          'signed in', () async {
        final mac = await _Computer.withV2(_saved);
        // An older key in the keychain, which the person has replaced since.
        mac.store.entries[SecureKeys.debridApiKey] = 'made-up-old';
        mac.store.refusal = _macRefuses;
        var app = await mac.launch();
        await app
            .read(secureTokenStorageProvider)
            .delete(SecureKeys.playerOsPass);
        final now = {..._saved}..remove(SecureKeys.playerOsPass);

        mac.store.refusal = (_, _, _) => null;
        app = await mac.launch();
        final debrid = await app.read(debridSettingsProvider.future);
        expect(debrid.apiKey == now[SecureKeys.debridApiKey], isTrue);
        await mac.untilNoCopies();
        expect(mac.copies, isEmpty);
        expect(
          (app.read(secureStoreProvider) as AppSecrets).unprotected,
          isFalse,
        );
        expect(mapEquals(mac.store.entries, now), isTrue);

        app = await mac.launch();
        expect(
          (await app.read(debridSettingsProvider.future)).isConfigured,
          isTrue,
        );
        expect(mac.copies, isEmpty);
      });
    },
  );

  test(
    'a secure store that takes everything: the import leaves no plain copy, '
    'and nothing done with a secret afterwards writes to the settings',
    () async {
      final computer = await _Computer.withV2(_saved);
      final app = await computer.launch();
      final signedIn = await _signedIn(app, _saved);
      expect(signedIn.values, _everywhere, reason: '$signedIn');
      expect(computer.settings.written, isNotEmpty, reason: 'the import did');
      expect(computer.settings.written.where(SecureKeys.all.contains), isEmpty);
      expect(mapEquals(computer.store.entries, _saved), isTrue);

      computer.settings.written.clear();
      final secrets = app.read(secureStoreProvider) as AppSecrets;
      for (final name in SecureKeys.all) {
        await secrets.write(name, 'made-up-new');
        await secrets.write(name, 'made-up-newer');
        expect(await secrets.read(name) == 'made-up-newer', isTrue);
        await secrets.delete(name);
        await secrets.settle();
      }
      expect(computer.settings.written, isEmpty);
      expect(computer.copies, isEmpty);
      expect(computer.store.entries, isEmpty);
    },
  );

  group('what the app writes besides its settings', () {
    late Directory diagnostics;
    late FileCrashStore crashes;
    late List<String> uncaught;

    // The parts of lib/app/diagnostics on a folder of their own, put together
    // as bootstrap puts them.
    setUp(() async {
      diagnostics = Directory.systemTemp.createTempSync('plain_copies_log_');
      final sink = LogFileSink(dir: diagnostics);
      final flutterOnError = FlutterError.onError;
      final platformOnError = PlatformDispatcher.instance.onError;
      appLogRing.clear();
      attachLogFileSink(sink);
      crashes = FileCrashStore(diagnostics);
      installErrorCapture(ring: appLogRing, store: crashes);
      addTearDown(() async {
        debugResetErrorCapture();
        FlutterError.onError = flutterOnError;
        PlatformDispatcher.instance.onError = platformOnError;
        await sink.close();
        attachLogFileSink(QuietLogFileSink());
        appLogRing.clear();
        diagnostics.deleteSync(recursive: true);
      });
      final marker = UncleanExitMarker(diagnostics);
      await SafeStart(diagnostics).evaluate();
      await marker.arm();
      await ExitReasonReader(
        dir: diagnostics,
        marker: marker,
        android: false,
      ).sinceLastCheck();
      uncaught = [];
    });

    /// Runs [body] as the app runs: an error that nobody catches goes to the
    /// error capture.
    Future<void> asTheApp(Future<void> Function() body) {
      final done = Completer<void>();
      runZonedGuarded(() => body().whenComplete(done.complete), (error, stack) {
        uncaught.add('${error.runtimeType}');
        PlatformDispatcher.instance.onError!(error, stack);
      });
      return done.future;
    }

    /// The files under [folders] that hold one of [sought], v2's own boxes left
    /// out: they are as v2 left them. What the log and the crash store were told
    /// before is on the disk by then: the store answers in the order it is asked.
    Future<Set<String>> filesWith(
      Iterable<String> sought,
      List<Directory> folders,
    ) async {
      await flushAppLog();
      await crashes.recent();
      return {
        for (final folder in folders)
          for (final file in folder.listSync(recursive: true).whereType<File>())
            if (!const {'.hive', '.lock'}.contains(p.extension(file.path)))
              if (sought.any(latin1.decode(file.readAsBytesSync()).contains))
                p.basename(file.path),
      };
    }

    test('holds no secret and no name of one, whatever is refused', () async {
      // The worst a plugin could throw: it quotes what it was asked.
      Object quoting(String call, String name, [String? value]) =>
          PlatformException(
            code: 'Libsecret error',
            message: '$call $name $value',
            details: '$name $value',
          );
      final values = {
        for (final (place, name) in SecureKeys.all.indexed)
          name: 'made-up-planted-$place',
      };
      final sought = [...values.values, ...values.keys];

      final updated = await _Computer.withV2({
        for (final name in SecureKeys.v2) name: values[name]!,
      });
      final fresh = _Computer.empty();
      await asTheApp(() async {
        for (final computer in [updated, fresh]) {
          computer.store.refusal = quoting;
          final app = await computer.launch();
          await _signedIn(app, computer == updated ? values : const {});
          final secrets = app.read(secureStoreProvider) as AppSecrets;
          for (final MapEntry(key: name, :value) in values.entries) {
            Future<void> tried(Future<void> call) => call.catchError((_) {});
            await tried(secrets.read(name));
            await tried(secrets.write(name, value));
            await tried(secrets.read(name));
            await tried(secrets.settle());
            await tried(secrets.delete(name));
            computer.settings.refusal = (name, value) =>
                quoting('set', name, value);
            await tried(secrets.write(name, value));
            await tried(secrets.delete(name));
            computer.settings.refusal = (_, _) => null;
          }
          await computer.quit();
        }
      });
      final everything = [diagnostics, updated.folder, fresh.folder];

      expect(uncaught, isEmpty);
      expect(await filesWith(sought, everything), isEmpty);
      expectLogHoldsNone(sought);
      // What it does say: the call and the kind of failure.
      for (final call in ['read', 'write', 'delete']) {
        final line = 'a $call was refused (PlatformException, Libsecret error)';
        expect(await filesWith([line], everything), {'app.log'}, reason: call);
      }

      // And the same search finds a refusal that is logged, or not caught.
      final refusal = quoting('write', SecureKeys.debridUsername, 'made-up-0');
      talker.warning('refused', refusal);
      await asTheApp(() async => unawaited(Future<void>.error(refusal)));
      await pumpEventQueue();
      expect(await filesWith([SecureKeys.debridUsername], everything), {
        'app.log',
        'crashes.jsonl',
      });
      expect(
        () => expectLogHoldsNone([SecureKeys.debridUsername]),
        throwsA(isA<TestFailure>()),
      );
    });
  });
}
