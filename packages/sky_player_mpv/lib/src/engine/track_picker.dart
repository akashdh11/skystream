import 'package:collection/collection.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'language_tag.dart';

/// The sound to play when a stream opens, or null when it has none: one in the
/// first of the wished languages that there is any in, else any.
///
/// Among those the one that plays stays, and only then the stream's default
/// counts. mpv starts with the default by itself; where it plays another, it
/// can't decode that one, and picking it would leave the film silent.
TrackInfo? pickAudio(List<TrackInfo> tracks, TrackPreferences preferences) {
  final sounds = _candidates(tracks, TrackType.audio, preferences);
  final wished = _inOneOf(preferences.audioLanguages, sounds);
  return (wished.isEmpty ? sounds : wished)
      .preferring((track) => track.selected)
      .preferring(_isDefault)
      .firstOrNull;
}

/// The subtitle to show when a stream opens, or null for none. [sound] is the
/// one that plays: with [SubtitleSelection.forcedOnly] its language counts, and
/// not a wished one.
TrackInfo? pickSubtitle(
  List<TrackInfo> tracks,
  TrackPreferences preferences, {
  TrackInfo? sound,
}) {
  final subtitles = _candidates(tracks, TrackType.text, preferences);
  final forced = subtitles.where(_isForced).toList();
  final full = subtitles.whereNot(_isForced).toList();
  final languages = preferences.subtitleLanguages;
  return switch (preferences.subtitles) {
    SubtitleSelection.off => null,
    SubtitleSelection.forcedOnly => _in(
      sound == null ? null : _languageOf(sound),
      forced,
    ).firstOrNull,
    SubtitleSelection.auto =>
      _inOneOf(languages, full).firstOrNull ??
          _inOneOf(languages, forced).firstOrNull ??
          subtitles.firstWhereOrNull(_isDefault),
  };
}

List<TrackInfo> _candidates(
  List<TrackInfo> tracks,
  TrackType type,
  TrackPreferences preferences,
) {
  final all = tracks.where((track) => track.ref.type == type).toList();
  return preferences.avoidCommentary
      ? all.preferring((track) => !track.flags.contains(TrackFlag.commentary))
      : all;
}

/// The [tracks] in the first of [languages] that there are any in.
List<TrackInfo> _inOneOf(List<String> languages, List<TrackInfo> tracks) =>
    languages
        .map((language) => _in(parseLanguageTag(language), tracks))
        .firstWhereOrNull((found) => found.isNotEmpty) ??
    const [];

/// The [tracks] in the language of [tag], and only those with exactly this tag
/// where there are such.
List<TrackInfo> _in(LanguageTag? tag, List<TrackInfo> tracks) => tag == null
    ? const []
    : tracks
          .where((track) => _languageOf(track)?.language == tag.language)
          .toList()
          .preferring((track) => _languageOf(track) == tag);

/// By its tag, else by its name: "Hindi DD 5.1" often has no tag.
LanguageTag? _languageOf(TrackInfo track) =>
    parseLanguageTag(track.language) ??
    switch (languageNamedIn(track.label)) {
      final language? => (language: language, region: ''),
      null => null,
    };

bool _isDefault(TrackInfo track) => track.flags.contains(TrackFlag.isDefault);
bool _isForced(TrackInfo track) => track.flags.contains(TrackFlag.forced);

extension on List<TrackInfo> {
  /// Those that [test] holds for, or all where it holds for none.
  List<TrackInfo> preferring(bool Function(TrackInfo) test) {
    final preferred = where(test).toList();
    return preferred.isEmpty ? this : preferred;
  }
}
