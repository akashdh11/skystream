import 'dart:math' as math;

import 'package:collection/collection.dart';

import '../db/app_database.dart';
import 'backup_note.dart';
import 'change_log.dart';
import 'personal_tables.dart';
import 'plain_addon_address.dart';
import 'portable_record.dart';
import 'portable_records.dart';

/// How records meet what is here.
enum MergeWay {
  /// Another device's: the newer one stands, a deletion too.
  sync,

  /// "Keep and add" of a backup: the newer one stands, and what was deleted here
  /// comes back. A deletion in a backup counts for nothing.
  keepAndAdd,

  /// "Replace" of a backup: what comes stands.
  replace,

  /// Everything that was here before a backup was read: it stands again where the
  /// backup was, and nobody has touched the thing since.
  undo;

  /// Whether what comes stands in any case.
  bool get isReplacing => this == replace || this == undo;

  /// Whether a backup is read, not another device or an undo.
  bool get isBackup => this == keepAndAdd || this == replace;
}

/// How records are taken in, for all of them alike.
final class Taking {
  /// As another device tells them, at [nowMs].
  const Taking.sync({required this.nowMs})
    : way = MergeWay.sync,
      restore = '',
      tells = false;

  /// As the backup [restore] has them, or as they were before it.
  const Taking.backup(
    this.way,
    this.restore, {
    required this.nowMs,
    this.tells = false,
  });

  final MergeWay way;
  final int nowMs;

  /// The id of the backup that is taken in or undone, and none for a sync.
  final String restore;

  /// Whether what comes back with an undo is told to others: they have heard of the
  /// backup.
  final bool tells;

  bool get isUndo => way == MergeWay.undo;

  /// It at [nowMs], as each file has a time of its own.
  Taking at(int nowMs) =>
      Taking.backup(way, restore, nowMs: nowMs, tells: tells);
}

/// The thing that has the [mark], as it is here: with [body], where there is one,
/// and all that lies under that. [rowAtMs] is the time that its row has by itself.
/// Nothing under it is newer than its mark, which can have been put back since.
Pile pileOf(ChangeMark? mark, Map<String, Object?>? body, {int rowAtMs = 0}) {
  if (mark == null || mark.isDeleted != (body == null)) {
    // A mark without its row that isn't a deletion's says nothing, nor does that of
    // a deletion beside a row.
    return Pile([if (body != null) Layer(atMs: rowAtMs, body: body)]);
  }
  final note = mark.backup;
  return Pile([
    Layer(
      atMs: mark.atMs,
      body: body,
      isMerged: mark.isMerged,
      restore: note?.restore,
      lacksFormer: note?.lacksFormer ?? false,
    ),
    if (note != null)
      for (final one in note.under) one.heldTo(mark.atMs),
  ]);
}

/// What is to become of a thing that is [here] when [coming] meets it: the same
/// object when nothing does.
///
/// With [isGone] what is here counts as deleted, and [isAnew] says that it is of a
/// profile which the undo has made anew.
Pile meet(
  Pile here,
  PortableRecord coming,
  Taking taking, {
  bool isGone = false,
  bool isAnew = false,
}) {
  final Taking(:way, :nowMs, :restore) = taking;
  final word = Layer.of(coming, nowMs: nowMs, isMerged: way == MergeWay.sync);
  final top = here.top;
  switch (way) {
    case MergeWay.sync:
      return here.lay(word);
    case MergeWay.keepAndAdd:
      if (word.isDeleted) return here;
      // Newer than the deletion everywhere, and than nothing else.
      final isBack = top != null && (top.isDeleted || isGone);
      // Not `isOver`: what is here stays unless the other one is newer.
      if (top != null && !isBack && word.atMs <= top.atMs) return here;
      return here.write(
        restore,
        atMs: isBack
            ? math.min(math.max(word.atMs, top.atMs + 1), nowMs)
            : word.atMs,
        body: word.body,
      );
    case MergeWay.replace:
      return word.isDeleted
          ? here
          : here.write(restore, atMs: nowMs, body: word.body);
    case MergeWay.undo:
      if (word.isDeleted) return here;
      if (here.has(restore)) {
        return here.without(restore, tells: taking.tells, former: word);
      }
      // The backup did nothing to it. Where nothing is known of it either,
      // somebody has deleted it since, but for what went with a whole profile.
      if (top == null) return isAnew ? Pile([word]) : here;
      // It had taken it away, and then another device brought one that is older than
      // what was here. Of a setting that device's word counts whatever its time.
      final isTheirs = top.isMerged && top.restore == null && !top.isDeleted;
      return coming.kind.isPersonal && isTheirs && word.isOver(top)
          ? Pile([word])
          : here;
  }
}

/// A row as it was, what is to become of it, and what stood there before a restore
/// that is undone.
typedef _Change = ({
  PersonalRow? row,
  Pile before,
  Pile after,
  Map<String, Object?>? former,
});

/// Takes [records], all of [table]'s kind, into it, inside the caller's
/// transaction, and says what became of them. [changed] gets the keys whose rows
/// are others now, or gone, and [unread] those of records that no row can be made
/// of. The rest is as for [meet].
Future<MergeOutcome> mergeIntoTable(
  AppDatabase db,
  ChangeLog log,
  PersonalTable table,
  List<PortableRecord> records,
  Taking taking, {
  required Set<String> changed,
  Set<String>? unread,
  bool isAnew = false,
}) async {
  var outcome = const MergeOutcome();
  var met = 0;
  // Within a statement's limit, and so that no key stands twice in one.
  for (final some
      in records.groupListsBy((record) => record.key).entries.slices(250)) {
    final keys = [for (final MapEntry(:key) in some) key];
    final rows = await table.at(db, keys);
    final marks = await log.marksOf(table.kind, keys);
    final changes = <String, _Change>{};
    for (final MapEntry(:key, value: all) in some) {
      final row = rows[key];
      final before = pileOf(marks[key], row?.body, rowAtMs: row?.atMs ?? 0);
      var after = before;
      for (final coming in all) {
        if (coming.body case final body?
            when !table.isReadable(key, {...?row?.body, ...body})) {
          outcome += const MergeOutcome(refused: 1);
          unread?.add(key);
          continue;
        }
        after = meet(after, coming, taking, isAnew: isAnew);
        met++;
      }
      if (identical(after, before)) continue;
      changes[key] = (
        row: row,
        before: before,
        after: after,
        former: taking.isUndo ? all.first.body : null,
      );
    }
    outcome += await _write(db, log, table, changes, taking, changed: changed);
  }
  final done = outcome.changed + outcome.removed + outcome.added.values.sum;
  return outcome + MergeOutcome(kept: met - done);
}

/// Takes what the backup of [taking] has written, which is undone, out of [table],
/// but for the keys of [but].
Future<MergeOutcome> takeOutOfTable(
  AppDatabase db,
  ChangeLog log,
  PersonalTable table,
  Taking taking, {
  required Set<String> changed,
  Set<String> but = const {},
}) async {
  var outcome = const MergeOutcome();
  final marks = (await log.byBackup(table.kind, taking.restore))
    ..removeWhere((key, _) => but.contains(key));
  for (final some in marks.entries.slices(250)) {
    final rows = await table.at(db, [for (final MapEntry(:key) in some) key]);
    outcome += await _write(
      db,
      log,
      table,
      {
        for (final MapEntry(:key, value: mark) in some)
          if (pileOf(mark, rows[key]?.body, rowAtMs: rows[key]?.atMs ?? 0)
              case final before)
            key: (
              row: rows[key],
              before: before,
              after: before.without(taking.restore, tells: taking.tells),
              former: null,
            ),
      },
      taking,
      changed: changed,
    );
  }
  return outcome;
}

/// Deletes what [table] had up to the number [seq] and [restore], which replaces,
/// hasn't, but for the keys of [but]. Answers those that went.
Future<Set<String>> replaceTable(
  AppDatabase db,
  ChangeLog log,
  PersonalTable table,
  String restore, {
  required int seq,
  required int atMs,
  required Set<String> but,
}) async {
  // What another restore has written has something under it, which has to stay
  // known.
  final theirs = await log.byOthers(table.kind, restore, seq: seq);
  final gone = <String>{};
  for (final some in theirs.entries.slices(250)) {
    final rows = await table.at(db, [
      for (final MapEntry(:key) in some)
        if (!but.contains(key)) key,
    ]);
    final piles = {
      for (final MapEntry(:key, value: mark) in some)
        if (rows[key] case final row?)
          key: pileOf(mark, row.body).write(restore, atMs: atMs, body: null),
    };
    await table.delete(db, piles.keys);
    await log.write(table.kind, [
      for (final MapEntry(:key, value: pile) in piles.entries)
        (
          key: key,
          atMs: atMs,
          isDeleted: true,
          isMerged: false,
          seen: null,
          backup: pile.note,
        ),
    ]);
    gone.addAll(piles.keys);
  }
  return gone..addAll(
    await table.deleteUnmarkedSince(
      db,
      seq,
      atMs: atMs,
      restore: restore,
      but: but,
    ),
  );
}

/// Makes of [table] what [changes] say.
Future<MergeOutcome> _write(
  AppDatabase db,
  ChangeLog log,
  PersonalTable table,
  Map<String, _Change> changes,
  Taking taking, {
  required Set<String> changed,
}) async {
  var added = 0, replaced = 0, removed = 0;
  final gone = <String>[];
  final unknown = <String>[];
  final written = <NewMark>[];
  final renoted = <String, BackupNote?>{};
  for (final MapEntry(:key, value: (:row, :before, :after, :former))
      in changes.entries) {
    final top = after.top;
    if (top != null && identical(top, before.top)) {
      renoted[key] = after.note;
      continue;
    }
    changed.add(key);
    if (top?.body case final body?) {
      final whole = switch (taking.way) {
        MergeWay.sync => withUntold(row?.body, body),
        MergeWay.undo => {...?row?.body, ...withUntold(former, body)},
        _ => {...?row?.body, ...body},
      };
      final isSame =
          row != null && const DeepCollectionEquality().equals(row.body, whole);
      await table.put(db, key, whole, nowMs: taking.nowMs);
      if (row == null) {
        added++;
      } else if (!isSame) {
        replaced++;
      }
    } else if (row != null) {
      gone.add(key);
      removed++;
    }
    // Noted also where nothing was here to delete: an older one may still come.
    if (top == null) {
      unknown.add(key);
    } else {
      written.add((
        key: key,
        atMs: top.atMs,
        isDeleted: top.isDeleted,
        isMerged: top.isMerged,
        seen: null,
        backup: after.note,
      ));
    }
  }
  if (gone.isNotEmpty) await table.delete(db, gone);
  await log.write(table.kind, written);
  await log.renote(table.kind, renoted);
  await log.dropped(table.kind, unknown);
  return MergeOutcome(
    added: {if (added > 0) table.kind: added},
    changed: replaced,
    removed: removed,
  );
}
