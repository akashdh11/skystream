import 'package:meta/meta.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId;

import 'portable_record.dart';

/// Everything that travels, of all the profiles and of what they share: what a
/// backup writes and reads, and what a sync sends and gets.
abstract interface class PortableRecords {
  /// The next records for [scope], [most] at most, so that a TV never holds all
  /// of them.
  ///
  /// With [after] null it begins with everything there is, deletions too. Hand
  /// each page's [PortablePage.next] in again until [PortablePage.isLast]. That
  /// last [PortablePage.next] is the one to keep: with it as [after] come the
  /// changes since, later as on the next day, those of a closed profile too, but
  /// not what [mergeIn] has brought.
  ///
  /// - A record can come twice, and one that changed meanwhile comes again. An
  ///   [after] that isn't known any more, as after a reset, begins from the start.
  /// - A profile with a PIN is left out of a file, with everything that is its,
  ///   unless it is among [unlocked]: name it once its PIN was given. One record
  ///   stands for it, [PortableRecord.isLeftOut], so that nobody takes it for one
  ///   that wasn't there. A sync has them all, and their locks with them.
  /// - A deletion is kept for a year after it was told.
  /// - For a sync [now] is the time by the server. From then on changes are stamped
  ///   by it, so that a TV whose clock is wrong neither wins every time nor never.
  ///   For a file it is this device's, and changes nothing.
  Future<PortablePage> read({
    required PortableScope scope,
    required DateTime now,
    String? after,
    int most = 500,
    Set<String> unlocked = const {},
  });

  /// Takes [records] of another device in. **A device that joins others calls this
  /// with everything they have before it first [read]s for a sync:** its own
  /// settings and extensions count as changed at that first read, and would win.
  ///
  /// Each is stored if it wins over what is
  /// here ([PortableRecord.winsOver]), a deletion too. The app's pages show it at
  /// once, those of the open profile, and nothing has to be started anew but for
  /// [MergeOutcome.isOpenProfileGone].
  ///
  /// A profile that isn't here yet is made, without a name until its own record
  /// comes. The records of one that was deleted are refused, however new, until a
  /// newer record of the profile itself brings it back. Records of profiles are
  /// taken in first, wherever they stand among [records].
  ///
  /// It can be called with any part of them, in any order, and again: a call that
  /// failed has stored some or none, and is to be made once more. It never runs
  /// beside a switch of the profile.
  ///
  /// [setByOthers] is for a device that is just coming in ([noteJoining]): the ids of
  /// the settings, the repositories and the extensions that the others have set.
  /// What is here of them has no time, and gives way to theirs, also what another
  /// sync has brought before, unless somebody has changed it since [noteJoining].
  Future<MergeOutcome> mergeIn(
    List<PortableRecord> records, {
    required DateTime now,
    Set<PortableId> setByOthers = const {},
  });

  /// This device is about to come into the sync of others: what somebody changes
  /// here from now on is a change, and has its time. That ends with the first
  /// [read] for a sync, or with [noteNotJoined].
  Future<void> noteJoining();

  /// It comes into another sync than the one it has waited for since [noteJoining],
  /// or into the same from the start. What has come from that one before gives way
  /// as all else does that was here.
  Future<void> noteJoiningOther();

  /// Nothing has come from the others yet: what somebody has changed here since
  /// [noteJoining] has the time of today, not of the first [mergeIn], which can be
  /// days away. It is [now] by the server's clock, null while that hasn't told.
  Future<void> noteWaiting({DateTime? now});

  /// It doesn't come into the sync of others after all.
  Future<void> noteNotJoined();

  /// It is in no sync any more: nobody tells it that a backup was undone elsewhere.
  /// So what those have written here stands by itself, and what lay under it goes.
  Future<void> noteLeft();

  /// Everything of the sync in which this device is called [device] has been taken in
  /// up to its bundle [n]. It stands in the same file as what that has brought.
  Future<void> noteTaken(String device, int n);

  /// Up to which bundle that is so, 0 where nobody has said it of that sync. Less
  /// than the sync itself remembers means that somebody has put an older file in the
  /// place of this one, or that it was lost and made anew.
  Future<int> takenUpTo(String device);

  /// Takes the [records] of a backup in, page by page, those of [kinds] and of
  /// [profiles], null for all of them. What all the profiles share belongs to no
  /// one and always counts. The app shows it at once, as with [mergeIn].
  ///
  /// **A profile that has a PIN here stays as it is unless [profiles] names it.**
  /// Name it once its PIN was given, for an undo too; null is no such word. Those
  /// that were left are [MergeOutcome.leftLocked]. One that isn't here is made as
  /// the backup has it, with its name and its PIN, also when [kinds] leaves
  /// [PortableKind.profile] out.
  ///
  /// - "Keep and add", without [replaces]: the newer one stands, but what was
  ///   deleted here comes back.
  /// - "Replace": it is as the backup says afterwards, and what the backup
  ///   doesn't have is deleted, whole profiles but the first too. Each profile's
  ///   part is written whole or not at all. **What stays:** a profile that the
  ///   backup was made without for want of its PIN, what the backup has in a way
  ///   that can't be read, and where it has none of them, sign-ins, keys, installed
  ///   extensions and what those keep.
  /// - Neither takes a PIN away that is set here, or puts another in its place, or
  ///   brings one back that was taken away here after the backup was made.
  ///
  /// What it brings back or replaces counts as changed now, so with sync on the
  /// other devices get the same. [now] is this device's time.
  ///
  /// They get it as this restore's word ([PortableRecord.restore]), beside what they
  /// had, for as long as nobody touches the thing. So an undo takes it back on
  /// every device: each then has what is the newest without it, what it hadn't
  /// told yet included. A restore that was undone never comes back, however late a
  /// device tells of it.
  ///
  /// To undo it, [read] everything for [PortableScope.sealedFile] into a file of
  /// the app's own before, with every profile among the unlocked ones, and give
  /// that back with [replaces] and [isUndo]: what it lacks wasn't here then, so of
  /// what stays with "Replace" the rest goes too, and a PIN that the backup has
  /// set. One that somebody has set or taken away since stays so. An extension that
  /// was installed since stays, and so does a sign-in or a key that somebody has
  /// given since: say in [signedIn] under which names of the secure store, for
  /// nothing here can tell that from one that the app has renewed by itself. Say it
  /// to a restore too that comes after one that broke off. If a page of the file was
  /// [PortablePage.isShort],
  /// leave [PortableKind.secret] out of [kinds]: the sign-in that is missing there
  /// is on this device.
  ///
  /// [records] are read while everything else here waits, so nothing in that
  /// stream may call this object, or `ProfileStore.remove` and `forget`.
  Future<MergeOutcome> restore(
    Stream<List<PortableRecord>> records, {
    required Set<PortableKind> kinds,
    required bool replaces,
    required DateTime now,
    Set<String>? profiles,
    bool isUndo = false,
    Set<String> signedIn = const {},
  });

  /// The profiles whose PIN the last backup that was taken in has set, as long as
  /// nobody has given or changed it since, and no sync has read them. To undo that
  /// backup nobody has to give the PIN of one of these: name it among the profiles
  /// all the same. An undo asks for the PIN of all the others.
  Future<Set<String>> lockedByBackup();

  /// The kinds of what was just changed on this device, for whoever sends it
  /// after a while. Nothing for what a merge brought. A film that plays gives
  /// [PortableKind.title] and [PortableKind.episode] every few seconds: don't let
  /// those start the clock.
  Stream<Set<PortableKind>> get changes;
}

/// Some of the records, and where to go on.
@immutable
final class PortablePage {
  const PortablePage({
    required this.records,
    required this.next,
    required this.isLast,
    this.isShort = false,
  });

  final List<PortableRecord> records;

  /// Where to go on, as text to be kept and handed back as it is. It holds
  /// nothing of what somebody watches.
  final String next;

  /// Whether there is nothing after these for now.
  final bool isLast;

  /// Whether a sign-in or a key is missing that may be there: the device's store
  /// didn't give it, as one that its owner left locked. For a sealed file alone;
  /// say so beside the file.
  final bool isShort;
}

/// What became of records that were taken in. Add those of several calls up with
/// [operator +].
@immutable
final class MergeOutcome {
  const MergeOutcome({
    this.added = const {},
    this.changed = 0,
    this.removed = 0,
    this.kept = 0,
    this.refused = 0,
    this.unknown = 0,
    this.wantedExtensions = const {},
    this.wantedFrom = const {},
    this.addonsWithoutAddress = const {},
    this.haveRepositoriesChanged = false,
    this.haveSecretsChanged = false,
    this.isOpenProfileGone = false,
    this.leftLocked = const {},
  });

  /// How many of each kind weren't here before.
  final Map<PortableKind, int> added;

  /// How many replaced something here.
  final int changed;

  /// How many deleted something here.
  final int removed;

  /// How many changed nothing: what is here is the same, or newer.
  final int kept;

  /// How many can't be stored: of a deleted profile, or with fields that make no
  /// sense.
  final int refused;

  /// How many are of a kind this app doesn't know: count those that
  /// [PortableRecord.fromJson] gave nothing for into it. A device that has met
  /// one must not put everything it knows into one new bundle in place of the
  /// older ones: that would lose what a newer app has written.
  final int unknown;

  /// The extensions that are installed where the records come from, and not here.
  /// Nothing is installed by a merge: the extensions' own pass is asked to.
  final Set<ExtensionId> wantedExtensions;

  /// What stands for the repository that each of [wantedExtensions] was installed
  /// from there (`removedKeyOf` of its address), where the record says it.
  final Map<ExtensionId, String> wantedFrom;

  /// The names of the Stremio add-ons that came without their address: they have to
  /// be added by hand.
  final Set<String> addonsWithoutAddress;

  /// Whether a place that extensions come from was added, changed or removed: the
  /// extensions' own pass has to look at them.
  final bool haveRepositoriesChanged;

  /// Whether a sign-in, a key or something that an extension keeps was brought, by
  /// a sealed backup alone: the app's parts have the old ones in memory, so start
  /// its pages anew (`AppUtils.restartApp`) once the person has read what became
  /// of it.
  final bool haveSecretsChanged;

  /// Whether the profile that is open was deleted elsewhere. Its pages go on
  /// until `Profiles.leaveDeleted` is called, which has to be soon.
  final bool isOpenProfileGone;

  /// The profiles of a backup that stay as they are, because they have a PIN here
  /// and weren't named (`PortableRecords.restore`).
  final Set<String> leftLocked;

  MergeOutcome operator +(MergeOutcome other) => MergeOutcome(
    added: {
      for (final kind in {...added.keys, ...other.added.keys})
        kind: (added[kind] ?? 0) + (other.added[kind] ?? 0),
    },
    changed: changed + other.changed,
    removed: removed + other.removed,
    kept: kept + other.kept,
    refused: refused + other.refused,
    unknown: unknown + other.unknown,
    wantedExtensions: {...wantedExtensions, ...other.wantedExtensions},
    wantedFrom: {...wantedFrom, ...other.wantedFrom},
    addonsWithoutAddress: {
      ...addonsWithoutAddress,
      ...other.addonsWithoutAddress,
    },
    haveRepositoriesChanged:
        haveRepositoriesChanged || other.haveRepositoriesChanged,
    haveSecretsChanged: haveSecretsChanged || other.haveSecretsChanged,
    isOpenProfileGone: isOpenProfileGone || other.isOpenProfileGone,
    leftLocked: {...leftLocked, ...other.leftLocked},
  );
}
