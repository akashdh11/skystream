import 'dart:async' show TimeoutException;

import 'package:flutter/foundation.dart' show TargetPlatform;
import 'package:flutter/widgets.dart' show Locale;
import 'package:path/path.dart' as p;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_data/sky_data.dart'
    show
        ImportStatus,
        Preferences,
        Profile,
        ProfileNames,
        ProfilesToErase,
        SecureStorePress,
        clearUserData;
import 'package:skystream/app/storage/app_caches.dart' show appCachesProvider;
import 'package:skystream/app/storage/data_fates.dart'
    show Fate, isKeptCopy, secretFates, settingsAfterReset, v2BoxFates;
import 'package:skystream/common/data/data_providers.dart'
    show
        DatabaseCloses,
        appDatabaseProvider,
        appSupportDirectoryProvider,
        secureStoreProvider,
        v2ImporterProvider;
import 'package:skystream/common/data/legacy_prefs_source.dart'
    show forgetV2Dns;
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show crashStoreProvider;
import 'package:skystream/common/profiles/last_restore.dart' show LastRestore;
import 'package:skystream/common/profiles/profiles.dart'
    show profileEraserProvider, profileStoreProvider;
import 'package:skystream/core/logger/app_logger.dart' show clearAppLog, talker;

part 'app_reset.g.dart';

/// What became of a reset.
enum ResetOutcome {
  /// What it clears is gone.
  done,

  /// Nothing was changed: the data couldn't be cleared, and that comes first.
  refused,

  /// The data is gone, and something beside it is not. Or the database didn't
  /// say in time whether it is.
  partly,
}

/// Starting over, as Settings asks for it (plan 6F, R8). There is one for the
/// launch, start-up's, because it takes the app's root down and mounts it again.
class AppReset {
  /// Starts over through [clearData], which gets the language to say so in.
  AppReset({required Future<void> Function(Locale locale) clearData})
    : _clearData = clearData;

  final Future<void> Function(Locale locale) _clearData;
  bool _running = false;

  /// What became of it, until the app that started afterwards has said so.
  ResetOutcome? _outcome;

  /// Clears the settings, favorites, history and searches, and starts the app
  /// again. "Clearing…" shows meanwhile, in [locale]. A second call before that
  /// shows does nothing, and afterwards there is nothing to press.
  Future<void> clearData(Locale locale) async {
    if (_running) return;
    _running = true;
    try {
      await _clearData(locale);
    } finally {
      _running = false;
    }
  }

  /// Keeps [outcome] for the app that starts next.
  void leave(ResetOutcome outcome) => _outcome = outcome;

  /// What a reset left to be told, once.
  ResetOutcome? take() {
    final outcome = _outcome;
    _outcome = null;
    return outcome;
  }
}

/// The launch's [AppReset]. Start-up overrides it. Without that nothing can be
/// reset, and there is nothing to tell.
@Riverpod(keepAlive: true)
AppReset appReset(Ref ref) => AppReset(
  clearData: (_) async =>
      throw UnimplementedError('appResetProvider is overridden at start-up'),
);

/// Clears what the person has gathered and set, while no root of the app is
/// mounted (plan 6F, R8 and R10). It never fails: the answer says what became of
/// it.
///
/// - **First it waits for the root that is gone,** whose database still writes
///   until it is closed, and whose engine for CloudStream is a process of its
///   own on a desktop: [patience] at most, longer than that engine takes to be
///   ended by force. When one doesn't end, nothing is changed.
/// - **Then the data goes, all of it or none.** A database that hasn't answered
///   within four times [limit] may do either still, so nothing else is begun
///   then. Everything after that is by name, so a reset that is cut off is done
///   again by pressing it again. Each step has [limit], or a few times that, and
///   each cache twice it: one that never ends leaves a rest, and not a person
///   before "Clearing…" for good.
/// - **It works on the app's own stores,** made with [overrides], the root's,
///   in a container without a widget, which is the first profile's
///   (`ProfileChoice`). Nothing else is running then.
/// - **The other profiles go whole,** with their files and sign-ins. They are
///   noted before the data goes, so that the next start finishes what a reset that
///   was cut off, or a store that was locked, has left (`ProfileStore.eraseLeft`).
/// - **The first one's sign-ins stay,** unless it has a PIN and isn't the one
///   that is open ([openId]): whoever starts over doesn't get at them that way.
///   The PIN goes after them.
Future<ResetOutcome> clearAppData({
  required List<Override> overrides,
  required Preferences settings,
  required DatabaseCloses closes,
  required TargetPlatform platform,
  String openId = Profile.firstId,
  Duration patience = const Duration(seconds: 25),
  Duration limit = const Duration(seconds: 15),
}) async {
  if (!await closes.settle(patience)) {
    talker.warning('Reset: the app did not come to rest; nothing is changed');
    return ResetOutcome.refused;
  }
  // With it, the reset could be undone, sign-ins and all.
  LastRestore.forget();
  final container = ProviderContainer(overrides: overrides);
  try {
    final (:others, :isFirstLocked) = await _profiles(container, limit);
    final isShutOut = isFirstLocked && openId != Profile.firstId;
    try {
      // Their rows go with the data, and what they have goes after it.
      await settings.noteErase(others).timeout(limit);
    } on Object catch (error) {
      talker.warning('Reset: the others are not noted (${error.runtimeType})');
    }
    try {
      await clearUserData(
        container.read(appDatabaseProvider),
        keepsLock: isShutOut,
      ).timeout(limit * 4);
    } on TimeoutException {
      // It may still get through, so this can't say that nothing was changed.
      talker.warning('Reset: the database did not answer');
      return ResetOutcome.partly;
    } on Object catch (error) {
      talker.warning('Reset: the data stays as it is (${error.runtimeType})');
      return ResetOutcome.refused;
    }
    var all = true;
    Future<void> step(
      String what,
      Future<void> Function() work, {
      int? times = 1,
    }) async {
      try {
        final done = work();
        await (times == null ? done : done.timeout(limit * times));
      } on Object catch (error) {
        all = false;
        talker.warning(
          'Reset: $what: not everything is cleared (${error.runtimeType})',
        );
      }
    }

    // Before the others: what they have to say is for the new log.
    await step('the log', clearAppLog);
    await step('crashes', () async {
      if (!await container.read(crashStoreProvider).clear()) all = false;
    });
    // A key ring that was left locked may be open by now: once for them all.
    final secrets = container.read(secureStoreProvider)..askAgain();
    final erase = container.read(profileEraserProvider);
    for (final id in others) {
      await step('another profile', () => erase(id));
    }
    if (isShutOut) {
      await step(
        'the first profile',
        () => container.read(profileStoreProvider).forget(Profile.firstId),
      );
    }
    // The limit is the settings' own: they are everybody's again after it.
    await step(
      'settings',
      () => _clearSettings(settings, platform, limit),
      times: 3,
    );
    // After ours, which say from now on that it is off: without them the next
    // start would copy these once more.
    await step('the settings of v2', forgetV2Dns);
    for (final MapEntry(key: name, value: fate) in secretFates.entries) {
      if (fate != Fate.cleared) continue;
      // Not while the settings are held: a password's plain copy lies there.
      await step('passwords', () => secrets.delete(name));
    }
    await step('what v2 left', () async {
      // The rest of an import that isn't done still needs them.
      final importer = container.read(v2ImporterProvider);
      if (await importer.status() != ImportStatus.done) {
        all = false;
        return;
      }
      await importer.forget({
        for (final MapEntry(key: box, value: fate) in v2BoxFates.entries)
          if (fate == Fate.cleared) box,
      });
    });
    // Each has a limit of its own, so that one that never ends keeps no other,
    // and together they need none.
    await step('caches', () async {
      final caches = container.read(appCachesProvider);
      if (!await caches.clear(limit: limit * 2)) all = false;
    }, times: null);
    return all ? ResetOutcome.done : ResetOutcome.partly;
  } finally {
    container.dispose();
    await closes.settle(patience);
  }
}

/// The profiles beside the first, by the list of them and by the files: a reset
/// that was cut off has left some without a row, maybe. And whether the first has
/// a PIN, which counts as yes where nobody can say. Each question has [limit].
Future<({Set<String> others, bool isFirstLocked})> _profiles(
  ProviderContainer container,
  Duration limit,
) async {
  final others = <String>{};
  var isFirstLocked = true;
  Future<void> find(Future<Iterable<String>> Function() ids) async {
    try {
      others.addAll(await ids().timeout(limit));
    } on Object catch (error) {
      // The database says so itself, next.
      talker.warning(
        'Reset: not every profile is known (${error.runtimeType})',
      );
    }
  }

  await find(() async {
    final all = await container.read(profileStoreProvider).list();
    isFirstLocked = all.any((profile) => profile.isFirst && profile.hasPin);
    return all.map((profile) => profile.id);
  });
  await find(
    () async => [
      await for (final entry
          in container.read(appSupportDirectoryProvider).list())
        ?ProfileNames.ofFile(p.basename(entry.path)),
    ],
  );
  return (
    others: others..remove(Profile.firstId),
    isFirstLocked: isFirstLocked,
  );
}

/// Writes over [settings] what a reset leaves of them. Nobody else's write gets
/// through meanwhile, one from the root that is gone neither, but for a sign-in's
/// that stays. One that fails doesn't keep the others: the first failure is
/// thrown at the end.
Future<void> _clearSettings(
  Preferences settings,
  TargetPlatform platform,
  Duration limit,
) => settings.alone(open: isKeptCopy, patience: limit, limit: limit, (
  write,
) async {
  (Object, StackTrace)? failure;
  final after = settingsAfterReset(settings.names, platform: platform);
  for (final MapEntry(key: name, :value) in after.entries) {
    try {
      await write(name, value);
    } on Object catch (error, stack) {
      failure ??= (error, stack);
    }
  }
  if (failure case (final error, final stack)) {
    Error.throwWithStackTrace(error, stack);
  }
});
