/// The files inside a torrent that can be played.
library;

import 'package:collection/collection.dart' show IterableExtension;
import 'package:sky_core/sky_core.dart';

import '../../../core/models/torrent_status.dart'
    show TorrentEntry, TorrentStatus, torrentEntriesOf;
import 'subtitle_archive.dart' show episodeTagOf;

/// One playable file inside the active torrent.
class TorrentFile {
  const TorrentFile({
    required this.index,
    required this.name,
    this.sizeBytes,
    this.folder = '',
  });

  TorrentFile.of(TorrentEntry video)
    : this(
        index: video.index,
        name: video.path.split(_slash).last,
        sizeBytes: video.sizeBytes,
        folder: (video.path.split(_slash)..removeLast()).join('/'),
      );

  static final RegExp _slash = RegExp(r'[/\\]');

  /// The server's own file id, which is what
  /// `getStreamUrlForFileIndex` takes — deliberately not this entry's position
  /// in the list, because the two diverge as soon as anything is filtered out.
  final int index;

  /// Leaf name. The full path is the release folder repeated on every row,
  /// which pushes the part that actually distinguishes them off screen.
  final String name;

  final int? sizeBytes;

  /// The folders it lies in, one in the other, with `/` between them.
  final String folder;
}

/// Reads the playable files out of a torrent status, largest first is *not*
/// applied: the server's order is the torrent's order, which for a season pack
/// is episode order, and re-sorting it would be actively unhelpful.
List<TorrentFile> torrentFilesOf(TorrentStatus? status) => [
  for (final file in torrentEntriesOf(status?.data['file_stats']))
    if (file.isVideo) TorrentFile.of(file),
];

/// The one of [files] that is to play without a question: the only one there is,
/// the one whose name says it is [episode], or, without an episode, a film among
/// its trailers. Null where a person has to say.
///
/// A sample counts for nothing beside a real one.
TorrentFile? fileToPlay(List<TorrentFile> files, {Episode? episode}) {
  final real = [
    for (final file in files)
      if (!_isSample(file)) file,
  ];
  // Of an episode that is there in two sizes, the larger one.
  final bySize = (real.isEmpty ? [...files] : real)
    ..sort((a, b) => (b.sizeBytes ?? 0).compareTo(a.sizeBytes ?? 0));
  switch (bySize) {
    case [final only]:
      return only;
    case _ when episode != null:
      return bySize.firstWhereOrNull(
        (file) => _isEpisode(_numbersOf(file), episode, unsaid: 1),
      );
    case [final film, TorrentFile(:final sizeBytes?), ...]
        when (film.sizeBytes ?? 0) > _filmOverExtras * sizeBytes:
      return film;
    case _:
      return null;
  }
}

/// The one of [episodes] that [file] is, by its name. Null where the name says
/// none of them.
///
/// [season] is the one that a name without a season is taken to mean.
Episode? episodeOfFile(
  TorrentFile file,
  Iterable<Episode> episodes, {
  required int season,
}) {
  final named = _numbersOf(file);
  return episodes.firstWhereOrNull(
    (episode) => _isEpisode(named, episode, unsaid: season),
  );
}

/// Whether [a] and [b] are one film in two sizes, by their names: what stands
/// before the first word on the picture is the same in both, and what follows
/// doesn't say that one of them only comes with the film.
bool isSameFilm(TorrentFile a, TorrentFile b) {
  final film = _filmName(a);
  return film.isNotEmpty &&
      film == _filmName(b) &&
      !_comesWithFilm(a) &&
      !_comesWithFilm(b);
}

bool _comesWithFilm(TorrentFile file) =>
    _isInExtras(file) ||
    _extra.hasMatch(_onThePicture.stringMatch(file.name.toLowerCase()) ?? '');

String _filmName(TorrentFile file) => file.name
    .toLowerCase()
    .replaceFirst(_ending, '')
    .replaceFirst(_onThePicture, '')
    .replaceAll(_noLetter, '');

final RegExp _ending = RegExp(r'\.[a-z0-9]{2,4}$');
final RegExp _anyEnding = RegExp(r'\.[a-z0-9]{2,4}$', caseSensitive: false);

final RegExp _onThePicture = RegExp(
  r'[^a-z0-9](\d{3,4}[pi]|[48]k|[fu]?hd|sd|hdr|web|blu-?ray|b[dr]rip|dvd|remux'
  r'|[xh]\.?26[45]|hevc|avc|av1)([^a-z].*|rip.*|dl.*|$)',
);

final RegExp _noLetter = RegExp(r'[\s._\-()\[\]]+');

/// The number of the file that the torrent server gives at [address], or null when
/// it says none.
int? torrentFileAt(String address) =>
    int.tryParse(Uri.tryParse(address)?.queryParameters['index'] ?? '');

/// How much larger a film is than what comes with it. Two films of one torrent
/// are nearer to each other than that.
const int _filmOverExtras = 5;

final RegExp _sample = RegExp(
  r'(^|[^a-z])sample([^a-z]|$)',
  caseSensitive: false,
);

bool _isSample(TorrentFile file) =>
    _sample.hasMatch(file.name) ||
    _sample.hasMatch(file.folder.split('/').last);

/// What comes with a title and isn't it, as releases call it.
const String _extras =
    r'(?:extras?|featurettes?|bonus(?:[ ._-](?:features?|dis[ck]s?|materials?))?'
    r'|special[ ._-]features?|making[ ._-]of|behind[ ._-]the[ ._-]scenes'
    r'|(?:deleted|extended|cut)[ ._-]scenes?|inside[ ._-]the[ ._-]episodes?'
    r'|interviews?|trailers?|teasers?|promos?|gag[ ._-]reels?|bloopers?'
    r'|outtakes?|nc[ ._-]?(?:op|ed)s?|creditless)';

final RegExp _extra = RegExp(
  '(?:^|[^a-z])$_extras(?![a-z])',
  caseSensitive: false,
);

/// A folder of them: `Extras`, `Season 2 Featurettes`.
final RegExp _extrasFolder = RegExp(
  '^(?:(?:s|season)?[ ._-]*\\d+[ ._-]+)?$_extras\$',
  caseSensitive: false,
);

/// An extra whose name has a number: an episode's, or one of its own. An episode
/// can be called "The Interview", so what may be a title as well counts only
/// where it is all that follows the number.
final RegExp _numberedExtra = RegExp(
  r'\d(?:v\d|[pi])?[ ._\-\[\]()]+(?:making[ ._-]of(?![a-z])'
  '|$_extras(?=[ ._\\-\\[\\]()]*(?:\\d|\$)))'
  r'|[ ._\-\[(](?:featurettes?|behind[ ._-]the[ ._-]scenes'
  r'|deleted[ ._-]scenes?|inside[ ._-]the[ ._-]episodes?|gag[ ._-]reels?'
  r'|bloopers?|nc(?:op|ed)|creditless)(?![a-z])',
  caseSensitive: false,
);

/// Whether [file] lies in a folder of extras. The outermost is the torrent's own
/// name, which can be a title's.
bool _isInExtras(TorrentFile file) =>
    file.folder.split('/').skip(1).any(_extrasFolder.hasMatch);

/// Whether a file with the numbers [named] is [episode]. A file that doesn't say
/// its season is of the season [unsaid].
///
/// Where the source numbers its seasons straight through
/// ([Episode.seasonStart]), a file that names a season begins at 1 in it all the
/// same, and one that names none is numbered as the source is.
bool _isEpisode(
  ({int? season, int episode})? named,
  Episode episode, {
  required int unsaid,
}) {
  if (named == null || !episode.hasNumber) return false;
  final start = episode.seasonStart ?? 1;
  return switch (named.season) {
    null =>
      named.episode == episode.episode &&
          (start > 1 || episode.season == unsaid || episode.season == 0),
    final season =>
      season == episode.season &&
          named.episode == episode.episode - (start > 1 ? start - 1 : 0),
  };
}

/// What [file] is by its name, with the season of its folder where only that
/// says it: `Season 2/E05.mkv`. Null for one that only comes with an episode,
/// whatever number it has: it would be told as watched in the episode's place.
({int? season, int episode})? _numbersOf(TorrentFile file) {
  if (_isInExtras(file) ||
      _numberedExtra.hasMatch(file.name.replaceFirst(_anyEnding, ''))) {
    return null;
  }
  final named = episodeTagOf(file.name);
  if (named?.season != null) return named;
  final number =
      named?.episode ??
      int.tryParse(_dashedNumber.firstMatch(file.name)?[1] ?? '');
  if (number == null) return null;
  // A file is of one season, whatever number follows it.
  final season = _seasonName.firstMatch(file.name)?[1];
  return (
    season: season == null ? _seasonOf(file.folder) : int.parse(season),
    episode: number,
  );
}

/// The season that the innermost of the folders at [path] that names just one is
/// for, or null.
int? _seasonOf(String path) {
  for (final folder in path.split('/').reversed) {
    final named = _seasonName.allMatches(folder);
    if (named.any((match) => match[2] != null)) continue;
    final seasons = {for (final match in named) int.parse(match[1]!)};
    if (seasons.length == 1) return seasons.single;
  }
  return null;
}

/// `[Group] Show - 07 [1080p].mkv`, as anime is named. Not the `12.5` of a recap
/// between two episodes.
final RegExp _dashedNumber = RegExp(
  r' - (\d{1,4})(?:v\d)?(?!\.\d(?!\d))(?=[ ._\[(]|$)',
  caseSensitive: false,
);

/// `Season 2`, `S02`, `Show.S02.1080p`. The second group is there where it goes
/// up to another one: `S01-S03`, `Seasons 1 to 3`.
final RegExp _seasonName = RegExp(
  r'(?:^|[^a-z0-9])(?:s|seasons?[ ._-]*)(\d{1,2})(?!\d)'
  r'([ ._]*(?:-|to)[ ._]*(?:s|seasons?[ ._]*)?\d{1,2}(?!\d))?',
  caseSensitive: false,
);
