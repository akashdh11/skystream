import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:collection/collection.dart' show ListEquality;
import 'package:path/path.dart' as p;

import '../limits.dart';
import '../plain.dart';
import 'app_brief.dart';
import 'engine_disk.dart';
import 'engine_waits.dart';
import 'journal.dart';
import 'part_place.dart';
import 'part_record.dart';
import 'places.dart';
import 'recipe.dart';
import 'small_file.dart';
import 'stream_parts.dart';
import 'versioned_file.dart';

/// Whose the engine's folder is.
enum FolderHold {
  /// This process has it.
  ours,

  /// Another copy of the app has it. Nothing was changed, and nothing may be.
  inUse,
}

/// What the app leaves for a download before it gives the order, since there may
/// be no engine to hear it: each is an empty file of this name beside the
/// recipe. The next engine carries it out when it starts, also without the app.
///
/// The names are on the disk, so a value is never renamed.
enum LeftOrder {
  /// The person has cancelled it. It counts more than [paused].
  cancelled,

  /// The person has paused it.
  paused,
}

/// A download that the engine's folder knows.
final class KnownDownload {
  const KnownDownload(this.id, {required this.recipe, required this.journal});

  /// The row's id.
  final String id;

  final FileRead<Recipe> recipe;
  final FileRead<Journal> journal;

  /// Where its part lies, on whatever drive, when the recipe can be read. The
  /// journal doesn't matter for that.
  String? get part => switch (recipe) {
    FileFound(:final value) => value.part,
    _ => null,
  };

  @override
  String toString() => 'KnownDownload($id)';
}

/// The engine's own folder: one folder for each download, with its recipe and
/// its journal, and for a stream what its lists have said; the lock, and the number of this installation.
///
/// It lies where no backup copies it. It names every part, wherever that lies,
/// and needs no database for it.
final class EngineFolder {
  EngineFolder(this._disk, this.path);

  final EngineDisk _disk;

  /// The disk that it is on, and that the parts are on.
  EngineDisk get disk => _disk;

  /// Where it is. The folder above has to be there.
  final String path;

  DiskLock? _lock;

  /// Takes the folder for this process, for as long as the engine lives.
  ///
  /// The app can run twice when its own claim fails. The second copy gets
  /// [FolderHold.inUse], and then changes nothing. Two isolates of one process
  /// both get the folder; when one of them lets go, the other may lose it too.
  Future<FolderHold> take() async {
    if (_lock != null) return FolderHold.ours;
    await _disk.makeFolder(path, below: p.dirname(path));
    _lock = await _disk.lock(p.join(path, 'engine.lock'));
    return _lock == null ? FolderHold.inUse : FolderHold.ours;
  }

  /// Gives the folder back.
  Future<void> letGo() async {
    final lock = _lock;
    _lock = null;
    await lock?.letGo();
  }

  /// The name of this installation: [app], the app's id, and a number that was
  /// drawn once. The parts lie in a folder of that name, so the engine knows
  /// its own from those of another app, computer or TV.
  ///
  /// When its file is gone or damaged, the recipes still say it. A new one is
  /// drawn only when there is no recipe either: with it, the old parts would
  /// look like somebody else's.
  Future<String> installation(String app, {math.Random? random}) async {
    if (!_app.hasMatch(app)) throw ArgumentError('Not the id of an app.');
    final file = p.join(path, 'installation');
    final known = _installationIn(await _disk.read(file), app);
    if (known != null) return known;
    var name = [
      for (final download in await all())
        if (download.recipe case FileFound(value: Recipe(:final place))
            when _isInstallation(place.installation, app))
          place.installation,
    ].firstOrNull;
    if (name == null) {
      final source = random ?? math.Random.secure();
      final number = [
        for (var i = 0; i < _digits; i++) source.nextInt(16).toRadixString(16),
      ].join();
      name = '$app-$number';
    }
    await _disk.makeFolder(path, below: p.dirname(path));
    await replaceSmallFile(_disk, file, utf8.encode(name));
    // Two copies that start for the first time at one moment draw two numbers.
    // The one that stands there counts for both.
    return _installationIn(await _disk.read(file), app) ?? name;
  }

  /// All downloads there are, whatever state their files are in. One that can't
  /// be read hides none of the others.
  Future<List<KnownDownload>> all() async {
    final List<DiskEntry> entries;
    try {
      entries = await _disk.list(path);
    } on DiskException catch (error) {
      if (error.trouble == DiskTrouble.missing) return const [];
      rethrow;
    }
    return [
      for (final (:name, :isFolder) in entries)
        if (isFolder && isDownloadId(name)) await _known(name),
    ];
  }

  /// What there is of the download [id].
  Future<KnownDownload> known(String id) => _known(id);

  /// Says that the film of [id] stands under the name that its [journal] names:
  /// its part was renamed before a kill. The film has to be there, whole.
  Future<void> noteInPlace(String id, Journal journal) async {
    _mustHold();
    // A power cut could still take the rename back.
    await makeSmallFileLast(_disk, journal.file!);
    await replaceSmallFile(_disk, _journal(id), journal.done().toBytes());
  }

  /// Changes what the journal of [id] says while nobody has its part open: that
  /// it was paused, for example. [change] never touches which bytes there are.
  ///
  /// Nothing happens to a journal of a newer app. Nor is one begun where another
  /// downloader has left bytes: only with the part itself does it list them.
  Future<void> changeJournal(
    String id,
    Journal Function(Journal journal) change,
  ) async {
    _mustHold();
    final KnownDownload(:recipe, :journal) = await _known(id);
    final Journal old;
    switch (journal) {
      case FileFound(:final value):
        old = value;
      case FileMissing()
          when recipe is FileFound<Recipe> && recipe.value.there == 0:
        old = const Journal();
      case FileMissing() || FileBroken() || FileNewer():
        return;
    }
    final next = change(old).having(old.have);
    if (next == old) return;
    await replaceSmallFile(_disk, _journal(id), next.toBytes());
  }

  /// Writes the recipe of a download, a new one or one that goes on with
  /// another link. Its journal stays. It is there for good when this returns.
  ///
  /// Throws a [StateError] where the one that is there isn't to be written over:
  /// a newer app's, and one with another part, whose bytes the journal lists. A
  /// download that goes elsewhere is given up first.
  Future<void> writeRecipe(Recipe recipe) async {
    _mustHold();
    switch (await _read(_recipe(recipe.id), Recipe.read)) {
      case FileNewer():
        throw StateError('A newer app has written this recipe.');
      case FileFound(:final value)
          when value.id == recipe.id && value.part != recipe.part:
        throw StateError('The journal is of another part.');
      case _:
    }
    await _disk.makeFolder(_folder(recipe.id), below: path);
    await replaceSmallFile(_disk, _recipe(recipe.id), recipe.toBytes());
  }

  /// Writes down where the files of each download lie by now, as [today] says of
  /// a path: iOS gives an app another folder with each update, and brings along
  /// what was in the old one. Whoever reads the recipes before that finds
  /// nothing at their places.
  Future<void> moveBy(String Function(String path) today) async {
    _mustHold();
    for (final KnownDownload(:id, :recipe, :journal) in await all()) {
      if (recipe case FileFound(value: final old)) {
        final now = old.movedBy(today);
        if (now != old) {
          await replaceSmallFile(_disk, _recipe(id), now.toBytes());
        }
      }
      if (journal case FileFound(value: Journal(file: final file?))) {
        await changeJournal(id, (journal) => journal.named(today(file)));
      }
    }
  }

  /// Opens the part of [recipe] with its journal: see [PartRecord.open].
  Future<PartFound> openPart(
    Recipe recipe, {
    bool isNotRenamed = false,
    EngineLimits limits = const EngineLimits(),
  }) async {
    _mustHold();
    await _disk.makeFolder(_folder(recipe.id), below: path);
    return PartRecord.open(
      _disk,
      recipe,
      journalPath: _journal(recipe.id),
      isNotRenamed: isNotRenamed,
      limits: limits,
    );
  }

  /// What the lists of the stream [id] have said, when they were read already.
  Future<FileRead<StreamParts>> streamParts(String id) =>
      _read(_streamParts(id), StreamParts.read);

  /// Keeps what a stream's lists have said. It is there for good when this
  /// returns. The journal says which list its parts are counted by, so an older
  /// journal takes this one for none of its own.
  Future<void> writeStreamParts(String id, StreamParts parts) async {
    _mustHold();
    await _disk.makeFolder(_folder(id), below: path);
    await replaceSmallFile(_disk, _streamParts(id), parts.toBytes());
  }

  /// Keeps the [text] of a playlist that an extension has written itself, for
  /// the link with the mark [link].
  Future<void> writeMadeUpList(
    String id,
    String text, {
    required String link,
  }) async {
    _mustHold();
    await _disk.makeFolder(_folder(id), below: path);
    await replaceSmallFile(
      _disk,
      _madeUpList(id),
      versionedBytes(1, {'link': link, 'text': text}),
    );
  }

  /// The playlist that was kept for [link], or null when there is none.
  Future<String?> madeUpList(String id, {required String link}) async {
    final read = await _read(
      _madeUpList(id),
      (bytes) => readVersioned(
        bytes,
        version: 1,
        read: (plain) {
          final from = PlainReader(plain);
          return (
            link: from.read<String>('link'),
            text: from.read<String>('text'),
          );
        },
      ),
    );
    return switch (read) {
      FileFound(:final value) when value.link == link => value.text,
      _ => null,
    };
  }

  /// Writes down what the film or the show of [id] is called, for whoever shows
  /// it while no app is there. It is there for good when this returns.
  Future<void> writeName(String id, String name) async {
    _mustHold();
    if (await this.name(id) == name) return;
    await _disk.makeFolder(_folder(id), below: path);
    await replaceSmallFile(
      _disk,
      _nameFile(id),
      versionedBytes(1, {'name': name}),
    );
  }

  /// What the film or the show of [id] is called, or null when nobody has said
  /// it. It needs no hold of this folder.
  Future<String?> name(String id) async {
    final read = await _read(
      _nameFile(id),
      (bytes) => readVersioned(
        bytes,
        version: 1,
        read: (plain) => PlainReader(plain).read<String>('name'),
      ),
    );
    return switch (read) {
      FileFound(:final value) => value,
      _ => null,
    };
  }

  /// Leaves [order] for the engine that starts next. Nothing, where nothing is
  /// known of [id]: then there is nothing to load either. It is there for good
  /// when this returns.
  ///
  /// **It takes no hold of this folder,** as [writeBrief] doesn't. An engine that
  /// runs hears the order itself, and then deletes this.
  Future<void> leaveOrder(String id, LeftOrder order) async {
    if (!isDownloadId(id) || !await _disk.hasFolder(_folder(id))) return;
    await replaceSmallFile(_disk, _orderFile(id, order), Uint8List(0));
  }

  /// What was left for [id] that no engine has carried out yet, or null.
  Future<LeftOrder?> leftOrder(String id) async {
    for (final order in LeftOrder.values) {
      if (await _disk.read(_orderFile(id, order)) != null) return order;
    }
    return null;
  }

  /// What was left for [id] doesn't count any more: it was carried out, or the
  /// person wants something else since. It takes no hold either.
  Future<void> takeBackOrders(String id) async {
    if (!isDownloadId(id)) return;
    for (final order in LeftOrder.values) {
      await _disk.delete(_orderFile(id, order));
    }
  }

  /// Opens the list of where the parts of the stream [id] lie: see
  /// [Places.open].
  Future<Places?> openPlaces(String id, {required int count}) {
    _mustHold();
    return Places.open(_disk, p.join(_folder(id), 'places'), count: count);
  }

  /// Deletes the recipe and the journal of [id], and with them its link, its
  /// name and what was left for it. The part isn't touched, so whoever gives a
  /// download up deletes that first: afterwards nobody knows where it is.
  Future<void> forget(String id) async {
    _mustHold();
    // The recipe first. A journal alone starts nothing, but a recipe without
    // its journal would load the film again.
    for (final file in [
      _recipe(id),
      _nameFile(id),
      _streamParts(id),
      _madeUpList(id),
      p.join(_folder(id), 'places'),
      _journal(id),
      // The last ones: a kill before that leaves the next engine to it.
      for (final order in LeftOrder.values.reversed) _orderFile(id, order),
    ]) {
      await _disk.delete(besideSmallFile(file));
      await _disk.delete(file);
    }
    await _disk.deleteFolder(_folder(id));
  }

  /// What the engine before this one has left word of. Nothing, when nobody can
  /// read it.
  Future<EngineWaits> waits() async {
    try {
      return EngineWaits.read(await _disk.read(_waits));
    } on DiskException {
      return const EngineWaits();
    }
  }

  /// Leaves word for the next engine, or takes it away when there is none.
  Future<void> noteWaits(EngineWaits waits) async {
    _mustHold();
    if (waits.isEmpty) return _disk.delete(_waits);
    await replaceSmallFile(_disk, _waits, waits.toBytes());
  }

  /// What the app has left for an engine that runs without it.
  Future<FileRead<AppBrief>> brief() => _read(_brief, AppBrief.read);

  /// Leaves [brief] for each engine that runs without the app. It is there for
  /// good when this returns. When it says the same already, nothing is written.
  ///
  /// Only the app does that, one brief after another. **It takes no hold of this
  /// folder:** the engine has that, in the same process, and would lose it when
  /// the app lets go. What a newer app has left is written over, unlike a
  /// recipe: it says how this app is set, and there is this one now.
  Future<void> writeBrief(AppBrief brief) async {
    final bytes = brief.toBytes();
    Uint8List? old;
    try {
      old = await _disk.read(_brief);
    } on DiskException {
      // It is written anew.
    }
    if (old != null && const ListEquality<int>().equals(old, bytes)) {
      // A kill can have come before the last step of the one who wrote it.
      return makeSmallFileLast(_disk, _brief);
    }
    await _disk.makeFolder(path, below: p.dirname(path));
    await replaceSmallFile(_disk, _brief, bytes);
  }

  /// Writes down that the part of [id] stays in [folder], which films go to: its
  /// drive is out, and the download is given up. Soon nobody else knows where
  /// that was, and a person can choose another folder meanwhile.
  Future<void> noteAway(String id, String folder) async {
    _mustHold();
    await replaceSmallFile(_disk, _awayFile(id), utf8.encode(folder));
  }

  /// The folders with parts that were given up while their drive was out, by the
  /// id of each. It needs no hold of this folder.
  Future<Map<String, String>> away() async {
    final List<DiskEntry> entries;
    try {
      entries = await _disk.list(path);
    } on DiskException catch (error) {
      if (error.trouble == DiskTrouble.missing) return const {};
      rethrow;
    }
    final found = <String, String>{};
    for (final (:name, :isFolder) in entries) {
      if (isFolder || !name.startsWith(_away)) continue;
      final id = name.substring(_away.length);
      if (!isDownloadId(id)) continue;
      final folder = utf8.decode(
        await _disk.read(_awayFile(id)) ?? const [],
        allowMalformed: true,
      );
      if (p.isAbsolute(folder)) found[id] = folder;
    }
    return found;
  }

  /// The part of [id] that [noteAway] told of is gone.
  Future<void> forgetAway(String id) => _disk.delete(_awayFile(id));

  Future<KnownDownload> _known(String id) async => KnownDownload(
    id,
    recipe: switch (await _read(_recipe(id), Recipe.read)) {
      // Another download's recipe, copied here by whatever: not this one's.
      FileFound(:final value) when value.id != id => const FileBroken(),
      final recipe => recipe,
    },
    journal: await _read(_journal(id), Journal.read),
  );

  /// The file at [path], as damaged when the system doesn't give it.
  Future<FileRead<T>> _read<T extends Object>(
    String path,
    FileRead<T> Function(Uint8List? bytes) read,
  ) async {
    try {
      return read(await _disk.read(path));
    } on DiskException {
      return const FileBroken();
    }
  }

  void _mustHold() {
    if (_lock == null) throw StateError('The folder was not taken.');
  }

  String _folder(String id) {
    if (!isDownloadId(id)) throw ArgumentError('Not the id of a download.');
    return p.join(path, id);
  }

  String _recipe(String id) => p.join(_folder(id), 'recipe.json');

  String _journal(String id) => p.join(_folder(id), 'journal.json');

  String _streamParts(String id) => p.join(_folder(id), 'parts.json');

  String _madeUpList(String id) => p.join(_folder(id), 'list.json');

  String _nameFile(String id) => p.join(_folder(id), 'name.json');

  String _orderFile(String id, LeftOrder order) =>
      p.join(_folder(id), order.name);

  /// Beside the folders of the downloads, since that of [id] goes.
  String _awayFile(String id) => p.join(path, '$_away$id');

  String get _waits => p.join(path, 'waits.json');

  String get _brief => p.join(path, 'app.json');

  static const String _away = 'away.';

  static const int _digits = 12;
  static final RegExp _app = RegExp(r'^[A-Za-z0-9][A-Za-z0-9._-]{0,99}$');
  static final RegExp _number = RegExp('^[0-9a-f]{$_digits}\$');

  static bool _isInstallation(String name, String app) =>
      name.startsWith('$app-') &&
      _number.hasMatch(name.substring(app.length + 1));

  /// Whether [a] and [b] are installations of one app, or the same one.
  static bool areOfOneApp(String a, String b) {
    final app = a.length - _digits - 1;
    return app > 0 && _isInstallation(b, a.substring(0, app));
  }

  static String? _installationIn(List<int>? bytes, String app) {
    if (bytes == null) return null;
    final name = utf8.decode(bytes, allowMalformed: true);
    return _isInstallation(name, app) ? name : null;
  }
}
