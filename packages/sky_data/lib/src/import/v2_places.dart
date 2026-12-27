import 'package:meta/meta.dart';
import 'package:path/path.dart' as p;
import 'package:sky_core/sky_core.dart';

import '../models/download_file.dart';

/// Where v2 put a file, by [v2PlacesOf], and how sure a place is.
///
/// Whoever has the row of a download needs the [files] only. A search for a
/// file that no row names must be sure whose file it finds: then [titleIsWhole]
/// and [episodeIsWhole] have to hold, and [isShared] must not.
@immutable
final class V2Places {
  const V2Places({
    required this.files,
    required this.titleIsWhole,
    required this.episodeIsWhole,
    required this.isShared,
  });

  /// The places in the order to try, each once. The first is where v2 would put
  /// the file today. Empty only when no folder was given.
  final List<DownloadFile> files;

  /// Whether the title's name is still itself in a file's name: something of it
  /// is left, and all that is missing is punctuation, signs, and Latin letters
  /// with an accent, fewer than a quarter of all its letters. "Amélie" is known
  /// by "Amlie"; "見本 2" is not by "2", nor "Bố già" by "B gi", which is all
  /// that "Bà già" leaves too.
  final bool titleIsWhole;

  /// The same for the episode's name, however many letters are missing: its
  /// number is in the file's name as well. True for a film, whose file has none.
  final bool episodeIsWhole;

  /// Whether another entry of the title's list has the same places, as the dub
  /// and the sub of one episode have, or may have had them: where a number is
  /// only a place in the list (`Episode.numberIsPlace`), it was another entry's
  /// before the list grew.
  final bool isShared;
}

/// Where v2 put the file of [item], or of its entry [episode]: its own rule
/// (`DownloadService.getDownloadPath` and `getDownloadedFile`), over each of
/// [folders], full paths, in their order. It looks at no disk.
///
/// `<folder>/Skystream/<title>/<title>.mp4` for a film, and
/// `<folder>/Skystream/<title>/[Season 2/]S2-E1 <name>.mp4` for an episode.
/// - The entry that v2 saved with a film doesn't count.
/// - A name keeps its ASCII letters, digits, `_`, spaces and dashes. One with
///   none of them is empty, so its file is right in `Skystream`, or is called
///   `S1-E1 .mp4`.
/// - The season has a folder when the title's list has two seasons or more. The
///   other way is tried as well: the list may have grown since, and v2.8 saved
///   an add-on's show without one.
/// - After the four endings v2 knew comes `.mov`, which it saved now and then
///   and never found again.
///
/// v2 used the names as the source wrote them, and some of those wrote `&amp;`,
/// which v3 has made an `&` since. With the names v2 had, give them as [raw].
/// Without, an `&` is tried as an `&amp;` too.
///
/// On iOS give the app's Documents folder as [documents]: a place inside it is
/// kept relative to it ([DownloadFile.at]). [context] is the way paths are
/// written, the platform's unless a test gives another.
V2Places v2PlacesOf(
  MultimediaItem item,
  Episode? episode,
  List<String> folders, {
  ({String title, String? episode})? raw,
  String? documents,
  p.Context? context,
}) {
  final paths = context ?? p.context;
  final listed = item.episodes ?? const <Episode>[];
  final isFilm = item.contentType == MultimediaContentType.movie;
  final entry = isFilm ? null : episode;

  final names = [
    if (raw != null)
      (title: raw.title, episode: raw.episode ?? entry?.name ?? '')
    else ...[
      (title: item.title, episode: entry?.name ?? ''),
      (title: _escaped(item.title), episode: _escaped(entry?.name ?? '')),
    ],
  ];
  final season = entry == null ? null : 'Season ${entry.season}';
  final hasSeasons = {for (final e in listed) e.season}.length > 1;
  final seasonFolders = hasSeasons ? {season, null} : {null, season};

  final files = <DownloadFile>{};
  for (final folder in folders) {
    for (final name in names) {
      final title = _cleaned(name.title);
      final stem = entry == null
          ? title
          : 'S${entry.season}-E${entry.episode} ${_cleaned(name.episode)}';
      for (final seasonFolder in seasonFolders) {
        for (final ending in _endings) {
          final path = paths.joinAll([
            folder,
            'Skystream',
            title,
            ?seasonFolder,
            '$stem$ending',
          ]);
          files.add(
            DownloadFile.at(path, documents: documents, context: paths),
          );
        }
      }
    }
  }
  return V2Places(
    files: List.unmodifiable(files),
    titleIsWhole: _isWhole(item.title) && _keepsLetters(item.title),
    episodeIsWhole: entry == null || _isWhole(entry.name),
    isShared: isFilm
        ? listed.length > 1
        : entry != null && (entry.numberIsPlace || _isShared(entry, listed)),
  );
}

const List<String> _endings = ['.mp4', '.mkv', '.webm', '.avi', '.mov'];

/// [name] as v2 wrote it into a path.
String _cleaned(String name) => name.replaceAll(_dropped, '').trim();
final RegExp _dropped = RegExp(r'[^\w\s-]');

String _escaped(String name) => name.replaceAll('&', '&amp;');

/// Whether [_cleaned] leaves something of [name], and takes nothing that tells
/// it from another one: see [V2Places.episodeIsWhole].
bool _isWhole(String name) =>
    _cleaned(name).isNotEmpty && _harmless.hasMatch(name);

/// Whether fewer than a quarter of [name]'s letters go, or lose an accent that
/// is a character of its own.
bool _keepsLetters(String name) {
  final letters = [for (final match in _letter.allMatches(name)) match[0]!];
  final lost = letters.where((letter) => _cleaned(letter) != letter).length;
  return lost == 0 || lost * 4 < letters.length;
}

final RegExp _letter = RegExp(r'\p{L}\p{M}*', unicode: true);

/// A name of which [_cleaned] keeps every character, or drops only punctuation,
/// signs and Latin letters with an accent, the accent being a character of its
/// own or not. Not a digit of another kind: "8½" and "Rocky Ⅱ" would lose
/// their number.
final RegExp _harmless = RegExp(
  r'^[\w\s\p{P}\p{S}\u00aa\u00ba\u00c0-\u024f\u0300-\u036f\u1e00-\u1eff-]*$',
  unicode: true,
);

/// Whether the file of an entry of [listed] other than [entry] would have its
/// name, whatever the case of the letters: most systems don't tell it apart.
/// [entry] may be a copy, or be gone from the list, so the only one with its
/// season, its number and its file's name is itself unless its dub or its full
/// name differs.
bool _isShared(Episode entry, List<Episode> listed) {
  final name = _cleaned(entry.name).toLowerCase();
  final same = [
    for (final other in listed)
      if (other.season == entry.season &&
          other.episode == entry.episode &&
          _cleaned(other.name).toLowerCase() == name)
        other,
  ];
  return same.length > 1 ||
      same.any(
        (other) =>
            other.dubStatus != entry.dubStatus || other.name != entry.name,
      );
}
