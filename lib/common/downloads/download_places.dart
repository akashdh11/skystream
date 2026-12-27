/// What a new download is called on the disk, and which folder it goes into
/// (plan 5B, R14).
library;

import 'dart:convert' show utf8;
import 'dart:io';
import 'dart:isolate' show Isolate;

import 'package:flutter/foundation.dart' show immutable, visibleForTesting;
import 'package:flutter/widgets.dart' show StringCharacters;
import 'package:path/path.dart' as p;
import 'package:sky_core/sky_core.dart'
    show DubStatus, Episode, MultimediaContentType, MultimediaItem;
import 'package:sky_data/sky_data.dart'
    show DownloadFile, DownloadKey, DownloadRow, RunInWorker;
import 'package:sky_downloads/sky_downloads.dart' show kFilmEndings;
import 'package:unorm_dart/unorm_dart.dart' as unorm;

/// The folder that every download is below, as v2 called it.
const String kDownloadsFolder = 'Skystream';

/// What a download is called, by its title and its episode alone, before
/// anybody has asked who has that name already.
///
/// The letters are the title's own, in every script. What a system or a memory
/// card refuses is left out, on every system alike, since a card and a stick go
/// from one device to the next: see [safe].
@immutable
final class DownloadName {
  const DownloadName({
    required this.title,
    this.year,
    this.season,
    required this.file,
    this.voice = '',
    this.isShort = false,
  });

  /// The name of the download of [item], or of its entry [episode]. It is
  /// [isShort] on Windows, whose whole paths have 260 characters.
  factory DownloadName.of(
    MultimediaItem item,
    Episode? episode, {
    bool? isShort,
  }) {
    final short = isShort ?? Platform.isWindows;
    final title = safe(item.title, isShort: short);
    final listed = item.episodes ?? const <Episode>[];
    // The one entry that a source gives with a film is no episode.
    final entry =
        item.contentType == MultimediaContentType.movie && listed.length <= 1
        ? null
        : episode;
    if (entry == null) {
      return DownloadName(
        title: title,
        year: item.year,
        file: title,
        isShort: short,
      );
    }
    final hasNumber = entry.season != 0 || entry.episode != 0;
    final name = _cleaned(entry.name);
    return DownloadName(
      title: title,
      year: item.year,
      season: {for (final other in listed) other.season}.length > 1
          ? 'Season ${entry.season}'
          : null,
      file: safe(
        [
          if (hasNumber || name.isEmpty) 'S${entry.season}-E${entry.episode}',
          if (name.isNotEmpty) name,
        ].join(' '),
        isShort: short,
      ),
      voice: listed.any((other) => _isOtherVoice(entry, other))
          ? switch (entry.dubStatus) {
              DubStatus.dubbed => 'Dub',
              DubStatus.subbed => 'Sub',
              DubStatus.none => '',
            }
          : '',
      isShort: short,
    );
  }

  /// The title's folder.
  final String title;

  /// The title's year, which tells two titles of one name apart.
  final int? year;

  /// The folder of the season, or null for a film, and for a title that has one
  /// season only.
  final String? season;

  /// The file, without its ending: that is known when the film arrives.
  final String file;

  /// "Dub" or "Sub" where the title has the episode as both, else ''.
  final String voice;

  /// Whether its names have to be short.
  final bool isShort;

  /// The names to try for the title's folder, one after the other.
  Iterable<String> get folders sync* {
    yield title;
    if (year case final year? when year > 0 && !title.endsWith('($year)')) {
      yield _with(title, '($year)');
    }
    yield* _numbered(title);
  }

  /// The names to try for the file, one after the other.
  Iterable<String> get files sync* {
    final own = voice.isEmpty ? file : _with(file, voice);
    yield own;
    yield* _numbered(own);
  }

  Iterable<String> _numbered(String name) sync* {
    for (var i = 2; i < _mostOfOneName; i++) {
      yield _with(name, '($i)');
    }
  }

  /// [name] and then [mark], which stays whole when the name has to be cut.
  String _with(String name, String mark) =>
      '${safe(name, room: mark.length + 1, isShort: isShort)} $mark';

  /// [name] as a folder's or a file's, without an ending.
  ///
  /// - **Left out:** `\ / : * ? " < > |`, control characters, marks that turn the
  ///   writing direction, which can make an ending look like another one, halves
  ///   of a character, and dots and spaces at either end. Any run of white space
  ///   is one space.
  /// - **One way to write it:** `é` can be one sign or two, and one source has it
  ///   this way and another that way. Here it is always the same.
  /// - **Cut** between two characters, never between a letter and its sign, to
  ///   200 bytes less [room], or on Windows ([isShort]) to 80 characters less
  ///   [room].
  /// - A name that Windows keeps for its devices gets an underscore, and one with
  ///   nothing left is "Video".
  static String safe(String name, {int room = 0, bool isShort = false}) {
    final cleaned = _cleaned(name);
    int sizeOf(String text) => isShort ? text.length : utf8.encode(text).length;
    final most = (isShort ? 80 : 200) - room;
    var safe = cleaned;
    if (sizeOf(cleaned) > most) {
      final kept = StringBuffer();
      var size = 0;
      for (final character in cleaned.characters) {
        size += sizeOf(character);
        if (size > most) break;
        kept.write(character);
      }
      safe = _trimmed(kept.toString());
    }
    if (safe.isEmpty) return 'Video';
    return safe.replaceFirstMapped(_reserved, (match) => '${match[0]}_');
  }

  @override
  bool operator ==(Object other) =>
      other is DownloadName &&
      other.title == title &&
      other.year == year &&
      other.season == season &&
      other.file == file &&
      other.voice == voice &&
      other.isShort == isShort;

  @override
  int get hashCode => Object.hash(title, year, season, file, voice, isShort);

  @override
  String toString() =>
      'DownloadName(${[title, ?season, file, voice].join(' / ')})';
}

/// How many downloads can have one name before this gives up.
const int _mostOfOneName = 1000;

/// Whether [other] is the entry [entry] in another voice.
bool _isOtherVoice(Episode entry, Episode other) =>
    other.season == entry.season &&
    other.episode == entry.episode &&
    other.dubStatus != entry.dubStatus &&
    other.dubStatus != DubStatus.none;

String _cleaned(String name) => _trimmed(
  _inOneForm(
    name
        .replaceAll(_space, ' ')
        .replaceAll(_refused, '')
        .replaceAll(_space, ' '),
  ),
);

/// [text] in the form that Unicode calls C. What has no sign beyond the Latin
/// letters is in it already, and is spared the tables, which take a while to
/// unpack.
String _inOneForm(String text) =>
    text.codeUnits.every((unit) => unit < 0x300) ? text : unorm.nfc(text);

/// What [name], a name or a whole path, is compared by: two names that a disk
/// somewhere takes for one have the same.
///
/// The disks of iPhones, Macs and Android don't tell capital letters from small
/// ones, `ς` from `σ`, or `é` as one sign from `é` as two, and Android's leave
/// out the signs that nobody sees, such as the joiners. That more names are the
/// same here than on any one disk costs nothing but a "(2)". It says nothing of
/// the letters that Dart itself has no small ones for, those of Cherokee among
/// them.
///
/// Not a path to use: a sign can fall apart into others, `／` into `/`.
String foldedName(String name) => name.codeUnits.every((unit) => unit < 0x80)
    ? name.toLowerCase()
    : unorm
          .nfkd(name)
          .replaceAll(_unseen, '')
          // Both, since a letter can have two small ones and only one capital.
          .toUpperCase()
          .toLowerCase()
          .replaceAll('ß', 'ss');

final RegExp _unseen = RegExp(
  r'\p{Default_Ignorable_Code_Point}',
  unicode: true,
);

String _trimmed(String name) => name.replaceAll(_edges, '');

final RegExp _space = RegExp(r'\s+');

/// What no name has: what FAT and Windows refuse, control characters, the marks
/// of the writing direction (but not the two joiners, which Hindi, Persian and
/// emoji need), and lone halves of a character.
final RegExp _refused = RegExp(
  r'[\\/:*?"<>|\u{0}-\u{1F}\u{7F}-\u{9F}\u{61C}\u{200E}\u{200F}'
  r'\u{202A}-\u{202E}\u{2066}-\u{2069}\u{D800}-\u{DFFF}]',
  unicode: true,
);

final RegExp _edges = RegExp(r'^[. ]+|[. ]+$');

/// What Windows keeps for its devices, also with something behind a dot.
final RegExp _reserved = RegExp(
  r'^(?:con|prn|aux|nul|conin\$|conout\$|(?:com|lpt)[1-9¹²³]) *(?=\.|$)',
  caseSensitive: false,
);

/// The place of a download that is there already.
typedef TakenPlace = ({
  /// Its full path. One that isn't finished has no ending yet.
  String path,

  /// Whether it is of the same title.
  bool isOwn,
});

/// Finds the place for [name] in [folder], a full path, beside the downloads of
/// [taken], the newest first. The answer is a full path without an ending, or
/// null when there is no free name, as in a folder where nothing may be looked
/// at.
///
/// - **The title's folder** is the one its downloads are in, if no other title
///   has one there. Else it is the first of [DownloadName.folders] that no other
///   title has a download in. What lies there without a download, as after a
///   new installation, is in nobody's way.
/// - **The file** has the first of [DownloadName.files] that is free, whatever
///   the ending and however its letters are written ([foldedName]): no download
///   has it, and by [isFree] nothing is there. Each path is asked for by itself, since Android leaves
///   other apps' files out of a folder's list.
String? downloadPlaceFor(
  DownloadName name, {
  required String folder,
  required List<TakenPlace> taken,
  bool Function(String path) isFree = isPathFree,
  p.Context? context,
}) {
  final paths = context ?? p.context;
  final top = paths.join(folder, kDownloadsFolder);
  final depth = paths.split(paths.normalize(top)).length;
  // The title's folder of each download below [top], and those of other titles.
  final own = <String>[];
  final others = <String>{};
  final names = <String>{};
  for (final (:path, :isOwn) in taken) {
    names.add(foldedName(paths.normalize(path)));
    if (!paths.isWithin(top.toLowerCase(), path.toLowerCase())) continue;
    final parts = paths.split(paths.normalize(path)).skip(depth);
    // A file of v2's whose title had no letter that v2 kept is right in [top].
    if (parts.length < 2) continue;
    isOwn ? own.add(parts.first) : others.add(foldedName(parts.first));
  }
  final title =
      own.where((it) => !others.contains(foldedName(it))).firstOrNull ??
      name.folders.where((it) => !others.contains(foldedName(it))).firstOrNull;
  if (title == null) return null;

  bool hasDownload(String path) {
    final folded = foldedName(path);
    return names.contains(folded) ||
        kFilmEndings.any((ending) => names.contains('$folded$ending'));
  }

  var refused = 0;
  for (final file in name.files) {
    final path = paths.joinAll([top, title, ?name.season, file]);
    if (hasDownload(path)) continue;
    if (isFree(path) && kFilmEndings.every((it) => isFree('$path$it'))) {
      return path;
    }
    if (++refused == _mostRefused) return null;
  }
  return null;
}

/// How many names the disk may refuse: where every one is "not allowed", the
/// next won't be allowed either.
const int _mostRefused = 50;

/// Whether certainly nothing is at [path]. "Not allowed" isn't certain: another
/// app's file says that on Android.
bool isPathFree(String path) {
  try {
    File(path).lengthSync();
    return false;
  } on PathNotFoundException {
    return true;
  } on FileSystemException {
    return false;
  }
}

/// Gives each new download a place of its own.
class DownloadPlaces {
  DownloadPlaces({
    this.limit = const Duration(seconds: 3),
    @visibleForTesting this._runInWorker = Isolate.run,
    @visibleForTesting this._isFree = isPathFree,
  });

  /// How long the disk may say nothing.
  final Duration limit;

  final RunInWorker _runInWorker;

  /// Runs in the worker, so it is a top-level or static function.
  final bool Function(String path) _isFree;

  Future<void> _last = Future.value();

  /// Finds the place in [folder] for the download [key] of [item], or of its
  /// entry [episode], and gives it to [use], which writes the download's row. The
  /// next download waits until that is done, so that two that begin at once don't
  /// get one name.
  ///
  /// [rows] are all downloads there are, read when it is this one's turn, and
  /// [pathOf] says the full path of a file of theirs today.
  ///
  /// The place is a full path without an ending. It is null when none was found
  /// within [limit]: the folder can't be looked at, or its drive hangs.
  Future<T> choose<T>({
    required MultimediaItem item,
    Episode? episode,
    required DownloadKey key,
    required String folder,
    required Future<List<DownloadRow>> Function() rows,
    required String? Function(DownloadFile file) pathOf,
    required Future<T> Function(String? place) use,
  }) {
    final chosen = _last.then((_) async {
      final taken = [
        for (final row in await rows())
          if (row.file case final file?)
            if (pathOf(file) case final path?)
              (path: path, isOwn: _isOf(row, key, item)),
      ];
      return use(await _find(item, episode, folder, taken));
    });
    _last = chosen.then((_) {}, onError: (_) {});
    return chosen;
  }

  /// The name is made in the worker too: that of a Hindi title needs tables that
  /// a slow device unpacks for longer than a frame.
  Future<String?> _find(
    MultimediaItem item,
    Episode? episode,
    String folder,
    List<TakenPlace> taken,
  ) {
    final isFree = _isFree;
    return _runInWorker(
      () => downloadPlaceFor(
        DownloadName.of(item, episode),
        folder: folder,
        taken: taken,
        isFree: isFree,
      ),
    ).timeout(limit, onTimeout: () => null);
  }

  /// Whether [row] is a download of the title of [key]. One from before schema 4
  /// has no key, and is known by its address.
  static bool _isOf(DownloadRow row, DownloadKey key, MultimediaItem item) =>
      switch (row.key) {
        final own? => own.title == key.title,
        null => row.titleUrl.isNotEmpty && row.titleUrl == item.url,
      };
}
