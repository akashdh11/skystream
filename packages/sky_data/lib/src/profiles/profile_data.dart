import 'dart:async';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../db/app_database.dart';
import '../db/user_data.dart';
import '../portable/change_log.dart';
import '../portable/portable_record.dart';
import '../prefs/pref_keys.dart' show PrefKeys;
import '../prefs/preferences.dart';
import '../prefs/setting_homes.dart';
import '../secure/secure_store.dart';
import '../stores/bookmark_store.dart';
import '../stores/episode_watch_store.dart';
import '../stores/history_store.dart';
import '../stores/search_history_store.dart';
import '../stores/store_support.dart';
import 'profile.dart';
import 'profile_names.dart';
import 'profiles_to_erase.dart';

/// What one person has gathered: the database of their profile, and the stores
/// over it.
final class ProfileData {
  ProfileData({
    required this.db,
    required this.history,
    required this.episodeWatch,
    required this.bookmarks,
    required this.searches,
  });

  /// With stores of its own, for a database that no page looks at.
  ProfileData.over(AppDatabase db)
    : this(
        db: db,
        history: HistoryStore(db),
        episodeWatch: EpisodeWatchStore(db),
        bookmarks: BookmarkStore(db),
        searches: SearchHistoryStore(db),
      );

  final AppDatabase db;
  final HistoryStore history;
  final EpisodeWatchStore episodeWatch;
  final BookmarkStore bookmarks;
  final SearchHistoryStore searches;

  late final ChangeLog log = ChangeLog.of(db);

  /// Runs [work], which writes the tables itself, in one transaction, while no
  /// store writes, and has the stores read again what it says it changed. Then
  /// what is beyond their bounds goes.
  Future<T> write<T>(
    Future<T> Function(void Function(PortableKind kind, Set<String> keys) told)
    work,
  ) async {
    final changed = <PortableKind, Set<String>>{};
    Set<String> of(PortableKind kind) => changed[kind] ?? const {};
    final done = await history.exclusively(
      () => episodeWatch.exclusively(
        () => bookmarks.exclusively(
          () => searches.exclusively(() async {
            final done = await db.transaction(
              () => work((kind, keys) => (changed[kind] ??= {}).addAll(keys)),
            );
            await history.refresh(
              titles: of(PortableKind.title),
              episodes: of(PortableKind.episode),
            );
            await episodeWatch.refresh(of(PortableKind.watched));
            await bookmarks.refresh(of(PortableKind.bookmark));
            if (of(PortableKind.search).isNotEmpty) await searches.refresh();
            return done;
          }),
        ),
      ),
    );
    if (changed.containsKey(PortableKind.title) ||
        changed.containsKey(PortableKind.episode)) {
      await history.prune();
    }
    if (changed.containsKey(PortableKind.watched)) await episodeWatch.prune();
    return done;
  }
}

/// The databases of all the profiles. The first one's is the shared one too, and
/// is open for good, as that of the profile that is open now. Any other is opened
/// for the moment that somebody needs it.
final class ProfileFiles {
  /// The files in [directory]. [open] is what the app's own pages use, with
  /// [openId]; [shared] is the first profile's database. [closing] gets what has
  /// to have ended before anybody else opens the same file.
  ProfileFiles({
    required this._directory,
    required this._shared,
    required this.openId,
    required this._open,
    this._closing = _nobody,
    this._opens = AppDatabase.open,
  });

  static void _nobody(Future<void> closed) {}

  final Directory _directory;
  final AppDatabase _shared;
  final ProfileData _open;
  final void Function(Future<void> closed) _closing;
  final AppDatabase Function(File file) _opens;

  /// The profile that is open.
  final String openId;

  final SerialQueue _queue = SerialQueue();
  late final ProfileData _first = ProfileData.over(_shared);
  bool _isOver = false;

  File _file(String id) => File(p.join(_directory.path, ProfileNames.file(id)));

  /// Whether the profile [id] has anything: nobody has opened it yet without.
  bool has(String id) =>
      id == Profile.firstId || id == openId || _file(id).existsSync();

  /// Runs [work] on the data of the profile [id], whose file is made if it isn't
  /// there. One that isn't open is opened for as long as [work] takes, one after
  /// the other.
  Future<T> on<T>(String id, Future<T> Function(ProfileData data) work) {
    if (_isOver) return Future.error(StateError('The profiles are closed'));
    if (id == openId) return work(_open);
    if (id == Profile.firstId) return work(_first);
    final file = _file(id);
    final done = _queue.run(() async {
      // Somebody else may have it open by now.
      if (_isOver) throw StateError('The profiles are closed');
      final db = _opens(file);
      ChangeLog.of(db, clock: ChangeLog.of(_shared).clock);
      try {
        return await work(ProfileData.over(db));
      } finally {
        await db.close();
      }
    });
    _closing(done.then((_) {}, onError: (Object _) {}));
    return done;
  }

  /// Nobody opens a file any more: the app's pages go.
  void close() => _isOver = true;

  /// Deletes the file of the profile [id], with what SQLite has put beside it.
  /// Neither the first one's nor the open one's.
  Future<void> delete(String id) => _queue.run(() async {
    if (id == Profile.firstId || id == openId) {
      throw ArgumentError('This file is in use');
    }
    final file = _file(id);
    for (final end in ['-journal', '-wal', '-shm', '']) {
      final part = File('${file.path}$end');
      if (part.existsSync()) await part.delete();
    }
  });
}

/// Deletes everything that the profile [id] has beside its row, and tells nobody:
/// its [files]', its own [settings] and its sign-ins among the [secrets], and
/// what the device keeps of titles that were watched, whoever did. The
/// first one's file stays, without anything of a person's.
///
/// It goes on after something that can't be deleted, and throws it at the end. The
/// file stays then, with nothing in it. Until nothing is left the profile is noted
/// in the [settings] ([ProfilesToErase]), so that a later start can go on; when
/// not even that can be stored, nothing is deleted. The first one is never noted:
/// whoever goes on with it writes new things.
Future<void> eraseProfile(
  String id, {
  required ProfileFiles files,
  required Preferences settings,
  required SecureStore secrets,
}) async {
  await settings.noteErase([id]);
  (Object, StackTrace)? failure;
  Future<void> step(Future<void> Function() work) async {
    try {
      await work();
    } on Object catch (error, stack) {
      failure ??= (error, stack);
    }
  }

  for (final name in settings.names) {
    final own = ProfileNames.read(name);
    if (own.profile != id || !settingHomeOf(own.name).isPersonal) continue;
    await step(() => settings.setRaw(name, null));
  }
  // These are the device's, and nobody can tell whose they were.
  await step(() => settings.set(PrefKeys.playerKnownChannels, null));
  for (final name in SecureKeys.ofProfile(id)) {
    await step(() => secrets.delete(name));
  }
  var isLeft = id == Profile.firstId || failure != null;
  if (!isLeft) {
    await step(() => files.delete(id));
    isLeft = failure != null;
  }
  if (isLeft) {
    await step(
      () =>
          files.on(id, (data) => clearPersonalData(data.db, withSignIns: true)),
    );
  }
  if (failure case (final error, final stack)) {
    Error.throwWithStackTrace(error, stack);
  }
  await settings.noteErased(id);
}
