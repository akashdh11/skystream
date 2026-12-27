// Plan 4D (4D-R13; Task 4D-8): a page looks for the ids its title came without,
// in the background, and hands them to the player with what is played from then
// on. What the history, the bookmark and a download are kept by stays.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart' show TmdbNoKey, TmdbOffline;
import 'package:skystream/common/extensions/adult_plugins.dart' show AdultCheck;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/extensions/sources_request.dart';
import 'package:skystream/common/extensions/title_facts.dart';
import 'package:skystream/common/extensions/title_service.dart';
import 'package:skystream/common/extensions/tmdb_addition.dart';
import 'package:skystream/common/metadata/title_ids.dart';
import 'package:skystream/common/metadata/tmdb_key.dart' show keepTmdbKey;
import 'package:skystream/common/navigation/app_navigator_provider.dart'
    show appNavigatorProvider;
import 'package:skystream/features/title/application/title_play.dart';

import '../../app/support/test_preferences.dart';
import '../developer/support/fakes.dart' show FakeNavigator;
import 'support/page_support.dart';
import 'support/play_fakes.dart' show NoPrompts;
import 'support/sources_fakes.dart';
import 'support/title_fakes.dart';

const _found = TitleIds(tmdbId: 7, imdbId: 'tt0000007');

Future<(HeldPage, FakeTitleIds)> _open(
  LoadedTitle title, {
  AdultCheck? adultCheck,
  FakeTitleService? from,
}) async {
  final service = from ?? FakeTitleService();
  final ids = FakeTitleIds();
  final views = viewStream();
  final page = openPageOf(
    targetOf(title).target,
    service,
    views,
    ids: ids,
    adultCheck: adultCheck,
    more: [preferencesProvider.overrideWithValue(await testPreferences({}))],
  );
  await give(views, viewOf([skyEntry('com.example.plugin')]));
  expect(ids.asked, isEmpty, reason: 'nothing before the title is here');
  service.loads.single.answer(title);
  await pumpEventQueue();
  return (page, ids);
}

void main() {
  test('it is asked once, for the title as the player gets it', () async {
    final title = skyLoaded();
    final (page, ids) = await _open(title);
    expect(ids.asked.single.item, playedItemOf(title));
    expect(page.container.read(page.key.foundIds), isNull);
    ids.asked.single.finds(_found);
    await pumpEventQueue();
    expect(page.container.read(page.key.foundIds), _found);
    const both = TitleIds(tmdbId: 7, imdbId: 'tt0000007', aniListId: 9);
    ids.asked.single
      ..finds(both)
      ..ends();
    await pumpEventQueue();
    expect(page.container.read(page.key.foundIds), both);
    expect(ids.asked, hasLength(1));
  });

  test(
    'a failure is nobody\'s to hear of, and is not asked again here',
    () async {
      final (page, ids) = await _open(skyLoaded());
      ids.asked.single
        ..fails(const TmdbOffline())
        ..ends();
      await pumpEventQueue();
      expect(page.container.read(page.key.foundIds), isNull);
      page.cover();
      await pumpEventQueue();
      page.uncover();
      await pumpEventQueue();
      expect(ids.asked, hasLength(1));
    },
  );

  test("what a provider's page is filled with is not handed on: it can be the "
      "whole show's, where the provider has one season", () async {
    final service = FakeTitleService();
    final title = LoadedTitle(
      skyLoaded().item.copyWith(cast: const [], trailers: const []),
      skyLoaded().origin,
    );
    final (page, ids) = await _open(title, from: service);
    service.additions.single.answer(
      TmdbAddition(
        facts: const TitleFacts(source: TmdbSource()),
        cast: [Actor(name: 'Their person')],
        ids: const TitleIds(tmdbId: 99, imdbId: 'tt0000099'),
        isOneAnimeEntry: true,
      ),
    );
    await pumpEventQueue();
    expect(page.container.read(page.key.addition).addition, isNotNull);
    expect(page.container.read(page.key.foundIds), isNull);
    expect(ids.asked.single.item, playedItemOf(title));
    expect(ids.asked.single.isAnime, isFalse);
    ids.asked.single.finds(_found);
    await pumpEventQueue();
    expect(page.container.read(page.key.foundIds), _found);
  });

  test('nothing is looked up for a title for adults, or of an extension that '
      'brings them, has not said, or can not be read', () async {
    final (_, own) = await _open(
      LoadedTitle(skyLoaded().item.copyWith(isAdult: true), skyLoaded().origin),
    );
    expect(own.asked, isEmpty);
    for (final AdultCheck check in [
      (_) async => true,
      (_) async => null,
      (_) async => throw const FormatException('made up'),
    ]) {
      final (page, ids) = await _open(skyLoaded(), adultCheck: check);
      expect(ids.asked, isEmpty);
      expect(page.container.read(page.key.foundIds), isNull);
    }
  });

  test('a covered page ends it, and asks again on the way back', () async {
    final (page, ids) = await _open(skyLoaded());
    page.cover();
    await pumpEventQueue();
    expect(ids.asked.single.scope.isCancelled, isTrue);
    ids.asked.single
      ..finds(_found)
      ..ends();
    await pumpEventQueue();
    page.uncover();
    await pumpEventQueue();
    expect(ids.asked, hasLength(2));
    expect(page.container.read(page.key.foundIds), isNull);
    ids.asked.last
      ..finds(_found)
      ..ends();
    await pumpEventQueue();
    expect(page.container.read(page.key.foundIds), _found);
    page.cover();
    await pumpEventQueue();
    page.uncover();
    await pumpEventQueue();
    expect(ids.asked, hasLength(2), reason: 'it has them');
  });

  test('for another TMDB key a title is looked up again that has no id, once '
      'its page is there', () async {
    addTearDown(() => TmdbConfig.setUserApiKey(null));
    final (page, ids) = await _open(skyLoaded());
    ids.asked.single
      ..fails(const TmdbNoKey())
      ..ends();
    await pumpEventQueue();
    page.cover();
    await keepTmdbKey(page.container.read, 'fixture-one');
    await pumpEventQueue();
    expect(ids.asked, hasLength(1), reason: 'the page is covered');
    page.uncover();
    await pumpEventQueue();
    expect(ids.asked, hasLength(2));
    ids.asked.last
      ..finds(_found)
      ..ends();
    await pumpEventQueue();
    expect(page.container.read(page.key.foundIds), _found);
    await keepTmdbKey(page.container.read, 'fixture-other');
    await pumpEventQueue();
    expect(ids.asked, hasLength(2), reason: 'it has them');
  });

  test('for another TMDB key a title with an id of its own is not looked up '
      'again', () async {
    addTearDown(() => TmdbConfig.setUserApiKey(null));
    final (page, ids) = await _open(stremioLoaded());
    ids.asked.single.ends();
    await pumpEventQueue();
    await keepTmdbKey(page.container.read, 'fixture-one');
    await pumpEventQueue();
    expect(ids.asked, hasLength(1));
  });

  test('a page that goes takes it along', () async {
    final (page, ids) = await _open(skyLoaded());
    page.close();
    await pumpEventQueue();
    expect(ids.asked.single.scope.isCancelled, isTrue);
    ids.asked.single
      ..finds(_found)
      ..ends();
    await pumpEventQueue();
  });

  group('an anime of one season, or a film', () {
    LoadedTitle show(MultimediaContentType type, List<int> seasons) =>
        LoadedTitle(
          MultimediaItem(
            title: 'Frost Lantern',
            url: 'https://site.test/frost',
            posterUrl: '',
            contentType: type,
            provider: skyPlugin.id,
            episodes: [
              for (final (index, season) in seasons.indexed)
                Episode(
                  name: 'Part $index',
                  url: 'https://site.test/frost/$index',
                  season: season,
                  episode: index + 1,
                ),
            ],
          ),
          const ProviderOrigin(plugin: skyPlugin),
        );
    LoadedTitle tmdb(
      String? language,
      List<int> seasons, {
      TmdbKind kind = TmdbKind.tv,
    }) {
      final loaded = tmdbLoaded(kind: kind, id: 1001, seasons: seasons);
      return LoadedTitle(
        loaded.item,
        loaded.origin,
        facts: TitleFacts(
          source: const TmdbSource(),
          originalLanguage: language,
        ),
      );
    }

    for (final (what, title, isAnime) in [
      ('with one', show(MultimediaContentType.anime, [1, 1]), true),
      ('that says no season', show(MultimediaContentType.anime, [0, 0]), true),
      ('with two', show(MultimediaContentType.anime, [1, 2]), false),
      ('that is a series', show(MultimediaContentType.series, [1, 1]), false),
      ("of TMDB's, Japanese", tmdb('ja', [0, 1]), true),
      ("of TMDB's, with two", tmdb('ja', [1, 2]), false),
      ("of TMDB's, in English", tmdb('en', [1]), false),
      ("of TMDB's, in no language", tmdb(null, [1]), false),
      ('a Japanese film', tmdb('ja', [], kind: TmdbKind.movie), true),
      ('a film in English', tmdb('en', [], kind: TmdbKind.movie), false),
      ("a site's film", show(MultimediaContentType.movie, []), false),
    ]) {
      test('$what: $isAnime', () async {
        final (_, ids) = await _open(title);
        expect(ids.asked.single.isAnime, isAnime);
      });
    }
  });

  test('what was pressed before they came is played without, and the next with '
      'them', () async {
    final service = FakeTitleService();
    final ids = FakeTitleIds();
    final views = viewStream();
    final navigator = FakeNavigator();
    final title = skyLoaded();
    final page = openPageOf(
      targetOf(title).target,
      service,
      views,
      ids: ids,
      more: [appNavigatorProvider.overrideWithValue(navigator)],
    );
    await give(views, viewOf([skyEntry('com.example.plugin')]));
    service.loads.single.answer(title);
    await pumpEventQueue();
    final request = SourcesRequest(title: title);
    Future<void> play() =>
        page.launch.playProvider(request, prompts: const NoPrompts());
    await play();
    ids.asked.single.finds(_found);
    await pumpEventQueue();
    await play();
    expect(
      [for (final launch in navigator.launches) launch.item.tmdbId],
      [title.item.tmdbId, 7],
    );
  });

  test('they go to the player, and what the title is kept by stays', () {
    final title = skyLoaded();
    final request = SourcesRequest(title: title);
    final before = providerLaunchOf(request).item;
    final after = providerLaunchOf(request, ids: _found).item;
    expect((after.tmdbId, after.imdbId), (7, 'tt0000007'));
    expect(after.url, before.url);
    expect(after.provider, before.provider);
    expect(downloadKeyOf(after, null), downloadKeyOf(before, null));
  });
}
