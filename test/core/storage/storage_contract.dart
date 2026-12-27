/// What v2's storage answers, said once so any backend can be held to it.
///
/// [runStorageContract] registers the suite against a backend that [open]s. The
/// groups it registers are in `contract/`, one file each; a new group goes
/// there and is registered here. The suite states v2's behaviour through v2's
/// public API alone: the [V2StorageService] seam, the adapters over it
/// (`HistoryRepository`, `EpisodeWatchRepository`,
/// `SecureTokenStorage`, ...) and the providers the app reads them through. No
/// test opens a box or looks at a file. A setting is read by the name v2 gave
/// it, through `getPlayerSetting` or `getString`, which is how a v2 value
/// reaches it after an import; a backend that gives the same answers passes,
/// whatever it keeps them in. What only the Hive backend can show is in
/// `storage_contract_hive_test.dart`.
///
/// What the suite takes for granted of a backend is on [StorageHarness].
///
/// Every write is awaited before the next synchronous read. A backend that
/// answers reads from an in-memory view of its own may change that view only
/// once a write has completed, and the suite never reads ahead of one.
///
/// Every URL is on `*.example.test` and every name is neutral: no real site,
/// provider, add-on or title appears.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;

import '../../support/v2/v2_storage_service.dart';
import 'contract/downloads_contract.dart';
import 'contract/episode_watch_contract.dart';
import 'contract/episode_watch_marks_contract.dart';
import 'contract/extension_data_contract.dart';
import 'contract/history_contract.dart';
import 'contract/library_contract.dart';
import 'contract/outbox_contract.dart';
import 'contract/player_settings_contract.dart';
import 'contract/repositories_contract.dart';
import 'contract/secure_contract.dart';
import 'contract/settings_contract.dart';
import 'contract/support.dart';

/// A backend under test: the v2 storage seam, open and empty, and a container
/// that reads it.
///
/// What the suite takes for granted of one:
///
/// - **It is ready to read synchronously.** When `open` completes, [storage]
///   answers every synchronous read (`getWatchHistory`, `getPosition`,
///   `getLibraryItems`, the settings getters, ...) as an empty v2 install
///   would. A backend that keeps in-memory views of its own has warmed them.
///   The suite then awaits each write and reads straight after it, and expects
///   to see the write.
/// - **It runs on the real wall clock.** `saveProgress` and
///   `saveDownloadMetadata` stamp their rows with `DateTime.now()`. Tests
///   assert that a stamp lies between two readings of the clock, taken before
///   and after the write, and give one title a stamp a minute ahead of now so
///   that it is the newest. A backend with a clock of its own, or a fake one,
///   fails them.
/// - **The secure store is the suite's.** Before it calls `open`, the suite
///   installs an empty in-memory `FlutterSecureStorage` mock. A backend needs
///   none of its own and may touch the secure store in `open` and in `close`.
///   A test that needs a failing store installs one, and puts an empty one back
///   before `close` runs.
abstract class StorageHarness {
  /// The seam under test.
  V2StorageService get storage;

  /// A container whose `storageServiceProvider` is [storage], so the adapters,
  /// the repositories and the notifiers read what the test wrote.
  ProviderContainer get container;

  /// Disposes [container] and lets go of the backend and of what it wrote.
  Future<void> close();
}

/// Registers the contract for [backend], opening a fresh backend with [open]
/// for every test and closing it afterwards.
void runStorageContract(
  String backend,
  Future<StorageHarness> Function() open,
) {
  group('storage contract ($backend)', () {
    StorageHarness? opened;
    StorageHarness harness() {
      final current = opened;
      if (current == null) throw StateError('the backend is not open');
      return current;
    }

    final target = ContractBackend(
      storage: () => harness().storage,
      container: () => harness().container,
    );

    setUp(() async {
      // v2 logs a token it moves into the secure store, and a queue it cannot
      // read, through the app's logger, which prints outside a release build.
      // No test here reads the log, so it is off while one runs.
      final logging = talker.settings.enabled;
      talker.settings.enabled = false;
      addTearDown(() => talker.settings.enabled = logging);
      // The secure store belongs to the suite, not to the backend: see
      // [StorageHarness].
      FlutterSecureStorage.setMockInitialValues(<String, String>{});
      opened = await open();
    });
    tearDown(() async {
      final current = opened;
      opened = null;
      await current?.close();
    });

    settingsContract(target);
    historyContract(target);
    libraryContract(target);
    extensionDataContract(target);
    downloadsContract(target);
    outboxContract(target);
    episodeWatchMarksContract(target);
    secureTokensContract(target);
    group('repositories', () {
      watchHistoryContract(target);
      playerSettingsContract(target);
      episodeWatchContract(target);
    });
  });
}
