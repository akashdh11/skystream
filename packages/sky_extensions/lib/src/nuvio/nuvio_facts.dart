/// What a Nuvio link says of itself, read out of its scraper's texts once, when
/// its stream is made: in the pool's worker, for the streams of a run (phase 4,
/// 4A-1a). Nothing that ranks, shows or plays the link reads them again.
///
/// A scraper sends what it likes, so each reader here takes time by the length
/// of its text, or reads a bounded piece of it.
library;

import 'dart:convert' show LineSplitter;

import 'package:sky_core/sky_core.dart'
    show
        StreamQualityTier,
        bytesOfText,
        detectStreamQualityTier,
        labelStatesQuality;

import '../stremio/stremio_json.dart' show cutText;
import '../stremio/stremio_ranking.dart' show LinkFacts, sourceHeightOf;

/// What a stream's texts and its address say, worked out when it is made.
final class NuvioDerived {
  const NuvioDerived({
    required this.facts,
    required this.ownText,
    required this.qualityWords,
    required this.playerTitle,
    required this.titleHasHeight,
  });

  final LinkFacts facts;
  final String ownText;
  final String qualityWords;
  final String? playerTitle;

  /// Whether the title says a height itself, the one that counts or another.
  final bool titleHasHeight;
}

/// What a scraper is called, to be left out where its links' texts are read:
/// many scrapers write it into each of them, and a "UHD Flicks" has links of
/// every height, a "TS Movies" more than camera copies.
///
/// It is made once for a run and found by its letters and digits, however they
/// are parted: the links of a "UHDFlicks" may say "UHD Flicks". One of more than
/// 64 is none, so a text takes its words times 64 at the worst.
final class NuvioScraperName {
  factory NuvioScraperName(String name) {
    final words = _wordsAndGaps(name.replaceAll(nuvioPadding, ''));
    final letters = [for (final word in words) word.letters].join();
    return NuvioScraperName._(letters.length > 64 ? '' : letters, {
      for (final word in words.skip(1)) word.gap,
    });
  }

  const NuvioScraperName._(this._letters, this._gaps);

  /// Its letters and digits, lower-case, with nothing between them:
  /// "uhdflicks". Empty when it has none, or too many.
  final String _letters;

  /// What it has between two of its words itself: " (" in "Vidbay (new)".
  final Set<String> _gaps;

  /// Looks for this name in [text]: whole words, in any case, that together are
  /// its letters, with spaces, dots, dashes or underscores between them, or what
  /// it has there itself.
  ///
  /// `around` is what stands before, between and after the places that say it:
  /// [text] alone when none does. `spelled` is how they do, each way once, with
  /// a space between the words: "uhd flicks".
  ({List<String> around, Set<String> spelled}) findIn(String text) {
    final around = <String>[];
    final spelled = <String>{};
    final words = _letters.isEmpty ? const <_Word>[] : _wordsAndGaps(text);
    // Each gap is looked at once: the name may fit from many a word before it.
    final joined = [for (final word in words) _joins(word.gap)];
    var from = 0;
    var first = 0;
    while (first < words.length) {
      var next = first;
      var length = 0;
      while (next < words.length &&
          (next == first || joined[next]) &&
          _letters.startsWith(words[next].letters, length)) {
        length += words[next].letters.length;
        next++;
      }
      if (length < _letters.length) {
        first++;
        continue;
      }
      final said = words.getRange(first, next);
      around.add(text.substring(from, said.first.start));
      spelled.add([for (final word in said) word.letters].join(' '));
      from = said.last.end;
      first = next;
    }
    return (around: [...around, text.substring(from)], spelled: spelled);
  }

  bool _joins(String gap) => _separators.hasMatch(gap) || _gaps.contains(gap);

  static final RegExp _separators = RegExp(
    r'^[\p{Zs}\p{Pd}._]+$',
    unicode: true,
  );
}

/// A word of a text: its letters and digits, lower-case, where it stands, and
/// what stands between it and the word before.
typedef _Word = ({String letters, int start, int end, String gap});

List<_Word> _wordsAndGaps(String text) {
  final words = <_Word>[];
  for (final match in _word.allMatches(text)) {
    words.add((
      letters: match[0]!.toLowerCase(),
      start: match.start,
      end: match.end,
      gap: text.substring(words.isEmpty ? 0 : words.last.end, match.start),
    ));
  }
  return words;
}

/// The zero-width characters providers pad titles and names with (4KHDPod
/// encodes a sort key in them).
final RegExp nuvioPadding = RegExp(r'[\u200b-\u200f\ufeff]');

/// Reads what a stream says out of its fields, each text once.
///
/// What its scraper is called ([writtenBy]) says nothing of the link, so it is
/// left out of its name and its title. Its quality is that scraper's word about
/// the link, and is read as it is.
NuvioDerived deriveNuvioStream({
  required NuvioScraperName writtenBy,
  required String url,
  required bool isDirect,
  required String? quality,
  required String? name,
  required String? title,
  required String? size,
  required int? seeders,
}) {
  final fieldText = quality ?? '';
  final found = writtenBy.findIn(title ?? '');
  // No pattern reads across a "·". A name that is the title too is one text.
  final titleText = found.around.join(' · ');
  final nameText = name == null || name == title
      ? ''
      : writtenBy.findIn(name).around.join(' · ');
  // What comes first counts: the scraper's own field, which is about the link,
  // then the link's name, then its title, which may be about the film ("4K
  // remaster").
  final field = LinkFacts.read(
    fieldText,
    isDirect: isDirect,
    bytes: bytesOfText(size ?? ''),
    seeders: seeders,
  );
  final inName = nameText.isEmpty
      ? LinkFacts(isDirect: isDirect)
      : LinkFacts.read(nameText, isDirect: isDirect);
  final inTitle = LinkFacts.read(titleText, isDirect: isDirect);
  final titleHasHeight = inTitle.height != null || _fullHd.hasMatch(titleText);
  final facts = LinkFacts(
    isDirect: isDirect,
    // A number, wherever it stands, comes before a word such as "HD", and an
    // "FHD" in a text after them all.
    height:
        field.height ??
        inName.height ??
        inTitle.height ??
        _heightInAddress(url) ??
        _heightOfWord(fieldText) ??
        (titleHasHeight || _fullHd.hasMatch(nameText) ? 1080 : null),
    bytes: field.bytes ?? inName.bytes ?? inTitle.bytes,
    seeders: field.seeders ?? inName.seeders ?? inTitle.seeders,
    isCached: field.isCached || inName.isCached || inTitle.isCached,
    isCam: field.isCam || inName.isCam || inTitle.isCam,
    isHdr: field.isHdr || inName.isHdr || inTitle.isHdr,
  );
  // Its row shows them both, or one of them alone when it says the other too.
  final (nameLine, titleLine) = (_oneLine(name), _oneLine(title));
  final showsName = !_says(titleLine, nameLine);
  final showsTitle = !showsName || !_says(nameLine, titleLine);
  return NuvioDerived(
    facts: facts,
    ownText: [if (showsName) nameLine, if (showsTitle) titleLine].join(' · '),
    // No badge says "CAM", nor what a link without a height is.
    qualityWords: fieldText.isNotEmpty && (field.isCam || facts.height == null)
        ? _unsaidOf(
            fieldText,
            [if (showsName) nameText, if (showsTitle) titleText].join(' '),
          )
        : '',
    playerTitle: _playerTitleOf(title, found),
    titleHasHeight: titleHasHeight,
  );
}

/// [title], in which its scraper's name was [found], as the player may show it:
/// without that name when the title says nothing else, or when it reads as a
/// height, for the player takes one from the label when it is told none.
String? _playerTitleOf(
  String? title,
  ({List<String> around, Set<String> spelled}) found,
) {
  if (found.spelled.isEmpty) return title;
  final rest = found.around
      .map((part) => part.replaceFirst(_before, '').replaceFirst(_after, ''))
      .where((part) => part.isNotEmpty)
      .join(' · ');
  // The player's reader takes the square of a run of digits, so it gets 256
  // characters.
  final spelled = cutText(found.spelled.join(' · '), 256);
  return rest.isEmpty || labelStatesQuality(spelled) ? rest : title;
}

/// What is left of a separator before the words of a text: all that is no
/// letter, digit or flag, nor a bracket that opens on one.
final RegExp _before = RegExp(
  r'^[^\p{L}\p{N}\p{Ps}\u{1F1E6}-\u{1F1FF}]+',
  unicode: true,
);

/// And after them, where a vowel sign or another mark on the last letter stays
/// too, and a bracket that closes.
///
/// Linear: it starts only where a run of such characters does.
final RegExp _after = RegExp(
  r'(?<![^\p{L}\p{M}\p{N}\p{Pe}\u{1F1E6}-\u{1F1FF}])'
  r'[^\p{L}\p{M}\p{N}\p{Pe}\u{1F1E6}-\u{1F1FF}]+$',
  unicode: true,
);

/// Whether [text] says [other] too, in any case.
///
/// Looking for one long text inside another takes time by the product of their
/// lengths, and a scraper sends what it likes: over 256 characters, [other] is
/// only compared with the whole of [text].
bool _says(String text, String other) {
  final (whole, part) = (text.toLowerCase(), other.toLowerCase());
  return whole == part || part.length <= 256 && whole.contains(part);
}

/// The words of a scraper's [quality] field that nothing else on the row says:
/// neither [said], the text beside them but for that scraper's name, nor a
/// badge, which has the height and "HDR". Each once, as it is written; empty
/// for "Auto" and "Unknown".
String _unsaidOf(String quality, String said) {
  if (const {'auto', 'unknown'}.contains(quality.toLowerCase())) return '';
  final heard = {'hdr', ..._wordsOf(said)};
  final unsaid = <String>[];
  for (final piece in quality.split(_spaces)) {
    final words = _wordsOf(piece).difference(heard);
    if (words.every((word) => sourceHeightOf(word) != null)) continue;
    heard.addAll(words);
    unsaid.add(piece);
  }
  return unsaid.join(' ');
}

/// The words of [text], lower-case: whole, so that "Knights" says no "TS".
Set<String> _wordsOf(String text) => {
  for (final match in _word.allMatches(text.toLowerCase())) match[0]!,
};

final RegExp _spaces = RegExp(r'\s+');
final RegExp _word = RegExp(r'[\p{L}\p{N}]+', unicode: true);

/// The lines of [text] as one, as a Stremio stream's are joined.
String _oneLine(String? text) => [
  for (final line in const LineSplitter().convert(text ?? ''))
    if (line.trim() case final words when words.isNotEmpty) words,
].join(' · ');

/// A height in an address, in the form `1080p` alone: a bare number there is
/// as likely part of an id or a date (`?exp=360`), as v2 had it.
final RegExp _linesInAddress = RegExp(
  '(2160|1440|1080|720|576|540|480|360|240)[pi](?![a-z])',
  caseSensitive: false,
);

int? _heightInAddress(String address) {
  final match = _linesInAddress.firstMatch(address);
  return match == null ? null : int.parse(match[1]!);
}

/// The height a word such as `FHD`, `HD` or `SD` stands for in a scraper's own
/// [quality] field, read as the player reads the label it is handed. In a
/// title or a name "HD" and "SD" say little, so they are not read there.
///
/// Only the first 32 characters are read: the player's reader takes time by the
/// square of a run of digits, and a word for a quality stands at the start.
int? _heightOfWord(String quality) => switch (detectStreamQualityTier(
  quality.length > 32 ? quality.substring(0, 32) : quality,
)) {
  StreamQualityTier.q4k => 2160,
  StreamQualityTier.q1440 => 1440,
  StreamQualityTier.q1080 => 1080,
  StreamQualityTier.q720 => 720,
  StreamQualityTier.q480 => 480,
  StreamQualityTier.q360 => 360,
  StreamQualityTier.unknown => null,
};

/// The one word for a height that says as much as its number, wherever it
/// stands: 1080. For Nuvio's links alone, because it would change the points
/// Stremio's have had since v2.
final RegExp _fullHd = RegExp(
  r'\b(?:fhd|full[\s._-]?hd)\b',
  caseSensitive: false,
);
