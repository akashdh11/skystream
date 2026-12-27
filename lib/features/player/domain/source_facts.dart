/// What a source's label says about the source.
///
/// A plugin gives one string, and whatever it knows about the source is in
/// there somewhere. Pure, so that what those strings really look like can be
/// tested without a tree.
library;

import 'package:sky_core/sky_core.dart';

import '../../../core/utils/stream_quality_sorter.dart' show qualityBadgeLabel;

/// What a source row can say about itself.
///
/// Everything but [title] is optional because a plugin owes us nothing: some
/// return `1080p`, some return four lines of release-group noise, and some
/// return the word `Server 2`.
class SourceFacts {
  const SourceFacts({
    required this.title,
    this.quality,
    this.bytes,
    this.seeders,
  });

  /// The source label with the facts below lifted out of it, so a row does not
  /// print `2.1 GB` twice.
  final String title;

  /// `1080p`, `4K` … or null where the label carries no resolution at all.
  /// [qualityBadgeLabel]'s `Auto` is not a quality and is dropped here.
  final String? quality;

  /// How large it says the file is.
  final int? bytes;

  final int? seeders;

  /// [title] without its [quality], for a line that says that already: "Orbit · HDR"
  /// of "Orbit · 4K · HDR". Empty where it says nothing else. In the name of a file,
  /// "Film.2160p.WEB", it stays: that is one word.
  String get beside {
    final quality = this.quality;
    if (quality == null) return title;
    final word = _words[quality] ??= RegExp(
      '(?<![\\w.])(?:$quality${_inLines[quality] ?? ''})(?![\\w.])',
      caseSensitive: false,
    );
    return _tidy(title.replaceAll(word, ' '));
  }

  static const _inLines = {'4K': '|2160p', '2K': '|1440p'};

  /// How each quality is written in a label. There are six of them.
  static final Map<String, RegExp> _words = {};
}

/// Seeder counts, in the three shapes the indexers actually use: the person
/// emoji Lumentrio prefers, a spelled-out word, or an `S:` prefix. Deliberately
/// not a bare `S12` — that matches season numbers.
final RegExp _seederExpression = RegExp(
  r'(?:\u{1F464}|\u{1F465}|\u{1F331})\s*(\d+)'
  r'|(?<!\d)(\d+)\s*seed(?:er)?s?\b'
  r'|\bseed(?:er)?s?\s*(?:[:=]\s*)?(\d+)'
  r'|\bS\s*[:=]\s*(\d+)',
  caseSensitive: false,
  unicode: true,
);

/// Reads what a row can show out of [stream]'s label.
SourceFacts sourceFactsOf(StreamResult stream) {
  final raw = stream.source;
  final size = sizeIn(raw);
  final badge = qualityBadgeLabel(stream);

  // The size goes first: in "S: 12 GB" the number is no count of seeders.
  var title = size == null ? raw : raw.replaceRange(size.start, size.end, ' ');
  final seeders = _seederExpression.firstMatch(title);
  if (seeders != null) {
    title = title.replaceRange(seeders.start, seeders.end, ' ');
  }

  return SourceFacts(
    // Never none: what is nothing but a size, or a pair of brackets, stays.
    title: [
      _tidy(title),
      _tidy(raw),
    ].firstWhere((title) => title.isNotEmpty, orElse: raw.trim),
    quality: badge == 'Auto' ? null : badge,
    bytes: size?.bytes,
    seeders: seeders == null ? null : _firstGroup(seeders),
  );
}

int? _firstGroup(RegExpMatch match) {
  for (var i = 1; i <= match.groupCount; i++) {
    final value = match.group(i);
    if (value != null) return int.tryParse(value);
  }
  return null;
}

/// Collapses the wreckage left by lifting facts out of a label: newlines,
/// double spaces, brackets with nothing in them, and separators that now
/// separate nothing.
String _tidy(String value) {
  return value
      .replaceAll(RegExp(r'\s+'), ' ')
      // What stands right inside a bracket. Each run of separators is read once,
      // whether a bracket follows it or not.
      .replaceAllMapped(
        RegExp(r'[ ·•|/–—-]+([\])}])?'),
        (run) => run[1] ?? run[0]!,
      )
      .replaceAllMapped(RegExp(r'([\[({])[ ·•|/–—-]+'), (run) => run[1]!)
      .replaceAll(RegExp(r'\[\]|\(\)|\{\}'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceAll(RegExp(r'(\s*[·•|/–—-]\s*){2,}'), ' · ')
      .replaceAll(RegExp(r'^(\s*[·•|/–—-]\s*)+'), '')
      .replaceAll(RegExp(r'(\s*[·•|/–—-]\s*)+$'), '')
      .trim();
}
