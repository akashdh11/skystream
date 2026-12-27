/// What ranks a link, whichever system it is from: how its text is read
/// ([LinkFacts], [sourceHeightOf]) and what that earns it ([sourceScore]). And
/// what ranks and labels a Stremio stream besides: the words it names, the
/// order a list of streams is shown in, and the labels a sources list shows.
///
/// A stream's score and words, and what its labels read (its HDR and CAM
/// tags, seeders, size and inner provider), are worked out once, when it is
/// made (see [StremioStream]): in the parse worker for an answer of 16 KiB or
/// more, but on the calling isolate, the UI isolate as often as not, for a
/// shorter one, which the port's head holds whole (Ruling 2G-3). So every
/// pattern that runs then must stay linear in the text it reads, and ranking
/// or labelling a list runs no regex over its streams.
library;

import 'package:meta/meta.dart';
import 'package:sky_core/sky_core.dart'
    show StreamQualityTier, streamQualityTierForHeight;

import 'stremio_json.dart' show cutText;
import 'stremio_stream.dart';

/// What a link says of itself: what its points are made of ([sourceScore]),
/// and what its row shows.
///
/// Stremio's streams and Nuvio's links are read by the same patterns
/// ([LinkFacts.read]), so one list can hold both (phase 4's R2 and R3).
@immutable
final class LinkFacts {
  /// The facts as they are given: no text is read.
  const LinkFacts({
    required this.isDirect,
    this.height,
    this.bytes,
    this.seeders,
    this.isCached = false,
    this.isCam = false,
    this.isHdr = false,
  });

  /// Reads the facts out of [text], what the link's finder wrote about it.
  ///
  /// What a field of the link's own already says ([bytes], [seeders]) wins
  /// over the text; a count of seeders below 0 says nothing. Every pattern is
  /// linear in the text. This is done when a link is made: whatever ranks or
  /// shows it reads the facts.
  factory LinkFacts.read(
    String text, {
    required bool isDirect,
    int? bytes,
    int? seeders,
  }) {
    assert(_count(), 'counts the texts read');
    return LinkFacts(
      isDirect: isDirect,
      height: _heightOf(text),
      bytes: bytes ?? _sizeBytesOf(text),
      seeders: seeders != null && seeders >= 0 ? seeders : _seedersOf(text),
      isCached: _cachedDebrid.hasMatch(text),
      isCam: _cam.hasMatch(text),
      isHdr: _hdr.hasMatch(text),
    );
  }

  /// How many texts [LinkFacts.read] and [sourceHeightOf] read on this
  /// isolate, for tests: a link's are read when it is made, and never after.
  @visibleForTesting
  static int debugReads = 0;

  static bool _count() {
    debugReads++;
    return true;
  }

  /// The picture's height in lines (2160, 1080...), or null when unknown.
  final int? height;

  /// The size in bytes, or null when unknown.
  final int? bytes;

  /// How many seeders a torrent's finder counted, or null when it named none.
  final int? seeders;

  /// Whether it plays at once from an address: no torrent, no other app.
  final bool isDirect;

  /// Whether it carries a cached-debrid tag such as `[RD+]`.
  final bool isCached;

  /// Whether it is a CAM, telesync or screener rip.
  final bool isCam;

  /// Whether it is HDR (HDR10, Dolby Vision, DV...).
  final bool isHdr;
}

/// Which qualities suit whoever watches now, the best first: by the screen, by
/// what the person chose, and by what the device decodes.
@immutable
final class HeightOrder {
  /// The qualities as they stand in [_best]; those in [_beyond] are more than
  /// the device decodes, or than the person lets a film cost on mobile data.
  const HeightOrder(this._best, {this._beyond = const {}});

  final List<StreamQualityTier> _best;
  final Set<StreamQualityTier> _beyond;

  /// What a place in the order earns: as much as v2 gave 4K, 1440p, 1080p and
  /// 720p, so that height weighs as it did beside the rest. A link that debrid
  /// has ready can still stand before a slow one of a better height.
  static const _points = [140, 110, 85, 45];

  /// So little that the worst copy which plays stands before it, whatever else
  /// speaks for it.
  static const _tooHigh = -500;

  /// The points for a link of so many lines. An unknown height earns nothing.
  int pointsFor(int? height) {
    if (height == null || height <= 0) return 0;
    final tier = streamQualityTierForHeight(height);
    if (_beyond.contains(tier)) return _tooHigh;
    final place = _best.indexOf(tier);
    return place >= 0 && place < _points.length ? _points[place] : 0;
  }
}

/// The points a link is ranked by, from its [facts] alone, the same for every
/// system (phase 4's R3): v2's for Stremio's links.
///
/// Resolution leads, because SkyStream streams torrents natively through the
/// bundled torrent server, so a 4K torrent is not second-class. Direct links
/// still get a head start for instant playback, cached debrid links more so,
/// and CAM rips are buried. HDR earns nothing: every SkyStream path shows it
/// washed out (P1 spec 6).
///
/// Which resolution is best, [heights] says. Without it the highest is, as v2
/// had it.
int sourceScore(LinkFacts facts, {HeightOrder? heights}) {
  var value = heights?.pointsFor(facts.height) ?? _highestBest(facts.height);
  if (facts.isCached) value += 70;
  if (facts.isDirect) value += 45;
  if (facts.isCam) value -= 150;
  if (facts.seeders case final seeders?) {
    value += (seeders.clamp(0, 60) / 2).round();
  }
  if (facts.bytes case final bytes?) {
    value += (bytes / (1024 * 1024 * 1024)).clamp(0, 20).round();
  }
  return value;
}

int _highestBest(int? height) => switch (height ?? 0) {
  >= 2160 => 140,
  >= 1440 => 110,
  >= 1080 => 85,
  >= 720 => 45,
  _ => 0,
};

/// What a stream's text and address say, worked out when it is made.
final class StremioDerived {
  const StremioDerived({
    required this.facts,
    required this.score,
    required this.words,
    required this.numbers,
    required this.providerName,
  });

  final LinkFacts facts;
  final int score;
  final Set<String> words;
  final Set<String> numbers;
  final String? providerName;
}

final RegExp _res = RegExp(r'(\d{3,4})\s*[pi]\b', caseSensitive: false);
// Bare height tokens used by multi-provider scrapers ("1080", "720 HD")
// without a trailing p/i: only common ladder values match, so a seeder count
// like "1360 seeds" is never mistaken for a resolution.
final RegExp _bareRes = RegExp(
  r'(?<![.\d])(2160|1440|1080|720|576|540|480|360|240)(?!\d)',
);
final RegExp _uhd = RegExp(r'\b(4k|uhd|2160p?)\b', caseSensitive: false);
final RegExp _qhd = RegExp(r'\b(2k|1440p?)\b', caseSensitive: false);
final RegExp _cachedDebrid = RegExp(
  r'\[(rd|pm|ad|dl|oc|tb|ed)\+\]',
  caseSensitive: false,
);
final RegExp _hdr = RegExp(
  r'\b(hdr10\+?|hdr|dolby\s*vision|dovi|dv)\b',
  caseSensitive: false,
);
final RegExp _cam = RegExp(
  r'\b(cam|camrip|hdcam|telesync|hdts|\bts\b|screener|scr)\b',
  caseSensitive: false,
);
// Linear: each run of whitespace is read one way only. v2's
// `(?:👤|seeders?[:\s]*)\s*(\d+)` split a run between `[:\s]*` and `\s*` at
// every length, so "seeders" before a long run took seconds (the final
// review's C1). `\s` is inside `[:\s]`, so the dropped `\s*` matched nothing
// more: the group and the match's start are v2's.
final RegExp _seeders = RegExp(r'(?:👤\s*|seeders?[:\s]*)(\d+)');
// Bounded so a long run of digits in a label cannot make the scan
// super-linear: v2's `(\d+(?:[.,]\d+)?)` took seconds at 10,000 digits.
final RegExp _size = RegExp(
  r'(?<![\d.,])(\d{1,6}(?:[.,]\d{1,3})?)\s*(gb|mb|gib|mib)\b',
  caseSensitive: false,
);
final RegExp _standaloneNumber = RegExp(r'\b\d+\b');

// Quality / release token that ends a provider chip:
// "MovieUrn 1080p", "LyraMovies · 4K", "MoviesLedge 1080", "[RD+] 720p".
//
// A match starts only where a run of separators starts: from a start inside
// a run, every position re-scanned the rest of it before the tokens failed,
// which is quadratic in the run (the final review's I1). A match from inside
// a run is one from its start that takes more of it, so `replaceFirst`
// removes what it removed before.
final RegExp _trailingQuality = RegExp(
  r'(?:'
  r'(?<![\s|\n·•\-–—/])'
  r'[\s|\n·•\-–—/]+'
  r'(?:\[(?:rd|pm|ad|dl|oc|tb|ed)\+?\]\s*)?'
  r'(?:'
  r'\d{3,4}\s*[pi]\b'
  r'|(?:2160|1440|1080|720|576|540|480|360|240)(?!\d)'
  r'|4k\b|uhd\b|2k\b|cam(?:rip)?\b|hdr(?:10\+?)?\b|auto\b'
  r')'
  r'.*$'
  r')',
  caseSensitive: false,
);
final RegExp _bracketChip = RegExp(r'^\[([^\]]+)\]');
final RegExp _chipSeparator = RegExp(r'[\n|·•]');
final RegExp _shortToken = RegExp(r'^\S{2,32}$');
final RegExp _qualityOnly = RegExp(
  r'^(?:\[?(?:rd|pm|ad|dl|oc|tb|ed)\+?\]?\s*)?'
  r'(?:'
  r'\d{3,4}\s*[pi]'
  r'|2160|1440|1080|720|576|540|480|360|240'
  r'|4k|uhd|2k|cam(?:rip)?|hdr(?:10\+?)?|auto'
  r')$',
);

/// The height [text] names, in lines: 2160 for `4K` or `UHD`, 1440 for `2K`,
/// else its own (`1080p`, `576i`, a bare `720`), or null when it names none.
///
/// Every link's height is read here (phase 4's 4A-R4). A word counts only
/// whole: a site called `4KHDPod` makes no link 4K.
int? sourceHeightOf(String text) {
  assert(LinkFacts._count(), 'counts the texts read');
  return _heightOf(text);
}

int? _heightOf(String text) {
  if (_uhd.hasMatch(text)) return 2160;
  if (_qhd.hasMatch(text)) return 1440;
  final match = _res.firstMatch(text) ?? _bareRes.firstMatch(text);
  final lines = match == null ? 0 : int.parse(match.group(1)!);
  return lines == 0 ? null : lines;
}

/// The seeders [text] counts, or null.
int? _seedersOf(String text) {
  final match = _seeders.firstMatch(text);
  return match == null ? null : int.tryParse(match.group(1)!);
}

/// The first `<n> GB|MB|GiB|MiB` in [text], in bytes, or null.
int? _sizeBytesOf(String text) {
  final match = _size.firstMatch(text);
  if (match == null) return null;
  final value = double.tryParse(match.group(1)!.replaceAll(',', '.'));
  if (value == null) return null;
  final unit = match.group(2)!.toLowerCase();
  final multiplier = unit.startsWith('g') ? 1024 * 1024 * 1024 : 1024 * 1024;
  return (value * multiplier).round();
}

/// Works out a stream's [StremioDerived] from its label [text] (name, title,
/// description and file name joined by spaces), its [url], whether it is a
/// [isDirect] link, the size its add-on gives beside its text ([videoSize]),
/// and its [name] and [addonName], which give its inner provider
/// ([StremioStream.providerName]).
StremioDerived deriveStremioStream({
  required String text,
  required String? url,
  required bool isDirect,
  required int? videoSize,
  required String? name,
  required String addonName,
}) {
  final facts = LinkFacts.read(
    text,
    isDirect: isDirect,
    bytes: videoSize != null && videoSize > 0 ? videoSize : null,
  );

  var path = '';
  if (url != null) {
    try {
      path = Uri.decodeFull(Uri.parse(url).path);
    } on FormatException {
      // Not a URL to read a name from; the labels still say.
    } on ArgumentError {
      // A malformed escape in the path; the same.
    }
  }
  final named = '$text $path';
  return StremioDerived(
    facts: facts,
    score: sourceScore(facts),
    words: Set.unmodifiable(_wordsOf(named)),
    numbers: Set.unmodifiable({
      for (final m in _standaloneNumber.allMatches(named)) m[0]!,
    }),
    providerName: _providerNameOf(name, addonName),
  );
}

/// The provider or scraper [name] names inside a multi-provider add-on
/// (MovieUrn, MoviesLedge, LyraMovies...), or null when it names only the
/// add-on, [addonName], itself. QRSVerse-style bridges put the real source in
/// `name`.
///
/// It reads at most the first [kStremioMaxStreamNameLength] characters of
/// [name], before any pattern, so a long name made by hand costs no more
/// than a parsed one, whose name was cut to that at parse (the final
/// review's I1). A chip over 40 characters is no provider anyway.
String? _providerNameOf(String? name, String addonName) {
  final raw = cutText(name ?? '', kStremioMaxStreamNameLength).trim();
  if (raw.isEmpty) return null;

  String? chip;
  // Bracket form: "[MovieUrn] 1080p" / "[LyraMovies]".
  final bracket = _bracketChip.firstMatch(raw);
  if (bracket != null) {
    chip = bracket.group(1)!.trim();
  } else {
    // Split on an explicit separator (newline / bullet / pipe).
    final sep = _chipSeparator.firstMatch(raw);
    final head = (sep == null ? raw : raw.substring(0, sep.start)).trim();
    final peeled = head.replaceFirst(_trailingQuality, '').trim();
    if (peeled.isNotEmpty && peeled.toLowerCase() != head.toLowerCase()) {
      // "MovieUrn 1080p" -> "MovieUrn"
      chip = peeled;
    } else if (sep != null && head.isNotEmpty) {
      // "MovieUrn · something" -> "MovieUrn"
      chip = head;
    } else if (_shortToken.hasMatch(head) && !_isQualityOnly(head)) {
      // Bare short token: name: "MovieUrn"
      chip = head;
    }
  }
  if (chip == null || chip.isEmpty) return null;
  if (_isQualityOnly(chip)) return null;
  if (chip.toLowerCase() == addonName.trim().toLowerCase()) return null;
  if (chip.length > 40) return null;
  return chip;
}

/// Words that name nothing in particular: they turn up in titles and in any
/// release's name alike.
const Set<String> _commonWords = {
  'the',
  'and',
  'for',
  'with',
  'from',
  'part',
  'movie',
  'film',
  'full',
  'hindi',
  'dubbed',
  'season',
  'episode',
  'series',
  'complete',
  'dual',
  'audio',
};

final RegExp _word = RegExp(r'[\p{L}\p{N}]+', unicode: true);

/// The distinctive words of [text], lower-case.
Set<String> _wordsOf(String text) => {
  for (final match in _word.allMatches(text.toLowerCase()))
    if (match[0]!.length >= 3 && !_commonWords.contains(match[0])) match[0]!,
};

/// The words a link must share to name the film called [title].
///
/// A scraper bridge's catalog names the release rather than the film ("The
/// Vvaan (2026) V2 HQ-HDTC Hindi (LiNE) 1080p | Full Movie"): the film is what
/// comes before its year or first bracket.
Set<String> _titleWords(String? title) {
  if (title == null) return const {};
  final name = title
      .replaceFirst(RegExp(r'^\s*(\[[^\]]*\]\s*)+'), '')
      .split(RegExp(r'[(\[{|]|\b(?:19|20)\d\d\b'))
      .first;
  return _wordsOf(name);
}

/// What a sources list shows of a stream.
///
/// Each label reads what was worked out when the stream was made
/// ([StremioStream.providerName], [StremioStream.isCam] and the rest), so no
/// pattern runs over add-on text when a label is read, on the UI isolate.
extension StremioStreamLabels on StremioStream {
  /// `4K`, `2K`, `<n>p`, `CAM`, else `Torrent` or `Auto`.
  String get qualityLabel {
    final score = qualityScore;
    if (score >= 2160) return '4K';
    if (score >= 1440) return '2K';
    if (score > 0) return '${score}p';
    if (isCam) return 'CAM';
    return isTorrent ? 'Torrent' : 'Auto';
  }

  /// Headline shown in the sources list: the add-on's name first, then the
  /// inner provider when the stream names one (a QRSVerse -> MovieUrn row
  /// reads "QRSVerse Bridge · MovieUrn", not a dump of the name field). An
  /// add-on without a name leaves it to the provider, else to its system.
  String get headline {
    final provider = providerName;
    final isNameless = addonName.trim().isEmpty;
    if (provider == null || provider.isEmpty) {
      return isNameless ? 'Stremio' : addonName;
    }
    return isNameless ? provider : '$addonName · $provider';
  }

  /// Secondary line: the stream's own label and the descriptive text the
  /// add-on sent. A line of the label that is nothing but the quality is left
  /// out, and so is such a text: a row shows [qualityLabel] already.
  String get subtitleLine {
    final parts = <String>[];
    final streamLabel = _joinLines((name ?? '').trim())
        .split(_betweenLines)
        .where((line) => !_isShownQuality(line))
        .join(_betweenLines);
    if (streamLabel.isNotEmpty && streamLabel != addonName) {
      parts.add(streamLabel);
    }
    final text = (title ?? description ?? '').trim();
    if (text.isNotEmpty && !_isShownQuality(text)) {
      final cleaned = _joinLines(text);
      if (parts.isEmpty || cleaned.toLowerCase() != streamLabel.toLowerCase()) {
        parts.add(cleaned);
      }
    }
    if (parts.isEmpty) {
      final file = filename?.trim();
      if (file != null && file.isNotEmpty) return file;
      return qualityLabel;
    }
    return parts.join(_betweenLines);
  }

  /// Whether [text] says [qualityLabel] and no more: "2160p" and "UHD" do where it
  /// is "4K". "4320p" doesn't, which has the same label.
  bool _isShownQuality(String text) {
    final said = text.trim().toLowerCase();
    return switch (qualityScore) {
      2160 => const {'4k', 'uhd', '2160p', '2160'}.contains(said),
      1440 => const {'2k', '1440p', '1440'}.contains(said),
      final height && > 0 && < 1440 =>
        said == '${height}p' || said == '$height',
      _ => false,
    };
  }
}

/// What stands between two lines of an add-on's text once they are one.
const String _betweenLines = ' · ';

bool _isQualityOnly(String value) =>
    _qualityOnly.hasMatch(value.trim().toLowerCase());

/// [text] with each run of line breaks (`\n`, `\r`) made one ` · `, as
/// `replaceAll(RegExp(r'[\n\r]+'), ' · ')` makes it, with no pattern: a label
/// reads it at every read.
String _joinLines(String text) {
  var at = 0;
  StringBuffer? out;
  for (var i = 0; i < text.length; i++) {
    final unit = text.codeUnitAt(i);
    if (unit != 0x0A && unit != 0x0D) continue;
    (out ??= StringBuffer())
      ..write(text.substring(at, i))
      ..write(_betweenLines);
    var end = i + 1;
    while (end < text.length) {
      final next = text.codeUnitAt(end);
      if (next != 0x0A && next != 0x0D) break;
      end++;
    }
    at = end;
    i = end - 1;
  }
  if (out == null) return text;
  out.write(text.substring(at));
  return out.toString();
}

/// For each of [streams], whether it looks like a link to a different film
/// than the one called [title].
///
/// Scraper bridges search their sites by title and sometimes take the wrong
/// page: asked for The Vvaan (2026), QRSVerse's FourKHDPod answered with 4K
/// links to The Twilight Saga: Breaking Dawn - Part 2, and the score alone
/// made one of them the top pick. Those links name the film they are for. An
/// add-on that names the film asked for in some of its links has, in the
/// others, named another. An add-on that names no film, and a [title] with no
/// word distinctive enough to look for, leave no link suspect. A link that
/// carries the film's [year] counts as naming it: that keeps a release under a
/// translated title ("Duna - Parte Dois 2024") where it was.
///
/// The title's words are worked out once; each stream's own words and numbers
/// were worked out when it was made, so no regex runs over a stream here.
List<bool> namesAnotherFilm(
  List<StremioStream> streams, {
  String? title,
  int? year,
}) {
  final suspect = List<bool>.filled(streams.length, false);
  final titleWords = _titleWords(title);
  if (titleWords.isNotEmpty) {
    final yearText = year?.toString();
    final naming = <String>{};
    final unnamed = <int>[];
    for (var i = 0; i < streams.length; i++) {
      final stream = streams[i];
      final names =
          stream.words.any(titleWords.contains) ||
          (yearText != null && stream.numbers.contains(yearText));
      if (names) {
        naming.add(stream.scope);
      } else {
        unnamed.add(i);
      }
    }
    for (final i in unnamed) {
      if (naming.contains(streams[i].scope)) suspect[i] = true;
    }
  }
  return suspect;
}

/// [streams] best first: by their points ([sourceScore]), except that links
/// which look like a different film than [title] ([namesAnotherFilm]) go after
/// every other link, still listed. [heights] says which height is best; without
/// it that is the highest.
///
/// The order is suspicion, then score (descending), then the add-on's name,
/// then the order the streams came in, so equal streams keep it. No regex
/// runs over a stream here.
List<StremioStream> rankStremioStreams(
  List<StremioStream> streams, {
  String? title,
  int? year,
  HeightOrder? heights,
}) {
  final suspect = namesAnotherFilm(streams, title: title, year: year);
  final points = [
    for (final stream in streams)
      heights == null
          ? stream.score
          : sourceScore(stream.facts, heights: heights),
  ];
  final order = List<int>.generate(streams.length, (i) => i);
  order.sort((a, b) {
    final bySuspicion = (suspect[a] ? 1 : 0).compareTo(suspect[b] ? 1 : 0);
    if (bySuspicion != 0) return bySuspicion;
    final byScore = points[b].compareTo(points[a]);
    if (byScore != 0) return byScore;
    final byName = streams[a].addonName.compareTo(streams[b].addonName);
    if (byName != 0) return byName;
    return a.compareTo(b);
  });
  return [for (final i in order) streams[i]];
}
