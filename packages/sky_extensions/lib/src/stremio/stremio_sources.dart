/// What turns Stremio streams into what the player takes: its `StreamResult`s,
/// the label of each, and the name of a subtitle's language.
library;

import 'package:sky_core/sky_core.dart'
    show StreamResult, SubtitleFile, redactAddresses;

import 'stremio_ranking.dart';
import 'stremio_stream.dart';

/// Maps [streams] onto the app's own [StreamResult] model, so add-on links can
/// be played by the built-in player with every feature it has, including its
/// torrent handling, which understands magnet URLs.
///
/// [selected] is moved to the front so the player starts on the row the
/// person tapped, while the rest stay available in its sources list; the one
/// sharing its `dedupeKey` is not listed twice. A stream with neither an
/// address nor a magnet is skipped.
///
/// [languageName] names a subtitle's language for its label; see
/// [stremioSubtitleLabel].
List<StreamResult> stremioStreamResults(
  List<StremioStream> streams, {
  StremioStream? selected,
  String? Function(String code)? languageName,
}) {
  final ordered = <StremioStream>[
    ?selected,
    ...streams.where((s) => s.dedupeKey != selected?.dedupeKey),
  ];

  final out = <StreamResult>[];
  for (final stream in ordered) {
    final url = stream.url ?? stream.magnetUri;
    if (url == null || url.isEmpty) continue;
    out.add(
      StreamResult(
        url: url,
        source: describeStremioStream(stream),
        fileName: _fileNameOf(stream),
        quality: stream.facts.height,
        // The add-on, then the inner provider (MovieUrn, LyraMovies...) when
        // it names one.
        providerName: stream.headline,
        finder: stream.addon,
        headers: stream.proxyHeaders,
        bingeGroup: stream.bingeGroup,
        madeFrom: stream.madeFrom,
        subtitles: stream.subtitles.isEmpty
            ? null
            : [
                for (final sub in stream.subtitles)
                  SubtitleFile(
                    url: sub.url,
                    label: stremioSubtitleLabel(
                      sub.lang,
                      languageName: languageName,
                    ),
                    lang: sub.lang,
                  ),
              ],
      ),
    );
  }
  return out;
}

/// What the add-on calls the file of [stream]: its `filename`, else the first
/// line of its own text where that reads as a file's or a release's name. Many
/// write the film's title there, which is the same for all of its links. Null as
/// well where it says no more than the row does without it.
String? _fileNameOf(StremioStream stream) {
  // One line, whatever the add-on put in it.
  final filename = (stream.filename ?? '').replaceAll(_unseen, ' ').trim();
  final text = (stream.title ?? stream.description ?? '').trimLeft();
  final line = text.split('\n').first.trim();
  final name = filename.isNotEmpty
      ? filename
      : _readsAsFile.hasMatch(line)
      ? line
      : '';
  if (name.isEmpty ||
      name.startsWith('magnet:') ||
      describeStremioStream(stream).contains(name)) {
    return null;
  }
  // An address in it can hold a person's key.
  return name.contains('://') ? redactAddresses(name) : name;
}

/// Line breaks and other signs that draw nothing, those that turn the direction
/// of a text among them.
final RegExp _unseen = RegExp(
  r'[\x00-\x1f\x7f-\x9f\u200e\u200f\u2028-\u202e\u2066-\u2069]+',
);

/// An ending as `.mkv`, or a quality.
final RegExp _readsAsFile = RegExp(
  r'\.[a-z][a-z0-9]{1,3}$|\b(?:\d{3,4}[pi]|4k)\b',
  caseSensitive: false,
);

/// The label shown in the player's sources list, beside the add-on's name.
///
/// Always leads with the resolution, so every row shows quality even when the
/// free-text name carried no "1080p" token. It holds no name: the player reads
/// a height out of it when it is told none, and would take every link of a
/// "Cinema HD" for 720p.
String describeStremioStream(StremioStream stream) {
  final bytes = stream.sizeBytes;
  final seeders = stream.seeders;
  final parts = <String>[
    stream.qualityLabel,
    if (stream.isHdr) 'HDR',
    if (stream.isTorrent) 'Torrent',
    if (stream.isCachedDebrid) 'Cached',
    if (bytes != null && bytes > 0) _formatFileSize(bytes, fractionDigits: 1),
    if (seeders != null) '$seeders seeds',
  ];
  return parts.join(' · ');
}

/// The language [lang] names, as a subtitle's label: a blank one is
/// `Unknown`; the variants the OpenSubtitles add-on files apart, by its own
/// codes and by the tags other add-ons use, are named here; otherwise
/// [languageName], the player's table, is asked with the trimmed, lower-case
/// code; otherwise the code is capitalised, as the add-on gave it.
String stremioSubtitleLabel(
  String lang, {
  String? Function(String code)? languageName,
}) {
  final key = lang.trim().toLowerCase();
  if (key.isEmpty) return 'Unknown';
  final variant = _variants[key];
  if (variant != null) return variant;
  final name = languageName?.call(key);
  if (name != null) return name;
  return key[0].toUpperCase() + key.substring(1);
}

/// A language's variants, by the OpenSubtitles add-on's own codes and by the
/// tags other add-ons use.
const Map<String, String> _variants = {
  'pob': 'Portuguese (Brazil)',
  'pt-br': 'Portuguese (Brazil)',
  'spl': 'Spanish (Latin America)',
  'spn': 'Spanish (Spain)',
  'zht': 'Chinese (Traditional)',
  'zh-tw': 'Chinese (Traditional)',
  'zhe': 'Chinese (Bilingual)',
};

const double _bytesPerKilobyte = 1024;
const double _bytesPerMegabyte = 1024 * _bytesPerKilobyte;
const double _bytesPerGigabyte = 1024 * _bytesPerMegabyte;

/// A size as the add-ons write it, in steps of 1,024, so a link that says
/// "8.4 GB" reads the same here, on its row in the sources list and in the
/// player. v2 counted in thousands and showed 9.0 GB for it.
String _formatFileSize(num bytes, {int fractionDigits = 2}) {
  final normalizedBytes = bytes < 0 ? 0 : bytes.toDouble();

  if (normalizedBytes >= _bytesPerGigabyte) {
    final value = normalizedBytes / _bytesPerGigabyte;
    return '${value.toStringAsFixed(fractionDigits)} GB';
  }
  if (normalizedBytes >= _bytesPerMegabyte) {
    final value = normalizedBytes / _bytesPerMegabyte;
    return '${value.toStringAsFixed(fractionDigits)} MB';
  }
  if (normalizedBytes >= _bytesPerKilobyte) {
    final value = normalizedBytes / _bytesPerKilobyte;
    return '${value.toStringAsFixed(fractionDigits)} KB';
  }
  return '${normalizedBytes.toStringAsFixed(0)} B';
}
