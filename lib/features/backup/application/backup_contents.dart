import 'dart:convert' show jsonDecode, jsonEncode, utf8;
import 'dart:typed_data' show BytesBuilder, Uint8List;

import 'package:flutter/foundation.dart' show immutable;
import 'package:sky_core/sky_core.dart' show ExtensionSystem;
import 'package:sky_data/sky_data.dart';

/// The parts that a person can leave out as they restore a backup.
enum BackupPart {
  /// What was watched and how far, and what was searched for.
  history({
    PortableKind.title,
    PortableKind.episode,
    PortableKind.watched,
    PortableKind.search,
  }),

  /// The bookmarks and the collections.
  bookmarks({
    PortableKind.bookmark,
    PortableKind.collection,
    PortableKind.collectionTitle,
  }),

  /// Where extensions come from, which are installed, and what they keep.
  extensions({
    PortableKind.repository,
    PortableKind.extension,
    PortableKind.extensionData,
  }),

  /// The settings.
  settings({PortableKind.setting}),

  /// The sign-ins, passwords and keys.
  accounts({PortableKind.secret});

  const BackupPart(this.kinds);

  /// The kinds of records that it holds.
  final Set<PortableKind> kinds;

  /// Whether some of it belongs to one profile or another, so that the profiles
  /// have to come along.
  bool get isOfProfiles => this != extensions;

  /// The kinds of all of [parts], with the profiles where one needs them.
  static Set<PortableKind> kindsOf(Set<BackupPart> parts) => {
    if (parts.any((part) => part.isOfProfiles)) PortableKind.profile,
    for (final part in parts) ...part.kinds,
  };
}

/// The most records that a backup may have. A file from somewhere else can hold
/// millions in a few megabytes, which would fill a TV's memory once they are
/// read; ten years of watching every day are a few ten thousand.
const int kBackupMostRecords = 500000;

/// How much there is of the things that the page counts.
@immutable
final class BackupCounts {
  /// Counts nothing, unless it is told.
  const BackupCounts({
    this.titles = 0,
    this.episodes = 0,
    this.bookmarks = 0,
    this.repositories = 0,
    this.extensions = 0,
  });

  /// The titles in the history.
  final int titles;

  /// The episodes with a place or a mark.
  final int episodes;

  /// The titles that are bookmarked.
  final int bookmarks;

  /// The places that extensions come from, without Stremio's add-ons.
  final int repositories;

  /// The extensions that are installed, Stremio's add-ons among them.
  final int extensions;

  /// Both together.
  BackupCounts operator +(BackupCounts other) => BackupCounts(
    titles: titles + other.titles,
    episodes: episodes + other.episodes,
    bookmarks: bookmarks + other.bookmarks,
    repositories: repositories + other.repositories,
    extensions: extensions + other.extensions,
  );
}

/// What stands in a backup, once it is open.
@immutable
final class BackupContents {
  /// Everything about it.
  const BackupContents({
    required this.about,
    required this.isSealed,
    required this.profiles,
    required this.parts,
    required this._shared,
    required this._ofProfile,
    required this.unknown,
    required this.isShort,
    required this._lines,
  });

  /// Opens the file with [bytes], or fails with a [BackupFileException]. It is
  /// for an isolate: a password takes a while on purpose.
  factory BackupContents.open(Uint8List bytes, {String? password}) {
    final file = BackupFile.parse(bytes);
    return _Reader(file.open(password: password))
        .read(BackupAbout.fromJson(file.about), isSealed: file.isSealed);
  }

  /// What the file says of itself.
  final BackupAbout about;

  /// Whether a password was needed.
  final bool isSealed;

  /// The profiles in it, by their places.
  final List<Profile> profiles;

  /// The parts that it has anything of.
  final Set<BackupPart> parts;

  final BackupCounts _shared;
  final Map<String, BackupCounts> _ofProfile;

  /// How many records this app can't read: a newer one wrote them, or they are
  /// damaged.
  final int unknown;

  /// Whether a sign-in or a key was missing as it was made.
  final bool isShort;

  /// Whether all of it is here to be read. Else what is missing would count as
  /// deleted, so it may only be added to what a device has.
  bool get isWhole => unknown == 0 && !isShort;

  /// The records, one on each line, without those that came twice.
  final Uint8List _lines;

  /// How much there is with the profiles in [ids].
  BackupCounts countsWith(Set<String> ids) =>
      [for (final id in ids) ?_ofProfile[id]]
          .fold(_shared, (sum, counts) => sum + counts);

  /// The records, some at a time.
  Stream<List<PortableRecord>> records() => isSealed
      ? backupRecordsIn(_lines)
      : backupRecordsIn(_lines)
            .map((some) => [for (final record in some) ?_openPartOf(record)]);
}

/// [record] as far as a file without a password may hold it, or null when it
/// never does. One that holds more was written by somebody else than this app: to
/// put their own PIN, sign-in or address in the place of the person's.
PortableRecord? _openPartOf(PortableRecord record) {
  const scope = PortableScope.openFile;
  final isHeld =
      scope.holds(record.kind) &&
      (record.kind != PortableKind.setting ||
          const {
            SettingTravel.everywhere,
            SettingTravel.files,
          }.contains(settingHomeOf(record.key).travel));
  return isHeld
      ? record.at(record.changedAtMs, bodyFor(scope, record.body!))
      : null;
}

/// What a backup says of itself, which can be read without its password.
@immutable
final class BackupAbout {
  /// Made at [madeAt] on a device with the system [system], by the version
  /// [version] of the app.
  const BackupAbout({
    this.madeAt,
    this.system,
    this.version,
    this.isShort = false,
  });

  /// What stands in a file's [json]. It may come from anybody, so what makes no
  /// sense is left out.
  factory BackupAbout.fromJson(Map<String, Object?> json) => BackupAbout(
    madeAt: switch (json[_madeAt]) {
      final String at => DateTime.tryParse(at)?.toLocal(),
      _ => null,
    },
    system: switch (json[_system]) {
      final String name => BackupSystem.values.asNameMap()[name],
      _ => null,
    },
    version: switch (json[_version]) {
      final String version when _versions.hasMatch(version) => version,
      _ => null,
    },
    isShort: json[_isShort] == true,
  );

  static const String _madeAt = 'madeAt';
  static const String _system = 'system';
  static const String _version = 'version';
  static const String _isShort = 'isShort';
  static final RegExp _versions = RegExp(r'^[0-9A-Za-z.+ -]{1,40}$');

  /// When it was made, by the clock of here.
  final DateTime? madeAt;

  /// Where.
  final BackupSystem? system;

  /// By which version of the app.
  final String? version;

  /// Whether a sign-in or a key couldn't be read then.
  final bool isShort;

  /// It as it stands in a file: nothing that tells who somebody is.
  Map<String, Object?> toJson() => {
    _madeAt: ?madeAt?.toUtc().toIso8601String(),
    _system: ?system?.name,
    _version: ?version,
    if (isShort) _isShort: true,
  };
}

/// The systems that the app runs on. The names stand in files.
enum BackupSystem {
  android('Android'),
  androidTv('Android TV'),
  ios('iOS'),
  macos('macOS'),
  windows('Windows'),
  linux('Linux');

  const BackupSystem(this.label);

  /// What it is called, which is the same in every language.
  final String label;
}

/// [record] as a line of a backup.
List<int> backupLineOf(PortableRecord record) =>
    utf8.encode('${jsonEncode(record.toJson())}\n');

/// The records on the [lines] that [backupLineOf] has written, some at a time.
/// They are read where the app draws: so they are few, and it can draw between
/// them.
Stream<List<PortableRecord>> backupRecordsIn(Uint8List lines) async* {
  const most = 200;
  var some = <PortableRecord>[];
  for (final (from, to) in _linesIn(lines)) {
    final record = _recordIn(lines, from, to);
    if (record == null) continue;
    some.add(record);
    if (some.length < most) continue;
    yield some;
    some = [];
    await Future<void>.delayed(Duration.zero);
  }
  if (some.isNotEmpty) yield some;
}

/// Those of the [lines] whose records are of one of [profiles], or of nobody.
Uint8List backupLinesOf(Uint8List lines, Set<String> profiles) {
  final kept = BytesBuilder(copy: false);
  for (final (from, to) in _linesIn(lines)) {
    final record = _recordIn(lines, from, to);
    if (record == null) continue;
    final whose = ownerOf(record);
    if (whose != null && !profiles.contains(whose)) continue;
    kept
      ..add(Uint8List.sublistView(lines, from, to))
      ..addByte(_newline);
  }
  return kept.takeBytes();
}

/// The id of the profile that [record] is of, or null when it is nobody's: what
/// a profile is called and looks like is its own too.
String? ownerOf(PortableRecord record) =>
    record.kind == PortableKind.profile ? record.key : record.profile;

const int _newline = 0x0A;

/// Where the lines in [text] begin and end.
Iterable<(int, int)> _linesIn(Uint8List text) sync* {
  var from = 0;
  while (from < text.length) {
    var to = text.indexOf(_newline, from);
    if (to < 0) to = text.length;
    if (to > from) yield (from, to);
    from = to + 1;
  }
}

/// The record that stands in [text] between [from] and [to], or null when this
/// app can't read it.
PortableRecord? _recordIn(Uint8List text, int from, int to) {
  try {
    return PortableRecord.fromJson(
      jsonDecode(utf8.decode(Uint8List.sublistView(text, from, to))),
    );
  } on FormatException {
    return null;
  }
}

/// Reads what stands in a backup's body.
final class _Reader {
  _Reader(this._body);

  final Uint8List _body;

  /// Where the last record of each thing stands: one that changed as the backup
  /// was made is in it twice.
  final Map<(PortableKind, String?, String), (int, int)> _places = {};
  final Map<String, Profile> _profiles = {};
  final Set<BackupPart> _parts = {};

  final Map<String?, Set<String>> _titles = {};
  final Map<String?, Set<String>> _episodes = {};
  final Map<String?, Set<String>> _bookmarks = {};
  final Set<String> _repositories = {};
  final Set<String> _extensions = {};

  BackupContents read(BackupAbout about, {required bool isSealed}) {
    // Before any of them is read, which is what takes the memory and the time.
    var count = 0;
    for (final byte in _body) {
      if (byte == _newline) count++;
    }
    if (count > kBackupMostRecords) {
      throw const BackupFileException(BackupFault.tooLarge);
    }
    var unknown = 0;
    for (final (from, to) in _linesIn(_body)) {
      final record = _recordIn(_body, from, to);
      if (record == null) {
        unknown++;
      } else if (record.isDeleted) {
        continue;
      } else if (record.isLeftOut) {
        // It is in no list, and goes along for the restore.
        _places[record.id] = (from, to);
      } else if (!isSealed && _openPartOf(record) == null) {
        unknown++;
      } else {
        _places[record.id] = (from, to);
        _take(record, record.body!);
      }
    }
    if (_places.isEmpty) {
      throw const BackupFileException(BackupFault.damaged);
    }
    for (final (_, whose, _) in _places.keys) {
      // Its own record can't be read, or is missing.
      if (whose != null) {
        _profiles[whose] ??= Profile(
          id: whose,
          position: Profile.most,
          hasPin: false,
        );
      }
    }
    final lines = BytesBuilder(copy: false);
    for (final (from, to) in _places.values) {
      lines
        ..add(Uint8List.sublistView(_body, from, to))
        ..addByte(_newline);
    }
    return BackupContents(
      about: about,
      isSealed: isSealed,
      profiles: _profiles.values.toList()
        ..sort((a, b) {
          final order = a.position.compareTo(b.position);
          return order == 0 ? a.id.compareTo(b.id) : order;
        }),
      parts: _parts,
      shared: BackupCounts(
        repositories: _repositories.length,
        extensions: _extensions.length,
      ),
      ofProfile: {
        for (final id in _profiles.keys)
          id: BackupCounts(
            titles: _titles[id]?.length ?? 0,
            episodes: _episodes[id]?.length ?? 0,
            bookmarks: _bookmarks[id]?.length ?? 0,
          ),
      },
      unknown: unknown,
      isShort: about.isShort,
      lines: lines.takeBytes(),
    );
  }

  void _take(PortableRecord record, Map<String, Object?> body) {
    final PortableRecord(:kind, key: name, :profile) = record;
    for (final part in BackupPart.values) {
      if (part.kinds.contains(kind)) _parts.add(part);
    }
    void count(Map<String?, Set<String>> all) =>
        (all[profile] ??= {}).add(name);
    void countIf(bool isOne, Set<String> all) =>
        isOne ? all.add(name) : all.remove(name);
    switch (kind) {
      case PortableKind.profile:
        _profiles[name] = _profileOf(name, body);
      case PortableKind.title:
        count(_titles);
      case PortableKind.episode || PortableKind.watched:
        count(_episodes);
      case PortableKind.bookmark:
        count(_bookmarks);
      case PortableKind.repository:
        // One that was removed says so, and has no name.
        final isThere = body[PortableFields.name] is String;
        final isAddon =
            body[PortableFields.system] == ExtensionSystem.stremio.name;
        countIf(isThere && !isAddon, _repositories);
        countIf(isThere && isAddon, _extensions);
      case PortableKind.extension:
        countIf(body[PortableFields.isInstalled] == true, _extensions);
      case PortableKind.collection ||
          PortableKind.collectionTitle ||
          PortableKind.search ||
          PortableKind.setting ||
          PortableKind.extensionData ||
          PortableKind.secret ||
          // No file has one.
          PortableKind.undone:
        break;
    }
  }

  static Profile _profileOf(String id, Map<String, Object?> body) => Profile(
    id: id,
    position: switch (body[PortableFields.position]) {
      final int position => position,
      _ => Profile.most,
    },
    name: switch (body[PortableFields.name]) {
      final String name when Profile.isName(name.trim()) => name.trim(),
      _ => null,
    },
    picture: switch (body[PortableFields.picture]) {
      final String picture => picture,
      _ => null,
    },
    hasPin: body[PortableFields.lock] != null,
  );
}
