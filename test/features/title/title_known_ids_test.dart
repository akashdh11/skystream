// A play from a page of TMDB's, in Explore say (T15 of the full round): Play there
// opens the page of an extension that has the title, to play it at once. Many send no
// id with it. The play goes under the number of TMDB's page then, or nobody hears that
// it was watched.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:skystream/common/browse/title_seeds.dart' show TitleSeed;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show safeStartDecisionProvider;
import 'package:skystream/common/extensions/adult_plugins.dart' show AdultCheck;
import 'package:skystream/common/extensions/extension_providers.dart'
    show extensionSchedulerProvider;
import 'package:skystream/common/extensions/host_checks.dart'
    show hostChecksProvider;
import 'package:skystream/common/extensions/search_sources.dart'
    show searchSourcesProvider;
import 'package:skystream/common/extensions/sources_request.dart';
import 'package:skystream/common/extensions/title_facts.dart';
import 'package:skystream/common/extensions/title_service.dart';
import 'package:skystream/common/navigation/app_navigator_provider.dart'
    show appNavigatorProvider;
import 'package:skystream/common/tracking/tracker.dart' show Tracker;
import 'package:skystream/features/title/application/title_view_state.dart'
    show TitleLoaded;

import '../../app/support/test_preferences.dart';
import '../../support/search_fakes.dart'
    show FakeSearchHostChecks, FakeSearchSources;
import '../accounts/support/reports_rig.dart' show reportsTest;
import '../developer/support/fakes.dart' show FakeNavigator;
import 'support/page_support.dart';
import 'support/play_fakes.dart' show NoPrompts;
import 'support/sources_fakes.dart';
import 'support/title_fakes.dart';

const _name = 'Glass Harbor';

/// TMDB's title 7, of 2021 as the extension's.
LoadedTitle _atTmdb(TmdbKind kind) {
  final title = tmdbLoaded(kind: kind, id: 7, title: _name, seasons: const [1]);
  return LoadedTitle(
    title.item.copyWith(year: 2021),
    title.origin,
    facts: const TitleFacts(source: TmdbSource()),
  );
}

LoadedTitle _atTheExtension(TmdbKind kind) => switch (kind) {
  TmdbKind.movie => skyLoaded(),
  TmdbKind.tv => skyLoaded(
    type: MultimediaContentType.series,
    episodes: episodesAt('https://site.test', 4),
  ),
};

/// What the page of TMDB's title of [kind] hands to that of the extension that has it.
Future<TitleSeed> _seed(TmdbKind kind) async {
  final title = _atTmdb(kind);
  final service = FakeTitleService();
  final views = viewStream();
  final sources = FakeSearchSources();
  final page = openPageOf(
    targetOf(title).target,
    service,
    views,
    more: [
      preferencesProvider.overrideWithValue(await testPreferences({})),
      searchSourcesProvider.overrideWithValue(sources),
      hostChecksProvider.overrideWithValue(FakeSearchHostChecks()),
      safeStartDecisionProvider.overrideWithValue(SafeStartDecision.normal),
      extensionSchedulerProvider.overrideWith((ref) {
        final scheduler = LaneScheduler(
          limits: const LaneLimits(js: 8, cloudstream: 8, http: 8),
        );
        ref.onDispose(scheduler.close);
        return scheduler;
      }),
    ],
  );
  page.container.listen(page.key.sources, (_, _) {});
  final entry = skyEntry(skyPlugin.id);
  await give(views, viewOf([entry]));
  service.loads.last.answer(title);
  await pumpEventQueue();
  final search = page.container.read(page.key.sources.notifier)..start();
  await pumpEventQueue();
  sources.searchOf(entry).answer([_name]);
  await pumpEventQueue();
  return search.seedOf(page.container.read(page.key.sources).cards.single);
}

/// What the player is handed by the page of [loaded], opened with [seed], for a play
/// that is pressed in the very moment that its title is there.
Future<PlayerLaunch> _played(
  LoadedTitle loaded,
  TitleSeed seed, {
  Episode? episode,
  AdultCheck? adultCheck,
}) async {
  final service = FakeTitleService();
  final views = viewStream();
  final navigator = FakeNavigator();
  final ids = FakeTitleIds();
  final page = openPageOf(
    seed.item.target,
    service,
    views,
    seed: seed,
    ids: ids,
    adultCheck: adultCheck,
    more: [
      preferencesProvider.overrideWithValue(await testPreferences({})),
      appNavigatorProvider.overrideWithValue(navigator),
    ],
  );
  final played = Completer<void>();
  page.container.listen(page.key.load, (_, next) {
    if (played.isCompleted || next is! TitleLoaded) return;
    played.complete(
      page.launch.playProvider(
        SourcesRequest(title: loaded, episode: episode),
        prompts: const NoPrompts(),
      ),
    );
  });
  await give(views, viewOf([skyEntry(skyPlugin.id)]));
  service.loads.last.answer(loaded);
  await played.future;
  return navigator.launches.single;
}

void main() {
  late PlayerLaunch film, episode;

  setUp(() async {
    film = await _played(
      _atTheExtension(TmdbKind.movie),
      await _seed(TmdbKind.movie),
    );
    final show = _atTheExtension(TmdbKind.tv);
    episode = await _played(
      show,
      await _seed(TmdbKind.tv),
      episode: show.item.episodes![3],
    );
  });

  test("goes under the number of TMDB's page, a film and an episode", () {
    for (final launch in [film, episode]) {
      expect(launch.item.tmdbId, 7);
      expect(launch.item.imdbId, 'tt900000001');
      expect(launch.item.url, skyLoaded().item.url, reason: 'the history key');
    }
  });

  reportsTest('reaches Trakt and Simkl', (rig) {
    rig.signIn(const [Tracker.trakt, Tracker.simkl]);
    rig.watched(film.item, null);
    rig.watched(episode.item, episode.episode, session: 'another');
    expect(rig.services.told, [
      'trakt stop 100 tt900000001',
      'simkl watched tt900000001',
      'trakt stop 100 tt900000001 s1e4',
      'simkl watched tt900000001 s1e4',
    ]);
  });

  test(
    'goes without it where the extension has another title of the name, or is '
    'not known to be for everybody',
    () async {
      final seed = await _seed(TmdbKind.movie);
      final title = skyLoaded();
      final remake = LoadedTitle(title.item.copyWith(year: 1984), title.origin);
      expect((await _played(remake, seed)).item.tmdbId, isNull);
      final show = _atTheExtension(TmdbKind.tv);
      expect((await _played(show, seed)).item.tmdbId, isNull);
      for (final said in [true, null]) {
        final launch = await _played(
          title,
          seed,
          adultCheck: (_) async => said,
        );
        expect(launch.item.tmdbId, isNull);
      }
    },
  );

  test(
    'waits no longer than a moment to hear that it is for everybody',
    () async {
      final launch = await _played(
        skyLoaded(),
        await _seed(TmdbKind.movie),
        adultCheck: (_) => Completer<bool?>().future,
      );
      expect(launch.item.tmdbId, isNull);
    },
  );
}
