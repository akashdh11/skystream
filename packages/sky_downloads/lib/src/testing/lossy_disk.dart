import 'dart:math' as math;
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import '../files/engine_disk.dart';

/// What the engine asks of a [LossyDisk].
enum DiskStep {
  /// A file is made: a new one that is opened, or a name that is claimed.
  make,
  open,
  read,
  write,
  cut,
  sync,
  length,
  list,
  rename,
  delete,
  makeFolder,
  lock,
  close;

  /// Whether the disk is another one after it. These are counted, and the power
  /// can fail behind each of them.
  bool get changes => switch (this) {
    make || write || cut || sync || rename || delete || makeFolder => true,
    open || read || length || list || lock || close => false,
  };
}

/// What a power cut asks of each thing that wasn't synced.
enum UnsyncedKind {
  /// A piece of a write, at most a block long.
  bytes,

  /// The new length of a file without what was written there: zeros.
  length,

  /// That a file was cut to a length.
  cut,

  /// That a file has a name, another one, or none any more.
  name,
}

/// One thing that wasn't synced when the power went.
typedef Unsynced = ({
  /// Which one of all there are, in the order in which they were done.
  int number,
  UnsyncedKind kind,

  /// The name under which the file was made.
  String path,
});

/// Says whether a thing that wasn't synced has reached the disk all the same: a
/// system writes in any order.
typedef Survives = bool Function(Unsynced unsynced);

/// What a power cut leaves, for a test that goes through more than one case.
abstract final class Survivors {
  static bool nothing(Unsynced _) => false;
  static bool everything(Unsynced _) => true;

  /// Files have their names, and nothing that was written into them.
  static bool names(Unsynced it) => it.kind == UnsyncedKind.name;

  /// All but the names.
  static bool contents(Unsynced it) => it.kind != UnsyncedKind.name;

  /// Files are as long as they were, and full of zeros.
  static bool lengths(Unsynced it) =>
      it.kind == UnsyncedKind.name || it.kind == UnsyncedKind.length;

  /// The first [count] things.
  static Survives first(int count) =>
      (it) => it.number < count;

  /// The [number]th alone.
  static Survives only(int number) =>
      (it) => it.number == number;

  /// All but the [number]th.
  static Survives allBut(int number) =>
      (it) => it.number != number;

  /// Every other one: each write that is longer than a block is torn.
  static Survives everyOther({bool first = true}) =>
      (it) => it.number.isEven == first;

  /// By chance, but the same for one [seed].
  static Survives byChance(int seed) {
    final random = math.Random(seed);
    return (_) => random.nextBool();
  }
}

/// The power is gone: nothing can be asked of the disk until
/// [LossyDisk.powerCut] or [LossyDisk.kill] says what is left.
final class PowerFailure implements Exception {
  const PowerFailure();

  @override
  String toString() => 'PowerFailure';
}

/// A disk in memory that loses what wasn't synced.
///
/// It keeps each file twice: as whoever reads it now sees it, and as it is there
/// for good. A write, a cut, a new name and a deletion change only the first;
/// [DiskFile.sync] makes them last, but **only what was over when it began**: a
/// write that is still on its way may reach the disk or not. [powerCut] goes back to what is there for good, and of the rest it
/// keeps whatever the test chooses.
///
/// Folders last from the beginning. What another system would answer, and a Mac
/// doesn't, is a switch.
final class LossyDisk implements EngineDisk {
  /// A disk with these [folders]. Nothing longer than a [block] reaches the disk
  /// in one piece.
  LossyDisk({
    Iterable<String> folders = const [],
    this.block = 512,
    this.largestFile,
    this.movesNoOpenFile = false,
  }) {
    for (final folder in folders) {
      _addFolder(folder);
    }
  }

  final int block;

  /// The largest file it holds: a FAT32 drive's is 4 GB.
  final int? largestFile;

  /// Whether an open file can't be renamed, nor one be put in its place, as on
  /// Windows.
  final bool movesNoOpenFile;

  /// Whether another process has every lock.
  bool lockedByAnother = false;

  /// Called at each step, before it returns. It can wait, never return, do
  /// something else meanwhile, or throw a [DiskException] in its place. A write
  /// has reached the file by then, but not the disk.
  Future<void> Function(DiskStep step, String path)? onStep;

  /// The power goes when so many more steps that change something are done.
  int? powerFailsAfter;

  /// How many steps that change something were done.
  int get steps => _steps;
  int _steps = 0;

  final Set<String> _folders = {};
  final Set<String> _away = {};
  final Set<String> _refused = {};
  final Set<String> _leadingOut = {};
  final Map<String, _File> _now = {};
  final Map<String, _File> _forGood = {};
  final List<_Name> _names = [];
  final List<_Refusal> _refusals = [];
  int? _capacity;
  bool _dead = false;

  /// Goes up when all that was open is gone.
  int _life = 0;
  int _order = 0;

  /// How many bytes still fit. A write that is longer fills it up and fails.
  set room(int bytes) => _capacity = _used + bytes;

  /// The next [times] of [step] on a file whose path ends with [ending] fail.
  void refuseNext(
    DiskStep step,
    DiskTrouble trouble, {
    int? code,
    int times = 1,
    String ending = '',
  }) => _refusals.add(
    _Refusal(step, ending, DiskException(trouble, code: code))..times = times,
  );

  /// Nothing can be made in [folder], nor below it.
  void refuseFolder(String folder) => _refused.add(folder);

  /// [folder] is a link that leads out of the folder it lies in.
  void leadOut(String folder) => _leadingOut.add(folder);

  /// The drive with [folder] is unplugged. What is open on it fails for good,
  /// and there is nothing at its paths. What wasn't synced never reached it.
  void takeAway(String folder) {
    bool isThere(String path) => p.isWithin(folder, path);
    final files = [
      for (final file in _files)
        if (isThere(file.madeAs)) file,
    ];
    _settle(files, [
      for (final name in _names)
        if (name.paths.keys.any(isThere)) name,
    ], Survivors.nothing);
    for (final file in files) {
      file.unplugged++;
    }
    _now
      ..removeWhere((path, _) => isThere(path))
      ..addAll({
        for (final MapEntry(key: path, value: file) in _forGood.entries)
          if (isThere(path)) path: file,
      });
    _away.add(folder);
  }

  /// The drive is there again.
  void bringBack(String folder) => _away.remove(folder);

  /// The power is cut. What was synced is there, and of the rest what
  /// [survives]. After that the disk works again, and nothing is open.
  void powerCut([Survives survives = Survivors.nothing]) {
    _settle(_files.toList(), [..._names], survives);
    _now
      ..clear()
      ..addAll(_forGood);
    _begin();
  }

  /// Keeps of what wasn't synced of [files] and [names] what [survives], and
  /// forgets the rest.
  void _settle(List<_File> files, List<_Name> names, Survives survives) {
    var number = 0;
    bool asks(UnsyncedKind kind, String path) =>
        survives((number: number++, kind: kind, path: path));

    // In the order in which it was done, so that a number says how far a system
    // has come that writes one thing after the other.
    final open = <({int order, void Function() ask})>[
      for (final name in names)
        (
          order: name.order,
          ask: () {
            if (asks(UnsyncedKind.name, name.file.madeAs)) {
              name.applyTo(_forGood);
            }
          },
        ),
      for (final file in files)
        for (final change in file.pending)
          (
            order: change.order,
            ask: () => change.settle(
              file.forGood,
              block,
              (kind) => asks(kind, file.madeAs),
            ),
          ),
    ]..sort((a, b) => a.order.compareTo(b.order));
    for (final change in open) {
      change.ask();
    }
    for (final file in files) {
      if (file.now.length > file.forGood.length &&
          asks(UnsyncedKind.length, file.madeAs)) {
        file.forGood.write(file.now.length, Uint8List(0));
      }
      file.pending.clear();
      file.now = file.forGood.copy();
    }
    _names.removeWhere(names.contains);
  }

  /// The app is killed: all that was written is there, and nothing is open. A
  /// power cut after that can still take away what wasn't synced.
  void kill() => _begin();

  /// Every file that has a name, or could have one after a power cut.
  Set<_File> get _files => {
    ..._now.values,
    ..._forGood.values,
    for (final name in _names) name.file,
  };

  void _begin() {
    for (final file in _files) {
      file.handles = 0;
    }
    _life++;
    _dead = false;
    powerFailsAfter = null;
  }

  /// What a reader finds at [path] now, or null when there is no file.
  Uint8List? contentOf(String path) => _now[path]?.now.bytes(0);

  /// The paths of all files there are now.
  List<String> get paths => _now.keys.toList()..sort();

  @override
  Future<DiskFile> open(String path, {required bool create}) async {
    _reachable(path);
    var file = _now[path];
    if (file == null) {
      if (!create) throw const DiskException(DiskTrouble.missing, code: 2);
      await _step(DiskStep.make, path);
      file = _make(path);
    } else {
      await _step(DiskStep.open, path);
    }
    file.handles++;
    return _LossyHandle(this, file, path, _life);
  }

  @override
  Future<Uint8List?> read(String path) async {
    await _step(DiskStep.read, path);
    return _isAway(path) ? null : contentOf(path);
  }

  @override
  Future<int?> length(String path) async {
    await _step(DiskStep.length, path);
    return _isAway(path) ? null : _now[path]?.now.length;
  }

  @override
  Future<bool> hasFolder(String path) async {
    await _step(DiskStep.list, path);
    return !_isAway(path) && _folders.contains(path);
  }

  @override
  Future<List<DiskEntry>> list(String folder) async {
    await _step(DiskStep.list, folder);
    _reachable(p.join(folder, 'any'));
    return [
      for (final path in _folders)
        if (path != folder && p.dirname(path) == folder)
          (name: p.basename(path), isFolder: true),
      for (final path in _now.keys)
        if (p.dirname(path) == folder)
          (name: p.basename(path), isFolder: false),
    ];
  }

  @override
  Future<bool> claim(String path) async {
    _reachable(path);
    if (_now.containsKey(path) || _folders.contains(path)) return false;
    await _step(DiskStep.make, path);
    if (_now.containsKey(path)) return false;
    _make(path);
    return true;
  }

  @override
  Future<void> rename(String from, String to) async {
    _reachable(from);
    _reachable(to);
    await _step(DiskStep.rename, to);
    final file = _now[from];
    if (file == null) throw const DiskException(DiskTrouble.missing, code: 2);
    if (movesNoOpenFile && (_isOpen(file) || _isOpen(_now[to]))) {
      throw const DiskException(DiskTrouble.heldUp, code: 32);
    }
    _refuseIn(to);
    _name(file, {from: null, to: file});
  }

  @override
  Future<void> delete(String path) async {
    if (_isAway(path) || !_now.containsKey(path)) return;
    await _step(DiskStep.delete, path);
    final file = _now[path];
    if (file == null) return;
    if (movesNoOpenFile && _isOpen(file)) {
      throw const DiskException(DiskTrouble.heldUp, code: 32);
    }
    _refuseIn(path);
    _name(file, {path: null});
  }

  @override
  Future<void> deleteFolder(String path) async {
    if (_isAway(path) || !_folders.contains(path)) return;
    await _step(DiskStep.delete, path);
    if ((await list(path)).isNotEmpty) {
      throw const DiskException(DiskTrouble.other, code: 66);
    }
    _folders.remove(path);
  }

  @override
  Future<void> makeFolder(String path, {required String below}) async {
    if (!p.isWithin(below, path)) {
      throw ArgumentError('The folder is not below the other one.');
    }
    if (_isAway(below) || !_folders.contains(below)) {
      throw const DiskException(DiskTrouble.gone);
    }
    if (_folders.contains(path)) return;
    await _step(DiskStep.makeFolder, path);
    _refuseIn(path);
    _addFolder(path);
  }

  @override
  Future<bool> staysWithin(String folder, String path) async {
    await _step(DiskStep.length, path);
    return !_leadingOut.any((link) => link == path || p.isWithin(link, path));
  }

  @override
  Future<DiskLock?> lock(String path) async {
    await _step(DiskStep.lock, path);
    if (lockedByAnother) return null;
    if (!_now.containsKey(path)) {
      _reachable(path);
      _make(path);
    }
    return const _LossyLock();
  }

  /// Counts the step, lets the test do what it wants with it, and throws when it
  /// fails. What the step does comes after it, but for a write and a cut.
  Future<void> _step(DiskStep step, String path) async {
    final life = _life;
    if (_dead) throw const PowerFailure();
    if (step.changes) {
      if (powerFailsAfter == 0) {
        _dead = true;
        throw const PowerFailure();
      }
      _steps++;
      if (powerFailsAfter case final left?) powerFailsAfter = left - 1;
    }
    for (final refusal in _refusals) {
      if (refusal.step == step && path.endsWith(refusal.ending)) {
        if (--refusal.times == 0) _refusals.remove(refusal);
        await null;
        throw refusal.error;
      }
    }
    await (onStep?.call(step, path) ?? Future<void>.value());
    if (_dead || life != _life) throw const PowerFailure();
  }

  int get _used =>
      _now.values.toSet().fold(0, (sum, file) => sum + file.now.length);

  _File _make(String path) {
    _refuseIn(path);
    final file = _File(path);
    _name(file, {path: file});
    return file;
  }

  void _name(_File file, Map<String, _File?> paths) {
    final name = _Name(_order++, file, paths)..applyTo(_now);
    _names.add(name);
  }

  /// Makes last what was done with the names of [file] before the step [order],
  /// and with it that these names were something else before.
  void _keepNames(_File file, int order) {
    final kept = [
      for (final name in _names)
        if (name.file == file && name.order < order) name,
    ];
    for (final name in kept) {
      name.applyTo(_forGood);
      _names.remove(name);
      for (final older in _names) {
        if (older.order < name.order) {
          older.paths.removeWhere((path, _) => name.paths.containsKey(path));
        }
      }
    }
  }

  bool _isOpen(_File? file) => file != null && file.handles > 0;

  bool _isAway(String path) =>
      _away.any((folder) => path == folder || p.isWithin(folder, path));

  /// Throws when there is no folder in which [path] could be.
  void _reachable(String path) {
    if (_dead) throw const PowerFailure();
    if (_isAway(path) || !_folders.contains(p.dirname(path))) {
      throw const DiskException(DiskTrouble.missing, code: 2);
    }
  }

  void _refuseIn(String path) {
    if (_refused.any((folder) => p.isWithin(folder, path))) {
      throw const DiskException(DiskTrouble.refused, code: 13);
    }
  }

  void _addFolder(String path) {
    if (!_folders.add(path)) return;
    final above = p.dirname(path);
    if (above != path) _addFolder(above);
  }
}

/// A file with its two versions.
final class _File {
  _File(this.madeAs);

  final String madeAs;
  _Content now = _Content();
  final _Content forGood = _Content();
  final List<_Change> pending = [];
  int handles = 0;

  /// How often its drive was unplugged. What was open then is of no use after.
  int unplugged = 0;
}

/// The bytes of a file. What was never written is 0.
final class _Content {
  Uint8List _bytes = Uint8List(0);
  int length = 0;

  Uint8List bytes(int from, [int? to]) =>
      Uint8List.fromList(Uint8List.sublistView(_bytes, from, to ?? length));

  void write(int at, Uint8List bytes) {
    final end = at + bytes.length;
    if (end > _bytes.length) {
      _bytes = Uint8List(math.max(end, _bytes.length * 2))
        ..setRange(0, length, _bytes);
    }
    _bytes.setRange(at, end, bytes);
    length = math.max(length, end);
  }

  void cutTo(int to) {
    if (to >= length) return;
    _bytes.fillRange(to, length, 0);
    length = to;
  }

  _Content copy() => _Content()
    .._bytes = bytes(0)
    ..length = length;
}

/// What was done to a file and isn't there for good.
sealed class _Change {
  _Change(this.order);

  final int order;

  /// Where in that order it was over, or null while it is still being done. Only
  /// a sync that begins after that makes it last.
  int? overAt;

  bool wasOverBefore(int order) => switch (overAt) {
    null => false,
    final at => at < order,
  };

  void applyTo(_Content content);

  /// Puts as much of it into [content] as [asks] says yes to.
  void settle(
    _Content content,
    int block,
    bool Function(UnsyncedKind kind) asks,
  );
}

final class _Write extends _Change {
  _Write(super.order, this.at, this.bytes);

  final int at;
  final Uint8List bytes;

  @override
  void applyTo(_Content content) => content.write(at, bytes);

  @override
  void settle(
    _Content content,
    int block,
    bool Function(UnsyncedKind kind) asks,
  ) {
    var from = 0;
    while (from < bytes.length) {
      // Up to the next border of a block of the disk.
      final to = math.min(bytes.length, from + block - (at + from) % block);
      if (asks(UnsyncedKind.bytes)) {
        content.write(at + from, Uint8List.sublistView(bytes, from, to));
      }
      from = to;
    }
  }
}

final class _Cut extends _Change {
  _Cut(super.order, this.length);

  final int length;

  @override
  void applyTo(_Content content) => content.cutTo(length);

  @override
  void settle(
    _Content content,
    int block,
    bool Function(UnsyncedKind kind) asks,
  ) {
    if (asks(UnsyncedKind.cut)) applyTo(content);
  }
}

/// Names that changed together, because of [file].
final class _Name {
  _Name(this.order, this.file, this.paths);

  final int order;
  final _File file;
  final Map<String, _File?> paths;

  void applyTo(Map<String, _File> names) {
    for (final MapEntry(key: path, value: file) in paths.entries) {
      if (file == null) {
        names.remove(path);
      } else {
        names[path] = file;
      }
    }
  }
}

final class _Refusal {
  _Refusal(this.step, this.ending, this.error);

  final DiskStep step;
  final String ending;
  final DiskException error;
  int times = 1;
}

final class _LossyLock implements DiskLock {
  const _LossyLock();

  @override
  Future<void> letGo() async {}
}

final class _LossyHandle implements DiskFile {
  _LossyHandle(this._disk, this._file, this._path, this._life)
    : _unplugged = _file.unplugged;

  final LossyDisk _disk;
  final _File _file;
  final String _path;
  final int _life;
  final int _unplugged;
  bool _closed = false;

  void _usable() {
    if (_disk._dead || _life != _disk._life) throw const PowerFailure();
    if (_closed) throw const DiskException(DiskTrouble.other);
    if (_unplugged != _file.unplugged) {
      throw const DiskException(DiskTrouble.gone, code: 5);
    }
  }

  @override
  Future<void> write(int at, Uint8List bytes) async {
    _usable();
    final disk = _disk;
    if (disk.powerFailsAfter == 0) return disk._step(DiskStep.write, _path);
    // As much as there is room for, and then the error, as a system does it.
    var fits = bytes.length;
    DiskException? error;
    if (disk.largestFile case final most? when at + fits > most) {
      fits = math.max(0, most - at);
      error = const DiskException(DiskTrouble.tooLarge, code: 27);
    }
    if (disk._capacity case final capacity?) {
      final room = capacity - disk._used + _file.now.length - at;
      if (fits > room) {
        fits = math.max(0, room);
        error = const DiskException(DiskTrouble.noSpace, code: 28);
      }
    }
    _Write? write;
    if (fits > 0) {
      final written = Uint8List.fromList(Uint8List.sublistView(bytes, 0, fits));
      _file.now.write(at, written);
      _file.pending.add(write = _Write(disk._order++, at, written));
    }
    try {
      await disk._step(DiskStep.write, _path);
    } finally {
      write?.overAt = disk._order++;
    }
    if (error != null) throw error;
    _usable();
  }

  @override
  Future<Uint8List> read(int at, int count) async {
    _usable();
    await _disk._step(DiskStep.read, _path);
    _usable();
    final length = _file.now.length;
    return at >= length
        ? Uint8List(0)
        : _file.now.bytes(at, math.min(length, at + count));
  }

  @override
  Future<int> length() async {
    _usable();
    await _disk._step(DiskStep.length, _path);
    return _file.now.length;
  }

  @override
  Future<void> cutTo(int length) async {
    _usable();
    if (_file.now.length <= length) return;
    _Cut? cut;
    if (_disk.powerFailsAfter != 0) {
      _file.pending.add(cut = _Cut(_disk._order++, length));
      cut.applyTo(_file.now);
    }
    try {
      await _disk._step(DiskStep.cut, _path);
    } finally {
      cut?.overAt = _disk._order++;
    }
  }

  @override
  Future<void> sync() async {
    _usable();
    final order = _disk._order++;
    try {
      await _disk._step(DiskStep.sync, _path);
      _usable();
    } on DiskException {
      // The system says once that it lost these writes. From now on it takes
      // them for written.
      _file.pending.removeWhere((change) => change is _Write);
      rethrow;
    }
    for (final change in _file.pending.where((it) => it.wasOverBefore(order))) {
      change.applyTo(_file.forGood);
    }
    _file.pending.removeWhere((change) => change.wasOverBefore(order));
    _disk._keepNames(_file, order);
  }

  @override
  Future<void> close() async {
    if (_closed || _life != _disk._life) return;
    _closed = true;
    _file.handles--;
    await _disk._step(DiskStep.close, _path);
  }
}
