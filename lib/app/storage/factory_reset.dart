import 'dart:async';
import 'dart:io' show Directory;

import 'package:flutter/foundation.dart' show TargetPlatform;
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_torrent_server/flutter_torrent_server_platform_interface.dart'
    show FlutterTorrentServerPlatform;
import 'package:permission_handler/permission_handler.dart' as system;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_data/sky_data.dart'
    show FlutterSecureStore, Preferences, SecureKeys, SecureStore;
import 'package:skystream/app/diagnostics/exit_reason_reader.dart'
    show diagnosticsChannel;
import 'package:skystream/app/storage/app_caches.dart' show clearFilmCache;
import 'package:skystream/app/storage/own_files.dart' show OwnFiles;
import 'package:skystream/app/storage/reset_note.dart'
    show ResetNote, ResetNoteFile;
import 'package:skystream/common/downloads/erase_unfinished.dart'
    show eraseUnfinishedDownloads;
import 'package:skystream/core/logger/app_logger.dart' show talker;

part 'factory_reset.g.dart';

/// What is in the way of a Factory Reset.
enum ResetObstacle {
  /// The unfinished downloads couldn't be deleted. The rest can go without them.
  downloads,

  /// The system's store of the sign-ins is locked, or says nothing. The rest can
  /// go without them.
  signIns,

  /// Nothing can be written to the app's folder, so nothing is deleted: a reset
  /// that is cut off couldn't be finished.
  storage,

  /// Android didn't delete the app's data. Its own page for the app can.
  system,
}

/// Deletes everything the app keeps on the device and ends the app, as Settings
/// and the pages of a failed start ask for it (plan 6F, R11 to R13).
///
/// Neither of its two parts ever fails: what goes wrong is an obstacle.
abstract interface class FactoryReset {
  /// Finds out whether it can work, and changes nothing. Where the app deletes its
  /// own data, the store of the sign-ins has to answer, and the app's folder has
  /// to be its own and take a note.
  ///
  /// Null when [finish] may follow. [passed] are the obstacles that a person has
  /// decided to go past.
  Future<ResetObstacle?> prepare(Set<ResetObstacle> passed);

  /// Deletes the unfinished downloads, whose parts lie outside the app's folders,
  /// then the rest, and ends the app. There is no way back from here on. It comes
  /// back only with what was in the way, but for what is [passed]. [locale] is
  /// what the person reads: the app may be gone while it works.
  Future<ResetObstacle> finish(
    Locale locale, {
    Set<ResetObstacle> passed = const {},
  });

  /// Opens the page the system has for the app, for [ResetObstacle.system].
  Future<void> openAppSettings();
}

/// The launch's [FactoryReset]. Start-up overrides it: a reset may have to take
/// the app's root down.
@Riverpod(keepAlive: true)
FactoryReset factoryReset(Ref ref) =>
    throw UnimplementedError('factoryResetProvider is overridden at start-up');

/// What a Factory Reset asks of the device and of the rest of the app. Every
/// default is a top-level or static function, so that the default is a constant.
final class FactoryResetParts {
  const FactoryResetParts({
    this.eraseDownloads = eraseUnfinishedDownloads,
    this.stopTorrents = _stopTorrents,
    this.clearFilms = clearFilmCache,
    this.store = FlutterSecureStore.new,
    this.files = OwnFiles.ofThisDevice,
  });

  /// Stops the unfinished downloads and deletes their parts, which lie outside
  /// the app's folders, by what `support` and `prefs` know of them; `prefs` is
  /// null while the settings don't open. False when some are still there.
  final Future<bool> Function({
    required Directory support,
    required Preferences? prefs,
  })
  eraseDownloads;

  /// Ends TorrServer for good. On a desktop it is a program of its own, which has
  /// its databases in the app's folder and may still be at work when the app has
  /// ended.
  final Future<void> Function() stopTorrents;

  /// Empties what the player's engine keeps of films outside the app's folders.
  final Future<void> Function() clearFilms;

  /// The platform's own store of the sign-ins. `AppSecrets` stands in front of
  /// it in the app, and counts a deletion that was refused as done.
  final SecureStore Function() store;

  /// The app's files on this device.
  final Future<OwnFiles> Function(Directory support, TargetPlatform platform)
  files;
}

Future<void> _stopTorrents() =>
    FlutterTorrentServerPlatform.instance.shutDown();

/// Deletes the unfinished downloads and their parts, [erase], with which every
/// reset begins. False when that failed, or took longer than [limit].
Future<bool> eraseDownloads(
  Future<bool> Function() erase, {
  Duration limit = const Duration(seconds: 15),
}) async {
  try {
    return await erase().timeout(limit);
  } on Object catch (error) {
    talker.warning(
      'Factory Reset: the unfinished downloads are still there '
      '(${error.runtimeType})',
    );
    return false;
  }
}

/// Android's: the system deletes everything private of the app at once and ends
/// it, as "Clear data" on its own page for the app does
/// (`ActivityManager.clearApplicationUserData`, made "for apps with reset-data
/// functionality"). Nothing the app deletes by hand gets as far: what an
/// extension has stored for itself lives on in the process, and is written back.
final class SystemReset implements FactoryReset {
  /// [erase] deletes the unfinished downloads. Android has [patience] to end the
  /// app once it has said yes.
  SystemReset({
    required Future<bool> Function() erase,
    this.erasesWithin = const Duration(seconds: 40),
    this.patience = const Duration(seconds: 10),
  }) : _erase = erase;

  final Future<bool> Function() _erase;

  /// How long the downloads may take. The engine that goes on without the app
  /// has 16 seconds of it to end (`eraseUnfinishedDownloads`).
  final Duration erasesWithin;

  /// How long the app waits for its end.
  final Duration patience;

  @override
  Future<ResetObstacle?> prepare(Set<ResetObstacle> passed) async => null;

  @override
  Future<ResetObstacle> finish(
    Locale locale, {
    Set<ResetObstacle> passed = const {},
  }) async {
    if (!passed.contains(ResetObstacle.downloads) &&
        !await eraseDownloads(_erase, limit: erasesWithin)) {
      return ResetObstacle.downloads;
    }
    try {
      final begun = await diagnosticsChannel
          .invokeMethod<bool>('clearAppData')
          .timeout(patience);
      if (begun ?? false) await Future<void>.delayed(patience);
      talker.warning(
        'Factory Reset: Android ${begun ?? false ? 'said yes and left the app '
                  'running' : 'said no'}',
      );
    } on Object catch (error) {
      talker.warning(
        'Factory Reset: Android gave no answer (${error.runtimeType})',
      );
    }
    return ResetObstacle.system;
  }

  @override
  Future<void> openAppSettings() async {
    try {
      await system.openAppSettings();
    } on Object catch (error) {
      talker.warning(
        "Factory Reset: Android's page for the app didn't open "
        '(${error.runtimeType})',
      );
    }
  }
}

/// The reset of iPhone, iPad and the desktops, where the app deletes its own data
/// and ends (plan 6F, R12).
///
/// **It hangs on a note in the support folder** ([ResetNoteFile]). Before that is
/// written nothing of the app's own has changed. From then on every start deletes
/// what is there before anything opens it, until one has got through. So a reset
/// may be cut off anywhere, and what is written behind its back, or held by
/// somebody, goes at the next start.
final class OwnReset implements FactoryReset {
  /// [erase] deletes the unfinished downloads, [store] is the platform's own
  /// secure store, and [note] lies in the support folder. [settings] gives the
  /// names of the settings, as far as they are open. [files] fails when the
  /// app's folders aren't its own. [end] takes the app down, deletes its files and
  /// ends it.
  OwnReset({
    required Future<bool> Function() erase,
    required SecureStore store,
    required ResetNoteFile note,
    required Future<void> Function() files,
    required Future<Never> Function(Locale locale) end,
    Iterable<String> Function() settings = _none,
    this.patience = const Duration(seconds: 10),
  }) : _erase = erase,
       _store = store,
       _note = note,
       _files = files,
       _settings = settings,
       _end = end;

  static Iterable<String> _none() => const [];

  final Future<bool> Function() _erase;
  final SecureStore _store;
  final ResetNoteFile _note;
  final Future<void> Function() _files;
  final Iterable<String> Function() _settings;
  final Future<Never> Function(Locale locale) _end;

  /// How long one answer of the store is waited for: a person may have to unlock
  /// it first.
  final Duration patience;

  /// Whether the store has answered, so that it may be asked to delete.
  bool _answers = false;

  @override
  Future<ResetObstacle?> prepare(Set<ResetObstacle> passed) async {
    _answers = false;
    if (!passed.contains(ResetObstacle.signIns) && !await _asked()) {
      return ResetObstacle.signIns;
    }
    try {
      await _files();
      await _note.tryOut();
    } on Object catch (error) {
      return _unwritten(error);
    }
    return null;
  }

  /// Asks the store for one name. False when it is shut.
  Future<bool> _asked() async {
    try {
      await _store.read(SecureKeys.all.first).timeout(patience);
      _answers = true;
    } on Object catch (error) {
      talker.warning(
        'Factory Reset: the store of the sign-ins said ${error.runtimeType}',
      );
      if (_isShut(error)) return false;
      // It is broken, or not there at all, as on a Mac whose build may not use
      // it. Nobody can mend that here, and the names stay owed.
      _answers = true;
    }
    return true;
  }

  ResetObstacle _unwritten(Object error) {
    talker.warning(
      'Factory Reset: nothing can be written (${error.runtimeType})',
    );
    return ResetObstacle.storage;
  }

  @override
  Future<ResetObstacle> finish(
    Locale locale, {
    Set<ResetObstacle> passed = const {},
  }) async {
    if (!passed.contains(ResetObstacle.downloads) &&
        !await eraseDownloads(_erase)) {
      return ResetObstacle.downloads;
    }
    final Set<String> owed;
    try {
      owed = await _note.signIns(settings: _settings());
      await _note.write(ResetNote.clearing({...owed}));
    } on Object catch (error) {
      return _unwritten(error);
    }
    if (_answers) await _deleteSignIns(owed);
    try {
      await _note.write(ResetNote.clearing(owed));
    } on Object {
      // The one that is there owes them all. One too many is no harm.
    }
    return _end(locale);
  }

  /// Deletes the sign-ins one by one. One that gets no answer is the last to be
  /// asked.
  ///
  /// Those that are gone stay in [owed] all the same: the app still runs, and a
  /// sign-in that is being renewed right now puts its new pair there afterwards.
  /// The next start deletes them once more. Only a store that can't have any of
  /// ours owes nothing.
  Future<void> _deleteSignIns(Set<String> owed) async {
    for (final name in owed.toList()) {
      try {
        await _store.delete(name).timeout(patience);
      } on TimeoutException {
        return;
      } on Object catch (error) {
        if (_isNotOurs(error)) owed.remove(name);
      }
    }
  }

  /// Whether the store is locked, or says nothing: a person can change that.
  static bool _isShut(Object error) =>
      error is TimeoutException ||
      _says(error, 'KeyringLocked') ||
      _says(error, '$_interactionNotAllowed');

  /// Whether the store holds nothing of this app's, and never did: a build that
  /// isn't signed for the key chain (`errSecMissingEntitlement`).
  static bool _isNotOurs(Object error) => _says(error, '-34018');

  /// `errSecInteractionNotAllowed`: the key chain is locked.
  static const int _interactionNotAllowed = -25308;

  static bool _says(Object error, String what) =>
      error is PlatformException &&
      '${error.code} ${error.message} ${error.details}'.contains(what);

  @override
  Future<void> openAppSettings() async {}
}
