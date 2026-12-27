import 'dart:io' show Platform, gzip;
import 'dart:isolate' show Isolate;
import 'dart:typed_data' show BytesBuilder, Uint8List;

import 'package:flutter/foundation.dart' show immutable, visibleForTesting;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_data/sky_data.dart';
import 'package:skystream/common/app_info/app_version.dart' show readAppVersion;
import 'package:skystream/common/data/data_providers.dart'
    show secureStoreProvider;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/extensions/extensions_after_merge.dart'
    show extensionsAfterMergeProvider;
import 'package:skystream/common/profiles/last_restore.dart' show LastRestore;
import 'package:skystream/common/profiles/profiles.dart'
    show portableRecordsProvider, profileStoreProvider;
import 'package:skystream/features/backup/application/backup_contents.dart';

part 'backups.g.dart';

/// A backup that was made: its bytes, and whether a sign-in or a key is missing
/// in it because the device's store didn't give it.
typedef BackupMade = ({Uint8List bytes, bool isShort});

/// A profile with a PIN was to be read or changed, and nobody has given it.
final class ProfileIsLocked implements Exception {
  /// Says so.
  const ProfileIsLocked();
}

/// What of a backup goes back, and how.
@immutable
final class RestoreChoice {
  /// The [parts], of the profiles in [profiles], over what is here when it
  /// [replaces], else beside it.
  const RestoreChoice({
    required this.parts,
    required this.profiles,
    required this.replaces,
  });

  /// The parts that are ticked.
  final Set<BackupPart> parts;

  /// The ids of the profiles that are ticked. The others stay as they are.
  final Set<String> profiles;

  /// Whether it is as the backup says afterwards. Else the newer one stands.
  final bool replaces;
}

/// Makes backups, opens them, puts them back, and takes that back.
@Riverpod(keepAlive: true)
Backups backups(Ref ref) => Backups(
  records: ref.watch(portableRecordsProvider),
  profiles: ref.watch(profileStoreProvider),
  secrets: ref.watch(secureStoreProvider),
  system: _systemOf(isTv: ref.watch(deviceFactsProvider).isTv),
  version: readAppVersion,
  merged: (outcome) => ref.read(extensionsAfterMergeProvider).take(outcome),
);

BackupSystem? _systemOf({required bool isTv}) =>
    switch (Platform.operatingSystem) {
      'android' => isTv ? BackupSystem.androidTv : BackupSystem.android,
      'ios' => BackupSystem.ios,
      'macos' => BackupSystem.macos,
      'windows' => BackupSystem.windows,
      'linux' => BackupSystem.linux,
      _ => null,
    };

/// The last restore, or null when there is none to undo.
@Riverpod(keepAlive: true)
LastRestore? lastRestore(Ref ref) {
  final kept = LastRestore.last;
  kept.addListener(ref.invalidateSelf);
  ref.onDispose(() => kept.removeListener(ref.invalidateSelf));
  return kept.value;
}

/// See [backupsProvider]. Everything that takes a while on purpose, or for its
/// size, runs beside the app.
final class Backups {
  /// Over the [records] of the [profiles] here.
  ///
  /// **Whoever wants something of a profile with a PIN has given it before.**
  /// Each of these is told the ids of those in `unlocked`, asks the store which
  /// have a PIN now, and fails with [ProfileIsLocked] for any other: else a backup
  /// could show what somebody watches, or put another PIN in the place of theirs.
  Backups({
    required this._records,
    required this._profiles,
    required this._secrets,
    required this._system,
    required this._version,
    this._merged,
    @visibleForTesting this._run = Isolate.run,
    @visibleForTesting this._now = DateTime.now,
    @visibleForTesting this._mostRecords = kBackupMostRecords,
  });

  final PortableRecords _records;
  final ProfileStore _profiles;
  final SecureStore _secrets;
  final BackupSystem? _system;
  final Future<String> Function() _version;

  /// Told once of each restore and each undo that went through, also when the
  /// page is gone by then: it brings the extensions that are wanted now.
  final void Function(MergeOutcome outcome)? _merged;
  final RunInWorker _run;
  final DateTime Function() _now;
  final int _mostRecords;

  /// How the names of the files end.
  static const String ending = '.skybackup';

  /// What a file is for the system: nothing that another app opens.
  static const String mimeType = 'application/octet-stream';

  /// What a file is called that is made now, as "SkyStream backup
  /// 2026-12-27.skybackup".
  String newName() {
    final now = _now();
    String two(int number) => '$number'.padLeft(2, '0');
    return 'SkyStream backup ${now.year}-${two(now.month)}-${two(now.day)}'
        '$ending';
  }

  /// Makes a backup of everything that the [profiles] have and of what all of
  /// them share, sealed with [password] where there is one. Fails with a
  /// [BackupFileException] for more than [open] would take back.
  Future<BackupMade> make({
    required Set<String> profiles,
    required Set<String> unlocked,
    String? password,
  }) async {
    await _checkPins(profiles, unlocked);
    if (password != null) _secrets.askAgain();
    final now = _now();
    final (:lines, :count, :isShort) = await _read(
      password == null ? PortableScope.openFile : PortableScope.sealedFile,
      now: now,
      profiles: profiles,
    );
    if (count > _mostRecords) {
      throw const BackupFileException(BackupFault.tooLarge);
    }
    final about = BackupAbout(
      madeAt: now,
      system: _system,
      version: await _version(),
      isShort: isShort,
    ).toJson();
    return (
      bytes: await _run(_writing(about, lines, password)),
      isShort: isShort,
    );
  }

  /// Opens the file with [bytes], or fails with a [BackupFileException].
  Future<BackupContents> open(Uint8List bytes, {String? password}) =>
      _run(_opening(bytes, password));

  /// Puts back what [choice] says of [contents], and keeps what was here before
  /// ([LastRestore]), unless nothing changed. It replaces nothing where [contents] isn't whole. When it
  /// fails, some of it may be back: the undo is there then too, and another try
  /// leaves it good.
  Future<MergeOutcome> restore(
    BackupContents contents,
    RestoreChoice choice, {
    required Set<String> unlocked,
  }) async {
    await _checkPins(choice.profiles, unlocked);
    _secrets.askAgain();
    final now = _now();
    final kinds = BackupPart.kindsOf(choice.parts);
    final here = await _whatIsHere(kinds, choice.profiles, now);
    final broken = switch (LastRestore.last.value) {
      final last? when last.isUnfinished => last,
      _ => null,
    };
    LastRestore.keep(here);
    final outcome = await _records.restore(
      contents.records(),
      kinds: kinds,
      profiles: choice.profiles,
      replaces: choice.replaces && contents.isWhole,
      // As far as this one doesn't write them, they are the person's own.
      signedIn: broken?.signedIn ?? const {},
      now: now,
    );
    if (broken == null && _isNothing(outcome)) {
      LastRestore.forget();
    } else if (LastRestore.last.value case final last?) {
      LastRestore.keep(last.copyWith(isUnfinished: false));
    }
    _merged?.call(outcome);
    return outcome + MergeOutcome(unknown: contents.unknown);
  }

  /// Whether there is nothing to take back after [outcome].
  static bool _isNothing(MergeOutcome outcome) =>
      outcome.changed + outcome.removed == 0 &&
      outcome.added.values.every((count) => count == 0) &&
      !outcome.haveSecretsChanged &&
      !outcome.haveRepositoriesChanged;

  /// What is here of [kinds], for [profiles] and for nobody, as it is to be kept
  /// before a restore changes it.
  ///
  /// Where the restore before, or its undo, broke off, what is here is half of
  /// one thing and half of another. So what was kept then stays as it is, and
  /// only what it doesn't cover is taken from here.
  Future<LastRestore> _whatIsHere(
    Set<PortableKind> kinds,
    Set<String> profiles,
    DateTime now,
  ) async {
    final broken = switch (LastRestore.last.value) {
      final last? when last.isUnfinished => last,
      _ => null,
    };
    final allKinds = {...kinds, ...?broken?.kinds};
    final allProfiles = {...profiles, ...?broken?.profiles};
    final (:lines, count: _, :isShort) = await _read(
      PortableScope.sealedFile,
      now: now,
      profiles: allProfiles,
      kinds: allKinds,
      except: broken,
    );
    const secret = PortableKind.secret;
    // A store that is shut now doesn't matter where they were read before.
    final areKept =
        broken != null &&
        broken.kinds.contains(secret) &&
        broken.profiles.containsAll(profiles);
    final leavesSecrets =
        (broken?.leavesSecrets ?? false) ||
        isShort && allKinds.contains(secret) && !areKept;
    return LastRestore(
      packed: await _run(_packing(lines, broken?.packed, broken?.profiles)),
      kinds: leavesSecrets ? allKinds.difference({secret}) : allKinds,
      profiles: allProfiles,
      leavesSecrets: leavesSecrets,
      isUnfinished: true,
    );
  }

  /// The profiles whose PIN it takes to undo [last]: whoever has one, unless the
  /// restore has set it and nobody has opened them with it since. That one goes
  /// with the undo, and may be nobody's here.
  Future<List<Profile>> lockedFor(LastRestore last) async {
    final byBackup = await _records.lockedByBackup();
    return [
      for (final profile in await _profiles.list())
        if (profile.hasPin &&
            last.profiles.contains(profile.id) &&
            !byBackup.contains(profile.id))
          profile,
    ];
  }

  /// Takes the [last] restore back. A profile that was deleted since stays so,
  /// also one that somebody has taken off for a forgotten PIN: what it had must
  /// not open then. When it fails, [last] stays, to be tried again.
  Future<MergeOutcome> undo(
    LastRestore last, {
    required Set<String> unlocked,
  }) async {
    final locked = {for (final it in await lockedFor(last)) it.id};
    if (!unlocked.containsAll(locked)) throw const ProfileIsLocked();
    final here = {for (final profile in await _profiles.list()) profile.id};
    final profiles = last.profiles.intersection(here);
    _secrets.askAgain();
    LastRestore.keep(last.copyWith(isUnfinished: true));
    final outcome = await _records.restore(
      backupRecordsIn(await _run(_unpacking(last.packed))),
      kinds: last.kinds,
      profiles: profiles,
      replaces: true,
      isUndo: true,
      signedIn: last.signedIn,
      now: _now(),
    );
    LastRestore.forget();
    _merged?.call(outcome);
    return outcome;
  }

  Future<void> _checkPins(Set<String> profiles, Set<String> unlocked) async {
    for (final profile in await _profiles.list()) {
      if (profile.hasPin &&
          profiles.contains(profile.id) &&
          !unlocked.contains(profile.id)) {
        throw const ProfileIsLocked();
      }
    }
  }

  /// The records for [scope] as lines, and how many: those of [profiles] and of
  /// nobody, of [kinds] or of all of them, without what [except] covers.
  Future<({Uint8List lines, int count, bool isShort})> _read(
    PortableScope scope, {
    required DateTime now,
    required Set<String> profiles,
    Set<PortableKind>? kinds,
    LastRestore? except,
  }) async {
    final lines = BytesBuilder(copy: false);
    var count = 0;
    var isShort = false;
    PortablePage? page;
    do {
      page = await _records.read(
        scope: scope,
        now: now,
        after: page?.next,
        most: 200,
        unlocked: profiles,
      );
      isShort |= page.isShort;
      for (final record in page.records) {
        // A backup says whom it was made without, for want of a PIN. What is kept
        // for an undo is put back for those alone that it was read for.
        if (record.isLeftOut) {
          if (kinds == null) {
            lines.add(backupLineOf(record));
            count++;
          }
          continue;
        }
        final whose = ownerOf(record);
        if (record.isDeleted ||
            whose != null && !profiles.contains(whose) ||
            kinds != null && !kinds.contains(record.kind) ||
            except != null && except.covers(record.kind, whose)) {
          continue;
        }
        lines.add(backupLineOf(record));
        count++;
      }
    } while (!page.isLast);
    return (lines: lines.takeBytes(), count: count, isShort: isShort);
  }

  // What runs beside the app is made here, so that it takes nothing along but
  // what it needs.

  static Uint8List Function() _writing(
    Map<String, Object?> about,
    Uint8List body,
    String? password,
  ) =>
      () => writeBackupFile(about: about, body: body, password: password);

  static BackupContents Function() _opening(
    Uint8List bytes,
    String? password,
  ) =>
      () => BackupContents.open(bytes, password: password);

  /// The [lines], and before them what [packed] has of [profiles], if any.
  static Uint8List Function() _packing(
    Uint8List lines,
    Uint8List? packed,
    Set<String>? profiles,
  ) => () {
    final all = BytesBuilder(copy: false);
    if (packed != null && profiles != null) {
      all.add(backupLinesOf(Uint8List.fromList(gzip.decode(packed)), profiles));
    }
    all.add(lines);
    return Uint8List.fromList(gzip.encode(all.takeBytes()));
  };

  static Uint8List Function() _unpacking(Uint8List packed) =>
      () => Uint8List.fromList(gzip.decode(packed));
}
