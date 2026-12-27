/// What all makers of our own engine have in common, whether it runs in the app
/// or without a screen (plans 5B, R3, and 5C, R3): where it keeps its files, and
/// which of the app's settings it follows.
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show mustCallSuper, protected;
import 'package:path/path.dart' as p;
import 'package:riverpod_annotation/riverpod_annotation.dart' show Ref;
import 'package:sky_data/sky_data.dart' show PrefKeys, Preferences;
import 'package:sky_downloads/sky_downloads.dart'
    show
        DownloadExecutor,
        EngineFolder,
        EngineLimits,
        ExecutorSettings,
        FileFound,
        RealDisk,
        Recipe,
        WatchedDisk,
        dropPartsFolder,
        sweepParts;
import 'package:sky_net/sky_net.dart' show DohResolver, DohSettings;
import 'package:skystream/common/data/data_providers.dart'
    show appSupportDirectoryProvider, preferencesProvider;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/downloads/download_executor.dart';
import 'package:skystream/common/downloads/download_folder.dart'
    show filmFolders;
import 'package:skystream/common/downloads/downloads_at_work.dart';
import 'package:skystream/common/downloads/saved_files.dart'
    show savedFilesProvider;
import 'package:skystream/common/net/net_providers.dart'
    show dohResolverProvider;
import 'package:skystream/core/logger/app_logger.dart' show talker;

/// The folder of our own engine, with a recipe and a journal for each unfinished
/// film. [support] is the app's support folder.
///
/// On Android it lies where no backup gets at it: a recipe holds a link, and a
/// part never comes along to another phone.
String engineFolderIn(Directory support, {String? operatingSystem}) =>
    (operatingSystem ?? Platform.operatingSystem) == 'android'
    ? p.join(p.dirname(support.path), 'no_backup', _folder)
    : p.join(support.path, _folder);

const String _folder = 'download_engine';

/// What the app is called in the name of an installation
/// ([EngineFolder.installation]): the name of its own folder on this system. The
/// preview app has another one, and so has another user of the device.
String appNameIn(Directory support, {String? operatingSystem}) {
  final own = (operatingSystem ?? Platform.operatingSystem) == 'android'
      ? p.dirname(support.path)
      : support.path;
  final name = p
      .basename(own)
      .replaceAll(RegExp('[^A-Za-z0-9._-]+'), '-')
      .replaceFirst(RegExp('^[^A-Za-z0-9]+'), '');
  return name.isEmpty ? 'app' : name.substring(0, name.length.clamp(1, 100));
}

/// Deletes the hidden folder with the parts of this [installation] in each of
/// the [folders], when nothing is in it.
Future<void> tidyFilmFolders(
  Iterable<String> folders,
  String installation,
) async {
  final disk = WatchedDisk(
    const RealDisk(),
    within: const Duration(seconds: 5),
  );
  for (final folder in folders) {
    await dropPartsFolder(disk, folder: folder, installation: installation);
  }
}

/// Makes our own engine, and tells it when a setting changes.
abstract base class EngineHome implements ExecutorMaker {
  EngineHome({
    required this._support,
    required this._settings,
    required this._changes,
    required this._films,
    DownloadsAtWork? atWork,
  }) : atWork = atWork ?? DownloadsAtWork.app;

  final Directory _support;

  /// The settings as they are now.
  final ExecutorSettings Function() _settings;

  /// An event each time that they may have changed. It is first listened to when
  /// there is an engine.
  final Stream<void> _changes;

  /// The folders that films lie in ([filmFolders]).
  final Future<Map<String, bool>> Function() _films;

  @protected
  final DownloadsAtWork atWork;

  final List<StreamSubscription<void>> _heard = [];
  DownloadExecutor? _engine;

  /// The engine's own folder.
  @protected
  String get path => engineFolderIn(_support);

  @protected
  ExecutorSettings get settings => _settings();

  /// The engine that was made last.
  @protected
  DownloadExecutor? get engine => _engine;

  /// A new one.
  @protected
  DownloadExecutor makeEngine();

  /// What else it follows, from the first engine on.
  @protected
  List<StreamSubscription<void>> follow() => const [];

  /// A setting may have changed.
  @protected
  @mustCallSuper
  void onChange() => _engine?.configure(settings);

  @override
  Future<bool> hasFolder() async {
    await atWork.othersAreGone;
    final folder = Directory(path);
    if (await folder.exists()) return true;
    // Android makes the one above when it is first asked for it, which nobody
    // may have done yet.
    await folder.parent.create(recursive: true);
    return false;
  }

  @override
  Future<String> installation() async {
    await Directory(path).parent.create(recursive: true);
    return EngineFolder(
      const RealDisk(),
      path,
    ).installation(appNameIn(_support));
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
    // What was removed while its card was out: it can lie in a folder that no
    // film goes to any more.
    final own = EngineFolder(disk, path);
    for (final MapEntry(key: id, value: folder) in (await own.away()).entries) {
      // Its download can live on in another folder, or be back in this one.
      final isBack = switch ((await own.known(id)).recipe) {
        FileFound(value: Recipe(:final place)) => p.equals(
          place.folder,
          folder,
        ),
        _ => false,
      };
      final isGone = await sweepParts(
        disk,
        folder: folder,
        installation: name,
        ids: isBack ? ids : ids.difference({id}),
        isOurs: false,
      );
      if (isGone) await own.forgetAway(id);
    }
  }

  @override
  Future<void> tidy() async =>
      tidyFilmFolders((await _films()).keys, await installation());

  @override
  bool get isForPaused => false;

  @override
  DownloadExecutor make() {
    if (atWork.isOver) {
      throw StateError('Nothing is downloaded any more in this run.');
    }
    if (_engine case final old?) atWork.remove(old.close);
    final engine = _engine = makeEngine();
    atWork.add(engine.close);
    if (_heard.isEmpty) {
      _heard
        ..add(_changes.listen((_) => onChange()))
        ..addAll(follow());
    }
    return engine;
  }

  /// Closes the engine that is there, and hears nothing any more.
  void dispose() {
    if (_engine case final engine?) {
      atWork
        ..remove(engine.close)
        ..leaves(engine.close());
    }
    for (final subscription in _heard) {
      unawaited(subscription.cancel());
    }
  }

  @protected
  static void onFault(String fault) => talker.warning(
    'Downloads: the engine met an error that nobody has thought of: $fault',
  );
}

/// What each [EngineHome] of the app is made with.
({
  Directory support,
  ExecutorSettings Function() settings,
  Stream<void> changes,
  Future<Map<String, bool>> Function() films,
})
engineHomeOf(Ref ref) {
  final prefs = ref.watch(preferencesProvider);
  final names = ref.watch(dohResolverProvider);
  final facts = ref.watch(deviceFactsProvider);
  final files = ref.watch(savedFilesProvider);
  return (
    support: ref.watch(appSupportDirectoryProvider),
    settings: () => engineSettingsOf(
      prefs,
      names: names.settings,
      isWeakTv: facts.isTvLow,
      isLowOnMemory: facts.osLowRamFlag,
    ),
    changes: engineSettingsChanges(prefs, names),
    films: () async => filmFolders(await files.folders()),
  );
}

/// What the engine follows of a person's settings. A number that was saved can be
/// any.
///
/// A device that calls itself [isLowOnMemory] loads one film at a time over one
/// connection, whatever was saved (plan 5C, R8). Settings says so beside the
/// numbers.
ExecutorSettings engineSettingsOf(
  Preferences prefs, {
  required DohSettings names,
  required bool isWeakTv,
  required bool isLowOnMemory,
  EngineLimits limits = const EngineLimits(),
}) => ExecutorSettings(
  filmsAtOnce: isLowOnMemory
      ? 1
      : prefs.peek(PrefKeys.downloadConcurrency).clamp(1, 10),
  connections: isLowOnMemory
      ? 1
      : prefs.peek(PrefKeys.downloadChunks).clamp(1, 8),
  connectionsInAll: isWeakTv
      ? limits.connectionsInAllOnWeakTv
      : limits.connectionsInAll,
  aheadBytes: isWeakTv ? limits.aheadBytesOnWeakTv : null,
  names: names,
);

/// An event each time that something changes which [engineSettingsOf] reads.
Stream<void> engineSettingsChanges(Preferences prefs, DohResolver names) =>
    Stream.multi((listener) {
      final heard = [
        for (final each in <Stream<void>>[
          prefs.watch(PrefKeys.downloadConcurrency),
          prefs.watch(PrefKeys.downloadChunks),
          names.settingsChanges,
        ])
          each.listen(listener.add),
      ];
      listener.onCancel = () => [for (final each in heard) each.cancel()].wait;
    });
