import 'dart:math' as math;
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import '../plain.dart';
import 'engine_disk.dart';
import 'part_place.dart';
import 'small_file.dart';
import 'versioned_file.dart';

/// How far a [LeftPart] is on its way.
///
/// The names stand in its file, so a value is never renamed.
enum LeftStep {
  /// Nobody knows yet which one it is: the film's first bytes tell
  /// ([LeftParts.match]).
  looks,

  /// It lies where it was left.
  waits,

  /// It is being renamed. After a kill it lies at one of the two places.
  moves,

  /// It is being copied from its first byte on, and stays whole until the end.
  front,

  /// It is being copied from its last byte on, and gets shorter behind each
  /// piece that is safe: there is no room for two.
  back,

  /// All of it lies where the engine wants it, for good.
  there,

  /// The download has none.
  none,
}

/// The part that another downloader has left of one download: the file
/// `<id>.json` of [LeftParts].
final class LeftPart with Plain {
  const LeftPart(this.step, {this.from, this.maybe, this.to, this.bytes = 0});

  factory LeftPart.fromPlain(Object? plain) {
    final from = PlainReader(plain);
    return LeftPart(
      from.maybeNamed('step', LeftStep.values) ?? (throw const NotReadable()),
      from: from.maybe('from'),
      maybe: from.maybe('maybe'),
      to: from.maybe('to'),
      bytes: from.maybeCount('bytes') ?? 0,
    );
  }

  static const int version = 1;

  final LeftStep step;

  /// Where it was left.
  final String? from;

  /// Another file that can be it, or can be anybody's: nothing is done with it
  /// before its first bytes are the film's. After that it is [from] as well, when
  /// it is the part.
  final String? maybe;

  /// Where the engine wants it.
  final String? to;

  /// How long it is. While it is looked for, how long [maybe] is.
  final int bytes;

  /// Whether it lies at a film's place, where another film can come to lie when
  /// it is gone. So it counts, and is deleted, only while it is as it was left.
  bool get isAtAFilmsPlace => from != null && from == maybe;

  LeftPart _as(LeftStep step, {String? to, int? bytes}) => LeftPart(
    step,
    from: from,
    maybe: maybe,
    to: to ?? this.to,
    bytes: bytes ?? this.bytes,
  );

  /// All of it lies at [to], and what was left is gone. Whatever comes to a
  /// film's place from now on is somebody else's. In our own folder nothing else
  /// comes, and a power cut can still bring back what was deleted: that goes at
  /// the next look.
  LeftPart _arrived() => LeftPart(
    LeftStep.there,
    from: isAtAFilmsPlace ? null : from,
    to: to,
    bytes: bytes,
  );

  @override
  Map<String, Object?> toPlain() => {
    'step': step.name,
    'from': ?from,
    'maybe': ?maybe,
    'to': ?to,
    'bytes': bytes,
  };

  @override
  String toString() => 'LeftPart(${step.name}, $bytes)';
}

/// How far [LeftParts.bring] has come: how many [bytes] lie at the engine's
/// place, for good, and whether it [isOver]. Then none means that there was no
/// part.
typedef Bringing = ({bool isOver, int bytes});

/// The parts that another downloader has left, in a folder of their own, until
/// each lies where the engine wants it.
///
/// **They are what a person has waited for,** so everything here can be cut off
/// at any moment, by a kill or a power cut, and done again. A part is deleted
/// only once all of it is safe somewhere else, or when nobody wants it any more.
///
/// Which part is whose stands in one small file for each download, beside them.
/// A part that no such file names is [nameless]: the other downloader forgets
/// one with each time it is killed.
///
/// It knows nothing of the engine's journals: how many of the bytes count is for
/// the engine to compare. One call at a time.
final class LeftParts {
  LeftParts(
    this._disk,
    this.path, {
    this.pieceBytes = 16 * 1024 * 1024,
    this.stretchBytes = 256 * 1024,
  });

  final EngineDisk _disk;

  /// The folder. The one above it has to be there, on the same drive as what is
  /// gathered.
  final String path;

  /// After how many bytes a copy is synced.
  final int pieceBytes;

  /// How many bytes are read and written in one go.
  final int stretchBytes;

  /// Moves whatever [isPart] in [folders] in here, where no cancel, no "clear
  /// the cache" and no other app finds it. Nothing here is replaced by it.
  ///
  /// Whoever still writes into one goes on doing so. A folder that isn't there
  /// has none. One that can't be moved stays: the answer has the full path of
  /// each that did, and why, and that of a folder that couldn't be read.
  Future<Map<String, DiskTrouble>> gather(
    Iterable<String> folders,
    bool Function(String name) isPart,
  ) async {
    await _disk.makeFolder(path, below: p.dirname(path));
    final staying = <String, DiskTrouble>{};
    for (final folder in folders) {
      final List<DiskEntry> entries;
      try {
        entries = await _disk.list(folder);
      } on DiskException catch (error) {
        if (error.trouble != DiskTrouble.missing) {
          staying[folder] = error.trouble;
        }
        continue;
      }
      for (final (:name, :isFolder) in entries) {
        if (isFolder || !isPart(name)) continue;
        final part = p.join(folder, name);
        if (await _take(part, name) case final trouble?) {
          staying[part] = trouble;
        }
      }
    }
    return staying;
  }

  /// Moves one, and answers why it stays, or null when it doesn't.
  Future<DiskTrouble?> _take(String from, String name) async {
    var to = p.join(path, name);
    // An empty one is the name that was claimed before a kill. The part has to
    // get it all the same: by its name its download knows it.
    for (
      var other = 2;
      !await _disk.claim(to) && await _disk.length(to) != 0;
      other++
    ) {
      to = p.join(path, '$name~$other');
    }
    try {
      await _disk.rename(from, to);
      // What is written down from now on names this place, so a power cut must
      // not take the part back to the other one.
      await makeSmallFileLast(_disk, to);
      return null;
    } on DiskException catch (error) {
      if (await _disk.length(from) == null && await _disk.length(to) != 0) {
        return null;
      }
      // The empty file that keeps the name.
      await _disk.delete(to);
      return error.trouble == DiskTrouble.missing ? null : error.trouble;
    }
  }

  /// Writes down what is known of the part of the download [id]: it lies at
  /// [own]; the file [maybe] can be a longer one; with [mayBeNameless] it can be
  /// among the [nameless]. Without any of the three it has none. Once it looks,
  /// and has no [own], it can be any of the [nameless]: the film's first bytes
  /// decide.
  /// One that is on its way already stays so.
  Future<void> give(
    String id, {
    String? own,
    String? maybe,
    bool mayBeNameless = false,
  }) async {
    switch ((await of(id))?.step) {
      case LeftStep.moves || LeftStep.front || LeftStep.back || LeftStep.there:
        return;
      case null || LeftStep.looks || LeftStep.waits || LeftStep.none:
        final step = maybe != null || own == null && mayBeNameless
            ? LeftStep.looks
            : own == null
            ? LeftStep.none
            : LeftStep.waits;
        final bytes = maybe == null ? 0 : await _lengthOf(maybe);
        await _write(id, LeftPart(step, from: own, maybe: maybe, bytes: bytes));
    }
  }

  /// What is known of the part of the download [id], or null when nobody has
  /// said anything yet.
  Future<LeftPart?> of(String id) async => switch (readVersioned(
    await _disk.read(_file(id)),
    version: LeftPart.version,
    read: LeftPart.fromPlain,
  )) {
    FileFound(:final value) => value,
    // What it said is lost: its part is among the nameless ones again.
    _ => null,
  };

  /// The downloads of which something is known.
  Future<Set<String>> ids() async => {...(await _look()).ids};

  /// The parts that belong to no download that is known, with their length.
  Future<List<({String path, int bytes})>> nameless() async {
    final (:ids, :others) = await _look();
    final taken = {for (final id in ids) (await of(id))?.from};
    return [
      for (final name in others)
        if (p.join(path, name) case final part when !taken.contains(part))
          (path: part, bytes: await _disk.length(part) ?? 0),
    ];
  }

  /// Finds the part of the download [id], which still [LeftStep.looks] for it, by
  /// [head], the first bytes of its film: the longest of those it can be that
  /// begins with them. When none does, it is the one that is surely its own, if
  /// there is one.
  Future<void> match(String id, Uint8List head) async {
    final left = await of(id);
    if (left?.step != LeftStep.looks) return;
    final LeftPart(from: own, :maybe, bytes: maybeBytes) = left!;
    final least = math.max(
      head.length,
      own == null ? 0 : (await _disk.length(own) ?? 0) + 1,
    );
    final found = [
      if (own == null) ...await nameless(),
      // As it was left, or it is another film by now.
      if (maybe != null && await _lengthOf(maybe) == maybeBytes)
        (path: maybe, bytes: maybeBytes),
    ]..sort((a, b) => b.bytes.compareTo(a.bytes));
    var part = own;
    for (final (:path, :bytes) in found) {
      if (head.isEmpty || bytes < least) break;
      if (!await _beginsWith(path, head)) continue;
      part = path;
      break;
    }
    await _write(
      id,
      part == null
          ? const LeftPart(LeftStep.none)
          : part == maybe
          ? LeftPart(LeftStep.waits, from: part, maybe: part, bytes: maybeBytes)
          : LeftPart(LeftStep.waits, from: part),
    );
  }

  /// Whether something shorter than the part of the download [id] lies at [to].
  /// The engine has begun itself, while nobody could say yet which part it is.
  /// Only when that is given up, by the engine itself, does [bring] bring the
  /// part.
  Future<bool> isInTheWay(String id, {required String to}) async {
    final left = await of(id);
    if (left == null || left.step != LeftStep.waits) return false;
    final begun = await _disk.length(to);
    return begun != null && begun < (await _lengthLeft(left) ?? 0);
  }

  /// How long the file at [LeftPart.from] is, or null when there is none any
  /// more. A film that has come to its place since isn't it: a part keeps its
  /// length, or gets shorter by whole pieces ([LeftStep.back]).
  Future<int?> _lengthLeft(LeftPart left) async {
    final length = await _disk.length(left.from!);
    if (length == null || !left.isAtAFilmsPlace || length == left.bytes) {
      return length;
    }
    final mayBeShorter =
        left.step == LeftStep.back || left.step == LeftStep.there;
    return mayBeShorter && length < left.bytes && length % pieceBytes == 0
        ? length
        : null;
  }

  /// How long a file is that isn't ours: 0 when the system won't say.
  Future<int> _lengthOf(String path) async {
    try {
      return await _disk.length(path) ?? 0;
    } on DiskException {
      return 0;
    }
  }

  Future<bool> _beginsWith(String part, Uint8List head) async {
    final DiskFile file;
    try {
      file = await _disk.open(part, create: false);
    } on DiskException {
      return false;
    }
    try {
      for (var at = 0; at < head.length;) {
        final bytes = await file.read(
          at,
          math.min(stretchBytes, head.length - at),
        );
        if (bytes.isEmpty) return false;
        for (var i = 0; i < bytes.length; i++) {
          if (bytes[i] != head[at + i]) return false;
        }
        at += bytes.length;
      }
      return true;
    } on DiskException {
      return false;
    } finally {
      await file.close();
    }
  }

  /// Brings the part of the download [id] to the place [to], below the folder
  /// [below], which has to be there. It does at most so many [pieces] of a copy;
  /// until it says that it is over, it is called again with what it said is
  /// [safe], which can also go back. After a kill nobody knows that, and one
  /// piece is copied again.
  ///
  /// On the same drive that is a rename. Else it is copied: from the front when
  /// [free], the room on that drive, holds a second one, or when nobody knows,
  /// and else from the back.
  ///
  /// When something lies at [to] before it has begun, the engine has begun
  /// itself: that isn't touched, and the part is [nameless] again. Whoever can
  /// have the engine give that up looks at [isInTheWay] before. One that the
  /// download still [LeftStep.looks] for isn't brought: whoever can wait calls
  /// [match] before.
  Future<Bringing> bring(
    String id, {
    required String to,
    required String below,
    required int? free,
    int safe = 0,
    int pieces = 4,
  }) async {
    var left = await of(id);
    for (var copied = 0; ;) {
      switch (left?.step) {
        case null || LeftStep.looks || LeftStep.none:
          return (isOver: true, bytes: 0);
        case LeftStep.there:
          if (left!.from case final from?) {
            try {
              if (await _lengthLeft(left) != null) await _disk.delete(from);
              if (left.isAtAFilmsPlace) await _write(id, left._arrived());
            } on DiskException {
              // The system lets us read it and no more. The film goes on all the
              // same.
            }
          }
          return (isOver: true, bytes: left.bytes);
        case LeftStep.waits:
          final bytes = await _lengthLeft(left!) ?? 0;
          left = bytes == 0 || await _disk.length(to) != null
              ? const LeftPart(LeftStep.none)
              : left._as(LeftStep.moves, to: to, bytes: bytes);
        case LeftStep.moves:
          left = await _move(left!, below: below, free: free);
        case LeftStep.front || LeftStep.back:
          if (copied++ == pieces) return (isOver: false, bytes: safe);
          final LeftPart next;
          if (left!.step == LeftStep.front) {
            (next, safe) = await _copyFront(left, safe);
          } else {
            next = await _copyBack(left);
          }
          if (next == left) continue;
          left = next;
      }
      await _write(id, left);
    }
  }

  Future<LeftPart> _move(
    LeftPart left, {
    required String below,
    required int? free,
  }) async {
    final LeftPart(:from, :to, :bytes) = left;
    // Nothing lay there before.
    if (await _disk.length(to!) == bytes) {
      // A power cut could still take the rename back.
      await makeSmallFileLast(_disk, to);
      return left._arrived();
    }
    if (await _lengthLeft(left) == null) return const LeftPart(LeftStep.none);
    await _disk.makeFolder(p.dirname(to), below: below);
    try {
      await _disk.rename(from!, to);
    } on DiskException {
      // Another drive. What else it can be, the copy says.
      final hasRoom = free == null || free - _spare >= bytes;
      return left._as(hasRoom ? LeftStep.front : LeftStep.back);
    }
    await makeSmallFileLast(_disk, to);
    return left._arrived();
  }

  /// Copies the next piece from the front, and says up to where the copy is safe
  /// then. Its length says how far it is, but when nobody knows that its last
  /// piece was synced, that one is copied again.
  Future<(LeftPart, int safe)> _copyFront(LeftPart left, int safe) async {
    final LeftPart(:from, :to, :bytes) = left;
    final there = await _lengthLeft(left);
    final copy = await _disk.length(to!) ?? 0;
    if (there != bytes || copy > bytes) {
      await _disk.delete(to);
      return there == null
          ? (const LeftPart(LeftStep.none), 0)
          : (left._as(LeftStep.front, bytes: there), 0);
    }
    final at = safe > 0 && copy == safe ? safe : _pieceAt(copy);
    final end = math.min(at + pieceBytes, bytes);
    try {
      await _copy(from!, to, at, end);
    } on DiskException catch (error) {
      if (error.trouble != DiskTrouble.noSpace) rethrow;
      // Somebody else has taken the room.
      await _disk.delete(to);
      return (left._as(LeftStep.back), 0);
    }
    return (end == bytes ? left._as(LeftStep.there) : left, end);
  }

  /// Copies the last piece that is still there, and then cuts it off.
  Future<LeftPart> _copyBack(LeftPart left) async {
    final LeftPart(:from, :to, :bytes) = left;
    final there = await _lengthLeft(left);
    final copy = await _disk.length(to!);
    if (there == null) {
      await _disk.delete(to);
      return const LeftPart(LeftStep.none);
    }
    if (copy != bytes) {
      if (copy != null) await _disk.delete(to);
      // What was cut off already is gone with the copy.
      if (there < bytes) {
        return there == 0
            ? const LeftPart(LeftStep.none)
            : left._as(LeftStep.back, bytes: there);
      }
    }
    if (there == 0) return left._as(LeftStep.there);
    final at = _pieceAt(there);
    try {
      await _copy(from!, to, at, there);
    } on DiskException {
      if (there == bytes) await _disk.delete(to);
      rethrow;
    }
    final source = await _disk.open(from, create: false);
    try {
      await source.cutTo(at);
      await source.sync();
    } finally {
      await source.close();
    }
    return at == 0 ? left._as(LeftStep.there) : left;
  }

  /// Where the piece begins that holds the last of so many [bytes].
  int _pieceAt(int bytes) =>
      bytes == 0 ? 0 : (bytes - 1) ~/ pieceBytes * pieceBytes;

  Future<void> _copy(String from, String to, int at, int end) async {
    final source = await _disk.open(from, create: false);
    try {
      final copy = await _disk.open(to, create: true);
      try {
        for (var place = at; place < end;) {
          final bytes = await source.read(
            place,
            math.min(stretchBytes, end - place),
          );
          if (bytes.isEmpty) throw const DiskException(DiskTrouble.other);
          await copy.write(place, bytes);
          place += bytes.length;
        }
        await copy.sync();
      } finally {
        await copy.close();
      }
    } finally {
      await source.close();
    }
  }

  /// Deletes what there is of the download [id], and nothing that may be another
  /// one's. What lies at the engine's place is the engine's once all of it is
  /// there, and goes too only with [evenThere]: the engine knows nothing of the
  /// download any more. By then the finished film can lie where the part was
  /// left.
  Future<void> drop(String id, {bool evenThere = false}) async {
    final left = await of(id);
    if (left case LeftPart(:final from?, :final step, :final isAtAFilmsPlace)
        when !(isAtAFilmsPlace && step == LeftStep.there) &&
            await _lengthLeft(left) != null) {
      await _disk.delete(from);
    }
    if (left?.to case final to?
        when evenThere || left!.step != LeftStep.there) {
      await _disk.delete(to);
    }
    await _disk.delete(besideSmallFile(_file(id)));
    await _disk.delete(_file(id));
  }

  /// Deletes what belongs to none of the downloads [ids], those that aren't
  /// finished. The [nameless] ones go as well, once none of these looks for its
  /// own among them any more, or [patience] has passed [since] the first was
  /// looked for. With [keepNameless] they stay in any case: there are downloads
  /// that nobody has told of yet.
  Future<void> sweep({
    required Set<String> ids,
    required bool keepNameless,
    required DateTime now,
    Duration patience = const Duration(days: 14),
  }) async {
    var isLookedFor = false;
    for (final id in (await _look()).ids) {
      if (!ids.contains(id)) {
        await drop(id);
      } else if (await of(id) case LeftPart(step: LeftStep.looks, from: null)) {
        isLookedFor = true;
      }
    }
    if (keepNameless) return;
    if (isLookedFor && now.difference(await since(now)) < patience) return;
    for (final part in await nameless()) {
      await _disk.delete(part.path);
    }
    // With the last one the folder goes too, so that nobody has to look here
    // again.
    final (ids: known, :others) = await _look();
    if (known.isNotEmpty || others.isNotEmpty) return;
    try {
      await _disk.delete(p.join(path, _since));
      await _disk.deleteFolder(path);
    } on DiskException {
      // There is none, or something else is in it.
    }
  }

  /// When this was asked for the first time: [now], if nobody has before.
  Future<DateTime> since(DateTime now) async {
    final file = p.join(path, _since);
    final text = String.fromCharCodes(await _disk.read(file) ?? const []);
    if (int.tryParse(text) case final ms?) {
      return DateTime.fromMillisecondsSinceEpoch(ms);
    }
    await _disk.makeFolder(path, below: p.dirname(path));
    await replaceSmallFile(
      _disk,
      file,
      Uint8List.fromList('${now.millisecondsSinceEpoch}'.codeUnits),
    );
    return now;
  }

  /// The downloads that have a file here, and the names of all else but it.
  Future<({List<String> ids, List<String> others})> _look() async {
    final List<DiskEntry> entries;
    try {
      entries = await _disk.list(path);
    } on DiskException catch (error) {
      if (error.trouble != DiskTrouble.missing) rethrow;
      return (ids: const <String>[], others: const <String>[]);
    }
    final ids = <String>[];
    final others = <String>[];
    for (final (:name, :isFolder) in entries) {
      if (isFolder || name == _since) continue;
      final id = name.endsWith(_ending)
          ? name.substring(0, name.length - _ending.length)
          : null;
      id != null && isDownloadId(id) ? ids.add(id) : others.add(name);
    }
    return (ids: ids, others: others);
  }

  Future<void> _write(String id, LeftPart left) async {
    await _disk.makeFolder(path, below: p.dirname(path));
    await replaceSmallFile(
      _disk,
      _file(id),
      versionedBytes(LeftPart.version, left.toPlain()),
    );
  }

  String _file(String id) {
    if (!isDownloadId(id)) throw ArgumentError('Not the id of a download.');
    return p.join(path, '$id$_ending');
  }

  static const String _ending = '.json';
  static const String _since = 'since';

  /// What a copy leaves free on the drive, for everybody else.
  static const int _spare = 64 * 1024 * 1024;
}
