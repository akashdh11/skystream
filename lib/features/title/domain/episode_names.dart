/// The names and the pictures of an anime's episodes, where an extension sent none:
/// ani.zip's, by the id that the extension gives the title (pull request 150).
///
/// **Another episode's name is worse than none.** So the episodes are ani.zip's only
/// where something says so: their days, how many they are, or the year they began in.
library;

import 'package:collection/collection.dart' show IterableIntegerExtension;
import 'package:flutter/foundation.dart' show immutable;
import 'package:sky_core/sky_core.dart' show DubStatus, Episode, MultimediaItem;
import 'package:sky_data/sky_data.dart'
    show AniListTitleLanguage, AniZipEpisode, FillerList;
import 'package:skystream/common/search/title_closeness.dart' show seasonIn;
import 'package:skystream/features/title/domain/filler_fit.dart';

/// [episode]'s name without its number, or null when it has none but that.
String? episodeNameOf(Episode episode) {
  final number = episode.episode, name = episode.name.trim();
  final own = number > 0 ? _withoutNumber(name, number) : name;
  return own.isEmpty ? null : own;
}

/// [name] without [number], when its provider has put that ahead of it: "The
/// Lighthouse" of "Episode 12 - The Lighthouse" and "12. The Lighthouse", and
/// nothing of "Episode 12".
String _withoutNumber(String name, int number) {
  final ahead = _wordAhead.firstMatch(name) ?? _numberAhead.firstMatch(name);
  return ahead == null || int.parse(ahead[1]!) != number
      ? name
      : name.substring(ahead.end);
}

/// "Episode 12.5" and "Episode 1-2" name more than one number: they stay.
final RegExp _wordAhead = RegExp(
  r'^(?:episode|episodio|episódio|épisode|folge|ep|e)\.?\s*(\d{1,6})'
  r'(?![-–.]\d)(?:\s*[-–—:|.]\s*|\s+|$)',
  caseSensitive: false,
);

/// A bare number needs a mark and a space after it: "12 Monkeys" and "1.5
/// Degrees" are names.
final RegExp _numberAhead = RegExp(r'^(\d{1,6})(?:\s*[-–—:|.](?:\s+|$)|$)');

/// Whether [episode] came without a name or without a picture, and is one that can be
/// known by its number.
bool lacksWords(Episode episode) =>
    episode.season > 0 &&
    episode.hasNumber &&
    (episodeNameOf(episode) == null || _hasNoPicture(episode));

bool _hasNoPicture(Episode episode) =>
    episode.posterUrl?.trim().isEmpty ?? true;

/// A title's episodes with the names and the pictures that were found for them.
///
/// The page goes on knowing each episode as it was sent; this is for what is shown,
/// and for what the player is handed.
@immutable
final class EpisodeNames {
  const EpisodeNames._(this._found);

  static const none = EpisodeNames._({});

  /// By the episode itself, as it was sent: two can be equal.
  final Map<Episode, Episode> _found;

  bool get isEmpty => _found.isEmpty;

  /// [episode] with what was found for it, or itself: the same one at each call.
  Episode of(Episode episode) => _found[episode] ?? episode;

  /// [item] with its episodes so, but for those that [stay] as they were sent.
  MultimediaItem on(
    MultimediaItem item, {
    required bool Function(Episode episode) stay,
  }) => item.copyWith(
    episodes: [
      for (final episode in item.episodes ?? const <Episode>[])
        stay(episode) ? episode : of(episode),
    ],
  );
}

/// What [theirs], ani.zip's episodes of the id that a title came with, have for the
/// episodes that are [here], by season: a name and a picture for each that was sent
/// without. None where they may be another's:
///
/// - **Their days** say it alone, where enough are known of both ([numbersIn]).
/// - **How many there are** says it, the title's as many as those that are out by
///   [now]. But a title that names a later season, or that is of another [year] than
///   the first of [theirs], may have come with its first season's id.
/// - **The [year]**, where it is the same: then the first season's episodes go by
///   their numbers, also when a site lacks some, or has more seasons.
///
/// The Specials have none: everybody numbers those in a way of their own. Nor has an
/// entry whose season, number and kind another one has too: a list with a row for
/// each language tells them apart by their names alone (`downloadKeyOf`).
EpisodeNames namesIn(
  List<AniZipEpisode> theirs, {
  required Map<int, List<Episode>> here,
  required String title,
  required int? year,
  required DateTime now,
}) {
  final byNumber = {
    for (final episode in theirs)
      if (!episode.special && episode.number > 0) episode.number: episode,
  };
  if (byNumber.isEmpty) return EpisodeNames.none;
  final days = {
    for (final MapEntry(key: number, value: episode) in byNumber.entries)
      if (episode.airDate case final day?) number: FillerList.dayOf(day),
  };
  final today = FillerList.dayOf(now), all = byNumber.keys.max;
  final out = days.keys.where((number) => days[number]! <= today).maxOrNull;

  final began = byNumber[1]?.airDate?.year;
  final isSameYear = year != null && year == began;
  final isLater = switch (seasonIn(title)) {
    (:final season, :final part)? => season != 1 || part != null,
    null => false,
  };
  final mayBeAnother =
      !isSameYear && (isLater || year != null && began != null);

  // A site may list what is still to come.
  for (final count in {out ?? all, all}) {
    final numbers = numbersIn(
      FillerList(
        count: count,
        airDays: {
          for (final MapEntry(key: number, value: day) in days.entries)
            if (number <= count) number: day,
        },
      ),
      here: here,
      now: now,
      beginsHere: isSameYear,
      trustsCount: !mayBeAnother,
    );
    if (numbers.isNotEmpty) return _namedBy(numbers, byNumber);
  }
  return EpisodeNames.none;
}

EpisodeNames _namedBy(
  Map<Episode, int> numbers,
  Map<int, AniZipEpisode> byNumber,
) {
  (int, int, DubStatus) placeOf(Episode it) =>
      (it.season, it.episode, it.dubStatus);
  final places = <(int, int, DubStatus), int>{};
  for (final episode in numbers.keys) {
    places.update(placeOf(episode), (count) => count + 1, ifAbsent: () => 1);
  }
  final found = Map<Episode, Episode>.identity();
  for (final MapEntry(key: episode, value: number) in numbers.entries) {
    final its = byNumber[number];
    if (its == null || !lacksWords(episode) || places[placeOf(episode)] != 1) {
      continue;
    }
    final name = episodeNameOf(episode) == null
        ? its.name(AniListTitleLanguage.english)
        : null;
    final picture = _hasNoPicture(episode) ? its.imageUrl : null;
    if (name == null && picture == null) continue;
    found[episode] = episode.withFound(name: name, posterUrl: picture);
  }
  return found.isEmpty ? EpisodeNames.none : EpisodeNames._(found);
}
