/// What the tracks of a film are called, in the panel's Audio and Subtitles
/// tabs.
library;

import 'package:sky_player_platform_interface/sky_player_platform_interface.dart'
    show TrackFlag, TrackInfo, TrackType;

import '../../../../l10n/generated/app_localizations.dart';
import '../../domain/track_language.dart'
    show languageCodeOf, languageNameForCode;

/// What each of [tracks] is called: by its own name, else by its language, else
/// by its place.
///
/// Many a film calls its tracks "Track 1" and "Track 2", or each of them "Dolby
/// Digital 5.1" whatever its language, which says nothing to choose by. So there
/// the language goes first, and so it does where the name is only the address of
/// the site the file is from. An engine may name a track that has no name by the
/// code of its language. Android's counts the names that are the same, so there
/// the second "Film" is "Film 2".
List<String> trackTitles(List<TrackInfo> tracks, AppLocalizations l10n) {
  final names = {for (final track in tracks) _nameOf(track.label)};
  String nameOf(String label) {
    final name = _nameOf(label);
    final first = _another.firstMatch(name)?[1];
    return names.contains(first) ? first! : name;
  }

  final languages = <String, Set<String>>{};
  for (final TrackInfo(:label, :language) in tracks) {
    if (_languageOf(language) case final known?) {
      (languages[nameOf(label)] ??= {}).add(languageCodeOf(known) ?? known);
    }
  }
  bool isShared(String label) => (languages[nameOf(label)]?.length ?? 0) > 1;
  return [
    for (final (i, TrackInfo(:label, :language)) in tracks.indexed)
      switch (label.trim()) {
        final name
            when name.isNotEmpty &&
                !_counted.hasMatch(name) &&
                !_isAddress(nameOf(label)) &&
                !isShared(label) =>
          languageNameForCode(name) ?? name,
        final name =>
          _languageOf(language) ??
              (name.isEmpty ? l10n.playerTrackNumber(i + 1) : name),
      },
  ];
}

String _nameOf(String label) => label.trim().toLowerCase();

/// A name with its number among those that are the same.
final RegExp _another = RegExp(r'^(.+) \d+$');

final RegExp _counted = RegExp(
  r'^(audio |subtitle |spu )?track\s*#?\d*$',
  caseSensitive: false,
);

/// Whether [name] is one word with a dot and an ending, as an address is and the
/// name of a file isn't. A tag in brackets beside it doesn't count.
bool _isAddress(String name) =>
    _address.hasMatch(name.replaceAll(_tag, ' ').trim());

final RegExp _tag = RegExp(r'\[[^\[\]]*\]|\([^()]*\)');

final RegExp _address = RegExp(
  r'^(https?://)?[\p{L}\d-]{2,}(\.[\p{L}\d-]+)*\.'
  r'(?!(srt|vtt|ass|ssa|sub|idx|sup|txt|mkv|mp4|avi)$)[a-z]{2,8}/?$',
  caseSensitive: false,
  unicode: true,
);

String? _languageOf(String? language) {
  final value = language?.trim() ?? '';
  if (value.isEmpty || value.toLowerCase() == 'und') return null;
  // Three letters at most are a code that nobody has a name for. What is longer
  // is a name already.
  return languageNameForCode(value) ??
      (value.length > 3 ? value : value.toUpperCase());
}

/// What the rows of tracks with these [titles] are known by: the title, and for
/// another with the same one its number among them.
///
/// Not by the engine's id: a live stream makes its tracks again as it goes, each
/// time under a new one, and the row and the focus on it are to stay.
List<String> trackRows(List<String> titles) {
  final seen = <String, int>{};
  return [
    for (final title in titles)
      switch (seen.update(title, (n) => n + 1, ifAbsent: () => 1)) {
        1 => 'track.$title',
        final n => 'track.$title.$n',
      },
  ];
}

/// The line under a track with this [title]: its own name and its language, where
/// the title doesn't say them, what kind it is, its codec, its channels and its
/// bitrate, as far as they are known. The kind tells two tracks of one language
/// apart, so it goes before the rest, unless the track's own name says it. Of a
/// sound "Forced" says nothing, and many a file has that mark on every track.
String? trackLine(
  TrackInfo track,
  AppLocalizations l10n, {
  required String title,
}) {
  final TrackInfo(:label, :flags, :codec, :channels, :bitrate) = track;
  final own = label.trim();
  final name = own.toLowerCase();
  final language = _languageOf(track.language);
  final parts = [
    if (own.isNotEmpty &&
        own != title &&
        !_counted.hasMatch(own) &&
        languageNameForCode(own) == null)
      own,
    if (language != null && !_says(title, language)) language,
    for (final (flag, kind) in [
      if (track.ref.type == TrackType.text)
        (TrackFlag.forced, l10n.playerPanelTrackForced),
      (TrackFlag.hearingImpaired, l10n.playerPanelTrackSdh),
      (TrackFlag.commentary, l10n.playerPanelTrackCommentary),
    ])
      if (flags.contains(flag) && !name.contains(kind.toLowerCase())) kind,
    if (codec?.trim() case final codec? when codec.isNotEmpty)
      _codecs[codec.toLowerCase()] ?? codec.toUpperCase(),
    ?switch (channels) {
      null || <= 0 => null,
      1 => 'Mono',
      2 => 'Stereo',
      6 => '5.1',
      8 => '7.1',
      _ => '$channels ch',
    },
    if (bitrate != null && bitrate >= 1000) '${(bitrate / 1000).round()} kbps',
  ];
  return parts.isEmpty ? null : parts.join(' · ');
}

/// Whether [title] names [language], in that or in its own words.
bool _says(String title, String language) {
  if (title.toLowerCase().contains(language.toLowerCase())) return true;
  final code = languageCodeOf(language);
  return code != null && languageCodeOf(title) == code;
}

/// What people call the codecs whose own names say little.
const Map<String, String> _codecs = {
  'subrip': 'SRT',
  'webvtt': 'WebVTT',
  'mov_text': 'MP4',
  'hdmv_pgs_subtitle': 'PGS',
  'dvd_subtitle': 'VobSub',
  'dvb_subtitle': 'DVB',
  'eia_608': 'CC',
};
