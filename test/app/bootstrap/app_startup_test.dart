// Task 1G-13: AppStartup, the work after the first frame. It opens the data
// layer, runs the v2 import behind the migration screen, wires the diagnostics,
// schedules the idle housekeeping, applies the imported settings and marks
// start-up complete.
//
// Each test builds a _Harness: a container over in-memory preferences, with the
// first frame, the data layer, the importer, the image cache, the artwork
// observer, the clearance hook, the HTTP cache, the network, the diagnostics,
// the JS pool, SkyStream's runtime and plugin root, CloudStream's runtime and
// plugin store, and the extensions' failure rows overridden, and the real
// lifecycle, bus, scheduler and timeline.
// The container is disposed at the end of each body, before flutter_test looks
// for pending timers.
import 'dart:async';
import 'dart:convert' show jsonDecode, jsonEncode;
import 'dart:io';
import 'dart:typed_data' show Uint8List;
import 'dart:ui' show AppExitResponse;

import 'package:cached_network_image/cached_network_image.dart'
    show CachedNetworkImageProvider;
import 'package:clock/clock.dart';
import 'package:cs3_engine/cs3_engine.dart' show Cs3Client;
import 'package:dio/dio.dart'
    show Dio, DioException, HttpClientAdapter, RequestOptions, ResponseBody;
import 'package:drift/drift.dart' show LazyDatabase, driftRuntimeOptions;
import 'package:connectivity_plus/connectivity_plus.dart'
    show ConnectivityResult;
import 'package:file_picker/file_picker.dart' show FilePickerPlatform;
import 'package:flutter/foundation.dart'
    show
        TargetPlatform,
        ValueNotifier,
        debugDefaultTargetPlatformOverride,
        debugPrint;
import 'package:flutter/painting.dart'
    show ImageInfo, OneFrameImageStreamCompleter, PaintingBinding;
import 'package:flutter/services.dart'
    show
        EventChannel,
        MethodCall,
        MethodChannel,
        PlatformException,
        StandardMethodCodec;
import 'package:flutter/widgets.dart' show AppLifecycleState, Locale, SizedBox;
import 'package:flutter_cache_manager/flutter_cache_manager.dart'
    show
        CacheObject,
        HttpFileService,
        MemoryCacheSystem,
        NonStoringObjectProvider;
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderContainer, Ref;
import 'package:flutter_secure_storage/flutter_secure_storage.dart'
    show FlutterSecureStorage;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show MaterialApp;
import 'package:nightfall/nightfall.dart'
    show ArtworkMemoryPressureObserver, DeviceClass, NfTheme, NfToastHost;
import 'package:package_info_plus/package_info_plus.dart' show PackageInfo;
import 'package:path/path.dart' as p;
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart'
    show SharedPreferencesOptions;
import 'package:sky_core/sky_core.dart'
    show
        CrashKind,
        DeviceFacts,
        DownloadPhase,
        ExitReason,
        ExitReasonKind,
        ExtensionId,
        ExtensionSystem,
        FileCrashStore,
        IdlePriority,
        IdleTask,
        LogFileSink,
        LogLevel,
        MemoryPressureLevel,
        MultimediaItem,
        SafeStartDecision,
        TmdbConfig;
import 'package:sky_data/sky_data.dart'
    show
        AppDatabase,
        DownloadFile,
        DownloadRecord,
        DownloadRecordStore,
        DownloadSideFile,
        ExtensionDataStore,
        ExtensionIds,
        ExtensionPluginRecord,
        ExtensionPluginStore,
        ExtensionRepository,
        ExtensionRepositoryStore,
        ImportMissing,
        ImportProgress,
        ImportReport,
        ImportStep,
        PrefKeys,
        Preferences,
        Profile,
        ProfileStore,
        SettledSettings,
        V2ImportException,
        V2ImportTrouble,
        V2Importer,
        repositoryAt;
import 'package:sky_data/in_memory.dart' show InMemoryProfileStore;
import 'package:sky_extensions/sky_extensions.dart'
    show
        CallPriority,
        CallScope,
        CatalogPass,
        CatalogSystemReport,
        CatalogUpkeep,
        CloudStreamPages,
        CloudStreamRuntime,
        ExtensionCall,
        ExtensionCancelled,
        ExtensionCatalog,
        ExtensionLane,
        ExtensionRuntime,
        JsBytecodeCache,
        JsPool,
        NuvioRuntime,
        NuvioStreamRequest,
        SkyStreamRuntime,
        StremioRuntime,
        StremioStreamRequest;
import 'package:sky_net/sky_net.dart'
    show ClearanceHook, DohResolver, HttpCachePolicy, HttpCacheStore;
import 'package:skystream/app/app_providers.dart'
    show artworkMemoryPressureObserverProvider;
import 'package:skystream/app/background/app_idle_scheduler_provider.dart';
import 'package:skystream/app/background/idle_scheduler.dart'
    show AppIdleScheduler, ConnectivityCostProbe, NetworkCostProbe;
import 'package:skystream/app/background/idle_signals.dart'
    show FlutterIdleSignals;
import 'package:skystream/app/bootstrap/app_startup.dart';
import 'package:skystream/app/bootstrap/first_frame.dart';
import 'package:skystream/app/bootstrap/import_mark.dart'
    show importMarkProvider;
import 'package:skystream/app/bootstrap/settings_folder.dart';
import 'package:skystream/app/bootstrap/startup_phase.dart';
import 'package:skystream/app/desktop/awake.dart' show systemAwakeProvider;
import 'package:skystream/app/desktop/system_awake.dart' show SystemAwake;
import 'package:skystream/app/diagnostics/app_diagnostics.dart';
import 'package:skystream/app/diagnostics/exit_reason_reader.dart';
import 'package:skystream/app/diagnostics/safe_start.dart';
import 'package:skystream/app/diagnostics/unclean_exit_marker.dart';
import 'package:skystream/app/extensions/cloudstream_join.dart'
    show CloudStreamJoin;
import 'package:skystream/app/router/player_on_top.dart'
    show playerOnTopProvider;
import 'package:skystream/app/shell/crash_notice.dart'
    show CrashNotice, crashNoticeProvider;
import 'package:skystream/app/shell/import_news.dart'
    show ImportNews, importNewsProvider;
import 'package:skystream/app/shell/update_prompt.dart'
    show UpdatePrompt, updatePromptProvider;
import 'package:skystream/app/storage/app_caches.dart'
    show
        earlierLoaderFilesProvider,
        earlierTempFilesProvider,
        oldPlayerLeftoverProvider;
import 'package:skystream/common/app_info/app_version.dart';
import 'package:skystream/common/artwork/artwork_providers.dart';
import 'package:skystream/common/artwork/sky_image_cache_manager.dart';
import 'package:skystream/common/background/background_updates_provider.dart';
import 'package:skystream/common/data/data_providers.dart';
import 'package:skystream/common/device/device_facts_provider.dart';
import 'package:skystream/common/diagnostics/startup_timeline.dart';
import 'package:skystream/common/downloads/download_manager.dart'
    show downloadManagerProvider;
import 'package:skystream/common/downloads/downloads_at_work.dart';
import 'package:skystream/common/downloads/left_overs.dart';
import 'package:skystream/common/downloads/out_of_sight.dart';
import 'package:skystream/common/downloads/taken_up.dart';
import 'package:skystream/common/extensions/cloudstream_providers.dart';
import 'package:skystream/common/extensions/app_clearance_access.dart';
import 'package:skystream/common/extensions/extension_attention.dart';
import 'package:skystream/common/extensions/extension_providers.dart';
import 'package:skystream/common/extensions/extension_updates.dart';
import 'package:skystream/common/extensions/extension_windows.dart';
import 'package:skystream/common/extensions/link_gatherer.dart';
import 'package:skystream/common/extensions/nuvio_providers.dart';
import 'package:skystream/common/extensions/sources_calls.dart';
import 'package:skystream/common/extensions/stremio_providers.dart';
import 'package:skystream/common/home/home_starter.dart'
    show HomeStarter, homeStarterProvider;
import 'package:skystream/common/l10n/app_locale.dart';
import 'package:skystream/common/l10n/app_localizations_delegates.dart';
import 'package:skystream/common/lifecycle/app_lifecycle_controller.dart'
    show appLifecycleControllerProvider;
import 'package:skystream/common/lifecycle/memory_pressure.dart';
import 'package:skystream/common/navigation/root_navigator_key.dart';
import 'package:skystream/common/net/net_providers.dart';
import 'package:skystream/common/profiles/profile_choice.dart';
import 'package:skystream/common/profiles/profiles.dart';
import 'package:skystream/common/storage/app_cache.dart' show OwnedCache;
import 'package:skystream/common/sync/sync.dart' show Sync, syncProvider;
import 'package:skystream/common/updates/app_update.dart';
import 'package:skystream/common/tracking/tracker.dart'
    show SignInService, TrackerAccount, TrackerSession;
import 'package:skystream/common/tracking/tracker_sessions.dart'
    show
        TrackerSessions,
        TrackerUpkeep,
        trackerSessionsProvider,
        trackerUpkeepProvider;
import 'package:skystream/core/logger/app_logger.dart'
    show appLogRing, attachLogFileSink, talker;
import 'package:skystream/features/player/domain/qoe_log.dart' show QoeLog;
import 'package:skystream/features/player/data/player_platform_service.dart'
    show fullScreenModeActive;

import '../support/bootstrap_test_hygiene.dart';
import '../support/fake_diagnostics.dart';
import '../support/fake_connectivity.dart';
import '../support/fake_import_mark.dart';
import '../support/fake_network_cost_probe.dart';
import '../support/floor_count.dart';
import '../support/lifecycle_walk.dart';

import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../features/extensions/support/cloudstream_page_fakes.dart'
    show FakePage;
import '../../support/fake_cs3_engine.dart';
import '../../support/fake_extension_http.dart';
import '../../support/recording_idle_scheduler.dart';
import '../support/test_cloudstream.dart';
import '../support/test_js_pool.dart';
import '../support/test_preferences.dart';

/// What a phone reports: not a TV, not a desktop, and 4 GB of RAM.
const DeviceFacts _phone = DeviceFacts(
  isTv: false,
  isDesktopOs: false,
  osLowRamFlag: false,
  is32BitUserland: false,
  totalRamMb: 4096,
);

const DeviceFacts _tv = DeviceFacts(
  isTv: true,
  isDesktopOs: false,
  osLowRamFlag: false,
  is32BitUserland: false,
  totalRamMb: 2048,
);

/// Preferences that hold an import that already ran.
const _done = {'v2_import_version': 1};

/// window_manager's channel, which `restoreWindowState` calls (1G-7's tests
/// answer it the same way).
const _windowManager = MethodChannel('window_manager');

/// What the importer reports when it is done.
const _report = ImportReport(steps: {}, elapsed: Duration.zero);

/// CloudStream's root in the harness: a folder that is never made, which a
/// plugin's `file` resolves under.
const _cloudStreamRoot = '/data/support/extensions/cloudstream';

/// SkyStream's plugin root in the harness (plan 2H-5): a folder that is never
/// made, which a plugin's folder is named under. No test calls a plugin, so
/// none is read.
const _skyStreamRoot = '/data/support/extensions/plugin';

// The cap on a recurring task that lost its floor: each fake that a recurring
// task reaches counts its calls per the task's floor ([FloorCount]) and calls
// `onRunaway` past [kRunawayCap] within one, the harness stops the scheduler
// then, and `dispose()` fails the test. Per floor, so that a test that pumps
// many hours is not taken for one whose task lost its floor (backlog g33).

/// The cache's records, holding none, that count the trims which read them
/// (`getAllObjects`, once a trim) per the trim's floor, 30 min: the default
/// manager's, so that its trims are capped too.
class _CountingRecords extends NonStoringObjectProvider {
  _CountingRecords() {
    _count.onRunaway = () => onRunaway?.call();
  }

  final FloorCount _count = FloorCount(const Duration(minutes: 30));
  void Function()? onRunaway;

  @override
  Future<List<CacheObject>> getAllObjects() {
    _count.note();
    return super.getAllObjects();
  }
}

/// What extensions keep, as far as start-up may ask it: who is settled, which
/// reads nothing. Whatever else it asked would fail.
class _NothingSettled extends Fake implements ExtensionDataStore {
  @override
  Stream<SettledSettings> get settled => const Stream.empty();
}

/// An importer that reports [progress], writes [writes] to the preferences as
/// the settings step would, then goes through the steps that aren't done, and
/// returns, or throws at the first of [bad].
class _FakeImporter extends Fake implements V2Importer {
  _FakeImporter({
    this.progress = const [],
    this.writes = const {},
    bool fail = false,
    Set<ImportStep> bad = const {},
    this.takes = Duration.zero,
    Set<ImportStep> done = const {},
    Set<ImportStep> givenUpBefore = const {},
    this.tellsSteps = false,
  }) : bad = {...bad, if (fail) ImportStep.history},
       done = {...done, ...givenUpBefore},
       _givenUpBefore = givenUpBefore;

  final List<ImportProgress> progress;
  final Map<String, Object> writes;

  /// The steps that can't be brought over: a run stops at the first of them, as
  /// long as it isn't given up. A test may change them between runs.
  final Set<ImportStep> bad;

  /// Whether a run throws, after its progress and its writes, at the history.
  bool get fail => bad.contains(ImportStep.history);
  set fail(bool fails) =>
      fails ? bad.add(ImportStep.history) : bad.remove(ImportStep.history);

  /// How long a run goes on, before it ends either way.
  final Duration takes;

  /// The steps that are over: brought by a run, or given up.
  final Set<ImportStep> done;

  /// Whether a run tells of the steps as the real one does: of each that is
  /// done its start and its end, and of each other its start.
  final bool tellsSteps;

  final Set<ImportStep> _givenUpBefore;

  /// What a run throws, whatever its steps, when it is set.
  Object? runError;

  /// Called as a run begins, if anything.
  void Function()? running;

  /// Whether the app is killed in a run: it never ends.
  bool isKilled = false;

  /// What `giveUpOnNext()` throws, when it is set.
  Object? giveUpError;

  /// What `nextStep()` waits for before it answers, when it is set. It is made
  /// when it is asked, so that one that fails has somebody who listens.
  Future<void> Function()? asking;

  /// The preferences the import writes to, which the harness hands over.
  late Preferences _prefs;

  int runCalls = 0;
  int postponeCalls = 0;

  /// The steps that `giveUpOnNext()` gave up, in order.
  final List<ImportStep> givenUp = [];

  /// The count of interrupted launches as the last run saw it while running, and
  /// as each giving up did.
  int? countSeenWhileRunning;
  final List<int> countsSeenAtGiveUp = [];

  int get _count => _prefs.peek(PrefKeys.v2ImportInterruptedLaunches);

  ImportStep? get _next =>
      ImportStep.values.where((step) => !done.contains(step)).firstOrNull;

  @override
  Future<ImportReport> run({
    void Function(ImportProgress progress)? onProgress,
  }) async {
    runCalls++;
    countSeenWhileRunning = _count;
    running?.call();
    for (final event in progress) {
      onProgress?.call(event);
    }
    for (final MapEntry(:key, :value) in writes.entries) {
      await _prefs.setRaw(key, value);
    }
    if (takes > Duration.zero) await Future<void>.delayed(takes);
    if (isKilled) await Completer<void>().future;
    if (runError case final error?) throw error;
    for (final step in ImportStep.values) {
      void tell(int units) {
        if (!tellsSteps) return;
        onProgress?.call(
          ImportProgress(
            step: step,
            stepIndex: step.index,
            stepCount: ImportStep.values.length,
            done: units,
            total: units,
          ),
        );
      }

      tell(0);
      if (done.contains(step)) {
        tell(1);
        continue;
      }
      if (bad.contains(step)) {
        throw V2ImportException(
          step,
          'SqliteException',
          'row 7 holds a secret',
        );
      }
      done.add(step);
    }
    await _prefs.set(PrefKeys.v2ImportVersion, V2Importer.version);
    return _report;
  }

  @override
  Future<ImportStep?> nextStep() async {
    await asking?.call();
    return _next;
  }

  @override
  Future<ImportMissing> missing() async {
    final byUser = {..._givenUpBefore, ...givenUp};
    return ImportMissing(steps: byUser, givenUpByUser: byUser);
  }

  @override
  Future<ImportStep?> giveUpOnNext() async {
    countsSeenAtGiveUp.add(_count);
    if (giveUpError case final error?) throw error;
    final step = _next;
    if (step == null) return null;
    done.add(step);
    givenUp.add(step);
    return step;
  }

  @override
  void postpone() {
    postponeCalls++;
    _prefs.isV2ImportPutOff = true;
  }
}

/// What the importer throws when it says why, however the package makes one.
class _Failure implements V2ImportException {
  const _Failure(this.step, this.reason);

  const _Failure.noRoom(this.step) : reason = V2ImportTrouble.noRoom;

  @override
  final ImportStep? step;

  @override
  final V2ImportTrouble reason;

  @override
  bool get hasNoRoom => reason == V2ImportTrouble.noRoom;

  @override
  String get errorType => 'SqliteException';

  @override
  Object get cause => 'row 7 holds a secret';
}

/// A real `SkyImageCacheManager` in memory that counts what start-up asks of
/// it: [trims] of `trimToByteBound()` and [forgets] of `forgetDownHosts()`.
///
/// A trim asks its `beforeEachRemoval` hook once for each of [removals], as if
/// that many files were beyond the bound, keeps the hook's answers in
/// [hookAnswers], and answers how many it was let remove. [beforeAsking] is
/// told the index of each removal just before its hook is asked.
class _CountingCacheManager extends SkyImageCacheManager {
  _CountingCacheManager({this.removals = 0})
    : super.storedIn(
        repo: NonStoringObjectProvider(),
        fileSystem: MemoryCacheSystem(),
        fileService: HttpFileService(),
      ) {
    _trimCount.onRunaway = () => onRunaway?.call();
  }

  /// The trims, per the trim's floor, 30 min.
  final FloorCount _trimCount = FloorCount(const Duration(minutes: 30));

  final int removals;
  final List<bool> hookAnswers = [];
  int trims = 0;
  int forgets = 0;
  void Function(int removal)? beforeAsking;
  void Function()? onRunaway;

  @override
  Future<int> trimToByteBound({
    Future<bool> Function()? beforeEachRemoval,
  }) async {
    trims++;
    _trimCount.note();
    var removed = 0;
    for (var i = 0; i < removals; i++) {
      beforeAsking?.call(i);
      final go = beforeEachRemoval == null || await beforeEachRemoval();
      hookAnswers.add(go);
      if (!go) break;
      removed++;
    }
    return removed;
  }

  /// Whether a forget throws, once it is counted.
  bool forgetThrows = false;

  @override
  void forgetDownHosts() {
    forgets++;
    if (forgetThrows) throw StateError('the marks cannot be cleared');
  }
}

/// The kit's observer, counting the warnings it is told of.
class _CountingObserver extends ArtworkMemoryPressureObserver {
  int clears = 0;

  @override
  void didHaveMemoryPressure() {
    clears++;
  }
}

/// A clearance hook that counts the calls of `ready()`.
class _CountingClearance extends Fake implements ClearanceHook {
  int readies = 0;

  @override
  Future<void> ready() async {
    readies++;
  }
}

/// An HTTP cache that counts its prunes, and keeps what the last was asked to
/// keep.
class _CountingHttpCache extends Fake implements HttpCacheStore {
  _CountingHttpCache() {
    _count.onRunaway = () => onRunaway?.call();
  }

  /// The prunes, per the prune's floor, 6 h.
  final FloorCount _count = FloorCount(const Duration(hours: 6));
  int prunes = 0;
  int? keptEntries;
  void Function()? onRunaway;

  @override
  Future<void> prune({required int maxEntries}) async {
    prunes++;
    _count.note();
    keptEntries = maxEntries;
  }
}

/// A client adapter for `cdn.example` whose requests each wait for their own
/// completer in [waiting], as requests on a network that went silent do: a
/// test fails one, or answers it with a status, which comes with three bytes of
/// image. Each completer is made in the zone of the request, a real one when
/// the test sends it in `runAsync`, so that the test can end it from there.
class _HeldCdn implements HttpClientAdapter {
  final List<RequestOptions> requests = [];
  final List<Completer<int>> waiting = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    final answer = Completer<int>();
    waiting.add(answer);
    final status = await answer.future;
    return ResponseBody(
      Stream.value(Uint8List.fromList(const [1, 2, 3])),
      status,
      headers: {
        'content-type': ['image/jpeg'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

/// What the database says of a file that a newer build wrote.
final _newerSchema = StateError(
  'The database file is at schema version 2, this build is at 1, and there is no migration between them.',
);

/// What the system says of a write for which there is no room.
final _noRoomLeft = OSError('No space left', Platform.isWindows ? 112 : 28);

/// The connection of a database whose open fails, as on a full disk or a locked
/// file, for good: drift keeps the failed open, so every statement on it fails
/// the same way, and so does its close. It counts its closes.
class _FailingOpen extends LazyDatabase {
  _FailingOpen() : super(() async => throw StateError('the disk is full'));

  int closes = 0;

  @override
  Future<void> close() {
    closes++;
    return super.close();
  }
}

/// DNS over HTTPS that counts how often it starts over.
class _CountingResolver extends DohResolver {
  int startOvers = 0;

  @override
  void startOver() {
    startOvers++;
    super.startOver();
  }
}

/// A network probe whose watch fails as it is listened to, as connectivity_plus
/// does on Linux without NetworkManager: its `onListen` rethrows into the zone,
/// after an `await`, and it reports an error event too.
class _FailingProbe implements NetworkCostProbe {
  int listens = 0;

  late final StreamController<void> _changes = StreamController<void>.broadcast(
    sync: true,
    onListen: () async {
      listens++;
      _changes.addError(StateError('NetworkManager is not running'));
      await null;
      throw StateError('NetworkManager is not running');
    },
  );

  @override
  Future<bool> isMetered() async => false;

  @override
  Stream<void> get changes => _changes.stream;

  void change() => _changes.add(null);
}

/// The trackers' sign-ins (plan 6E), none of which has ended: it counts who
/// hears of their changes.
class _FakeTrackerSessions extends Fake implements TrackerSessions {
  int listeners = 0;

  @override
  void Function() listen(void Function() changed) {
    listeners++;
    return () => listeners--;
  }

  @override
  List<SignInService> get untold => const [];

  @override
  TrackerSession of(SignInService service) => _NobodySignedIn();
}

class _NobodySignedIn extends Fake implements TrackerSession {
  @override
  TrackerAccount get account => TrackerAccount.notConnected;
}

/// The trackers' round (plan 6E), which counts its runs.
class _FakeTrackerUpkeep extends Fake implements TrackerUpkeep {
  int runs = 0;

  @override
  bool owesDeletion = false;

  @override
  Future<void> run() async => runs++;
}

/// Lets this test open a second [AppDatabase] while one is still open,
/// without drift's warning: a storage Retry opens a fresh database beside the
/// one that failed, and a database closes after its test. The option is put
/// back after the test, so it never hides another test's second database.
void _allowSecondDatabase() {
  final before = driftRuntimeOptions.dontWarnAboutMultipleDatabases;
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  addTearDown(
    () => driftRuntimeOptions.dontWarnAboutMultipleDatabases = before,
  );
}

/// An end of the app's last run.
ExitReason _exit(ExitReasonKind kind, {bool onScreen = true}) => ExitReason(
  kind: kind,
  time: DateTime.utc(2026, 11, 4, 22),
  onScreen: onScreen,
);

/// A notice of a crash that only says that it was given.
final class _CountedCrashNotice extends CrashNotice {
  _CountedCrashNotice(this._told)
    : super(
        context: () => null,
        writer: () => throw UnimplementedError(),
        outlets: () => throw UnimplementedError(),
      );

  final void Function() _told;

  @override
  void tell() => _told();
}

/// Counts how often what the import left behind is told, and tells nobody.
final class _CountedImportNews extends ImportNews {
  _CountedImportNews(this._started, V2Importer importer, Preferences settings)
    : super(
        settings: settings,
        importer: () => importer,
        isFirstProfile: () => true,
        isSignedIn: () async => false,
        scheduler: RecordingIdleScheduler(),
        context: () => null,
      );

  final void Function() _started;

  @override
  void start() => _started();
}

/// Notes how the word about a newer version was started, and tells nothing.
final class _CountedUpdatePrompt extends Fake implements UpdatePrompt {
  _CountedUpdatePrompt(this._started);

  final void Function({required bool hasV2Data}) _started;

  @override
  void start({required bool hasV2Data}) => _started(hasV2Data: hasV2Data);
}

/// The settings of a device that is full from the moment the import fails until
/// somebody makes room: what is saved then is refused.
final class _FullDevice extends InMemorySharedPreferencesAsync {
  _FullDevice() : super.empty();

  bool isFull = false;

  @override
  Future<bool> setInt(
    String key,
    int value,
    SharedPreferencesOptions options,
  ) => isFull
      ? Future.error(PlatformException(code: 'ENOSPC'))
      : super.setInt(key, value, options);
}

/// Counts who has Home choose its first provider, and chooses none.
final class _CountedHomeStarter extends HomeStarter {
  _CountedHomeStarter(this._started, ProviderContainer container)
    : super(
        container,
        isChoiceKnown: () async => false,
        isAdult: (_) async => true,
      );

  final void Function() _started;

  @override
  void start() => _started();
}

/// No removal that a kill has cut off (plan 5A): it counts who asks.
class _NoLeftOvers extends RemovalsLeftOver {
  _NoLeftOvers(this._harness);

  final _Harness _harness;

  @override
  Future<int> build() async {
    _harness.leftOverRuns++;
    return 0;
  }
}

/// A computer that writes down whether it is to stay awake.
final class _Awake implements SystemAwake {
  final List<String> told = [];

  @override
  Future<void> hold() async => told.add('hold');

  @override
  Future<void> release() async => told.add('release');
}

/// One test's start-up, over a container of its own.
class _Harness {
  _Harness._(
    this.tester, {
    required this.prefs,
    required this.importer,
    required this.diagnostics,
    required this.cacheManager,
    required BootstrapHygiene hygiene,
    required void Function(String? message, {int? wrapWidth}) printing,
    Directory? directory,
    LogFileSink? sink,
    Directory? dataDirectory,
  }) : _hygiene = hygiene,
       _printing = printing,
       _directory = directory,
       _sink = sink,
       _dataDirectory = dataDirectory;

  /// Builds the harness. [prefs] are the stored preferences, [importer] the
  /// importer (one that succeeds with nothing to do unless given), and
  /// [cacheManager] the image cache as a value (a real one in memory, built as
  /// the app builds it, unless given). [exits], [decision] and [fallbackFacts]
  /// go into the in-memory diagnostics; [realDiagnostics] uses 1B's own parts
  /// on a temporary directory instead, set up as bootstrap sets them up.
  /// [v2DataOnDevice] is what start-up's look for v2's files found. With
  /// [realData] the data layer is 1I's own, the importer and the database
  /// included, over a temporary support folder with none of v2's files, and
  /// [importer] goes unused. [databases], with [realData], are the databases
  /// the database provider builds in turn, the last one again once they run
  /// out, each closed when the provider lets it go, as the app's is.
  ///
  /// `jsPoolProvider` is a pool that starts no worker ([testJsPool]), whose
  /// bytecode cache is [jsCache], none unless given; [jsPool], when given,
  /// builds it instead. [poolsBuilt] counts the builds.
  ///
  /// `cloudStreamRuntimeProvider` is a runtime that starts no engine
  /// ([testCloudStreamRuntime]); [cloudStream], when given, builds it instead.
  /// [cloudStreamBuilds] counts the builds. `extensionPluginStoreProvider` is
  /// [pluginStore], one with nothing installed unless given, CloudStream's
  /// root is a folder that is never made, and the app's kept version is
  /// PackageInfo's, below; [versionBuilds] counts its builds.
  /// `cloudStreamPagesProvider` is [cloudStreamPages] when given (plan 2F-11),
  /// and the app's own otherwise, which opens no page unless asked.
  /// `extensionFailureStoreProvider` keeps its rows in memory ([failures]):
  /// the CloudStream join clears its `load` rows (plan 2H-7).
  ///
  /// `skyStreamRuntimeProvider` is a runtime over the harness's pool that runs
  /// no plugin ([testSkyStreamRuntime], plan 2H-5); [skyStream], when given,
  /// builds it instead. [skyStreamBuilds] counts the builds. SkyStream's
  /// plugin root is a folder that is never made, and CloudStream's root is
  /// [cloudStreamRoot] when it is given.
  ///
  /// `earlierTempFilesProvider` and `earlierLoaderFilesProvider` delete
  /// nothing. [leftoverClears] and [loaderClears] count how often each was asked
  /// to (plan 6F), and [leftoverFails] makes the first of them fail.
  /// `oldPlayerLeftoverProvider` finds nothing, and [oldPlayerLooks] counts the
  /// looks (plan 7A).
  ///
  /// `appIdleSchedulerProvider` is the app's scheduler, built as its provider
  /// builds it, which keeps each task scheduled on it ([passTasks]).
  /// `extensionUpdatesProvider` (plan 2H-9) runs the update pass over
  /// [catalogs], four of the harness's own, which report at once;
  /// [updatesBuilt] counts its builds, which the background pass's first run
  /// makes. It takes no safe start, whatever [decision] says, so a pass that
  /// start-up scheduled under safe start would show. The look at the settings
  /// folder (plan 6E) ends with [settingsFolder], or at once without one;
  /// the import's mark is [mark], by itself one that is there when [prefs] count
  /// launches that were cut off, and the settings are [device]'s when it is given;
  /// [settingsFolderLooks] counts the looks. The trackers' sign-ins and their
  /// round (plan 6E) are fakes, [trackerSessions] and [trackerUpkeep], with
  /// [realData] too; [trackersBuilt] counts the builds of both.
  /// `skyDioProvider` asks
  /// [dioAdapter] when it is given. `backgroundUpdatesWantedProvider`, the
  /// seam, is [backgroundUpdates] when it is given. The app looks for no newer
  /// version of itself (plan 6F) unless [appUpdates] says so, and then asks
  /// nobody: [updateChecks] counts the times start-up's task ran.
  /// seam, is [backgroundUpdates] when it is given. `removalsLeftOverProvider`
  /// (plan 5A) is the app's own with [realData], and otherwise finds nothing;
  /// [leftOverRuns] counts how often it was asked then, and [takeUpRuns] how
  /// often unfinished downloads were to go on (plan 5C).
  ///
  /// The device is [facts]. There is one profile unless [profiles] has more, whose
  /// question then holds the data layer as in the app, and [choice] is what the
  /// launch knows of who is there (batch 1, part 0).
  static Future<_Harness> create(
    WidgetTester tester, {
    Map<String, Object> prefs = const {},
    _FakeImporter? importer,
    SkyImageCacheManager? cacheManager,
    List<ExitReason> exits = const [],
    SafeStartDecision decision = SafeStartDecision.normal,
    bool fallbackFacts = false,
    bool realDiagnostics = false,
    bool v2DataOnDevice = true,
    bool realData = false,
    List<AppDatabase Function()>? databases,
    NetworkCostProbe? networkProbe,
    DohResolver? doh,
    JsBytecodeCache? jsCache,
    JsPool Function(Ref ref)? jsPool,
    CloudStreamRuntime Function(Ref ref)? cloudStream,
    ExtensionPluginStore? pluginStore,
    CloudStreamPages? cloudStreamPages,
    _StremioRows? stremioRows,
    StremioRuntime Function(Ref ref)? stremio,
    NuvioRuntime Function(Ref ref)? nuvio,
    SkyStreamRuntime Function(Ref ref)? skyStream,
    String? cloudStreamRoot,
    HttpClientAdapter? dioAdapter,
    bool? backgroundUpdates,
    bool appUpdates = false,
    Completer<void>? settingsFolder,
    SystemAwake? awake,
    FakeImportMark? mark,
    SharedPreferencesAsyncPlatform? device,
    bool leftoverFails = false,
    ProfileStore? profiles,
    ProfileChoice? choice,
    DeviceFacts facts = _phone,
  }) async {
    final hygiene = BootstrapHygiene.capture();
    // Start-up logs through talker, which prints outside a release build.
    // dispose() puts debugPrint back inside the body, where the binding checks.
    final printing = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {};
    PackageInfo.setMockInitialValues(
      appName: 'SkyStream',
      packageName: 'dev.akash.skystream',
      version: '2.9.0',
      buildNumber: '42',
      buildSignature: '',
    );
    if (device != null) SharedPreferencesAsyncPlatform.instance = device;
    final preferences = device == null
        ? await testPreferences(prefs)
        : await Preferences.open();
    final fake = importer ?? _FakeImporter();
    fake._prefs = preferences;
    Directory? directory;
    LogFileSink? sink;
    final AppDiagnostics diagnostics;
    if (realDiagnostics) {
      // Made, as bootstrap makes them, in real time: each part chains its calls
      // on a future it makes when it is made, and one made in fake time would
      // complete only in a pump, which a real-time turn never gets to.
      final real = (await tester.runAsync(() async {
        final dir = await Directory.systemTemp.createTemp('app_startup_test_');
        final marker = UncleanExitMarker(dir);
        final safeStart = SafeStart(dir);
        final logSink = LogFileSink(dir: dir);
        // As bootstrap does: the launch is counted, the marker armed, and the
        // sink attached to the ring.
        final decided = await safeStart.evaluate();
        await marker.arm();
        attachLogFileSink(logSink);
        return AppDiagnostics(
          directory: dir,
          logSink: logSink,
          crashStore: FileCrashStore(dir),
          safeStart: safeStart,
          decision: decided,
          exitReasons: ExitReasonReader(
            dir: dir,
            marker: marker,
            android: false,
          ),
          marker: marker,
          fallbackFacts: false,
        );
      }))!;
      directory = real.directory;
      sink = real.logSink;
      diagnostics = real;
    } else {
      diagnostics = fakeDiagnostics(
        exits: exits,
        decision: decision,
        fallbackFacts: fallbackFacts,
      );
      // As bootstrap does, so that flushAppLog() reaches this run's sink and
      // not one that an earlier test attached.
      attachLogFileSink(diagnostics.logSink);
    }
    Directory? dataDirectory;
    if (realData) {
      dataDirectory = await tester.runAsync(
        () => Directory.systemTemp.createTemp('app_startup_data_'),
      );
      FlutterSecureStorage.setMockInitialValues({});
    }
    final h = _Harness._(
      tester,
      prefs: preferences,
      importer: fake,
      diagnostics: diagnostics,
      cacheManager: cacheManager,
      hygiene: hygiene,
      printing: printing,
      directory: directory,
      sink: sink,
      dataDirectory: dataDirectory,
    );
    h._container = ProviderContainer(
      overrides: [
        preferencesProvider.overrideWithValue(preferences),
        deviceFactsProvider.overrideWithValue(facts),
        if (choice != null) profileChoiceProvider.overrideWithValue(choice),
        startupTimelineProvider.overrideWithValue(h.timeline),
        firstFrameRasterizedProvider.overrideWith((ref) => h.firstFrame.future),
        if (databases != null)
          appDatabaseProvider.overrideWith((ref) {
            final db =
                databases[h.databasesBuilt.clamp(0, databases.length - 1)]();
            h.databasesBuilt++;
            ref.onDispose(() => unawaited(closeAppDatabase(db)));
            return db;
          }),
        appSupportDirectoryProvider.overrideWithValue(
          dataDirectory ?? Directory('nowhere'),
        ),
        if (dataDirectory == null) ...[
          // No real one: closing it takes longer than the fake clock lets it.
          if (databases == null)
            appDatabaseProvider.overrideWith(
              (_) => throw UnsupportedError('this harness has no database'),
            ),
          dataReadyProvider.overrideWith((ref) async {
            h.dataReadyReads++;
            await h.dataReady.future;
            if (profiles == null || !ref.mounted) return;
            // As the app's own does.
            final shared = ref.read(sharedDataReadyProvider);
            await ref
                .read(profilesProvider.notifier)
                .chosen(onAsked: shared.complete);
          }),
          profileStoreProvider.overrideWithValue(
            profiles ?? InMemoryProfileStore(),
          ),
          v2ImporterProvider.overrideWithValue(fake),
          removalsLeftOverProvider.overrideWith(() => _NoLeftOvers(h)),
          downloadsTakenUpProvider.overrideWith((ref) async => h.takeUpRuns++),
        ],
        v2DataOnDeviceProvider.overrideWithValue(v2DataOnDevice),
        importMarkProvider.overrideWithValue(mark ?? FakeImportMark.of(prefs)),
        settingsFolderPrivateProvider.overrideWith((ref) async {
          h.settingsFolderLooks++;
          await settingsFolder?.future;
        }),
        if (cacheManager != null)
          skyImageCacheManagerProvider.overrideWithValue(cacheManager)
        else
          skyImageCacheManagerProvider.overrideWith(
            (ref) => buildSkyImageCacheManager(
              ref,
              repo: h._records,
              fileSystem: MemoryCacheSystem(),
            ),
          ),
        artworkMemoryPressureObserverProvider.overrideWithValue(h._observer),
        clearanceHookProvider.overrideWithValue(h._clearance),
        httpCacheStoreProvider.overrideWithValue(h.httpCache),
        earlierTempFilesProvider.overrideWithValue(
          OwnedCache(
            'earlier-temp-files',
            bytes: () async => 0,
            clear: () async {
              h.leftoverClears++;
              if (leftoverFails) throw const FileSystemException('held');
            },
          ),
        ),
        earlierLoaderFilesProvider.overrideWithValue(
          OwnedCache(
            'earlier-loader-files',
            bytes: () async => 0,
            clear: () async => h.loaderClears++,
          ),
        ),
        oldPlayerLeftoverProvider.overrideWith((_) async {
          h.oldPlayerLooks++;
          return null;
        }),
        networkCostProbeProvider.overrideWithValue(networkProbe ?? h.network),
        if (doh != null) dohResolverProvider.overrideWithValue(doh),
        playerOnTopProvider.overrideWithValue(h.playerOnTop),
        // Null, as on a phone, unless a test has one.
        systemAwakeProvider.overrideWithValue(awake),
        // The app's scheduler, as its provider builds it, keeping each task
        // scheduled on it (plan 2H-9). This copies the body of
        // `appIdleSchedulerProvider` (lib/app/background/
        // app_idle_scheduler_provider.dart:50-62): a change there, such as a
        // new signal or quiet period, belongs here too.
        appIdleSchedulerProvider.overrideWith((ref) {
          final scheduler = _RecordingScheduler(
            foreground: ref.watch(appLifecycleControllerProvider).foreground,
            playerOnTop: ref.watch(playerOnTopProvider),
          );
          final signals = FlutterIdleSignals(scheduler.reportActivity)
            ..attach();
          ref.onDispose(() {
            signals.detach();
            scheduler.dispose();
          });
          return scheduler;
        }),
        appDiagnosticsProvider.overrideWithValue(diagnostics),
        // The floors and the 20 s count, on the test's fake time.
        monotonicStopwatchProvider.overrideWithValue(clock.stopwatch),
        jsPoolProvider.overrideWith((ref) {
          h.poolsBuilt++;
          return jsPool != null ? jsPool(ref) : testJsPool(ref, cache: jsCache);
        }),
        cloudStreamRuntimeProvider.overrideWith((ref) {
          h.cloudStreamBuilds++;
          return cloudStream != null
              ? cloudStream(ref)
              : testCloudStreamRuntime(ref);
        }),
        extensionPluginStoreProvider.overrideWithValue(
          pluginStore ?? NoInstalledPlugins(),
        ),
        extensionFailureStoreProvider.overrideWithValue(h.failures),
        if (databases == null && dataDirectory == null)
          extensionDataStoreProvider.overrideWithValue(_NothingSettled()),
        stremioRuntimeProvider.overrideWith((ref) {
          h.stremioBuilds++;
          if (stremio != null) return stremio(ref);
          final runtime = StremioRuntime(
            scheduler: ref.read(extensionSchedulerProvider),
            http: h.stremioHttp,
            clearance: const AppClearanceAccess(),
            ramClass: ref.read(deviceFactsProvider).ramClass,
          );
          ref.onDispose(() => unawaited(runtime.close()));
          return runtime;
        }),
        nuvioRuntimeProvider.overrideWith((ref) {
          h.nuvioBuilds++;
          return nuvio != null
              ? nuvio(ref)
              : testNuvioRuntime(ref, http: h.stremioHttp);
        }),
        extensionRepositoryStoreProvider.overrideWithValue(
          stremioRows ?? _StremioRows(),
        ),
        skyStreamRuntimeProvider.overrideWith((ref) {
          h.skyStreamBuilds++;
          return skyStream != null ? skyStream(ref) : testSkyStreamRuntime(ref);
        }),
        skyStreamPluginRootProvider.overrideWithValue(
          Directory(_skyStreamRoot),
        ),
        cloudStreamRootProvider.overrideWithValue(
          Directory(cloudStreamRoot ?? _cloudStreamRoot),
        ),
        if (cloudStreamPages != null)
          cloudStreamPagesProvider.overrideWithValue(cloudStreamPages),
        keptAppVersionProvider.overrideWith((ref) async {
          h.versionBuilds++;
          return '2.9.0 +42';
        }),
        extensionUpdatesProvider.overrideWith((ref) {
          h.updatesBuilt++;
          return ExtensionUpdates(
            catalogs: h.catalogs,
            skipExtensions: false,
            log: ref.read(extensionLogProvider),
            newStopwatch: clock.stopwatch,
          );
        }),
        trackerSessionsProvider.overrideWith((ref) {
          h.trackersBuilt++;
          return h.trackerSessions;
        }),
        trackerUpkeepProvider.overrideWith((ref) {
          h.trackersBuilt++;
          return h.trackerUpkeep;
        }),
        extensionAttentionProvider.overrideWith(
          () => _CountedAttention(() => h.attentionStarts++),
        ),
        syncProvider.overrideWith(() => _CountedSync(() => h.syncStarts++)),
        if (backgroundUpdates != null)
          backgroundUpdatesWantedProvider.overrideWithValue(backgroundUpdates),
        crashNoticeProvider.overrideWithValue(
          _CountedCrashNotice(() => h.crashNotices++),
        ),
        importNewsProvider.overrideWithValue(
          _CountedImportNews(() => h.importNews++, fake, preferences),
        ),
        homeStarterProvider.overrideWith(
          (ref) => _CountedHomeStarter(() => h.homeStarts++, ref.container),
        ),
        appUpdatesOfferedProvider.overrideWithValue(appUpdates),
        updatePromptProvider.overrideWithValue(
          _CountedUpdatePrompt(
            ({required hasV2Data}) => h.updatePrompts.add(hasV2Data),
          ),
        ),
        appUpdateProvider.overrideWith(
          () => _CountedAppUpdate(() => h.updateChecks++),
        ),
        if (dioAdapter != null)
          skyDioProvider.overrideWith((ref) {
            final dio = Dio()..httpClientAdapter = dioAdapter;
            ref.onDispose(dio.close);
            return dio;
          }),
      ],
    );
    h._container.listen<StartupPhase>(
      appStartupProvider,
      (_, next) => h.phases.add(next),
      fireImmediately: true,
    );
    h.httpCache.onRunaway = h._records.onRunaway = h._stopRunaway;
    if (cacheManager is _CountingCacheManager) {
      cacheManager.onRunaway = h._stopRunaway;
    }
    addTearDown(h._afterFailure);
    return h;
  }

  final WidgetTester tester;
  final Preferences prefs;
  final _FakeImporter importer;
  final AppDiagnostics diagnostics;
  final SkyImageCacheManager? cacheManager;
  final BootstrapHygiene _hygiene;
  final void Function(String? message, {int? wrapWidth}) _printing;
  final Directory? _directory;
  final LogFileSink? _sink;

  /// The support folder of a harness with the real data layer.
  final Directory? _dataDirectory;

  late final ProviderContainer _container;

  /// The timeline, on the test's fake clock.
  final StartupTimeline timeline = StartupTimeline(
    newStopwatch: clock.stopwatch,
  );

  /// Completed by [start], after one frame.
  final Completer<void> firstFrame = Completer<void>();

  /// What `dataReadyProvider` gives, until [resetDataReady].
  Completer<void> dataReady = Completer<void>();

  /// How many times `dataReadyProvider` was built.
  int dataReadyReads = 0;

  /// How many times start-up had the settings folder looked at.
  int settingsFolderLooks = 0;

  /// How many databases the database provider built, with `databases`.
  int databasesBuilt = 0;

  /// How many times `jsPoolProvider` was built.
  int poolsBuilt = 0;

  /// How many times `cloudStreamRuntimeProvider` was built.
  int cloudStreamBuilds = 0;

  /// How often what earlier runs left was asked to go: the temporary files, and
  /// v2.9.1's pieces of films.
  int leftoverClears = 0;
  int oldPlayerLooks = 0;
  int loaderClears = 0;

  /// How often somebody was told that the app closed unexpectedly (plan 6F).
  int crashNotices = 0;

  /// How often what the import couldn't bring was to be told (plan 7A, R8), and
  /// how often Home was to choose its first provider by itself (plan 7B).
  int importNews = 0;
  int homeStarts = 0;

  /// How many times `stremioRuntimeProvider` was built, and the HTTP port its
  /// runtime asks over (plan 2G-7).
  int stremioBuilds = 0;
  final stremioHttp = FakeExtensionHttp();

  /// How many times `nuvioRuntimeProvider` was built (plan 2E-7); its runtime
  /// asks over [stremioHttp] too.
  int nuvioBuilds = 0;

  /// How many times `skyStreamRuntimeProvider` was built (plan 2H-5).
  int skyStreamBuilds = 0;

  /// How many times `keptAppVersionProvider` was built: CloudStream's join
  /// reads it, once the data layer is ready.
  int versionBuilds = 0;

  /// The extensions' failure rows, which CloudStream's join clears (plan
  /// 2H-7).
  final MemoryFailureStore failures = MemoryFailureStore();

  /// The catalogs the update pass runs, in pass order (plan 2H-9).
  final List<_PassCatalog> catalogs = [
    for (final system in const [
      ExtensionSystem.skystream,
      ExtensionSystem.cloudstream,
      ExtensionSystem.nuvio,
      ExtensionSystem.stremio,
    ])
      _PassCatalog.of(system),
  ];

  /// How many passes each catalog was given.
  List<int> get passCounts => [
    for (final catalog in catalogs) catalog.passes.length,
  ];

  /// How often Nuvio's did its own work that takes no network.
  int get upkeeps => catalogs.whereType<_UpkeepCatalog>().single.upkeeps;

  /// How many times `extensionUpdatesProvider` was built.
  int updatesBuilt = 0;

  /// How many times start-up's task asked `AppUpdate` whether a check is due.
  int updateChecks = 0;

  /// What start-up told the word about a newer version, each time it started it:
  /// whether version 2 has left anything on this device.
  final List<bool> updatePrompts = [];

  /// How many times start-up began to count what waits for the person.
  int attentionStarts = 0;

  /// How many times it began the sync.
  int syncStarts = 0;

  /// The trackers' sign-ins and their round (plan 6E), and how many times one of
  /// their two providers was built.
  final trackerSessions = _FakeTrackerSessions();
  final trackerUpkeep = _FakeTrackerUpkeep();
  int trackersBuilt = 0;

  /// How many times start-up looked for what a kill has left of a removal
  /// (plan 5A), without the real data layer.
  int leftOverRuns = 0;
  int takeUpRuns = 0;

  /// Each `extensions.update-pass` task start-up scheduled, in order.
  List<IdleTask> get passTasks => _tasksOf('extensions.update-pass');

  /// Each `extensions.upkeep` task start-up scheduled, in order.
  List<IdleTask> get upkeepTasks => _tasksOf('extensions.upkeep');

  List<IdleTask> _tasksOf(String id) => [
    for (final task in (scheduler as _RecordingScheduler).scheduled)
      if (task.id == id) task,
  ];

  /// Every phase, the first one included.
  final List<StartupPhase> phases = [];

  final FakeNetworkCostProbe network = FakeNetworkCostProbe();
  final _CountingHttpCache httpCache = _CountingHttpCache();
  final ValueNotifier<bool> playerOnTop = ValueNotifier<bool>(false);
  final _CountingObserver _observer = _CountingObserver();
  final _CountingClearance _clearance = _CountingClearance();
  final _CountingRecords _records = _CountingRecords();

  /// Whether an idle task ran more than [kRunawayCap] times within one floor:
  /// its floor is lost.
  bool _runaway = false;

  /// Stops the scheduler, which ends a task that runs again at once, and keeps
  /// the fault for [dispose] to report.
  void _stopRunaway() {
    _runaway = true;
    scheduler.dispose();
  }

  ProviderContainer get container => _container;
  AppStartup get notifier => _container.read(appStartupProvider.notifier);
  AppIdleScheduler get scheduler => _container.read(appIdleSchedulerProvider);
  int get artworkClears => _observer.clears;
  int get clearanceReadies => _clearance.readies;
  MemoryCrashStore get crashes => diagnostics.crashStore as MemoryCrashStore;
  FakeSafeStart get safeStart => diagnostics.safeStart as FakeSafeStart;
  FakeUncleanExitMarker get marker =>
      diagnostics.marker as FakeUncleanExitMarker;

  /// The real marker's file.
  File get markerFile => diagnostics.marker.file;

  /// The real sink's `app.log`.
  File get appLog => diagnostics.logSink.currentFile;

  /// The count of the real safe start's `startup_attempts`.
  int get startupAttempts => int.parse(
    File(p.join(_directory!.path, 'startup_attempts'))
        .readAsStringSync()
        .trim(),
  );

  /// Gives `dataReadyProvider` a new completer, for its next build.
  void resetDataReady() => dataReady = Completer<void>();

  /// Calls `start()`, unawaited, pumps one frame, completes [firstFrame], and
  /// pumps again.
  Future<void> start() async {
    unawaited(notifier.start());
    await tester.pump();
    firstFrame.complete();
    await tester.pump();
  }

  /// [start], then completes [dataReady] and pumps.
  Future<void> startAndReady() async {
    await start();
    dataReady.complete();
    await tester.pump();
  }

  /// Disposes the container, puts back what start-up changed for the process
  /// (closing the real sink), deletes the temporary directory and lets talker
  /// print again.
  Future<void> dispose() async {
    _disposed = true;
    _container.dispose();
    // drift lets go of a stream that nobody hears any more a turn later.
    await tester.binding.delayed(Duration.zero);
    playerOnTop.dispose();
    await _hygiene.restore(tester, sink: _sink);
    final dir = _directory;
    if (dir != null) await tester.runAsync(() => dir.delete(recursive: true));
    final data = _dataDirectory;
    if (data != null) await tester.runAsync(() => data.delete(recursive: true));
    debugPrint = _printing;
    expect(
      _runaway,
      isFalse,
      reason:
          'an idle task ran more than $kRunawayCap times within one floor: it '
          'lost its floor',
    );
  }

  bool _disposed = false;

  /// What a test that failed before [dispose] leaves behind, taken down in a
  /// tear-down: the container goes, so that its lifecycle controller hears no
  /// later test's lifecycle and runs no exit hook for it, and the process-wide
  /// switches go back. The binding has put debugPrint back already. A real sink
  /// and its folder are left as they are: a failed test's fake time is gone,
  /// and what it started may never finish.
  void _afterFailure() {
    if (_disposed) return;
    _disposed = true;
    _container.dispose();
    playerOnTop.dispose();
    attachLogFileSink(QuietLogFileSink());
    appLogRing.clear();
    TmdbConfig.configure(highRes: false);
    TmdbConfig.setUserApiKey(null);
    TmdbConfig.setNuvioApiKey(null);
    QoeLog.writeToAppLog = false;
    fullScreenModeActive.value = false;
  }
}

/// The messages in the log ring that start with [prefix].
List<String> _logged(String prefix) => [
  for (final entry in appLogRing.snapshot())
    if (entry.message.startsWith(prefix)) entry.message,
];

/// Counts how often the package was told not to look for an entitlement.
final class _FileWindows extends FilePickerPlatform {
  int allowed = 0;

  @override
  Future<void> skipEntitlementsChecks() async => allowed++;
}

void main() {
  group('AppStartup.start', () {
    testWidgets(
      'after the first frame the import runs with progress, then the data is made ready',
      (tester) async {
        final h = await _Harness.create(
          tester,
          importer: _FakeImporter(
            progress: [
              ImportProgress(
                step: ImportStep.settings,
                stepIndex: 0,
                stepCount: ImportStep.values.length,
                done: 1,
                total: 1,
              ),
              ImportProgress(
                step: ImportStep.history,
                stepIndex: 2,
                stepCount: ImportStep.values.length,
                done: 9,
                total: 9,
              ),
            ],
          ),
        );
        expect(h.dataReadyReads, 0);
        await h.start();
        expect(h.phases.map((p) => p.runtimeType), [
          StartupMigrating,
          StartupMigrating,
          StartupMigrating,
          StartupReady,
        ]);
        // the launch was counted while the import ran, and the count cleared when it finished
        expect(
          [
            h.dataReadyReads,
            h.importer.countSeenWhileRunning,
            h.prefs.peek(PrefKeys.v2ImportInterruptedLaunches),
          ],
          [1, 1, 0],
        );
        await h.dispose();
      },
    );
    testWidgets(
      'a normal launch shows the app at once and readies the data after the first frame',
      (tester) async {
        final h = await _Harness.create(tester, prefs: _done);
        expect([h.phases.single, h.dataReadyReads], [isA<StartupReady>(), 0]);
        await h.start();
        expect([h.dataReadyReads, h.clearanceReadies], [1, 1]);
        await h.dispose();
      },
    );

    // The import writes a plain copy of each secret that the secure store
    // refuses, so the folder of the settings is its owner's alone by then (plan
    // 6E, the first condition of ruling 6E-R5).
    testWidgets(
      'an import waits until the settings folder has been looked at',
      (tester) async {
        final folder = Completer<void>();
        final h = await _Harness.create(tester, settingsFolder: folder);
        await h.start();
        expect([h.settingsFolderLooks, h.importer.runCalls], [1, 0]);
        expect(h.phases.last, isA<StartupMigrating>());

        folder.complete();
        await tester.pump();
        expect([h.settingsFolderLooks, h.importer.runCalls], [1, 1]);
        expect(h.phases.last, isA<StartupReady>());
        await h.dispose();
      },
    );
    testWidgets(
      'an import runs all the same when the look at the settings folder never '
      'ends',
      (tester) async {
        final h = await _Harness.create(
          tester,
          settingsFolder: Completer<void>(),
        );
        await h.start();
        await tester.pump(kStartupWaitLimit - const Duration(milliseconds: 1));
        expect(h.importer.runCalls, 0);
        await tester.pump(const Duration(milliseconds: 1));
        expect(h.importer.runCalls, 1);
        expect(h.phases.last, isA<StartupReady>());
        await h.dispose();
      },
    );
    testWidgets(
      'a launch without an import has the settings folder looked at after the '
      'first frame, and waits for nothing',
      (tester) async {
        final h = await _Harness.create(
          tester,
          prefs: _done,
          settingsFolder: Completer<void>(),
        );
        unawaited(h.notifier.start());
        await tester.pump();
        expect([h.settingsFolderLooks, h.dataReadyReads], [0, 0]);
        h.firstFrame.complete();
        await tester.pump();
        expect([h.settingsFolderLooks, h.dataReadyReads], [1, 1]);
        await h.dispose();
      },
    );
    testWidgets("the Mac's file windows are let open after the first frame", (
      tester,
    ) async {
      final before = FilePickerPlatform.instance;
      addTearDown(() => FilePickerPlatform.instance = before);
      final windows = FilePickerPlatform.instance = _FileWindows();
      final h = await _Harness.create(tester, prefs: _done);
      unawaited(h.notifier.start());
      await tester.pump();
      expect(windows.allowed, 0);
      h.firstFrame.complete();
      await tester.pump();
      expect(windows.allowed, 1);
      await h.dispose();
    });
    testWidgets('imported settings take effect without a restart', (
      tester,
    ) async {
      final h = await _Harness.create(
        tester,
        importer: _FakeImporter(
          writes: {'dev_qoe_log': true, 'language': 'hi', 'tmdb_api_key': 'k'},
        ),
      );
      // Read before the import, as the first frame reads it: a locale built
      // then has to follow the import, not be built after it.
      expect(h.container.read(appLocaleProvider), const Locale('en'));
      await h.startAndReady();
      expect(QoeLog.writeToAppLog, isTrue);
      expect(h.container.read(appLocaleProvider), const Locale('hi'));
      expect(TmdbConfig.apiKey, 'k');
      await h.dispose(); // puts back QoeLog.writeToAppLog and the TMDB key (BootstrapHygiene)
    });
    testWidgets(
      'a failed import offers Try again and Skip this part; continuing gives that step up, brings the others, readies the data and opens the app',
      (tester) async {
        final h = await _Harness.create(
          tester,
          importer: _FakeImporter(fail: true),
        );
        await h.start();
        expect(
          [h.phases.last, h.dataReadyReads],
          [isA<StartupMigrationFailed>(), 0],
        ); // step 7 waits while the import has failed
        await h.notifier.skipMigration();
        expect(h.importer.givenUp, [ImportStep.history]);
        expect(h.importer.done, ImportStep.values.toSet());
        expect(
          [
            h.prefs.peek(PrefKeys.v2ImportInterruptedLaunches),
            h.dataReadyReads,
          ],
          [0, 1],
        );
        expect(
          h.phases.last,
          isA<StartupReady>(),
        ); // and dataReadyProvider then only warms: the version is set
        await h.dispose();
      },
    );
    testWidgets(
      'after two interrupted launches in a row, the third offers to continue without what it stopped at before running',
      (tester) async {
        final h = await _Harness.create(
          tester,
          prefs: {'v2_import_interrupted_launches': 2},
        );
        expect(h.phases.single, isA<StartupMigrationStalled>());
        await h.start();
        expect([h.importer.runCalls, h.dataReadyReads], [0, 0]);
        await h.notifier.skipMigration();
        expect(h.importer.givenUp, [ImportStep.settings]);
        expect(
          [
            h.importer.runCalls,
            h.prefs.peek(PrefKeys.v2ImportInterruptedLaunches),
            h.dataReadyReads,
          ],
          [1, 0, 1],
        );
        expect(h.phases.last, isA<StartupReady>());
        await h.dispose();
      },
    );
    testWidgets(
      'storage that will not open shows the failure, and Retry readies it again',
      (tester) async {
        final h = await _Harness.create(tester, prefs: _done);
        await h.start();
        h.dataReady.completeError(StateError('disk'));
        await tester.pump();
        expect(h.phases.last, isA<StartupStorageFailed>());
        h.resetDataReady();
        unawaited(h.notifier.retryStorage());
        h.dataReady.complete();
        await tester.pump();
        expect(h.phases.last, isA<StartupReady>());
        await h.dispose();
      },
    );
    for (final (what, error, isFull) in <(String, Object, bool)>[
      ('a full disk', FileSystemException('x', 'y', _noRoomLeft), true),
      (
        "a new install's import that found none",
        const V2ImportException(null, 'SqliteException', 'x', hasNoRoom: true),
        true,
      ),
      (
        "v2's folder, which can not be listed",
        const V2ImportException(
          null,
          'PathAccessException',
          FileSystemException('x', 'y', OSError('z', 13)),
        ),
        false,
      ),
      ('anything else', StateError('disk'), false),
    ]) {
      testWidgets('storage that will not open for $what says whether it is for '
          'want of room', (tester) async {
        final h = await _Harness.create(tester, prefs: _done);
        await h.start();
        h.dataReady.completeError(error);
        await tester.pump();
        final failed = h.phases.last as StartupStorageFailed;
        expect(failed.noRoom, isFull);
        await h.dispose();
      });
    }
    testWidgets(
      'start-up runs the long-task watchdog in debug builds and stops it at teardown',
      (tester) async {
        final h = await _Harness.create(tester, prefs: _done);
        unawaited(h.notifier.start());
        await tester.pump();
        final startup = h.notifier;
        expect(startup.debugLongTaskWatchdog, isNull); // before the first frame
        h.firstFrame.complete();
        await tester.pump();
        final watchdog = startup.debugLongTaskWatchdog;
        expect(watchdog, isNotNull);
        expect(watchdog!.running, isTrue);
        walk(tester, [
          AppLifecycleState.inactive,
          AppLifecycleState.hidden,
          AppLifecycleState.paused,
        ]);
        expect(watchdog.running, isFalse);
        walk(tester, [
          AppLifecycleState.hidden,
          AppLifecycleState.inactive,
          AppLifecycleState.resumed,
        ]);
        expect(watchdog.running, isTrue);
        expect(_logged('Long task'), isEmpty);
        await h.dispose();
        expect(watchdog.running, isFalse);
      },
    );
    testWidgets('a database that a newer build wrote gets its own message, '
        'also when the import met it', (tester) async {
      for (final error in [
        _newerSchema,
        V2ImportException(null, 'StateError', _newerSchema),
      ]) {
        final h = await _Harness.create(tester, prefs: _done);
        await h.start();
        h.dataReady.completeError(error);
        await tester.pump();
        expect(h.phases.last, isA<StartupStorageNewerVersion>());
        await h.dispose();
      }
    });
    testWidgets(
      "the player's posters use the shared image cache, and a memory warning clears artwork",
      (tester) async {
        final h = await _Harness.create(tester, prefs: _done);
        await h.startAndReady();
        expect(
          identical(
            CachedNetworkImageProvider.defaultCacheManager,
            h.container.read(skyImageCacheManagerProvider),
          ),
          isTrue,
        ); // installed by the provider's build
        // On Android, the platform of flutter test, a trim carries the level
        // (backlog g14): MainActivity sends it after the embedding's warning.
        tester.binding.handleMemoryPressure();
        await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
          'skystream/memory_trim',
          const StandardMethodCodec().encodeMethodCall(
            const MethodCall('trim', 80),
          ),
          (_) {},
        );
        expect(h.artworkClears, 1);
        await h.dispose();
      },
    );
    testWidgets(
      'start-up registers the runtime hub with the lifecycle controller and '
      'the memory-pressure bus, and takes it off again at teardown (plan 2B-8)',
      (tester) async {
        final h = await _Harness.create(tester, prefs: _done);
        final runtime = _FakeRuntime();
        h.container.read(runtimeHubProvider).add(runtime);
        await h.startAndReady();
        walk(tester, [
          AppLifecycleState.inactive,
          AppLifecycleState.hidden,
          AppLifecycleState.paused,
        ]);
        expect(runtime.events, ['pause']);
        h.container
            .read(memoryPressureBusProvider)
            .emit(MemoryPressureLevel.critical);
        expect(runtime.events, ['pause', 'pressure:critical']);
        h.container
          ..invalidate(appStartupProvider)
          ..read(appStartupProvider);
        await tester.pump();
        runtime.events.clear();
        walk(tester, [
          AppLifecycleState.hidden,
          AppLifecycleState.inactive,
          AppLifecycleState.resumed,
        ]);
        h.container
            .read(memoryPressureBusProvider)
            .emit(MemoryPressureLevel.critical);
        expect(runtime.events, isEmpty);
        await h.dispose();
      },
    );
    testWidgets(
      'start-up pauses the extension scheduler while the app is out of sight '
      '(plan 2B-8, Ruling 2B-10)',
      (tester) async {
        final h = await _Harness.create(tester, prefs: _done);
        final scheduler = h.container.read(extensionSchedulerProvider);
        await h.startAndReady();
        var background = 0, onScreen = 0;
        Future<void> call(CallPriority priority, void Function() started) =>
            scheduler.run(
              ExtensionCall<void>(
                extension: const ExtensionId(ExtensionSystem.skystream, 'a'),
                lane: ExtensionLane.http,
                priority: priority,
                timeout: const Duration(minutes: 1),
                scope: CallScope(),
                run: (_) async => started(),
              ),
            );
        walk(tester, [
          AppLifecycleState.inactive,
          AppLifecycleState.hidden,
          AppLifecycleState.paused,
        ]);
        final b = call(CallPriority.background, () => background++);
        final o = call(CallPriority.onScreen, () => onScreen++);
        await tester.pump();
        expect([background, onScreen], [0, 1]);
        expect(scheduler.stats.queued(ExtensionLane.http), 1);
        walk(tester, [
          AppLifecycleState.hidden,
          AppLifecycleState.inactive,
          AppLifecycleState.resumed,
        ]);
        await tester.pump();
        await Future.wait([b, o]);
        expect([background, onScreen], [1, 1]);
        // The start-up goes: the scheduler stays, and no longer hears the
        // app leave.
        h.container
          ..invalidate(appStartupProvider)
          ..read(appStartupProvider);
        await tester.pump();
        walk(tester, [
          AppLifecycleState.inactive,
          AppLifecycleState.hidden,
          AppLifecycleState.paused,
        ]);
        final late = call(CallPriority.background, () => background++);
        await tester.pump();
        expect(background, 2, reason: 'not paused: the pausable was removed');
        await late;
        await h.dispose();
      },
    );
    for (final platform in [TargetPlatform.windows, TargetPlatform.android]) {
      final isComputer = platform == TargetPlatform.windows;
      testWidgets(
        'on ${isComputer ? 'a computer' : 'a phone or a TV'} the hub and the '
        'scheduler ${isComputer ? 'rest out of sight only while no download is '
                  'at work' : 'rest out of sight, download or not'}, and '
        'start-up makes no download manager for it (plan 5D, R13)',
        (tester) async {
          debugDefaultTargetPlatformOverride = platform;
          try {
            final h = await _Harness.create(tester, prefs: _done);
            final runtime = _FakeRuntime();
            h.container.read(runtimeHubProvider).add(runtime);
            await h.startAndReady();
            final scheduler = h.container.read(extensionSchedulerProvider);
            var ran = 0;

            /// Whether a background call is let through.
            Future<bool> goesOn() async {
              final before = ran;
              unawaited(
                scheduler.run(
                  ExtensionCall<void>(
                    extension: const ExtensionId(
                      ExtensionSystem.skystream,
                      'a',
                    ),
                    lane: ExtensionLane.http,
                    priority: CallPriority.background,
                    timeout: const Duration(minutes: 1),
                    scope: CallScope(),
                    run: (_) async => ran++,
                  ),
                ),
              );
              await tester.pump();
              return ran > before;
            }

            const away = [AppLifecycleState.inactive, AppLifecycleState.hidden];
            const back = [
              AppLifecycleState.inactive,
              AppLifecycleState.resumed,
            ];
            final downloads = h.container.read(downloadsGoOnProvider);

            // Nothing to do.
            walk(tester, away);
            expect(runtime.events, ['pause']);
            expect(await goesOn(), isFalse);
            // One begins to wait for its link meanwhile.
            downloads.value = true;
            await tester.pump();
            expect(runtime.events, ['pause', if (isComputer) 'resume']);
            expect(await goesOn(), isComputer);
            // The last one ends.
            downloads.value = false;
            expect(runtime.events, [
              'pause',
              if (isComputer) ...['resume', 'pause'],
            ]);
            expect(await goesOn(), isFalse);
            walk(tester, back);
            await tester.pump();
            expect(runtime.events.last, 'resume');
            expect(await goesOn(), isTrue);

            // One runs as the app goes, and goes on.
            runtime.events.clear();
            downloads.value = true;
            walk(tester, away);
            expect(runtime.events, [if (!isComputer) 'pause']);
            expect(await goesOn(), isComputer);
            walk(tester, back);
            await tester.pump();
            expect(runtime.events, [
              if (!isComputer) ...['pause', 'resume'],
            ]);

            expect(h.container.read(downloadManagerProvider.exists), isFalse);
            await h.dispose();
          } finally {
            debugDefaultTargetPlatformOverride = null;
          }
        },
      );
    }
    testWidgets(
      'a computer stays awake while a download runs, until the start-up goes '
      '(plan 5D, 5D-10)',
      (tester) async {
        final awake = _Awake();
        final h = await _Harness.create(tester, prefs: _done, awake: awake);
        await h.startAndReady();
        expect(awake.told, isEmpty);
        h.container.read(downloadsGoOnProvider).value = true;
        h.container.read(downloadsRunProvider).value = true;
        await tester.pump();
        expect(awake.told, ['hold']);
        expect(h.container.read(downloadManagerProvider.exists), isFalse);
        await h.dispose();
        expect(awake.told, ['hold', 'release']);
      },
    );
    testWidgets(
      'idle housekeeping runs the cache prune and the artwork trim at the first idle moment, not again before their floors, and a connectivity change or a return to the foreground forgets the dead artwork hosts',
      (tester) async {
        final cache = _CountingCacheManager();
        final h = await _Harness.create(
          tester,
          prefs: _done,
          cacheManager: cache,
        );
        await h.startAndReady();
        await tester.pump(const Duration(seconds: 2));
        expect([h.httpCache.prunes, cache.trims], [1, 1]);
        expect([h.leftoverClears, h.loaderClears, h.oldPlayerLooks], [1, 1, 1]);
        await tester.pump(const Duration(minutes: 30));
        // The trim's floor is 30 min, the prune's 6 h, and what earlier runs
        // and v2's player left goes once a launch.
        expect([h.httpCache.prunes, cache.trims], [1, 2]);
        expect([h.leftoverClears, h.loaderClears, h.oldPlayerLooks], [1, 1, 1]);
        h.network.change();
        expect(cache.forgets, 1);
        walk(tester, [
          AppLifecycleState.inactive,
          AppLifecycleState.hidden,
          AppLifecycleState.paused,
        ]);
        walk(tester, [
          AppLifecycleState.hidden,
          AppLifecycleState.inactive,
          AppLifecycleState.resumed,
        ]); // a return to the foreground forgets them too
        await tester.pump();
        expect(cache.forgets, 2);
        await h.dispose();
      },
    );
    testWidgets(
      "v2.9.1's pieces of films are asked to go at each start, whether or not "
      'the temporary files of earlier runs can go',
      (tester) async {
        for (final fails in [true, false]) {
          final h = await _Harness.create(
            tester,
            prefs: _done,
            leftoverFails: fails,
          );
          await h.startAndReady();
          expect(h.loaderClears, 0, reason: 'not before the first idle moment');
          await tester.pump(const Duration(seconds: 2));
          expect([h.leftoverClears, h.loaderClears], [1, 1]);
          await h.dispose();
        }
      },
    );
    // The W2 re-review's N2: 1F's guard against a straddling request needs the
    // forget at the change itself. A request that began before the latest
    // forget never marks its host, so the network has to be watched all along,
    // marks or none.
    testWidgets(
      'a poster request that straddles a change of network, made while no host '
      'is marked, does not mark its live host',
      (tester) async {
        final adapter = _HeldCdn();
        final service = SkyImageFileService(
          dio: Dio()..httpClientAdapter = adapter,
        );
        final manager = SkyImageCacheManager.storedIn(
          repo: NonStoringObjectProvider(),
          fileSystem: MemoryCacheSystem(),
          fileService: service,
        );
        final connectivity = FakeConnectivity();
        final h = await _Harness.create(
          tester,
          prefs: _done,
          cacheManager: manager,
          networkProbe: ConnectivityCostProbe(
            check: connectivity.check,
            results: connectivity.results,
          ),
        );
        await h.startAndReady();
        await tester.pump(const Duration(seconds: 2));
        // A poster goes out on Wi-Fi, and that network goes silent.
        late Future<Object> outcome;
        await tester.runAsync(() async {
          outcome = service
              .get('https://cdn.example/poster.jpg')
              .then<Object>((_) => 'answered', onError: (Object e) => e);
          for (var i = 0; i < 200 && adapter.requests.isEmpty; i++) {
            await Future<void>.delayed(const Duration(milliseconds: 2));
          }
        });
        expect(adapter.requests, hasLength(1));
        // The device moves to Ethernet, a real change, while no host is marked.
        connectivity.set([ConnectivityResult.ethernet]);
        await tester.pump();
        // The old network's request times out later; the CDN itself is alive.
        await tester.runAsync(() async {
          adapter.waiting.single.completeError(
            DioException.connectionTimeout(
              timeout: const Duration(seconds: 15),
              requestOptions: adapter.requests.single,
            ),
          );
          await outcome;
        });
        await tester.pump();
        // Not marked: the next poster from it is sent, and not refused unsent.
        await tester.runAsync(() async {
          final next = service
              .get('https://cdn.example/next.jpg')
              .then<Object>((_) => 'answered', onError: (Object e) => e);
          for (var i = 0; i < 200 && adapter.requests.length < 2; i++) {
            await Future<void>.delayed(const Duration(milliseconds: 2));
          }
          if (adapter.waiting.length > 1) adapter.waiting.last.complete(200);
          await next;
        });
        expect(adapter.requests, hasLength(2), reason: 'the CDN was asked');
        expect(connectivity.listens, 1);
        await h.dispose();
      },
    );
    // The W2 re-review's N2, which takes back the final review's M3: the
    // network is watched for the whole session, marks or none.
    testWidgets(
      'connectivity is watched for the whole session: one subscription from '
      'the start, a forget at each change, for DNS over HTTPS too, and none '
      'after the start-up goes',
      (tester) async {
        final cache = _CountingCacheManager();
        final doh = _CountingResolver();
        addTearDown(doh.close);
        final h = await _Harness.create(
          tester,
          prefs: _done,
          cacheManager: cache,
          doh: doh,
        );
        await h.startAndReady();
        expect([h.network.listening, h.network.listens], [true, 1]);
        await tester.pump(const Duration(seconds: 2)); // idle work done
        h.network.change();
        expect(cache.forgets, 1, reason: 'no host is marked, and it forgets');
        expect(doh.startOvers, 1);
        h.network.change();
        expect([cache.forgets, doh.startOvers], [2, 2]);
        expect(h.network.listens, 1, reason: 'the one subscription');
        await h.dispose();
        expect(h.network.listening, isFalse);
      },
    );
    testWidgets(
      "a forget that throws on a change of network goes to the app's own zone, and is no network warning",
      (tester) async {
        final cache = _CountingCacheManager()..forgetThrows = true;
        final h = await _Harness.create(
          tester,
          prefs: _done,
          cacheManager: cache,
        );
        // The start runs in a zone of the test's, standing for the app's.
        final caught = <Object>[];
        runZonedGuarded(
          () => unawaited(h.notifier.start()),
          (error, _) => caught.add(error),
        );
        await tester.pump();
        h.firstFrame.complete();
        await tester.pump();
        h.dataReady.complete();
        await tester.pump();
        h.network.change();
        await tester.pump();
        expect(cache.forgets, 1);
        expect(caught, [isA<StateError>()]);
        expect(_logged('Start-up: the network cannot be watched'), isEmpty);
        await h.dispose();
      },
    );
    testWidgets(
      'a network probe whose watch fails as it is listened to, as on Linux '
      'without NetworkManager, is one warning and no crash record',
      (tester) async {
        final cache = _CountingCacheManager();
        final probe = _FailingProbe();
        final h = await _Harness.create(
          tester,
          prefs: _done,
          cacheManager: cache,
          networkProbe: probe,
        );
        await h.startAndReady();
        await tester.pump();
        expect(probe.listens, 1, reason: 'listened to at the start');
        expect(_logged('Start-up: the network cannot be watched'), [
          'Start-up: the network cannot be watched (StateError); dead artwork '
              'hosts are forgotten on a return to the foreground only',
        ]);
        expect(h.crashes.records, isEmpty);
        // The source's events still come through.
        probe.change();
        expect(cache.forgets, 1);
        await h.dispose();
      },
    );
    // The W1 re-review's N1: connectivity_plus sends the types it sees the
    // moment it is listened to, on every platform, and that opening event is
    // no change of network.
    group(
      'over a connectivity source that sends at once, as the plugin does',
      () {
        Future<(_Harness, _CountingCacheManager, FakeConnectivity)> started(
          WidgetTester tester,
        ) async {
          final cache = _CountingCacheManager();
          final source = FakeConnectivity();
          final h = await _Harness.create(
            tester,
            prefs: _done,
            cacheManager: cache,
            networkProbe: ConnectivityCostProbe(
              check: source.check,
              results: source.results,
            ),
          );
          await h.startAndReady();
          await tester.pump(const Duration(seconds: 2)); // idle work done
          return (h, cache, source);
        }

        testWidgets('the opening event forgets nothing', (tester) async {
          final (h, cache, source) = await started(tester);
          expect(source.listens, 1, reason: 'the one subscription');
          expect(cache.forgets, 0);
          await h.dispose();
        });

        testWidgets('the same types told again forget nothing', (tester) async {
          final (h, cache, source) = await started(tester);
          for (var i = 0; i < 3; i++) {
            // Android's onAvailable, then onCapabilitiesChanged.
            source.repeat();
          }
          await tester.pump();
          expect(cache.forgets, 0);
          await h.dispose();
        });

        testWidgets(
          'each real change forgets: Wi-Fi to Ethernet, to none, and back to '
          'Wi-Fi',
          (tester) async {
            final (h, cache, source) = await started(tester);
            source.set([ConnectivityResult.ethernet]);
            await tester.pump();
            expect(cache.forgets, 1);
            source.set([ConnectivityResult.none]);
            await tester.pump();
            expect(cache.forgets, 2);
            source.set([ConnectivityResult.wifi]);
            await tester.pump();
            expect(cache.forgets, 3);
            expect(source.listens, 1);
            await h.dispose();
          },
        );
      },
    );

    // W3's D2: drift keeps a failed open, so a Retry over the same database
    // only failed again, even once the cause was gone.
    group("the storage failure's Retry", () {
      /// Pumps, letting the data layer's futures run, until the phase is
      /// [phase] for the [nth] time.
      Future<void> settleOn<T>(WidgetTester tester, _Harness h, int nth) async {
        for (var i = 0; i < 100; i++) {
          if (h.phases.whereType<T>().length >= nth) return;
          await tester.pump(const Duration(milliseconds: 10));
        }
      }

      testWidgets(
        'opens a fresh database: a first open that fails and a second that '
        'succeeds reach the shell, and the failed one is closed once',
        (tester) async {
          _allowSecondDatabase();
          final failing = _FailingOpen();
          final h = await _Harness.create(
            tester,
            prefs: _done,
            realData: true,
            databases: [() => AppDatabase(failing), AppDatabase.memory],
          );
          await h.start();
          await settleOn<StartupStorageFailed>(tester, h, 1);
          expect(h.phases.last, isA<StartupStorageFailed>());

          unawaited(h.notifier.retryStorage());
          await settleOn<StartupReady>(tester, h, 2);
          expect(h.phases.last, isA<StartupReady>(), reason: 'the shell');
          expect(h.databasesBuilt, 2);
          expect(failing.closes, 1);
          expect(tester.takeException(), isNull);
          await h.dispose();
          expect(failing.closes, 1, reason: 'and not again when it goes');
        },
      );

      testWidgets(
        'over a database that keeps failing, shows the failure again and '
        'throws nothing',
        (tester) async {
          _allowSecondDatabase();
          final first = _FailingOpen();
          final second = _FailingOpen();
          final h = await _Harness.create(
            tester,
            prefs: _done,
            realData: true,
            databases: [() => AppDatabase(first), () => AppDatabase(second)],
          );
          await h.start();
          await settleOn<StartupStorageFailed>(tester, h, 1);
          unawaited(h.notifier.retryStorage());
          await settleOn<StartupStorageFailed>(tester, h, 2);
          expect(h.phases.whereType<StartupStorageFailed>(), hasLength(2));
          expect(h.phases.last, isA<StartupStorageFailed>());
          expect(h.databasesBuilt, 2);
          expect([first.closes, second.closes], [1, 0]);
          expect(tester.takeException(), isNull);
          await h.dispose();
        },
      );
    });

    testWidgets(
      'going to the background or exiting disarms the marker and flushes the log',
      (tester) async {
        final h = await _Harness.create(
          tester,
          prefs: _done,
          realDiagnostics: true,
        ); // armed, as bootstrap step 8 leaves it
        await h.startAndReady();
        expect(h.markerFile.existsSync(), isTrue);
        talker.info('last words');
        walk(tester, [
          AppLifecycleState.inactive,
          AppLifecycleState.hidden,
          AppLifecycleState.paused,
        ]);
        await settleRealIo(
          tester,
          () =>
              !h.markerFile.existsSync() &&
              h.appLog.existsSync() &&
              h.appLog.readAsStringSync().contains('last words'),
        );
        walk(tester, [
          AppLifecycleState.hidden,
          AppLifecycleState.inactive,
          AppLifecycleState.resumed,
        ]);
        await settleRealIo(tester, () => h.markerFile.existsSync());
        final exit = tester.binding.handleRequestAppExit();
        await settleRealIo(tester, () => !h.markerFile.existsSync());
        await tester.pump(
          const Duration(milliseconds: 500),
        ); // 1G-2's cap, should the hooks still be running
        expect(await exit, AppExitResponse.exit);
        await h.dispose();
      },
    );
    testWidgets(
      "the last run's abnormal exits are stored at the first idle moment, their descriptions redacted",
      (tester) async {
        final h = await _Harness.create(
          tester,
          prefs: _done,
          exits: [
            ExitReason(
              kind: ExitReasonKind.anr,
              time: DateTime.utc(2026, 11, 4, 21),
              description: 'Input dispatching timed out (https://x.example/a?api_key=abc)',
            ),
            ExitReason(
              kind: ExitReasonKind.lowMemory,
              time: DateTime.utc(2026, 11, 4, 20),
              foreground: false,
            ), // not abnormal: left out
          ],
        );
        await h.startAndReady();
        await tester.pump(const Duration(seconds: 2));
        final record = h.crashes.records.single;
        expect(
          [record.kind, record.message],
          [
            CrashKind.exit,
            'anr: Input dispatching timed out (https://x.example/…(1))',
          ],
        );
        await h.dispose();
      },
    );
    // The final review's M1.
    testWidgets(
      "a fresh install, with none of v2's files, is ready from the first frame and never migrates, and its data layer records the import",
      (tester) async {
        _allowSecondDatabase();
        final h = await _Harness.create(
          tester,
          v2DataOnDevice: false,
          realData: true,
        );
        expect(h.phases, [isA<StartupReady>()]);
        await h.start();
        // The database opens on its own isolate: real time, in rounds. On a
        // loaded machine that has taken more than two seconds.
        for (var round = 0; round < 4000; round++) {
          if (h.timeline[StartupMarks.database] != null) break;
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 5)),
          );
          await tester.pump();
        }
        expect(h.timeline[StartupMarks.database], isNotNull);
        expect(
          h.phases,
          everyElement(isA<StartupReady>()),
          reason: 'no migration screen, ever',
        );
        expect(h.prefs.peek(PrefKeys.v2ImportVersion), V2Importer.version);
        expect(
          _logged('v2 import: there is no v2 data to import'),
          hasLength(1),
        );
        expect(h.timeline[StartupMarks.migration], isNull);
        expect(
          h.prefs.peek(PrefKeys.v2ImportInterruptedLaunches),
          0,
          reason: 'start-up ran no import of its own, so counted none',
        );
        await h.dispose();
      },
    );
    testWidgets('v2 data on the device takes the import as before', (
      tester,
    ) async {
      final h = await _Harness.create(tester);
      expect(h.phases, [isA<StartupMigrating>()]);
      await h.start();
      expect(h.importer.runCalls, 1);
      await h.dispose();
    });
    testWidgets(
      'start-up completes after 20 s in the foreground when idle never comes',
      (tester) async {
        final h = await _Harness.create(
          tester,
          prefs: _done,
          realDiagnostics: true,
        ); // evaluate() ran: startup_attempts holds 1
        await h.startAndReady();
        for (var t = 0; t < 39; t++) {
          h.scheduler.reportActivity();
          await tester.pump(const Duration(milliseconds: 500));
        }
        expect(h.startupAttempts, 1);
        await tester.pump(const Duration(milliseconds: 500));
        await settleRealIo(tester, () => h.startupAttempts == 0);
        await h.dispose();
      },
    );
  });

  group('AppStartup.start, further', () {
    testWidgets(
      'one session line names the build and the device, and says when the facts are the fallback; a safe start that left extensions out says so',
      (tester) async {
        final h = await _Harness.create(
          tester,
          prefs: _done,
          fallbackFacts: true,
          decision: const SafeStartDecision(
            skipExtensions: true,
            failedStarts: 2,
          ),
        );
        await h.start();
        expect(_logged('Session:'), [
          'Session: SkyStream 2.9.0+42 · $_phone (fallback facts)',
        ]);
        final warning = appLogRing.snapshot().singleWhere(
          (entry) => entry.message.startsWith('Safe start:'),
        );
        expect(
          [warning.level, warning.message],
          [
            LogLevel.warning,
            'Safe start: extensions skipped after 2 failed starts',
          ],
        );
        await h.dispose();
      },
    );

    testWidgets(
      'a normal start says nothing of safe start, and the facts it read are not called the fallback',
      (tester) async {
        final h = await _Harness.create(tester, prefs: _done);
        await h.start();
        expect(_logged('Session:'), ['Session: SkyStream 2.9.0+42 · $_phone']);
        expect(_logged('Safe start:'), isEmpty);
        await h.dispose();
      },
    );

    testWidgets('start() runs once: a second call starts nothing again', (
      tester,
    ) async {
      final h = await _Harness.create(tester, prefs: _done);
      await h.start();
      await h.notifier.start();
      await tester.pump();
      expect([h.dataReadyReads, h.clearanceReadies], [1, 1]);
      expect(_logged('Session:'), hasLength(1));
      await h.dispose();
    });

    testWidgets(
      'nothing waits for the first frame but the frame mark: before it, the data layer is not read',
      (tester) async {
        final h = await _Harness.create(tester, prefs: _done);
        unawaited(h.notifier.start());
        await tester.pump();
        expect([h.dataReadyReads, h.clearanceReadies], [0, 0]);
        expect(h.timeline.order, isEmpty);
        h.firstFrame.complete();
        await tester.pump();
        expect(h.timeline.order.first, StartupMarks.firstFrame);
        expect(h.dataReadyReads, 1);
        await h.dispose();
      },
    );

    testWidgets(
      'a normal launch writes its start-up times once, when the later of first idle and the data layer is marked',
      (tester) async {
        final h = await _Harness.create(tester, prefs: _done);
        await h.start();
        await tester.pump(const Duration(seconds: 2)); // first idle
        expect(h.safeStart.completions, 1);
        expect(_logged('Startup:'), isEmpty, reason: 'the data is not ready');
        h.dataReady.complete();
        await tester.pump();
        expect(h.timeline.order, [
          StartupMarks.firstFrame,
          StartupMarks.firstIdle,
          StartupMarks.database,
        ]);
        expect(_logged('Startup:'), [
          'Startup: firstFrame 0 ms · firstIdle 2000 ms · database 2000 ms',
        ]);
        await tester.pump(const Duration(seconds: 30));
        expect(h.safeStart.completions, 1, reason: 'once, at the first idle');
        expect(_logged('Startup:'), hasLength(1));
        await h.dispose();
      },
    );

    testWidgets(
      'an importing launch marks the migration before the data layer, and logs both',
      (tester) async {
        final h = await _Harness.create(tester);
        await h.startAndReady();
        await tester.pump(const Duration(seconds: 2));
        expect(h.timeline.order, [
          StartupMarks.firstFrame,
          StartupMarks.migration,
          StartupMarks.database,
          StartupMarks.firstIdle,
        ]);
        expect(_logged('Startup:'), [
          'Startup: firstFrame 0 ms · migration 0 ms · database 0 ms · '
              'firstIdle 2000 ms',
        ]);
        await h.dispose();
      },
    );

    testWidgets(
      'a launch on a failed or stalled import writes its start-up times at the first idle moment',
      (tester) async {
        for (final stalled in [false, true]) {
          final h = await _Harness.create(
            tester,
            prefs: stalled ? {'v2_import_interrupted_launches': 2} : {},
            importer: _FakeImporter(fail: true),
          );
          await h.start();
          await tester.pump(const Duration(seconds: 2));
          expect(_logged('Startup:'), [
            'Startup: firstFrame 0 ms · firstIdle 2000 ms',
          ], reason: stalled ? 'stalled' : 'failed');
          await h.dispose();
        }
      },
    );

    testWidgets(
      'a data layer that fails after the first idle moment writes the start-up times when it fails',
      (tester) async {
        final h = await _Harness.create(tester, prefs: _done);
        await h.start();
        await tester.pump(const Duration(seconds: 2));
        expect(_logged('Startup:'), isEmpty);
        h.dataReady.completeError(StateError('disk'));
        await tester.pump();
        expect(_logged('Startup:'), [
          'Startup: firstFrame 0 ms · firstIdle 2000 ms',
        ]);
        h.resetDataReady();
        unawaited(h.notifier.retryStorage());
        h.dataReady.complete();
        await tester.pump();
        expect(h.timeline.order.last, StartupMarks.database);
        expect(_logged('Startup:'), hasLength(1), reason: 'one line a launch');
        await h.dispose();
      },
    );

    testWidgets(
      'Try again after a failed import counts the launch for its own run, and opens the app with its settings',
      (tester) async {
        final h = await _Harness.create(
          tester,
          importer: _FakeImporter(fail: true, writes: {'dev_qoe_log': true}),
        );
        await h.start();
        final failed = h.phases.last as StartupMigrationFailed;
        expect(failed.error, isA<V2ImportException>());
        expect(QoeLog.writeToAppLog, isFalse);
        expect(
          h.prefs.peek(PrefKeys.v2ImportInterruptedLaunches),
          0,
          reason: 'the run ended, and was not cut off',
        );
        h.importer.fail = false;
        unawaited(h.notifier.retryMigration());
        await tester.pump();
        expect(h.importer.runCalls, 2);
        expect(h.importer.countSeenWhileRunning, 1);
        expect(h.prefs.peek(PrefKeys.v2ImportInterruptedLaunches), 0);
        expect(
          h.phases.skip(h.phases.indexOf(failed) + 1).map((p) => p.runtimeType),
          [StartupMigrating, StartupReady],
        );
        expect([h.dataReadyReads, QoeLog.writeToAppLog], [1, true]);
        h.dataReady.complete();
        await tester.pump();
        expect(h.timeline.order, [
          StartupMarks.firstFrame,
          StartupMarks.migration,
          StartupMarks.database,
        ]);
        await h.dispose();
      },
    );

    testWidgets(
      'Retry on a stalled import counts this launch, then runs the import',
      (tester) async {
        final h = await _Harness.create(
          tester,
          prefs: {'v2_import_interrupted_launches': 2},
        );
        await h.start();
        expect(h.importer.runCalls, 0);
        unawaited(h.notifier.retryMigration());
        await tester.pump();
        expect([h.importer.runCalls, h.importer.countSeenWhileRunning], [1, 3]);
        expect(h.prefs.peek(PrefKeys.v2ImportInterruptedLaunches), 0);
        expect(h.phases.last, isA<StartupReady>());
        await h.dispose();
      },
    );

    testWidgets(
      'Skip this part and Retry read the data layer anew: a failure that another reader saw during the failed import is not kept',
      (tester) async {
        for (final choice in ['skip', 'retry']) {
          final h = await _Harness.create(
            tester,
            importer: _FakeImporter(fail: true),
          );
          await h.start();
          // A reader of its own, as the player's route host is, while the
          // import fails: the provider fails with it, and keeps the failure.
          h.container.read(dataReadyProvider);
          h.dataReady.completeError(StateError('the import failed'));
          await tester.pump();
          expect(h.dataReadyReads, 1, reason: choice);
          h.resetDataReady();
          h.importer.fail = false;
          if (choice == 'skip') {
            await h.notifier.skipMigration();
          } else {
            unawaited(h.notifier.retryMigration());
            await tester.pump();
          }
          expect(h.dataReadyReads, 2, reason: choice);
          h.dataReady.complete();
          await tester.pump();
          expect(h.phases.last, isA<StartupReady>(), reason: choice);
          expect(h.timeline.order, contains(StartupMarks.database));
          await h.dispose();
        }
      },
    );

    testWidgets(
      'an import that never finishes leaves the launch counted, as a kill would',
      (tester) async {
        final h = await _Harness.create(
          tester,
          importer: _HangingImporter(Completer<void>()),
        );
        await h.start();
        expect(h.importer.runCalls, 1);
        expect(h.prefs.peek(PrefKeys.v2ImportInterruptedLaunches), 1);
        expect(h.phases.last, isA<StartupMigrating>());
        await h.dispose();
      },
    );

    testWidgets(
      'a giving up that fails is a failure outside the steps, with its own error, and offers Not now',
      (tester) async {
        final h = await _Harness.create(
          tester,
          importer: _FakeImporter(fail: true),
        );
        const skipFailure = V2ImportException(
          ImportStep.history,
          'FileSystemException',
          'disk full',
        );
        h.importer.giveUpError = skipFailure;
        await h.start();
        await h.notifier.skipMigration();
        final phase = h.phases.last;
        expect(phase, isA<StartupMigrationFailed>());
        expect((phase as StartupMigrationFailed).error, same(skipFailure));
        expect(phase.step, isNull);
        expect(migrationChoicesOf(phase), [
          MigrationChoice.tryAgain,
          MigrationChoice.notNow,
        ]);
        expect(h.dataReadyReads, 0);
        expect(h.prefs.peek(PrefKeys.v2ImportInterruptedLaunches), 0);
        await h.dispose();
      },
    );

    // Plan 7A, Task 2.
    group('an import that waits for the person', () {
      /// How often the phases of [h] after the one at [from] name a step.
      List<ImportStep> stepsShown(_Harness h, {required int from}) => [
        for (final phase in h.phases.skip(from))
          if (phase case StartupMigrating(progress: final progress?))
            progress.step,
      ];

      testWidgets(
        'Skip this part twice for two bad steps gives up those two alone, and shows no step that is done',
        (tester) async {
          final h = await _Harness.create(
            tester,
            importer: _FakeImporter(
              bad: {ImportStep.history, ImportStep.downloads},
              tellsSteps: true,
            ),
          );
          await h.start();
          expect(
            (h.phases.last as StartupMigrationFailed).step,
            ImportStep.history,
          );
          expect(stepsShown(h, from: 0).first, ImportStep.settings);

          var from = h.phases.length;
          await h.notifier.skipMigration();
          await tester.pump();
          final second = h.phases.last as StartupMigrationFailed;
          expect(second.step, ImportStep.downloads);
          expect(migrationChoicesOf(second), [
            MigrationChoice.tryAgain,
            MigrationChoice.skipPart,
          ]);
          expect(h.importer.done, {
            ImportStep.settings,
            ImportStep.secrets,
            ImportStep.history,
            ImportStep.library,
          });
          expect(
            h.phases[from],
            isA<StartupMigrating>().having((it) => it.progress, 'step', isNull),
          );
          expect(stepsShown(h, from: from), [
            ImportStep.library,
            ImportStep.downloads,
          ]);
          expect(h.dataReadyReads, 0);

          from = h.phases.length;
          await h.notifier.skipMigration();
          await tester.pump();
          expect(h.phases.last, isA<StartupReady>());
          expect(stepsShown(h, from: from), [
            ImportStep.extensionData,
            ImportStep.extensions,
          ]);
          expect(h.importer.givenUp, [
            ImportStep.history,
            ImportStep.downloads,
          ]);
          expect(h.prefs.peek(PrefKeys.v2ImportVersion), V2Importer.version);
          await h.dispose();
        },
      );

      testWidgets('Try again shows no step before the one that failed', (
        tester,
      ) async {
        final h = await _Harness.create(
          tester,
          importer: _FakeImporter(fail: true, tellsSteps: true),
        );
        await h.start();
        final from = h.phases.length;
        h.importer.fail = false;
        unawaited(h.notifier.retryMigration());
        await tester.pump();
        expect(stepsShown(h, from: from), ImportStep.values.skip(2));
        await h.dispose();
      });

      testWidgets(
        'a stalled import is named after the first frame, and runs nothing',
        (tester) async {
          final h = await _Harness.create(
            tester,
            prefs: {'v2_import_interrupted_launches': 2},
            importer: _FakeImporter(
              done: {ImportStep.settings, ImportStep.secrets},
            ),
          );
          unawaited(h.notifier.start());
          await tester.pump();
          final first = h.phases.single as StartupMigrationStalled;
          expect([first.step, first.again], [null, false]);
          h.firstFrame.complete();
          await tester.pump();
          expect(h.phases, hasLength(2));
          final named = h.phases.last as StartupMigrationStalled;
          expect([named.step, named.again], [ImportStep.history, false]);
          expect(h.importer.runCalls, 0);
          expect(h.prefs.peek(PrefKeys.v2ImportInterruptedLaunches), 2);

          await h.notifier.skipMigration();
          expect(h.importer.givenUp, [ImportStep.history]);
          // The count went back before the step was given up: a kill between
          // the two only means that the step is tried again.
          expect(h.importer.countsSeenAtGiveUp, [0]);
          expect(h.phases.last, isA<StartupReady>());
          await h.dispose();
        },
      );

      testWidgets(
        'one that stalls again after a skip gives up all that is left',
        (tester) async {
          final h = await _Harness.create(
            tester,
            prefs: {'v2_import_interrupted_launches': 2},
            importer: _FakeImporter(
              done: {ImportStep.settings, ImportStep.secrets},
              givenUpBefore: {ImportStep.history},
              bad: {ImportStep.downloads},
            ),
          );
          await h.start();
          final phase = h.phases.last as StartupMigrationStalled;
          expect([phase.step, phase.again], [ImportStep.library, true]);
          expect(migrationChoicesOf(phase), [
            MigrationChoice.tryAgain,
            MigrationChoice.skipRest,
          ]);
          expect(h.prefs.peek(PrefKeys.v2ImportInterruptedLaunches), 2);

          await h.notifier.skipMigration();
          expect(h.importer.givenUp, ImportStep.values.skip(3));
          expect(h.importer.countsSeenAtGiveUp, everyElement(0));
          expect(h.phases.last, isA<StartupReady>());
          expect(h.prefs.peek(PrefKeys.v2ImportVersion), V2Importer.version);
          await h.dispose();
        },
      );

      for (final (name, answer) in <(String, Future<void> Function())>[
        ('fails', () async => throw StateError('no database')),
        ('never comes', () => Completer<void>().future),
      ]) {
        testWidgets(
          'an answer that $name leaves the stalled screen as it is, and both buttons work',
          (tester) async {
            for (final goesOn in [false, true]) {
              final h = await _Harness.create(
                tester,
                prefs: {'v2_import_interrupted_launches': 2},
                importer: _FakeImporter()..asking = answer,
              );
              await h.start();
              await tester.pump(kStartupWaitLimit);
              await tester.pump();
              expect(h.phases, hasLength(1), reason: '$goesOn');
              if (goesOn) {
                await h.notifier.skipMigration();
                expect(h.importer.givenUp, [ImportStep.settings]);
              } else {
                unawaited(h.notifier.retryMigration());
                await tester.pump();
              }
              expect(h.importer.runCalls, 1);
              expect(h.phases.last, isA<StartupReady>());
              await h.dispose();
            }
          },
        );
      }

      testWidgets('an answer that takes long still names the stalled step', (
        tester,
      ) async {
        final answer = Completer<void>();
        final h = await _Harness.create(
          tester,
          prefs: {'v2_import_interrupted_launches': 2},
          importer: _FakeImporter(
            done: {ImportStep.settings, ImportStep.secrets},
            givenUpBefore: {ImportStep.history},
          )..asking = (() => answer.future),
        );
        await h.start();
        await tester.pump(kStartupWaitLimit * 5);
        expect(h.phases, hasLength(1));
        answer.complete();
        await tester.pump();
        final named = h.phases.last as StartupMigrationStalled;
        expect([named.step, named.again], [ImportStep.library, true]);
        await h.dispose();
      });

      testWidgets(
        'an answer that comes after the person has chosen changes nothing',
        (tester) async {
          final answer = Completer<void>();
          final h = await _Harness.create(
            tester,
            prefs: {'v2_import_interrupted_launches': 2},
            importer: _FakeImporter(fail: true)..asking = (() => answer.future),
          );
          await h.start();
          unawaited(h.notifier.retryMigration());
          await tester.pump();
          expect(h.phases.last, isA<StartupMigrationFailed>());
          answer.complete();
          await tester.pump();
          expect(h.phases.last, isA<StartupMigrationFailed>());
          await h.dispose();
        },
      );

      testWidgets(
        'two launches in a row that are killed in the import have the third ask first',
        (tester) async {
          final device = _FullDevice();
          final mark = FakeImportMark(isThere: false);
          for (var launch = 1; launch <= 3; launch++) {
            final h = await _Harness.create(
              tester,
              device: device,
              mark: mark,
              importer: _FakeImporter()..isKilled = true,
            );
            expect(
              h.phases.single,
              launch < 3
                  ? isA<StartupMigrating>()
                  : isA<StartupMigrationStalled>(),
              reason: 'launch $launch',
            );
            // It doesn't wait for the run, which never ends.
            await h.start();
            expect(h.importer.runCalls, launch < 3 ? 1 : 0);
            expect(mark.isThere, isTrue);
            await h.dispose();
          }
        },
      );

      // 7A-R4: only a kill leaves the count up.
      testWidgets(
        'a run that ends with an error ends the row of launches that were cut off, and the next one counts again',
        (tester) async {
          for (final before in [0, 1]) {
            final mark = FakeImportMark(isThere: before > 0);
            final h = await _Harness.create(
              tester,
              prefs: {'v2_import_interrupted_launches': before},
              importer: _FakeImporter(fail: true),
              mark: mark,
            );
            int count() => h.prefs.peek(PrefKeys.v2ImportInterruptedLaunches);
            await h.start();
            expect(h.phases.last, isA<StartupMigrationFailed>());
            expect(
              [h.importer.countSeenWhileRunning, count(), mark.isThere],
              [before + 1, 0, false],
            );
            unawaited(h.notifier.retryMigration());
            await tester.pump();
            expect(
              [h.importer.countSeenWhileRunning, count(), mark.isThere],
              [1, 0, false],
            );
            await h.dispose();
          }
        },
      );

      testWidgets(
        'a Try again on the stalled screen that ends with an error has the next start try by itself, and one that is killed has it ask again',
        (tester) async {
          for (final (error, next) in [
            (
              const _Failure.noRoom(ImportStep.history),
              isA<StartupMigrating>(),
            ),
            (null, isA<StartupMigrationStalled>()),
          ]) {
            final device = _FullDevice();
            await device.setInt(
              'v2_import_interrupted_launches',
              2,
              const SharedPreferencesOptions(),
            );
            final mark = FakeImportMark(isThere: true);
            final h = await _Harness.create(
              tester,
              device: device,
              mark: mark,
              importer: _FakeImporter()
                ..running = (() => device.isFull = true)
                ..runError = error
                ..isKilled = error == null,
            );
            await h.start();
            expect(h.phases.last, isA<StartupMigrationStalled>());
            unawaited(h.notifier.retryMigration());
            await tester.pump();
            expect(
              [h.importer.countSeenWhileRunning, mark.isThere],
              [3, error == null],
            );
            await h.dispose();

            final after = await _Harness.create(
              tester,
              device: device,
              mark: mark,
              importer: _FakeImporter(),
            );
            expect(
              after.prefs.peek(PrefKeys.v2ImportInterruptedLaunches),
              3,
              reason: 'the full device refused the 0',
            );
            expect(after.phases.single, next);
            await after.dispose();
          }
        },
      );

      testWidgets(
        'Not now at four starts in a row on a full device opens the app each time, gives nothing up, and never offers a skip',
        (tester) async {
          final device = _FullDevice();
          final mark = FakeImportMark(isThere: false);
          for (var start = 1; start <= 4; start++) {
            final h = await _Harness.create(
              tester,
              device: device,
              mark: mark,
              importer: _FakeImporter(writes: {'dev_qoe_log': true})
                ..running = (() => device.isFull = true)
                ..runError = const _Failure.noRoom(ImportStep.history),
            );
            expect(h.phases.single, isA<StartupMigrating>());
            await h.start();
            expect(h.importer.countSeenWhileRunning, 1);
            final failed = h.phases.last as StartupMigrationFailed;
            expect([failed.step, failed.noRoom], [ImportStep.history, true]);
            expect(migrationChoicesOf(failed), [
              MigrationChoice.tryAgain,
              MigrationChoice.notNow,
            ]);
            expect([h.importer.postponeCalls, h.dataReadyReads], [0, 0]);

            h.notifier.postponeMigration();
            expect(h.phases.last, isA<StartupReady>());
            await tester.pump();
            expect([h.importer.postponeCalls, h.dataReadyReads], [1, 1]);
            expect(h.importer.givenUp, isEmpty);
            expect(h.importer.runCalls, 1);
            expect(QoeLog.writeToAppLog, isTrue, reason: 'what came counts');
            expect(h.prefs.peek(PrefKeys.v2ImportVersion), 0);
            await h.dispose();
            // The person makes a little room, and too little.
            device.isFull = false;
          }
        },
      );

      testWidgets(
        'on a full device a Skip that finds no room has the next start try by itself',
        (tester) async {
          final device = _FullDevice();
          await device.setInt(
            'v2_import_interrupted_launches',
            2,
            const SharedPreferencesOptions(),
          );
          device.isFull = true;
          final mark = FakeImportMark(isThere: true);
          final h = await _Harness.create(
            tester,
            device: device,
            mark: mark,
            importer: _FakeImporter()
              ..giveUpError = const _Failure.noRoom(ImportStep.history),
          );
          await h.start();
          expect(h.phases.last, isA<StartupMigrationStalled>());
          await h.notifier.skipMigration();
          expect((h.phases.last as StartupMigrationFailed).noRoom, isTrue);
          await h.dispose();

          final after = await _Harness.create(
            tester,
            device: device,
            mark: mark,
          );
          expect(after.phases.single, isA<StartupMigrating>());
          await after.dispose();
        },
      );

      testWidgets(
        'a database from a newer version is named as such, also when the import finds it',
        (tester) async {
          final h = await _Harness.create(
            tester,
            importer: _FakeImporter()
              ..runError = V2ImportException(
                null,
                'DriftRemoteException',
                _newerSchema,
              ),
          );
          await h.start();
          expect(h.phases.last, isA<StartupStorageNewerVersion>());
          expect(migrationChoicesOf(h.phases.last), isEmpty);
          await h.dispose();
        },
      );

      testWidgets(
        'a giving up that finds no room says so, and offers Not now',
        (tester) async {
          final h = await _Harness.create(
            tester,
            importer: _FakeImporter(fail: true)
              ..giveUpError = const _Failure.noRoom(ImportStep.history),
          );
          await h.start();
          await h.notifier.skipMigration();
          final failed = h.phases.last as StartupMigrationFailed;
          expect(failed.noRoom, isTrue);
          expect(migrationChoicesOf(failed), [
            MigrationChoice.tryAgain,
            MigrationChoice.notNow,
          ]);
          h.notifier.postponeMigration();
          expect(h.phases.last, isA<StartupReady>());
          await h.dispose();
        },
      );

      testWidgets(
        'a database that could not be made for want of room is made anew by Try again, and one of a failed step is kept',
        (tester) async {
          _allowSecondDatabase();
          final failing = _FailingOpen();
          final h = await _Harness.create(
            tester,
            importer: _FakeImporter()..runError = const _Failure.noRoom(null),
            databases: [() => AppDatabase(failing), AppDatabase.memory],
          );
          await h.start();
          final failed = h.phases.last as StartupMigrationFailed;
          expect(migrationChoicesOf(failed), [MigrationChoice.tryAgain]);
          final first = h.container.read(appDatabaseProvider);

          h.importer
            ..runError = null
            ..fail = true;
          unawaited(h.notifier.retryMigration());
          for (var i = 0; i < 100 && h.importer.runCalls < 2; i++) {
            await tester.pump(const Duration(milliseconds: 10));
          }
          await tester.pump();
          expect(failing.closes, 1);
          final second = h.container.read(appDatabaseProvider);
          expect(second, isNot(same(first)));
          expect((h.phases.last as StartupMigrationFailed).step, isNotNull);

          h.importer.fail = false;
          unawaited(h.notifier.retryMigration());
          await tester.pump();
          expect(h.phases.last, isA<StartupReady>());
          expect(h.container.read(appDatabaseProvider), same(second));
          expect(h.databasesBuilt, 2);
          await h.dispose();
        },
      );

      testWidgets(
        'with the real importer, an open that fails and then works: Try again brings the app up',
        (tester) async {
          _allowSecondDatabase();
          final failing = _FailingOpen();
          final h = await _Harness.create(
            tester,
            realData: true,
            databases: [() => AppDatabase(failing), AppDatabase.memory],
          );
          await h.start();
          Future<void> until(bool Function() there) async {
            for (var round = 0; round < 1000 && !there(); round++) {
              await tester.runAsync(
                () => Future<void>.delayed(const Duration(milliseconds: 5)),
              );
              await tester.pump();
            }
          }

          await until(() => h.phases.last is StartupMigrationFailed);
          final failed = h.phases.last as StartupMigrationFailed;
          expect(failed.step, isNull);

          unawaited(h.notifier.retryMigration());
          await until(() => h.timeline[StartupMarks.database] != null);
          expect(h.phases.last, isA<StartupReady>());
          expect(h.prefs.peek(PrefKeys.v2ImportVersion), V2Importer.version);
          expect([h.databasesBuilt, failing.closes], [2, 1]);
          await h.dispose();
        },
      );

      testWidgets(
        'after Not now, neither a new database nor a new root of the app imports in the same process',
        (tester) async {
          final h = await _Harness.create(
            tester,
            importer: _FakeImporter()..runError = StateError('no folder'),
          );
          await h.start();
          final failed = h.phases.last as StartupMigrationFailed;
          expect([failed.step, failed.reason], [null, null]);
          h.notifier.postponeMigration();
          h.dataReady.completeError(StateError('disk'));
          await tester.pump();
          expect(h.phases.last, isA<StartupStorageFailed>());
          h.resetDataReady();
          unawaited(h.notifier.retryStorage());
          await tester.pump();
          expect([h.importer.postponeCalls, h.importer.runCalls], [1, 1]);
          h.dataReady.complete();
          await tester.pump();
          expect(h.phases.last, isA<StartupReady>());

          final before = h.phases.length;
          h.container
            ..invalidate(appStartupProvider)
            ..read(appStartupProvider);
          unawaited(h.notifier.start());
          await tester.pump();
          expect(h.phases.skip(before), everyElement(isA<StartupReady>()));
          expect(h.prefs.peek(PrefKeys.v2ImportVersion), 0);
          expect([h.importer.postponeCalls, h.importer.runCalls], [1, 1]);
          await h.dispose();
        },
      );
    });

    testWidgets(
      'the player coming on top frees the decoded images that nothing shows',
      (tester) async {
        final h = await _Harness.create(tester, prefs: _done);
        await h.start();
        final images = PaintingBinding.instance.imageCache;
        final browse = Object();
        final stays = Object();
        images.putIfAbsent(
          browse,
          () => OneFrameImageStreamCompleter(Completer<ImageInfo>().future),
        );
        h.playerOnTop.value = true;
        expect(images.containsKey(browse), isFalse);
        images.putIfAbsent(
          stays,
          () => OneFrameImageStreamCompleter(Completer<ImageInfo>().future),
        );
        h.playerOnTop.value = false; // the player closes: nothing is freed
        expect(images.containsKey(stays), isTrue);
        images.clear();
        await tester.pump();
        await h.dispose();
      },
    );

    testWidgets(
      'the prune keeps the policy\'s entries and comes again after 6 h; the trim yields through the idle context and logs what it removed',
      (tester) async {
        final cache = _CountingCacheManager(removals: 3);
        final h = await _Harness.create(
          tester,
          prefs: _done,
          cacheManager: cache,
        );
        await h.startAndReady();
        await tester.pump(const Duration(seconds: 2));
        expect(h.httpCache.keptEntries, HttpCachePolicy.defaultMaxEntries);
        expect(cache.hookAnswers, [true, true, true]);
        expect(_logged('Artwork cache:'), [
          'Artwork cache: removed 3 files beyond the byte bound',
        ]);
        await tester.pump(const Duration(hours: 6));
        expect(h.httpCache.prunes, 2);
        await h.dispose();
      },
    );

    testWidgets(
      'a long session keeps both floors: 12 h bring a trim each 30 min and a '
      'prune each 6 h, and the cap counts within a floor, not the session',
      (tester) async {
        final cache = _CountingCacheManager();
        final h = await _Harness.create(
          tester,
          prefs: _done,
          cacheManager: cache,
        );
        await h.startAndReady();
        await tester.pump(const Duration(seconds: 2));
        expect([h.httpCache.prunes, cache.trims], [1, 1]);
        await tester.pump(const Duration(hours: 12));
        expect([h.httpCache.prunes, cache.trims], [3, 25]);
        await h.dispose();
      },
    );

    testWidgets('a trim that removes nothing logs nothing', (tester) async {
      final cache = _CountingCacheManager();
      final h = await _Harness.create(
        tester,
        prefs: _done,
        cacheManager: cache,
      );
      await h.startAndReady();
      await tester.pump(const Duration(seconds: 2));
      expect(cache.trims, 1);
      expect(_logged('Artwork cache:'), isEmpty);
      await h.dispose();
    });

    testWidgets(
      'an abnormal exit is logged and kept with its trace and where the app stood',
      (tester) async {
        final h = await _Harness.create(
          tester,
          prefs: _done,
          exits: [
            ExitReason(
              kind: ExitReasonKind.nativeCrash,
              time: DateTime.utc(2026, 11, 4, 22),
              trace: '#00 pc 0004 libmpv.so\nAbort message: sid=made-up',
              pssKb: 81234,
            ),
            ExitReason(
              kind: ExitReasonKind.unclean,
              time: DateTime.utc(2026, 11, 4, 21),
            ),
          ],
        );
        await h.startAndReady();
        await tester.pump(const Duration(seconds: 2));
        expect(
          [
            for (final r in h.crashes.records)
              [r.time, r.kind, r.message, r.stack, r.context],
          ],
          [
            [
              DateTime.utc(2026, 11, 4, 22),
              CrashKind.exit,
              'nativeCrash: ',
              '#00 pc 0004 libmpv.so\nAbort message: sid=<redacted>',
              'foreground: true, pss: 81234 kB',
            ],
            [
              DateTime.utc(2026, 11, 4, 21),
              CrashKind.exit,
              'unclean: ',
              null,
              'foreground: true, pss: unknown',
            ],
          ],
        );
        final warnings = [
          for (final entry in appLogRing.snapshot())
            if (entry.level == LogLevel.warning &&
                entry.message.contains('ended abnormally'))
              entry.message,
        ];
        expect(warnings, hasLength(2));
        expect(h.crashNotices, 1, reason: 'one notice for all that ended');
        await h.dispose();
      },
    );

    for (final (name, exits, decision, told) in [
      (
        'a crash on the screen, behind an end that was none',
        [_exit(ExitReasonKind.other), _exit(ExitReasonKind.nativeCrash)],
        SafeStartDecision.normal,
        1,
      ),
      (
        'a crash while a download ran on',
        [_exit(ExitReasonKind.crash, onScreen: false)],
        SafeStartDecision.normal,
        0,
      ),
      (
        'an app that was simply closed',
        [_exit(ExitReasonKind.other)],
        SafeStartDecision.normal,
        0,
      ),
      (
        'a crash that ended in a safe start, which says so itself',
        [_exit(ExitReasonKind.nativeCrash)],
        const SafeStartDecision(skipExtensions: true, failedStarts: 2),
        0,
      ),
    ]) {
      testWidgets('somebody is told of a crash they saw: $name', (
        tester,
      ) async {
        final h = await _Harness.create(
          tester,
          prefs: _done,
          exits: exits,
          decision: decision,
        );
        await h.startAndReady();
        await tester.pump(const Duration(seconds: 2));
        expect(h.crashNotices, told);
        await h.dispose();
      });
    }

    testWidgets('the 20 s count runs only while the app is in the foreground', (
      tester,
    ) async {
      final h = await _Harness.create(tester, prefs: _done);
      await h.startAndReady();
      Future<void> busy(int halfSeconds) async {
        for (var t = 0; t < halfSeconds; t++) {
          h.scheduler.reportActivity();
          await tester.pump(const Duration(milliseconds: 500));
        }
      }

      await busy(30); // 15 s in the foreground
      walk(tester, [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ]);
      await tester.pump(const Duration(seconds: 30));
      walk(tester, [
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]);
      await busy(9); // 19.5 s in the foreground in all
      expect(h.safeStart.completions, 0);
      await busy(1);
      expect(h.safeStart.completions, 1);
      expect(h.timeline.order.last, StartupMarks.firstIdle);
      await h.dispose();
    });

    testWidgets(
      'the pausable disarms on pause and arms on resume, and the exit hook disarms without the start-up behind it',
      (tester) async {
        final h = await _Harness.create(tester, prefs: _done);
        await h.startAndReady();
        walk(tester, [
          AppLifecycleState.inactive,
          AppLifecycleState.hidden,
          AppLifecycleState.paused,
        ]);
        await tester.pump();
        expect([h.marker.disarms, h.marker.arms], [1, 0]);
        walk(tester, [
          AppLifecycleState.hidden,
          AppLifecycleState.inactive,
          AppLifecycleState.resumed,
        ]);
        await tester.pump();
        expect([h.marker.disarms, h.marker.arms], [1, 1]);
        // The start-up goes, the lifecycle stays: the hook holds no Ref.
        h.container
          ..invalidate(appStartupProvider)
          ..read(appStartupProvider);
        await tester.pump();
        final exit = tester.binding.handleRequestAppExit();
        await tester.pump();
        expect(await exit, AppExitResponse.exit);
        expect(h.marker.disarms, 2);
        expect(_logged('An exit hook failed'), isEmpty);
        await h.dispose();
      },
    );

    testWidgets(
      'disposing the start-up stops its listening: the network and the foreground forget no host after it',
      (tester) async {
        final cache = _CountingCacheManager();
        final h = await _Harness.create(
          tester,
          prefs: _done,
          cacheManager: cache,
        );
        await h.startAndReady();
        expect(h.network.listening, isTrue, reason: 'watched from the start');
        h.container
          ..invalidate(appStartupProvider)
          ..read(appStartupProvider);
        await tester.pump();
        expect(h.network.listening, isFalse);
        h.network.change();
        walk(tester, [
          AppLifecycleState.inactive,
          AppLifecycleState.hidden,
          AppLifecycleState.paused,
        ]);
        walk(tester, [
          AppLifecycleState.hidden,
          AppLifecycleState.inactive,
          AppLifecycleState.resumed,
        ]);
        await tester.pump(const Duration(seconds: 2));
        expect([cache.forgets, cache.trims, h.httpCache.prunes], [0, 0, 0]);
        await h.dispose();
      },
    );

    testWidgets(
      'the trim yields between its removals: activity before the second one holds it there until the next idle moment',
      (tester) async {
        final cache = _CountingCacheManager(removals: 3);
        final h = await _Harness.create(
          tester,
          prefs: _done,
          cacheManager: cache,
        );
        cache.beforeAsking = (removal) {
          if (removal == 1) h.scheduler.reportActivity(); // the user is back
        };
        await h.startAndReady();
        await tester.pump(const Duration(seconds: 2)); // first idle: it runs
        expect(cache.hookAnswers, [true], reason: 'waiting in yieldNow');
        await tester.pump(const Duration(seconds: 2)); // idle again
        expect(cache.hookAnswers, [true, true, true]);
        await h.dispose();
      },
    );

    testWidgets(
      'disposing the start-up in the middle of a trim makes its next answer false',
      (tester) async {
        final cache = _CountingCacheManager(removals: 3);
        final h = await _Harness.create(
          tester,
          prefs: _done,
          cacheManager: cache,
        );
        cache.beforeAsking = (removal) {
          if (removal == 1) h.scheduler.reportActivity();
        };
        await h.startAndReady();
        await tester.pump(const Duration(seconds: 2));
        expect(cache.hookAnswers, [true]);
        // The start-up goes: its trim task is cancelled while it waits.
        h.container
          ..invalidate(appStartupProvider)
          ..read(appStartupProvider);
        await tester.pump();
        expect(cache.hookAnswers, [true, false]);
        await h.dispose();
      },
    );

    testWidgets(
      "on a desktop the imported Stay on Top and Full screen mode take effect without a restart: the player's flag first, then the window",
      (tester) async {
        final messenger = tester.binding.defaultBinaryMessenger;
        final calls = <MethodCall>[];
        final flagAt = <String, bool>{};
        messenger.setMockMethodCallHandler(_windowManager, (call) async {
          calls.add(call);
          flagAt[call.method] = fullScreenModeActive.value;
          return null;
        });
        final h = await _Harness.create(
          tester,
          importer: _FakeImporter(
            writes: {'always_on_top': true, 'full_screen_mode': true},
          ),
        );
        // Set and reset in the body: the binding checks it before the
        // tear-downs run.
        debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
        try {
          await h.startAndReady();
          expect(fullScreenModeActive.value, isTrue);
          expect(calls, [
            isMethodCall('setAlwaysOnTop', arguments: {'isAlwaysOnTop': true}),
            isMethodCall('setFullScreen', arguments: {'isFullScreen': true}),
          ]);
          expect(
            flagAt['setAlwaysOnTop'],
            isTrue,
            reason: 'the flag is set before the window moves',
          );
        } finally {
          debugDefaultTargetPlatformOverride = null;
          fullScreenModeActive.value = false;
          messenger.setMockMethodCallHandler(_windowManager, null);
        }
        await h.dispose();
      },
    );

    testWidgets(
      'on a phone the import moves no window and leaves Full screen mode alone',
      (tester) async {
        final messenger = tester.binding.defaultBinaryMessenger;
        final calls = <MethodCall>[];
        messenger.setMockMethodCallHandler(_windowManager, (call) async {
          calls.add(call);
          return null;
        });
        try {
          final h = await _Harness.create(
            tester,
            importer: _FakeImporter(
              writes: {'always_on_top': true, 'full_screen_mode': true},
            ),
          );
          await h.startAndReady();
          expect([calls, fullScreenModeActive.value], [isEmpty, false]);
          await h.dispose();
        } finally {
          messenger.setMockMethodCallHandler(_windowManager, null);
        }
      },
    );

    testWidgets(
      'Skip this part puts into effect what the import wrote before it failed: the QoE switch and the TMDB key',
      (tester) async {
        final h = await _Harness.create(
          tester,
          importer: _FakeImporter(
            fail: true,
            writes: {'dev_qoe_log': true, 'tmdb_api_key': 'k'},
          ),
        );
        await h.start();
        expect(h.phases.last, isA<StartupMigrationFailed>());
        expect(
          [QoeLog.writeToAppLog, TmdbConfig.usingUserApiKey],
          [false, false],
        );
        await h.notifier.skipMigration();
        expect([QoeLog.writeToAppLog, TmdbConfig.apiKey], [true, 'k']);
        await h.dispose();
      },
    );

    testWidgets('two taps of Skip this part in one turn give up one step', (
      tester,
    ) async {
      final h = await _Harness.create(
        tester,
        importer: _FakeImporter(fail: true),
      );
      await h.start();
      unawaited(h.notifier.skipMigration());
      unawaited(h.notifier.skipMigration());
      await tester.pump();
      expect(h.importer.givenUp, [ImportStep.history]);
      expect([h.importer.runCalls, h.dataReadyReads], [2, 1]);
      expect(h.phases.last, isA<StartupReady>());
      await h.dispose();
    });

    testWidgets(
      'Retry, Skip and Retry in one turn run the import once more and skip nothing',
      (tester) async {
        final h = await _Harness.create(
          tester,
          importer: _FakeImporter(fail: true),
        );
        await h.start();
        h.importer.fail = false;
        unawaited(h.notifier.retryMigration());
        unawaited(h.notifier.skipMigration());
        unawaited(h.notifier.retryMigration());
        await tester.pump();
        expect(h.importer.runCalls, 2);
        expect(h.importer.givenUp, isEmpty);
        expect(h.phases.last, isA<StartupReady>());
        await h.dispose();
      },
    );

    testWidgets(
      'two taps of Retry on a storage failure read the data layer once more',
      (tester) async {
        final h = await _Harness.create(tester, prefs: _done);
        await h.start();
        h.dataReady.completeError(StateError('disk'));
        await tester.pump();
        h.resetDataReady();
        unawaited(h.notifier.retryStorage());
        unawaited(h.notifier.retryStorage());
        await tester.pump();
        expect(h.dataReadyReads, 2);
        h.dataReady.complete();
        await tester.pump();
        expect(h.phases.last, isA<StartupReady>());
        await h.dispose();
      },
    );

    testWidgets(
      'Retry, Skip and the storage Retry do nothing where no screen offers them',
      (tester) async {
        final h = await _Harness.create(tester, prefs: _done);
        await h.startAndReady();
        await h.notifier.retryMigration();
        await h.notifier.skipMigration();
        h.notifier.postponeMigration();
        await h.notifier.retryStorage();
        expect(h.importer.givenUp, isEmpty);
        expect(
          [h.importer.runCalls, h.importer.postponeCalls, h.dataReadyReads],
          [0, 0, 1],
        );
        expect(h.phases.single, isA<StartupReady>());
        await h.dispose();
      },
    );

    testWidgets(
      "a failed import and a failed skip are logged by the exception's own text, never by its cause",
      (tester) async {
        final h = await _Harness.create(
          tester,
          importer: _FakeImporter(fail: true),
        );
        await h.start();
        h.importer.giveUpError = const V2ImportException(
          null,
          'FileSystemException',
          'disk full at /data/user/0',
        );
        await h.notifier.skipMigration();
        String text(String prefix) {
          final entry = appLogRing.snapshot().singleWhere(
            (e) => e.message.startsWith(prefix),
          );
          return '${entry.message} ${entry.error} ${entry.stack}';
        }

        final failed = text('Start-up: the v2 import failed');
        expect(
          failed,
          contains(
            'V2ImportException: the history step failed (SqliteException)',
          ),
        );
        expect(failed, isNot(contains('row 7 holds a secret')));
        final skipped = text('Start-up: giving up a part of the v2 import');
        expect(
          skipped,
          contains(
            'V2ImportException: the import failed (FileSystemException)',
          ),
        );
        expect(skipped, isNot(contains('disk full')));
        await h.dispose();
      },
    );
  });

  group('the JS pool (plan 2D-13)', () {
    /// The JS pools the hub holds.
    List<JsPool> poolsIn(_Harness h) => [
      ...h.container.read(runtimeHubProvider).runtimes.whereType<JsPool>(),
    ];

    testWidgets(
      'once the first frame is up, start-up puts the JS pool in the runtime '
      'hub, and takes it out again at teardown',
      (tester) async {
        final h = await _Harness.create(tester, prefs: _done);
        unawaited(h.notifier.start());
        await tester.pump();
        expect(h.poolsBuilt, 0, reason: 'not before the first frame');
        h.firstFrame.complete();
        await tester.pump();
        h.dataReady.complete();
        await tester.pump();
        expect(h.poolsBuilt, 1);
        final pool = h.container.read(jsPoolProvider);
        expect(poolsIn(h), [same(pool)]);
        // The hub tells it what it tells every runtime: a pool with no slot
        // has nothing to free, and takes it in its stride.
        h.container
            .read(memoryPressureBusProvider)
            .emit(MemoryPressureLevel.critical);
        expect(pool.stats.workers, 0);
        // The start-up goes: the pool leaves the hub with it.
        h.container
          ..invalidate(appStartupProvider)
          ..read(appStartupProvider);
        await tester.pump();
        expect(poolsIn(h), isEmpty);
        await h.dispose();
      },
    );

    testWidgets("a pool built again takes the old one's place in the hub", (
      tester,
    ) async {
      final h = await _Harness.create(tester, prefs: _done);
      await h.startAndReady();
      final first = h.container.read(jsPoolProvider);
      h.container.invalidate(jsPoolProvider);
      await tester.pump();
      final second = h.container.read(jsPoolProvider);
      expect(identical(first, second), isFalse);
      expect(h.poolsBuilt, 2);
      expect(poolsIn(h), [same(second)]);
      await h.dispose();
    });

    testWidgets(
      'a pool that fails to be built again takes the old one, closed, out of '
      'the hub; the next one built joins it alone',
      (tester) async {
        var builds = 0;
        final h = await _Harness.create(
          tester,
          prefs: _done,
          jsPool: (ref) {
            builds++;
            if (builds == 2) throw StateError('no pool this time');
            return testJsPool(ref);
          },
        );
        await h.startAndReady();
        final first = h.container.read(jsPoolProvider);
        expect(poolsIn(h), [same(first)]);
        // Riverpod builds a provider that is listened to again at the next
        // turn of the event loop: a timer of no length.
        h.container.invalidate(jsPoolProvider);
        await tester.pump(Duration.zero);
        expect(builds, 2);
        expect(poolsIn(h), isEmpty, reason: 'the old pool is closed');
        expect(_logged('Start-up: the JS pool'), [
          'Start-up: the JS pool could not be built (StateError)',
        ]);
        h.container.invalidate(jsPoolProvider);
        await tester.pump(Duration.zero);
        expect(builds, 3);
        final third = h.container.read(jsPoolProvider);
        expect(poolsIn(h), [same(third)]);
        await h.dispose();
      },
    );

    testWidgets(
      'a launch that leaves extensions out (safe start) builds no pool, puts '
      'none in the hub, and sweeps nothing',
      (tester) async {
        final h = await _Harness.create(
          tester,
          prefs: _done,
          decision: const SafeStartDecision(
            skipExtensions: true,
            failedStarts: 2,
          ),
        );
        await h.startAndReady();
        // An idle moment: the housekeeping runs.
        await tester.pump(const Duration(seconds: 2));
        expect(h.httpCache.prunes, 1);
        expect(h.poolsBuilt, 0);
        expect(poolsIn(h), isEmpty);
        await h.dispose();
      },
    );

    testWidgets(
      "the pool's bytecode cache is swept at an idle moment, after the "
      'housekeeping: its cut writes and its stale scripts go, and the rest '
      'stays (Ruling 2D-38)',
      (tester) async {
        final dir = Directory.systemTemp.createTempSync('app_startup_js_');
        File file(String name) => File(p.join(dir.path, name));
        final stale = file('${'a' * 64}.qbc')..writeAsBytesSync(const [1]);
        stale.setLastModifiedSync(
          DateTime.now().subtract(const Duration(days: 31)),
        );
        final cut = file('${'b' * 64}.qbc.tmp')..writeAsBytesSync(const [1]);
        final fresh = file('${'c' * 64}.qbc')..writeAsBytesSync(const [1]);
        final h = await _Harness.create(
          tester,
          prefs: _done,
          jsCache: JsBytecodeCache(dir),
        );
        await h.startAndReady();
        expect(stale.existsSync(), isTrue, reason: 'not before an idle moment');
        await tester.pump(const Duration(seconds: 2));
        await settleRealIo(
          tester,
          () => !stale.existsSync() && !cut.existsSync(),
        );
        expect(fresh.existsSync(), isTrue);
        expect(h.httpCache.prunes, 1);
        await h.dispose();
        dir.deleteSync(recursive: true);
      },
    );

    testWidgets(
      'a pool that cannot be built is warned of by its type, and start-up goes '
      'on: the data layer is readied',
      (tester) async {
        final h = await _Harness.create(
          tester,
          prefs: _done,
          jsPool: (ref) => throw StateError('no pool at /secret/path'),
        );
        await h.startAndReady();
        expect(h.timeline[StartupMarks.database], isNotNull);
        expect(h.phases.last, isA<StartupReady>());
        expect(_logged('Start-up: the JS pool'), [
          'Start-up: the JS pool could not be built (StateError)',
        ]);
        expect(poolsIn(h), isEmpty);
        await h.dispose();
      },
    );
  });

  group('Stremio (plan 2G-7)', () {
    /// The Stremio runtimes the hub holds.
    List<StremioRuntime> runtimesIn(_Harness h) => [
      ...h.container
          .read(runtimeHubProvider)
          .runtimes
          .whereType<StremioRuntime>(),
    ];

    testWidgets(
      'once the first frame is up and the data layer is ready, start-up '
      'registers the installed add-ons and puts the runtime in the hub; at '
      'teardown it takes it back and stops following the rows',
      (tester) async {
        final rows = _StremioRows(urls: ['https://a.invalid/manifest.json']);
        final h = await _Harness.create(
          tester,
          prefs: _done,
          stremioRows: rows,
        );
        unawaited(h.notifier.start());
        await tester.pump();
        h.firstFrame.complete();
        await tester.pump();
        expect(h.stremioBuilds, 0, reason: 'not before the data layer');
        expect(rows.watching, 0);
        h.dataReady.complete();
        await tester.pump();
        final runtime = h.container.read(stremioRuntimeProvider);
        await settleRealIo(tester, () => runtime.addons.isNotEmpty);
        expect(runtime.addons.single.manifestUrl, rows.urls.single);
        expect(runtimesIn(h), [same(runtime)]);
        expect(h.stremioBuilds, 1);
        expect(rows.watching, 1);
        h.container
          ..invalidate(appStartupProvider)
          ..read(appStartupProvider);
        await tester.pump();
        expect(runtimesIn(h), isEmpty);
        expect(rows.watching, 0, reason: 'the join was disposed');
        expect(h.stremioHttp.requests, isEmpty);
        await h.dispose();
      },
    );

    testWidgets(
      'a start-up taken down before the data layer is ready joins nothing',
      (tester) async {
        final rows = _StremioRows();
        final h = await _Harness.create(
          tester,
          prefs: _done,
          stremioRows: rows,
        );
        await h.start();
        h.container
          ..invalidate(appStartupProvider)
          ..read(appStartupProvider);
        await tester.pump();
        h.dataReady.complete();
        await _letRealIoRun(tester);
        expect(h.stremioBuilds, 0);
        expect(rows.watching, 0);
        expect(h.container.read(stremioRuntimeProvider.exists), isFalse);
        expect(runtimesIn(h), isEmpty);
        await h.dispose();
      },
    );

    testWidgets(
      'a runtime built again takes the old one out of the hub, closed, and '
      'its join stops following the rows: the new one is joined alone',
      (tester) async {
        final rows = _StremioRows(urls: ['https://a.invalid/manifest.json']);
        final h = await _Harness.create(
          tester,
          prefs: _done,
          stremioRows: rows,
        );
        await h.startAndReady();
        final first = h.container.read(stremioRuntimeProvider);
        await settleRealIo(tester, () => first.addons.isNotEmpty);
        expect(rows.watching, 1);
        // Riverpod builds a provider that is listened to again at the next
        // turn of the event loop: a timer of no length.
        h.container.invalidate(stremioRuntimeProvider);
        await tester.pump(Duration.zero);
        final second = h.container.read(stremioRuntimeProvider);
        expect(identical(second, first), isFalse);
        await expectLater(
          first.fetchManifest('a.invalid', scope: CallScope()),
          throwsA(isA<ExtensionCancelled>()),
        );
        await settleRealIo(tester, () => second.addons.isNotEmpty);
        expect(runtimesIn(h), [same(second)]);
        expect(rows.watching, 1, reason: 'the old join was disposed');
        expect(h.stremioBuilds, 2);
        await h.dispose();
      },
    );

    // The final review's M6: a new runtime had no add-ons until its join's
    // first read landed, and a fan-out or a search started then found none.
    testWidgets(
      'a runtime built again starts with the add-ons the old one held, '
      'before its own join has read a row',
      (tester) async {
        final rows = _StremioRows(urls: ['https://a.invalid/manifest.json']);
        final h = await _Harness.create(
          tester,
          prefs: _done,
          stremioRows: rows,
        );
        await h.startAndReady();
        final first = h.container.read(stremioRuntimeProvider);
        await settleRealIo(tester, () => first.addons.isNotEmpty);
        rows.holding = true;
        h.container.invalidate(stremioRuntimeProvider);
        await tester.pump(Duration.zero);
        final second = h.container.read(stremioRuntimeProvider);
        expect(identical(second, first), isFalse);
        await settleRealIo(tester, () => rows.readsHeld > 0);
        expect(rows.readsHeld, 1, reason: "the new join's read waits");
        expect(second.addons.map((addon) => addon.manifestUrl), [
          'https://a.invalid/manifest.json',
        ]);
        expect(second.enabledAddons, isEmpty, reason: 'no listing, as before');
        expect(second.isRegistryReady, isTrue);
        rows.releaseReads();
        await h.dispose();
      },
    );

    // Task 4A-5's fix round: the first seconds of a start, when the device's
    // facts can still build the runtime again.
    testWidgets(
      'a runtime built again before the old one was told what is installed is '
      'not told that nobody is: it knows once its own join has read the rows',
      (tester) async {
        final rows = _StremioRows(urls: ['https://a.invalid/manifest.json'])
          ..holding = true;
        final h = await _Harness.create(
          tester,
          prefs: _done,
          stremioRows: rows,
        );
        await h.startAndReady();
        final first = h.container.read(stremioRuntimeProvider);
        await settleRealIo(tester, () => rows.readsHeld > 0);
        expect(first.isRegistryReady, isFalse);
        h.container.invalidate(stremioRuntimeProvider);
        await tester.pump(Duration.zero);
        final second = h.container.read(stremioRuntimeProvider);
        expect(identical(second, first), isFalse);
        await settleRealIo(tester, () => rows.readsHeld > 1);
        expect(first.isRegistryReady, isTrue, reason: 'it is closed');
        expect(second.isRegistryReady, isFalse);
        rows.releaseReads();
        await settleRealIo(tester, () => second.isRegistryReady);
        expect(second.addons, hasLength(1));
        await h.dispose();
      },
    );

    // Ruling 2G-32 (the 2G-7 re-review's probe): the join is attached before
    // the runtime goes in the hub, so one that cannot attach strands nothing.
    testWidgets(
      'a join that cannot attach leaves nothing in the hub, and start-up goes '
      'on',
      (tester) async {
        final rows = _ThrowingWatchRows();
        // The container reports a listener's error to the zone it was made
        // in: one of the test's, standing for the app's.
        final caught = <Object>[];
        final made = Completer<_Harness>();
        unawaited(
          runZonedGuarded(
            () async => made.complete(
              await _Harness.create(tester, prefs: _done, stremioRows: rows),
            ),
            (error, _) => caught.add(error),
          ),
        );
        final h = await made.future;
        await h.startAndReady();
        await tester.pump();
        expect(h.stremioBuilds, 1);
        expect(h.phases.last, isA<StartupReady>());
        expect(h.timeline[StartupMarks.database], isNotNull);
        expect(runtimesIn(h), isEmpty, reason: 'nothing stranded');
        expect(caught, [isA<StateError>()], reason: "the app's zone hears it");
        h.container
          ..invalidate(appStartupProvider)
          ..read(appStartupProvider);
        await tester.pump();
        expect(runtimesIn(h), isEmpty);
        await h.dispose();
      },
    );

    testWidgets(
      'a runtime that cannot be built is warned of by its error type alone, '
      'nothing is joined, and start-up goes on',
      (tester) async {
        final rows = _StremioRows(urls: ['https://a.invalid/manifest.json']);
        final h = await _Harness.create(
          tester,
          prefs: _done,
          stremioRows: rows,
          stremio: (ref) => throw StateError('no runtime at /secret/path'),
        );
        await h.startAndReady();
        expect(h.timeline[StartupMarks.database], isNotNull);
        expect(_logged('Start-up: the Stremio'), [
          'Start-up: the Stremio runtime could not be built (StateError)',
        ]);
        expect(runtimesIn(h), isEmpty);
        expect(rows.watching, 0);
        expect(
          appLogRing.snapshot().map((e) => e.message).join(),
          isNot(contains('secret')),
        );
        await h.dispose();
      },
    );

    testWidgets(
      'a launch that leaves extensions out (safe start) builds no Stremio '
      'runtime, follows no row, and puts none in the hub',
      (tester) async {
        final rows = _StremioRows(urls: ['https://a.invalid/manifest.json']);
        final h = await _Harness.create(
          tester,
          prefs: _done,
          stremioRows: rows,
          decision: const SafeStartDecision(
            skipExtensions: true,
            failedStarts: 2,
          ),
        );
        await h.startAndReady();
        await tester.pump(const Duration(seconds: 2));
        expect(h.stremioBuilds, 0);
        expect(rows.watching, 0);
        expect(runtimesIn(h), isEmpty);
        await h.dispose();
      },
    );
  });

  group('Nuvio (plan 2E-7)', () {
    /// The Nuvio runtimes the hub holds.
    List<NuvioRuntime> runtimesIn(_Harness h) => [
      ...h.container
          .read(runtimeHubProvider)
          .runtimes
          .whereType<NuvioRuntime>(),
    ];

    const url = 'https://n.invalid/manifest.json';
    const someScraper = ExtensionId(ExtensionSystem.nuvio, 'x/y');

    testWidgets(
      'once the first frame is up and the data layer is ready, start-up '
      'registers the repositories and puts the runtime in the hub; at '
      'teardown it takes it back and stops following the rows',
      (tester) async {
        final rows = _StremioRows(nuvioUrls: [url]);
        final h = await _Harness.create(
          tester,
          prefs: _done,
          stremioRows: rows,
        );
        unawaited(h.notifier.start());
        await tester.pump();
        h.firstFrame.complete();
        await tester.pump();
        expect(h.nuvioBuilds, 0, reason: 'not before the data layer');
        expect(rows.nuvioWatching, 0);
        h.dataReady.complete();
        await tester.pump();
        final runtime = h.container.read(nuvioRuntimeProvider);
        await settleRealIo(tester, () => runtime.scrapers.isNotEmpty);
        expect(runtime.scrapers.single.scraperId, 'n0');
        expect(runtimesIn(h), [same(runtime)]);
        expect(h.nuvioBuilds, 1);
        expect(rows.nuvioWatching, 1);
        h.container
          ..invalidate(appStartupProvider)
          ..read(appStartupProvider);
        await tester.pump();
        expect(runtimesIn(h), isEmpty);
        expect(rows.nuvioWatching, 0, reason: 'the join was disposed');
        expect(h.stremioHttp.requests, isEmpty);
        await h.dispose();
      },
    );

    testWidgets(
      'a start-up taken down before the data layer is ready joins nothing',
      (tester) async {
        final rows = _StremioRows(nuvioUrls: [url]);
        final h = await _Harness.create(
          tester,
          prefs: _done,
          stremioRows: rows,
        );
        await h.start();
        h.container
          ..invalidate(appStartupProvider)
          ..read(appStartupProvider);
        await tester.pump();
        h.dataReady.complete();
        await _letRealIoRun(tester);
        expect(h.nuvioBuilds, 0);
        expect(rows.nuvioWatching, 0);
        expect(h.container.read(nuvioRuntimeProvider.exists), isFalse);
        expect(runtimesIn(h), isEmpty);
        await h.dispose();
      },
    );

    testWidgets(
      'a runtime built again takes the old one out of the hub, closed, and '
      'its join stops following the rows: the new one is joined alone',
      (tester) async {
        final rows = _StremioRows(nuvioUrls: [url]);
        final h = await _Harness.create(
          tester,
          prefs: _done,
          stremioRows: rows,
        );
        await h.startAndReady();
        final first = h.container.read(nuvioRuntimeProvider);
        await settleRealIo(tester, () => first.scrapers.isNotEmpty);
        expect(rows.nuvioWatching, 1);
        // Riverpod builds a provider that is listened to again at the next
        // turn of the event loop: a timer of no length.
        h.container.invalidate(nuvioRuntimeProvider);
        await tester.pump(Duration.zero);
        final second = h.container.read(nuvioRuntimeProvider);
        expect(identical(second, first), isFalse);
        await expectLater(
          first.settingsOf(someScraper),
          throwsA(isA<ExtensionCancelled>()),
        );
        await settleRealIo(tester, () => second.scrapers.isNotEmpty);
        expect(runtimesIn(h), [same(second)]);
        expect(rows.nuvioWatching, 1, reason: 'the old join was disposed');
        expect(h.nuvioBuilds, 2);
        await h.dispose();
      },
    );

    testWidgets(
      'a runtime built again starts with the repositories the old one held, '
      'before its own join has read a row',
      (tester) async {
        final rows = _StremioRows(nuvioUrls: [url]);
        final h = await _Harness.create(
          tester,
          prefs: _done,
          stremioRows: rows,
          // The person switched n0 off: a choice row.
          pluginStore: _NuvioChoices({ExtensionIds.nuvio(url, 'n0'): false}),
        );
        await h.startAndReady();
        final first = h.container.read(nuvioRuntimeProvider);
        await settleRealIo(tester, () => first.scrapers.isNotEmpty);
        expect(
          first.activeScrapers,
          isEmpty,
          reason: 'the join set the choice',
        );
        rows.nuvioHolding = true;
        h.container.invalidate(nuvioRuntimeProvider);
        await tester.pump(Duration.zero);
        final second = h.container.read(nuvioRuntimeProvider);
        expect(identical(second, first), isFalse);
        await settleRealIo(tester, () => rows.nuvioReadsHeld > 0);
        expect(rows.nuvioReadsHeld, 1, reason: "the new join's read waits");
        expect(second.scrapers.map((scraper) => scraper.scraperId), ['n0']);
        expect(
          second.activeScrapers,
          isEmpty,
          reason: "the old runtime's choices are handed on too",
        );
        expect(second.isRegistryReady, isTrue);
        rows.releaseNuvioReads();
        await h.dispose();
      },
    );

    // Task 4A-5's fix round, as for Stremio's above.
    testWidgets(
      'a runtime built again when the old one was told the choices alone is '
      'handed those alone: it knows what is installed once its own join has '
      'read the rows',
      (tester) async {
        final rows = _StremioRows(nuvioUrls: [url])..nuvioHolding = true;
        final h = await _Harness.create(
          tester,
          prefs: _done,
          stremioRows: rows,
          // The person switched n0 off: a choice row only the first join
          // reads.
          pluginStore: _NuvioChoices({ExtensionIds.nuvio(url, 'n0'): false}),
        );
        await h.startAndReady();
        final first = h.container.read(nuvioRuntimeProvider);
        await settleRealIo(
          tester,
          () => rows.nuvioReadsHeld > 0 && first.choices.isNotEmpty,
        );
        expect(first.isRegistryReady, isFalse);
        h.container.invalidate(nuvioRuntimeProvider);
        await tester.pump(Duration.zero);
        final second = h.container.read(nuvioRuntimeProvider);
        expect(identical(second, first), isFalse);
        await settleRealIo(tester, () => rows.nuvioReadsHeld > 1);
        expect(second.choices, first.choices);
        expect(second.isRegistryReady, isFalse);
        rows.releaseNuvioReads();
        await settleRealIo(tester, () => second.isRegistryReady);
        expect(second.scrapers.map((scraper) => scraper.scraperId), ['n0']);
        expect(second.activeScrapers, isEmpty);
        await h.dispose();
      },
    );

    // The 2E-7 review's SL2: what is handed on is what the old runtime holds,
    // not what its join last read, so a runtime built twice before the second
    // join has read a row still has the scrapers, each switched as it was.
    testWidgets(
      'a runtime built again twice before the second join has read a row '
      'starts with the repositories and choices the second one was handed',
      (tester) async {
        final rows = _StremioRows(nuvioUrls: [url]);
        final h = await _Harness.create(
          tester,
          prefs: _done,
          stremioRows: rows,
          // The person switched n0 off: a choice row only the first join
          // reads.
          pluginStore: _NuvioChoices({ExtensionIds.nuvio(url, 'n0'): false}),
        );
        await h.startAndReady();
        final first = h.container.read(nuvioRuntimeProvider);
        await settleRealIo(tester, () => first.scrapers.isNotEmpty);
        expect(first.activeScrapers, isEmpty);
        rows.nuvioHolding = true;
        h.container.invalidate(nuvioRuntimeProvider);
        await tester.pump(Duration.zero);
        final second = h.container.read(nuvioRuntimeProvider);
        await settleRealIo(tester, () => rows.nuvioReadsHeld > 0);
        h.container.invalidate(nuvioRuntimeProvider);
        await tester.pump(Duration.zero);
        final third = h.container.read(nuvioRuntimeProvider);
        expect(identical(third, second), isFalse);
        await settleRealIo(tester, () => rows.nuvioReadsHeld > 1);
        expect(
          rows.nuvioReadsHeld,
          2,
          reason: "neither new join's read landed",
        );
        expect(third.scrapers.map((scraper) => scraper.scraperId), ['n0']);
        expect(third.activeScrapers, isEmpty, reason: 'n0 is still off');
        expect(runtimesIn(h), [same(third)]);
        expect(rows.nuvioWatching, 1, reason: "the second's join was disposed");
        rows.releaseNuvioReads();
        await h.dispose();
      },
    );

    // The 2E-7 review's M1: a failed read of the choices leaves the runtime
    // the choices it has, and those are what is handed on.
    testWidgets(
      "after a failed read of the choices, a runtime built again keeps the "
      "person's choices",
      (tester) async {
        final rows = _StremioRows(nuvioUrls: [url]);
        final h = await _Harness.create(
          tester,
          prefs: _done,
          stremioRows: rows,
          // The person switched n0 off; the read after it fails.
          pluginStore: _NuvioChoices({
            ExtensionIds.nuvio(url, 'n0'): false,
          }, thenFail: true),
        );
        await h.startAndReady();
        final first = h.container.read(nuvioRuntimeProvider);
        await settleRealIo(tester, () => first.scrapers.isNotEmpty);
        await settleRealIo(
          tester,
          () => _logged('Nuvio choices could not be read').isNotEmpty,
        );
        expect(_logged('Nuvio choices'), [
          'Nuvio choices could not be read (StateError)',
        ]);
        expect(first.activeScrapers, isEmpty, reason: 'it keeps the choice');
        rows.nuvioHolding = true;
        h.container.invalidate(nuvioRuntimeProvider);
        await tester.pump(Duration.zero);
        final second = h.container.read(nuvioRuntimeProvider);
        await settleRealIo(tester, () => rows.nuvioReadsHeld > 0);
        expect(second.scrapers.map((scraper) => scraper.scraperId), ['n0']);
        expect(
          second.activeScrapers,
          isEmpty,
          reason: 'the choice the old runtime held, not its manifest default',
        );
        rows.releaseNuvioReads();
        await h.dispose();
      },
    );

    // The 2E-7 review's SL3, which 2G-7's residual mutant (only leave()
    // dropped from onError) failed: the old runtime, closed by the failed
    // build, leaves the hub, and its join stops following the rows.
    testWidgets(
      'a runtime that cannot be built again leaves the hub empty and the old '
      'join disposed, and the next good build is joined alone',
      (tester) async {
        final rows = _StremioRows(nuvioUrls: [url]);
        final http = FakeExtensionHttp();
        var builds = 0;
        final h = await _Harness.create(
          tester,
          prefs: _done,
          stremioRows: rows,
          nuvio: (ref) {
            if (++builds == 2) throw StateError('the second build fails');
            return testNuvioRuntime(ref, http: http);
          },
        );
        await h.startAndReady();
        final first = h.container.read(nuvioRuntimeProvider);
        await settleRealIo(tester, () => first.scrapers.isNotEmpty);
        expect(rows.nuvioWatching, 1);
        h.container.invalidate(nuvioRuntimeProvider);
        await tester.pump(Duration.zero);
        await tester.pump(Duration.zero);
        expect(builds, 2);
        expect(runtimesIn(h), isEmpty, reason: 'the closed runtime left');
        expect(rows.nuvioWatching, 0, reason: 'its join was disposed');
        expect(_logged('Start-up: the Nuvio'), [
          'Start-up: the Nuvio runtime could not be built (StateError)',
        ]);
        h.container.invalidate(nuvioRuntimeProvider);
        await tester.pump(Duration.zero);
        await tester.pump(Duration.zero);
        final third = h.container.read(nuvioRuntimeProvider);
        expect(builds, 3);
        await settleRealIo(tester, () => third.scrapers.isNotEmpty);
        expect(runtimesIn(h), [same(third)]);
        expect(rows.nuvioWatching, 1);
        await h.dispose();
      },
    );

    // The join is attached before the runtime goes in the hub, so one that
    // cannot attach strands nothing (as Stremio's, Ruling 2G-32).
    testWidgets(
      'a join that cannot attach leaves nothing in the hub, and start-up goes '
      'on',
      (tester) async {
        final rows = _ThrowingWatchRows(nuvio: true);
        // The container reports a listener's error to the zone it was made
        // in: one of the test's, standing for the app's.
        final caught = <Object>[];
        final made = Completer<_Harness>();
        unawaited(
          runZonedGuarded(
            () async => made.complete(
              await _Harness.create(tester, prefs: _done, stremioRows: rows),
            ),
            (error, _) => caught.add(error),
          ),
        );
        final h = await made.future;
        await h.startAndReady();
        await tester.pump();
        expect(h.nuvioBuilds, 1);
        expect(h.phases.last, isA<StartupReady>());
        expect(h.timeline[StartupMarks.database], isNotNull);
        expect(runtimesIn(h), isEmpty, reason: 'nothing stranded');
        expect(caught, [isA<StateError>()], reason: "the app's zone hears it");
        h.container
          ..invalidate(appStartupProvider)
          ..read(appStartupProvider);
        await tester.pump();
        expect(runtimesIn(h), isEmpty);
        await h.dispose();
      },
    );

    testWidgets(
      'a runtime that cannot be built is warned of by its error type alone, '
      'nothing is joined, and start-up goes on',
      (tester) async {
        final rows = _StremioRows(nuvioUrls: [url]);
        final h = await _Harness.create(
          tester,
          prefs: _done,
          stremioRows: rows,
          nuvio: (ref) => throw StateError('no runtime at /secret/path'),
        );
        await h.startAndReady();
        expect(h.timeline[StartupMarks.database], isNotNull);
        expect(_logged('Start-up: the Nuvio'), [
          'Start-up: the Nuvio runtime could not be built (StateError)',
        ]);
        expect(runtimesIn(h), isEmpty);
        expect(rows.nuvioWatching, 0);
        expect(
          appLogRing.snapshot().map((e) => e.message).join(),
          isNot(contains('secret')),
        );
        await h.dispose();
      },
    );

    testWidgets(
      'a launch that leaves extensions out (safe start) builds no Nuvio '
      'runtime, follows no row, and puts none in the hub',
      (tester) async {
        final rows = _StremioRows(nuvioUrls: [url]);
        final h = await _Harness.create(
          tester,
          prefs: _done,
          stremioRows: rows,
          decision: const SafeStartDecision(
            skipExtensions: true,
            failedStarts: 2,
          ),
        );
        await h.startAndReady();
        await tester.pump(const Duration(seconds: 2));
        expect(h.nuvioBuilds, 0);
        expect(rows.nuvioWatching, 0);
        expect(runtimesIn(h), isEmpty);
        await h.dispose();
      },
    );
  });

  // Task 4A-5's fix round: the whole way, from the rows to a list of links.
  testWidgets(
    'a list of links that is opened before the rows are read waits for them, '
    'and says that nobody is on as soon as they are: no time goes by',
    (tester) async {
      final rows = _StremioRows()
        ..holding = true
        ..nuvioHolding = true;
      final h = await _Harness.create(tester, prefs: _done, stremioRows: rows);
      await h.startAndReady();
      final scope = CallScope();
      final links = LinkGatherer(
        calls: h.container.read(sourcesCallsProvider),
        stremio: const StremioStreamRequest(type: 'movie', contentId: 'tt1'),
        nuvio: const NuvioStreamRequest(tmdbId: '5', mediaType: 'movie'),
        scope: scope,
        onChange: () {},
      );
      await settleRealIo(
        tester,
        () => rows.readsHeld > 0 && rows.nuvioReadsHeld > 0,
      );
      expect(links.snapshot.gaps, isEmpty);
      expect(links.snapshot.isGathering, isTrue);

      final released = tester.binding.clock.now();
      rows
        ..releaseReads()
        ..releaseNuvioReads();
      await settleRealIo(tester, () => !links.snapshot.isGathering);
      expect(links.snapshot.gaps, {
        ExtensionSystem.stremio: LinkGap.noneOn,
        ExtensionSystem.nuvio: LinkGap.noneOn,
      });
      expect(
        tester.binding.clock.now().difference(released),
        lessThan(LinkGatherer.startLimit),
      );
      scope.cancel();
      await h.dispose();
    },
  );

  group('SkyStream (plan 2H-5)', () {
    /// Whether [runtime] has `com.sky`, the SkyStream plugin of
    /// `_cloudStreamStore`, registered.
    bool hasSky(SkyStreamRuntime runtime) =>
        runtime.provider(SkyStreamRuntime.baseNamespaceOf('com.sky')) != null;

    testWidgets(
      'SkyStream joins after the data layer, and never under safe start',
      (tester) async {
        final store = await _cloudStreamStore(tester);
        final h = await _Harness.create(
          tester,
          prefs: _done,
          pluginStore: store,
        );
        unawaited(h.notifier.start());
        await tester.pump();
        h.firstFrame.complete();
        await tester.pump();
        expect(h.skyStreamBuilds, 0, reason: 'not before the data layer');
        expect(store.skyStreamWatching, 0);
        expect(store.skyStreamReads, 0);
        h.dataReady.complete();
        await tester.pump();
        final runtime = h.container.read(skyStreamRuntimeProvider);
        await settleRealIo(
          tester,
          () => hasSky(runtime) && store.bulkReads == 1,
        );
        expect(h.skyStreamBuilds, 1);
        expect(store.skyStreamWatching, 1);
        expect(store.skyStreamReads, 1, reason: "apart from CloudStream's");
        // Start-up goes: its join lets go of what it registered.
        h.container
          ..invalidate(appStartupProvider)
          ..read(appStartupProvider);
        await tester.pump();
        expect(hasSky(runtime), isFalse);
        expect(store.skyStreamWatching, 0, reason: 'the join was disposed');
        await h.dispose();

        final skipped = await _cloudStreamStore(tester);
        final safe = await _Harness.create(
          tester,
          prefs: _done,
          pluginStore: skipped,
          decision: const SafeStartDecision(
            skipExtensions: true,
            failedStarts: 2,
          ),
        );
        await safe.startAndReady();
        await tester.pump(const Duration(seconds: 2));
        expect(safe.httpCache.prunes, 1, reason: 'an idle moment came');
        expect(safe.skyStreamBuilds, 0);
        expect(skipped.skyStreamWatching, 0);
        expect(skipped.skyStreamReads, 0);
        expect(safe.container.read(skyStreamRuntimeProvider.exists), isFalse);
        await safe.dispose();
      },
    );

    testWidgets(
      'a start-up taken down before the data layer is ready joins nothing',
      (tester) async {
        final store = await _cloudStreamStore(tester);
        final h = await _Harness.create(
          tester,
          prefs: _done,
          pluginStore: store,
        );
        await h.start();
        h.container
          ..invalidate(appStartupProvider)
          ..read(appStartupProvider);
        await tester.pump();
        h.dataReady.complete();
        await _letRealIoRun(tester);
        expect(h.skyStreamBuilds, 0);
        expect(store.skyStreamWatching, 0);
        expect(store.skyStreamReads, 0);
        expect(h.container.read(skyStreamRuntimeProvider.exists), isFalse);
        await h.dispose();
      },
    );

    testWidgets(
      'a runtime built again gets a join of its own, which registers the '
      "installed plugins on it; the old one's is disposed",
      (tester) async {
        final store = await _cloudStreamStore(tester);
        final h = await _Harness.create(
          tester,
          prefs: _done,
          pluginStore: store,
        );
        await h.startAndReady();
        final first = h.container.read(skyStreamRuntimeProvider);
        await settleRealIo(tester, () => hasSky(first));
        expect(store.skyStreamWatching, 1);
        // Riverpod builds a provider that is listened to again at the next
        // turn of the event loop: a timer of no length.
        h.container.invalidate(skyStreamRuntimeProvider);
        await tester.pump(Duration.zero);
        final second = h.container.read(skyStreamRuntimeProvider);
        expect(identical(second, first), isFalse);
        await expectLater(
          first.providersOf('com.sky'),
          throwsA(isA<ExtensionCancelled>()),
          reason: 'closed as its provider was built again',
        );
        await settleRealIo(tester, () => hasSky(second));
        expect(store.skyStreamReads, 2);
        expect(store.skyStreamWatching, 1, reason: 'the old join was disposed');
        expect(h.skyStreamBuilds, 2);
        await h.dispose();
      },
    );

    testWidgets(
      'a runtime that cannot be built is warned of by its error type alone, '
      'nothing is joined, and start-up goes on',
      (tester) async {
        final store = await _cloudStreamStore(tester);
        final h = await _Harness.create(
          tester,
          prefs: _done,
          pluginStore: store,
          skyStream: (ref) => throw StateError('no runtime at /secret/path'),
        );
        await h.startAndReady();
        expect(h.timeline[StartupMarks.database], isNotNull);
        expect(h.phases.last, isA<StartupReady>());
        expect(_logged('Start-up: the SkyStream'), [
          'Start-up: the SkyStream runtime could not be built (StateError)',
        ]);
        expect(store.skyStreamWatching, 0);
        expect(store.skyStreamReads, 0);
        expect(
          appLogRing.snapshot().map((e) => e.message).join(),
          isNot(contains('secret')),
        );
        await h.dispose();
      },
    );

    // Plan 2J (Task 2J-5; Ruling 2J-23, M10; Ruling 2J-25, C-M6): the join
    // keeps its load rows in the app's failure store.
    testWidgets(
      "the join's load rows go to the app's failure store: a row whose "
      'details cannot be read gets one, and one it wrote in an earlier run '
      'goes once its plugin registers',
      (tester) async {
        const sky = ExtensionId(ExtensionSystem.skystream, 'com.sky');
        const broken = ExtensionId(ExtensionSystem.skystream, 'com.broken');
        final store = await _cloudStreamStore(tester);
        await tester.runAsync(
          () =>
              store.setInstalled(broken, version: '1', detailsJson: 'not json'),
        );
        final h = await _Harness.create(
          tester,
          prefs: _done,
          pluginStore: store,
        );
        // An earlier run's row for com.sky, in the join's words.
        h.failures.rows[(sky, 'load')] = 'its details could not be read';
        await h.startAndReady();
        final runtime = h.container.read(skyStreamRuntimeProvider);
        await settleRealIo(
          tester,
          () =>
              hasSky(runtime) &&
              h.failures.rows.length == 1 &&
              h.failures.rows.containsKey((broken, 'load')),
        );
        expect(h.failures.rows, {
          (broken, 'load'):
              'unexpected: [badDownload] its details could not be read',
        });
        await h.dispose();
      },
    );

    // Ruling 2J-40, the review's M5: start-up hands a runtime's new join the
    // old join's detaching.
    testWidgets(
      'a runtime built again joins after the old join is detached: a load '
      "row the old join was writing lands before the new join reads, which "
      'clears it once the plugin registers',
      (tester) async {
        const broken = ExtensionId(ExtensionSystem.skystream, 'com.broken');
        final store = await _cloudStreamStore(tester);
        await tester.runAsync(
          () =>
              store.setInstalled(broken, version: '1', detailsJson: 'not json'),
        );
        final h = await _Harness.create(
          tester,
          prefs: _done,
          pluginStore: store,
        );
        h.failures.holdRecords = Completer<void>();
        await h.startAndReady();
        final first = h.container.read(skyStreamRuntimeProvider);
        await settleRealIo(
          tester,
          () => hasSky(first) && h.failures.recordsWaiting == 1,
        );
        // The row is fixed, and the runtime built again with the old join's
        // write held: the new join reads the row at its first read, and
        // registers it.
        await tester.runAsync(
          () => store.setInstalled(
            broken,
            version: '2',
            detailsJson: '{"packageName":"com.broken"}',
          ),
        );
        h.container.invalidate(skyStreamRuntimeProvider);
        await tester.pump(Duration.zero);
        final second = h.container.read(skyStreamRuntimeProvider);
        await settleRealIo(
          tester,
          () =>
              second.provider(SkyStreamRuntime.baseNamespaceOf('com.broken')) !=
              null,
        );
        await _letRealIoRun(tester);
        expect(h.failures.rows, isEmpty, reason: 'the write is still held');
        h.failures.holdRecords!.complete();
        h.failures.holdRecords = null;
        await settleRealIo(
          tester,
          () =>
              h.failures.rows.isEmpty &&
              h.failures.clears.contains((broken, 'load')),
        );
        await h.dispose();
      },
    );
  });

  group('CloudStream (plan 2F-8)', () {
    /// The CloudStream runtimes the hub holds.
    List<CloudStreamRuntime> runtimesIn(_Harness h) => [
      ...h.container
          .read(runtimeHubProvider)
          .runtimes
          .whereType<CloudStreamRuntime>(),
    ];

    testWidgets(
      'once the first frame is up and the data layer is ready, start-up '
      'registers every installed CloudStream plugin, loading none, and puts '
      'the runtime in the hub; at teardown it takes both back',
      (tester) async {
        final store = await _cloudStreamStore(
          tester,
          installed: [('Beta', '2', null), ('Alpha', '7', true)],
          unreadable: true,
        );
        var starts = 0;
        final h = await _Harness.create(
          tester,
          prefs: _done,
          pluginStore: store,
          cloudStream: (ref) => testCloudStreamRuntime(
            ref,
            startEngine: () {
              starts++;
              throw StateError('no engine in this test');
            },
          ),
        );
        unawaited(h.notifier.start());
        await tester.pump();
        h.firstFrame.complete();
        await tester.pump();
        expect(h.cloudStreamBuilds, 0, reason: 'not before the data layer');
        expect(store.bulkReads, 0);
        h.dataReady.complete();
        await tester.pump();
        final runtime = h.container.read(cloudStreamRuntimeProvider);
        await settleRealIo(tester, () => runtime.sources.length == 2);
        expect(store.bulkReads, 1, reason: 'one query for them all');
        expect(
          [for (final source in runtime.sources) source.id],
          [_csId('Alpha'), _csId('Beta')],
        );
        final alpha = runtime.sources.first;
        expect(
          [alpha.version, alpha.hasSettings, alpha.filePath],
          ['7', true, '$_cloudStreamRoot/plugins/a1b2c3d4e5/Alpha.cs3'],
        );
        expect(starts, 0, reason: 'a plugin loads on its first call');
        expect(runtimesIn(h), [same(runtime)]);
        expect(h.cloudStreamBuilds, 1);
        expect(_logged('CloudStream plugin'), hasLength(1));
        expect(_logged('Start-up: 2 installed CloudStream plugins'), [
          'Start-up: 2 installed CloudStream plugins registered',
        ]);
        // The start-up goes: the runtime leaves the hub, and its plugins it.
        h.container
          ..invalidate(appStartupProvider)
          ..read(appStartupProvider);
        await tester.pump();
        expect(runtimesIn(h), isEmpty);
        expect(runtime.sources, isEmpty);
        await h.dispose();
      },
    );

    // The join is attached before the runtime goes in the hub, so one that
    // cannot attach strands nothing, as Stremio's and Nuvio's (Ruling 2G-32,
    // the final review's M9).
    testWidgets(
      'a join that cannot attach leaves nothing in the hub, and start-up goes '
      'on',
      (tester) async {
        CloudStreamJoin.debugOnAttach = (_) =>
            throw StateError('the join could not attach');
        addTearDown(() => CloudStreamJoin.debugOnAttach = null);
        // The container reports a listener's error to the zone it was made
        // in: one of the test's, standing for the app's.
        final caught = <Object>[];
        final made = Completer<_Harness>();
        unawaited(
          runZonedGuarded(
            () async => made.complete(
              await _Harness.create(
                tester,
                prefs: _done,
                pluginStore: await _cloudStreamStore(tester),
              ),
            ),
            (error, _) => caught.add(error),
          ),
        );
        final h = await made.future;
        await h.startAndReady();
        await tester.pump();
        expect(h.cloudStreamBuilds, 1);
        expect(h.phases.last, isA<StartupReady>());
        expect(runtimesIn(h), isEmpty, reason: 'nothing stranded');
        expect(caught, [isA<StateError>()], reason: "the app's zone hears it");
        h.container
          ..invalidate(appStartupProvider)
          ..read(appStartupProvider);
        await tester.pump();
        expect(runtimesIn(h), isEmpty);
        await h.dispose();
      },
    );

    testWidgets(
      'on an importing launch, the plugins its import wrote are registered '
      'once the import is done, never the none there were before',
      (tester) async {
        final store = await _cloudStreamStore(tester);
        final h = await _Harness.create(
          tester,
          pluginStore: store,
          importer: _InstallingImporter(() => _install(store, 'Alpha')),
        );
        await h.start();
        await settleRealIo(tester, () => h.phases.last is StartupReady);
        expect(store.bulkReads, 0, reason: 'the data layer is not ready');
        expect(h.cloudStreamBuilds, 0);
        h.dataReady.complete();
        await tester.pump();
        final runtime = h.container.read(cloudStreamRuntimeProvider);
        await settleRealIo(tester, () => runtime.sources.isNotEmpty);
        expect(runtime.sources.single.id, _csId('Alpha'));
        expect(store.bulkReads, 1);
        await h.dispose();
      },
    );

    testWidgets(
      'a start-up taken down before the data layer is ready stops waiting, '
      'and joins nothing: no version or plugin is read, no runtime is built '
      'or listened to, even once the data layer is ready (review M5)',
      (tester) async {
        final store = await _cloudStreamStore(
          tester,
          installed: [('Alpha', '1', null)],
        );
        final h = await _Harness.create(
          tester,
          prefs: _done,
          pluginStore: store,
        );
        await h.start();
        h.container
          ..invalidate(appStartupProvider)
          ..read(appStartupProvider);
        await tester.pump();
        h.dataReady.complete();
        await _letRealIoRun(tester);
        expect(h.versionBuilds, 0, reason: 'the join stopped at its wait');
        expect(store.bulkReads, 0);
        expect(h.cloudStreamBuilds, 0);
        expect(
          h.container.read(cloudStreamRuntimeProvider.exists),
          isFalse,
          reason: 'nothing listens to it',
        );
        expect(runtimesIn(h), isEmpty);
        await h.dispose();
      },
    );

    testWidgets(
      'a launch that leaves extensions out (safe start) builds no CloudStream '
      'runtime, reads no plugin, and puts none in the hub',
      (tester) async {
        final store = await _cloudStreamStore(
          tester,
          installed: [('Alpha', '1', null)],
        );
        final h = await _Harness.create(
          tester,
          prefs: _done,
          pluginStore: store,
          decision: const SafeStartDecision(
            skipExtensions: true,
            failedStarts: 2,
          ),
        );
        await h.startAndReady();
        // An idle moment: the housekeeping runs.
        await tester.pump(const Duration(seconds: 2));
        expect(h.httpCache.prunes, 1);
        expect(h.cloudStreamBuilds, 0);
        expect(store.bulkReads, 0);
        expect(runtimesIn(h), isEmpty);
        expect(
          h.container.read(cloudStreamPagesProvider.exists),
          isFalse,
          reason: 'and no pages (plan 2F-11)',
        );
        await h.dispose();
      },
    );

    testWidgets(
      "a load whose settings screen is not what its row says writes it to the "
      "row's details once, under the same version, and registers the plugin "
      'again with it, still loaded; a load that agrees writes nothing',
      (tester) async {
        final store = await _cloudStreamStore(
          tester,
          installed: [('Alpha', '3', null), ('Beta', '1', false)],
        );
        final engine = FakeCs3Engine();
        addTearDown(engine.close);
        const alphaPath = '$_cloudStreamRoot/plugins/a1b2c3d4e5/Alpha.cs3';
        engine.hasSettings[alphaPath] = true;
        final h = await _Harness.create(
          tester,
          prefs: _done,
          pluginStore: store,
          cloudStream: (ref) => testCloudStreamRuntime(
            ref,
            startEngine: () =>
                Cs3Client.start(dataDir: '$_cloudStreamRoot/engine'),
          ),
        );
        await h.startAndReady();
        final runtime = h.container.read(cloudStreamRuntimeProvider);
        await settleRealIo(tester, () => runtime.sources.length == 2);
        await tester.runAsync(() => runtime.load(_csId('Alpha')));
        await settleRealIo(tester, () => store.settings.isNotEmpty);
        // One update of the row installed at that version (Ruling 2F-60).
        expect(store.settings.single, (_csId('Alpha'), '3', true, true));
        final row = (await tester.runAsync(
          () async => (
            await store.get(_csId('Alpha')),
            await store.details(_csId('Alpha')),
          ),
        ))!;
        expect(row.$1!.installedVersion, '3');
        final written = jsonDecode(row.$2!) as Map<String, dynamic>;
        expect(written['hasSettings'], isTrue);
        expect(
          written..remove('hasSettings'),
          jsonDecode(_detailsOf('Alpha', '3', null)),
          reason: 'the rest of the details kept',
        );
        final alpha = runtime.sources.firstWhere(
          (source) => source.id == _csId('Alpha'),
        );
        expect(alpha.hasSettings, isTrue);
        // Still loaded: no second load, and no unload.
        await tester.runAsync(() => runtime.load(_csId('Alpha')));
        expect(engine.loads, [alphaPath]);
        // Its next load tells the same: nothing more is written.
        await tester.runAsync(() => runtime.reloadAfresh(_csId('Alpha')));
        await tester.runAsync(() => runtime.load(_csId('Beta')));
        await _letRealIoRun(tester);
        expect(store.settings, hasLength(1), reason: 'once a change');
        expect(store.installs, isEmpty, reason: 'never an install');
        expect(engine.unloads, isEmpty);
        // Its engine's client is closed in real time: the client waits for
        // its worker to exit, which fake time can't see.
        await tester.runAsync(runtime.close);
        await h.dispose();
      },
    );

    testWidgets(
      'a load whose row was installed at another version, or uninstalled, '
      'before its write-back writes nothing there: the row stays as it was; '
      'the join, once it hears the change, registers the new version and '
      'lets the uninstalled plugin go, and writes nothing either (review M2, '
      'restated for a join that follows rows, plan 2H-7)',
      (tester) async {
        final store = await _cloudStreamStore(
          tester,
          installed: [('Alpha', '3', null), ('Beta', '1', null)],
        );
        final engine = FakeCs3Engine();
        addTearDown(engine.close);
        engine.hasSettings
          ..['$_cloudStreamRoot/plugins/a1b2c3d4e5/Alpha.cs3'] = true
          ..['$_cloudStreamRoot/plugins/a1b2c3d4e5/Beta.cs3'] = true;
        final h = await _Harness.create(
          tester,
          prefs: _done,
          pluginStore: store,
          cloudStream: (ref) => testCloudStreamRuntime(
            ref,
            startEngine: () =>
                Cs3Client.start(dataDir: '$_cloudStreamRoot/engine'),
          ),
        );
        await h.startAndReady();
        final runtime = h.container.read(cloudStreamRuntimeProvider);
        await settleRealIo(tester, () => runtime.sources.length == 2);
        // What 2H's update and uninstall do while the plugins load.
        final updated = _detailsOf('Alpha', '4', null);
        await tester.runAsync(() async {
          await store.setInstalled(
            _csId('Alpha'),
            version: '4',
            detailsJson: updated,
          );
          await store.setUninstalled(_csId('Beta'));
        });
        await tester.runAsync(() => runtime.load(_csId('Alpha')));
        await tester.runAsync(() => runtime.load(_csId('Beta')));
        // Both write-backs have run to their answer, in the store's queue
        // (re-review N2): neither found a row installed at its version.
        await settleRealIo(tester, () => store.settings.length == 2);
        expect(
          store.settings,
          unorderedEquals([
            (_csId('Alpha'), '3', true, false),
            (_csId('Beta'), '1', true, false),
          ]),
        );
        final rows = (await tester.runAsync(
          () async => [
            await store.get(_csId('Alpha')),
            await store.details(_csId('Alpha')),
            await store.get(_csId('Beta')),
            await store.details(_csId('Beta')),
          ],
        ))!;
        final alpha = rows[0]! as ExtensionPluginRecord;
        final beta = rows[2]! as ExtensionPluginRecord;
        expect(alpha.installedVersion, '4');
        expect(rows[1], updated, reason: "the update's details, untouched");
        expect(beta.installed, isFalse, reason: 'not installed again');
        expect(rows[3], isNull);
        // The join hears the change: version 4 is registered, and Beta goes.
        await tester.runAsync(store.tellCloudStream);
        await settleRealIo(
          tester,
          () =>
              runtime.sources.length == 1 &&
              runtime.sources.single.version == '4',
        );
        expect(runtime.sources.single.id, _csId('Alpha'));
        await _letRealIoRun(tester);
        expect(store.settings, hasLength(2), reason: 'nothing more written');
        expect(
          await tester.runAsync(() => store.details(_csId('Alpha'))),
          updated,
        );
        await tester.runAsync(runtime.close);
        await h.dispose();
      },
    );

    testWidgets(
      "the runtime's notices reach the app's: while the player is on top a "
      "plugin's toast is dropped, and with no screen it is not shown, each "
      'with a line of its kind and plugin alone',
      (tester) async {
        final store = await _cloudStreamStore(
          tester,
          installed: [('Alpha', '1', null)],
        );
        final engine = FakeCs3Engine();
        addTearDown(engine.close);
        final h = await _Harness.create(
          tester,
          prefs: _done,
          pluginStore: store,
          cloudStream: (ref) => testCloudStreamRuntime(
            ref,
            startEngine: () =>
                Cs3Client.start(dataDir: '$_cloudStreamRoot/engine'),
          ),
        );
        await h.startAndReady();
        final runtime = h.container.read(cloudStreamRuntimeProvider);
        await settleRealIo(tester, () => runtime.sources.isNotEmpty);
        await tester.runAsync(() => runtime.load(_csId('Alpha')));
        final toast = {
          'event': 'toast',
          'text': 'Saved by Alpha',
          'plugin': '$_cloudStreamRoot/plugins/a1b2c3d4e5/Alpha.cs3',
        };
        h.playerOnTop.value = true;
        engine.emit(toast);
        // A round trip: the events before it have been heard.
        await tester.runAsync(runtime.memory);
        await tester.pump();
        h.playerOnTop.value = false;
        engine.emit(toast);
        await tester.runAsync(runtime.memory);
        await tester.pump();
        expect(_logged('CloudStream: a toast'), [
          'CloudStream: a toast of Alpha was dropped: the player is on top',
          'CloudStream: a toast of Alpha was not shown: no screen to show it '
              'on',
        ]);
        expect(
          [for (final entry in appLogRing.snapshot()) entry.message].join(),
          isNot(contains('Saved by')),
        );
        await tester.runAsync(runtime.close);
        await h.dispose();
      },
    );

    testWidgets(
      "the app's pages get SkyStream's dialog for a page's own, and the "
      "notices a way into a full-screen page: a plugin's toast over one "
      'shows in it, and the app shows none; at teardown the dialog is taken '
      'back (plan 2F-11, Rulings 2F-74 and 2F-76)',
      (tester) async {
        final store = await _cloudStreamStore(
          tester,
          installed: [('Alpha', '1', null)],
        );
        final engine = FakeCs3Engine();
        addTearDown(engine.close);
        final page = FakePage()..answer = 'true';
        final pages = CloudStreamPages(create: () async => page, desktop: true);
        addTearDown(pages.dispose);
        final h = await _Harness.create(
          tester,
          prefs: _done,
          pluginStore: store,
          cloudStreamPages: pages,
          cloudStream: (ref) => testCloudStreamRuntime(
            ref,
            startEngine: () =>
                Cs3Client.start(dataDir: '$_cloudStreamRoot/engine'),
          ),
        );
        expect(pages.dialogs, isNull);
        await h.startAndReady();
        final runtime = h.container.read(cloudStreamRuntimeProvider);
        await settleRealIo(tester, () => runtime.sources.isNotEmpty);
        expect(pages.dialogs, isNotNull, reason: 'the root navigator shows it');
        await tester.runAsync(() => runtime.load(_csId('Alpha')));
        await tester.runAsync(
          () => pages.open({
            'rid': 3,
            'session': 1,
            'node': 7,
            'url': 'https://site.test/',
            'fullScreen': true,
          }, (rid, type, fields) async => const {}),
        );
        engine.emit({
          'event': 'toast',
          'text': 'Saved by Alpha',
          'plugin': '$_cloudStreamRoot/plugins/a1b2c3d4e5/Alpha.cs3',
        });
        // A round trip: the events before it have been heard.
        await tester.runAsync(runtime.memory);
        await tester.pump();
        await tester.pump();
        expect(page.evaluated.single, contains('"Saved by Alpha"'));
        expect(_logged('CloudStream: a toast'), isEmpty, reason: 'in the page');
        h.container
          ..invalidate(appStartupProvider)
          ..read(appStartupProvider);
        await tester.pump();
        expect(pages.dialogs, isNull);
        await tester.runAsync(runtime.close);
        await h.dispose();
      },
    );

    testWidgets(
      'the windows the app opens have a way to the screen, and the messages '
      'a plugin keeps are counted; at teardown neither is left (plan 6D-4a)',
      (tester) async {
        final store = await _cloudStreamStore(
          tester,
          installed: [('Alpha', '1', null)],
        );
        const path = '$_cloudStreamRoot/plugins/a1b2c3d4e5/Alpha.cs3';
        final engine = FakeCs3Engine();
        addTearDown(engine.close);
        engine.hasSettings[path] = true;
        final h = await _Harness.create(
          tester,
          prefs: _done,
          pluginStore: store,
          cloudStream: (ref) => testCloudStreamRuntime(
            ref,
            startEngine: () =>
                Cs3Client.start(dataDir: '$_cloudStreamRoot/engine'),
          ),
        );
        await h.startAndReady();
        final runtime = h.container.read(cloudStreamRuntimeProvider);
        await settleRealIo(tester, () => runtime.sources.isNotEmpty);
        final windows = h.container.read(extensionWindowsProvider.notifier);
        await tester.runAsync(() => windows.open(_csId('Alpha')));
        expect(
          engine.requestsOf('openSettings'),
          hasLength(1),
          reason: 'one that nobody could show is not asked for',
        );
        engine.emit({
          'event': 'popups',
          'plugin': path,
          'titles': ['Made up'],
        });
        // A round trip: the events before it have been heard.
        await tester.runAsync(runtime.memory);
        await tester.pump();
        expect(h.container.read(extensionMessagesProvider), {
          _csId('Alpha'): 1,
        });
        h.container
          ..invalidate(appStartupProvider)
          ..read(appStartupProvider);
        await tester.pump();
        expect(h.container.read(extensionMessagesProvider), isEmpty);
        await tester.runAsync(() => windows.open(_csId('Alpha')));
        expect(engine.requestsOf('openSettings'), hasLength(1));
        await tester.runAsync(runtime.close);
        await h.dispose();
      },
    );

    testWidgets(
      "a runtime built again takes the old one's place in the hub, and is "
      'given the installed plugins anew; the old one was closed (review M5)',
      (tester) async {
        final store = await _cloudStreamStore(
          tester,
          installed: [('Alpha', '1', null)],
        );
        final h = await _Harness.create(
          tester,
          prefs: _done,
          pluginStore: store,
        );
        await h.startAndReady();
        final first = h.container.read(cloudStreamRuntimeProvider);
        await settleRealIo(tester, () => first.sources.isNotEmpty);
        // Riverpod builds a provider that is listened to again at the next
        // turn of the event loop: a timer of no length.
        h.container.invalidate(cloudStreamRuntimeProvider);
        await tester.pump(Duration.zero);
        final second = h.container.read(cloudStreamRuntimeProvider);
        expect(identical(second, first), isFalse);
        // Closed as its provider was built again: its loads and notices end
        // with it. That its join stops hearing them is cloudstream_join_test's.
        await expectLater(
          first.load(_csId('Alpha')),
          throwsA(isA<ExtensionCancelled>()),
        );
        await settleRealIo(tester, () => second.sources.isNotEmpty);
        expect(runtimesIn(h), [same(second)]);
        expect(store.bulkReads, 2);
        expect(
          store.cloudStreamWatching,
          1,
          reason: "the old join was disposed: it follows the rows no more",
        );
        await h.dispose();
      },
    );

    testWidgets(
      'a runtime that cannot be built, and installed plugins that cannot be '
      'read, are warned of by their error types, and start-up goes on',
      (tester) async {
        final broken = await _Harness.create(
          tester,
          prefs: _done,
          cloudStream: (ref) => throw StateError('no runtime at /secret/path'),
        );
        await broken.startAndReady();
        expect(broken.timeline[StartupMarks.database], isNotNull);
        expect(_logged('Start-up: the CloudStream'), [
          'Start-up: the CloudStream runtime could not be built (StateError)',
        ]);
        expect(runtimesIn(broken), isEmpty);
        await broken.dispose();

        appLogRing.clear();
        final store =
            await _cloudStreamStore(tester, installed: [('Alpha', '1', null)])
              ..bulkReadError = StateError('the disk at /secret is gone');
        final unreadable = await _Harness.create(
          tester,
          prefs: _done,
          pluginStore: store,
        );
        await unreadable.startAndReady();
        await settleRealIo(tester, () => store.bulkReads == 1);
        await tester.pump();
        expect(_logged('Start-up: the installed CloudStream'), [
          'Start-up: the installed CloudStream plugins could not be read '
              '(StateError)',
        ]);
        final runtime = unreadable.container.read(cloudStreamRuntimeProvider);
        expect(runtimesIn(unreadable), [same(runtime)]);
        expect(runtime.sources, isEmpty);
        expect(
          appLogRing.snapshot().map((e) => e.message).join(),
          isNot(contains('secret')),
        );
        await unreadable.dispose();
      },
    );

    // Ruling 2J-40, the review's M5, as SkyStream's: start-up hands a
    // runtime's new join the old join's detaching.
    testWidgets(
      'a runtime built again joins after the old join is detached: a load '
      "row the old join was writing lands before the new join reads, which "
      'clears it once the plugin registers',
      (tester) async {
        final store = await _cloudStreamStore(
          tester,
          installed: [('Alpha', '7', true)],
          unreadable: true,
        );
        final h = await _Harness.create(
          tester,
          prefs: _done,
          pluginStore: store,
        );
        h.failures.holdRecords = Completer<void>();
        await h.startAndReady();
        final first = h.container.read(cloudStreamRuntimeProvider);
        await settleRealIo(
          tester,
          () => first.sources.length == 1 && h.failures.recordsWaiting == 1,
        );
        // The row is fixed, and the runtime built again with the old join's
        // write held: the new join reads the row at its first read, and
        // registers it.
        await tester.runAsync(
          () => _install(store, 'Unreadable', version: '2'),
        );
        h.container.invalidate(cloudStreamRuntimeProvider);
        await tester.pump(Duration.zero);
        final second = h.container.read(cloudStreamRuntimeProvider);
        await settleRealIo(
          tester,
          () => second.sources.any((s) => s.id == _csId('Unreadable')),
        );
        await _letRealIoRun(tester);
        expect(h.failures.rows, isEmpty, reason: 'the write is still held');
        h.failures.holdRecords!.complete();
        h.failures.holdRecords = null;
        await settleRealIo(
          tester,
          () =>
              h.failures.rows.isEmpty &&
              h.failures.clears.contains((_csId('Unreadable'), 'load')),
        );
        await h.dispose();
      },
    );
  });

  group("the check for a newer app (plan 6F, ruling R14)", () {
    testWidgets('it runs after 30 s in front, on a metered link too, and again '
        'each hour, where a day is counted by what it asks', (tester) async {
      final h = await _Harness.create(tester, prefs: _done, appUpdates: true);
      h.network.metered = true;
      await h.startAndReady();
      await tester.pump(const Duration(seconds: 29));
      expect(h.updateChecks, 0);
      await tester.pump(const Duration(seconds: 2));
      expect(h.updateChecks, 1);
      await tester.pump(const Duration(minutes: 59));
      expect(h.updateChecks, 1);
      await tester.pump(const Duration(minutes: 2));
      expect(h.updateChecks, 2);
      await h.dispose();
    });

    testWidgets('it runs in a launch that leaves extensions out', (
      tester,
    ) async {
      final h = await _Harness.create(
        tester,
        prefs: _done,
        appUpdates: true,
        decision: const SafeStartDecision(
          skipExtensions: true,
          failedStarts: 2,
        ),
      );
      await h.startAndReady();
      await tester.pump(const Duration(seconds: 31));
      expect([h.updateChecks, h.updatesBuilt], [1, 0]);
      await h.dispose();
    });

    testWidgets('its word is told whether this app came from version 2', (
      tester,
    ) async {
      for (final hasV2Data in [true, false]) {
        final h = await _Harness.create(
          tester,
          prefs: _done,
          appUpdates: true,
          v2DataOnDevice: hasV2Data,
        );
        await h.startAndReady();
        expect(h.updatePrompts, [hasV2Data]);
        await h.dispose();
      }
    });

    testWidgets('a build that offers none never runs it, and one that goes '
        'takes it along', (tester) async {
      final none = await _Harness.create(tester, prefs: _done);
      await none.startAndReady();
      await tester.pump(const Duration(hours: 2));
      expect(none.updateChecks, 0);
      expect(none.updatePrompts, isEmpty);
      await none.dispose();

      final early = await _Harness.create(
        tester,
        prefs: _done,
        appUpdates: true,
      );
      await early.startAndReady();
      await tester.pump(const Duration(seconds: 10));
      early.container
        ..invalidate(appStartupProvider)
        ..read(appStartupProvider);
      await tester.pump(const Duration(hours: 2));
      expect(early.updateChecks, 0);
      await early.dispose();
    });
  });

  group("the import's news and Home's first provider (plans 7A and 7B)", () {
    testWidgets('both begin once the data is ready, once a launch', (
      tester,
    ) async {
      final h = await _Harness.create(tester, prefs: _done);
      await h.start();
      expect([h.importNews, h.homeStarts], [0, 0]);
      h.dataReady.complete();
      await tester.pump();
      expect([h.importNews, h.homeStarts], [1, 1]);
      await tester.pump(const Duration(minutes: 2));
      expect([h.importNews, h.homeStarts], [1, 1]);
      await h.dispose();
    });

    testWidgets('a launch that leaves extensions out tells the news, and has '
        'nothing for Home to choose', (tester) async {
      final h = await _Harness.create(
        tester,
        prefs: _done,
        decision: const SafeStartDecision(
          skipExtensions: true,
          failedStarts: 2,
        ),
      );
      await h.startAndReady();
      await tester.pump(const Duration(minutes: 2));
      expect([h.importNews, h.homeStarts], [1, 0]);
      await h.dispose();
    });
  });

  // Plan 6E, task 6E-5b: before v2's import is through, or was skipped, and the
  // database is open, nobody can say who is signed in. What the round does is in
  // test/common/tracking/tracker_sessions_test.dart, and the news of a sign-in
  // that has ended in test/app/shell/tracker_news_test.dart.
  group("the trackers' round (plan 6E)", () {
    void expectNothingYet(_Harness h) => expect(
      (h.trackersBuilt, h.trackerSessions.listeners, h.trackerUpkeep.runs),
      (0, 0, 0),
    );

    /// The data layer has just got ready: the news is on, and the round comes
    /// once the app has been in the foreground for 30 s from here.
    Future<void> expectRoundAfter30s(_Harness h) async {
      expect(h.trackerSessions.listeners, 1);
      await h.tester.pump(const Duration(seconds: 29));
      expect(h.trackerUpkeep.runs, 0);
      await h.tester.pump(const Duration(seconds: 2));
      expect(h.trackerUpkeep.runs, 1);
    }

    testWidgets(
      'it runs 30 s after the data layer is ready and then every 6 h, on any '
      'link, until the app goes',
      (tester) async {
        final h = await _Harness.create(tester, prefs: _done);
        h.network.metered = true;
        await h.startAndReady();
        await expectRoundAfter30s(h);
        await tester.pump(const Duration(hours: 5, minutes: 59));
        expect(h.trackerUpkeep.runs, 1);
        await tester.pump(const Duration(minutes: 1));
        expect(h.trackerUpkeep.runs, 2);
        await h.dispose();
        expect(h.trackerSessions.listeners, 0);
      },
    );

    // A Factory Reset that was cut off leaves the sign-ins in the store, and an
    // iPhone's outlives the app (plan 6F, R12).
    testWidgets('the store owes a deletion: it runs at the first idle moment', (
      tester,
    ) async {
      final h = await _Harness.create(tester, prefs: _done);
      h.trackerUpkeep.owesDeletion = true;
      await h.start();
      await tester.pump(const Duration(minutes: 5));
      expectNothingYet(h);

      h.dataReady.complete();
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));
      expect(h.trackerUpkeep.runs, 1);
      await tester.pump(const Duration(hours: 5, minutes: 59));
      expect(h.trackerUpkeep.runs, 1);
      await h.dispose();
    });

    testWidgets('a database that opens late: it waits until then', (
      tester,
    ) async {
      final h = await _Harness.create(tester, prefs: _done);
      await h.start();
      await tester.pump(const Duration(minutes: 5));
      expectNothingYet(h);

      h.dataReady.complete();
      await tester.pump();
      await expectRoundAfter30s(h);
      await h.dispose();
    });

    testWidgets('a database that opens only on Retry: it waits until then', (
      tester,
    ) async {
      final h = await _Harness.create(tester, prefs: _done);
      await h.start();
      h.dataReady.completeError(StateError('disk'));
      await tester.pump(const Duration(minutes: 5));
      expectNothingYet(h);

      h.resetDataReady();
      unawaited(h.notifier.retryStorage());
      h.dataReady.complete();
      await tester.pump();
      await expectRoundAfter30s(h);
      await h.dispose();
    });

    testWidgets("an import from v2 that takes 10 s: it waits for the import's "
        'end', (tester) async {
      final h = await _Harness.create(
        tester,
        importer: _FakeImporter(takes: const Duration(seconds: 10)),
      );
      h.dataReady.complete();
      await h.start();
      await tester.pump(const Duration(seconds: 9));
      expect(h.phases.last, isA<StartupMigrating>());
      expectNothingYet(h);

      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(h.phases.last, isA<StartupReady>());
      await expectRoundAfter30s(h);
      await h.dispose();
    });

    testWidgets('an import that fails: it waits until somebody goes on without '
        'the rest', (tester) async {
      final h = await _Harness.create(
        tester,
        importer: _FakeImporter(fail: true),
      );
      h.dataReady.complete();
      await h.start();
      await tester.pump(const Duration(minutes: 5));
      expect(h.phases.last, isA<StartupMigrationFailed>());
      expectNothingYet(h);

      await h.notifier.skipMigration();
      await tester.pump();
      await expectRoundAfter30s(h);
      await h.dispose();
    });

    testWidgets(
      'an app that goes before the data layer is ready leaves nothing '
      'behind',
      (tester) async {
        final h = await _Harness.create(tester, prefs: _done);
        await h.start();
        await h.dispose();
        h.dataReady.complete();
        await tester.pump(const Duration(minutes: 1));
        expectNothingYet(h);
      },
    );
  });

  group('the downloads that are unfinished (plan 5C, R10)', () {
    testWidgets('go on once, after 30 s in front, and not before the data '
        'layer is ready', (tester) async {
      final h = await _Harness.create(tester, prefs: _done);
      await h.start();
      await tester.pump(const Duration(minutes: 5));
      expect(h.takeUpRuns, 0, reason: 'no data layer yet');
      h.dataReady.complete();
      await tester.pump();
      await tester.pump(const Duration(seconds: 29));
      expect(h.takeUpRuns, 0, reason: 'nothing runs in the first 30 s');
      await tester.pump(const Duration(seconds: 2));
      expect(h.takeUpRuns, 1);
      await tester.pump(const Duration(hours: 25));
      expect(h.takeUpRuns, 1);
      await h.dispose();
    });

    testWidgets('wait for the person under safe start: one of them may be why '
        'the last starts ended', (tester) async {
      final h = await _Harness.create(
        tester,
        prefs: _done,
        decision: const SafeStartDecision(
          skipExtensions: true,
          failedStarts: 2,
        ),
      );
      h.dataReady.complete();
      await h.start();
      await tester.pump(const Duration(minutes: 5));
      expect(h.leftOverRuns, 1, reason: 'the idle tasks run');
      expect(h.takeUpRuns, 0);
      await h.dispose();
    });
  });

  group('a removal that a kill has cut off (plan 5A, R12)', () {
    const safe = SafeStartDecision(skipExtensions: true, failedStarts: 2);

    testWidgets('is looked for once, after 30 s in front, under safe start '
        'too, and not before the data layer is ready', (tester) async {
      final h = await _Harness.create(tester, prefs: _done, decision: safe);
      await h.start();
      await tester.pump(const Duration(minutes: 5));
      expect(h.leftOverRuns, 0, reason: 'no data layer yet');
      h.dataReady.complete();
      await tester.pump();
      await tester.pump(const Duration(seconds: 29));
      expect(h.leftOverRuns, 0, reason: 'nothing runs in the first 30 s');
      await tester.pump(const Duration(seconds: 2));
      expect(h.leftOverRuns, 1);
      await tester.pump(const Duration(hours: 25));
      expect(h.leftOverRuns, 1);
      await h.dispose();
    });

    testWidgets('is finished by the next start, though nobody opens Library: '
        "its film, subtitle and row go, and a film of another title's stays", (
      tester,
    ) async {
      // Its downloader follows the network while it looks whether it has them.
      const status = EventChannel(
        'dev.fluttercommunity.plus/connectivity_status',
      );
      final messenger = tester.binding.defaultBinaryMessenger
        ..setMockStreamHandler(
          status,
          MockStreamHandler.inline(onListen: (_, _) {}),
        );
      addTearDown(() => messenger.setMockStreamHandler(status, null));
      _allowSecondDatabase();
      final (folder, db) = (await tester.runAsync(() async {
        final folder = await Directory.systemTemp.createTemp('left_overs_');
        return (folder, AppDatabase.memory());
      }))!;
      final store = DownloadRecordStore(db);
      DownloadFile write(String path) {
        final file = File(p.joinAll([folder.path, 'Skystream', path]))
          ..createSync(recursive: true)
          ..writeAsBytesSync([1, 2, 3]);
        return DownloadFile(file.path);
      }

      final film = write('Gone/Gone.mp4');
      final subtitle = write('Gone/Gone.en.srt');
      final shared = write('Both/Both.mp4');
      await tester.runAsync(() async {
        for (final (id, file, sides) in [
          ('gone', film, [subtitle]),
          ('one of two', shared, <DownloadFile>[]),
          ('the other', shared, <DownloadFile>[]),
        ]) {
          await store.save(
            DownloadRecord.of(
              taskId: id,
              item: MultimediaItem(
                title: id,
                url: 'https://films.example/$id',
                posterUrl: '',
              ),
              createdAtMs: 1000,
              finishedAtMs: File(file.path)
                  .lastModifiedSync()
                  .millisecondsSinceEpoch,
              phase: DownloadPhase.done,
              file: file,
              sideFiles: [
                for (final side in sides)
                  DownloadSideFile(file: side, label: 'English'),
              ],
            ),
          );
        }
        // Here the last run ended.
        await store.markRemoving(['gone', 'one of two']);
      });

      final h = await _Harness.create(
        tester,
        prefs: {..._done, 'download_directory': folder.path},
        decision: safe,
        realData: true,
        databases: [() => db],
      );
      await h.start();
      Future<void> rounds(bool Function() done) async {
        // Real files and isolates, so a real time: rounds are short on a calm
        // computer and long on a busy one.
        final waited = Stopwatch()..start();
        while (!done()) {
          if (waited.elapsed > const Duration(seconds: 30)) {
            fail('not done within 30 s');
          }
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 5)),
          );
          await tester.pump(Duration.zero);
        }
      }

      await rounds(() => h.timeline[StartupMarks.database] != null);
      await tester.pump(const Duration(seconds: 29));
      expect(File(film.path).existsSync(), isTrue, reason: 'not yet');
      await tester.pump(const Duration(seconds: 2));
      expect(h.container.read(removalsLeftOverProvider.exists), isTrue);
      await rounds(
        () => h.container.read(removalsLeftOverProvider).value != null,
      );

      expect(h.container.read(removalsLeftOverProvider).value, 0);
      expect(Directory(p.dirname(film.path)).existsSync(), isFalse);
      expect(File(shared.path).existsSync(), isTrue);
      final (left, listed) = (await tester.runAsync(
        () async => (await store.removing(), await store.all()),
      ))!;
      expect(left, isEmpty);
      expect([for (final row in listed) row.taskId], ['the other']);
      await h.dispose();
      // Its loader closes its files in an isolate of its own, and says when it
      // has: on a busy computer that takes a while.
      var isGone = false;
      unawaited(DownloadsAtWork.app.othersAreGone.then((_) => isGone = true));
      await rounds(() => isGone);
      folder.deleteSync(recursive: true);
    });
  });

  group('the update pass (plan 2H-9)', () {
    const passTask = 'Idle task extensions.update-pass';

    /// [settleRealIo] with more real time, 100 rounds of 20 ms, each pump
    /// firing the timers of no length the rounds left due: CloudStream's
    /// catalog reads the installed rows' details in an isolate it spawns, the
    /// engine's events come through its client's worker isolate, and a fetch
    /// goes through the scheduler and the client.
    Future<void> settlePatiently(
      WidgetTester tester,
      bool Function() done,
    ) async {
      for (var round = 0; !done(); round++) {
        if (round == 100) fail('real I/O did not settle within 100 rounds');
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(Duration.zero);
      }
    }

    testWidgets('the pass is scheduled behind the seam and safe start: '
        'extensions.update-pass, once 30 s of foreground time have passed, '
        'runs in the background, and is given up after 3 min, its calls '
        'cancelled within 500 ms', (tester) async {
      final h = await _Harness.create(tester, prefs: _done);
      // SkyStream's step yields, and then never ends, nor hears its cancel.
      h.catalogs.first
        ..steps = 1
        ..hold = true;
      await h.startAndReady();
      await tester.pump(const Duration(seconds: 31));
      // The step's yield lets one event through: a timer of no length.
      await tester.pump(Duration.zero);
      expect(h.passCounts, [1, 0, 0, 0]);
      final pass = h.catalogs.first.passes.single;
      expect(
        [pass.priority, pass.retryFailed],
        [CallPriority.background, false],
      );
      expect(h.catalogs.first.answers, [true], reason: 'idle');
      // It began within the last of the 31 seconds, with nothing to ask first.
      await tester.pump(
        const Duration(minutes: 3) - const Duration(milliseconds: 1001),
      );
      expect(_logged(passTask), isEmpty);
      expect(pass.scope.isCancelled, isFalse);
      await tester.pump(const Duration(milliseconds: 1001));
      expect(_logged(passTask), [
        '$passTask did not finish within 180 s; going on without it',
      ]);
      await tester.pump(const Duration(milliseconds: 500));
      expect(pass.scope.isCancelled, isTrue, reason: 'the bridge saw it');
      await h.dispose();
    });

    testWidgets(
      'the pass is scheduled behind the seam and safe start: nothing is '
      'scheduled with backgroundUpdatesWantedProvider overridden false',
      (tester) async {
        final h = await _Harness.create(
          tester,
          prefs: _done,
          backgroundUpdates: false,
        );
        await h.startAndReady();
        await tester.pump(const Duration(hours: 2));
        expect([h.updatesBuilt, ...h.passCounts], [0, 0, 0, 0, 0]);
        await h.dispose();
      },
    );

    testWidgets(
      'the pass is scheduled behind the seam and safe start: nothing is '
      'scheduled under safe start',
      (tester) async {
        final h = await _Harness.create(
          tester,
          prefs: _done,
          decision: const SafeStartDecision(
            skipExtensions: true,
            failedStarts: 2,
          ),
        );
        await h.startAndReady();
        await tester.pump(const Duration(hours: 2));
        expect([h.updatesBuilt, ...h.passCounts], [0, 0, 0, 0, 0]);
        await h.dispose();
      },
    );

    testWidgets(
      'the count begins once the data layer is ready: a launch whose data '
      'layer is late schedules nothing until then',
      (tester) async {
        final h = await _Harness.create(tester, prefs: _done);
        await h.start();
        await tester.pump(const Duration(minutes: 5));
        expect(h.updatesBuilt, 0, reason: 'no data layer yet');
        h.dataReady.complete();
        await tester.pump();
        await tester.pump(const Duration(seconds: 29));
        expect(h.updatesBuilt, 0, reason: '30 s from the data layer');
        await tester.pump(const Duration(seconds: 2));
        expect(h.passCounts, [1, 1, 1, 1]);
        await h.dispose();
      },
    );

    // The owner, 26 December: an extension is a megabyte at most, and one that
    // is behind finds nothing.
    testWidgets('it runs on mobile data, and a link that turns metered in the '
        'middle stops nothing', (tester) async {
      for (final isMetered in [true, false]) {
        final h = await _Harness.create(tester, prefs: _done);
        h.network.metered = isMetered;
        h.catalogs[1]
          ..steps = 2
          ..onStep = (_) => h.network.metered = true;
        await h.startAndReady();
        await tester.pump(const Duration(seconds: 31));
        await tester.pump(Duration.zero);
        expect(h.catalogs[1].answers, [true, true]);
        expect(h.passCounts, [1, 1, 1, 1]);
        await h.dispose();
      }
    });

    testWidgets('nothing runs in the first 30 s', (tester) async {
      final h = await _Harness.create(tester, prefs: _done);
      await h.startAndReady();
      await tester.pump(const Duration(seconds: 29));
      expect(
        [h.updatesBuilt, ...h.passCounts],
        [0, 0, 0, 0, 0],
        reason: 'idle since the 2nd second, and 29 s in front',
      );
      // A stay in the background holds the count.
      walk(tester, [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ]);
      await tester.pump(const Duration(minutes: 5));
      walk(tester, [
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]);
      await tester.pump(const Duration(milliseconds: 999));
      expect(h.updatesBuilt, 0);
      // The 30th second in front, then the quiet period since the return.
      await tester.pump(const Duration(seconds: 2));
      expect(h.passCounts, [1, 1, 1, 1]);
      // Then every six hours: the task comes back each hour, and runs nothing
      // within that long of the pass.
      await tester.pump(const Duration(hours: 5));
      expect(h.passCounts, [1, 1, 1, 1]);
      await tester.pump(const Duration(hours: 2));
      expect(h.passCounts, [2, 2, 2, 2]);
      expect(h.updatesBuilt, 1, reason: 'one for the session');
      await h.dispose();
    });

    testWidgets(
      "start-up's task is of low priority, and is due again an hour after "
      "each run's end (Ruling 2H-8)",
      (tester) async {
        final h = await _Harness.create(tester, prefs: _done);
        await h.startAndReady();
        await tester.pump(const Duration(seconds: 31));
        expect(h.passCounts, [1, 1, 1, 1]);
        final tasks = h.passTasks;
        expect(tasks, hasLength(2), reason: 'the first, then the next');
        for (final task in tasks) {
          expect(
            [task.priority, task.runLimit],
            [IdlePriority.low, const Duration(minutes: 3)],
          );
        }
        expect(tasks.first.notBefore, isNull, reason: 'due once it is idle');
        expect(
          tasks.last.notBefore,
          h.catalogs.last.ranAt.single.add(const Duration(hours: 1)),
          reason: "an hour after the run's end",
        );
        await h.dispose();
      },
    );

    testWidgets(
      'a pass that stopped short comes back an hour later, and completes',
      (tester) async {
        final h = await _Harness.create(tester, prefs: _done);
        // It is given up during CloudStream's first step.
        final cloudStream = h.catalogs[1]
          ..steps = 2
          ..onStep = (step) {
            final passes = h.catalogs[1].passes;
            if (step == 0 && passes.length == 1) passes.single.scope.cancel();
          };
        await h.startAndReady();
        await tester.pump(const Duration(seconds: 31));
        expect(h.passCounts, [1, 1, 0, 0]);
        expect(cloudStream.answers, [true, false]);
        final back = cloudStream.ranAt.single.add(const Duration(hours: 1));
        expect(h.passTasks.last.notBefore, back);
        await tester.pump(
          back.difference(clock.now()) - const Duration(milliseconds: 1),
        );
        expect(h.passCounts, [1, 1, 0, 0], reason: 'not before the floor');
        await tester.pump(const Duration(milliseconds: 1));
        expect(h.passCounts, [
          1,
          2,
          1,
          1,
        ], reason: "SkyStream's part had ended: it isn't due yet (plan 6C-3)");
        expect(cloudStream.answers, [true, false, true, true]);
        await h.dispose();
      },
    );

    testWidgets(
      'the pass goes with the start-up: torn down before it, its count stops '
      "and nothing runs; torn down during a run, the run's calls are "
      "cancelled; a new container's start-up schedules its own",
      (tester) async {
        final early = await _Harness.create(tester, prefs: _done);
        await early.startAndReady();
        await tester.pump(const Duration(seconds: 10));
        early.container
          ..invalidate(appStartupProvider)
          ..read(appStartupProvider);
        await tester.pump(const Duration(hours: 2));
        expect(
          [early.updatesBuilt, ...early.passCounts],
          [0, 0, 0, 0, 0],
          reason: 'its count went with it',
        );
        await early.dispose();

        final during = await _Harness.create(tester, prefs: _done);
        during.catalogs.first.hold = true;
        await during.startAndReady();
        await tester.pump(const Duration(seconds: 31));
        final pass = during.catalogs.first.passes.single;
        expect(pass.scope.isCancelled, isFalse);
        during.container
          ..invalidate(appStartupProvider)
          ..read(appStartupProvider);
        await tester.pump(const Duration(milliseconds: 500));
        expect(pass.scope.isCancelled, isTrue, reason: 'the run was cancelled');
        await during.dispose();

        // Start-up runs once for its container: a Restart builds a new one,
        // whose start-up schedules a pass of its own.
        final next = await _Harness.create(tester, prefs: _done);
        await next.startAndReady();
        await tester.pump(const Duration(seconds: 31));
        expect(next.passCounts, [1, 1, 1, 1]);
        await next.dispose();
      },
    );

    // Plan 6G (6G-R1): no pass goes over Nuvio while it is switched off, and
    // v2's passwords for it are encrypted all the same.
    testWidgets(
      "beside it, Nuvio's catalog does what takes no network, 30 s in, "
      'and again a day later',
      (tester) async {
        final h = await _Harness.create(tester, prefs: _done);
        await h.startAndReady();
        await tester.pump(const Duration(seconds: 29));
        expect(h.upkeeps, 0);
        final before = clock.now();
        await tester.pump(const Duration(seconds: 2));
        await tester.pump(Duration.zero);
        expect(h.upkeeps, 1);
        final [first, next] = h.upkeepTasks;
        expect([first.priority, first.notBefore], [IdlePriority.low, null]);
        expect(
          next.notBefore!.difference(before),
          greaterThanOrEqualTo(const Duration(days: 1)),
        );
        await tester.pump(const Duration(hours: 23));
        expect(h.upkeeps, 1);
        await tester.pump(const Duration(hours: 2));
        expect(h.upkeeps, 2);
        await h.dispose();
      },
    );

    testWidgets('and before a pass that takes long, or never ends', (
      tester,
    ) async {
      final h = await _Harness.create(tester, prefs: _done);
      h.catalogs.first.hold = true;
      await h.startAndReady();
      await tester.pump(const Duration(seconds: 31));
      await tester.pump(Duration.zero);
      expect([h.upkeeps, ...h.passCounts], [1, 1, 0, 0, 0]);
      await tester.pump(const Duration(minutes: 4));
      await h.dispose();
    });

    testWidgets('the pass and the upkeep rest while a film plays', (
      tester,
    ) async {
      final h = await _Harness.create(tester, prefs: _done);
      await h.startAndReady();
      h.playerOnTop.value = true;
      await tester.pump(const Duration(hours: 2));
      expect([h.upkeeps, ...h.passCounts], [0, 0, 0, 0, 0]);
      h.playerOnTop.value = false;
      await tester.pump(const Duration(seconds: 5));
      await tester.pump(Duration.zero);
      expect([h.upkeeps, ...h.passCounts], [1, 1, 1, 1, 1]);
      await h.dispose();
    });

    /// The toast, which the kit keeps to itself.
    final toast = find.byWidgetPredicate(
      (widget) => widget.runtimeType.toString() == 'NfToastCard',
    );

    // Plan 6C-12, R14.
    testWidgets('what the pass brought is told in one toast over the screen, '
        'and a pass that brought nothing says nothing', (tester) async {
      final h = await _Harness.create(tester, prefs: _done);
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: rootNavigatorKey,
          theme: NfTheme.build(device: DeviceClass.phone),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (_, navigator) =>
              NfToastHost(suppressed: h.playerOnTop, child: navigator!),
          home: const SizedBox.expand(),
        ),
      );
      h.catalogs[0].updated = ['Films'];
      h.catalogs[2].updated = ['Shows'];
      await h.startAndReady();
      await tester.pump(const Duration(seconds: 31));
      await tester.pump(Duration.zero);
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Updated Films and Shows'), findsOneWidget);
      await tester.pump(const Duration(seconds: 10));
      await tester.pump(const Duration(seconds: 1));
      expect(toast, findsNothing);

      // One that ends after the app was left is told on the return.
      h.catalogs[2].updated = const [];
      final ends = h.catalogs[2].until = Completer<void>();
      await tester.pump(const Duration(hours: 5, minutes: 30));
      // To the minute: a pass is given up after three.
      for (var m = 0; m < 120 && h.passCounts[2] < 2; m++) {
        await tester.pump(const Duration(minutes: 1));
      }
      expect(h.passCounts, [2, 2, 2, 1]);
      walk(tester, [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ]);
      ends.complete();
      h.catalogs[2].until = null;
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(milliseconds: 400));
      expect(toast, findsNothing);
      walk(tester, [
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Updated Films'), findsOneWidget);
      await tester.pump(const Duration(seconds: 10));
      await tester.pump(const Duration(seconds: 1));

      h.catalogs[0].updated = const [];
      await tester.pump(const Duration(hours: 7));
      await tester.pump(const Duration(milliseconds: 400));
      expect(h.passCounts, [3, 3, 3, 3]);
      expect(toast, findsNothing);
      await h.dispose();
    });

    // Plan 6C-12, R13: the dot on Settings, which must cost the start nothing.
    testWidgets('what waits for the person is counted once the app is idle '
        'after its first frame and the data layer is ready, wanted updates or '
        'not', (tester) async {
      final h = await _Harness.create(
        tester,
        prefs: _done,
        backgroundUpdates: false,
      );
      await h.start();
      await tester.pump(const Duration(minutes: 1));
      expect(h.attentionStarts, 0, reason: 'nobody can read the store yet');
      // The app has been idle all along: there is nothing else to wait for.
      h.dataReady.complete();
      await tester.pump();
      await tester.pump(Duration.zero);
      expect(h.attentionStarts, 1);
      await tester.pump(const Duration(hours: 3));
      expect(h.attentionStarts, 1);
      await h.dispose();
    });

    testWidgets(
      'what waits for the person is counted no sooner than the app is '
      'idle, though the store can be read from the first frame on',
      (tester) async {
        final h = await _Harness.create(tester, prefs: _done);
        h.dataReady.complete();
        await h.start();
        expect(h.attentionStarts, 0);
        await tester.pump(const Duration(seconds: 5));
        await tester.pump(Duration.zero);
        expect(h.attentionStarts, 1);
        await h.dispose();
      },
    );

    testWidgets('a launch that leaves extensions out counts nothing that '
        'waits for the person', (tester) async {
      final h = await _Harness.create(
        tester,
        prefs: _done,
        decision: const SafeStartDecision(
          skipExtensions: true,
          failedStarts: 2,
        ),
      );
      await h.startAndReady();
      await tester.pump(const Duration(hours: 1));
      expect(h.attentionStarts, 0);
      await h.dispose();
    });

    testWidgets('the sync begins once, when the data layer is ready and the '
        'app idle after its first frame', (tester) async {
      final h = await _Harness.create(tester, prefs: _done);
      await h.start();
      await tester.pump(const Duration(minutes: 1));
      expect(h.syncStarts, 0, reason: 'nobody can read the records yet');
      h.dataReady.complete();
      await tester.pump();
      await tester.pump(Duration.zero);
      expect(h.syncStarts, 1);
      await tester.pump(const Duration(hours: 3));
      expect(h.syncStarts, 1);
      await h.dispose();
    });

    testWidgets('a launch that leaves extensions out syncs nothing', (
      tester,
    ) async {
      final h = await _Harness.create(
        tester,
        prefs: _done,
        decision: const SafeStartDecision(
          skipExtensions: true,
          failedStarts: 2,
        ),
      );
      await h.startAndReady();
      await tester.pump(const Duration(hours: 1));
      expect(h.syncStarts, 0);
      await h.dispose();
    });

    test("start-up's entry is named so that the background-updates guard "
        '(test/core/startup/background_updates_test.dart) binds its file, '
        'which passes the define', () {
      final source = File('lib/app/bootstrap/app_startup.dart')
          .readAsStringSync();
      expect(source, contains('_runExtensionUpdates('));
      // The guard's own pattern finds the file, and so checks it.
      expect(
        RegExp(
          r'checkAppUpdates|checkExtensionsUpdates|checkForUpdates|'
          r'updateAllExtensions|runExtensionUpdates',
        ).hasMatch(source),
        isTrue,
      );
      expect(
        RegExp(
          r'backgroundUpdatesWanted\(\s*noBackgroundUpdates:\s*'
          r'kNoBackgroundUpdates\s*,?\s*\)',
        ).hasMatch(source),
        isTrue,
      );
    });

    testWidgets(
      "CloudStream's join hands the files its runtime lets go of, and the "
      "repositories its plugins add, to CloudStream's catalog",
      (tester) async {
        final root = (await tester.runAsync(
          () => Directory.systemTemp.createTemp('app_startup_cs_'),
        ))!;
        addTearDown(() => tester.runAsync(() => root.delete(recursive: true)));
        String fileOf(String name) =>
            p.join(root.path, 'plugins', 'a1b2c3d4e5', '$name.cs3');
        await tester.runAsync(() async {
          for (final name in ['Alpha', 'Beta']) {
            await File(fileOf(name)).create(recursive: true);
          }
        });
        final store = await _cloudStreamStore(
          tester,
          installed: [('Alpha', '1', null), ('Beta', '1', null)],
        );
        final engine = FakeCs3Engine();
        addTearDown(engine.close);
        final client = _NotFound();
        final h = await _Harness.create(
          tester,
          prefs: _done,
          pluginStore: store,
          cloudStreamRoot: root.path,
          dioAdapter: client,
          cloudStream: (ref) => testCloudStreamRuntime(
            ref,
            startEngine: () =>
                Cs3Client.start(dataDir: p.join(root.path, 'engine')),
          ),
        );
        await h.startAndReady();
        final runtime = h.container.read(cloudStreamRuntimeProvider);
        await settleRealIo(tester, () => runtime.sources.length == 2);
        // Beta is uninstalled: the runtime lets its file go, and the catalog
        // deletes it, since no installed row names it.
        await tester.runAsync(() => store.setUninstalled(_csId('Beta')));
        await tester.runAsync(store.tellCloudStream);
        await settlePatiently(tester, () => !File(fileOf('Beta')).existsSync());
        expect(File(fileOf('Alpha')).existsSync(), isTrue);
        // Alpha, loaded, adds a repository: the catalog asks for it.
        await tester.runAsync(() => runtime.load(_csId('Alpha')));
        engine.emit({
          'event': 'repositoryAdded',
          'url': 'https://mega.test/repo.json',
          'name': 'Mega',
          'plugin': fileOf('Alpha'),
        });
        await settlePatiently(tester, () => client.asked.isNotEmpty);
        expect(client.asked.single.host, 'mega.test');
        await tester.runAsync(runtime.close);
        await h.dispose();
      },
    );
  });

  group('who is there (batch 1, part 0)', () {
    final maya = Profile(id: '1' * 32, position: 1, name: 'Maya');
    InMemoryProfileStore two({Map<String, String> pins = const {}}) =>
        InMemoryProfileStore(
          profiles: [
            const Profile(id: Profile.firstId, position: 0),
            maya,
          ],
          pins: pins,
        );
    Map<String, Object> last(String id) => {..._done, 'open_profile': id};

    testWidgets(
      "on a TV with several nothing of the app's shows from the first "
      'frame on, and only what is everybody\'s begins before somebody has '
      'said who they are',
      (tester) async {
        final h = await _Harness.create(
          tester,
          prefs: last(maya.id),
          profiles: two(),
          facts: _tv,
        );
        expect((h.phases.single as StartupAsksWho).asked, isNull);
        await h.startAndReady();
        await tester.pump();
        final asked = (h.phases.last as StartupAsksWho).asked!;
        expect((asked.profiles.length, asked.last), (2, maya));
        expect(h.timeline[StartupMarks.database], isNotNull);

        await tester.pump(const Duration(minutes: 5));
        expect(h.phases.whereType<StartupReady>(), isEmpty);
        expect(
          [h.takeUpRuns, h.leftOverRuns, h.stremioBuilds, h.nuvioBuilds],
          [1, 1, 1, 1],
          reason: 'downloads and extensions wait for nobody',
        );
        expect([
          h.homeStarts,
          h.importNews,
          h.attentionStarts,
          h.trackersBuilt,
          h.updatesBuilt,
          h.updatePrompts.length,
        ], everyElement(0));

        await h.container.read(profilesProvider.notifier).open(maya.id);
        await tester.pump();
        expect(h.phases.last, isA<StartupReady>());
        expect([h.homeStarts, h.attentionStarts], [1, 1]);
        await tester.pump(const Duration(minutes: 5));
        expect(h.takeUpRuns, 1, reason: 'not once more');
        expect(h.trackersBuilt, isNonZero);
        await h.dispose();
      },
    );

    testWidgets('on a phone with several the app comes without a question', (
      tester,
    ) async {
      final h = await _Harness.create(
        tester,
        prefs: last(maya.id),
        profiles: two(),
      );
      await h.startAndReady();
      await tester.pump();
      expect(h.phases.map((phase) => phase.runtimeType), [
        StartupAsksWho,
        StartupReady,
      ]);
      expect((h.phases.first as StartupAsksWho).asked, isNull);
      await h.dispose();
    });

    testWidgets(
      "a profile's file that doesn't open: Retry asks who is there, so "
      'that somebody else can be',
      (tester) async {
        final h = await _Harness.create(
          tester,
          prefs: last(maya.id),
          profiles: two(),
        );
        await h.start();
        h.dataReady.completeError(StateError('disk'));
        await tester.pump();
        expect(h.phases.last, isA<StartupStorageFailed>());
        h.resetDataReady();
        unawaited(h.notifier.retryStorage());
        h.dataReady.complete();
        await tester.pump();
        await tester.pump();
        expect((h.phases.last as StartupAsksWho).asked?.last, maya);
        await h.dispose();
      },
    );

    testWidgets(
      'after another one was opened nobody is asked, and the downloads '
      'go on at once',
      (tester) async {
        final h = await _Harness.create(
          tester,
          prefs: last(Profile.firstId),
          profiles: two(),
          facts: _tv,
          choice: ProfileChoice()
            ..make(maya.id)
            ..isAfterSwitch = true,
        );
        expect(h.phases.single, isA<StartupReady>());
        await h.startAndReady();
        await tester.pump(const Duration(seconds: 5));
        expect(h.phases, hasLength(1));
        expect(h.takeUpRuns, 1);
        await h.dispose();
      },
    );
  });
}

/// The app's client in a start-up test that lets a catalog fetch (plan 2H-9):
/// it answers 404 to everything, and keeps what it was asked.
final class _NotFound implements HttpClientAdapter {
  final asked = <Uri>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    asked.add(options.uri);
    return ResponseBody.fromString('', 404);
  }

  @override
  void close({bool force = false}) {}
}

/// The id of the CloudStream plugin [name] of the test repository.
ExtensionId _csId(String name) =>
    ExtensionId(ExtensionSystem.cloudstream, 'a1b2c3d4e5/$name');

/// The details of an installed CloudStream plugin [name] at [version], as the
/// v2 import writes them (facts §5.1): its file relative to CloudStream's
/// root, and whether it has a settings screen only when that is known.
String _detailsOf(String name, String version, bool? hasSettings) =>
    jsonEncode({
      'info': {
        'name': name,
        'internalName': name,
        'version': int.parse(version),
        'url': 'https://repo.test/$name.cs3',
      },
      'repositoryUrl': 'https://repo.test/plugins.json',
      'file': 'plugins/a1b2c3d4e5/$name.cs3',
      'providers': [
        {'name': name, 'mainUrl': 'https://${name.toLowerCase()}.test'},
      ],
      'extractors': 0,
      'hasSettings': ?hasSettings,
    });

/// Installs the CloudStream plugin [name] in [store], as the import does.
Future<void> _install(
  ExtensionPluginStore store,
  String name, {
  String version = '1',
  bool? hasSettings,
}) => store.setInstalled(
  _csId(name),
  version: version,
  name: name,
  repositoryUrl: 'https://repo.test/plugins.json',
  detailsJson: _detailsOf(name, version, hasSettings),
);

/// A plugin store over a database in memory, closed after the test, that
/// holds the CloudStream plugins [installed], each `(name, version,
/// hasSettings)`, one only seen in a listing, a SkyStream plugin, `com.sky`,
/// whose details SkyStream's join reads (plan 2H-5), and, with [unreadable],
/// a CloudStream plugin whose details can't be read.
Future<_CountingPluginStore> _cloudStreamStore(
  WidgetTester tester, {
  List<(String, String, bool?)> installed = const [],
  bool unreadable = false,
}) async {
  // An earlier test's database may still be closing on its own isolate.
  _allowSecondDatabase();
  final store = _CountingPluginStore(AppDatabase.memory());
  addTearDown(() => tester.runAsync(store.db.close));
  await tester.runAsync(() async {
    for (final (name, version, hasSettings) in installed) {
      await _install(store, name, version: version, hasSettings: hasSettings);
    }
    await store.markSeen([_csId('Seen')]);
    await store.setInstalled(
      const ExtensionId(ExtensionSystem.skystream, 'com.sky'),
      version: '1',
      detailsJson: '{"packageName":"com.sky"}',
    );
    if (unreadable) {
      await store.setInstalled(
        _csId('Unreadable'),
        version: '1',
        name: 'Unreadable',
        detailsJson: 'not json',
      );
    }
  });
  store.installs.clear();
  return store;
}

/// The app's Stremio rows in a start-up test: one active `addon` row, with no
/// listing, for each of [urls]; and Nuvio's (plan 2E-7): one active
/// `repository` row for each of [nuvioUrls], listing one scraper, `n<i>`.
/// CloudStream's are none (plan 2H-7).
/// [watching] counts the Stremio followers now listening, [nuvioWatching]
/// Nuvio's. While [holding], each Stremio read waits until [releaseReads];
/// Nuvio's wait while [nuvioHolding], until [releaseNuvioReads].
final class _StremioRows extends Fake implements ExtensionRepositoryStore {
  _StremioRows({this.urls = const [], this.nuvioUrls = const []});

  final List<String> urls;
  final List<String> nuvioUrls;
  int watching = 0;
  int nuvioWatching = 0;

  /// Whether reads wait, and how many are waiting.
  bool holding = false;
  int readsHeld = 0;
  Completer<void> _release = Completer<void>();

  /// The same for Nuvio's reads.
  bool nuvioHolding = false;
  int nuvioReadsHeld = 0;
  Completer<void> _nuvioRelease = Completer<void>();

  /// Lets every waiting read go, and stops holding.
  void releaseReads() {
    holding = false;
    _release.complete();
    _release = Completer<void>();
  }

  /// Lets every waiting Nuvio read go, and stops holding them.
  void releaseNuvioReads() {
    nuvioHolding = false;
    _nuvioRelease.complete();
    _nuvioRelease = Completer<void>();
  }

  List<ExtensionRepository> _rowsOf(ExtensionSystem system) {
    final nuvio = system == ExtensionSystem.nuvio;
    return [
      for (final (i, url) in (nuvio ? nuvioUrls : urls).indexed)
        ExtensionRepository(
          system: system,
          url: url,
          kind: nuvio
              ? ExtensionRepository.repositoryKind
              : ExtensionRepository.addonKind,
          state: ExtensionRepository.activeState,
          position: i,
          enabled: true,
          addedAt: DateTime.fromMillisecondsSinceEpoch(1, isUtc: true),
        ),
    ];
  }

  /// CloudStream's catalog reads its rows when a plugin adds a repository
  /// (plan 2H-9): none here.
  @override
  Future<List<ExtensionRepository>> list(ExtensionSystem system) async =>
      system == ExtensionSystem.cloudstream ? const [] : _rowsOf(system);

  /// And first the one at that address, by which a removed one is found too.
  @override
  Future<ExtensionRepository?> at(
    ExtensionSystem system,
    String url, {
    String? leadsTo,
  }) async => repositoryAt(await list(system), url, leadsTo: leadsTo);

  @override
  Stream<List<ExtensionRepository>> watch(ExtensionSystem system) {
    // CloudStream's join follows its own rows (plan 2H-7): none here, and not
    // counted.
    if (system == ExtensionSystem.cloudstream) return Stream.value(const []);
    final nuvio = system == ExtensionSystem.nuvio;
    final controller = StreamController<List<ExtensionRepository>>();
    controller
      ..onListen = () {
        nuvio ? nuvioWatching++ : watching++;
        controller.add(_rowsOf(system));
      }
      ..onCancel = () {
        nuvio ? nuvioWatching-- : watching--;
        return controller.close();
      };
    return controller.stream;
  }

  @override
  Future<List<({ExtensionRepository row, String? listingJson})>> withListings(
    ExtensionSystem system,
  ) async {
    final nuvio = system == ExtensionSystem.nuvio;
    if (nuvio ? nuvioHolding : holding) {
      nuvio ? nuvioReadsHeld++ : readsHeld++;
      await (nuvio ? _nuvioRelease : _release).future;
    }
    return [
      for (final (i, row) in _rowsOf(system).indexed)
        (
          row: row,
          listingJson: nuvio
              ? '{"name":"Repo","version":"1.0.0","scrapers":'
                    '[{"id":"n$i","name":"N$i","version":"1.0.0",'
                    '"filename":"n$i.js"}]}'
              : null,
        ),
    ];
  }
}

/// A plugin store whose Nuvio choice rows are [choices] (plan 2E-7), which
/// only its first Nuvio watch delivers, followed by a failed read with
/// [thenFail]. Another system's watch holds no row, and is not counted.
final class _NuvioChoices extends Fake implements ExtensionPluginStore {
  _NuvioChoices(this.choices, {this.thenFail = false});

  final Map<ExtensionId, bool> choices;
  final bool thenFail;

  @override
  Future<List<(ExtensionPluginRecord, String?)>> installedWithDetails(
    ExtensionSystem system,
  ) async => const [];

  /// Nuvio's watches.
  int _watched = 0;

  /// The first Nuvio watch holds the rows at once; a later one (a rebuilt
  /// runtime's join) delivers none, so what it has is what start-up handed on.
  @override
  Stream<List<ExtensionPluginRecord>> watch(ExtensionSystem system) {
    if (system != ExtensionSystem.nuvio) return Stream.value(const []);
    final controller = StreamController<List<ExtensionPluginRecord>>();
    if (_watched++ > 0) return controller.stream;
    controller.onListen = () {
      controller.add([
        for (final MapEntry(:key, :value) in choices.entries)
          ExtensionPluginRecord(id: key, enabled: value),
      ]);
      if (thenFail) controller.addError(StateError('the disk at /secret'));
    };
    return controller.stream;
  }
}

/// Rows whose watch throws as it is called, so a join cannot attach: Stremio's
/// by default, or Nuvio's with [nuvio] (plan 2E-7). CloudStream's never
/// throws (plan 2H-7).
final class _ThrowingWatchRows extends _StremioRows {
  _ThrowingWatchRows({this.nuvio = false})
    : super(
        urls: const ['https://a.invalid/manifest.json'],
        nuvioUrls: const ['https://n.invalid/manifest.json'],
      );

  final bool nuvio;

  @override
  Stream<List<ExtensionRepository>> watch(ExtensionSystem system) =>
      system != ExtensionSystem.cloudstream &&
          (system == ExtensionSystem.nuvio) == nuvio
      ? throw StateError('the disk at /secret is gone')
      : super.watch(system);
}

/// Lets real I/O run for a while, a few times, pumping between: for checking
/// that something did not happen.
Future<void> _letRealIoRun(WidgetTester tester) async {
  for (var round = 0; round < 5; round++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump();
  }
}

/// The plugin store over [db], counting its bulk reads by system, and
/// SkyStream's followers (plan 2H-5), and keeping each install it writes and
/// each settings answer it keeps. [bulkReadError], when set, fails
/// CloudStream's bulk read. CloudStream's join follows its rows (plan 2H-7):
/// its watch holds no row until [tellCloudStream].
final class _CountingPluginStore extends ExtensionPluginStore {
  _CountingPluginStore(this.db) : super(db);

  final AppDatabase db;

  /// CloudStream's bulk reads.
  int bulkReads = 0;
  Object? bulkReadError;

  /// SkyStream's bulk reads, and the SkyStream followers listening now.
  int skyStreamReads = 0;
  int skyStreamWatching = 0;

  /// The CloudStream followers listening now (plan 2H-7).
  int get cloudStreamWatching => _cloudStreamWatches.length;

  /// Each install written: the plugin, its version and its details.
  final installs = <(ExtensionId, String, String?)>[];

  /// Each settings answer asked to be kept, once done: the plugin, the
  /// version, the answer, and whether a row took it. Every details write the
  /// CloudStream join asks for is one (plan 2H-7): one that carries no
  /// settings answer is kept as false.
  final settings = <(ExtensionId, String, bool, bool)>[];

  /// CloudStream's watches listened to now.
  final _cloudStreamWatches = <StreamController<List<ExtensionPluginRecord>>>[];

  /// Tells CloudStream's join that its rows changed, as a write's watch would:
  /// they come as the store holds them now (plan 2H-7).
  Future<void> tellCloudStream() async {
    final rows = await list(ExtensionSystem.cloudstream);
    for (final watch in [..._cloudStreamWatches]) {
      watch.add(rows);
    }
  }

  // Stream.value([]): a drift stream under fake time holds the database's
  // close, and the CloudStream start-up group hung without this. SkyStream's
  // gets a stream of its own, counted while it is listened to, which holds no
  // row either: its join reads the installed rows at the first emission.
  // CloudStream's join follows its rows (plan 2H-7): its stream holds no row,
  // until [tellCloudStream] gives what the store holds.
  @override
  Stream<List<ExtensionPluginRecord>> watch(ExtensionSystem system) {
    if (system == ExtensionSystem.cloudstream) {
      final controller = StreamController<List<ExtensionPluginRecord>>();
      controller
        ..onListen = () {
          _cloudStreamWatches.add(controller);
          controller.add(const []);
        }
        ..onCancel = () {
          _cloudStreamWatches.remove(controller);
          return controller.close();
        };
      return controller.stream;
    }
    if (system != ExtensionSystem.skystream) return Stream.value(const []);
    final controller = StreamController<List<ExtensionPluginRecord>>();
    controller
      ..onListen = () {
        skyStreamWatching++;
        controller.add(const []);
      }
      ..onCancel = () {
        skyStreamWatching--;
        return controller.close();
      };
    return controller.stream;
  }

  @override
  Future<List<(ExtensionPluginRecord, String?)>> installedWithDetails(
    ExtensionSystem system,
  ) {
    switch (system) {
      case ExtensionSystem.cloudstream:
        bulkReads++;
        if (bulkReadError case final error?) return Future.error(error);
      case ExtensionSystem.skystream:
        skyStreamReads++;
      case ExtensionSystem.nuvio || ExtensionSystem.stremio:
    }
    return super.installedWithDetails(system);
  }

  // What the CloudStream join writes of a load (plan 2H-7), kept in
  // [settings], whatever its fields.
  @override
  Future<bool> mergeDetails(
    ExtensionId id, {
    required String version,
    required Map<String, Object?> fields,
  }) async {
    final wrote = await super.mergeDetails(
      id,
      version: version,
      fields: fields,
    );
    settings.add((id, version, fields['hasSettings'] == true, wrote));
    return wrote;
  }

  @override
  Future<void> setInstalled(
    ExtensionId id, {
    required String version,
    String? repositoryUrl,
    String? name,
    String? detailsJson,
  }) {
    installs.add((id, version, detailsJson));
    return super.setInstalled(
      id,
      version: version,
      repositoryUrl: repositoryUrl,
      name: name,
      detailsJson: detailsJson,
    );
  }
}

/// An importer whose run installs what [_installing] installs first, as the
/// import's extensions step writes the installed plugins.
class _InstallingImporter extends _FakeImporter {
  _InstallingImporter(this._installing);

  final Future<void> Function() _installing;

  @override
  Future<ImportReport> run({
    void Function(ImportProgress progress)? onProgress,
  }) async {
    await _installing();
    return super.run(onProgress: onProgress);
  }
}

/// An importer whose run never ends, as when the app is killed during it.
class _HangingImporter extends _FakeImporter {
  _HangingImporter(this._hold);

  final Completer<void> _hold;

  @override
  Future<ImportReport> run({
    void Function(ImportProgress progress)? onProgress,
  }) async {
    runCalls++;
    await _hold.future;
    return _report;
  }
}

/// The count of what waits for the person, which only tells that it was started.
class _CountedAttention extends ExtensionAttention {
  _CountedAttention(this._count);

  final void Function() _count;

  @override
  void start() => _count();
}

/// The sync, which only tells that it was started.
class _CountedSync extends Sync {
  _CountedSync(this._count);

  final void Function() _count;

  @override
  void start() => _count();
}

/// Counts what start-up asks of the app's own update, and asks nobody.
class _CountedAppUpdate extends AppUpdate {
  _CountedAppUpdate(this._count);

  final void Function() _count;

  @override
  UpdateState build() => const UpdateState();

  @override
  Future<void> checkIfDue() async => _count();
}

/// The app's idle scheduler in a start-up test, keeping each task scheduled
/// on it, in order, before it queues it (plan 2H-9): start-up's update pass
/// is read from it.
class _RecordingScheduler extends AppIdleScheduler {
  _RecordingScheduler({required super.foreground, required super.playerOnTop});

  final scheduled = <IdleTask>[];

  @override
  void schedule(IdleTask task) {
    scheduled.add(task);
    super.schedule(task);
  }
}

/// One system's catalog in the update pass a start-up test runs (plan 2H-9):
/// its update keeps the pass it is given, runs [steps] steps, each after the
/// pass's `beforeStep` and doing what [onStep] does, and reports. While
/// [hold] is set, its update waits for good once its steps are done, and
/// hears no cancel, as a step that does not end would.
base class _PassCatalog extends Fake implements ExtensionCatalog {
  _PassCatalog(this.system);

  /// [system]'s, with work of its own where it has any.
  factory _PassCatalog.of(ExtensionSystem system) =>
      system == ExtensionSystem.nuvio
      ? _UpkeepCatalog(system)
      : _PassCatalog(system);

  @override
  final ExtensionSystem system;

  /// The passes given, in order.
  final passes = <CatalogPass>[];

  /// What each `beforeStep` answered, in order.
  final answers = <bool>[];

  /// When each pass reached it, by the test's clock.
  final ranAt = <DateTime>[];

  int steps = 0;
  bool hold = false;

  /// A pass ends once this does, when there is one.
  Completer<void>? until;
  void Function(int step)? onStep;

  /// What it reports as brought up to date.
  List<String> updated = const [];

  @override
  Future<CatalogSystemReport> update(CatalogPass pass) async {
    passes.add(pass);
    ranAt.add(clock.now());
    for (var step = 0; step < steps; step++) {
      final go = await pass.beforeStep();
      answers.add(go);
      if (!go) return CatalogSystemReport(system: system, stopped: true);
      onStep?.call(step);
    }
    if (hold) await Completer<void>().future;
    await until?.future;
    return CatalogSystemReport(system: system, updated: updated);
  }
}

/// One with work of its own that takes no network, and counts it.
final class _UpkeepCatalog extends _PassCatalog implements CatalogUpkeep {
  _UpkeepCatalog(super.system);

  int upkeeps = 0;

  @override
  Future<void> upkeep({required bool Function() stop}) async => upkeeps++;
}

/// An extension runtime that notes what the hub tells it.
class _FakeRuntime implements ExtensionRuntime {
  final List<String> events = [];
  @override
  String get name => 'fake';
  @override
  void onMemoryPressure(MemoryPressureLevel level) =>
      events.add('pressure:${level.name}');
  @override
  void pause() => events.add('pause');
  @override
  void resume() => events.add('resume');
  @override
  Future<void> close() async {}
}
