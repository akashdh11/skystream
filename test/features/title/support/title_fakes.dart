// What the title page's tests share (plan 2J, Task 2J-8): entries of the
// searchable-providers view, a TitleService whose resolve is the app's own and
// whose loads the test answers, as it does each season's episodes a TMDB
// series asks (plan 3K, Task 3K-4a), loaded titles to answer with, and the
// overrides that put them under the page. Every address is synthetic.
import 'dart:async';

import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart' show WidgetTester;
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart'
    show EpisodeWatchStore, HistoryStore, TmdbEpisode, TmdbSeasonDetails;
import 'package:sky_extensions/sky_extensions.dart';
import 'package:skystream/common/data/data_providers.dart'
    show bookmarkStoreProvider, episodeWatchStoreProvider, historyStoreProvider;
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show safeStartDecisionProvider;
import 'package:skystream/common/extensions/adult_plugins.dart'
    show AdultCheck, adultCheckProvider;
import 'package:skystream/common/extensions/extension_providers.dart'
    show extensionSchedulerProvider;
import 'package:skystream/common/extensions/search_sources.dart'
    show searchSourcesProvider;
import 'package:skystream/common/extensions/provider_kinds.dart'
    show ProviderKind;
import 'package:skystream/common/extensions/searchable_providers.dart';
import 'package:skystream/common/extensions/title_facts.dart' show TitleTrailer;
import 'package:skystream/common/extensions/title_service.dart';
import 'package:skystream/common/extensions/tmdb_addition.dart';
import 'package:skystream/common/metadata/title_ids.dart';
import 'package:skystream/features/title/application/other_player.dart';

import '../../../support/search_fakes.dart' show FakeSearchSources;
import 'bookmark_fakes.dart';
import 'watch_fakes.dart';

/// SkyStream's package [packageName]: its base provider, or its sub-provider
/// [sub].
SearchableProvider skyEntry(
  String packageName, {
  String? sub,
  SearchableState state = SearchableState.ready,
  Set<ProviderKind> kinds = const {},
}) {
  final plugin = ExtensionId(ExtensionSystem.skystream, packageName);
  return SearchableProvider(
    id: sub == null ? plugin.key : '${plugin.key}::$sub',
    system: ExtensionSystem.skystream,
    plugin: plugin,
    provider: sub,
    name: sub ?? packageName,
    state: state,
    kinds: kinds,
  );
}

/// The CloudStream plugin [plugin]'s provider [provider], or its one
/// plugin-wide entry.
SearchableProvider csEntry(
  String plugin, {
  String? provider,
  SearchableState state = SearchableState.ready,
}) {
  final id = ExtensionId(ExtensionSystem.cloudstream, 'a1b2c3d4e5/$plugin');
  return SearchableProvider(
    id: provider == null ? id.key : CloudStreamProviderId.format(id, provider),
    system: ExtensionSystem.cloudstream,
    plugin: id,
    provider: provider,
    name: provider ?? plugin,
    state: state,
  );
}

/// The view of [entries].
SearchableProviders viewOf(
  List<SearchableProvider> entries, {
  bool stremioPending = false,
  Set<ExtensionSystem> offIn = const {},
}) => SearchableProviders(
  List.unmodifiable(entries),
  stremioPending: stremioPending,
  offIn: offIn,
);

/// The title [title] of [entry]'s provider, at an address of its own.
ProviderTitle titleOf(
  SearchableProvider entry, {
  String? title = 'Glass Harbor',
}) => ProviderTitle(
  entry.plugin,
  'https://site.test/${entry.plugin.id}/title',
  provider: entry.provider,
  name: title,
);

/// [count] episodes of season [season], numbered from 1.
List<Episode> episodesOf(int count, {int season = 1}) => [
  for (var i = 1; i <= count; i++)
    Episode(
      name: 'Episode $i',
      url: 'https://site.test/s${season}e$i',
      season: season,
      episode: i,
    ),
];

/// A loaded title named [title] with [episodes], from [entry]'s provider, or
/// a SkyStream base provider's.
LoadedTitle loadedTitle({
  String title = 'Glass Harbor',
  List<Episode> episodes = const [],
  SearchableProvider? entry,
  int? year = 2021,
  String? description = 'A desert planet.',
  String posterUrl = '',
  Map<String, String>? headers,
}) {
  final from = entry ?? skyEntry('com.example.plugin');
  return LoadedTitle(
    MultimediaItem(
      title: title,
      url: 'https://site.test/${from.plugin.id}/title',
      posterUrl: posterUrl,
      description: description,
      year: year,
      headers: headers,
      episodes: episodes,
      provider: from.plugin.id,
    ),
    ProviderOrigin(plugin: from.plugin, provider: from.provider),
  );
}

/// One load a [FakeTitleService] was asked; the test answers it.
final class FakeTitleLoad {
  FakeTitleLoad(this.target, this.ready, this.scope);

  final TitleTarget target;
  final ResolutionReady ready;
  final CallScope scope;
  final _answer = Completer<LoadedTitle?>();

  /// Whether the test has answered it.
  bool get answered => _answer.isCompleted;

  /// Answers [title], or no meta for null.
  void answer(LoadedTitle? title) => _answer.complete(title);

  /// Fails with [failure].
  void fail(Object failure) => _answer.completeError(failure);
}

/// One season's episodes a [FakeTitleService] was asked (plan 3K, Task
/// 3K-4a): season [season] of [title], under [scope]. The test answers it. The
/// [title] is null for the one a page asks together with its title (plan 4D,
/// 4D-R3).
final class FakeEpisodesLoad {
  FakeEpisodesLoad(this.title, this.season, this.scope);

  final LoadedTitle? title;
  final int season;
  final CallScope scope;
  final _answer = Completer<List<Episode>>();

  /// Whether the test has answered it.
  bool get answered => _answer.isCompleted;

  /// Answers [episodes].
  void answer(List<Episode> episodes) => _answer.complete(episodes);

  /// Fails with [failure].
  void fail(Object failure) => _answer.completeError(failure);
}

/// [TitleService], faked: [resolve] is the app's own ([AppTitleService]'s),
/// over the view it is given, with no Stremio add-on to match; each load, and
/// each season's episodes, waits until the test answers it.
final class FakeTitleService implements TitleService {
  /// Every load asked, in order.
  final loads = <FakeTitleLoad>[];

  /// Every season's episodes asked, in order.
  final episodeLoads = <FakeEpisodesLoad>[];

  /// The app's resolve: no runtime is read but Stremio's, for a ref to
  /// match, and that one can't be built here, so it matches none. Nor is
  /// TMDB's client or AniList's: a TMDB or an AniList title is ready at once.
  final _resolver = AppTitleService(
    skyStream: () => throw StateError('resolve reads no SkyStream runtime'),
    cloudStream: () => throw StateError('resolve reads no CloudStream runtime'),
    stremio: () => throw StateError('no Stremio runtime in these tests'),
    tmdb: () => throw StateError('resolve reads no TMDB client'),
    aniList: () => throw StateError('resolve reads no AniList client'),
    locale: () => throw StateError('resolve reads no locale'),
    logoLanguage: () => throw StateError('resolve reads no language'),
    country: () => throw StateError('resolve reads no country'),
    animeLanguage: () => throw StateError('resolve reads no language'),
  );

  @override
  TitleResolution resolve(TitleTarget target, SearchableProviders providers) =>
      _resolver.resolve(target, providers);

  @override
  Future<LoadedTitle?> load(
    TitleTarget target,
    ResolutionReady ready, {
    required CallScope scope,
  }) {
    final load = FakeTitleLoad(target, ready, scope);
    loads.add(load);
    return load._answer.future;
  }

  /// The add-ons that a Stremio title's details are asked from, in order.
  List<AskedAddon> addons = const [];

  @override
  List<AskedAddon> askedAddons(StremioTitle target, ResolutionReady ready) =>
      addons;

  @override
  Future<List<Episode>> episodes(
    LoadedTitle title,
    int season, {
    required CallScope scope,
  }) {
    final load = FakeEpisodesLoad(title, season, scope);
    episodeLoads.add(load);
    return load._answer.future;
  }

  @override
  Future<List<Episode>> seasonOf(
    TmdbTitle target,
    int season, {
    required CallScope scope,
  }) {
    final load = FakeEpisodesLoad(null, season, scope);
    episodeLoads.add(load);
    return load._answer.future;
  }

  /// Every ask for a title's trailers, in order: what each gives.
  final trailerLoads = <Completer<List<TitleTrailer>>>[];

  @override
  Future<List<TitleTrailer>> trailers(
    LoadedTitle title, {
    required CallScope scope,
  }) {
    final load = Completer<List<TitleTrailer>>();
    trailerLoads.add(load);
    return load.future;
  }

  /// Whether there is a key for TMDB.
  @override
  bool mayAdd = true;

  /// Every ask for what TMDB adds to an extension's title, in order.
  final additions = <FakeAddition>[];

  @override
  Future<TmdbAddition?> addition(
    LoadedTitle title, {
    required CallScope scope,
  }) {
    final asked = FakeAddition(title, scope);
    additions.add(asked);
    return asked._answer.future;
  }

  /// Every season of TMDB's that was asked for the scores in it, in order.
  final scoreLoads = <FakeScoresLoad>[];

  @override
  Future<TmdbSeasonDetails> tmdbSeason(
    int tmdbId,
    int season, {
    required CallScope scope,
  }) {
    final asked = FakeScoresLoad(tmdbId, season, scope);
    scoreLoads.add(asked);
    return asked._answer.future;
  }
}

/// One ask of a [FakeTitleService] for season [season] of TMDB's series [tmdbId].
/// The test answers it.
final class FakeScoresLoad {
  FakeScoresLoad(this.tmdbId, this.season, this.scope);

  final int tmdbId;
  final int season;
  final CallScope scope;
  final _answer = Completer<TmdbSeasonDetails>();

  void answer(List<TmdbEpisode> episodes) => _answer.complete(
    TmdbSeasonDetails(tvId: tmdbId, number: season, episodes: episodes),
  );

  void fail(Object failure) => _answer.completeError(failure);
}

/// One ask of a [FakeTitleService] for what TMDB adds to [title]. The test
/// answers it.
final class FakeAddition {
  FakeAddition(this.title, this.scope);

  final LoadedTitle title;
  final CallScope scope;
  final _answer = Completer<TmdbAddition?>();

  void answer(TmdbAddition? addition) => _answer.complete(addition);

  void fail(Object failure) => _answer.completeError(failure);
}

/// Lets a title that has landed be read as far as its page needs it: what was
/// watched of it comes after it, and its episodes' marks a turn of the event
/// loop later. Its fade, where it has one, is still to come.
Future<void> letLand(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(Duration.zero);
  }
}

/// Finds a title's ids as a test says: [asked] holds each search, unanswered
/// until the test answers it.
final class FakeTitleIds implements TitleIdFinder {
  final List<FakeIdSearch> asked = [];

  @override
  Stream<TitleIds> find(
    MultimediaItem item, {
    required bool isAnime,
    KnownTitle? known,
    required CallScope scope,
  }) {
    final search = FakeIdSearch(item, scope, isAnime: isAnime);
    asked.add(search);
    return search._found.stream;
  }
}

/// One search of [FakeTitleIds].
final class FakeIdSearch {
  FakeIdSearch(this.item, this.scope, {required this.isAnime});

  final MultimediaItem item;
  final CallScope scope;
  final bool isAnime;
  final _found = StreamController<TitleIds>();

  /// It finds [ids], and may find more.
  void finds(TitleIds ids) => _found.add(ids);

  void fails(Object error) => _found.addError(error);

  void ends() => unawaited(_found.close());
}

/// The overrides that put [service] and the views of [views] under the
/// title page, with what [history] and [marks] say was watched, and what
/// [bookmarks] has: nothing, without them. No extension is one for adults, unless
/// [adultCheck] says so.
List<Override> titleOverrides({
  required FakeTitleService service,
  required Stream<SearchableProviders> views,
  OtherPlayer? otherPlayer,
  HistoryStore? history,
  EpisodeWatchStore? marks,
  FakeBookmarks? bookmarks,
  FakeSearchSources? sources,
  SafeStartDecision? decision = SafeStartDecision.normal,
  FakeTitleIds? ids,
  AdultCheck? adultCheck,
}) => [
  titleServiceProvider.overrideWithValue(service),
  titleIdFinderProvider.overrideWithValue(ids ?? FakeTitleIds()),
  adultCheckProvider.overrideWithValue(adultCheck ?? (_) async => false),
  searchableProvidersProvider.overrideWith((ref) => views),
  otherPlayerProvider.overrideWithValue(otherPlayer),
  historyStoreProvider.overrideWithValue(history ?? FakeHistory()),
  episodeWatchStoreProvider.overrideWithValue(marks ?? FakeMarks()),
  bookmarkStoreProvider.overrideWithValue(bookmarks ?? FakeBookmarks()),
  // What a TMDB or an AniList title's page asks its Available Sources by.
  if (decision != null) ...[
    safeStartDecisionProvider.overrideWithValue(decision),
    searchSourcesProvider.overrideWithValue(sources ?? FakeSearchSources()),
    extensionSchedulerProvider.overrideWith((ref) {
      final scheduler = LaneScheduler(
        limits: const LaneLimits(js: 8, cloudstream: 8, http: 8),
      );
      ref.onDispose(scheduler.close);
      return scheduler;
    }),
  ],
];
