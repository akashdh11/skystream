import 'package:sky_data/sky_data.dart'
    show ImportProgress, ImportStep, V2ImportTrouble;
import 'package:skystream/common/profiles/profiles.dart' show ProfileAsked;

/// Where start-up stands once the first frame is up, which `StartupGate` shows
/// the person: the app, or the screen that the phase calls for.
///
/// `AppStartup` holds the phase and moves it as the work goes. A `switch` over
/// it must take [StartupStorageNewerVersion] before [StartupStorageFailed], its
/// supertype, which matches it too.
sealed class StartupPhase {
  const StartupPhase();
}

/// Nothing stands between the person and the app: the shell shows. The data
/// layer may still be opening behind it, and a failure of that is a
/// [StartupStorageFailed].
final class StartupReady extends StartupPhase {
  const StartupReady();
}

/// There are profiles, and it isn't known yet who is there (batch 1, part 0).
/// Nothing of a person's shows until then.
///
/// With one profile that has no PIN no start ever comes here.
final class StartupAsksWho extends StartupPhase {
  const StartupAsksWho([this.asked]);

  /// The question, or null before the database has said whether there is one.
  final ProfileAsked? asked;
}

/// The import of the person's v2 data is running, and the migration screen
/// shows. [progress] is the importer's latest event, or null before the first.
final class StartupMigrating extends StartupPhase {
  const StartupMigrating(this.progress);

  /// How far the import has come, or null until it has reported.
  final ImportProgress? progress;
}

/// The import started on each of the last two launches and did not finish, so
/// the screen offers to retry or to go on without what it stopped at before it
/// runs the import a third time (1G Ruling 3). Nothing runs until the person
/// chooses.
///
/// The first frame shows it with neither [step] nor [again]: to know them takes
/// the database. They come right after it, where they can be read.
final class StartupMigrationStalled extends StartupPhase {
  const StartupMigrationStalled({this.step, this.again = false});

  /// The step that the import stopped at, or null while it isn't known.
  final ImportStep? step;

  /// Whether the person has given up a step before, so that going on gives up
  /// all that is left (7A-R2).
  final bool again;
}

/// The import threw. [error] is the importer's `V2ImportException`, whose text
/// names the step and the type of the failure and nothing of v2's data; [step]
/// and [reason] are its own, and any other error has none.
final class StartupMigrationFailed extends StartupPhase {
  const StartupMigrationFailed(this.error, {this.step, this.reason});

  /// What stopped the import.
  final Object error;

  /// The step that failed, or null for a failure outside the steps.
  final ImportStep? step;

  /// Why, as far as it changes what the person can do.
  final V2ImportTrouble? reason;

  /// Whether the device had no room for what the import wrote.
  bool get noRoom => reason == V2ImportTrouble.noRoom;
}

/// What the screen of an import that waits for the person offers.
enum MigrationChoice {
  /// Runs the import again.
  tryAgain,

  /// Gives up the step that is named, and goes on with the others.
  skipPart,

  /// Gives up every step that isn't done.
  skipRest,

  /// Opens the app and gives nothing up: the next start tries again.
  notNow,
}

/// The buttons of [phase]'s screen, in their order (plan 7A, Task 2): the one
/// place that decides them. A phase that waits for nobody has none.
///
/// Want of room is no reason to give anything up (7A-R3), and outside the steps
/// there is nothing to give up, so both offer Not now. Without room and without
/// a step, though, v3's own database can't be made, and there is nothing the
/// app could open with.
List<MigrationChoice> migrationChoicesOf(StartupPhase phase) => switch (phase) {
  StartupMigrationFailed(step: null, noRoom: true) => const [
    MigrationChoice.tryAgain,
  ],
  StartupMigrationFailed(step: null) || StartupMigrationFailed(noRoom: true) =>
    const [MigrationChoice.tryAgain, MigrationChoice.notNow],
  StartupMigrationFailed() || StartupMigrationStalled(again: false) => const [
    MigrationChoice.tryAgain,
    MigrationChoice.skipPart,
  ],
  StartupMigrationStalled() => const [
    MigrationChoice.tryAgain,
    MigrationChoice.skipRest,
  ],
  StartupReady() ||
  StartupAsksWho() ||
  StartupMigrating() ||
  StartupStorageFailed() => const <MigrationChoice>[],
};

/// The data layer could not be opened after the shell was up: the database, or
/// a view of one of the stores. The screen offers a retry.
///
/// It is not `final`: [StartupStorageNewerVersion] is a kind of it.
class StartupStorageFailed extends StartupPhase {
  const StartupStorageFailed(this.error, {this.noRoom = false});

  /// What stopped the data layer.
  final Object error;

  /// Whether the device has no room left, which is no reason to delete anything
  /// of the app's (7A-R3).
  final bool noRoom;
}

/// The database file was written by a newer build of the app, and this build
/// refuses it (decision 51; 1G Ruling 24). No retry on this device can open the
/// file, so the screen says so and offers none. The file stays untouched, and
/// Back leaves the app.
final class StartupStorageNewerVersion extends StartupStorageFailed {
  const StartupStorageNewerVersion(super.error);
}
