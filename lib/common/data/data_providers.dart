import 'dart:async' show Completer, TimeoutException, unawaited;
import 'dart:io';

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart'
    show getApplicationSupportDirectory;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart' show LogLevel;
import 'package:sky_data/sky_data.dart';
import 'package:skystream/common/data/known_channels.dart';
import 'package:skystream/common/data/legacy_prefs_source.dart';
import 'package:skystream/common/data/v2_download_folders.dart';
import 'package:skystream/common/playback/last_film.dart'
    show forgetLastFilmProvider;
import 'package:skystream/common/profiles/profile_choice.dart';
import 'package:skystream/common/profiles/profiles.dart' show profilesProvider;
import 'package:skystream/common/riverpod/never_retry.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;

part 'data_providers.g.dart';

// How the app reaches package:sky_data. Every provider here is kept alive: one
// instance for the life of the app's root. There is one shared database, one of
// the profile that is open (the same one for the first), and one instance of each
// store and of the importer, and nobody builds another.
//
// That matters most for the stores. A store's synchronous view sees only the
// writes made through its own instance, and is built once, so a second instance
// over the database would hold a view that goes stale at its first write.

/// The application support directory: where the database is kept, and where v2
/// kept its Hive boxes, which the importer reads from the same place.
///
/// Start-up overrides this provider with the directory before the first frame.
/// Until then the provider throws an [UnimplementedError], which a reader gets
/// wrapped in Riverpod's `ProviderException`: never catch it by its own type.
@Riverpod(keepAlive: true)
Directory appSupportDirectory(Ref ref) => throw UnimplementedError(
  'appSupportDirectoryProvider is overridden at start-up',
);

/// The app's settings, opened by start-up with `Preferences.open()`, as the
/// profile that is open has them (`ProfilePreferences.of`): what is a person's
/// own is that of the profile, and the rest is everybody's.
///
/// Start-up overrides this provider with the opened preferences before the
/// first frame. Until then the provider throws an [UnimplementedError], which a
/// reader gets wrapped in Riverpod's `ProviderException`: never catch it by its
/// own type.
@Riverpod(keepAlive: true)
Preferences preferences(Ref ref) =>
    throw UnimplementedError('preferencesProvider is overridden at start-up');

/// The same settings by the names that they are stored under, for what works on
/// the whole device: the import, the resets, a backup and the start.
@Riverpod(keepAlive: true)
Preferences devicePreferences(Ref ref) => ref.watch(preferencesProvider).device;

/// The id of the profile whose pages these are: what this launch has said
/// ([ProfileChoice]), or whoever was there last.
///
/// It never changes under the app's root: another profile gets another root.
@Riverpod(keepAlive: true)
String openProfileId(Ref ref) {
  final id =
      ref.watch(profileChoiceProvider).openId ??
      ref.watch(devicePreferencesProvider).peek(PrefKeys.openProfile);
  // It becomes a part of a file's name.
  return id != null && ProfileNames.isId(id) ? id : Profile.firstId;
}

/// The closes of the app's databases that are under way: what start-up waits
/// for, bounded, before a new database opens the same file.
///
/// A database is let go when [appDatabaseProvider] is disposed: with its
/// container, as the error panel's Restart tears the app's root down to mount
/// it again, or when start-up's Retry invalidates one whose open failed. Its
/// close runs on its own isolate, and the new root would otherwise open the
/// file while the old database still held it. Start-up keeps one of these for
/// the launch, across its Restarts (the whole-phase review's Minor 4). Without
/// that override each container has its own.
final class DatabaseCloses {
  final Set<Future<void>> _running = {};

  /// Adds [close] until it ends. [closeAppDatabase]'s never fails, and one
  /// that does fail is dropped as if it had ended.
  void add(Future<void> close) {
    _running.add(close);
    close.whenComplete(() => _running.remove(close)).ignore();
  }

  /// Completes once every close under way has ended, or after [limit],
  /// whichever comes first, and says whether they have. It never fails, so what
  /// waits on it goes on.
  Future<bool> settle(Duration limit) async {
    if (_running.isEmpty) return true;
    try {
      await Future.wait([
        // One that failed has ended all the same.
        for (final close in _running) close.catchError((Object _) {}),
      ]).timeout(limit);
      return true;
    } on TimeoutException {
      // It is left to end by itself.
      return false;
    }
  }
}

/// The closes of the databases this container let go ([DatabaseCloses]).
/// Start-up overrides it with the launch's own.
@Riverpod(keepAlive: true)
DatabaseCloses databaseCloses(Ref ref) => DatabaseCloses();

/// The app's shared database, which is the first profile's too: `skystream.db` in [appSupportDirectoryProvider]'s
/// directory, opened with [AppDatabase.open], so SQLite runs on a background
/// isolate.
///
/// The file is opened by the first statement, so reading this provider costs
/// nothing. The database is closed when the provider is disposed
/// ([closeAppDatabase]), and when start-up's Retry invalidates it after a
/// failed open, so that the next read opens a fresh one (W3's D2). The close
/// is kept in [databaseClosesProvider] until it ends, for start-up's Restart
/// to wait for.
///
/// Every store, the importer and the HTTP cache are built over this one
/// instance, but for those over [profileDatabaseProvider], and each watches this
/// provider, so a new database means new ones of them too. Reading it needs the
/// support directory, which start-up overrides.
@Riverpod(keepAlive: true)
AppDatabase appDatabase(Ref ref) {
  final directory = ref.watch(appSupportDirectoryProvider);
  final closes = ref.watch(databaseClosesProvider);
  final db = AppDatabase.open(File(p.join(directory.path, kDatabaseFileName)));
  ref.onDispose(() => closes.add(closeAppDatabase(db)));
  return db;
}

/// The database with what the person whose profile is open has gathered: history,
/// marks, bookmarks, searches, and what the trackers keep. For the first profile
/// it is [appDatabaseProvider]'s, and no other file is opened.
///
/// Another one's has a file beside it, which is made by the first statement, and
/// closed as the shared one is.
@Riverpod(keepAlive: true)
AppDatabase profileDatabase(Ref ref) {
  final shared = ref.watch(appDatabaseProvider);
  final id = ref.watch(openProfileIdProvider);
  if (id == Profile.firstId) return shared;
  final directory = ref.watch(appSupportDirectoryProvider);
  final closes = ref.watch(databaseClosesProvider);
  final db = AppDatabase.open(
    File(p.join(directory.path, ProfileNames.file(id))),
  );
  // One clock for the marks of change, whatever file they are in.
  ChangeLog.of(db, clock: ChangeLog.of(shared).clock);
  ref.onDispose(() => closes.add(closeAppDatabase(db)));
  return db;
}

/// What the person whose profile is open has gathered, for whoever writes it in
/// one go: a backup and a sync. The app's pages go to the stores.
@Riverpod(keepAlive: true)
ProfileData profileData(Ref ref) => ProfileData(
  db: ref.watch(profileDatabaseProvider),
  history: ref.watch(historyStoreProvider),
  episodeWatch: ref.watch(episodeWatchStoreProvider),
  bookmarks: ref.watch(bookmarkStoreProvider),
  searches: ref.watch(searchHistoryStoreProvider),
);

/// The files of all the profiles ([ProfileFiles]). Making it opens none.
@Riverpod(keepAlive: true)
ProfileFiles profileFiles(Ref ref) {
  final files = ProfileFiles(
    directory: ref.watch(appSupportDirectoryProvider),
    shared: ref.watch(appDatabaseProvider),
    openId: ref.watch(openProfileIdProvider),
    open: ref.watch(profileDataProvider),
    closing: ref.watch(databaseClosesProvider).add,
  );
  ref.onDispose(files.close);
  return files;
}

/// Closes [db], dropping whatever the close throws: a database whose open
/// failed fails its close too, and nothing waits for a provider that lets its
/// database go, but for start-up's bounded wait ([DatabaseCloses]). The
/// failure is said in a debug line, by its type. [AppDatabase.close] closes
/// once, however often it is called.
Future<void> closeAppDatabase(AppDatabase db) async {
  try {
    await db.close();
  } on Object catch (error) {
    // Dropped: the database is going, whatever its close says.
    talker.debug('Data: closing the database failed (${error.runtimeType})');
  }
}

/// The platform's secure storage, for the tokens and passwords: a
/// [FlutterSecureStore], built as v2 built its own, so that the entries v2
/// wrote are read as they are.
///
/// It is for [secureStoreProvider], which everything else reads, and for the
/// importer, which must not get that one. The importer has a rule of its own
/// for a store that refuses: it writes the plain copy itself, and deletes the
/// copy after a write that worked. With [AppSecrets] behind it a refused write
/// works too, into that very copy, and the importer would delete the only one
/// there is.
///
/// On Windows the plugin keeps every value in one file, and takes a file that
/// it can't read for an empty one: [OneFileSecureStore] is there for that.
///
/// On Linux it has the system ask for the password of a locked key ring at every
/// call: with [KeyRingStore] it is asked for once a launch.
@Riverpod(keepAlive: true)
SecureStore platformSecureStore(Ref ref) => switch (defaultTargetPlatform) {
  TargetPlatform.windows => _windowsStore,
  TargetPlatform.linux => _linuxStore,
  _ => FlutterSecureStore(),
};

/// One for the whole process: a restart inside the app and a reset make new
/// providers while a call of the old ones may still run, and two of these would
/// take the file that is kept during a change from each other.
final OneFileSecureStore _windowsStore = OneFileSecureStore(
  FlutterSecureStore(),
  () async {
    // The plugin's own question, so that it is the plugin's own file.
    final support = await getApplicationSupportDirectory();
    return File(p.join(support.path, OneFileSecureStore.windowsFileName));
  },
);

/// One for the whole process too: a restart inside the app is no new launch, and
/// somebody who left the key ring locked isn't asked again there.
final KeyRingStore _linuxStore = KeyRingStore(FlutterSecureStore());

/// The plain copies of what the platform's store refuses ([SecretCopies]), for
/// [secureStoreProvider] and the importer.
///
/// Start-up overrides it with the platform's own place for them, one for the
/// launch: on Android a file that the system's backup leaves out. Without that,
/// as in a test, they are among the settings.
@Riverpod(keepAlive: true)
SecretCopies secretCopies(Ref ref) =>
    SecretCopies.among(ref.watch(devicePreferencesProvider));

/// Where the app keeps its secrets, for everything but the importer: in
/// [platformSecureStoreProvider]'s store, and in a plain copy when that
/// refuses ([AppSecrets]).
@Riverpod(keepAlive: true)
SecureStore secureStore(Ref ref) => AppSecrets(
  store: ref.watch(platformSecureStoreProvider),
  copies: ref.watch(secretCopiesProvider),
  log: _logData,
);

/// The watch history: every resume position, and Continue Watching.
///
/// Its synchronous view (the `peek` methods) is warm once [dataReadyProvider]
/// has completed, and throws a `StateError` before that.
@Riverpod(keepAlive: true)
HistoryStore historyStore(Ref ref) => HistoryStore(
  ref.watch(profileDatabaseProvider),
  // What the player and Home keep of a title goes with it.
  onTitlesGone: (titles) {
    if (!ref.mounted) return;
    unawaited(ref.read(forgetLastFilmProvider)());
    KnownChannels(ref.read(preferencesProvider)).titlesGone(titles);
    unawaited(
      ListedTitlesStore(ref.read(profileDatabaseProvider))
          .titlesGone(titles)
          .onError((error, _) {
            talker.warning('Marks were not deleted (${error.runtimeType})');
          }),
    );
  },
);

/// The episode-watch marks: which episodes the user marked watched or unwatched.
///
/// Its synchronous view is warm once [dataReadyProvider] has completed.
@Riverpod(keepAlive: true)
EpisodeWatchStore episodeWatchStore(Ref ref) =>
    EpisodeWatchStore(ref.watch(profileDatabaseProvider));

/// The bookmarks: the user's library.
///
/// Its synchronous view is warm once [dataReadyProvider] has completed.
@Riverpod(keepAlive: true)
BookmarkStore bookmarkStore(Ref ref) =>
    BookmarkStore(ref.watch(profileDatabaseProvider));

/// The collections that the person made of their bookmarks.
@Riverpod(keepAlive: true)
CollectionStore collectionStore(Ref ref) =>
    CollectionStore(ref.watch(profileDatabaseProvider));

/// The records of the downloads, with a snapshot of each title.
///
/// It has no synchronous view, and so nothing to warm.
@Riverpod(keepAlive: true)
DownloadRecordStore downloadRecordStore(Ref ref) =>
    DownloadRecordStore(ref.watch(appDatabaseProvider));

/// The recent search queries.
///
/// Its synchronous view is warm once [dataReadyProvider] has completed.
///
/// Not v2's `SearchHistoryStore` of `lib/features/search/data/`, which has a
/// provider of the same name: never import both files without a prefix.
@Riverpod(keepAlive: true)
SearchHistoryStore searchHistoryStore(Ref ref) =>
    SearchHistoryStore(ref.watch(profileDatabaseProvider));

/// What extensions keep for themselves: their own storage and their preferences.
///
/// Its synchronous view is warm once [dataReadyProvider] has completed.
@Riverpod(keepAlive: true)
ExtensionDataStore extensionDataStore(Ref ref) =>
    ExtensionDataStore(ref.watch(appDatabaseProvider));

/// The places extensions come from, for the four systems: repositories,
/// collections of repositories and Stremio add-ons, with the addresses the
/// user removed.
@Riverpod(keepAlive: true)
ExtensionRepositoryStore extensionRepositoryStore(Ref ref) =>
    ExtensionRepositoryStore(ref.watch(appDatabaseProvider));

/// The plugins the four systems know: installed ones, ones only seen in a
/// listing, and ones that only carry a choice of the user's (a Nuvio
/// scraper's switch).
@Riverpod(keepAlive: true)
ExtensionPluginStore extensionPluginStore(Ref ref) =>
    ExtensionPluginStore(ref.watch(appDatabaseProvider));

/// The extensions that failed to load or run, with the reason.
@Riverpod(keepAlive: true)
ExtensionFailureStore extensionFailureStore(Ref ref) =>
    ExtensionFailureStore(ref.watch(appDatabaseProvider));

/// One action's writes to the extension rows (a pass's step, or the person's
/// add, remove, install or uninstall) in one transaction, on the write queue
/// the three stores above share over the same database: a join that watches
/// the rows sees one emission per action.
@Riverpod(keepAlive: true)
ExtensionCatalogStore extensionCatalogStore(Ref ref) =>
    ExtensionCatalogStore(ref.watch(appDatabaseProvider));

/// Whose the settings saved for Nuvio's scrapers are, and the rows that hold
/// them (plan 6G, 6G-R18). What is in the rows only the vault of
/// `nuvioSettingsVaultProvider` reads.
///
/// [dataReadyProvider] has it note who shares those that v2 left.
@Riverpod(keepAlive: true)
NuvioSettingsStore nuvioSettingsStore(Ref ref) =>
    NuvioSettingsStore(ref.watch(appDatabaseProvider));

/// The values the tracking sync keeps between runs: today the queue of tracking
/// writes that wait to be sent.
///
/// Its synchronous view is warm once [dataReadyProvider] has completed.
@Riverpod(keepAlive: true)
TrackerSyncStore trackerSyncStore(Ref ref) =>
    TrackerSyncStore(ref.watch(profileDatabaseProvider));

/// The homes Home showed, of up to four providers, each kept for the next
/// start to show first.
///
/// It has no synchronous view, and so nothing to warm: [dataReadyProvider]
/// leaves it alone.
@Riverpod(keepAlive: true)
HomeSnapshotStore homeSnapshotStore(Ref ref) =>
    HomeSnapshotStore(ref.watch(appDatabaseProvider));

/// The importer of the user's v2 data into the database, the preferences and
/// the secure store.
///
/// There is one per database, and this is it: never build a [V2Importer] of your
/// own. Each importer counts an attempt to read a v2 box, so two would count the
/// same read twice and give up on a box after fewer crashes than the rule
/// allows, and their runs would not join.
///
/// Its `extensions` step reads v2's legacy SharedPreferences through
/// [AppLegacyPrefsSource], and writes nothing there.
///
/// Its downloads step asks [v2DownloadFolders] where v2's downloads are, and
/// only looks at them.
///
/// It reads v2's boxes from [appSupportDirectoryProvider]'s directory, and
/// writes nothing there. Its log goes to the app's logger, each message at the
/// level the importer gave it. The messages hold counts, reasons and error
/// types, never a key or a value.
///
/// [dataReadyProvider] runs it, or joins a run that is already in flight, such
/// as the one start-up's migration screen starts with `run(onProgress:)`.
@Riverpod(keepAlive: true)
V2Importer v2Importer(Ref ref) {
  final prefs = ref.watch(devicePreferencesProvider);
  final support = ref.watch(appSupportDirectoryProvider);
  return V2Importer(
    db: ref.watch(appDatabaseProvider),
    prefs: prefs,
    secure: ref.watch(platformSecureStoreProvider),
    copies: ref.watch(secretCopiesProvider),
    v2Directory: support,
    legacyPrefs: const AppLegacyPrefsSource(),
    downloadFolders: () => v2DownloadFolders(support: support, prefs: prefs),
    log: _logData,
  );
}

/// Passes a message of the importer or of [AppSecrets] to the app's logger, at
/// the level it was given.
///
/// Neither's messages hold a key or a value, so they go through as they are.
void _logData(LogLevel level, String message) {
  switch (level) {
    case LogLevel.debug:
      talker.debug(message);
    case LogLevel.info:
      talker.info(message);
    case LogLevel.warning:
      talker.warning(message);
    case LogLevel.error:
      talker.error(message);
  }
}

/// Completes once what belongs to everybody can be read while somebody still has
/// to say who they are: [dataReadyProvider] completes it then, for downloads and
/// extensions, which wait for nobody. Where nobody is asked it never does.
@Riverpod(keepAlive: true)
Completer<void> sharedDataReady(Ref ref) => Completer<void>();

/// Completes when the data layer can be read: the v2 import is done, somebody has
/// said who they are where that is asked, and the synchronous view of every store
/// is warm.
///
/// Await `dataReadyProvider.future` before anything reads the v2 storage
/// adapters (`storageServiceProvider`, and with it the history and the player) or
/// the player's settings (`playerSettingsProvider`). A view's `peek` methods throw a `StateError` until it completes.
/// Override [appSupportDirectoryProvider] and [preferencesProvider] first.
///
/// **What it does.** Unless the importer's status is [ImportStatus.done], or
/// the import was put off for this launch ([V2Importer.postpone]), it awaits
/// [V2Importer.run]. That starts the import, goes on with an interrupted
/// one, or joins the run already in flight, such as the one start-up's migration
/// screen started: a run is marked done only at its very end, after the history
/// is pruned, so a run in flight is never taken for a finished import. With
/// nothing to import ([ImportStatus.notNeeded]) `run` only marks the import
/// done. Then, once for good, it notes which Nuvio repositories are there, since
/// they alone share the settings that v2 left ([NuvioSettingsStore.noteShares]):
/// not before the import, which brings them, and not after somebody can add one.
/// An import that was put off adds those of v2 to the note itself.
/// Then it warms the views of the six stores that have one, in parallel;
/// [downloadRecordStoreProvider]'s and [homeSnapshotStoreProvider]'s stores
/// have none.
///
/// **Who is there** (batch 1, part 0). With [PrefKeys.openProfile] in the settings
/// somebody may have to be asked first, so nothing of a person's is read before
/// that is known, and answered (`Profiles.chosen`). Without it there is one
/// profile and nobody to ask, and the list of them is only looked at beside the
/// rest.
///
/// **Once, and in that order.** A view belongs to its provider's single store
/// instance, sees only that instance's writes, and is warmed once: `warm()`
/// never reads the tables again. So a view is warmed only after the import, or
/// the run this joined, has completed. One built earlier would not hold what the
/// import wrote.
///
/// **A failed import.** When `run()` throws a [V2ImportException], this
/// provider completes with that error, and no view is warmed. Riverpod does not
/// retry it: the provider turns off the automatic retry, which would otherwise
/// run the import again in the background, up to ten times, while the user
/// decides. What the migration screen may offer:
///
/// - **Try again** invalidates this provider. It then runs the import again,
///   which goes on from the steps that are not done.
/// - **Without that part, or without the rest** calls
///   [V2Importer.giveUpOnNext] on [v2ImporterProvider]'s importer, once or until
///   it answers null, then invalidates this provider: the run after it goes on
///   with what is left.
/// - **Not now** calls [V2Importer.postpone], then invalidates this provider,
///   which only warms the views. The next launch goes on with the import.
///
/// Offer them only after `run()` has thrown: nothing is given up while a run is
/// in flight. When the failure is logged, log
/// the exception's `toString()` alone and never its `cause`: the text of a SQLite
/// error holds the values of the row that failed.
///
/// Any other failure (a warm-up fails, or the database cannot be opened once the
/// import is done or put off) completes this provider with that error as it is.
/// Before that, a database that cannot be opened is a [V2ImportException] without
/// a step. There is no part to go on without either way, and "Try again" asks
/// again.
@Riverpod(keepAlive: true, retry: neverRetry)
Future<void> dataReady(Ref ref) async {
  // Everything is read before the first await: a provider's ref can no longer
  // be used once the provider has been disposed or built again.
  final importer = ref.watch(v2ImporterProvider);
  final history = ref.watch(historyStoreProvider);
  final episodeWatch = ref.watch(episodeWatchStoreProvider);
  final bookmarks = ref.watch(bookmarkStoreProvider);
  final searchHistory = ref.watch(searchHistoryStoreProvider);
  final extensionData = ref.watch(extensionDataStoreProvider);
  final trackerSync = ref.watch(trackerSyncStoreProvider);
  final nuvioSettings = ref.watch(nuvioSettingsStoreProvider);
  final shared = ref.watch(sharedDataReadyProvider);
  final prefs = ref.watch(devicePreferencesProvider);
  // Read, not watched: another list of profiles is no reason to begin again.
  final profiles = ref.read(profilesProvider.notifier);

  // Not `status()`, which looks for v2's files as well: when it can't, that is
  // the run's to say, as a V2ImportException.
  if (!importer.isPostponed && !importer.peekDone()) await importer.run();

  try {
    await nuvioSettings.noteShares();
  } on Object catch (error) {
    // Whoever reads those settings, or adds a repository, notes it first, and
    // does neither while it can't: that keeps no app from starting.
    talker.warning(
      "Data: whose Nuvio's settings are could not be noted "
      '(${error.runtimeType})',
    );
  }

  final everybodys = extensionData.warm();
  final chosen = profiles.chosen(
    onAsked: () => everybodys.then((_) {
      if (!shared.isCompleted) shared.complete();
    }).ignore(),
  );
  if (prefs.peek(PrefKeys.openProfile) != null) {
    await Future.wait([everybodys, chosen]);
    // A person took their time, and the root may be another one's by now.
    if (!ref.mounted) return;
  }
  await Future.wait([
    history.warm(),
    episodeWatch.warm(),
    bookmarks.warm(),
    searchHistory.warm(),
    trackerSync.warm(),
    everybodys,
    chosen,
  ]);
}
