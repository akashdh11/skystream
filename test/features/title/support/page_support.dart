// What the tests of a title page's state share (plan 4B, Task 4B-1): a page
// held open as its screen holds it, over the runtimes title_fakes.dart fakes,
// and the page of a TMDB title.
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show Episode, StremioTitle, TitleTarget, TmdbKind;
import 'package:sky_data/sky_data.dart' show EpisodeWatchStore, HistoryStore;
import 'package:skystream/common/browse/title_seeds.dart';
import 'package:skystream/common/extensions/adult_plugins.dart' show AdultCheck;
import 'package:skystream/common/extensions/failure_reason.dart';
import 'package:skystream/common/extensions/searchable_providers.dart';
import 'package:skystream/common/extensions/title_kind.dart';
import 'package:skystream/common/extensions/title_service.dart'
    show LoadedTitle;
import 'package:skystream/features/title/application/title_launch.dart';
import 'package:skystream/features/title/application/title_load.dart';
import 'package:skystream/features/title/application/title_page_key.dart';
import 'package:skystream/features/title/application/title_seasons.dart';
import 'package:skystream/features/title/application/title_shelf.dart';
import 'package:skystream/features/title/application/title_view_state.dart';
import 'package:skystream/features/title/domain/play_plan.dart';

import 'sources_fakes.dart';
import 'title_fakes.dart';

/// A title page open in [container], its states held as its screen holds them,
/// until [close]. [loadStates] and [shelfStates] have every value each took, its
/// first among them.
final class HeldPage {
  HeldPage(this.container, this.key) {
    _held
      ..add(
        container.listen<TitleViewState>(
          key.load,
          (_, next) => loadStates.add(next),
          fireImmediately: true,
        ),
      )
      ..add(
        container.listen<TitleShelfState?>(
          key.shelf,
          (_, next) => shelfStates.add(next),
          fireImmediately: true,
        ),
      )
      ..add(container.listen<void>(key.launch, (_, _) {}))
      ..add(container.listen<bool>(key.opensPlay, (_, _) {}))
      ..add(container.listen<Object?>(key.addition, (_, _) {}))
      ..add(container.listen<Object?>(key.scores, (_, _) {}))
      ..add(container.listen<Object?>(key.fillers, (_, _) {}))
      ..add(container.listen<Object?>(key.names, (_, _) {}))
      ..add(container.listen<Object?>(key.foundIds, (_, _) {}));
    // A Stremio title's own add-on is asked for as long as its buttons show.
    if (key.target is StremioTitle) {
      _held
        ..add(container.listen<Object?>(key.first, (_, _) {}))
        ..add(container.listen<Object?>(key.own, (_, _) {}));
    }
  }

  final ProviderContainer container;
  final TitlePageKey key;
  final _held = <ProviderSubscription<Object?>>[];

  final loadStates = <TitleViewState>[];
  final shelfStates = <TitleShelfState?>[];

  /// Its states now.
  TitleViewState get load => container.read(key.load);
  TitleShelfState? get shelf => container.read(key.shelf);
  PlayPlan? get plan => container.read(key.plan);

  /// What moves them.
  TitleLoad get loader => container.read(key.load.notifier);
  TitleShelf get seasons => container.read(key.shelf.notifier);
  TitleLaunch get launch => container.read(key.launch.notifier);

  TitleSeasons get asks => container.read(key.seasons.notifier);

  /// Another page covers this one, the player's say: every listener pauses, as
  /// Riverpod pauses the widgets of a page that is out of sight.
  void cover() {
    for (final state in _held) {
      state.pause();
    }
  }

  /// The page over it has gone.
  void uncover() {
    for (final state in _held) {
      state.resume();
    }
  }

  /// Closes the page, as Back does.
  void close() {
    for (final state in _held) {
      state.close();
    }
  }
}

/// A page's shelf of [kind] with [season] of [seasons] open, which shows
/// [episodes]: equal ones, in this order.
Matcher isShelf(
  List<Episode> episodes, {
  TitleKind kind = TitleKind.series,
  List<int> seasons = const [],
  int season = 1,
  bool loading = false,
  FailureReason? failed,
}) => isA<TitleShelfState>()
    .having((shelf) => shelf.kind, 'kind', kind)
    .having((shelf) => shelf.seasons, 'seasons', seasons)
    .having((shelf) => shelf.season, 'season', season)
    .having((shelf) => shelf.episodes, 'episodes', episodes)
    .having((shelf) => shelf.loading, 'loading', loading)
    .having((shelf) => shelf.failed, 'failed', failed);

/// The page of [target] on the route [route], open in a container of its own
/// over [service] and the views of [views], [seed] put just before, as the
/// card that opens a page puts its own.
HeldPage openPageOf(
  TitleTarget target,
  FakeTitleService service,
  StreamController<SearchableProviders> views, {
  Object route = 'the route',
  TitleSeed? seed,
  HistoryStore? history,
  EpisodeWatchStore? marks,
  FakeTitleIds? ids,
  AdultCheck? adultCheck,
  List<Override> more = const [],
}) {
  final container = ProviderContainer.test(
    overrides: [
      ...titleOverrides(
        service: service,
        views: views.stream,
        history: history,
        marks: marks,
        ids: ids,
        adultCheck: adultCheck,
        // A test of the search brings its own.
        decision: null,
      ),
      ...more,
    ],
  );
  if (seed != null) container.read(titleSeedsProvider).put(seed);
  return HeldPage(container, TitlePageKey(target, route));
}

/// The test's stream of views, closed after the test. A broadcast one, so a
/// view provider built again listens to it again.
StreamController<SearchableProviders> viewStream() {
  final views = StreamController<SearchableProviders>.broadcast();
  addTearDown(views.close);
  return views;
}

/// Gives [view] and lets it arrive.
Future<void> give(
  StreamController<SearchableProviders> views,
  SearchableProviders view,
) async {
  views.add(view);
  await pumpEventQueue();
}

/// TMDB's stand-in's series 1001, of [seasons], as its page loads it.
LoadedTitle tmdbSeries({List<int> seasons = const [1, 2]}) => tmdbLoaded(
  kind: TmdbKind.tv,
  id: 1001,
  title: 'Stand-in Series 1001',
  imdbId: 'tt910001001',
  seasons: seasons,
);

/// The page of [loaded], a TMDB title, open over [service], with its load
/// answered [loaded], and the season it asks for first answered [firstSeason]
/// when that is given. What was watched is [history]'s and [marks]' to say.
Future<HeldPage> openTmdb(
  FakeTitleService service,
  LoadedTitle loaded, {
  List<Episode>? firstSeason,
  HistoryStore? history,
  EpisodeWatchStore? marks,
  List<Override> more = const [],
}) async {
  final (:target, :view) = targetOf(loaded);
  final views = viewStream();
  final page = openPageOf(
    target,
    service,
    views,
    history: history,
    marks: marks,
    more: more,
  );
  await give(views, view);
  service.loads.single.answer(loaded);
  await pumpEventQueue();
  if (firstSeason != null) {
    service.episodeLoads.single.answer(firstSeason);
    await pumpEventQueue();
  }
  return page;
}
