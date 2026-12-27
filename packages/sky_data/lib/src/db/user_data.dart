import 'package:drift/drift.dart';

import '../portable/personal_tables.dart';
import '../profiles/profile.dart';
import '../stores/for_you_store.dart' show kForYouRow;
import '../stores/listed_titles_store.dart' show kListedTitlesRow;
import '../stores/tracker_sync_store.dart';
import 'app_database.dart';

/// Deletes what the people of this device have gathered in [db], the shared
/// database: the first profile's bookmarks with their collections, its history
/// with its places and marks, its searches, and what waits to be sent to a tracker
/// (plan 6F, R10 and §3), and the list of the profiles with all the marks of
/// change. The other profiles' files are not its business.
///
/// With [keepsLock] the first profile stays in the list, and so its PIN: its
/// sign-ins aren't gone yet, which stand behind that.
///
/// All of it goes or, when anything fails, none. Extensions, the records of
/// downloads, the trackers' own marks and those of the import from v2 stay, and
/// so do the caches, which have a clear of their own.
///
/// The stores that lie over [db] don't see it: nobody may use them any more.
Future<void> clearUserData(AppDatabase db, {bool keepsLock = false}) =>
    db.transaction(() async {
      await clearPersonalData(db);
      await db.delete(db.changeMarks).go();
      final profiles = db.delete(db.profiles);
      if (keepsLock) profiles.where((t) => t.id.equals(Profile.firstId).not());
      await profiles.go();
    });

/// Deletes what one person has gathered in the database [db] of their profile,
/// all of it or nothing, with their marks at the trackers if [withSignIns]. The
/// marks of change go too, so no other device is told that anything was deleted,
/// and so does what was reckoned from the history and stands among the web's
/// answers.
Future<void> clearPersonalData(AppDatabase db, {bool withSignIns = false}) =>
    db.transaction(() async {
      for (final table in <TableInfo<Table, Object?>>[
        db.bookmarks,
        db.collections,
        db.collectionTitles,
        db.historyEntries,
        db.episodeProgress,
        db.episodeWatchOverrides,
        db.searchHistory,
      ]) {
        await db.delete(table).go();
      }
      await (db.delete(
        db.httpCacheEntries,
      )..where((t) => t.key.isIn(const [kForYouRow, kListedTitlesRow]))).go();
      await (db.delete(db.changeMarks)..where(
            (t) => t.kind.isIn([
              for (final table in PersonalTable.all) table.kind.name,
            ]),
          ))
          .go();
      final waiting = db.delete(db.trackerSync);
      if (!withSignIns) {
        waiting.where(
          (row) => row.service.equals(TrackerSyncStore.outboxService),
        );
      }
      await waiting.go();
    });
