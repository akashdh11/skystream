import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show TargetPlatform;
import 'package:path/path.dart' as p;
import 'package:sky_core/sky_core.dart' show writeFileAtomically;
import 'package:sky_data/sky_data.dart'
    show
        PrefKeys,
        Preferences,
        Profile,
        ProfileNames,
        SecretCopies,
        SecureKeys,
        V2Importer;
import 'package:skystream/app/storage/data_fates.dart' show kResetNoteFile;
import 'package:skystream/app/storage/own_files.dart' show OwnFiles, isV2Box;
import 'package:skystream/common/downloads/package_downloader.dart'
    show kUndeliveredOnIos;
import 'package:skystream/core/logger/app_logger.dart' show talker;

/// What a Factory Reset has written down (plan 6F, R12).
///
/// From the moment it is there, everything the app keeps is to go, and the start
/// that finds it deletes it all once more, whatever the reset itself has
/// managed. So a reset may be cut off anywhere.
final class ResetNote {
  /// Everything is to go, and the sign-ins under the names [owed] are still in
  /// the system's store.
  const ResetNote.clearing(this.owed) : isDone = false;

  /// Everything is gone, and only this note is left.
  const ResetNote.done() : owed = const {}, isDone = true;

  /// The names in the secure store whose deletion hasn't come back.
  final Set<String> owed;

  /// Whether there is nothing left to do but to delete the note.
  final bool isDone;
}

/// The file the [ResetNote] lies in.
final class ResetNoteFile {
  /// The one in [support].
  ResetNoteFile(Directory support)
    : _file = File(p.join(support.path, kResetNoteFile));

  final File _file;

  /// The names that sign-ins may have here: ours, those of each profile whose
  /// file lies beside the note, as nobody signs in without one, and those of each
  /// that is in the names of the [settings]. One that was deleted can stand there
  /// still: a deletion that the store hasn't done.
  Future<Set<String>> signIns({Iterable<String> settings = const []}) async => {
    ...SecureKeys.all,
    for (final id in {
      for (final name in settings) ProfileNames.read(name).profile,
    })
      if (id != Profile.firstId) ...SecureKeys.ofProfile(id),
    if (await _file.parent.exists())
      await for (final entry in _file.parent.list(followLinks: false))
        if (ProfileNames.ofFile(p.basename(entry.path)) case final id?)
          ...SecureKeys.ofProfile(id),
  };

  /// The note, or null when there is none. One that can't be understood says
  /// that everything is to go: it is written whole or not at all, so nothing but
  /// a reset can have begun it.
  Future<ResetNote?> read() async {
    if (!await _file.exists()) return null;
    // Bytes that are no text can't be understood either.
    final text = utf8.decode(await _file.readAsBytes(), allowMalformed: true);
    try {
      if (jsonDecode(text) case {'state': final String state}) {
        if (state == 'done') return const ResetNote.done();
        if (jsonDecode(text) case {'owed': final List<Object?> owed}) {
          return ResetNote.clearing({
            for (final name in owed)
              if (name is String && SecureKeys.isOne(name)) name,
          });
        }
      }
    } on FormatException {
      // As below.
    }
    return ResetNote.clearing(await signIns());
  }

  /// Writes [note] in place of what was there, or fails and leaves that.
  Future<void> write(ResetNote note) => writeFileAtomically(
    _file,
    jsonEncode({
      'state': note.isDone ? 'done' : 'clearing',
      'owed': [...note.owed],
    }),
  );

  /// Finds out whether a note can be written here, and leaves none. One that is
  /// there already stays as it is: a reset still hangs on it.
  Future<void> tryOut() async {
    if (!await _file.exists()) await close();
  }

  /// Ends the reset for good: from here on no start deletes anything for it.
  /// Fails while the note can't be written.
  Future<void> close() async {
    await write(const ResetNote.done());
    await delete();
  }

  /// Takes the note away, one that says "done". One that stays is no harm, and
  /// the next start tries again.
  Future<void> delete() async {
    try {
      await _file.delete();
    } on FileSystemException {
      // It says that there is nothing to do.
    }
  }

  /// Whether v2 has run since the note was written. v3 writes none of its files,
  /// so the person has gone back to it, and what lies here now is new.
  Future<bool> isOvertaken() async {
    final written = (await _file.stat()).modified;
    await for (final entry in _file.parent.list(followLinks: false)) {
      if (isV2Box(p.basename(entry.path)) &&
          (await entry.stat()).modified.isAfter(written)) {
        return true;
      }
    }
    return false;
  }
}

/// A Factory Reset that a start couldn't finish: something that must not outlive
/// it is still there. The next try may find it free.
final class ResetUnfinished implements Exception {
  const ResetUnfinished();

  @override
  String toString() => 'The app couldn\'t delete everything yet';
}

/// Finishes the Factory Reset that the last run began in [support], if it did,
/// before anything there is open. It answers with what has to wait for the
/// settings, or with null when nothing does, as on every other start: that costs
/// one look for a file.
///
/// The note stays until v3 starts again, and v2 doesn't know it. What somebody
/// who has gone back to v2 has gathered there since is kept. It is imported when
/// the reset had got as far as the files. Had it been cut off before them, v3's
/// own library is still there and is the one that counts, as for everybody who
/// goes back to v2 for a while.
///
/// Fails with [ResetUnfinished] when the library or the settings are still there
/// after [patience]: the app must never run on half of them. On Windows another
/// program, or what is left of the last run, may hold a file for a while.
Future<ResetRest?> finishReset(
  Directory support, {
  required TargetPlatform platform,
  Future<OwnFiles> Function(Directory support, TargetPlatform platform) files =
      OwnFiles.ofThisDevice,
  Duration patience = const Duration(seconds: 5),
}) async {
  final file = ResetNoteFile(support);
  final note = await file.read();
  if (note == null) return null;
  if (note.isDone) {
    await file.delete();
    return null;
  }
  if (await file.isOvertaken()) {
    await file.close();
    return null;
  }
  final left = await (await files(
    support,
    platform,
  )).delete(patience: patience);
  if (left.vital) throw const ResetUnfinished();
  return ResetRest._(
    file,
    platform: platform,
    owed: note.owed,
    hasV2Boxes: left.v2Boxes,
    left: left.names,
  );
}

/// What a Factory Reset leaves for the moment the new settings are open, and
/// nothing has read them yet.
final class ResetRest {
  ResetRest._(
    this._file, {
    required TargetPlatform platform,
    required this.owed,
    required this.hasV2Boxes,
    required this.left,
  }) : _platform = platform;

  final ResetNoteFile _file;
  final TargetPlatform _platform;

  /// The names in the secure store whose deletion hasn't come back.
  final Set<String> owed;

  /// Whether a file of v2's couldn't be deleted.
  final bool hasV2Boxes;

  /// The names of the files that couldn't be deleted. They stay from here on.
  final String left;

  /// Settles it in [settings], and takes the note away. Fails when that can't be
  /// done, and may be called again: with the note still there, the next start
  /// would delete what the app has gathered since.
  Future<void> settle(Preferences settings) async {
    if (left.isNotEmpty) talker.warning('Factory Reset: still there: $left');
    // On iOS and macOS the settings are no file, and went by name. Whatever was
    // written after that goes now.
    for (final name in ownSettings(settings.names, platform: _platform)) {
      await settings.setRaw(name, null);
    }
    // An empty copy is a deletion that the store still owes: the sign-in counts
    // as gone from here on, and the store is asked again at the first idle
    // moment (`AppStartup._keepTrackers`). Copies lie apart from
    // the settings on Android alone, whose system deletes them with the rest.
    final copies = SecretCopies.among(settings);
    for (final name in owed) {
      await copies.put(name, '');
    }
    // Or v2's library would be imported once more.
    if (hasV2Boxes) {
      await settings.set(PrefKeys.v2ImportVersion, V2Importer.version);
    }
    await _file.close();
  }
}

/// Those of [names] that a Factory Reset deletes from the settings one by one:
/// all of the app's where they lie among the system's own, on iOS and macOS, and
/// none elsewhere, where they are a file (`OwnFiles`).
Iterable<String> ownSettings(
  Iterable<String> names, {
  required TargetPlatform platform,
}) => switch (platform) {
  TargetPlatform.iOS || TargetPlatform.macOS => [
    for (final name in names)
      if (!_ofTheSystem.any(name.startsWith)) name,
    ...platform == TargetPlatform.iOS ? kUndeliveredOnIos : _foldersOfTheMac,
  ],
  _ => const [],
};

/// How the names begin that Apple's frameworks keep among an app's settings.
const List<String> _ofTheSystem = ['Apple', 'NS', 'com.apple.'];

/// Where a Mac keeps the folders that a person was in last in the app's file
/// windows, in its older form and in today's, which [Preferences.names] can't
/// list all of.
const List<String> _foldersOfTheMac = [
  'NSNavLastRootDirectory',
  'NSNavLastCurrentDirectory',
  'NSNavRecentPlaces',
  'NSOSPLastRootDirectory',
  'NSOSPLastCurrentDirectory',
  'NSOSPRecentPlaces',
];
