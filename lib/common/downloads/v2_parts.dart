/// The unfinished films that v2's downloader has left, on their way to where our
/// own engine goes on with them (plan 5B, R19).
library;

import 'dart:async';
import 'dart:io';
import 'dart:isolate' show Isolate;

import 'package:path/path.dart' as p;
import 'package:sky_data/sky_data.dart'
    show RunInWorker, V2DownloadFolders, isV2Part;
import 'package:sky_downloads/sky_downloads.dart'
    show DiskTrouble, EngineDisk, LeftPart, LeftParts, LeftStep, RealDisk;
import 'package:skystream/common/downloads/downloads_at_work.dart';
import 'package:skystream/common/downloads/film_head.dart';

/// The folders of the app's own on Android in which v2's downloader leaves
/// parts, and the pieces of a film that it fetched in several.
List<String> v2PartFolders(V2DownloadFolders folders) => [
  ...folders.parts,
  folders.paths.join(folders.paths.dirname(folders.support), 'app_flutter'),
];

/// The folder in which the parts wait that v2's downloader has left.
///
/// Everything that touches the disk runs in a worker: a part can have gigabytes,
/// and a card that is gone can hold a call up for minutes. One call at a time,
/// for a file here says which part is whose.
class V2Parts {
  V2Parts({
    required this.folder,
    this._disk = const RealDisk(),
    this._runInWorker = Isolate.run,
    this.wait = const Duration(seconds: 15),
    DownloadsAtWork? atWork,
  }) : _atWork = atWork ?? DownloadsAtWork.app;

  /// Its full path (`v2PartsFolder`). It need not be there.
  final String folder;

  final EngineDisk _disk;
  final RunInWorker _runInWorker;
  final DownloadsAtWork _atWork;

  /// How long to wait before a site is asked again.
  final Duration wait;

  /// How many of a film's first bytes tell it from any other.
  static const int headBytes = 64 * 1024;

  Future<void> _last = Future.value();

  /// How many calls haven't ended.
  int _open = 0;
  bool _isClosed = false;

  /// What wrote here in this process before this one began and hasn't ended: after
  /// a Restart inside the app a piece of a copy can still be under way, and a
  /// second writer would spoil it.
  late final Future<void> _others = _atWork.othersAreGone;

  /// The downloads that have a file here, once that is known. Nearly everybody
  /// has none, and then no download costs a look at the disk.
  Set<String>? _known;

  Future<R> _inTurn<R>(Future<R> Function(LeftParts parts) work) {
    if (_isClosed || _atWork.isOver) {
      throw StateError('Nothing is downloaded any more in this run.');
    }
    _atWork.add(_rest);
    final (path, disk, run) = (folder, _disk, _runInWorker);
    final before = [_others, _last].wait;
    _open++;
    final result = before.then((_) => _inWorker(run, disk, path, work));
    _last = result.then((_) {}, onError: (_) {}).whenComplete(() => _open--);
    return result;
  }

  /// Begins nothing any more. Whoever comes next waits for what is under way, but
  /// not for ever: a card that is gone can hold a call up for minutes.
  void close() {
    if (_isClosed) return;
    _isClosed = true;
    _atWork.remove(_rest);
    if (_open == 0) return;
    _atWork.leaves(
      _rest().timeout(const Duration(minutes: 1), onTimeout: () {}),
    );
  }

  /// Ends when nothing is written here any more.
  Future<void> _rest() => _last;

  /// A function of its own, so that the worker is sent nothing but this.
  static Future<R> _inWorker<R>(
    RunInWorker run,
    EngineDisk disk,
    String path,
    Future<R> Function(LeftParts parts) work,
  ) => run(() => work(LeftParts(disk, path)));

  /// Moves every part of the package's in [folders] in here, and answers which
  /// couldn't be moved, and why ([LeftParts.gather]).
  Future<Map<String, DiskTrouble>> gather(List<String> folders) =>
      _inTurn((parts) async {
        await _makeRoomFor(parts);
        return parts.gather(folders, isV2Part);
      });

  /// Makes the folder that [parts] lie in. The system makes its own when it is
  /// first asked for it, which nobody may have done yet.
  static Future<void> _makeRoomFor(LeftParts parts) =>
      Directory(p.dirname(parts.path)).create(recursive: true);

  /// Writes down what is known of the part of the download [id]
  /// ([LeftParts.give]).
  Future<void> give(
    String id, {
    String? own,
    String? maybe,
    bool mayBeNameless = false,
  }) async {
    await _inTurn((parts) async {
      await _makeRoomFor(parts);
      await parts.give(
        id,
        own: own,
        maybe: maybe,
        mayBeNameless: mayBeNameless,
      );
    });
    if (!_isClosed) (await _ids()).add(id);
  }

  /// Whether something may have been left of the download [id].
  Future<bool> has(String id) async => (await _ids()).contains(id);

  Future<Set<String>> _ids() async {
    if (_known case final known?) return known;
    final found = await _isThere()
        ? await _inTurn((parts) => parts.ids())
        : <String>{};
    return _known = found;
  }

  Future<bool> _isThere() => Directory(folder).exists();

  /// The full paths of the parts of which nobody has said whose they are
  /// ([LeftParts.nameless]).
  Future<Set<String>> nameless() async => await _isThere()
      ? {for (final part in await _inTurn((it) => it.nameless())) part.path}
      : const {};

  /// Deletes what belongs to none of the downloads [unfinished]
  /// ([LeftParts.sweep]).
  Future<void> sweep(
    Set<String> unfinished, {
    required bool keepNameless,
    required DateTime now,
  }) async {
    if (!await _isThere()) return;
    _known = await _inTurn((parts) async {
      await parts.sweep(ids: unfinished, keepNameless: keepNameless, now: now);
      return parts.ids();
    });
  }

  /// Deletes what there is of the download [id], which is finished or removed,
  /// also what lies where the engine wanted it.
  Future<void> drop(String id) async {
    await _inTurn((parts) => parts.drop(id, evenThere: true));
    _known?.remove(id);
  }

  /// Brings what was left of the download [id] to [to], where the engine wants
  /// it, below the folder [below], which has to be there. Answers how many bytes
  /// of the film lie there then, or null when [isWanted] said no on the way:
  /// the next call goes on where this one stopped.
  ///
  /// Where nobody knows which part it is, the film's first bytes tell: it asks
  /// for them with [head]. When there is no answer now, it says so with
  /// [onLater] and asks again after a while. When the site refuses, the engine
  /// hears the same and says why. What was left waits for another link.
  ///
  /// What the engine has begun of its own by then goes when it is less than what
  /// was left: [makeWay] has the engine give it up, and answers whether it did.
  ///
  /// [free] says how much room the drive has. When the drive refuses or is full,
  /// this ends with a `DiskException`, and what was left is still there.
  Future<int?> bring(
    String id, {
    required String to,
    required String below,
    required Future<int?> Function() free,
    required Future<FilmHead> Function() head,
    required bool Function() isWanted,
    required Future<void> Function() onLater,
    required Future<bool> Function() makeWay,
  }) async {
    LeftPart? left;
    while (true) {
      left = await _inTurn((parts) => parts.of(id));
      if (left?.step != LeftStep.looks) break;
      if (!isWanted()) return null;
      switch (await head()) {
        case HeadIs(:final bytes):
          await _inTurn((parts) => parts.match(id, bytes));
        case HeadRefused():
          return 0;
        case HeadLater():
          if (!isWanted()) return null;
          await onLater();
          await Future<void>.delayed(wait);
      }
    }
    if (left == null || left.step == LeftStep.none) return 0;
    // One that was on its way to another place gets there, and is no use here.
    final isItsWay = left.to == null || left.to == to;
    if (await _inTurn((parts) => parts.isInTheWay(id, to: to))) {
      if (!isWanted()) return null;
      if (!await makeWay()) return isWanted() ? 0 : null;
    }
    final room = await free();
    var safe = 0;
    while (isWanted()) {
      final (:isOver, :bytes) = await _inTurn(
        (parts) =>
            parts.bring(id, to: to, below: below, free: room, safe: safe),
      );
      if (isOver) return isItsWay ? bytes : 0;
      safe = bytes;
    }
    return null;
  }
}
