import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:collection/collection.dart';
import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/services.dart' show PlatformException;
import 'package:meta/meta.dart';
import 'package:sky_core/sky_core.dart'
    show DownloadPhase, ExtensionId, ExtensionSystem, LogLevel;

import '../db/app_database.dart';
import '../db/value_free_errors.dart';
import '../extensions/removed_address.dart' show KnownRepositories;
import '../models/bookmark.dart';
import '../models/download_models.dart';
import '../portable/change_log.dart';
import '../portable/personal_tables.dart';
import '../portable/portable_record.dart' show PortableKind;
import '../prefs/pref_key.dart';
import '../prefs/pref_keys.dart';
import '../prefs/preferences.dart';
import '../secure/key_ring_store.dart';
import '../secure/patiently.dart';
import '../secure/secret_copies.dart';
import '../secure/secure_store.dart';
import '../stores/bookmark_store.dart';
import '../stores/download_record_store.dart';
import '../stores/episode_watch_store.dart';
import '../stores/extension_data_store.dart';
import '../stores/extension_settings_home.dart'
    show
        adoptStorage,
        fillWebsites,
        insertStamps,
        settledPlugins,
        stampsOfTheImport;
import '../stores/history_store.dart';
import '../stores/nuvio_shares.dart' show shareNuvioRowsLate;
import '../stores/removed_repositories.dart' show concealImported;
import '../stores/search_history_store.dart';
import '../stores/tracker_sync_store.dart';
import 'import_models.dart';
import 'legacy_extension_state.dart';
import 'row_mappers.dart';
import 'v2_box_mappings.dart';
import 'v2_box_reader.dart';
import 'v2_download_files.dart';

/// Rows written per batch, and how often a step reports its progress.
const int _batchSize = 250;

/// How many reads of a box may end the app before its step is skipped
/// (1I Rulings 34 and 39).
const int _crashesBeforeSkip = 3;

/// How long a read the system refused waits before it is made again
/// (1I Ruling 41).
const Duration _retryPause = Duration(milliseconds: 500);

/// How long the files of v2's downloads have to answer, in seconds that the app
/// was awake for (7A-R10).
const Duration _filesPatience = Duration(seconds: 30);

/// The bounds of the stores whose tables the import fills ([HistoryStore],
/// [EpisodeWatchStore]). It keeps to them itself, for only it knows which rows
/// are v2's.
const int _maxTitles = 1000;
const int _maxEpisodes = 10000;
const int _maxMarks = 20000;

/// The secrets of each tracker's sign-in, by the name that its marks in
/// `TrackerSync` have for a service. The marks tell of a sign-in that a person
/// made or ended in v3 (`TrackerMarks` in the app).
const Map<String, List<String>> _trackerSecrets = {
  'trakt': [
    SecureKeys.traktAccessToken,
    SecureKeys.traktRefreshToken,
    SecureKeys.traktTokenExpiresAt,
  ],
  'simkl': [
    SecureKeys.simklAccessToken,
    SecureKeys.simklRefreshToken,
    SecureKeys.simklTokenExpiresAt,
  ],
  'mal': [SecureKeys.malAccessToken, SecureKeys.malRefreshToken],
  'anilist': [SecureKeys.anilistAccessToken],
};
// The marks that v3 makes by itself where it finds nobody signed in. Whoever has
// signed out in v3 has another one (`TrackerMark.left`, `DebridMark.off`).
const String _nobodyFound = 'none';
const String _noDebridFound = 'off';
const List<String> _debridSecrets = [
  SecureKeys.debridProvider,
  SecureKeys.debridApiKey,
  SecureKeys.debridUsername,
];

/// The password of each account for subtitles, and the setting with its name.
const Map<String, PrefKey<String?>> _subtitleNames = {
  SecureKeys.playerOsPass: PrefKeys.playerOsUser,
  SecureKeys.playerSubdlPass: PrefKeys.playerSubdlEmail,
};

// The states of a checkpoint row (see `ImportCheckpoints`).
const String _reading = 'reading';
const String _writing = 'writing';
const String _done = 'done';

// The notes the importer adds. They hold counts, reasons and error types,
// never a key or a value from v2's data: history and library keys are URLs,
// and the settings hold tokens.
const String _alreadyDone = 'already done';
const String _endedTheApp =
    'skipped: reading this box ended the app three times';
const String _skippedByUser = 'skipped by the user after a failed import';
const String _salvagedRows =
    'a salvaged row may hold an older value, and an entry deleted in v2 may '
    'be back';
// Reports hold it, and [V2Importer.hasReadDownloads] looks for it there.
const String _foldersUnknown = 'the folders of the downloads were not known';
const String _filesSilent =
    'the files of the downloads did not answer, so the box was read alone';
const String _unreadableBox =
    'the box was damaged past reading, and nothing came from it';
// [V2Importer.missing] and the prune look for these in the reports: the first
// after the name of a table, both that and the second with a number after them.
const String _besideRows =
    ': rows were there already and stay; entries left out for them, or past '
    'the bound';
const String _deletedInV3 = ': entries that were deleted in v3 left out: ';
const String _signInsLeftOut =
    'sign-ins left out, for nobody could say whether v3 had changed them';
// The names that this app has for them follow it, with a comma between.
const String _signInsLeftOutAre = 'the sign-ins left out: ';
// A number follows it. A step with it has settings to lose where a system
// refuses them in silence.
const String _keptPlain =
    'secrets kept as plaintext preferences, as in v2, because the secure store '
    'refused them: ';
const String _keysUnread =
    "v2's own preferences could not be read, so only what lies in the folders "
    'of the extensions came over';
const String _listUnread =
    'nobody can say which extensions v2 had installed: a folder or a list of '
    'them could not be read';
const String _settingsLost =
    'the system had not saved the settings, and they could not be brought again';
const String _signInsLost =
    "the system's secure store has lost entries of an earlier version";
// A number follows it.
const String _toInstallAgain = 'extensions that have to be installed again: ';
// The time follows it, in milliseconds.
const String _stampsAreOf = 'the time of the stamps on the settings: ';
const String _triedAgain = 'tried again later';
const String _fromAside = 'from a copy that v2 had moved aside';
const String _gone = "v2's data was not there any more";
// The launch follows it, which is over when another one reads this.
const String _toConfirm = 'its settings have to be on the disk after launch ';

/// Whether [note] says that a step hasn't brought everything.
bool _saysMissing(String note) =>
    note == _foldersUnknown ||
    note == _keysUnread ||
    note == _listUnread ||
    note == _settingsLost ||
    note.startsWith(v2FilesUnused) ||
    note.startsWith(_signInsLeftOut);

/// Whether what [note] says has a line of its own in the log already.
bool _isLogged(String note) =>
    note == _foldersUnknown || note.startsWith(v2FilesUnused);

/// Whether [note], of a step that is tried again, stays when the try has brought
/// something: what it says is still so. The others are of the run before.
bool _isLasting(String note) =>
    note == _signInsLost ||
    note.startsWith(_keptPlain) ||
    note.startsWith(_toConfirm) ||
    note.startsWith(_stampsAreOf) ||
    note.contains(_besideRows);

/// Moves a tester's v2 install into the new database, preferences and secure
/// store, once, at the first launch of v3.
///
/// **One per database.** The app makes one importer for its database and
/// shares it. Two would each record an attempt for the same read of a box,
/// and so skip it after fewer crashes than the rule allows, and their runs
/// would not join.
///
/// **Read-only.** v2's five Hive boxes are read through [V2BoxReader], which
/// copies a box's bytes into memory and parses them in a worker isolate, and
/// never writes, renames, deletes, truncates or locks anything in the v2
/// directory. What can be salvaged from a damaged box is imported, and the
/// step's notes say what that means. The downloads step also reads the files
/// that v2's download package left ([V2DownloadFiles]) and looks for the
/// downloads themselves; the package is never asked. The extensions step reads
/// v2's legacy SharedPreferences keys through a [LegacyPrefsSource], which only
/// gets a value, and v2's extension folders and files as bytes
/// ([readLegacyExtensionState]). Neither changes any of them.
///
/// **Off the main isolate.** Each box is parsed and mapped into rows in one
/// worker ([V2BoxReader.readWith]); the main isolate gets the rows, builds the
/// statements 250 rows at a time, and yields between batches. The downloads are
/// joined with their files in that worker too, and a title snapshot gets its
/// JSON and its hash there. The extensions step reads the legacy keys on the
/// calling isolate, where v2's values are in memory already (Ruling 2C-2), and
/// reads and parses the extension folders and files in `Isolate.run`. It
/// fetches the Nuvio scraper settings on the calling isolate too, and decodes
/// them in `Isolate.run`. It plans its rows on the calling isolate.
///
/// **It only adds** (7A-R1). The app can be in use before the import comes, so a
/// row or a setting that is there stays, a sign-in that a person made or ended in
/// v3 is not written over, no row of v3's is removed, and what v2 kept no time
/// for comes before the oldest that is there. A first import finds empty tables,
/// and looks no key up. One row is changed: that of an extension v3 has only
/// listed, whose copy v2 left in its folder.
///
/// **Steps.** The seven [ImportStep]s run in order. Each writes its rows whole,
/// in one transaction, and in that transaction counts those that are there
/// against the distinct keys it wrote (writing them again once when a count does
/// not match) and records its `done` checkpoint, which keeps the notes that the
/// step's row had. A run killed half-way therefore leaves each step written
/// whole or not at all, and the next run goes on from the first step that is
/// not done: no row is lost or written twice. The settings and extensions steps
/// write their preferences before that transaction and the secrets step writes
/// the secure store before its checkpoint; all are writes that can be made again.
///
/// **A box that cannot be read** never stops every launch.
/// - Before reading a step's box the importer counts the attempt. A read that
///   succeeds clears the count; a read that returns a failure takes back only
///   its own attempt, so the count keeps the reads that ended the app, and a
///   retry counts on top of them. A step that starts with three such reads
///   (the app was killed while reading, three times) is recorded done and
///   unread, with a note (1I Rulings 34, 39 and 41).
/// - A read that fails while the app lives (its worker died or could not
///   start, or the system refused the file) is made once more, after a pause
///   of 500 ms when the system refused the file, so that a passing condition
///   such as too many open files can clear; when it fails again, the step is
///   recorded the same way (1I Rulings 37 and 41).
/// - The downloads are in two places, their box and the files of v2's package,
///   and neither takes the other along (5A-R5). When reading both is given up
///   on, the box is read alone, and its downloads come over without a state;
///   when that brings nothing, the files alone, and the finished downloads come
///   over by the names of their files. These reads are counted as well: the
///   box alone isn't read after four that ended the app, nor the files after
///   five. A box that is missing has its files read in the same attempt.
/// - The extensions step reads no box, and keeps no such count of its own.
///   If its reads end the app every time, the count of the launches the
///   import began and did not finish ([PrefKeys.v2ImportInterruptedLaunches])
///   catches it: after two, start-up offers to skip the part it stops at. A
///   legacy key that cannot be read while others can, or a worker that fails,
///   fails the run (below). When none can be read, twice, only the folders
///   come over, and [missing] tells of it. A file or folder the system refuses
///   is skipped like a missing one: its entries are not imported, and the
///   step is still recorded done (backlog b2c-2).
///
/// **Other failures** throw a [V2ImportException], whose text names the step
/// and the error's type and nothing of v2's data: a full disk, a preference or
/// secure-store write that fails, a legacy key the [LegacyPrefsSource] cannot
/// read (1I Rulings 37 and 38). They leave the import
/// [ImportStatus.interrupted], and the app offers to try again, or to go on
/// without that step ([giveUpOnNext]), or without the rest, one step after the
/// other. [missing] says what didn't come over.
///
/// **At the end** the history and the episode-watch marks are pruned to their
/// bounds, of what the import itself wrote. Then the room freed in the file is
/// given back to the system (`PRAGMA incremental_vacuum`, 1I Ruling 47), and
/// then [PrefKeys.v2ImportVersion] is set, so that nothing warms a store's view
/// of the unpruned import. None of it stops an import that is over (7A-R5): a
/// prune that fails is logged and the version is set all the same, and a version
/// that can't be saved is logged too, and the next launch sets it.
///
/// **Trying again.** What [missing] names a person can have tried again later, in
/// the app that is in use ([tryAgain]). Until a step's new rows are there its
/// checkpoint stays as it was, so a try that fails or is killed changes nothing.
///
/// Its notes and its log carry counts, reasons and error types, never a key or
/// a value.
class V2Importer {
  /// An importer of the v2 install in [v2Directory] into [db], [prefs] and
  /// [secure].
  ///
  /// [legacyPrefs] is where the extensions step reads v2's legacy
  /// SharedPreferences keys. It is optional (Rulings 2C-9 and 2C-19): left
  /// out, it is a source that holds no key, and the step imports what v2's
  /// extension folders hold and none of its keys. The app's provider of the
  /// importer passes the app's source, which reads v2's SharedPreferences.
  ///
  /// [downloadFolders] says where v2's downloads are, and the files that say
  /// how far each came. It is asked when the downloads step starts, for the
  /// settings step brings the folder that a person had chosen. Left out, the
  /// downloads come over as the box alone has them, without a state; when it
  /// throws, the files in [v2Directory] still count.
  ///
  /// [log] hears the importer's progress and problems, as counts. [clock]
  /// stamps the rows v2 kept no time for (bookmarks, marks, search queries,
  /// extension data, and the extension rows' times v2 did not keep) and the
  /// checkpoints; the device's clock when none is given.
  ///
  /// [log] runs in the zone the importer is made in, the app's, with its error
  /// handler, and so does what it starts; never in the zone of one of the
  /// import's database transactions.
  ///
  /// For tests: [debugAfterBatch] is called inside a step's transaction after
  /// each batch it writes, with the rows the step has written so far, and
  /// [debugBeforeParse] once a read's attempt has been recorded, just before
  /// the read, with the first step the read is for (the extensions step
  /// records no attempt, so it is never called for it). What either throws
  /// ends the run, as a kill of the app would. [debugReader] replaces the
  /// reader of [v2Directory], and [debugDelay] the wait before a read the
  /// system refused is made again. [debugPatience] is how many seconds a thing
  /// gets that may never answer. [debugLaunch] tells one launch of the app from
  /// another.
  V2Importer({
    required this._db,
    required this._prefs,
    required this._secure,
    required this._copies,
    required Directory v2Directory,
    LegacyPrefsSource? legacyPrefs,
    this._downloadFolders,
    void Function(LogLevel level, String message)? log,
    DateTime Function()? clock,
    @visibleForTesting this._debugAfterBatch,
    @visibleForTesting this._debugBeforeParse,
    @visibleForTesting V2BoxReader? debugReader,
    @visibleForTesting Future<void> Function(Duration duration)? debugDelay,
    @visibleForTesting this._debugPatience,
    @visibleForTesting int? debugLaunch,
  }) : _v2Directory = v2Directory,
       _legacyPrefs = legacyPrefs ?? const _NoLegacyPrefs(),
       _reader = debugReader ?? V2BoxReader(v2Directory),
       _log = log == null ? null : Zone.current.bindBinaryCallback(log),
       _clock = clock ?? DateTime.now,
       _launch = debugLaunch ?? pid,
       _delay = debugDelay ?? _wait;

  /// The importer's version. An import is done when [PrefKeys.v2ImportVersion]
  /// is at least this, and a checkpoint counts only at this version.
  ///
  /// **Bumping it imports v2's data again, beside the live v3 rows.** An install
  /// whose import is done at the old version, and whose v2 boxes are still
  /// there (the importer never deletes them), runs every step again. What the
  /// user changed in v3 stays (7A-R1), but a row or a setting deleted in v3 is
  /// back. So a bump needs a migration plan of its own, which says what runs
  /// again and what happens to what v3 has deleted, and not just a new number.
  /// Of the SkyStream extensions whose address is settled nothing comes again
  /// (plan 6C, 6C-13): v2's settings may be another address's.
  /// A Nuvio scraper's settings stay too, but a repository that v3 has removed
  /// comes back with a share in what v2 left ([shareNuvioRowsLate]).
  static const int version = 1;

  final AppDatabase _db;
  final Preferences _prefs;
  final SecureStore _secure;
  final SecretCopies _copies;
  final Directory _v2Directory;
  final LegacyPrefsSource _legacyPrefs;
  final Future<V2DownloadFolders> Function()? _downloadFolders;
  final V2BoxReader _reader;
  final void Function(LogLevel level, String message)? _log;
  final DateTime Function() _clock;
  final void Function(ImportStep step, int written)? _debugAfterBatch;
  final void Function(ImportStep step)? _debugBeforeParse;
  final Future<void> Function(Duration duration) _delay;
  final int? _debugPatience;

  /// This launch of the app, which goes on where the app starts itself anew.
  final int _launch;

  /// The run or skip in flight, and the listeners of its progress.
  Future<ImportReport>? _inFlight;
  _Progress? _inFlightProgress;

  /// The [giveUpOnNext] in flight.
  Future<ImportStep?>? _givingUp;

  /// The [tryAgain] in flight.
  Future<ImportRetry>? _retry;

  /// Whether the files of v2's downloads never answered in this process, and
  /// whether the question where they are never did. A worker may still wait for
  /// them.
  bool _areFilesSilent = false;
  bool _areFoldersSilent = false;

  /// The folder for downloads in v2's settings, once they were read in this
  /// process.
  ({String? path})? _v2Folder;

  /// Whether the import is done, from the preferences alone: no I/O, so it can
  /// be asked before the first frame.
  bool peekDone() => _prefs.peek(PrefKeys.v2ImportVersion) >= version;

  /// Whether all that v2's downloader had written down of its downloads was read
  /// when they came over, so that nobody needs it any more. True as well when
  /// there was nothing of v2's.
  Future<bool> hasReadDownloads() async {
    if (!peekDone()) return false;
    final row = (await _checkpoints())[ImportStep.downloads];
    if (row == null) return true;
    final report = _alreadyDoneReport(row);
    return report.verified &&
        report.outcome != BoxReadOutcome.unreadable &&
        !report.notes.any(
          (note) => note.startsWith(v2FilesUnused) || note == _foldersUnknown,
        );
  }

  /// Where the import stands: [ImportStatus.done] when [peekDone];
  /// [ImportStatus.interrupted] when a run has left a checkpoint at this
  /// version; else [ImportStatus.pending] when the v2 directory holds one of
  /// v2's boxes, or one v2 moved aside ([V2BoxReader.hasV2Data], and it fails as
  /// that does), and [ImportStatus.notNeeded] when it holds none.
  Future<ImportStatus> status() async {
    if (peekDone()) return ImportStatus.done;
    if ((await _checkpoints()).isNotEmpty) return ImportStatus.interrupted;
    return await _reader.hasV2Data()
        ? ImportStatus.pending
        : ImportStatus.notNeeded;
  }

  /// Runs the import, or goes on with one that was interrupted, and reports
  /// how each step went.
  ///
  /// When the import is done it returns at once, with each step's report as
  /// its checkpoint recorded it and noted `already done`. When there is
  /// nothing to import it marks the import done and returns an empty report.
  ///
  /// A call while a run is in flight joins it: it gets the same future, and
  /// [onProgress] hears the latest event at once and every event after it. A
  /// call after it has ended, finished or failed, starts another.
  ///
  /// [onProgress] runs in the zone it was passed in, as the importer's log
  /// runs in the zone the importer was made in: the caller's zone, with its
  /// error handler (or a widget test's fake clock), and never the zone of one
  /// of the import's database transactions, so a listener that uses the
  /// database does not join one. A listener that throws is logged and does
  /// not stop the import.
  ///
  /// It ends a [postpone]. A failure that is no data problem throws a
  /// [V2ImportException], which says whether there was no room.
  Future<ImportReport> run({
    void Function(ImportProgress progress)? onProgress,
  }) {
    _prefs.isV2ImportPutOff = false;
    final inFlight = _inFlight;
    if (inFlight != null) {
      _inFlightProgress!.listen(onProgress);
      return inFlight;
    }
    final progress = _Progress(_say)..listen(onProgress);
    _inFlightProgress = progress;
    // A step that is being given up on is recorded first, or could not be: a run
    // that joined that would end with the import not done.
    final givingUp = _givingUp;
    return _inFlight =
        _guarded(progress, (progress, where) async {
          if (givingUp != null) {
            await givingUp.then<void>((_) {}, onError: (Object _) {});
          }
          return _execute(progress, where);
        }).whenComplete(() {
          _inFlight = null;
          _inFlightProgress = null;
        });
  }

  /// Leaves what hasn't come over for another launch: nobody runs the import by
  /// himself any more in this process (the app's `dataReady` asks
  /// [isPostponed]), nor an importer that is made later over the same settings
  /// ([Preferences.isV2ImportPutOff]). It writes nothing and gives nothing up.
  /// The next [run] takes it back.
  void postpone() => _prefs.isV2ImportPutOff = true;

  /// Whether the import waits for another launch, or for somebody who calls
  /// [run]. False while a run is under way, which has to be waited for.
  bool get isPostponed => _prefs.isV2ImportPutOff && _inFlight == null;

  /// The first step that isn't done, by the checkpoints alone, or null when none
  /// is left or the import is done. It reads only, and looks at nothing of v2's.
  Future<ImportStep?> nextStep() async =>
      peekDone() ? null : _nextOf(await _checkpoints());

  static ImportStep? _nextOf(Map<ImportStep, ImportCheckpointRow> done) =>
      ImportStep.values.firstWhereOrNull((it) => done[it]?.state != _done);

  /// Gives up on the step that [nextStep] names, at the user's choice, and on
  /// nothing else (7A-R2): it is recorded done and unread, not verified, with
  /// the note `skipped by the user after a failed import`. It returns that step,
  /// or null when none is left. The import isn't done by it: [run] goes on with
  /// the others.
  ///
  /// What follows from the gap is the later steps' to say: without v2's settings
  /// the downloads step can't know the folder a person had chosen, so its report
  /// says so, and [hasReadDownloads] stays false.
  ///
  /// One call gives up one step: a call while another is under way gets that
  /// one's answer, and a [run] that is called meanwhile begins after it. A call
  /// while a run is under way gives nothing up. It gets the run's exception when
  /// that fails, and null when it ends well, for then no step is left.
  /// A failure throws a [V2ImportException], and nothing is recorded.
  Future<ImportStep?> giveUpOnNext() {
    final running = _inFlight;
    if (running != null) return running.then((_) => null);
    return _givingUp ??= _guarded(
      _Progress(_say),
      _giveUpOnNext,
    ).whenComplete(() => _givingUp = null);
  }

  Future<ImportStep?> _giveUpOnNext(_Progress progress, _Where where) async {
    final checkpoints = await _checkpoints();
    final step = peekDone() ? null : _nextOf(checkpoints);
    if (step == null) return null;
    where.step = step;
    await _ImportRun(
      this,
      progress,
      checkpoints,
      where,
    )._recordGivenUp(step, _skippedByUser);
    _say(LogLevel.warning, '${step.name}: $_skippedByUser');
    return step;
  }

  /// What didn't come over, by the checkpoints alone: no run is needed in this
  /// process, and nothing of v2's is looked at. While the import isn't done it
  /// tells of the steps that are over; the others may still come, and aren't
  /// missing.
  ///
  /// The settings that an earlier launch brought late are looked for here first
  /// ([_confirmLate]).
  Future<ImportMissing> missing() async {
    final rows = await _confirmLate(await _checkpoints());
    final steps = <ImportStep>{};
    final byUser = <ImportStep>{};
    var extensions = 0;
    var signInsLost = false;
    for (final step in ImportStep.values) {
      final row = rows[step];
      if (row == null || row.state != _done) continue;
      final notes = _notesOf(row.notesJson);
      if (row.outcome == BoxReadOutcome.unreadable.name ||
          notes.any(_saysMissing)) {
        steps.add(step);
      }
      if (notes.contains(_skippedByUser)) byUser.add(step);
      if (notes.contains(_signInsLost)) signInsLost = true;
      for (final note in notes) {
        if (!note.startsWith(_toInstallAgain)) continue;
        extensions += int.tryParse(note.substring(_toInstallAgain.length)) ?? 0;
      }
    }
    return ImportMissing(
      steps: Set.unmodifiable(steps),
      givenUpByUser: Set.unmodifiable(byUser),
      extensionsToInstall: extensions,
      signInsLost: signInsLost,
    );
  }

  /// [rows], with an answer to each [_toConfirm] of an earlier launch: whether the
  /// settings that a step had brought late were there when this one opened them.
  /// Those of the first run are asked for as the import goes on ([_execute]), which
  /// it doesn't any more here.
  Future<Map<ImportStep, ImportCheckpointRow>> _confirmLate(
    Map<ImportStep, ImportCheckpointRow> rows,
  ) async {
    final confirmed = {...rows};
    for (final MapEntry(key: step, value: row) in rows.entries) {
      final notes = _notesOf(row.notesJson);
      if (!notes.any(
        (note) => note.startsWith(_toConfirm) && note != '$_toConfirm$_launch',
      )) {
        continue;
      }
      final notesJson = jsonEncode([
        ...notes.where((note) => !note.startsWith(_toConfirm)),
        if (!_prefs.v2SettingsBroughtBefore.contains(step.name)) _settingsLost,
      ]);
      await (_db.update(_db.importCheckpoints)
            ..where((t) => t.step.equals(step.name)))
          .write(ImportCheckpointsCompanion(notesJson: Value(notesJson)));
      confirmed[step] = row.copyWith(notesJson: notesJson);
    }
    return confirmed;
  }

  /// Tries once more to bring over what [missing] names, and nothing else, in the
  /// app that is in use (plan 7A, part B). Whoever calls it starts the app anew
  /// when anything has come ([ImportRetry.hasChanged]): the stores' views, the
  /// sign-ins and the extensions know nothing of it before.
  ///
  /// - **What a person did or deleted in v3 stays.** Beside what the import
  ///   leaves alone anyway (7A-R1), a title, an episode, a mark or a bookmark that
  ///   was deleted in v3 stays out, and a sign-in that was ended there. v3 keeps no
  ///   trace of a deleted search, of a download's entry that was removed while its
  ///   film stayed, and of what was deleted before a sync was joined: v2's come.
  /// - **A step that had brought its rows** and lacks only what its notes name
  ///   gets that alone. A row of its that isn't there any more is one that
  ///   somebody has deleted: of a download, say, v3 keeps no other trace.
  /// - **A step's checkpoint stays as it was** until its new rows are written, in
  ///   their transaction. So a try that fails, or that is killed, leaves the step
  ///   named as missing and everything else as it was; the import stays done.
  /// - **A box that gives nothing** may have a copy that v2 had moved aside when
  ///   it wouldn't open. Such a copy is older than the box, and is read here
  ///   alone, the newest first.
  /// - **v2's settings of an extension** go to the code they were v2's for, and to
  ///   no other: [stampsOfTheImport].
  ///
  /// It throws nothing of the import's: [ImportRetry.trouble] says why it ended
  /// early. A call while another is under way gets that one's answer. While the
  /// import isn't done, or runs, it does nothing.
  Future<ImportRetry> tryAgain() =>
      _retry ??= _tryAgain().whenComplete(() => _retry = null);

  Future<ImportRetry> _tryAgain() async {
    final before = await missing();
    if (!peekDone() || _inFlight != null || before.steps.isEmpty) {
      return ImportRetry(missing: before);
    }
    _say(LogLevel.info, 'trying again what is missing');
    // Somebody has pressed for it: a key ring that they left locked in this launch
    // may be asked for its password once more.
    if (_secure case final KeyRingStore ring) ring.askAgain();
    final checkpoints = await _checkpoints();
    _ImportRun? run;
    V2ImportTrouble? trouble;
    try {
      await _guarded(_Progress(_say), (progress, where) {
        final late = run = _ImportRun(
          this,
          progress,
          checkpoints,
          where,
          late: before.steps,
        );
        return late.runLate();
      });
    } on V2ImportException catch (error) {
      trouble = error.reason;
    }
    final hasChanged = run?.hasChanged ?? false;
    if (hasChanged) {
      try {
        await run!.prune();
      } catch (error) {
        _say(LogLevel.warning, 'the prune failed (${_typeOf(error)})');
      }
    }
    final after = await missing();
    return ImportRetry(
      brought: Set.unmodifiable(before.steps.difference(after.steps)),
      notWhole: Set.unmodifiable(
        (run?.notWhole ?? const <ImportStep>{}).difference(after.steps),
      ),
      missing: after,
      hasChanged: hasChanged,
      trouble: trouble,
    );
  }

  /// Deletes what v2 left of [boxes], for a person who starts over, once the import
  /// is done ([V2BoxReader.delete]). What was missing of them can't come any more,
  /// so [missing] names it no longer.
  Future<void> forget(Set<V2Box> boxes) async {
    await _reader.delete(boxes);
    final lacking = (await missing()).steps;
    final rows = await _checkpoints();
    for (final MapEntry(key: box, value: steps) in _stepsOf.entries) {
      if (!boxes.contains(box)) continue;
      for (final step in steps) {
        if (!lacking.contains(step)) continue;
        await (_db.update(
          _db.importCheckpoints,
        )..where((t) => t.step.equals(step.name))).write(
          ImportCheckpointsCompanion(
            outcome: Value(BoxReadOutcome.missing.name),
            notesJson: Value(
              jsonEncode([
                ..._notesOf(rows[step]!.notesJson).where(_isLasting),
                _gone,
              ]),
            ),
          ),
        );
      }
    }
  }

  static const Map<V2Box, List<ImportStep>> _stepsOf = {
    V2Box.settings: [ImportStep.settings, ImportStep.secrets],
    V2Box.history: [ImportStep.history],
    V2Box.library: [ImportStep.library],
    V2Box.extensionData: [ImportStep.extensionData],
    V2Box.downloads: [ImportStep.downloads],
  };

  /// Runs [operation], and turns any error it throws into a
  /// [V2ImportException] that names the step it was in (1I Ruling 38).
  Future<T> _guarded<T>(
    _Progress progress,
    Future<T> Function(_Progress progress, _Where where) operation,
  ) async {
    final where = _Where();
    try {
      return await operation(progress, where);
    } catch (error, stack) {
      final step = where.step;
      final type = _typeOf(error);
      // v3's database lies in this folder too.
      final hasNoRoom = await isNoRoomIn(_v2Directory, error);
      _say(
        LogLevel.error,
        '${step == null ? 'the import' : 'the ${step.name} step'} failed '
        '($type)${hasNoRoom ? ': the device has no room' : ''}',
      );
      Error.throwWithStackTrace(
        V2ImportException(step, type, error, hasNoRoom: hasNoRoom),
        stack,
      );
    }
  }

  Future<ImportReport> _execute(_Progress progress, _Where where) async {
    final elapsed = Stopwatch()..start();
    final checkpoints = await _checkpoints();
    if (peekDone()) return _doneReport(checkpoints, progress, elapsed);
    if (checkpoints.isEmpty && !await _reader.hasV2Data()) {
      _say(LogLevel.info, 'there is no v2 data to import');
      await _markDone();
      return _report(const {}, elapsed);
    }

    _say(
      LogLevel.info,
      checkpoints.isEmpty ? 'starting' : 'resuming an interrupted import',
    );
    final run = _ImportRun(this, progress, checkpoints, where);
    await run.runSteps();
    try {
      await run.prune();
    } catch (error) {
      _say(
        LogLevel.warning,
        'the prune failed (${_typeOf(error)}); the stores prune at a later '
        'write past their bounds',
      );
    }
    await _markForSync();
    await _markDone();
    final report = await _report(run.reports, elapsed);
    _say(
      LogLevel.info,
      'finished in ${report.elapsed.inMilliseconds} ms'
      '${report.verified ? '' : ', with steps not verified'}',
    );
    return report;
  }

  /// Has a sync that was joined before the import came to its end hear of what it
  /// brought: that sync has read everything once, and asks for the changes alone.
  Future<void> _markForSync() async {
    try {
      final log = ChangeLog.of(_db);
      if (!await log.wasRead()) return;
      await _db.transaction(() async {
        for (final table in PersonalTable.all) {
          await table.markUnmarked(_db, nowMs: log.clock.nowMs());
        }
      });
    } catch (error) {
      _say(
        LogLevel.warning,
        'the other devices of a sync may not hear of it (${_typeOf(error)})',
      );
    }
  }

  /// Marks the import done. All of it is over by now, so a marker that can't be
  /// saved doesn't fail the run (7A-R5): the next launch finds every step done,
  /// reads nothing of v2's again, and sets it.
  Future<void> _markDone() async {
    try {
      await _prefs.set(PrefKeys.v2ImportVersion, version);
    } catch (error) {
      _say(
        LogLevel.warning,
        'the import is over, but that could not be saved (${_typeOf(error)}); '
        'the next launch does it',
      );
    }
  }

  /// The report of an import that is done: each step as its checkpoint
  /// recorded it.
  Future<ImportReport> _doneReport(
    Map<ImportStep, ImportCheckpointRow> checkpoints,
    _Progress progress,
    Stopwatch elapsed,
  ) {
    final reports = <ImportStep, StepReport>{};
    for (final step in ImportStep.values) {
      final row = checkpoints[step];
      if (row == null || row.state != _done) continue;
      reports[step] = _alreadyDoneReport(row);
      progress.passing(step);
    }
    return _report(reports, elapsed);
  }

  /// The report of [reports], in the order of the steps.
  Future<ImportReport> _report(
    Map<ImportStep, StepReport> reports,
    Stopwatch elapsed,
  ) async => ImportReport(
    steps: Map.unmodifiable({
      for (final step in ImportStep.values) step: ?reports[step],
    }),
    quarantinedFiles: List.unmodifiable(await _quarantinedFiles()),
    elapsed: elapsed.elapsed,
  );

  /// The files v2 moved aside, for the report. Listing them is no reason to
  /// fail.
  Future<List<String>> _quarantinedFiles() async {
    try {
      return await _reader.quarantinedFiles();
    } catch (error) {
      _say(
        LogLevel.warning,
        'the v2 directory could not be listed (${error.runtimeType})',
      );
      return const [];
    }
  }

  /// The checkpoints at this [version], by step. Rows of another version, or
  /// of a step this version does not have, do not count.
  Future<Map<ImportStep, ImportCheckpointRow>> _checkpoints() async {
    final rows = await (_db.select(
      _db.importCheckpoints,
    )..where((t) => t.version.equals(version))).get();
    final steps = ImportStep.values.asNameMap();
    return {for (final row in rows) ?steps[row.step]: row};
  }

  int _now() => _clock().millisecondsSinceEpoch;

  /// Tells the log, if there is one. It was bound to the zone the importer was
  /// made in, so it runs there and not in a transaction of the import: a log
  /// that writes to the database does not join one. A log that throws is
  /// ignored: it must not stop the import.
  void _say(LogLevel level, String message) {
    final log = _log;
    if (log == null) return;
    try {
      log(level, 'v2 import: $message');
    } catch (_) {
      // Nothing to tell it with.
    }
  }
}

/// The legacy preferences of an install that has none: every key is missing.
/// The importer's default until the app passes v2's.
final class _NoLegacyPrefs implements LegacyPrefsSource {
  const _NoLegacyPrefs();

  @override
  Future<Object?> get(String key) async => null;
}

/// Waits [duration]: the importer's pause unless a test gives another.
Future<void> _wait(Duration duration) => Future<void>.delayed(duration);

/// The files of v2's downloads, or whoever says where they are, haven't answered.
final class _SilentFiles implements Exception {
  const _SilentFiles();
}

/// Where an operation is: the step it is in, for the exception it throws.
final class _Where {
  ImportStep? step;
}

/// The type of [error] for a [V2ImportException] and the log: the type a
/// [DataStoreException] names, which is the database's error's; else its
/// runtime type, and for an error a database on its own isolate sent back,
/// the original's too.
String _typeOf(Object error) =>
    error is DataStoreException ? error.errorType : errorTypeOf(error);

/// One run of the import, or one step given up on: what it does, and what it
/// found.
final class _ImportRun {
  _ImportRun(
    this._importer,
    this._progress,
    this._checkpoints,
    this._where, {
    this.late = const {},
  });

  final V2Importer _importer;
  final _Progress _progress;

  /// The checkpoints at this version, as they were when the run started.
  final Map<ImportStep, ImportCheckpointRow> _checkpoints;

  /// The step the run is in.
  final _Where _where;

  /// The steps that are done and lack something, which are tried again
  /// ([V2Importer.tryAgain]). Empty in an import.
  final Set<ImportStep> late;

  /// Whether a step of [late] has brought something. What a step had written before
  /// its transaction failed was taken back with it, and doesn't count.
  bool hasChanged = false;

  /// Each step's report.
  final Map<ImportStep, StepReport> reports = {};

  /// The settings box, read once for the settings and the secrets step.
  SettingsBox? _settingsBox;

  /// Whether nobody could say where v2's downloads are.
  bool _foldersAreUnknown = false;

  /// Whether v3 was in use before this run: the app was opened without the
  /// import ("Not now"), so what is there may be the person's.
  bool _isUsed = false;

  /// Whether the secure store let a question of this run unanswered.
  bool _isStoreSilent = false;

  AppDatabase get _db => _importer._db;

  bool _isDone(ImportStep step) =>
      !late.contains(step) && _checkpoints[step]?.state == _done;

  /// Whether [step], one of [late], had brought its box before, so that only what
  /// its notes name is missing.
  bool _cameBefore(ImportStep step) =>
      late.contains(step) &&
      _checkpoints[step]?.outcome != BoxReadOutcome.unreadable.name;

  /// Runs every step that is not done, in order.
  Future<void> runSteps() async {
    _isUsed = await _hasBeenUsed();
    for (final step in ImportStep.values) {
      if (reports.containsKey(step)) continue; // given up on with another
      _where.step = step;
      final saved = _checkpoints[step];
      if (saved != null && saved.state == _done) {
        reports[step] = _alreadyDoneReport(saved);
        if (_wereSettingsUnsaved(step, saved)) await _bringUnsaved(step);
        _progress.passing(step);
        continue;
      }
      _progress.start(step);
      switch (step) {
        case ImportStep.settings || ImportStep.secrets:
          final box = _settingsBox ??= await _read(V2Box.settings, [
            step,
            if (step == ImportStep.settings && _isPending(ImportStep.secrets))
              ImportStep.secrets,
          ], mapSettingsBox);
          if (box == null || reports.containsKey(step)) continue;
          _importer._v2Folder ??= (path: chosenFolderOf(box.preferences));
          reports[step] = step == ImportStep.settings
              ? await _importSettings(box)
              : await _importSecrets(box);
          // Kept only while the secrets step has still to use it.
          if (!_isPending(ImportStep.secrets)) _settingsBox = null;
        case ImportStep.history:
          final box = await _read(V2Box.history, [step], mapHistoryBox);
          if (box != null) reports[step] = await _importHistory(box);
        case ImportStep.library:
          final box = await _read(V2Box.library, [
            step,
          ], libraryMapper(_importer._now()));
          if (box != null) reports[step] = await _importLibrary(box);
        case ImportStep.downloads:
          final box = await _readDownloads();
          if (box != null) reports[step] = await _importDownloads(box);
        case ImportStep.extensionData:
          final box = await _read(V2Box.extensionData, [step], mapExtensionBox);
          if (box != null) reports[step] = await _importExtensionData(box);
        case ImportStep.extensions:
          reports[step] = await _importExtensions();
      }
    }
  }

  /// Tries the steps of [late] again: see [V2Importer.tryAgain].
  ///
  /// The downloads come last. The app is in use, and whoever follows their table
  /// sees them at once, while the app starts anew only after the last step.
  ///
  /// One that fails keeps none of the others away, which have no other way to come:
  /// it fails at the end then, with the first failure.
  Future<void> runLate() async {
    _isUsed = true;
    ({ImportStep step, Object error, StackTrace stack})? failure;
    for (final step in ImportStep.values) {
      if (_checkpoints[step] case final row? when !late.contains(step)) {
        reports[step] = _alreadyDoneReport(row);
      }
    }
    for (final step in [
      for (final step in ImportStep.values)
        if (step != ImportStep.downloads) step,
      ImportStep.downloads,
    ]) {
      if (!late.contains(step)) continue;
      _where.step = step;
      try {
        await (_lacksSettingsAlone(step) ? _bringLost(step) : _tryLate(step));
      } catch (error, stack) {
        // Without room none of the others comes either.
        if (await isNoRoomIn(_importer._v2Directory, error)) rethrow;
        _importer._say(
          LogLevel.warning,
          '${step.name}: failed again (${_typeOf(error)})',
        );
        failure ??= (step: step, error: error, stack: stack);
      }
    }
    if (failure case (:final step, :final error, :final stack)?) {
      _where.step = step;
      Error.throwWithStackTrace(error, stack);
    }
  }

  /// Whether [step] has brought all but its settings, which the system had not
  /// saved ([_bringUnsaved]).
  bool _lacksSettingsAlone(ImportStep step) =>
      _cameBefore(step) &&
      _notesOf(_checkpoints[step]!.notesJson)
          .where(_saysMissing)
          .every((note) => note == _settingsLost);

  Future<void> _tryLate(ImportStep step) async {
    switch (step) {
      case ImportStep.settings || ImportStep.secrets:
        // Read for both, and kept for the second.
        final box = _settingsBox ??= await _readLate(
          V2Box.settings,
          [step],
          mapSettingsBox,
          (box) => box.settings.outcome,
        );
        if (box == null) return;
        _importer._v2Folder ??= (path: chosenFolderOf(box.preferences));
        reports[step] = step == ImportStep.settings
            ? await _importSettings(box)
            : await _importSecrets(box);
      case ImportStep.history:
        final box = await _readLate(
          V2Box.history,
          [step],
          mapHistoryBox,
          (box) => box.summary.outcome,
        );
        if (box == null) return;
        reports[step] = await _importHistory(box);
      case ImportStep.library:
        final box = await _readLate(
          V2Box.library,
          [step],
          libraryMapper(_importer._now()),
          (box) => box.summary.outcome,
        );
        if (box == null) return;
        reports[step] = await _importLibrary(box);
      case ImportStep.extensionData:
        final box = await _readLate(
          V2Box.extensionData,
          [step],
          mapExtensionBox,
          (box) => box.summary.outcome,
        );
        if (box == null) return;
        reports[step] = await _importExtensionData(box);
      case ImportStep.extensions:
        reports[step] = await _importExtensions();
      case ImportStep.downloads:
        final box = await _readDownloads();
        if (box == null) return;
        reports[step] = await _importDownloads(box);
        if (!_isUnread(step)) return;
        // Their files alone may have come. The titles can lie in a copy.
        final folders = await _downloadFolders();
        await _fromAsides(
          V2Box.downloads,
          step,
          folders == null ? mapDownloadsBox : downloadsMapper(folders),
          (box) => box.summary.outcome,
          (box) => _importDownloads(box),
        );
    }
  }

  /// What [box] gives for [steps], or else, where it is damaged or gone, one of the
  /// copies that v2 had moved aside; null when none gives anything, and then the
  /// steps stay as they were.
  ///
  /// So they do when nobody can say what is in the box: a copy is older than it,
  /// and once one has come the box isn't read again. Where neither is there any
  /// more, nothing can come, and the step is settled.
  Future<R?> _readLate<R extends Object>(
    V2Box box,
    List<ImportStep> steps,
    R Function(V2BoxSnapshot snapshot) map,
    BoxReadOutcome Function(R read) outcomeOf,
  ) async {
    final own = await _read(box, steps, map);
    if (own == null || _isThere(outcomeOf(own))) return own;
    R? found;
    final step = steps.single;
    final mayHaveCopies = await _fromAsides(box, step, map, outcomeOf, (
      read,
    ) async {
      found = read;
      return null;
    });
    if (found == null) {
      if (mayHaveCopies || outcomeOf(own) != BoxReadOutcome.missing) {
        await _leaveAsItWas(step);
      } else {
        notWhole.add(step);
        reports[step] = await _recordDone(
          step,
          const StepReport(
            outcome: BoxReadOutcome.missing,
            verified: true,
            notes: [_gone],
          ),
        );
      }
    }
    return found;
  }

  static bool _isThere(BoxReadOutcome outcome) =>
      outcome == BoxReadOutcome.ok || outcome == BoxReadOutcome.salvaged;

  /// Hands [take] the newest copy of [box] that v2 had moved aside and that can
  /// be read, for [step]. One that comes from the copies is noted so. It says
  /// whether there is any, which is a yes too where nobody can say.
  Future<bool> _fromAsides<R extends Object>(
    V2Box box,
    ImportStep step,
    R Function(V2BoxSnapshot snapshot) map,
    BoxReadOutcome Function(R read) outcomeOf,
    Future<StepReport?> Function(R read) take,
  ) async {
    final files = await _asidesOf(box);
    for (final file in files ?? const <String>[]) {
      final read = await _readBy(
        box,
        [step],
        () => _importer._reader.readAsideWith(box, file, map),
        giveUp: _giveUp,
      );
      if (read == null || !_isThere(outcomeOf(read))) continue;
      _asides.add(step);
      notWhole.add(step);
      if (await take(read) case final report?) reports[step] = report;
      return true;
    }
    return files == null || files.isNotEmpty;
  }

  /// The steps whose box is one of the copies that v2 had moved aside.
  final Set<ImportStep> _asides = {};

  /// Those of [late] that are settled though not all of theirs can have come: from
  /// such a copy, or with nothing of v2's there any more.
  final Set<ImportStep> notWhole = {};

  /// The files of these copies, the newest first, or null when they couldn't be
  /// listed.
  Future<List<String>?> _asidesOf(V2Box box) async {
    try {
      return await _importer._reader.asidesOf(box);
    } catch (error) {
      _importer._say(
        LogLevel.warning,
        'the copies of ${box.fileName} could not be listed (${_typeOf(error)})',
      );
      return null;
    }
  }

  /// Leaves [step], one of [late], as the import had left it: nothing came of it
  /// this time either. The next try counts its reads anew.
  Future<void> _leaveAsItWas(ImportStep step) async {
    await _setAttempts([step], 0);
    final row = _checkpoints[step]!.copyWith(parseAttempts: 0);
    _checkpoints[step] = row;
    reports[step] = _alreadyDoneReport(row);
  }

  /// Sets how many reads of [steps], some of [late], may have ended the app, and
  /// nothing else of their checkpoints.
  Future<void> _setAttempts(List<ImportStep> steps, int count) =>
      (_db.update(_db.importCheckpoints)
            ..where((t) => t.step.isIn([for (final step in steps) step.name])))
          .write(ImportCheckpointsCompanion(parseAttempts: Value(count)));

  /// Brings the settings of [step] that the system had not saved.
  Future<void> _bringLost(ImportStep step) async {
    final bring = await _readingAgain(step);
    if (bring == null) return _leaveAsItWas(step);
    await bring();
    if (step == ImportStep.secrets) return; // It has written its checkpoint.
    final row = await _checkpointQuery(step).getSingle();
    final notes = jsonEncode([
      for (final note in _notesOf(row.notesJson))
        if (note != _settingsLost) note,
      if (_unconfirmed.contains(step)) '$_toConfirm${_importer._launch}',
    ]);
    await (_db.update(_db.importCheckpoints)
          ..where((t) => t.step.equals(step.name)))
        .write(ImportCheckpointsCompanion(notesJson: Value(notes)));
    reports[step] = _alreadyDoneReport(row.copyWith(notesJson: notes));
  }

  /// Whether the settings that [step] brought never got to the disk, although it
  /// is done (7A-R12). iOS and macOS take a setting, write it down a while later,
  /// and tell nobody when they can't. A cut in between, or a device that is full
  /// by then, leaves the settings of before the step, without the mark that was
  /// set after them. Nothing that a person does in the app takes that one away
  /// there. A mark of this very launch says nothing: it may be one that they
  /// didn't take. Every other system says when it can't save, and the step fails.
  ///
  /// The step of the sign-ins has settings only where it left plain copies, and
  /// that of the extensions only where v2's could be read.
  bool _wereSettingsUnsaved(ImportStep step, ImportCheckpointRow saved) =>
      switch (step) {
        ImportStep.settings || ImportStep.extensions => true,
        ImportStep.secrets => _leftPlain(saved),
        _ => false,
      } &&
      _refusesInSilence &&
      saved.outcome != BoxReadOutcome.unreadable.name &&
      !_notesOf(saved.notesJson).contains(_keysUnread) &&
      !_importer._prefs.v2SettingsBroughtBefore.contains(step.name);

  /// Whether a run has left sign-ins as plain copies, by the notes of their step.
  static bool _leftPlain(ImportCheckpointRow? saved) =>
      saved != null &&
      _notesOf(saved.notesJson).any((note) => note.startsWith(_keptPlain));

  static bool get _refusesInSilence =>
      defaultTargetPlatform == TargetPlatform.iOS ||
      defaultTargetPlatform == TargetPlatform.macOS;

  /// Fails with a [SettingRefused] when the system hasn't taken the settings
  /// [names], or [step]'s name in the mark, where it wouldn't say so itself.
  Future<void> _checkTaken(
    Iterable<String> names, {
    required ImportStep step,
  }) async {
    if (!_refusesInSilence) return;
    final there = await _importer._prefs.asTheSystemHasThem();
    if (!there.peek(PrefKeys.v2SettingsBrought).contains(step.name) ||
        !names.every(there.containsRaw)) {
      throw const SettingRefused();
    }
  }

  /// Brings the settings of [step], which is done, once more: these alone, for
  /// its rows are in the database. The step of the sign-ins runs again as a
  /// whole, since it only adds: one that a person made or ended since stays.
  ///
  /// When v2's can't be read any more, after a second try, the step's notes say
  /// that they are missing, and so they do when writing them fails for another
  /// reason than a full device. It would do so at every start, and there is no
  /// step left that could be given up for it: "Skip this part" would give up the
  /// next one.
  Future<void> _bringUnsaved(ImportStep step) async {
    final bring = await _readingAgain(step);
    try {
      if (bring != null) {
        await bring();
        _importer._say(
          LogLevel.warning,
          '${step.name}: the system may not have saved the settings, so they '
          'were written again',
        );
        return;
      }
    } on Object catch (error) {
      if (await isNoRoomIn(_importer._v2Directory, error)) rethrow;
      _importer._say(
        LogLevel.warning,
        '${step.name}: writing the settings again failed (${_typeOf(error)})',
      );
    }
    await _addNote(step, _settingsLost);
    _importer._say(LogLevel.warning, '${step.name}: $_settingsLost');
  }

  /// [_bringingOf], with a second try.
  Future<Future<void> Function()?> _readingAgain(ImportStep step) async {
    for (var attempt = 1; attempt <= 2; attempt++) {
      if (attempt == 2) await _importer._delay(_retryPause);
      try {
        if (await _bringingOf(step) case final bring?) return bring;
      } catch (error) {
        _importer._say(
          LogLevel.warning,
          '${step.name}: reading the settings again failed (${_typeOf(error)}), '
          'attempt $attempt of 2',
        );
      }
    }
    return null;
  }

  /// What writes the settings of [step] once more, or null when v2's can't be
  /// read.
  Future<Future<void> Function()?> _bringingOf(ImportStep step) async {
    if (step == ImportStep.extensions) {
      final state = await _readExtensionState();
      if (state.areKeysUnread) return null;
      return () => _writeSettings(step, _extensionSettingsOf(state));
    }
    final box = await _importer._reader.readWith(
      V2Box.settings,
      mapSettingsBox,
    );
    if (box.settings.outcome == BoxReadOutcome.unreadable) return null;
    return step == ImportStep.secrets
        ? () async => reports[step] = await _importSecrets(box)
        : () => _writeSettings(step, box.preferences);
  }

  /// Whether v3 has written anything that no import does, by the database alone.
  /// A step's rows come with its checkpoint, so until it is done its tables hold
  /// nothing of v2's. The rest are Home's pictures of itself and the marks of
  /// the sign-ins.
  ///
  /// The cache of answers from the network doesn't count: an answer may be there
  /// before anybody has seen the app, and a first import that is taken for a
  /// later one can lose sign-ins ([_importSecrets]).
  Future<bool> _hasBeenUsed() async {
    final tables = <TableInfo<Table, Object?>>[
      if (!_isDone(ImportStep.settings)) ...[
        _db.searchHistory,
        _db.episodeWatchOverrides,
      ],
      if (!_isDone(ImportStep.history)) ...[
        _db.historyEntries,
        _db.episodeProgress,
      ],
      if (!_isDone(ImportStep.library)) _db.bookmarks,
      if (!_isDone(ImportStep.downloads)) _db.downloadRecords,
      if (!_isDone(ImportStep.extensionData)) _db.extensionData,
      if (!_isDone(ImportStep.extensions)) ...[
        _db.extensionRepositories,
        _db.extensionPlugins,
      ],
      _db.homeSnapshots,
    ];
    final rows = [
      for (final table in tables)
        'EXISTS (SELECT 1 FROM "${table.actualTableName}")',
      'EXISTS (SELECT 1 FROM "${_db.trackerSync.actualTableName}" '
          'WHERE service <> ?)',
    ];
    final row = await _db
        .customSelect(
          'SELECT ${rows.join(' OR ')} AS used',
          variables: [Variable.withString(TrackerSyncStore.outboxService)],
        )
        .getSingle();
    return row.read<bool>('used');
  }

  /// Prunes the history and the marks to their bounds, and adds what went to
  /// the steps' reports. A run calls it before it is marked done: a store's view
  /// warms after the import is done, and must not load rows the prune is
  /// about to remove.
  ///
  /// Then it gives the room that the prune and the import's replaced rows
  /// freed in the file back to the system, up to 4096 pages, as the HTTP
  /// cache's prune does (1I Ruling 47). A vacuum that fails is logged by the
  /// type of its error and passed over (1I's b17): the pages stay in the file,
  /// where the next writes reuse them, and an upgrade never stops on the
  /// failure screen for it.
  Future<void> prune() async {
    _where.step = null;
    final titles = _db.historyEntries, episodes = _db.episodeProgress;
    final history = await _db.transaction(
      () async =>
          await _pruneOwn(
            ImportStep.history,
            titles,
            titles.titleUrl,
            _maxTitles,
            kind: PortableKind.title,
            isOwn: ' AND finished_at_ms IS NULL',
          ) +
          await _pruneOwn(
            ImportStep.history,
            episodes,
            episodes.episodeUrl,
            _maxEpisodes,
            kind: PortableKind.episode,
          ),
    );
    await _addPruned(ImportStep.history, history);
    final watched = _db.episodeWatchOverrides;
    final marks = await _pruneOwn(
      ImportStep.settings,
      watched,
      watched.key,
      _maxMarks,
      kind: PortableKind.watched,
    );
    await _addPruned(ImportStep.settings, marks);
    if (history > 0 || marks > 0) {
      _importer._say(
        LogLevel.info,
        'pruned to the bounds: $history history rows and $marks marks',
      );
    }
    try {
      await _db.customStatement('PRAGMA incremental_vacuum(4096)');
    } catch (error) {
      _importer._say(
        LogLevel.warning,
        'the vacuum after the prune failed (${_typeOf(error)}); the free '
        'pages stay in the file until a later vacuum',
      );
    }
  }

  /// Removes the oldest of the rows that [step] wrote to [table] while it holds
  /// more than [bound], and returns how many went. The import never removes a row
  /// that v3 wrote (7A-R1), and it may have been in use since the step was done:
  /// a row that is younger than the step's checkpoint, or no [isOwn], isn't the
  /// step's any more. Nor is any known to be where the table held rows before the
  /// step, which then kept to the bound by itself ([_StepWriter.fresh]).
  Future<int> _pruneOwn(
    ImportStep step,
    TableInfo<Table, Object?> table,
    GeneratedColumn<String> key,
    int bound, {
    required PortableKind kind,
    String isOwn = '',
  }) async {
    final name = table.actualTableName;
    final over = await table.count().getSingle() - bound;
    if (over <= 0) return 0;
    final row = await _checkpointQuery(step).getSingleOrNull();
    if (row == null ||
        _notesOf(row.notesJson)
            .any((it) => it.startsWith(name + _besideRows))) {
      return 0;
    }
    final column = key.$name;
    final pruned = await _db.customUpdate(
      'DELETE FROM "$name" WHERE "$column" IN (SELECT "$column" FROM "$name" '
      'WHERE updated_at_ms <= ?$isOwn '
      'ORDER BY updated_at_ms, "$column" DESC LIMIT ?)',
      variables: [Variable.withInt(row.updatedAtMs), Variable.withInt(over)],
      updates: {table},
      updateKind: UpdateKind.delete,
    );
    // Those of a step that was tried again have their marks by now
    // ([V2Importer._markForSync]). They went to make room, as in the stores.
    if (pruned > 0 && late.isNotEmpty) {
      await _db.customUpdate(
        'DELETE FROM change_marks WHERE kind = ? AND NOT deleted '
        'AND "key" NOT IN (SELECT "$column" FROM "$name")',
        variables: [Variable.withString(kind.name)],
        updates: {_db.changeMarks},
        updateKind: UpdateKind.delete,
      );
    }
    return pruned;
  }

  // --- Reading ---

  bool _isPending(ImportStep step) =>
      !reports.containsKey(step) && !_isDone(step);

  /// Reads [box] for [steps], the steps that are not done and that the read
  /// is for, and returns what [map] made of it in the worker.
  ///
  /// A step whose reads ended the app three times is not read: it is recorded
  /// done and unread (1I Rulings 34 and 39). Each read is recorded as an
  /// attempt before it starts. A read that succeeds clears the count; a read
  /// that returns a failure takes back only its own attempt, so that a failed
  /// read followed by one that ends the app still counts (1I Ruling 41). A
  /// read that fails (its worker died or could not start, or the system
  /// refused the file) is made once more, after a pause of 500 ms when the
  /// system refused the file; after a second failure every step it was for is
  /// recorded done and unread (1I Ruling 37). Null when no read was made or
  /// none worked: the steps are then recorded.
  ///
  /// [giveUp] is told of a step that is given up on, with the note, in place of
  /// [_giveUp], and records it.
  ///
  /// In debug, an [ArgumentError] or a [TypeError] from the read is thrown
  /// on: it is a fault in the code, such as a mapping that cannot be sent, and
  /// must not pass for a box that could not be read.
  Future<R?> _read<R>(
    V2Box box,
    List<ImportStep> steps,
    R Function(V2BoxSnapshot snapshot) map,
  ) => _readBy(
    box,
    steps,
    () => _importer._reader.readWith(box, map),
    giveUp: _giveUp,
  );

  /// The same, with [readIt] for the read of [box]. A read whose files never
  /// answered ([_SilentFiles]) isn't made again.
  Future<R?> _readBy<R>(
    V2Box box,
    List<ImportStep> steps,
    Future<R> Function() readIt, {
    required Future<void> Function(ImportStep step, String note) giveUp,
  }) async {
    final reading = <ImportStep>[];
    for (final step in steps) {
      if ((_checkpoints[step]?.parseAttempts ?? 0) >= _crashesBeforeSkip) {
        await giveUp(step, _endedTheApp);
      } else {
        reading.add(step);
      }
    }
    if (reading.isEmpty) return null;

    for (var attempt = 1; ; attempt++) {
      final before = await _countReadAttempt(reading);
      _importer._debugBeforeParse?.call(reading.first);
      // What the read made, in a record, as [R] may be nullable itself, or
      // why it failed.
      ({R mapped})? read;
      Object? failure;
      try {
        read = (mapped: await readIt());
      } catch (error, stack) {
        // The read returned a failure, so this attempt ended no app: it is
        // taken back, and the count is what it was before it. The count is not
        // cleared: an earlier read of this box may have ended the app, and the
        // retry may yet (1I Ruling 41).
        await _takeBack(before);
        assert(() {
          if (error is ArgumentError || error is TypeError) {
            Error.throwWithStackTrace(error, stack);
          }
          return true;
        }());
        failure = error;
      }
      if (read != null) {
        // Outside the read's try (1I's b19): a store that cannot record the
        // read fails the run, as any other write does. Taken for the read's
        // failure, it would skip the box for good after two, with no one
        // asked (against 1I Ruling 37).
        await _readSucceeded(reading);
        return read.mapped;
      }
      if (failure is _SilentFiles) {
        for (final step in reading) {
          await giveUp(step, _filesSilent);
        }
        return null;
      }
      _importer._say(
        LogLevel.warning,
        'reading ${box.fileName} failed (${failure.runtimeType}), '
        'attempt $attempt of 2',
      );
      if (attempt == 2) {
        for (final step in reading) {
          await giveUp(
            step,
            'skipped: reading this box failed twice (${failure.runtimeType})',
          );
        }
        return null;
      }
      // A file the system refused can be free a moment later: too many open
      // files, a sharing violation on Windows (1I Ruling 41). A worker that
      // died is not helped by waiting.
      if (failure is FileSystemException) await _importer._delay(_retryPause);
    }
  }

  /// The downloads box, joined with the files that say how far each download
  /// came (5A-R5), or the box alone when nobody says where they are, or when
  /// they never answer ([_whileFilesAnswer]). Null when the step is recorded
  /// already, as [_read] says.
  Future<DownloadsBox?> _readDownloads() async {
    const step = ImportStep.downloads;
    final folders = await _downloadFolders();
    if (folders == null) {
      return _read(V2Box.downloads, [step], mapDownloadsBox);
    }
    return _readBy(
      V2Box.downloads,
      [step],
      () => _whileFilesAnswer((atFiles) async {
        final box = await _importer._reader.readWith(
          V2Box.downloads,
          downloadsMapper(folders, atFiles: atFiles),
        );
        return box.summary.outcome == BoxReadOutcome.missing
            ? downloadsWithoutBox(
                folders,
                outcome: BoxReadOutcome.missing,
                atFiles: atFiles,
              )
            : box;
      }),
      giveUp: (_, note) => _giveUpDownloadsBox(folders, note),
    );
  }

  /// What [read] brings, unless it is still at the files of the downloads
  /// [_filesPatience] after it has told the port that it begins with them: then
  /// a [_SilentFiles] (7A-R10). A film can lie on a drive that is gone, or in a
  /// network's folder, and there the system may wait for ever. The box that is
  /// read before them has all the time it takes.
  ///
  /// The worker can't be ended while the system holds it, so it stays, and
  /// nothing reads those files a second time in this process.
  Future<DownloadsBox> _whileFilesAnswer(
    Future<DownloadsBox> Function(SendPort atFiles) read,
  ) async {
    if (_importer._areFilesSilent) throw const _SilentFiles();
    final begun = Completer<void>();
    final port = RawReceivePort((_) {
      if (!begun.isCompleted) begun.complete();
    });
    try {
      final answer = read(port.sendPort);
      await Future.any([begun.future, answer]);
      return await patiently(answer, () {
        _importer._areFilesSilent = true;
        throw const _SilentFiles();
      }, _importer._debugPatience ?? _filesPatience.inSeconds);
    } finally {
      port.close();
    }
  }

  Future<V2DownloadFolders?> _downloadFolders() async {
    final ask = _importer._downloadFolders;
    if (ask == null) return null;
    try {
      if (_importer._areFoldersSilent) throw const _SilentFiles();
      final folders = await patiently(ask(), () {
        _importer._areFoldersSilent = true;
        throw const _SilentFiles();
      }, _importer._debugPatience ?? _filesPatience.inSeconds);
      final chosen = await _v2FolderBesideV3s();
      return chosen == null || folders.downloads.contains(chosen)
          ? folders
          : V2DownloadFolders(
              support: folders.support,
              preferences: folders.preferences,
              parts: folders.parts,
              moved: folders.moved,
              downloads: [chosen, ...folders.downloads],
              documents: folders.documents,
              operatingSystem: folders.operatingSystem,
            );
    } catch (error) {
      _importer._say(
        LogLevel.warning,
        'the folders of the downloads are not known (${_typeOf(error)})',
      );
      _foldersAreUnknown = true;
      return V2DownloadFolders(support: _importer._v2Directory.path);
    }
  }

  /// The folder that a person had chosen in v2. The settings may name another
  /// one, for v3 can have been in use since an earlier launch did them: then
  /// v2's box says it, which is read once more. It isn't when that launch gave up
  /// on it, for the read may be what ends the app.
  ///
  /// Whether v3 was in use is no question here: whoever has only chosen another
  /// folder has left nothing in the database.
  Future<String?> _v2FolderBesideV3s() async {
    if (_importer._v2Folder case final known?) return known.path;
    if (_isUnread(ImportStep.settings)) return null;
    for (var attempt = 1; ; attempt++) {
      try {
        final path = await _importer._reader.readWith(
          V2Box.settings,
          chosenFolderIn,
        );
        _importer._v2Folder = (path: path);
        return path;
      } catch (error) {
        // Once more, as any box that the system refuses.
        if (attempt == 1) {
          await _importer._delay(_retryPause);
          continue;
        }
        _importer._say(
          LogLevel.warning,
          "v2's own folder for downloads is not known (${_typeOf(error)})",
        );
        _foldersAreUnknown = true;
        return null;
      }
    }
  }

  /// Gives up on reading the downloads box and the files in [folders] together,
  /// with [note], but not on the downloads: what one of the two says without
  /// the other still counts. First the box: it has every title, and needs no
  /// disk but its own, while a film can lie on one that never answers. Then the
  /// files, which tell of the finished downloads.
  ///
  /// Each read is counted like any other, and isn't made again once it can have
  /// ended the app itself: the box after four reads that did, the files after
  /// five. Files that never answered aren't asked again at all. When neither
  /// brings a download, the step is given up on like any other.
  Future<void> _giveUpDownloadsBox(
    V2DownloadFolders folders,
    String note,
  ) async {
    const step = ImportStep.downloads;
    final ended = _checkpoints[step]?.parseAttempts ?? 0;
    final alone = ended > _crashesBeforeSkip
        ? null
        : await _downloadsFrom(
            () => _importer._reader.readWith(
              V2Box.downloads,
              mapDownloadsBoxAlone,
            ),
          );
    final files =
        alone != null ||
            ended > _crashesBeforeSkip + 1 ||
            _importer._areFilesSilent
        ? null
        : await _downloadsFrom(
            () => _whileFilesAnswer(
              (atFiles) => downloadsWithoutBox(
                folders,
                outcome: BoxReadOutcome.unreadable,
                atFiles: atFiles,
              ),
            ),
          );
    final box = alone ?? files;
    if (box == null) return _giveUp(step, note);
    _importer._say(LogLevel.warning, '${step.name}: $note');
    reports[step] = await _importDownloads(
      box,
      givenUp: files == null ? null : note,
    );
  }

  /// The downloads that [read] brings, or null when it fails or brings none.
  /// The count of the reads that ended the app stays as it was, so that a run
  /// killed after this one makes it again.
  Future<DownloadsBox?> _downloadsFrom(
    Future<DownloadsBox> Function() read,
  ) async {
    const step = ImportStep.downloads;
    final before = await _countReadAttempt(const [step]);
    _importer._debugBeforeParse?.call(step);
    DownloadsBox? box;
    try {
      box = await read();
    } catch (error) {
      _importer._say(
        LogLevel.warning,
        'reading the box or the files of the downloads alone failed '
        '(${_typeOf(error)})',
      );
    }
    await _takeBack(before);
    return box == null || box.records.isEmpty ? null : box;
  }

  /// Records a read of [steps]' box as started: one more attempt each, and
  /// returns each step's count from before it. It commits before the read,
  /// outside any write transaction, so that a read that ends the app leaves it
  /// behind.
  ///
  /// Of a step that is tried again only the count changes: the rest of its row is
  /// all there is of what it lacks.
  Future<Map<ImportStep, int>> _countReadAttempt(List<ImportStep> steps) {
    return _db.transaction(() async {
      final before = <ImportStep, int>{};
      for (final step in steps) {
        final row = await _checkpointQuery(step).getSingleOrNull();
        if (late.contains(step)) {
          before[step] = row!.parseAttempts;
          await _setAttempts([step], row.parseAttempts + 1);
          continue;
        }
        final counted =
            row != null &&
                row.version == V2Importer.version &&
                row.state != _done
            ? row.parseAttempts
            : 0;
        before[step] = counted;
        await _db
            .into(_db.importCheckpoints)
            .insert(
              _attemptRow(step, counted + 1, _importer._now(), _notesKept(row)),
              mode: InsertMode.insertOrReplace,
            );
      }
      return before;
    });
  }

  /// Records that the read of [steps]' box succeeded: their counts are
  /// cleared, for the box has been read.
  Future<void> _readSucceeded(List<ImportStep> steps) async {
    if (late.isNotEmpty) return _setAttempts(steps, 0);
    await (_db.update(
      _db.importCheckpoints,
    )..where((t) => t.step.isIn([for (final step in steps) step.name]))).write(
      ImportCheckpointsCompanion(
        state: const Value(_writing),
        parseAttempts: const Value(0),
        updatedAtMs: Value(_importer._now()),
      ),
    );
  }

  /// Records that a read came back and ended no app: each step's count is what
  /// it was [before] the attempt.
  Future<void> _takeBack(Map<ImportStep, int> before) {
    return _db.transaction(() async {
      for (final MapEntry(key: step, value: counted) in before.entries) {
        if (late.contains(step)) {
          await _setAttempts([step], counted);
          continue;
        }
        await (_db.update(
          _db.importCheckpoints,
        )..where((t) => t.step.equals(step.name))).write(
          ImportCheckpointsCompanion(
            parseAttempts: Value(counted),
            updatedAtMs: Value(_importer._now()),
          ),
        );
      }
    });
  }

  /// Records [step] done and unread, with [note], and the run goes on. One that is
  /// tried again stays as it was.
  Future<void> _giveUp(ImportStep step, String note) async {
    await (late.contains(step)
        ? _leaveAsItWas(step)
        : _recordGivenUp(step, note));
    _progress.passing(step);
    _importer._say(LogLevel.warning, '${step.name}: $note');
  }

  /// Writes [step]'s checkpoint, done and unread, with [note], and its report.
  Future<void> _recordGivenUp(ImportStep step, String note) async {
    reports[step] = await _recordDone(
      step,
      StepReport(
        outcome: BoxReadOutcome.unreadable,
        verified: false,
        notes: [note],
      ),
    );
  }

  /// Writes [step]'s checkpoint, done, with [report], which it returns with the
  /// notes that the row had before its own. Every write of the row keeps them:
  /// they may be the only trace of what an earlier run could not do. A step that
  /// was tried again has done that now, so only what holds on stays.
  Future<StepReport> _recordDone(ImportStep step, StepReport report) async {
    final kept = _notesKept(await _checkpointQuery(step).getSingleOrNull());
    final before = [
      if (late.contains(step)) ...[
        ...kept.where(_isLasting),
        _triedAgain,
        if (_asides.contains(step)) _fromAside,
        if (_unconfirmed.contains(step)) '$_toConfirm${_importer._launch}',
      ] else
        ...kept,
    ];
    final done = StepReport(
      outcome: report.outcome,
      read: report.read,
      written: report.written,
      skipped: report.skipped,
      pruned: report.pruned,
      verified: report.verified,
      notes: List.unmodifiable({...before, ...report.notes}),
    );
    await _db
        .into(_db.importCheckpoints)
        .insert(
          _doneRow(step, done, _importer._now()),
          mode: InsertMode.insertOrReplace,
        );
    return done;
  }

  SimpleSelectStatement<$ImportCheckpointsTable, ImportCheckpointRow>
  _checkpointQuery(ImportStep step) =>
      _db.select(_db.importCheckpoints)..where((t) => t.step.equals(step.name));

  // --- The steps ---

  /// The preferences through [Preferences.setRaw], with the types v2 stored;
  /// then, in one transaction, the search history, the marks and the outbox,
  /// with the step's checkpoint.
  Future<StepReport> _importSettings(SettingsBox box) async {
    final preferences = box.preferences;
    final queries = box.searchHistory;
    final marks = box.marks;
    final outbox = box.outbox;
    final writer = _StepWriter(
      this,
      ImportStep.settings,
      preferences.length +
          queries.length +
          marks.length +
          (outbox == null ? 0 : 1),
    );

    final (:kept, :written, :held) = await _bring(
      ImportStep.settings,
      preferences,
      writer,
    );
    final now = _importer._now();
    // What v2 had still to tell the trackers may be of another person than the
    // one who has signed in since, and older than what was watched since.
    final isQueueLate =
        late.isNotEmpty && outbox != null && (await _spokenFor()).isNotEmpty;
    return _commitStep(
      writer,
      box.settings,
      plan: () async {
        // v2 kept no time for a query or a mark.
        final searches = _db.searchHistory, watched = _db.episodeWatchOverrides;
        final searched = await _before(searches, searches.usedAtMs, now);
        final marked = await _before(watched, watched.updatedAtMs, now);
        var coming = marks.length;
        return [
          await writer.fresh(
            _db.searchHistory,
            queries,
            (query, i) => searchHistoryRow(query, usedAtMs: searched - i),
            kind: PortableKind.search,
            choose: (queries, held) =>
                queries.take(math.max(0, searchHistoryMaxEntries - held)),
          ),
          // In the order of v2's map, which is the order in which each episode
          // was first marked: v2 never removed a mark, and marking an episode
          // again, watched or not, left it in its place. The last is stamped
          // newest, so that a prune drops the episodes first marked earliest.
          await writer.fresh(
            _db.episodeWatchOverrides,
            marks,
            (mark, i) => episodeWatchRow(
              mark.$1,
              watched: mark.$2,
              updatedAtMs: marked - (coming - 1 - i),
            ),
            kind: PortableKind.watched,
            choose: (marks, held) {
              coming = math.min(marks.length, math.max(0, _maxMarks - held));
              return marks.skip(marks.length - coming);
            },
          ),
          await writer.fresh(
            _db.trackerSync,
            [if (!isQueueLate) ?outbox],
            (value, _) => trackerSyncRow(
              TrackerSyncStore.outboxService,
              TrackerSyncStore.outboxKey,
              value,
              updatedAtMs: now,
            ),
            choose: (absent, _) {
              if (absent.isEmpty && outbox != null) {
                _importer._say(
                  LogLevel.warning,
                  "${ImportStep.settings.name}: v2's queue for the trackers is "
                  'left out, for v3 has one of its own by now',
                );
              }
              return absent;
            },
          ),
        ];
      },
      andThen: late.isEmpty ? null : () => _fillWebsites(preferences),
      alsoVerified: held == written,
      notes: [
        if (box.searchQueriesLeftOut > 0)
          'search queries left out (blank, a repeat, or past the newest '
              '$searchHistoryMaxEntries): ${box.searchQueriesLeftOut}',
        if (kept > 0) _settingsKept(kept),
        if (held != written)
          'not verified: the preferences hold $held of the $written written',
      ],
    );
  }

  /// Gives the extensions that came before v2's [preferences] did the website
  /// addresses in them, which are read when an extension comes. Only while its
  /// settings are the import's still: another code gets no address of v2's.
  Future<void> _fillWebsites(Map<String, Object> preferences) async =>
      fillWebsites(_db, {
        for (final name in await stampsOfTheImport(_db, _stampTimes))
          if (preferences[PrefKeys.customBaseUrl(name).name]
              case final String website when website.isNotEmpty)
            name: website,
      });

  /// When the import wrote stamps on the settings of extensions, by the notes of
  /// its runs.
  Set<int> get _stampTimes => {
    for (final note in _notesOf(
      _checkpoints[ImportStep.extensions]?.notesJson ?? '[]',
    ))
      if (note.startsWith(_stampsAreOf))
        ?int.tryParse(note.substring(_stampsAreOf.length)),
  };

  /// The time for the newest of v2's rows that have none of their own: [now], or
  /// just before the oldest one of [time]'s table, so that they never stand
  /// before what v3 has written.
  ///
  /// When the step is tried again it is the import's time at most: what the
  /// person's other devices in a sync have done since then is newer.
  Future<int> _before(
    TableInfo<Table, Object?> table,
    GeneratedColumn<int> time,
    int now,
  ) async {
    final oldest = time.min();
    final row = await (_db.selectOnly(table)..addColumns([oldest])).getSingle();
    final newest = [
      now,
      if (late.isNotEmpty)
        for (final step in _checkpoints.values) step.updatedAtMs,
    ].min;
    return switch (row.read(oldest)) {
      final there? => math.min(newest, there - 1),
      null => newest,
    };
  }

  static String _settingsKept(int count) =>
      "settings of v3 kept over v2's: $count";

  /// Writes [step]'s [preferences] of v2, those that v3 has no other value for
  /// ([_notThere]), and says how many it has one for, how many were written, and
  /// how many of those the store holds then. [writer] counts them all.
  Future<({int kept, int written, int held})> _bring(
    ImportStep step,
    Map<String, Object> preferences,
    _StepWriter writer,
  ) async {
    final done = await _writeSettings(step, preferences);
    writer
      ..counted(preferences.length)
      ..written += preferences.length - done.kept
      ..leftOut += done.kept;
    return done;
  }

  /// [_bring], without a count.
  ///
  /// **They are brought once** (7A-R1): a mark among the settings, saved with
  /// them or after them, says that they have been. A step that has to run again,
  /// because its rows found no room, then writes none of them a second time: the
  /// one that isn't there any more is one the person has taken back.
  ///
  /// Where the system refuses in silence, only the mark that was there when the
  /// settings were opened counts: one that this launch has set may not have been
  /// taken, like the settings before it. Nobody has taken one back since, for the
  /// import doesn't run again in a launch in which the app was open ([postpone]).
  /// A step is tried again in such a launch, though. So then the system is asked
  /// whether it has the mark by now. Of settings known to be lost no mark is asked.
  Future<({int kept, int written, int held})> _writeSettings(
    ImportStep step,
    Map<String, Object> preferences,
  ) async {
    final prefs = _importer._prefs;
    final deleted = late.isEmpty
        ? const <String>{}
        : await _deleted(
            PortableKind.setting,
            // This device takes those that the system has lost for deleted.
            byOthers: _lacksSettingsAlone(step),
          );
    var (:toWrite, :kept) = _notThere({
      for (final MapEntry(:key, :value) in preferences.entries)
        // Another device of the person has put it back, and this one has heard so.
        if (!deleted.contains(key)) key: value,
    });
    kept += preferences.keys.where(deleted.contains).length;
    final marked = switch (step) {
      _ when _lacksSettingsAlone(step) => const <String>[],
      _ when !_refusesInSilence => prefs.peek(PrefKeys.v2SettingsBrought),
      _ when late.isEmpty => prefs.v2SettingsBroughtBefore,
      _ => (await prefs.asTheSystemHasThem()).peek(PrefKeys.v2SettingsBrought),
    };
    if (marked.contains(step.name)) {
      kept += toWrite.keys.where((name) => !prefs.containsRaw(name)).length;
      toWrite = const {};
    }
    Future<int> write() async {
      await prefs.setAll({...toWrite, ..._markWith(step)});
      return toWrite.keys.where(prefs.containsRaw).length;
    }

    var held = await write();
    if (held != toWrite.length) held = await write();
    await _checkTaken(toWrite.keys, step: step);
    if (toWrite.isNotEmpty) {
      _mayBeLost(step);
      hasChanged = true;
    }
    return (kept: kept, written: toWrite.length, held: held);
  }

  /// The steps of [late] that have written settings of which only the next launch
  /// knows whether they got to the disk ([_wereSettingsUnsaved]).
  final Set<ImportStep> _unconfirmed = {};

  void _mayBeLost(ImportStep step) {
    if (_refusesInSilence && late.contains(step)) _unconfirmed.add(step);
  }

  /// The mark of the steps whose settings have been written, with [step] in it.
  Map<String, Object> _markWith(ImportStep step) => {
    PrefKeys.v2SettingsBrought.name: [
      ...{..._importer._prefs.peek(PrefKeys.v2SettingsBrought), step.name},
    ],
  };

  /// Those of [preferences] that v3 has no other value for, and how many it has
  /// one for, which stay (7A-R1). One that holds v2's own is written again: an
  /// earlier attempt in this launch may have failed to, and [Preferences] shows
  /// the value all the same.
  ({Map<String, Object> toWrite, int kept}) _notThere(
    Map<String, Object> preferences,
  ) {
    final prefs = _importer._prefs;
    final toWrite = <String, Object>{};
    var kept = 0;
    for (final MapEntry(:key, :value) in preferences.entries) {
      if (prefs.containsRaw(key) &&
          !const DeepCollectionEquality().equals(prefs.peekRaw(key), value)) {
        kept++;
      } else {
        toWrite[key] = value;
      }
    }
    return (toWrite: toWrite, kept: kept);
  }

  /// Each plaintext secret into the secure store, unless the store already
  /// has a value for its key (a read that throws is no value), and into a
  /// plain copy ([SecretCopies]) when the secure write fails, as v2 kept it.
  /// When the secure store holds the secret, no plain copy stays (1I Ruling 9).
  /// Then the step's checkpoint.
  ///
  /// A secure value equal to the plaintext is an earlier attempt's write, and
  /// counts as written; a different one is the user's, and is kept.
  ///
  /// **After v3 was in use** a sign-in that a person made or ended there is
  /// never written over (7A-R1): its marks say so ([_spokenFor]), or a plain
  /// copy that isn't v2's, which is newer than what the store has, and empty for
  /// a sign-out that the store still owes. Where nothing says anything, and the
  /// store doesn't answer either, the secret is left out, and the step's notes
  /// say that it is missing. A step that is tried again takes each sign-in as a
  /// whole ([_signInsThere]).
  ///
  /// Before all that the store is asked whether it lost entries ([_noteLosses]).
  Future<StepReport> _importSecrets(SettingsBox box) async {
    const step = ImportStep.secrets;
    await _noteLosses();
    final copies = _importer._copies;
    final secrets = _signInsMissing(box.secretValues);
    _progress.read(step, secrets.length);
    var kept = 0;
    var ofV3 = 0;
    final unknown = <String>[];
    final brought = <String>{};
    final plaintext = <String>[];
    if (secrets.isNotEmpty) await copies.open();
    final spokenFor = secrets.isEmpty
        ? const <String>{}
        : {
            ...await _spokenFor(),
            // The account has another name in v3, or none any more.
            for (final MapEntry(key: password, value: name)
                in _subtitleNames.entries)
              if (_importer._prefs.containsRaw(name.name) &&
                  _importer._prefs.peekRaw(name.name) !=
                      box.preferences[name.name])
                password,
          };
    final there = late.isEmpty || secrets.isEmpty
        ? const (ofV3: <String>{}, unread: <String>{}, free: <String>{})
        : await _signInsThere(box.secretValues, but: spokenFor);
    for (final MapEntry(:key, :value) in secrets.entries) {
      if (spokenFor.contains(key) || there.ofV3.contains(key)) {
        ofV3++;
        continue;
      }
      if (there.unread.contains(key)) {
        unknown.add(key);
        continue;
      }
      final copy = copies[key];
      if (copy != null && copy != value) {
        ofV3++;
        continue;
      }
      final (:answered, value: existing) = await _secureValue(key);
      if (!answered && _isUsed && copy == null && !there.free.contains(key)) {
        unknown.add(key);
        continue;
      }
      if (existing == null || existing == value) brought.add(key);
      if (existing != null) {
        if (existing != value) kept++;
      } else if (!await _writeSecure(key, value)) {
        await copies.put(key, value);
        plaintext.add(key);
        hasChanged = true;
        continue;
      } else {
        hasChanged = true;
      }
      // The secure store holds the secret: a copy an earlier attempt left
      // goes, now, or once the copies open again.
      await (copy == null ? copies.overtaken(key) : copies.put(key, null));
    }
    if (late.isNotEmpty) {
      await _takeOwnMarks(brought);
      await _bringQueue(
        box.outbox,
        brought,
        but: {...spokenFor, ...there.ofV3},
      );
    }
    // The mark also when it is an earlier run that left some: its note stays, and
    // without the mark this step would run again at every start.
    if (_refusesInSilence &&
        (plaintext.isNotEmpty || _leftPlain(_checkpoints[step]))) {
      await _importer._prefs.setAll(_markWith(step));
      if (plaintext.isNotEmpty) {
        await _checkTaken(plaintext, step: step);
        _mayBeLost(step);
      }
    }
    final held = plaintext.where((key) => copies[key] != null).length;
    final leftOut = kept + ofV3 + unknown.length;
    final report = await _recordDone(
      step,
      _stepReport(
        box.secrets,
        written: secrets.length - leftOut,
        verified: held == plaintext.length,
        alsoSkipped: leftOut,
        notes: [
          if (kept > 0)
            'secure store values kept over the plaintext ones: $kept',
          if (ofV3 > 0) "sign-ins of v3 kept over v2's: $ofV3",
          if (unknown.isNotEmpty) ...[
            '$_signInsLeftOut: ${unknown.length}',
            '$_signInsLeftOutAre${unknown.join(',')}',
          ],
          if (plaintext.isNotEmpty) '$_keptPlain${plaintext.length}',
          if (held != plaintext.length)
            'not verified: the preferences hold $held of the '
                '${plaintext.length} plaintext secrets',
        ],
      ),
    );
    _progress.end(step, secrets.length);
    _logStep(step, report);
    return report;
  }

  /// Those of [secrets], v2's, that are to come: all of them, or those that an
  /// earlier run left out and named, when the others had come then. One of those
  /// that isn't there any more is one that somebody has deleted.
  Map<String, String> _signInsMissing(Map<String, String> secrets) {
    const step = ImportStep.secrets;
    if (!_cameBefore(step) || _lacksSettingsAlone(step)) return secrets;
    final names = {
      for (final note in _notesOf(_checkpoints[step]!.notesJson))
        if (note.startsWith(_signInsLeftOutAre))
          ...note.substring(_signInsLeftOutAre.length).split(','),
    };
    return {
      for (final MapEntry(:key, :value) in secrets.entries)
        if (names.contains(key)) key: value,
    };
  }

  /// The names of the secrets on whose sign-in v3 has a word of its own.
  ///
  /// It is always a person's. By itself v3 marks that nobody is signed in to a
  /// tracker only once this step is done ([TrackerSyncStore.secretsImported]),
  /// and that debrid is off only once the import is over: until then v2's still
  /// lies in its box, where v3 doesn't look.
  ///
  /// When the step is tried again both can have happened. So a mark that v3
  /// makes by itself says nothing then ([_nobodyFound], [_noDebridFound]).
  Future<Set<String>> _spokenFor() async {
    final marks =
        await (_db.select(_db.trackerSync)..where(
              (t) =>
                  t.service.isIn(_trackerSecrets.keys) &
                  t.key.isIn(const ['account', 'owner']) &
                  (late.isEmpty
                      ? const Constant(true)
                      : (t.key.equals('account') & t.value.equals(_nobodyFound))
                            .not()),
            ))
            .get();
    final debrid = _importer._prefs.peek(PrefKeys.debridMark);
    return {
      for (final mark in marks) ..._trackerSecrets[mark.service]!,
      if (debrid != null && (late.isEmpty || debrid != _noDebridFound))
        ..._debridSecrets,
    };
  }

  /// The names of the sign-ins among [ofV2] of which the store or a plain copy has
  /// a part that isn't v2's, of those of which it doesn't say, and of the others,
  /// which are free for v2's. One of these comes whole from here on: what the
  /// store doesn't take any more goes into plain copies.
  ///
  /// When the step is tried again a sign-in comes whole or not at all: an app
  /// that was ended while somebody signed in has left a part of theirs, and a
  /// part of v2's beside it could be of another person. Those of [but] are
  /// spoken for already.
  Future<({Set<String> ofV3, Set<String> unread, Set<String> free})>
  _signInsThere(Map<String, String> ofV2, {required Set<String> but}) async {
    final ofV3 = <String>{};
    final unread = <String>{};
    final free = <String>{};
    for (final names in [..._trackerSecrets.values, _debridSecrets]) {
      if (names.any(but.contains) || !names.any(ofV2.containsKey)) continue;
      var isAnswered = true;
      var isV2s = true;
      for (final name in names) {
        final copy = _importer._copies[name];
        final (:answered, :value) = copy != null
            ? (answered: true, value: copy)
            : await _secureValue(name);
        isAnswered = isAnswered && answered;
        isV2s = isV2s && (value == null || value == ofV2[name]);
      }
      if (!isV2s) {
        ofV3.addAll(names);
      } else if (!isAnswered) {
        unread.addAll(names);
      } else {
        free.addAll(names);
      }
    }
    return (ofV3: ofV3, unread: unread, free: free);
  }

  /// Takes away the marks by which v3 had noted that it found nobody signed in,
  /// where one of [brought] says otherwise now: without a mark it looks again.
  Future<void> _takeOwnMarks(Set<String> brought) async {
    if (brought.isEmpty) return;
    final services = [
      for (final MapEntry(key: service, value: names)
          in _trackerSecrets.entries)
        if (names.any(brought.contains)) service,
    ];
    await (_db.delete(_db.trackerSync)..where(
          (t) =>
              t.service.isIn(services) &
              t.key.equals('account') &
              t.value.equals(_nobodyFound),
        ))
        .go();
    final prefs = _importer._prefs;
    if (_debridSecrets.any(brought.contains) &&
        prefs.peek(PrefKeys.debridMark) == _noDebridFound) {
      await prefs.set(PrefKeys.debridMark, null);
    }
    hasChanged = true;
  }

  /// Brings what v2 had still to tell the trackers, with the sign-ins [brought]
  /// late: it came with the settings, and went while nobody was signed in. Not
  /// where one of [but], those of v3, may have had it told.
  Future<void> _bringQueue(
    String? outbox,
    Set<String> brought, {
    required Set<String> but,
  }) async {
    final names = _trackerSecrets.values.flattened;
    if (outbox == null ||
        !names.any(brought.contains) ||
        names.any(but.contains)) {
      return;
    }
    await _db
        .into(_db.trackerSync)
        .insert(
          trackerSyncRow(
            TrackerSyncStore.outboxService,
            TrackerSyncStore.outboxKey,
            outbox,
            updatedAtMs: _importer._now(),
          ),
          mode: InsertMode.insertOrIgnore,
        );
  }

  /// Asks the secure store whether it threw away entries of v2's, where it can
  /// say so ([SecureStoreLosses]), and notes a yes in the step's checkpoint at
  /// once: the store forgets it with the answer, and a run that is killed after
  /// this one asks in vain. No answer means that nothing was lost (7A-R9).
  Future<void> _noteLosses() async {
    const step = ImportStep.secrets;
    if (_importer._secure case final SecureStoreLosses store) {
      final bool areLost;
      try {
        areLost = await patiently(
          Future.sync(store.haveEntriesBeenLost),
          () => false,
          _importer._debugPatience ?? secretsPatience.inSeconds,
        );
      } catch (_) {
        return;
      }
      if (!areLost) return;
      await _db.transaction(() async {
        final row = await _checkpointQuery(step).getSingleOrNull();
        await (_db.update(
          _db.importCheckpoints,
        )..where((t) => t.step.equals(step.name))).write(
          ImportCheckpointsCompanion(
            notesJson: Value(
              jsonEncode({..._notesKept(row), _signInsLost}.toList()),
            ),
          ),
        );
      });
      _importer._say(LogLevel.warning, '${step.name}: $_signInsLost');
    }
  }

  /// What the secure store has for [key], and whether it answered. In a first
  /// run a read that throws counts as no value (1I Ruling 9).
  ///
  /// When the step is tried again a refusal is an answer too: a store that refuses
  /// every call, as a Mac's does without Apple's signature, has nothing, and what
  /// v3 has kept there lies in a plain copy. Silence, a locked key ring and a file
  /// that another program holds (`OneFileSecureStore`) say nothing.
  Future<({bool answered, String? value})> _secureValue(String key) async {
    try {
      return (
        answered: true,
        value: await _askStore(() => _importer._secure.read(key)),
      );
    } catch (error) {
      final saysNothing = switch (error) {
        TimeoutException() || FileSystemException() => true,
        PlatformException(:final code) => code == KeyRingStore.lockedCode,
        _ => false,
      };
      return (answered: late.isNotEmpty && !saysNothing, value: null);
    }
  }

  /// Whether the secure store took the write.
  Future<bool> _writeSecure(String key, String value) async {
    try {
      await _askStore(() => _importer._secure.write(key, value));
      return true;
    } catch (_) {
      return false;
    }
  }

  /// What the secure store answers, or an error once it has had its time
  /// ([patiently]). After one such silence this run asks it nothing more, so all
  /// of the secrets wait as long as one (7A-R10).
  Future<T> _askStore<T>(Future<T> Function() ask) {
    Never giveUp() => throw TimeoutException('The secure store did not answer');
    if (_isStoreSilent) giveUp();
    return patiently(Future.sync(ask), () {
      _isStoreSilent = true;
      _importer._say(
        LogLevel.warning,
        '${ImportStep.secrets.name}: the secure store does not answer',
      );
      giveUp();
    }, _importer._debugPatience ?? secretsPatience.inSeconds);
  }

  Future<StepReport> _importHistory(HistoryBox box) {
    final writer = _StepWriter(
      this,
      ImportStep.history,
      box.titles.length + box.episodes.length,
    );
    return _commitStep(
      writer,
      box.summary,
      plan: () async {
        final titles = await writer.fresh(
          _db.historyEntries,
          box.titles,
          (title, _) => historyTitleRow(title),
          kind: PortableKind.title,
          choose: (titles, held) => _newest(
            titles,
            _maxTitles - held,
            (title) => (title.updatedAtMs, title.titleUrl),
          ),
        );
        // A title that is finished has no episodes any more ([HistoryStore]), nor
        // has one that was deleted.
        final finished = {
          if (titles.isBeside) ...await _finishedTitles(),
          if (_isUsed) ...await _deleted(PortableKind.title),
        };
        return [
          titles,
          await writer.fresh(
            _db.episodeProgress,
            [
              for (final episode in box.episodes)
                if (!finished.contains(episode.titleUrl)) episode,
            ],
            (episode, _) => episodeProgressRow(episode),
            kind: PortableKind.episode,
            choose: (episodes, held) => _newest(
              episodes,
              _maxEpisodes - held,
              (episode) => (episode.updatedAtMs, episode.episodeUrl),
            ),
          ),
        ];
      },
    );
  }

  /// What of [kind] somebody has deleted in v3, by its key: on any device, or on
  /// another one of a sync alone ([byOthers]).
  Future<Set<String>> _deleted(
    PortableKind kind, {
    bool byOthers = false,
  }) async {
    final t = _db.changeMarks;
    final rows =
        await (_db.selectOnly(t)
              ..addColumns([t.key])
              ..where(
                t.kind.equals(kind.name) &
                    t.deleted &
                    (byOthers ? t.merged : const Constant(true)),
              ))
            .get();
    return {for (final row in rows) row.read(t.key)!};
  }

  Future<Set<String>> _finishedTitles() async {
    final titles = _db.historyEntries;
    final rows =
        await (_db.selectOnly(titles)
              ..addColumns([titles.titleUrl])
              ..where(titles.finishedAtMs.isNotNull()))
            .get();
    return {for (final row in rows) row.read(titles.titleUrl)!};
  }

  /// The [count] newest of [items], by the time and the key of each: what the
  /// stores keep of a table at its bound, in their order.
  static List<E> _newest<E>(
    List<E> items,
    int count,
    (int, String) Function(E item) of,
  ) {
    if (items.length <= count) return items;
    final sorted = items.sorted((a, b) {
      final (atA, keyA) = of(a);
      final (atB, keyB) = of(b);
      return atA == atB ? keyA.compareTo(keyB) : atB.compareTo(atA);
    });
    return sorted.sublist(0, math.max(0, count));
  }

  Future<StepReport> _importLibrary(LibraryBox box) {
    final writer = _StepWriter(this, ImportStep.library, box.bookmarks.length);
    return _commitStep(
      writer,
      box.summary,
      plan: () async {
        // v2 kept no time for a bookmark: they all have the import's.
        final bookmarks = _db.bookmarks;
        final before = await _before(
          bookmarks,
          bookmarks.addedAtMs,
          _importer._now(),
        );
        Insertable<BookmarkRow> toRow(Bookmark bookmark, int _) => bookmarkRow(
          bookmark,
        ).copyWith(addedAtMs: Value(math.min(bookmark.addedAtMs, before)));
        return [
          await writer.fresh(
            bookmarks,
            box.bookmarks,
            toRow,
            kind: PortableKind.bookmark,
          ),
        ];
      },
    );
  }

  /// The title snapshots, through the row builder [DownloadRecordStore.save]
  /// uses, with the keys the worker made; then the records, each pointing at
  /// its snapshot (1I Ruling 25). With [givenUp] the note of a box that was
  /// given up on, and whose downloads come from their files alone.
  Future<StepReport> _importDownloads(DownloadsBox box, {String? givenUp}) {
    if (box.note case final note?) {
      _importer._say(LogLevel.warning, '${ImportStep.downloads.name}: $note');
    }
    if (late.isNotEmpty) return _importLateDownloads(box, givenUp: givenUp);
    final writer = _StepWriter(
      this,
      ImportStep.downloads,
      box.snapshots.length + box.records.length,
    );
    return _commitStep(
      writer,
      box.summary,
      plan: () async {
        var coming = box.records;
        final records = await writer.fresh(
          _db.downloadRecords,
          box.records,
          (record, _) => downloadRecordRow(record, record.title.itemHash),
          choose: (records, _) async => coming = await _notDownloaded(records),
        );
        final titles = Set<DownloadTitle>.identity()
          ..addAll([for (final record in coming) record.title]);
        return [
          await writer.fresh(
            _db.downloadTitles,
            [
              for (final snapshot in box.snapshots)
                if (!records.isBeside || titles.contains(snapshot.title))
                  snapshot,
            ],
            (snapshot, _) => downloadSnapshotRow(
              snapshot.title,
              snapshot.title.snapshotKey,
              addedAtMs: snapshot.addedAtMs,
            ),
          ),
          records,
        ];
      },
      givenUp: givenUp,
      notes: [
        ?box.note,
        // Without v2's settings nobody knows the folder a person had chosen.
        if (_foldersAreUnknown || _isUnread(ImportStep.settings))
          _foldersUnknown,
      ],
    );
  }

  /// The same for a step that is tried again.
  ///
  /// - A row that was named after its file, for want of the box, gets its title,
  ///   its episode and its key, unless that film has another row by now.
  /// - One of which nobody knew how far it had come learns it, and one whose film
  ///   wasn't found hears where it is.
  /// - A new row comes only for a download that can't have been here before: where
  ///   the box had come already, that is a finished file without a title. Nor
  ///   does one come that v2 had finished and whose file is certainly gone, once
  ///   any download has come: somebody may have deleted it in v3.
  Future<StepReport> _importLateDownloads(
    DownloadsBox box, {
    String? givenUp,
  }) async {
    const step = ImportStep.downloads;
    final cameBefore = _cameBefore(step);
    if (!_isThere(box.summary.outcome) && (cameBefore || box.records.isEmpty)) {
      await _leaveAsItWas(step);
      return reports[step]!;
    }
    final saved = _checkpoints[step]!;
    final hasAnyCome =
        saved.writtenCount > 0 ||
        _notesOf(saved.notesJson).contains(_triedAgain);
    final writer = _StepWriter(
      this,
      step,
      box.snapshots.length + box.records.length,
    );
    var mended = const <_MendedDownload>[];
    return _commitStep(
      writer,
      // The box was there once, and what it held is missing still.
      box.summary.outcome == BoxReadOutcome.missing
          ? (
              outcome: BoxReadOutcome.unreadable,
              badFrames: 0,
              droppedBytes: 0,
              read: box.summary.read,
              skipped: box.summary.skipped,
              repeated: 0,
            )
          : box.summary,
      plan: () async {
        final there = await _downloadsThere();
        final films = {for (final row in there.values) row.film};
        final files = {for (final row in there.values) ?row.file};
        mended = [
          for (final record in box.records)
            if (there[record.taskId] case final row?)
              ?_mend(row, record, films: films, files: files),
        ];
        final coming = await _notDownloaded([
          for (final record in box.records)
            if (!there.containsKey(record.taskId) &&
                !(hasAnyCome && box.gone.contains(record.taskId)) &&
                (!cameBefore || _isUntitled(record.taskId, record.key.title)))
              record,
        ]);
        final titles = Set<DownloadTitle>.identity()
          ..addAll([
            for (final record in coming) record.title,
            for (final it in mended)
              if (it.takesTitle) it.record.title,
          ]);
        writer
          ..written += mended.length
          ..leftOut += box.records.length - coming.length - mended.length;
        return [
          await writer.fresh(
            _db.downloadTitles,
            [
              for (final snapshot in box.snapshots)
                if (titles.contains(snapshot.title)) snapshot,
            ],
            (snapshot, _) => downloadSnapshotRow(
              snapshot.title,
              snapshot.title.snapshotKey,
              addedAtMs: snapshot.addedAtMs,
            ),
          ),
          await writer.fresh(
            _db.downloadRecords,
            coming,
            (record, _) => downloadRecordRow(record, record.title.itemHash),
          ),
        ];
      },
      andThen: () async {
        for (final it in mended) {
          await _writeMended(it);
        }
      },
      givenUp: givenUp,
      notes: [
        ?box.note,
        if (_foldersAreUnknown || _isUnread(ImportStep.settings))
          _foldersUnknown,
      ],
    );
  }

  /// Whether [titleKey] is the one that a download without a title gets
  /// (`joinV2Downloads`).
  static bool _isUntitled(String taskId, String? titleKey) =>
      titleKey == 'v2:$taskId';

  Future<Map<String, _DownloadThere>> _downloadsThere() async {
    final t = _db.downloadRecords;
    final rows =
        await (_db.selectOnly(t)..addColumns([
              t.taskId,
              t.titleUrl,
              t.itemHash,
              t.titleKey,
              t.episodeKey,
              t.phase,
              t.removing,
              t.receivedBytes,
              t.fileRoot,
              t.filePath,
            ]))
            .get();
    return {
      for (final row in rows)
        row.read(t.taskId)!: (
          titleUrl: row.read(t.titleUrl)!,
          itemHash: row.read(t.itemHash)!,
          film: (row.read(t.titleKey), row.read(t.episodeKey)),
          phase: row.read(t.phase),
          isRemoving: row.read(t.removing)!,
          // Not by when it was finished: one that doesn't say takes the time at
          // which it began.
          isFound: row.read(t.receivedBytes) != null,
          file: switch (row.read(t.filePath)) {
            final path? => (row.read(t.fileRoot), path),
            null => null,
          },
        ),
    };
  }

  /// What [record], v2's, knows better than [row], which is of the same download,
  /// or null when that is nothing. Another row's film among [films] stays that
  /// row's, and so does a file among [files].
  static _MendedDownload? _mend(
    _DownloadThere row,
    DownloadRecord record, {
    required Set<(String?, String?)> films,
    required Set<(String?, String)> files,
  }) {
    if (row.isRemoving) return null;
    final takesTitle =
        _isUntitled(record.taskId, row.film.$1) &&
        !_isUntitled(record.taskId, record.key.title) &&
        !films.contains((record.key.title, record.key.episode));
    final file = switch (record.file) {
      final file? => (file.root?.name, file.path),
      null => null,
    };
    final isDone = record.phase == DownloadPhase.done;
    final takesState =
        (file == null || file == row.file || !files.contains(file)) &&
        (row.phase == null
            ? record.phase != null
            : row.phase == DownloadPhase.done.name &&
                  !row.isFound &&
                  isDone &&
                  record.receivedBytes != null);
    return takesTitle || takesState
        ? (
            row: row,
            record: record,
            takesTitle: takesTitle,
            takesState: takesState,
          )
        : null;
  }

  Future<void> _writeMended(_MendedDownload it) async {
    final (:row, :record, :takesTitle, :takesState) = it;
    final whole = downloadRecordRow(record, record.title.itemHash);
    Value<T> title<T>(Value<T> of) => takesTitle ? of : const Value.absent();
    Value<T> state<T>(Value<T> of) => takesState ? of : const Value.absent();
    await (_db.update(
      _db.downloadRecords,
    )..where((t) => t.taskId.equals(record.taskId))).write(
      DownloadRecordsCompanion(
        titleUrl: title(whole.titleUrl),
        itemHash: title(whole.itemHash),
        episodeUrl: title(whole.episodeUrl),
        episodeName: title(whole.episodeName),
        season: title(whole.season),
        episode: title(whole.episode),
        episodePosterUrl: title(whole.episodePosterUrl),
        dubStatus: title(whole.dubStatus),
        createdAtMs: title(whole.createdAtMs),
        titleKey: title(whole.titleKey),
        episodeKey: title(whole.episodeKey),
        phase: state(whole.phase),
        problem: state(whole.problem),
        fileRoot: state(whole.fileRoot),
        filePath: state(whole.filePath),
        totalBytes: state(whole.totalBytes),
        receivedBytes: state(whole.receivedBytes),
        finishedAtMs: state(whole.finishedAtMs),
        linkJson: state(whole.linkJson),
      ),
    );
    if (!takesTitle) return;
    // The title that was the file's name goes with its last record.
    final records = _db.downloadRecords;
    final isUsed =
        await (_db.selectOnly(records)
              ..addColumns([records.taskId])
              ..where(
                records.titleUrl.equals(row.titleUrl) &
                    records.itemHash.equals(row.itemHash),
              )
              ..limit(1))
            .getSingleOrNull();
    if (isUsed != null) return;
    await (_db.delete(_db.downloadTitles)..where(
          (t) =>
              t.titleUrl.equals(row.titleUrl) & t.itemHash.equals(row.itemHash),
        ))
        .go();
  }

  /// Whether nothing came of [step]'s box, in this run or an earlier one.
  bool _isUnread(ImportStep step) =>
      reports[step]?.outcome == BoxReadOutcome.unreadable;

  /// Those of [records] whose title and episode have no row yet, and whose file
  /// is no other row's. What was downloaded again in v3 has another task's id,
  /// and of two rows for one film each would take the other's file with it.
  Future<List<DownloadRecord>> _notDownloaded(
    List<DownloadRecord> records,
  ) async {
    final t = _db.downloadRecords;
    final rows = await (_db.selectOnly(
      t,
    )..addColumns([t.titleKey, t.episodeKey, t.fileRoot, t.filePath])).get();
    final films = <(String?, String?)>{};
    final files = <(String?, String)>{};
    for (final row in rows) {
      films.add((row.read(t.titleKey), row.read(t.episodeKey)));
      if (row.read(t.filePath) case final path?) {
        files.add((row.read(t.fileRoot), path));
      }
    }
    return [
      for (final record in records)
        if (!films.contains((record.key.title, record.key.episode)) &&
            !files.contains((record.file?.root?.name, record.file?.path)))
          record,
    ];
  }

  Future<StepReport> _importExtensionData(ExtensionBox box) async {
    final writer = _StepWriter(this, ImportStep.extensionData, box.rows.length);
    final now = _importer._now();
    final notes = <String>[];
    final ofV2 = late.isEmpty ? null : await _storagesOfV2();
    return _commitStep(
      writer,
      box.summary,
      plan: () async {
        // Asked in this transaction, so that no install changes whose they are
        // before they are written.
        //
        // None in a first run. In a later one v2's settings go to no code from
        // another address (plan 6C, 6C-13), and over none that v3 has.
        final strangers = {...(await settledPlugins(_db)).keys};
        var all = [
          for (final (key, value) in box.rows)
            (key: key, value: value, owner: ExtensionDataStore.ownerOf(key)),
        ];
        if (ofV2 != null) {
          final own = await stampsOfTheImport(_db, _stampTimes);
          strangers.removeAll(own);
          all = _underTheirOwnNames(all, ofV2.where(own.contains));
        }
        final settled = {
          for (final name in strangers) ...[
            ...ExtensionDataStore.skyStreamOwners(name),
            ExtensionDataStore.v2StorageNamespace(name),
          ],
        };
        final rows = settled.isEmpty
            ? all
            : [
                for (final row in all)
                  if (!settled.contains(row.owner)) row,
              ];
        final ofV3 = box.rows.length - rows.length;
        notes.clear();
        if (ofV3 > 0) {
          notes.add(
            'entries of extensions that v3 has installed itself left out: '
            '$ofV3',
          );
        }
        return [
          await writer.fresh(
            _db.extensionData,
            rows,
            (row, _) => extensionDataRow(
              row.key,
              row.value,
              updatedAtMs: now,
              owner: row.owner,
            ),
          ),
        ];
      },
      notes: notes,
    );
  }

  /// The extensions of v2 whose storage lies under a name that is another one's
  /// in v3 ([ExtensionImportRows.storages]). The step of the extensions moves it
  /// when they come; what comes after them has to know it by itself.
  Future<List<String>> _storagesOfV2() async => planExtensionRows(
    await _readExtensionState(),
    now: DateTime.fromMillisecondsSinceEpoch(_importer._now(), isUtc: true),
    customBaseUrl: (_) => null,
  ).storages;

  /// [rows] with the storage of each of [names] under its own name.
  static List<_Kept> _underTheirOwnNames(
    List<_Kept> rows,
    Iterable<String> names,
  ) {
    final own = {
      for (final name in names)
        ExtensionDataStore.v2StorageNamespace(
          name,
        ): ExtensionDataStore.skyStreamOwners(name)
            .last,
    };
    if (own.isEmpty) return rows;
    final byKey = {for (final row in rows) row.key: row};
    for (final row in rows) {
      final namespace = row.owner;
      final owner = own[namespace];
      if (owner == null || !row.key.startsWith('$namespace::')) continue;
      byKey.remove(row.key);
      final key = owner + row.key.substring(namespace!.length);
      byKey[key] = (key: key, value: row.value, owner: owner);
    }
    return [...byKey.values];
  }

  /// What v2 kept of its extensions, outside its boxes.
  Future<LegacyExtensionState> _readExtensionState() =>
      readLegacyExtensionState(
        prefs: _importer._legacyPrefs,
        support: _importer._v2Directory,
      );

  /// The settings among [state].
  Map<String, Object> _extensionSettingsOf(LegacyExtensionState state) {
    final homeProvider = state.cloudStream.homeProvider;
    final tmdbKey = state.nuvio.tmdbApiKey;
    return {
      // Nobody knows v2's when its keys can't be read, and v3's stay.
      if (!state.areKeysUnread) ...{
        PrefKeys.cloudStreamEnabled.name: state.cloudStream.enabled,
        PrefKeys.nuvioEnabled.name: state.nuvio.enabled,
      },
      PrefKeys.cloudStreamHomeProvider.name: ?homeProvider,
      PrefKeys.nuvioTmdbApiKey.name: ?tmdbKey,
    };
  }

  /// The `extensions` step: v2's legacy keys and extension folders, read once;
  /// the four preferences, written before the transaction; then the rows of
  /// the four extension tables, in one transaction (Ruling 2C-16). When not one
  /// of the keys can be read, what the folders hold comes alone, and the step's
  /// notes say so.
  ///
  /// Nothing here logs an address, a key, a setting or an error text: the
  /// step's notes and log lines hold counts only.
  Future<StepReport> _importExtensions() async {
    var state = await _readExtensionState();
    if (state.areKeysUnread || state.isListUnread) {
      // Once more, as a box that the system refuses.
      await _importer._delay(_retryPause);
      state = await _readExtensionState();
    }
    final unread = [
      if (state.areKeysUnread) _keysUnread,
      if (state.isListUnread) _listUnread,
    ];
    if (late.isNotEmpty) {
      if (_cameBefore(ImportStep.extensions) &&
          _notesOf(_checkpoints[ImportStep.extensions]!.notesJson)
              .where(_saysMissing)
              .every(unread.contains)) {
        await _leaveAsItWas(ImportStep.extensions);
        return reports[ImportStep.extensions]!;
      }
    }
    // v2's keys had come, and only a list or a folder hadn't. An add-on that isn't
    // there any more, and settings of Nuvio's, are what somebody has taken away:
    // neither leaves a row that says so.
    final hadKeys =
        _cameBefore(ImportStep.extensions) &&
        !_notesOf(_checkpoints[ImportStep.extensions]!.notesJson)
            .contains(_keysUnread);
    final prefs = _importer._prefs;
    // None in a first run. The website address is one of their settings.
    final settled = await settledPlugins(_db);
    ExtensionImportRows planAt([DateTime? broughtAt]) => planExtensionRows(
      state,
      now: DateTime.fromMillisecondsSinceEpoch(_importer._now(), isUtc: true),
      customBaseUrl: (name) => settled.containsKey(name)
          ? settled[name]
          : prefs.peek(PrefKeys.customBaseUrl(name)),
      broughtAt: broughtAt,
    );
    final ofV3 = await _repositoriesThere();
    final inV2 = planAt();
    final rows = switch (_olderThanStrangers(ofV3, inV2.repositories)) {
      final broughtAt? => planAt(broughtAt),
      null => inV2,
    };
    // v2's come after those that are there, in v2's order.
    final behind = <String, int>{};
    for (final it in ofV3) {
      behind[it.system] = math.max(behind[it.system] ?? 0, it.position + 1);
    }
    final preferences = _extensionSettingsOf(state);
    final writer = _StepWriter(
      this,
      ImportStep.extensions,
      rows.length + preferences.length,
    );

    // With v2's keys unread there are none, and a mark that they have been
    // brought would keep them away for good.
    final kept = state.areKeysUnread
        ? 0
        : (await _bring(ImportStep.extensions, preferences, writer)).kept;

    final summary = (
      outcome: state.isEmpty ? BoxReadOutcome.missing : BoxReadOutcome.ok,
      badFrames: 0,
      droppedBytes: 0,
      read:
          rows.length +
          rows.repeats +
          preferences.length +
          state.passedOver.length,
      skipped: {
        if (rows.repeats > 0)
          'an address or id an earlier entry already named': rows.repeats,
        ...state.passedOverFor,
      },
      repeated: 0,
    );
    // The storage that an extension of v3's own has under v2's name for it.
    final takenStorages = {
      for (final name in settled.keys)
        ExtensionDataStore.v2StorageNamespace(name),
    };
    for (final note in unread) {
      _importer._say(LogLevel.warning, '${ImportStep.extensions.name}: $note');
    }
    final toInstall = await _toInstall(state.passedOver, rows.plugins);
    var adopted = const <ExtensionPluginsCompanion>[];
    return _commitStep(
      writer,
      summary,
      plan: () async {
        // The extensionData step's rows are in this table too: only the Nuvio
        // settings under `nuvio/<scraperId>` are this step's.
        final keys = _db.extensionData.key;
        var coming = rows.plugins;
        adopted = await _onlyListed(rows.plugins, settled.keys.toSet());
        final plugins = await writer.fresh(
          _db.extensionPlugins,
          rows.plugins,
          (row, _) => row,
          choose: (absent, _) => coming = absent,
          adopted: adopted.length,
        );
        final brought = {
          for (final row in coming.followedBy(adopted))
            (row.system.value, row.packageName.value),
        };
        final there = _knownOf(ofV3);
        return [
          await writer.fresh(
            _db.extensionRepositories,
            [
              for (final row in rows.repositories)
                if (!hadKeys ||
                    row.system.value != ExtensionSystem.stremio.name)
                  row,
            ],
            (row, _) => switch (behind[row.system.value]) {
              final first? => row.copyWith(
                position: Value(first + row.position.value),
              ),
              null => row,
            },
            // What v3 removed stays removed, and what it has stays there: the
            // key of a removed one isn't its address.
            choose: (absent, _) => absent.whereNot(
              (row) =>
                  there[row.system.value]?.has(
                    row.url.value,
                    row.state.value,
                  ) ??
                  false,
            ),
          ),
          plugins,
          // A failure is told of the copy that v2 had, and of no other.
          await writer.fresh(_db.extensionFailures, [
            for (final row in rows.failures)
              if (brought.contains((row.system.value, row.packageName.value)))
                row,
          ], (row, _) => row),
          await writer.fresh(
            _db.extensionData,
            [if (!hadKeys) ...rows.data],
            (row, _) => row,
            among:
                keys.isBiggerOrEqualValue('nuvio/') &
                keys.isSmallerThanValue('nuvio0'),
          ),
        ];
      },
      andThen: () async {
        for (final row in adopted) {
          await _adoptPlugin(row);
        }
        await insertStamps(_db, rows.stamps);
        await concealImported(_db);
        await shareNuvioRowsLate(_db, {
          for (final row in rows.repositories)
            if (row.system.value == ExtensionSystem.nuvio.name) row.url.value,
        });
        for (final name in rows.storages) {
          // An earlier run moved this one's: what is there now is of the one
          // whose storage it is, installed since.
          if (settled.containsKey(name)) continue;
          // v3 has installed that one already: v2's rows stayed out for it.
          final storage = ExtensionDataStore.v2StorageNamespace(name);
          if (takenStorages.contains(storage)) continue;
          await adoptStorage(_db, name);
        }
      },
      // The stamps follow their own rule, but each of them has to be there.
      alsoThere: [for (final row in rows.stamps) row.key.value],
      notes: [
        if (kept > 0) _settingsKept(kept),
        if (toInstall > 0) '$_toInstallAgain$toInstall',
        if (rows.stamps.firstOrNull case final stamp?)
          '$_stampsAreOf${stamp.updatedAtMs.value}',
        ...unread,
      ],
    );
  }

  /// How many of [passedOver], the extensions of v2 that can't be taken over, a
  /// person has to install again: not those that v3 has installed itself, nor
  /// those of which v2 had a second copy, among [plugins].
  Future<int> _toInstall(
    List<ExtensionId?> passedOver,
    List<ExtensionPluginsCompanion> plugins,
  ) async {
    if (passedOver.isEmpty) return 0;
    final t = _db.extensionPlugins;
    final rows =
        await (_db.selectOnly(t)
              ..addColumns([t.system, t.packageName])
              // One that came before and is gone since was removed in v3.
              ..where(
                _cameBefore(ImportStep.extensions)
                    ? const Constant(true)
                    : t.installedVersion.isNotNull(),
              ))
            .get();
    final there = {
      for (final row in rows) (row.read(t.system)!, row.read(t.packageName)!),
      for (final plugin in plugins)
        if (plugin.installedVersion.value != null)
          (plugin.system.value, plugin.packageName.value),
    };
    final named = {
      for (final id in passedOver)
        if (id != null) (id.system.name, id.id),
    };
    return named.difference(there).length +
        passedOver.where((id) => id == null).length;
  }

  Future<List<_RepositoryThere>> _repositoriesThere() async {
    final t = _db.extensionRepositories;
    final rows = await (_db.selectOnly(
      t,
    )..addColumns([t.system, t.url, t.state, t.addedAtMs, t.position])).get();
    return [
      for (final row in rows)
        (
          system: row.read(t.system)!,
          url: row.read(t.url)!,
          state: row.read(t.state)!,
          addedAtMs: row.read(t.addedAtMs)!,
          position: row.read(t.position)!,
        ),
    ];
  }

  /// [rows] by their system, for asking which of others these have.
  static Map<String, KnownRepositories> _knownOf(
    List<_RepositoryThere> rows,
  ) => {
    for (final MapEntry(key: system, value: own)
        in rows.groupListsBy((row) => row.system).entries)
      system: KnownRepositories([
        for (final (system: _, :url, :state, addedAtMs: _, position: _) in own)
          (url: url, state: state),
      ]),
  };

  /// The time for v2's repositories that have none and for the settings' stamps,
  /// or null for the import's own: just before the first repository that v3 has
  /// and v2 hadn't. That one is a stranger to v2's extensions, and a stamp as
  /// old as it would give it the settings of those without an address
  /// (`handSettings`). One that both have is v2's, whoever added it.
  DateTime? _olderThanStrangers(
    List<_RepositoryThere> ofV3,
    List<ExtensionRepositoriesCompanion> ofV2,
  ) {
    if (ofV3.isEmpty) return null;
    final known = _knownOf([
      for (final it in ofV2)
        (
          system: it.system.value,
          url: it.url.value,
          state: it.state.value,
          addedAtMs: it.addedAtMs.value,
          position: it.position.value,
        ),
    ]);
    final first = [
      for (final it in ofV3)
        if (!(known[it.system]?.has(it.url, it.state) ?? false)) it.addedAtMs,
    ].minOrNull;
    return first == null || first > _importer._now()
        ? null
        : DateTime.fromMillisecondsSinceEpoch(first - 1, isUtc: true);
  }

  /// Those of [plugins], v2's, that v3 has a row of but never installed: it only
  /// saw them in a repository. v2's copy lies in its folder, so its row takes
  /// that over ([_adoptPlugin]). One that v3 installed and removed has settled
  /// its settings, and is among [settled]: it stays removed.
  Future<List<ExtensionPluginsCompanion>> _onlyListed(
    List<ExtensionPluginsCompanion> plugins,
    Set<String> settled,
  ) async {
    final t = _db.extensionPlugins;
    final rows =
        await (_db.selectOnly(t)
              ..addColumns([t.system, t.packageName])
              ..where(t.installedVersion.isNull()))
            .get();
    final listed = {
      for (final row in rows) (row.read(t.system), row.read(t.packageName)),
    };
    return [
      for (final row in plugins)
        if (row.installedVersion.value != null &&
            listed.contains((row.system.value, row.packageName.value)) &&
            !(row.system.value == ExtensionSystem.skystream.name &&
                settled.contains(row.packageName.value)))
          row,
    ];
  }

  /// Gives the row that v3 has of [plugin] what v2 knows of its copy: version,
  /// details, address and name, and a website address where the row has none.
  /// The person's choices and the time it was seen stay as they are.
  Future<void> _adoptPlugin(ExtensionPluginsCompanion plugin) async {
    final t = _db.extensionPlugins;
    await (_db.update(t)..where(
          (it) =>
              it.system.equals(plugin.system.value) &
              it.packageName.equals(plugin.packageName.value) &
              it.installedVersion.isNull(),
        ))
        .write(
          ExtensionPluginsCompanion.custom(
            installedVersion: Variable(plugin.installedVersion.value),
            detailsJson: Variable(plugin.detailsJson.value),
            repositoryUrl: Variable(plugin.repositoryUrl.value),
            name: coalesce([Variable(plugin.name.value), t.name]),
            customBaseUrl: coalesce([
              t.customBaseUrl,
              Variable(plugin.customBaseUrl.value),
            ]),
          ),
        );
  }

  /// The database part of a step, in one transaction: [plan] says which rows
  /// come into which tables, once, before the first of them is written; then
  /// they are written, with what [andThen] does; then each table is checked for
  /// them, and all of it is done once more when one lacks some; then the step's
  /// `done` checkpoint, with the report of how the checks came out. A kill
  /// anywhere in it rolls the step back whole (1I Ruling 13).
  ///
  /// The report is [box]'s, with what [writer] has written and left out;
  /// [alsoVerified] and [notes] add what the step checked outside the
  /// transaction, and [givenUp] is why the box was given up on. The keys
  /// [alsoThere] have to be in `ExtensionData` afterwards, whoever wrote them.
  Future<StepReport> _commitStep(
    _StepWriter writer,
    BoxSummary box, {
    required Future<List<_Fresh<Table, Object?>>> Function() plan,
    Future<void> Function()? andThen,
    List<String> alsoThere = const [],
    bool alsoVerified = true,
    String? givenUp,
    List<String> notes = const [],
  }) async {
    final step = writer.step;
    final result = await _db.transaction(() async {
      final fresh = await plan();
      Future<List<String>> write() async {
        for (final rows in fresh) {
          await writer.write(rows);
        }
        await andThen?.call();
        return _mismatches(fresh, alsoThere);
      }

      var mismatches = await write();
      if (mismatches.isNotEmpty) {
        _importer._say(
          LogLevel.warning,
          '${step.name}: a count did not match its rows, so they are written '
          'again',
        );
        writer.quiet = true;
        mismatches = await write();
      }
      final report = await _recordDone(
        step,
        _stepReport(
          box,
          written: writer.written,
          verified: alsoVerified && mismatches.isEmpty,
          alsoSkipped: writer.leftOut,
          givenUp: givenUp,
          notes: [...notes, ...writer.beside, ...mismatches],
        ),
      );
      // Not once at the end, as the import does before it is done: an app that is
      // ended before the last of these steps doesn't come back to this one.
      if (late.isNotEmpty) await _importer._markForSync();
      return report;
    });
    if (writer.written > 0) hasChanged = true;
    _progress.end(step, writer.rows);
    _logStep(step, result);
    return result;
  }

  /// A note for each table that lacks some of the [fresh] rows after they were
  /// written, by this step's own keys where the table held others before. Runs
  /// inside the step's transaction.
  Future<List<String>> _mismatches(
    List<_Fresh<Table, Object?>> fresh,
    List<String> alsoThere,
  ) async {
    final notes = <String>[];
    void check(TableInfo<Table, Object?> table, int held, int written) {
      if (held == written) return;
      notes.add(
        'not verified: ${table.actualTableName} holds $held rows where '
        '$written were written',
      );
    }

    for (final rows in fresh) {
      check(rows.table, await _held(rows), rows.count);
    }
    if (alsoThere.isNotEmpty) {
      final data = _db.extensionData;
      final held = data.count(where: (t) => t.key.isIn(alsoThere));
      check(data, await held.getSingle(), alsoThere.length);
    }
    return notes;
  }

  /// How many of [rows] their table holds.
  Future<int> _held(_Fresh<Table, Object?> rows) async {
    if (!rows.isBeside) {
      final among = rows.among;
      return rows.table
          .count(where: among == null ? null : (_) => among)
          .getSingle();
    }
    var held = 0;
    for (final (from, to) in _batchesOf(rows.count)) {
      held += (await _there(rows.table, rows.between(from, to))).length;
    }
    return held;
  }

  /// The places in [rows] of those whose key [table] holds. SQLite compares the
  /// keys, for a text can read back other than it was written.
  Future<Set<int>> _there(
    TableInfo<Table, Object?> table,
    List<Insertable<Object?>> rows,
  ) async {
    final keys = [for (final column in table.$primaryKey) column.$name];
    final one = '(${['?', for (final _ in keys) '?'].join(', ')})';
    final found = await _db
        .customSelect(
          'WITH "asked"("place", "${keys.join('", "')}") AS '
          '(VALUES ${List.filled(rows.length, one).join(', ')}) '
          'SELECT "asked"."place" AS "place" FROM "asked" '
          'CROSS JOIN "${table.actualTableName}" AS "there" ON '
          '${[for (final key in keys) '"there"."$key" = "asked"."$key"'].join(' AND ')}',
          variables: [
            for (final (place, row) in rows.indexed) ...[
              Variable.withInt(place),
              for (final key in keys) row.toColumns(true)[key]! as Variable,
            ],
          ],
          readsFrom: {table},
        )
        .get();
    return {for (final row in found) row.read<int>('place')};
  }

  /// Adds [note] to those of [step], which is done, in its checkpoint and its
  /// report. When it was done stays, for the prune goes by that.
  Future<void> _addNote(ImportStep step, String note) async {
    final row = await _checkpointQuery(step).getSingle();
    final notes = {..._notesOf(row.notesJson), note};
    await (_db.update(
      _db.importCheckpoints,
    )..where((t) => t.step.equals(step.name))).write(
      ImportCheckpointsCompanion(notesJson: Value(jsonEncode([...notes]))),
    );
    reports[step] = _alreadyDoneReport(
      row.copyWith(notesJson: jsonEncode([...notes])),
    );
  }

  /// Adds [count] to [step]'s pruned rows, in its checkpoint and its report.
  Future<void> _addPruned(ImportStep step, int count) async {
    if (count == 0) return;
    final checkpoints = _db.importCheckpoints;
    await (_db.update(checkpoints)..where(
          (t) =>
              t.step.equals(step.name) & t.version.equals(V2Importer.version),
        ))
        .write(
          ImportCheckpointsCompanion.custom(
            prunedCount: checkpoints.prunedCount + Constant(count),
          ),
        );
    final report = reports[step];
    if (report != null) {
      reports[step] = StepReport(
        outcome: report.outcome,
        read: report.read,
        written: report.written,
        skipped: report.skipped,
        pruned: report.pruned + count,
        verified: report.verified,
        notes: report.notes,
      );
    }
  }

  void _logStep(ImportStep step, StepReport report) {
    _importer._say(
      LogLevel.info,
      '${step.name}: ${report.outcome.name}, read ${report.read}, '
      'wrote ${report.written}, skipped ${report.skipped}'
      '${report.verified ? '' : ', not verified'}',
    );
    if (report.outcome == BoxReadOutcome.salvaged ||
        report.outcome == BoxReadOutcome.unreadable ||
        !report.verified ||
        report.notes.any((note) => _saysMissing(note) && !_isLogged(note))) {
      _importer._say(
        LogLevel.warning,
        // Not which sign-ins they are: people send this log to others.
        '${step.name}: ${[for (final note in report.notes)
          if (!note.startsWith(_signInsLeftOutAre)) note].join('; ')}',
      );
    }
  }
}

/// The batches of [count] rows: where each begins, and where it ends.
Iterable<(int from, int to)> _batchesOf(int count) sync* {
  for (var from = 0; from < count; from += _batchSize) {
    yield (from, math.min(from + _batchSize, count));
  }
}

/// The rows that a step writes into [table]: v2's, without those that are there.
final class _Fresh<T extends Table, D> {
  const _Fresh(
    this.table,
    this.count,
    this._rowAt, {
    required this.isBeside,
    this.among,
  });

  final TableInfo<T, D> table;
  final int count;

  /// Makes a row, whole, and only when its batch is written.
  final Insertable<D> Function(int index) _rowAt;

  /// Whether the table held rows before the step: they stay.
  final bool isBeside;

  /// Which rows of the table are of the step's kind, where another step's are
  /// in it too.
  final Expression<bool>? among;

  List<Insertable<D>> between(int from, int to) => [
    for (var i = from; i < to; i++) _rowAt(i),
  ];

  /// Puts the rows into [batch]. Beside others none is written over, not even
  /// one that came to be there unseen.
  void addTo(Batch batch, int from, int to) => isBeside
      ? batch.insertAll(table, between(from, to), onConflict: DoNothing<T, D>())
      : batch.insertAll(
          table,
          between(from, to),
          mode: InsertMode.insertOrReplace,
        );
}

/// A row of what extensions had saved, before it is written.
typedef _Kept = ({String key, String value, String? owner});

/// What a step that is tried again looks at of a download's row. A finished one is
/// found when the row knows how long its file is.
typedef _DownloadThere = ({
  String titleUrl,
  String itemHash,
  (String?, String?) film,
  String? phase,
  bool isRemoving,
  bool isFound,
  (String?, String)? file,
});

/// A download's [row] that takes from v2's [record] what it is of, or how far it
/// came, or both.
typedef _MendedDownload = ({
  _DownloadThere row,
  DownloadRecord record,
  bool takesTitle,
  bool takesState,
});

/// What a step looks at of a repository's row.
typedef _RepositoryThere = ({
  String system,
  String url,
  String state,
  int addedAtMs,
  int position,
});

/// Writes a step's rows in batches, inside its transaction, and counts them.
final class _StepWriter {
  /// The writer of [step], whose box has [rows] rows (or preferences) for it.
  /// The box has been read: that unit of the step's work is reported done.
  _StepWriter(this._run, this.step, this.rows) {
    _run._progress.read(step, rows);
  }

  final _ImportRun _run;
  final ImportStep step;

  /// The rows the box has for the step.
  final int rows;

  /// How many of them it writes, and how many it leaves out for what is there.
  int written = 0;
  int leftOut = 0;

  /// A note for each table that held rows before the step. The prune of a later
  /// run goes by it ([_ImportRun._pruneOwn]).
  final List<String> beside = [];

  /// What is done so far, both passes counted when a step writes again.
  int _counted = 0;

  /// Set for a second pass, which reports no progress.
  bool quiet = false;

  /// Counts [count] rows written outside a batch: the preferences.
  void counted(int count) {
    final before = _counted;
    _counted += count;
    if (!quiet && _counted ~/ _batchSize > before ~/ _batchSize) {
      _run._progress.wrote(step, rows, _counted);
    }
  }

  /// Those of [all] that come into [table], each made into a whole row by
  /// [toRow], which also gets its place among those that come. To be asked
  /// before the step writes anything there, once.
  ///
  /// Into an empty table they all come, and no key is looked up. Beside other
  /// rows an item whose key is there stays out (7A-R1), and [choose] picks from
  /// the absent ones, given how many rows the table holds. With [among] only the
  /// rows it is true of count as the table's. [adopted] of those that are there
  /// take v2's part all the same, which the step writes itself.
  ///
  /// Once v3 has been in use, an item that somebody has deleted there stays out as
  /// well, if v3 keeps its marks of change by the table's one key as [kind].
  Future<_Fresh<T, D>> fresh<T extends Table, D, E>(
    TableInfo<T, D> table,
    List<E> all,
    Insertable<D> Function(E item, int place) toRow, {
    PortableKind? kind,
    Expression<bool>? among,
    FutureOr<Iterable<E>> Function(List<E> absent, int held)? choose,
    int adopted = 0,
  }) async {
    var items = all;
    if (kind != null && _run._isUsed) {
      final deleted = await _run._deleted(kind);
      if (deleted.isNotEmpty) {
        final key = table.$primaryKey.single.$name;
        items = [
          for (final (i, item) in all.indexed)
            if (toRow(item, i).toColumns(true)[key] case final Variable of
                when !deleted.contains(of.value))
              item,
        ];
        final gone = all.length - items.length;
        if (gone > 0) {
          leftOut += gone;
          beside.add('${table.actualTableName}$_deletedInV3$gone');
        }
      }
    }
    final held = await table
        .count(where: among == null ? null : (_) => among)
        .getSingle();
    var come = items;
    if (held > 0) {
      final absent = <E>[];
      for (final (from, to) in _batchesOf(items.length)) {
        final there = await _run._there(table, [
          for (var i = from; i < to; i++) toRow(items[i], i),
        ]);
        for (var i = from; i < to; i++) {
          if (!there.contains(i - from)) absent.add(items[i]);
        }
      }
      come = choose == null ? absent : [...await choose(absent, held)];
      final left = items.length - come.length - adopted;
      leftOut += left;
      beside.add('${table.actualTableName}$_besideRows: $left');
    }
    written += come.length + adopted;
    return _Fresh(
      table,
      come.length,
      (i) => toRow(come[i], i),
      isBeside: held > 0,
      among: among,
    );
  }

  /// Writes [fresh], [_batchSize] rows at a time. After each batch: the test
  /// hook, the progress, and a yield to the event loop.
  Future<void> write(_Fresh<Table, Object?> fresh) async {
    for (final (from, to) in _batchesOf(fresh.count)) {
      await _run._db.batch((batch) => fresh.addTo(batch, from, to));
      _counted += to - from;
      _run._importer._debugAfterBatch?.call(step, _counted);
      if (!quiet) _run._progress.wrote(step, rows, _counted);
      await Future<void>.delayed(Duration.zero);
    }
  }
}

/// The listeners of a run's progress, and the events it sends them.
///
/// A step's work is its read, one unit, and its rows, one each: see
/// [ImportProgress].
final class _Progress {
  _Progress(this._say);

  final void Function(LogLevel level, String message) _say;
  final List<void Function(ImportProgress progress)> _listeners = [];
  final Set<ImportStep> _started = {};
  ImportProgress? _last;

  /// Adds [listener], which hears the latest event at once, if there was one.
  ///
  /// It is bound to the zone it is added in, the caller's: that is where it
  /// runs, and where what it starts runs, and not in the zone of a database
  /// transaction of the import.
  void listen(void Function(ImportProgress progress)? listener) {
    if (listener == null) return;
    final bound = Zone.current.bindUnaryCallback(listener);
    _listeners.add(bound);
    if (_last case final last?) _deliver(bound, last);
  }

  /// [step] starts, before its box is read: nothing of it is known yet.
  void start(ImportStep step) {
    if (_started.add(step)) _emit(step, 0, 0);
  }

  /// [step]'s box is read, and it has [rows] rows to write.
  void read(ImportStep step, int rows) {
    start(step);
    _emit(step, 1, rows + 1);
  }

  /// [step] has written [written] of its [rows] rows.
  void wrote(ImportStep step, int rows, int written) =>
      _emit(step, 1 + math.min(written, rows), rows + 1);

  /// [step] has ended, with its [rows] rows written.
  void end(ImportStep step, int rows) {
    start(step);
    _emit(step, rows + 1, rows + 1);
  }

  /// A step that does no work in this run (already done, or given up on): its
  /// start and its end, at once.
  void passing(ImportStep step) => end(step, 0);

  void _emit(ImportStep step, int done, int total) {
    final event = ImportProgress(
      step: step,
      stepIndex: step.index,
      stepCount: ImportStep.values.length,
      done: done,
      total: total,
    );
    _last = event;
    for (final listener in List.of(_listeners)) {
      _deliver(listener, event);
    }
  }

  /// Calls [listener], which runs in the zone it was added in ([listen]).
  void _deliver(
    void Function(ImportProgress progress) listener,
    ImportProgress event,
  ) {
    try {
      listener(event);
    } catch (error) {
      _say(
        LogLevel.warning,
        'a progress listener failed (${error.runtimeType}); the import goes on',
      );
    }
  }
}

// --- Checkpoint rows and reports ---

/// The row of [step] while a read of its box is under way: [attempts] reads
/// started and not returned, and the [notes] it had.
ImportCheckpointsCompanion _attemptRow(
  ImportStep step,
  int attempts,
  int now,
  List<String> notes,
) => ImportCheckpointsCompanion(
  step: Value(step.name),
  version: const Value(V2Importer.version),
  state: const Value(_reading),
  outcome: const Value(null),
  readCount: const Value(0),
  writtenCount: const Value(0),
  skippedCount: const Value(0),
  prunedCount: const Value(0),
  verified: const Value(false),
  parseAttempts: Value(attempts),
  updatedAtMs: Value(now),
  notesJson: Value(jsonEncode(notes)),
);

/// The row of [step] done, with [report].
ImportCheckpointsCompanion _doneRow(
  ImportStep step,
  StepReport report,
  int now,
) => ImportCheckpointsCompanion(
  step: Value(step.name),
  version: const Value(V2Importer.version),
  state: const Value(_done),
  outcome: Value(report.outcome.name),
  readCount: Value(report.read),
  writtenCount: Value(report.written),
  skippedCount: Value(report.skipped),
  prunedCount: Value(report.pruned),
  verified: Value(report.verified),
  parseAttempts: const Value(0),
  updatedAtMs: Value(now),
  notesJson: Value(jsonEncode(report.notes)),
);

/// The report of a step whose box was read: [box]'s counts and notes, the
/// rows it [written], and whether its counts matched. A box that could not be
/// read at all leaves its step not verified, whatever the counts say. Of one
/// that was given up on, the note [givenUp] says why.
StepReport _stepReport(
  BoxSummary box, {
  required int written,
  required bool verified,
  int alsoSkipped = 0,
  String? givenUp,
  List<String> notes = const [],
}) => StepReport(
  outcome: box.outcome,
  read: box.read,
  written: written,
  skipped: _sum(box.skipped) + alsoSkipped,
  verified: verified && box.outcome != BoxReadOutcome.unreadable,
  notes: List.unmodifiable([
    if (givenUp == null) ..._readNotes(box) else givenUp,
    ..._skipNotes(box.skipped),
    ?_repeatedNote(box.repeated),
    ...notes,
  ]),
);

/// The report a done checkpoint recorded, noted [_alreadyDone].
StepReport _alreadyDoneReport(ImportCheckpointRow row) => StepReport(
  outcome:
      BoxReadOutcome.values.asNameMap()[row.outcome] ??
      BoxReadOutcome.unreadable,
  read: row.readCount,
  written: row.writtenCount,
  skipped: row.skippedCount,
  pruned: row.prunedCount,
  verified: row.verified,
  notes: List.unmodifiable([..._notesOf(row.notesJson), _alreadyDone]),
);

/// The notes of [row], a step's checkpoint, that its next write keeps: none of
/// another version's.
List<String> _notesKept(ImportCheckpointRow? row) =>
    row == null || row.version != V2Importer.version
    ? const []
    : _notesOf(row.notesJson);

/// The notes in [json], or none when it is not the array of strings the
/// importer wrote.
List<String> _notesOf(String json) {
  try {
    final decoded = jsonDecode(json);
    if (decoded is List) return [...decoded.whereType<String>()];
  } on FormatException {
    // A damaged row: the counts still stand.
  }
  return const [];
}

/// What a person needs to know about how the box read.
List<String> _readNotes(BoxSummary box) => switch (box.outcome) {
  BoxReadOutcome.salvaged => [
    'the box was damaged and salvaged: ${box.badFrames} bad frames and '
        '${box.droppedBytes} bytes left out',
    _salvagedRows,
  ],
  BoxReadOutcome.unreadable => const [_unreadableBox],
  BoxReadOutcome.ok || BoxReadOutcome.missing => const [],
};

/// A note for each reason entries were skipped, with how many.
List<String> _skipNotes(Map<String, int> skipped) => [
  for (final MapEntry(key: reason, value: count) in skipped.entries)
    'skipped ($reason): $count',
];

String? _repeatedNote(int repeated) => repeated == 0
    ? null
    : 'rows that named a key another row also named, the later kept: '
          '$repeated';

int _sum(Map<String, int> counts) =>
    counts.values.fold(0, (sum, count) => sum + count);
