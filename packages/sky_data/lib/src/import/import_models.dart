import 'package:meta/meta.dart';

import '../db/value_free_errors.dart';
import 'v2_box_reader.dart';

/// Where the import of a v2 install stands.
enum ImportStatus {
  /// There is nothing to import: no step has a checkpoint, and the v2
  /// directory holds none of v2's boxes, not even one v2 moved aside. `run`
  /// only marks the import done.
  notNeeded,

  /// v2's boxes are there, or only boxes v2 moved aside, which the run's
  /// report lists, and no run has started.
  pending,

  /// A run started and did not finish: the app was killed during it, or it
  /// failed. The next run goes on from the steps that are not done.
  interrupted,

  /// The import has finished.
  done,
}

/// The steps of an import, in the order they run.
enum ImportStep {
  /// v2's preferences, search history, episode-watch marks and tracker sync
  /// outbox, from `settings_box`.
  settings,

  /// The tokens and passwords `settings_box` held as plaintext, into the
  /// secure store.
  secrets,

  /// The watch history: titles and episodes, from `history_box`.
  history,

  /// The bookmarks, from `library_box`.
  library,

  /// The downloads: their titles, from `download_metadata_box`, and how far
  /// each came, from the files of the package v2 downloaded with.
  downloads,

  /// What extensions kept for themselves, from `extension_data_box`.
  extensionData,

  /// The four extension systems' repositories, plugins, failures, settings and
  /// switches, from v2's legacy SharedPreferences keys and extension folders.
  /// It reads no Hive box.
  extensions,
}

/// How far a run of the import has come.
///
/// A step's work is the read of its box, one unit, and each row it writes, one
/// more. A step reports its start before its box is read, with nothing known
/// yet ([done] and [total] 0, at `stepIndex / stepCount`); then the read; then
/// every 250 rows; and its end, at [done] equal to [total]. A step that is
/// already done, or skipped, reports its start and its end at once, as one
/// unit.
@immutable
class ImportProgress {
  const ImportProgress({
    required this.step,
    required this.stepIndex,
    required this.stepCount,
    required this.done,
    required this.total,
  });

  /// The step running.
  final ImportStep step;

  /// The step's place among the steps, from 0.
  final int stepIndex;

  /// How many steps there are.
  final int stepCount;

  /// The units of the step's work that are done.
  final int done;

  /// The step's units of work: 0 until its box has been read; then one for
  /// the read and one for each row it writes (the rows of its tables, its
  /// preferences or its secrets).
  final int total;

  /// How far the whole import has come, from 0 to 1: the steps before this
  /// one, and the share of this step's work that is done. A step whose work is
  /// not known yet counts nothing of itself. Over one run the fraction never
  /// goes down, and the last event of a run that finishes is at 1: every step
  /// ends with at least one unit, its read, done.
  double get fraction {
    if (stepCount <= 0) return 1;
    final share = total <= 0 ? 0.0 : (done / total).clamp(0.0, 1.0);
    return ((stepIndex + share) / stepCount).clamp(0.0, 1.0);
  }

  @override
  String toString() =>
      'ImportProgress(${step.name}, step ${stepIndex + 1} of $stepCount, '
      '$done of $total)';
}

/// How one step of the import went.
///
/// The counts and notes carry no key and no value from v2's data: the keys of
/// the history and the library are URLs, and the settings hold tokens.
@immutable
class StepReport {
  const StepReport({
    required this.outcome,
    this.read = 0,
    this.written = 0,
    this.skipped = 0,
    this.pruned = 0,
    required this.verified,
    this.notes = const [],
  });

  /// How the read of the step's box went. A step given up on without a read
  /// of its box is [BoxReadOutcome.unreadable]: its reads ended the app three
  /// times (1I Rulings 34 and 39), failed twice in one run (1I Ruling 37), or
  /// the user skipped it after a failed import. The downloads step may have
  /// written rows all the same, from the files it reads beside its box.
  final BoxReadOutcome outcome;

  /// The entries of the box that are the step's: for the settings box, the
  /// secrets step reads the 14 secure keys and the settings step the rest. The
  /// downloads step adds what only the files of v2's package have: a record
  /// without a title, and one that can't be read.
  final int read;

  /// What the step wrote: the rows of its tables (title and episode rows;
  /// download records and their title snapshots; search queries, marks and
  /// the outbox), its preferences, its secrets. Rows that two entries of a
  /// damaged box both named count once.
  final int written;

  /// The entries the step left out: ones it could not use, those for which v3
  /// had a row, a setting or a sign-in already, and downloads of what another row
  /// has too. [notes] says why, by reason.
  final int skipped;

  /// The rows pruned after the import to keep the table to its bound: the
  /// history's titles and episodes, and the settings' marks.
  final int pruned;

  /// Whether the tables held, after the step's writes, as many rows as the
  /// step wrote, counted before its checkpoint. False for a step whose box
  /// could not be read at all, or that was given up on.
  final bool verified;

  /// What a person needs to know about the step: why entries were left out,
  /// and how many; what a damaged box means; a count that did not match.
  /// `already done` when an earlier run did the step.
  final List<String> notes;

  @override
  String toString() =>
      'StepReport(${outcome.name}, read $read, written $written, '
      'skipped $skipped, pruned $pruned, verified $verified, notes $notes)';
}

/// How a run of the import went.
@immutable
class ImportReport {
  const ImportReport({
    required this.steps,
    this.quarantinedFiles = const [],
    required this.elapsed,
  });

  /// Each step's report, in the order of [ImportStep]. Empty when there was
  /// nothing to import.
  final Map<ImportStep, StepReport> steps;

  /// The files v2 moved aside because their box would not open
  /// (`<box>.hive.corrupt-<milliseconds>`). They are not imported.
  final List<String> quarantinedFiles;

  /// How long the run took.
  final Duration elapsed;

  /// Whether every step is verified.
  bool get verified => steps.values.every((step) => step.verified);
}

/// What of v2's didn't come over, as far as the import has got
/// (`V2Importer.missing`).
@immutable
class ImportMissing {
  const ImportMissing({
    this.steps = const {},
    this.givenUpByUser = const {},
    this.extensionsToInstall = 0,
    this.signInsLost = false,
  });

  /// The steps of which nothing came, or not all: given up on, by the user or
  /// after reads that failed; a box damaged past reading; downloads whose state
  /// or folder nobody knew; sign-ins of which nobody could say whether v3 had
  /// changed them; extensions without what v2's own preferences say of them,
  /// which didn't open. v2's own files still hold it.
  final Set<ImportStep> steps;

  /// Those of [steps] that the user chose to go on without.
  final Set<ImportStep> givenUpByUser;

  /// How many extensions v2 had that can't be taken over and have to be
  /// installed again (7A-R7).
  final int extensionsToInstall;

  /// Whether the system's protected store lost entries, so that sign-ins of v2
  /// can't be read any more (7A-R9). It may be long ago: v2.8 had the same loss
  /// and never asked.
  final bool signInsLost;

  bool get isEmpty => steps.isEmpty && extensionsToInstall == 0 && !signInsLost;

  @override
  String toString() =>
      'ImportMissing(${[for (final step in steps) step.name].join(', ')}; '
      'extensions to install: $extensionsToInstall, '
      'sign-ins lost: $signInsLost)';
}

/// What a try to bring over what had been left behind has done
/// (`V2Importer.tryAgain`).
@immutable
class ImportRetry {
  const ImportRetry({
    required this.missing,
    this.brought = const {},
    this.notWhole = const {},
    this.hasChanged = false,
    this.trouble,
  });

  /// The steps of which something was missing before, and nothing is now.
  final Set<ImportStep> brought;

  /// Those of [brought] of which not everything came, and never will: their own
  /// data is damaged or gone, and there was an older copy at most.
  final Set<ImportStep> notWhole;

  /// What is missing still.
  final ImportMissing missing;

  /// Whether anything of v2's came, also of a step that isn't whole yet: the
  /// app's stores don't know of it until it starts anew.
  final bool hasChanged;

  /// Why the try ended before the last of them, or null when it didn't. What it
  /// had brought by then stays.
  final V2ImportTrouble? trouble;

  @override
  String toString() =>
      'ImportRetry(brought: ${[for (final step in brought) step.name].join(', ')}; '
      '$missing${trouble == null ? '' : ', ${trouble!.name}'})';
}

/// Why an import failed, as far as the person can do something about it
/// (7A-R3 and R5).
enum V2ImportTrouble {
  /// The device has no room left, in a step or outside them. Nothing has to be
  /// given up for it: with room, the import goes on.
  noRoom,

  /// None of the seven steps failed: something before the first one did, so
  /// there is no part that could be left behind.
  outsideSteps,

  /// A step failed for another reason.
  other,
}

/// What `V2Importer.run` and `V2Importer.giveUpOnNext` throw when they fail: a
/// failure that is no data problem, such as a full disk or a preference that
/// could not be written (1I Ruling 38).
///
/// Its text names the step and the type of the error, and nothing else. The
/// error's own text can hold v2's data: a SQLite error ends with the failing
/// statement's values (title URLs, queries, tokens), and the text of a
/// `DriftRemoteException` is its cause's. [cause] keeps the error, for a
/// debugger; do not log or show its text. A failed statement's error comes as
/// the [DataStoreException] the database threw, whose own cause is SQLite's.
class V2ImportException implements Exception {
  const V2ImportException(
    this.step,
    this.errorType,
    this.cause, {
    this.hasNoRoom = false,
  });

  /// The step that failed, or null for a failure before the first of them. What
  /// comes after the last fails nothing (7A-R5).
  final ImportStep? step;

  /// The type of [cause], such as `FileSystemException`; for a
  /// [DataStoreException], the type of the database's error it holds, such
  /// as `SqliteException`, or `DriftRemoteException(SqliteException)` for an
  /// error that a database on its own isolate sent back.
  final String errorType;

  /// The error that stopped the import. Its text is never part of
  /// [toString].
  final Object cause;

  /// Whether the device had no room when it was asked, for a [cause] that
  /// doesn't say so itself ([isNoRoomIn]).
  final bool hasNoRoom;

  /// Why it failed, by the [cause]: a full device is one wherever it struck.
  V2ImportTrouble get reason => hasNoRoom || isNoRoom(cause)
      ? V2ImportTrouble.noRoom
      : step == null
      ? V2ImportTrouble.outsideSteps
      : V2ImportTrouble.other;

  @override
  String toString() {
    final where = step == null ? 'the import' : 'the ${step!.name} step';
    return 'V2ImportException: $where failed ($errorType)';
  }
}
