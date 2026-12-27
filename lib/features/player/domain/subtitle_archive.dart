/// Which file of a downloaded subtitle archive to show.
///
/// Providers hand whole seasons over as one zip - SubDL does for most shows,
/// SubSource for many - and the app used to take the first subtitle file in
/// it. That was episode one at best. For Breaking Bad's first season on SubDL
/// it was a 296-byte note from the uploader ("00 ... YOU CAN DELETE THIS"),
/// which reads as no subtitles at all; for another upload of the same season
/// it was episode six, over episode one.
///
/// So the archive is read the way a viewer would pick from it: subtitle files
/// only, the episode asked for when there is one, the language asked for, and
/// never a file too small to be a subtitle while a real one is there.
library;

/// A file in an archive: its path inside it and its size in bytes.
typedef ArchiveEntry = ({String name, int size});

/// The extensions worth taking out of an archive: the formats SkyStream reads,
/// SubStation Alpha's older one included.
const Set<String> _kSubtitleExtensions = {'srt', 'vtt', 'ass', 'ssa'};

/// Those that a file timed in frames may have. A note is a .txt too, and the
/// pictures of a VobSub are a .sub.
const Set<String> _kFramesExtensions = {'sub', 'txt'};

/// Smaller than this is a note, not a subtitle: a real subtitle file runs to
/// kilobytes even for a short episode.
const int _kNoteBytes = 1024;

/// An archive has subtitles, all of them for other episodes.
final class EpisodeNotInArchive implements Exception {
  const EpisodeNotInArchive();

  @override
  String toString() => 'EpisodeNotInArchive';
}

/// The entry of [entries] to show, or null when none will do.
///
/// With an [episode], a file naming it is taken over the rest, however small it
/// is, and a pack whose files name other episodes but not this one throws an
/// [EpisodeNotInArchive] rather than give the wrong episode. With a [language] -
/// a code or a name - a file carrying it is preferred where the pack has
/// several. Of what is left, the largest wins: a full track over a forced one.
///
/// Where none has the name of a subtitle, or only a note or other episodes do, a
/// .sub or a .txt will do whose text is timed in frames, as [isInFrames] says
/// when it is asked for its name.
String? pickSubtitleEntry(
  List<ArchiveEntry> entries, {
  bool Function(String name)? isInFrames,
  int? season,
  int? episode,
  String? language,
}) {
  _Pick bestOf(Set<String> extensions, {bool Function(String name)? where}) =>
      _best(
        [
          for (final entry in entries)
            if (extensions.contains(_extension(entry.name)) &&
                (where == null || where(entry.name)))
              entry,
        ],
        season: season,
        episode: episode,
        language: language,
      );

  final named = bestOf(_kSubtitleExtensions);
  if (named.isEpisode || !_isNote(named.entry)) return named.entry!.name;
  final timed = bestOf(_kFramesExtensions, where: isInFrames ?? (_) => false);
  if (timed.isEpisode || !named.lacksEpisode && !_isNote(timed.entry)) {
    return timed.entry!.name;
  }
  if (named.lacksEpisode || timed.lacksEpisode) {
    throw const EpisodeNotInArchive();
  }
  return (named.entry ?? timed.entry)?.name;
}

/// The best of some files: the wanted episode's by its name ([isEpisode]), or
/// one that names none. None where all of them name others ([lacksEpisode]).
typedef _Pick = ({ArchiveEntry? entry, bool isEpisode, bool lacksEpisode});

/// Whether [entry] is no subtitle to go by: nothing, or a note.
bool _isNote(ArchiveEntry? entry) => entry == null || entry.size < _kNoteBytes;

/// The number of [file] as anime is named, `[Group] Show - 07 [1080p]`, unless
/// it names another season than [season]. It can be a size or a track as well:
/// it says something only where no file names its episode in a surer way and
/// the numbers differ.
int? _numberOf(ArchiveEntry file, int? season) {
  final text = _baseName(file.name).toLowerCase();
  final named = int.tryParse(_bareSeason.firstMatch(text)?[1] ?? '');
  if (season != null && season > 0 && named != null && named != season) {
    return null;
  }
  return int.tryParse(_dashedNumber.firstMatch(text)?[1] ?? '');
}

/// The best of [files], all of them subtitles by their names.
_Pick _best(
  List<ArchiveEntry> files, {
  int? season,
  int? episode,
  String? language,
}) {
  List<ArchiveEntry> withoutNotes(List<ArchiveEntry> files) {
    final real = [
      for (final file in files)
        if (!_isNote(file)) file,
    ];
    return real.isEmpty ? files : real;
  }

  ArchiveEntry? largest(List<ArchiveEntry> files) {
    final wanted = _languageWords(language);
    final spoken = [
      for (final file in files)
        if (_mentionsLanguage(file.name, wanted)) file,
    ];
    return (spoken.isEmpty ? files : spoken).fold(
      null,
      (best, file) => best == null || file.size > best.size ? file : best,
    );
  }

  if (episode != null && episode > 0) {
    final matching = <ArchiveEntry>[];
    final alone = <ArchiveEntry>[];
    for (final file in files) {
      final tag = _episodesOf(_baseName(file.name));
      if (tag == null || episode < tag.first || episode > tag.last) continue;
      final isOther = season != null && season > 0 && tag.season != season;
      if (isOther && tag.season != null) continue;
      matching.add(file);
      if (tag.first == tag.last) alone.add(file);
    }
    if (matching.isNotEmpty) {
      final real = withoutNotes(matching);
      final own = real.where(alone.contains).toList();
      return (
        entry: largest(own.isEmpty ? real : own),
        isEpisode: true,
        lacksEpisode: false,
      );
    }
    final others = withoutNotes(files);
    if (others.any((file) => _episodesOf(_baseName(file.name)) != null)) {
      return (entry: null, isEpisode: false, lacksEpisode: true);
    }
    final numbered = [
      for (final file in others)
        if (_numberOf(file, season) case final number?) (file, number),
    ];
    final numbers = {for (final (_, number) in numbered) number};
    if (numbers.length > 1 && numbers.contains(episode)) {
      return (
        entry: largest([
          for (final (file, number) in numbered)
            if (number == episode) file,
        ]),
        isEpisode: true,
        lacksEpisode: false,
      );
    }
    if (numbers.length > 2) {
      return (entry: null, isEpisode: false, lacksEpisode: true);
    }
  }
  return (
    entry: largest(withoutNotes(files)),
    isEpisode: false,
    lacksEpisode: false,
  );
}

/// The season and episode a file or release name carries - `S01E07`,
/// `s1 ep07`, `1x07`, `Episode 7`, `E07`, or a leading `07 ` as season packs
/// number their files - or null when it names no episode. The season is null
/// when only the episode is named.
({int? season, int episode})? episodeTagOf(String name) =>
    switch (_tagIn(name.toLowerCase())) {
      null => null,
      final tag => (season: tag.season, episode: tag.episode),
    };

/// The season that [name] says, its episode's or a bare `S02` or `Season 2`, or
/// null when it says none.
int? seasonOf(String name) {
  final text = name.toLowerCase();
  return _tagIn(text)?.season ??
      int.tryParse(_bareSeason.firstMatch(text)?[1] ?? '');
}

/// The one of [releases] by which a subtitle made for them fits [episode] of
/// [season]: as the episode's own, or as a pack ([isPack]) out of which
/// [pickSubtitleEntry] takes it. Null when none does.
///
/// A pack names the season alone, or a run of episodes with this one in it. One
/// that names an episode beside the season is that episode's, and one with a
/// number that can't be told ("S02 Folge 7") is left out: it may be another's.
/// So is one of a season's extras. A name without a season counts only where
/// the list it stands in is [isOfSeason], one of another season never.
({String name, bool isPack})? releaseFor(
  Iterable<String> releases, {
  required int episode,
  int? season,
  bool isOfSeason = false,
}) {
  String? run;
  String? whole;
  var namesEpisode = false;
  for (final name in releases) {
    final text = name.toLowerCase();
    final tag = _tagIn(text, isFile: false);
    final bare = _bareSeason.firstMatch(text);
    final named = tag?.season ?? int.tryParse(bare?[1] ?? '');
    if (tag == null) {
      if (bare != null &&
          named == season &&
          _looseNumber.matchAsPrefix(text, bare.end) == null &&
          !text.contains(_extras, bare.end)) {
        whole ??= name;
      }
      continue;
    }
    final last = _lastOf(text, tag);
    final further = _runTo.matchAsPrefix(text, tag.end);
    final end = further == null ? 0 : int.parse(further[1] ?? further[2]!);
    final isRun = end > last;
    if (!isRun) namesEpisode = true;
    if (season != null && !(named == null ? isOfSeason : named == season) ||
        episode < tag.episode ||
        episode > (isRun ? end : last)) {
      continue;
    }
    if (!isRun) return (name: name, isPack: false);
    run ??= name;
  }
  final pack = run ?? (namesEpisode ? null : whole);
  return pack == null ? null : (name: pack, isPack: true);
}

/// The episodes that a file is for by its name, which may be more than one:
/// `S01E01-E02`, `S01E01E02`, `S01E01-02`, `1x01-1x02`.
({int? season, int first, int last})? _episodesOf(String name) {
  final text = name.toLowerCase();
  final tag = _tagIn(text);
  if (tag == null) return null;
  return (season: tag.season, first: tag.episode, last: _lastOf(text, tag));
}

/// The last of the episodes that begin with [tag] in [text].
int _lastOf(String text, _Tag tag) {
  var last = tag.episode;
  var next = _nextEpisode.matchAsPrefix(text, tag.end);
  while (next != null) {
    final number = int.parse(next[1] ?? next[2] ?? next[3]!);
    // Four in one file at most: a number further on is another thing's.
    if (number <= last || number > tag.episode + 3) break;
    last = number;
    next = _nextEpisode.matchAsPrefix(text, next.end);
  }
  return last;
}

/// A name's season and episode, and where they end in it.
typedef _Tag = ({int? season, int episode, int end});

/// What [episodeTagOf] reads in [text], in small letters. A file may be numbered
/// by what it begins with, and a release, as of the show "24", isn't. A release
/// may write "Eps. 7" or have the number behind a dash: in a file's name those
/// can be its title (for the dash see [_numberOf]).
_Tag? _tagIn(String text, {bool isFile = true}) {
  for (final tag in [_seasonEpisodeTag, _spelledTag, _crossedTag]) {
    if (tag.firstMatch(text) case final match?) {
      return (
        season: int.parse(match[1]!),
        episode: int.parse(match[2]!),
        end: match.end,
      );
    }
  }
  for (final tag in [
    _episodeTag,
    ...isFile ? [_leadingNumber] : [_pluralTag, _dashedNumber],
  ]) {
    if (tag.firstMatch(text) case final match?) {
      return (season: null, episode: int.parse(match[1]!), end: match.end);
    }
  }
  return null;
}

/// Four digits where a season stands before them, but for a picture's 1080p: a
/// show can have more than a thousand episodes, and "WALL-E.2008" none.
final RegExp _seasonEpisodeTag = RegExp(
  r's(\d{1,2})[ ._x-]*e(?:p(?:isode)?)?[ ._-]*(\d{1,4})'
  r'(?!\d|(?<=\d{4})p)',
);
final RegExp _spelledTag = RegExp(
  r'season[ ._-]*(\d{1,2})[ ._,-]*episode[ ._-]*(\d{1,4})'
  r'(?!\d|(?<=\d{4})p)',
);

/// Not the "1x264" of "DD5.1x264".
final RegExp _crossedTag = RegExp(
  r'(?<!\d)(?!(?<=\d\.)\dx26[456])(\d{1,2})x(\d{1,3})(?!\d)',
);

/// Not a checksum, as in "[E4DCAD7C]".
final RegExp _episodeTag = RegExp(
  r'(?:^|[^a-z0-9])(?!e[\da-f]{7}(?![\da-z]))'
  r'e(?:p(?:isode)?)?[ ._-]*(\d{1,3})(?!\d)',
);
final RegExp _pluralTag = RegExp(r'(?:^|[^a-z0-9])eps[ ._]+(\d{1,3})(?!\d)');

/// `[Group] Show S2 - 07v2 [1080p]`. Not a year, the `7.5` of a recap or
/// `23.976fps`, nor how many there are.
final RegExp _dashedNumber = RegExp(
  r' - (?!(?:19|20)\d\d)(\d{2,4})(?:v\d)?'
  r'(?!\.\d+(?:fps)?(?![\da-z]))(?! (?:fps|episodes|cds?)(?![a-z]))'
  r'(?=[ ._\[(]|$)',
);
final RegExp _leadingNumber = RegExp(r'^(\d{1,3})(?=[ ._-])');
final RegExp _nextEpisode = RegExp(
  r'[ ._-]*(?:s\d{1,2}[ ._-]*)?ep?[ ._-]*(\d{1,4})(?!\d)'
  r'|[ ._-]*\d{1,2}x(\d{1,3})(?!\d)'
  r'|-(\d{2,4})(?![\da-z])',
);

/// How a run of episodes goes on: `E01-E13`, `S02E01 to S02E13`, `E01-13`, and
/// anime's `01 ~ 13`. Not a year.
final RegExp _runTo = RegExp(
  r'[ ._]*(?:-|to)[ ._]*(?:s\d{1,2}[ ._-]*)?e(?:p(?:isode)?)?[ ._-]*'
  r'(\d{1,4})(?![\da-z])'
  r'|(?:-|[ ._]to[ ._]|[ ._]*~[ ._]*)(?!(?:19|20)\d\d)'
  r'(\d{2,4})(?![\da-z])',
);

final RegExp _bareSeason = RegExp(
  r'(?:^|[^a-z0-9])(?:s|season[ ._(-]*)(\d{1,2})(?!\d)',
);

/// A release of what isn't an episode, named behind its season.
final RegExp _extras = RegExp(r'[^a-z]extras(?![a-z])');

/// A number behind the season or behind one more word: `S02 07`, `S02 Folge 7`.
/// Not a run (`S2 1-12`), a sound (`DDP 5.1`), a picture (`10bit`) or the season
/// again. Behind "Episode" any is.
final RegExp _looseNumber = RegExp(
  r'[ ._#\[(-]+(?:(?!season)[^\d\s._#-]+[ ._#-]+(?!\d\.\d))?'
  r'\d{1,2}(?![\da-z]|-\d)'
  r'|[ ._-]+ep(?:isode)?[ ._#-]*\d',
);

String _extension(String name) {
  final dot = name.lastIndexOf('.');
  return dot == -1 ? '' : name.substring(dot + 1).toLowerCase();
}

String _baseName(String name) {
  final slash = name.lastIndexOf(RegExp(r'[/\\]'));
  return slash == -1 ? name : name.substring(slash + 1);
}

/// The words a file name uses for [language]: `en`, `eng` and `english` for
/// any of the three. Empty when [language] says nothing.
Set<String> _languageWords(String? language) {
  final value = language?.trim().toLowerCase();
  if (value == null || value.isEmpty) return const {};
  for (final words in _kLanguageWords) {
    if (words.contains(value)) return words;
  }
  return {value};
}

/// The same language as file names spell it. Only the common ones: a pack
/// rarely has more than a handful, and an unknown one is matched as given.
const List<Set<String>> _kLanguageWords = [
  {'en', 'eng', 'english'},
  {'es', 'spa', 'spanish', 'español', 'espanol'},
  {'fr', 'fre', 'fra', 'french'},
  {'de', 'ger', 'deu', 'german'},
  {'it', 'ita', 'italian'},
  {'pt', 'por', 'portuguese', 'pob', 'ptbr', 'pt-br'},
  {'ar', 'ara', 'arabic'},
  {'hi', 'hin', 'hindi'},
  {'ru', 'rus', 'russian'},
  {'tr', 'tur', 'turkish'},
  {'id', 'ind', 'indonesian'},
  {'ko', 'kor', 'korean'},
  {'ja', 'jpn', 'japanese'},
  {'zh', 'chi', 'zho', 'chinese'},
];

final RegExp _nameWord = RegExp(r'[a-zÀ-ɏ-]+');

bool _mentionsLanguage(String name, Set<String> words) {
  final text = _baseName(name).toLowerCase();
  for (final match in _nameWord.allMatches(text)) {
    final word = match[0]!;
    if (words.contains(word)) return true;
    // The hyphen that keeps pt-br whole also joins a language to the word
    // beside it - English-SDH, en-US, Movie-English - so the parts count too.
    for (final part in word.split('-')) {
      if (part.isNotEmpty && words.contains(part)) return true;
    }
  }
  return false;
}
