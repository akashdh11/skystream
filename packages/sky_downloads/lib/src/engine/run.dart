import 'dart:async';

import 'package:meta/meta.dart';

import '../files/engine_disk.dart';
import '../files/engine_folder.dart';
import '../files/journal.dart';
import '../files/part_record.dart';
import '../files/recipe.dart';
import '../limits.dart';
import '../port.dart';
import 'answer.dart';
import 'aside.dart';
import 'asker.dart';
import 'part.dart';
import 'site_cookies.dart';

/// How a [DownloadRun] has ended.
sealed class FilmEnd {
  const FilmEnd();
}

/// The film is there, whole and under its name.
final class FilmDone extends FilmEnd {
  const FilmDone(this.path, {required this.size});

  final String path;
  final int size;

  @override
  String toString() => 'FilmDone($size)';
}

/// It doesn't go on by itself. Its part is kept.
final class FilmStopped extends FilmEnd {
  const FilmStopped(this.reason);

  final StopReason reason;

  @override
  String toString() => 'FilmStopped(${reason.name})';
}

/// The site has given nothing, or not all: it is to be asked again later.
final class FilmCut extends FilmEnd {
  const FilmCut(this.why, {required this.further, required this.ranges});

  /// What the site has said, or what has happened to the line.
  final TryAgain why;

  /// How many bytes more there are than at the beginning of the run. It is
  /// below 0 when some were given up.
  final int further;

  /// Whether the site gives a stretch when asked for one, when that is known.
  /// Without that each run loads all from the beginning.
  final bool? ranges;

  @override
  String toString() => 'FilmCut($why, $further further)';
}

/// The site has refused, while another connection to it was open. That is no
/// verdict on the link: it is to be asked again alone.
final class FilmRefusedInCompany extends FilmEnd {
  const FilmRefusedInCompany();

  @override
  String toString() => 'FilmRefusedInCompany';
}

/// [DownloadRun.stop] was called. What has come is kept.
final class FilmPaused extends FilmEnd {
  const FilmPaused();

  @override
  String toString() => 'FilmPaused';
}

/// The link leads to a playlist: another kind of run takes over.
final class FilmIsStream extends FilmEnd {
  const FilmIsStream();

  @override
  String toString() => 'FilmIsStream';
}

/// What was taken for a stream is a film, and [link] leads to it: another kind
/// of run takes over.
final class FilmIsWhole extends FilmEnd {
  const FilmIsWhole(this.link, {required this.cookies, this.isMadeUp = false});

  final SiteLink link;

  /// Those that were set on the way there.
  final SiteCookies cookies;

  /// Whether the list that led there is one that an extension has written.
  final bool isMadeUp;

  @override
  String toString() => 'FilmIsWhole';
}

/// What the journal says when a run has ended: the film's phase, its tries, and
/// when it goes on. Not of one that is done, which says so itself.
typedef Closing = Journal Function(Journal journal, FilmEnd end);

/// What a [DownloadRun] tells while it runs, each once.
enum FilmStep {
  /// The site has sent something of the film.
  served,

  /// Something new of it has been written. At a site without ranges that can be
  /// long after [served], since what is there comes once more.
  grows,
}

/// Loads one film, from where its part stands to its place. How it comes is
/// each kind's own ([load]); what is the same for all is that nobody else has
/// the part meanwhile, and that its files are closed when the run has ended.
///
/// It never tries again: it ends, and says how ([FilmEnd]). When to run again is
/// for whoever starts it.
abstract base class DownloadRun {
  DownloadRun(
    this.folder,
    this.recipe, {
    this.limits = const EngineLimits(),
    this.isInCompany = _alone,
    this.mayOpen = _one,
    this._onStep,
    this._closing = closeSimply,
  });

  @protected
  final EngineFolder folder;
  @protected
  final Recipe recipe;
  @protected
  final EngineLimits limits;

  /// Whether another connection to the film's site is open at this moment.
  @protected
  final bool Function() isInCompany;

  /// How many connections the film may have at this moment, its first one
  /// included.
  @protected
  final int Function() mayOpen;
  final void Function(FilmStep step)? _onStep;
  final Closing _closing;

  /// The film's part, once it is open.
  @protected
  Part? part;

  /// How many bytes were there when the run began.
  @protected
  int began = 0;

  Future<FilmEnd>? _running;
  final Set<FilmStep> _told = {};

  /// How many bytes have arrived.
  int get bytes;

  /// The film's size, when it is known.
  int? get total => part?.size;

  /// Whether the [total] is a guess.
  bool get isSizeGuess => false;

  /// How many connections it has at this moment.
  int get connections;

  /// How many bytes have come over the line in this run, also those that were
  /// there already.
  int get received;

  /// Whether the site has sent something of the film in this run.
  bool get isArriving;

  /// Whether the site gives this film to one connection, and not to several. The
  /// next run then is to have one only.
  ///
  /// It isn't so when the line was lost, and one alone reached nobody either.
  bool get wantsOne;

  /// Whether its part was opened. Without that [bytes] say nothing.
  bool get hasPart => part != null;

  /// Runs, and says how it ended. The files are closed by then.
  ///
  /// It throws only what nobody has thought of, and has closed the files then
  /// too.
  Future<FilmEnd> run() => _running ??= _run();

  /// Ends the run, and says how: mostly [FilmPaused], but it can also have come
  /// to another end just now.
  Future<FilmEnd> stop() {
    halt();
    aside.end();
    return run();
  }

  /// Leaves its lines, and asks the site for nothing until it may [goOn]. What
  /// has come stays, and it goes on from there.
  void stepAside() {
    if (isStopped || aside.isOn) return;
    aside.begin();
    leaveLines();
  }

  void goOn() {
    _cameBefore = received;
    aside.end();
  }

  /// How much had come over the line when it last went on after a rest, null
  /// when it hasn't rested.
  int? _cameBefore;

  /// Whether its site has sent something since it last went on. What came before
  /// a rest says nothing of the network now.
  bool get hasReached => switch (_cameBefore) {
    null => isArriving,
    final before => received > before,
  };

  /// Whether it leaves the line to somebody else at the moment.
  bool get isAside => aside.isOn;

  /// Whether it would lose nothing by that. A site that gives no stretch when
  /// asked for one would send all from the beginning.
  bool get canStepAside;

  @protected
  final Aside aside = Aside();

  /// Leaves the lines for now: whatever reads there finds them cut.
  @protected
  void leaveLines();

  /// Waits for as long as it is aside, or until [orUntil] is over. At once when
  /// it isn't.
  ///
  /// What has come is made safe first. Nothing is written during a rest, so
  /// nobody would look whether a sync is due, and a rest is just when somebody
  /// may turn the device off.
  ///
  /// Not every run that is aside waits here. One whose site hasn't answered yet
  /// leaves with the answer's first bytes, and what is fetched only to be looked
  /// at, or for the header of an mp4, rests where it is fetched. Until then such
  /// a run goes on counting as begun, and an end of the process counts against
  /// it, once too often.
  @protected
  Future<void> rest(Part part, {Future<void>? orUntil}) async {
    while (aside.isOn) {
      await keepAll(part);
      // Without a safe byte it still counts as begun. It does nothing now, so an
      // end of the process is none of its faults.
      final begun = part.journal.begun;
      if (begun > 0) await _countBegun(part, begun - 1);
      await (orUntil == null ? aside.over : Future.any([aside.over, orUntil]));
      if (begun > 0 && !isStopped) await _countBegun(part, begun);
      // While that was written it can have been asked aside again.
      if (orUntil != null) return;
    }
  }

  /// Makes last what has come of [part].
  @protected
  Future<void> keepAll(Part part) => part.trySync(change: further);

  static Future<void> _countBegun(Part part, int begun) async {
    try {
      await part.note((journal) => journal.withBegun(begun));
    } on DiskException {
      // It counts once too often. Nothing is lost by that.
    }
  }

  /// Loads what is missing of [part], and says how that ended.
  @protected
  Future<FilmEnd> load(Part part);

  /// Whether [stop] was called.
  @protected
  bool get isStopped;

  /// Makes whatever [load] waits for end at once, for good.
  @protected
  void halt();

  /// Leaves the lines that are open.
  @protected
  Future<void> leave();

  /// What else the journal has to say, whenever it is written: with the bytes
  /// that it lists.
  @protected
  Journal further(Journal journal) => journal;

  @protected
  void tell(FilmStep step) {
    if (_told.add(step)) _onStep?.call(step);
  }

  Future<FilmEnd> _run() async {
    FilmEnd end;
    try {
      end = await _open();
    } on DiskException catch (error) {
      end = FilmStopped(_reasonOf(error));
    } on Object {
      await leave();
      await _close(null);
      rethrow;
    }
    await leave();
    final trouble = await _close(end);
    if (trouble != null && end is! FilmStopped && end is! FilmPaused) {
      // What was to go on can't, without its files.
      end = FilmStopped(_reasonOf(trouble));
      await _note(end);
    }
    return end;
  }

  Future<FilmEnd> _open() async {
    var isDeleted = false;
    while (true) {
      switch (await Part.open(folder, recipe, limits: limits)) {
        case PartUnknown():
          return const FilmStopped(StopReason.other);
        case PartInPlace(:final path, :final size):
          return FilmDone(path, size: size);
        case PartOpen(part: final open):
          part = open;
      }
      final open = part!;
      if (isDeleted) {
        if (!mayBeginAnew(open.journal)) {
          return const FilmStopped(StopReason.other);
        }
        await open.note((journal) => journal.startedOver().going());
      } else {
        began = open.have.bytes;
        // After a kill it is to go on, and no longer paused. And the next engine
        // knows that it was begun, until a byte of it is safe or it has ended.
        await open.note(
          (journal) => journal.withBegun(journal.begun + 1).going(),
        );
      }
      try {
        return await load(open);
      } on PartDeleted {
        // Somebody has tidied up. The film begins anew, with a new part.
        await leave();
        await open.close();
        isDeleted = true;
      }
    }
  }

  /// Closes the part, with what the journal says of [end]. It gives what went
  /// wrong with the disk.
  Future<DiskException?> _close(FilmEnd? end) async {
    final open = part;
    if (end is FilmDone) return null;
    if (open == null) {
      // Its part couldn't be opened.
      if (end != null) await _note(end);
      return null;
    }
    try {
      await open.close(
        change: (journal) {
          final last = further(journal);
          return _over(end == null ? last : _closing(last, end));
        },
      );
    } on PartDeleted {
      // The journal knows it, and the next run begins anew.
    } on DiskException catch (error) {
      return error;
    }
    return null;
  }

  /// The run has come to an end, whatever that is: the process hasn't gone with
  /// it.
  static Journal _over(Journal journal) => journal.withBegun(0);

  /// Writes [end] into the journal alone, if that can be done.
  Future<void> _note(FilmEnd end) async {
    try {
      await folder.changeJournal(
        recipe.id,
        (journal) => _over(_closing(journal, end)),
      );
    } on DiskException {
      // The engine's own folder can't be written. The next run begins where
      // the last sync was.
    }
  }

  /// Whether a download with this [journal] may start from the beginning once
  /// more by itself.
  @protected
  bool mayBeginAnew(Journal journal) =>
      journal.restarts + 1 < limits.startsOverMost;

  /// Whether the person has just chosen the link, and it has brought nothing
  /// yet.
  @protected
  bool isJustChosen(Journal journal) =>
      recipe.justChosen && journal.link != recipe.linkMark;

  /// That the site has sent nothing, or not all.
  @protected
  FilmCut cutBy(TryAgain why, {bool? ranges}) => FilmCut(
    why,
    further: (part?.have.bytes ?? 0) - began,
    ranges: ranges ?? part?.journal.ranges,
  );

  static bool _alone() => false;
  static int _one() => 1;
}

/// The simplest [Closing]: one that was cut is to go on, and nobody says when.
Journal closeSimply(Journal journal, FilmEnd end) => switch (end) {
  FilmDone() => journal,
  FilmStopped(:final reason) => journal.stopped(reason),
  FilmPaused() => journal.paused(),
  FilmCut() ||
  FilmRefusedInCompany() ||
  FilmIsStream() ||
  FilmIsWhole() => journal.going(),
};

StopReason _reasonOf(DiskException error) => switch (error.trouble) {
  DiskTrouble.noSpace => StopReason.noSpace,
  DiskTrouble.tooLarge => StopReason.tooLarge,
  DiskTrouble.refused ||
  DiskTrouble.missing ||
  DiskTrouble.gone ||
  DiskTrouble.heldUp => StopReason.noAccess,
  DiskTrouble.other => StopReason.other,
};
