/// Which episodes are no part of an anime's story, for whoever goes on to the next
/// one (batch 2, part D).
library;

import 'package:flutter/foundation.dart' show immutable, mapEquals;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart' show Episode, MultimediaItem;
import 'package:sky_data/sky_data.dart' show EpisodeKind, PrefKeys;
import 'package:skystream/common/playback/film_party.dart'
    show filmPartyProvider;
import 'package:skystream/common/settings/setting_value.dart' show PrefValue;

part 'filler_marks.g.dart';

/// "Skip filler episodes": the row in Settings and the switch over a title's episodes.
const skipFillerSetting = PrefValue(PrefKeys.skipFiller);

/// Which of a title's episodes are filler or a recap, by the season and the number
/// that its source gives them. One that isn't among them is part of the story, or
/// nobody knows better.
@immutable
final class FillerMarks {
  const FillerMarks(this._kinds);

  /// Nothing is known.
  static const FillerMarks none = FillerMarks({});

  final Map<(int, int), EpisodeKind> _kinds;

  bool get isEmpty => _kinds.isEmpty;

  EpisodeKind? of(Episode episode) =>
      episode.hasNumber ? _kinds[(episode.season, episode.episode)] : null;

  @override
  bool operator ==(Object other) =>
      other is FillerMarks && mapEquals(other._kinds, _kinds);

  @override
  int get hashCode => Object.hashAllUnordered(_kinds.keys);

  @override
  String toString() => 'FillerMarks(${_kinds.length})';
}

/// The marks of the titles whose pages are open, by the title's address: a page puts
/// its own here for the player that opens over it, and takes them away as it goes.
final class OpenFillerMarks {
  final _marks = <String, FillerMarks>{};

  /// [marks] are those of the title at [url]. With none nothing is kept.
  void put(String url, FillerMarks marks) =>
      marks.isEmpty ? _marks.remove(url) : _marks[url] = marks;

  /// Takes [marks] away, where they are still those of the title at [url]: another page
  /// of it may have put its own there.
  void remove(String url, FillerMarks marks) {
    if (identical(_marks[url], marks)) _marks.remove(url);
  }

  FillerMarks of(String url) => _marks[url] ?? FillerMarks.none;
}

@Riverpod(keepAlive: true)
OpenFillerMarks openFillerMarks(Ref ref) => OpenFillerMarks();

/// Which episodes of [item] the next one passes now, or null for none: those that
/// are marked, while the person wants "Skip filler episodes". Not in a watch party,
/// where everybody goes on to the same one.
bool Function(Episode episode)? passedNow(
  T Function<T>(ProviderListenable<T> provider) read,
  MultimediaItem item,
) {
  final marks = read(openFillerMarksProvider).of(item.url);
  return passedBy(read, marks);
}

/// [passedNow] by [marks]. A provider can give its `ref.watch`, to hear of a change.
bool Function(Episode episode)? passedBy(
  T Function<T>(ProviderListenable<T> provider) read,
  FillerMarks marks,
) {
  if (marks.isEmpty ||
      !read(skipFillerSetting.current) ||
      (read(filmPartyProvider)?.isOn ?? false)) {
    return null;
  }
  return (episode) => marks.of(episode) != null;
}
