/// Reading a quality out of a source's label, for the stream sorter and the
/// CloudStream result mapping (plan 2F-3).
library;

/// Quality tier, derived by parsing a source's label string.
/// Order matters — higher index = higher quality.
enum StreamQualityTier {
  unknown, // no detectable quality info
  q360,
  q480,
  q720,
  q1080,
  q1440,
  q4k,
}

/// A file size anywhere in the label, in the shapes indexers write it:
/// `2.1 GB`, `2,1GiB`, `700 mb`.
///
/// It starts at the first of a run of digits only, as [_peerNoise] does. Tried
/// anew from each of them, a label of some thousand digits took seconds, on the
/// UI's isolate.
final RegExp _sizeNoise = RegExp(
  r'(?<!\d)\d+(?:[.,]\d+)?\s*[KMGT]i?B\b',
  caseSensitive: false,
);

/// Seeder, peer and leecher counts, which carry numbers that read like
/// resolutions — `1360 seeds` is not 360p.
final RegExp _peerNoise = RegExp(
  r'(?:\u{1F464}|\u{1F465}|\u{1F331})\s*\d+'
  r'|(?<!\d)\d+\s*(?:seed(?:er)?s?|leech(?:er)?s?|peers?)\b'
  r'|\b(?:seed(?:er)?s?|leech(?:er)?s?|peers?)\s*(?:[:=]\s*)?\d+'
  r'|\bS\s*[:=]\s*\d+',
  caseSensitive: false,
  unicode: true,
);

/// `1920x1080`, `3840 × 2160`. The height is what names the tier.
final RegExp _dimensions = RegExp(
  r'\b\d{3,5}\s*[x×]\s*(\d{3,5})\b',
  caseSensitive: false,
);

/// `1080p`, `576i`, `720 p`.
final RegExp _scanlines = RegExp(r'\b(\d{3,4})\s*[pi]\b', caseSensitive: false);

/// A bare height, allow-listed rather than "any three-digit number": what is
/// left of a label after the size and the seeders still holds years, bitrates
/// and episode numbers.
final RegExp _bareHeight = RegExp(r'\b(2160|1440|1080|720|576|480|360|240)\b');

final RegExp _uhdWords = RegExp(
  r'\b(?:4k|uhd|ultra[\s-]?hd|4096)\b',
  caseSensitive: false,
);
final RegExp _qhdWords = RegExp(r'\b(?:2k|qhd)\b', caseSensitive: false);
final RegExp _fhdWords = RegExp(
  r'\b(?:fhd|full[\s.-]?hd)\b',
  caseSensitive: false,
);

/// IPTV portals grade their channels `Low HD` / `Mid HD` / `HD+`, and the low
/// one is an SD stream however it is spelled.
final RegExp _lowHdWords = RegExp(r'\blow[\s-]?hd\b', caseSensitive: false);
final RegExp _hdWords = RegExp(r'\bhd\b', caseSensitive: false);
final RegExp _sdWords = RegExp(r'\bsd\b', caseSensitive: false);
final RegExp _lowWords = RegExp(r'\blow(?:est)?\b', caseSensitive: false);

/// Detects the quality tier from a source label string.
///
/// The label is not a resolution: plugins compose it as
/// `quality · size · language · N seeds`, so the size and the peer counts are
/// dropped first and what is left is matched on whole tokens. Both halves
/// matter — an unanchored search reads `1360 seeds` as 360p, `Streamflow` as
/// "low" and `HDRowan` as HD.
///
/// A number beats a word, so `HD 1080p` is 1080p rather than 720p.
StreamQualityTier detectStreamQualityTier(String sourceLabel) {
  final s = sourceLabel.replaceAll(_sizeNoise, ' ').replaceAll(_peerNoise, ' ');

  final height = _labelledHeight(s);
  if (height != null) return streamQualityTierForHeight(height);

  if (_uhdWords.hasMatch(s)) return StreamQualityTier.q4k;
  if (_qhdWords.hasMatch(s)) return StreamQualityTier.q1440;
  if (_fhdWords.hasMatch(s)) return StreamQualityTier.q1080;
  if (_lowHdWords.hasMatch(s)) return StreamQualityTier.q480;
  if (_hdWords.hasMatch(s)) return StreamQualityTier.q720;
  if (_sdWords.hasMatch(s)) return StreamQualityTier.q480;
  if (_lowWords.hasMatch(s)) return StreamQualityTier.q360;
  return StreamQualityTier.unknown;
}

/// Whether [label] states a quality the sorter ranks by: a height, or a word
/// such as HD or 4K.
bool labelStatesQuality(String label) =>
    detectStreamQualityTier(label) != StreamQualityTier.unknown;

/// The height [label] states outright, in the three ways it can state it.
int? _labelledHeight(String label) {
  for (final pattern in [_dimensions, _scanlines, _bareHeight]) {
    final match = pattern.firstMatch(label);
    if (match != null) return int.tryParse(match.group(1)!);
  }
  return null;
}

/// Buckets an odd height into the nearest tier — `576i` is SD, `900p` is
/// closer to 1080 than to 720.
StreamQualityTier streamQualityTierForHeight(int height) {
  if (height >= 1800) return StreamQualityTier.q4k;
  if (height >= 1260) return StreamQualityTier.q1440;
  if (height >= 900) return StreamQualityTier.q1080;
  if (height >= 600) return StreamQualityTier.q720;
  if (height >= 420) return StreamQualityTier.q480;
  return StreamQualityTier.q360;
}
