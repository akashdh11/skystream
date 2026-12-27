/// iOS's executor as the app makes it (plan 5B, R1 and R21): where it keeps its
/// notes, what the system says for it, and the system's own progress.
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart' show MethodCall, MethodChannel;
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:package_info_plus/package_info_plus.dart' show PackageInfo;
import 'package:path/path.dart' as p;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_downloads/sky_downloads.dart'
    show
        Asker,
        DownloadExecutor,
        EngineFolder,
        EngineLimits,
        ExecutorSettings,
        IsolateExecutor,
        OrderWords,
        RealDisk,
        WatchedDisk,
        sweepParts;
import 'package:skystream/common/data/data_providers.dart'
    show
        appSupportDirectoryProvider,
        downloadRecordStoreProvider,
        preferencesProvider,
        v2ImporterProvider;
import 'package:skystream/common/data/v2_download_folders.dart';
import 'package:skystream/common/downloads/download_executor.dart';
import 'package:skystream/common/downloads/download_folder.dart'
    show filmFolders;
import 'package:skystream/common/downloads/downloads_at_work.dart';
import 'package:skystream/common/downloads/engine_home.dart'
    show
        appNameIn,
        engineFolderIn,
        engineSettingsChanges,
        engineSettingsOf,
        tidyFilmFolders;
import 'package:skystream/common/downloads/free_space.dart';
import 'package:skystream/common/downloads/ios_ear.dart';
import 'package:skystream/common/downloads/order_words.dart';
import 'package:skystream/common/downloads/own_engine.dart' show networkChanges;
import 'package:skystream/common/downloads/package_downloader.dart';
import 'package:skystream/common/downloads/package_executor.dart';
import 'package:skystream/common/downloads/saved_files.dart'
    show savedFilesProvider;
import 'package:skystream/common/downloads/site_check.dart'
    show internetWitnesses, isInternetThere;
import 'package:skystream/common/downloads/shared_executor.dart';
import 'package:skystream/common/downloads/v2_on_ios.dart';
import 'package:skystream/common/l10n/app_locale.dart';
import 'package:skystream/common/l10n/app_texts.dart' show textsIn;
import 'package:skystream/common/net/net_providers.dart'
    show dohResolverProvider, skyDioProvider;
import 'package:skystream/core/logger/app_logger.dart' show talker;

part 'ios_downloads.g.dart';

/// The app's documents on iOS, which lie beside the library that has the
/// [support] folder.
String documentsBeside(Directory support) =>
    p.join(p.dirname(p.dirname(support.path)), 'Documents');

/// The folder of our own engine, which saves the streams there. [support] is the
/// app's support folder.
String streamFolderIn(Directory support) =>
    p.join(support.path, 'stream_engine');

/// Makes the [SharedExecutor], and tells it when the network or a setting
/// changes, and when the app is in front again.
final class IosDownloads implements ExecutorMaker, RunsV2 {
  IosDownloads({
    required this._support,
    required this._system,
    required this._asker,
    required this._isInternetThere,
    required this._network,
    required this._films,
    required this._settings,
    required this._changes,
    required this._returns,
    this._wordsOf,
    this._progress,
    this._freeAt,
    this._takeV2,
    this._pauseV2,
    this._keepFromBackup,
    this._limits = const EngineLimits(),
    DownloadsAtWork? atWork,
  }) : _atWork = atWork ?? DownloadsAtWork.app;

  final Directory _support;

  /// A new one for each executor.
  final SystemDownloader Function() _system;
  final Asker Function() _asker;
  final Future<bool> Function() _isInternetThere;

  /// Whether the system has a network, each time that this changes.
  final Stream<bool> Function() _network;

  /// The folders that films lie in ([filmFolders]).
  final Future<Map<String, bool>> Function() _films;

  /// What our engine follows of the app's settings, as they are now.
  final ExecutorSettings Function() _settings;

  /// An event each time that they may have changed.
  final Stream<void> _changes;

  /// An event each time that the app is in front again.
  final Stream<void> _returns;
  final Future<OrderWords?> Function(String id)? _wordsOf;
  final SystemProgress? _progress;
  final Future<int?> Function(String folder)? _freeAt;

  /// Makes v2's downloads ours ([V2OnIos.take]).
  final Future<void> Function()? _takeV2;

  /// Stops one of v2's, and makes it ours ([V2OnIos.pause]).
  final Future<void> Function(String id)? _pauseV2;

  /// Has no backup take a folder along ([keepFromBackupOnIos]).
  final Future<void> Function(String folder)? _keepFromBackup;
  final EngineLimits _limits;
  final DownloadsAtWork _atWork;

  final List<StreamSubscription<void>> _heard = [];
  SharedExecutor? _executor;
  Future<void>? _v2Taken;

  String get _path => engineFolderIn(_support, operatingSystem: 'ios');
  String get _streamPath => streamFolderIn(_support);

  @override
  Future<bool> hasFolder() async {
    await _atWork.othersAreGone;
    final isThere = await Directory(_path).exists();
    // At each start: a restored phone can have them without the mark.
    await _keepNotesFromBackup(makes: isThere);
    if (!isThere) return false;
    await _untilV2IsTaken();
    return true;
  }

  /// Whoever needs an executor asks here first, and looks at the rows only when
  /// it has one. Not before there is a folder: until then the rows of a backup
  /// from another phone are being stopped, and v2's are none of these.
  Future<void> _untilV2IsTaken() =>
      _v2Taken ??= _takeV2?.call() ?? Future.value();

  @override
  Future<String> installation() async {
    await _support.create(recursive: true);
    final name = await EngineFolder(
      const RealDisk(),
      _path,
    ).installation(appNameIn(_support, operatingSystem: 'ios'));
    await _keepNotesFromBackup(makes: true);
    await _untilV2IsTaken();
    return name;
  }

  /// Has no backup take along what is written down of a download, here and by
  /// the package. iOS marks only what is there, so this [makes] the folders
  /// before anything is written into them.
  Future<void> _keepNotesFromBackup({required bool makes}) async {
    final keep = _keepFromBackup;
    if (keep == null) return;
    await keepNotesFromBackup(_path, makes: makes, keep: keep);
    // Made only for the first stream.
    await keepNotesFromBackup(_streamPath, makes: false, keep: keep);
    await keepNotesOfPackageFromBackup(_support, makes: makes, keep: keep);
  }

  @override
  Future<void> sweep(Set<String> ids) async {
    final name = await installation();
    final disk = WatchedDisk(
      const RealDisk(),
      within: const Duration(seconds: 5),
    );
    for (final MapEntry(key: folder, value: isOurs)
        in (await _films()).entries) {
      await sweepParts(
        disk,
        folder: folder,
        installation: name,
        ids: ids,
        isOurs: isOurs,
      );
    }
  }

  @override
  Future<void> tidy() async =>
      tidyFilmFolders((await _films()).keys, await installation());

  @override
  Future<void> pauseV2(String id) async => _pauseV2?.call(id);

  /// The system can go on with a paused one, and has its part.
  @override
  bool get isForPaused => true;

  @override
  DownloadExecutor make() {
    if (_atWork.isOver) {
      throw StateError('Nothing is downloaded any more in this run.');
    }
    if (_executor case final old?) _atWork.remove(old.close);
    final documents = documentsBeside(_support);
    final executor = _executor = SharedExecutor(
      systemFolder: _path,
      streamFolder: _streamPath,
      documents: documents,
      system: PackageExecutor(
        system: _system(),
        folder: _path,
        documents: documents,
        asker: _asker(),
        isInternetThere: _isInternetThere,
        wordsOf: _wordsOf,
        progress: _progress,
        freeAt: _freeAt,
        limits: _limits,
        onFault: _onFault,
      ),
      streams: IsolateExecutor(
        folder: _streamPath,
        settings: _settings(),
        witnesses: internetWitnesses,
        limits: _limits,
        onFault: _onFault,
      ),
      makeStreamFolder: _makeStreamFolder,
      wordsOf: _wordsOf,
      progress: _progress,
      onFault: _onFault,
    );
    _atWork.add(executor.close);
    if (_heard.isEmpty) {
      _heard
        ..add(_changes.listen((_) => _executor?.configure(_settings())))
        ..add(_returns.listen((_) => _executor?.isBack()))
        ..add(
          _network().listen(
            (isThere) => _executor?.network(isThere: isThere),
            onError: (Object error) => talker.warning(
              'Downloads: the network is not followed (${error.runtimeType})',
            ),
          ),
        );
    }
    return executor;
  }

  /// Makes the folder of the streams, and has no backup take it along.
  Future<void> _makeStreamFolder() async {
    if (_keepFromBackup case final keep?) {
      await keepNotesFromBackup(_streamPath, makes: true, keep: keep);
    }
  }

  static void _onFault(String fault) => talker.warning(
    'Downloads: iOS met an error that nobody has thought of: $fault',
  );

  /// Closes the executor that is there, and hears nothing any more. What the
  /// system has goes on.
  void dispose() {
    if (_executor case final executor?) {
      _atWork
        ..remove(executor.close)
        ..leaves(executor.close());
    }
    for (final heard in _heard) {
      unawaited(heard.cancel());
    }
  }
}

/// iOS 26's own progress of a download, on the lock screen and in the Dynamic
/// Island (`ios/Runner/DownloadContinuedProcessingManager.swift`).
///
/// iOS begins one only while the app is in front, and an older one has none: it
/// is asked once each time that a download begins to run.
final class IosProgress implements SystemProgress {
  IosProgress([this._channel = channel]) {
    _channel.setMethodCallHandler(_onCall);
  }

  static const MethodChannel channel = MethodChannel(
    'dev.akash.skystream/download_continued_processing',
  );

  final MethodChannel _channel;
  final StreamController<SystemCancel> _cancelled =
      StreamController.broadcast();

  /// Those that have been shown since they began to run.
  final Set<String> _shown = {};

  @override
  Stream<SystemCancel> get cancelled => _cancelled.stream;

  /// Its answer lets iOS put the app to sleep, so it waits for the pause.
  Future<void> _onCall(MethodCall call) async {
    if (call.method != 'cancel') return;
    final id = switch (call.arguments) {
      {'taskId': final String id} => id,
      _ => null,
    };
    if (id == null || !_cancelled.hasListener) return;
    final paused = Completer<void>();
    _cancelled.add((
      id: id,
      isPaused: () {
        if (!paused.isCompleted) paused.complete();
      },
    ));
    await paused.future;
  }

  @override
  void show(
    String id,
    OrderWords words, {
    required int bytes,
    required int total,
    bool isAnew = false,
  }) => _call(_shown.add(id) || isAnew ? 'start' : 'update', {
    'taskId': id,
    'title': words.name,
    'subtitle': words.running,
    'bytes': bytes,
    'totalBytes': total,
  });

  @override
  void end(String id, OrderWords? words, {bool? isDone}) {
    if (!_shown.remove(id)) return;
    _call('end', {
      'taskId': id,
      'isDone': isDone ?? false,
      if (isDone != null && words != null) ...{
        'title': words.name,
        'subtitle': isDone ? words.finished : words.stopped,
      },
    });
  }

  @override
  void keepAwake({required bool isOn}) => _call('keepAwake', {'isOn': isOn});

  void _call(String method, Map<String, Object> arguments) => unawaited(
    _channel
        .invokeMethod<Object?>(method, arguments)
        .then<void>(
          (_) {},
          // It downloads all the same.
          onError: (Object error) => talker.warning(
            'Downloads: iOS does not show one (${error.runtimeType})',
          ),
        ),
  );

  void dispose() {
    _channel.setMethodCallHandler(null);
    unawaited(_cancelled.close());
  }
}

/// The app's [IosDownloads].
@Riverpod(keepAlive: true)
IosDownloads iosDownloads(Ref ref) {
  final support = ref.watch(appSupportDirectoryProvider);
  final names = ref.watch(dohResolverProvider);
  final files = ref.watch(savedFilesProvider);
  final space = ref.watch(freeSpaceProvider);
  final store = ref.watch(downloadRecordStoreProvider);
  final prefs = ref.watch(preferencesProvider);
  final asker = Asker.through(names);
  final progress = IosProgress();
  final returns = StreamController<void>.broadcast();
  final lifecycle = AppLifecycleListener(onResume: () => returns.add(null));
  final v2 = V2OnIos(
    store: store,
    importIsDone: ref.watch(v2ImporterProvider).peekDone,
    folders: () => v2DownloadFolders(support: support, prefs: prefs),
    saved: files.folders,
    running: runningOfV2OnIos,
    bytesOf: keptBytesOnIos,
    pauseThere: pauseOfV2OnIos,
    installedAt: () async => (await PackageInfo.fromPlatform()).installTime,
  );
  final downloads = IosDownloads(
    support: support,
    system: () => PackageDownloader(documents: documentsBeside(support)),
    asker: () => asker,
    isInternetThere: () => isInternetThere(ref.read(skyDioProvider)),
    network: networkChanges,
    films: () async => filmFolders(await files.folders()),
    settings: () => engineSettingsOf(
      prefs,
      names: names.settings,
      isWeakTv: false,
      isLowOnMemory: false,
    ),
    changes: engineSettingsChanges(prefs, names),
    returns: returns.stream,
    freeAt: (folder) async => (await space.at(folder)).free,
    progress: progress,
    takeV2: v2.take,
    pauseV2: v2.pause,
    keepFromBackup: keepFromBackupOnIos,
    wordsOf: (id) async {
      final record = await store.record(id);
      if (record == null) return null;
      return orderWordsFor(textsIn(ref.read(appLocaleProvider)), record);
    },
  );
  ref.onDispose(() {
    lifecycle.dispose();
    unawaited(returns.close());
    downloads.dispose();
    progress.dispose();
    asker.close();
  });
  return downloads;
}
