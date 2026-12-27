// Plan 4A (Task 4A-1b; contract 3): the links of another episode that tests
// give the player. The provider itself gives null; the app's start binds the
// real one.
import 'dart:async';

import 'package:sky_core/sky_core.dart'
    show Episode, MultimediaItem, StreamResult, closestFirst;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:skystream/common/sources/episode_links.dart';

/// One [EpisodeLinks.find], as it was asked.
typedef EpisodeLinksCall = ({
  MultimediaItem item,
  Episode? episode,
  StreamResult? playing,
  bool ahead,
  bool again,
  CallScope scope,
});

/// Another episode's links, as a test gives them: the best first, as the
/// sources rank them. Like the real one, it puts the closest to the link that
/// was playing on top, has nothing for an item without ids, and ends, empty,
/// when the call's scope is cancelled.
final class FakeEpisodeLinks implements EpisodeLinks {
  /// Answers every episode with [links], until a test sets [onFind].
  FakeEpisodeLinks([List<StreamResult> links = const []])
    : onFind = ((_, _) => links);

  /// The links of an episode, the best first. A future keeps the player
  /// waiting, as slow sources do.
  FutureOr<List<StreamResult>> Function(MultimediaItem item, Episode? episode)
  onFind;

  /// Every [find], in order.
  final calls = <EpisodeLinksCall>[];

  @override
  Future<List<StreamResult>> find(
    MultimediaItem item, {
    Episode? episode,
    StreamResult? playing,
    bool ahead = false,
    bool again = false,
    required CallScope scope,
  }) async {
    calls.add((
      item: item,
      episode: episode,
      playing: playing,
      ahead: ahead,
      again: again,
      scope: scope,
    ));
    if (scope.isCancelled || !_hasIds(item)) return const [];
    final found = await Future.any([
      Future.value(onFind(item, episode)),
      scope.whenCancelled.then((_) => const <StreamResult>[]),
    ]);
    return closestFirst(found, playing: playing);
  }
}

/// Whether [item] has an id to ask the add-ons and the scrapers by.
bool _hasIds(MultimediaItem item) =>
    item.tmdbId != null || (item.imdbId?.trim() ?? '').isNotEmpty;
