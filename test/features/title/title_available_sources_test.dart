// The search behind Available Sources (plan 4D, 4D-R6; Task 4D-3): whom it
// asks, by which names and when, and what a person sees of it, one state after
// another. Which hit is the title is title_closeness_test.dart's.
import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart' show TmdbOffline;
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_test/thread_time.dart';
import 'package:skystream/common/browse/title_seeds.dart' show TitleSeed;
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show safeStartDecisionProvider;
import 'package:skystream/common/extensions/extension_providers.dart'
    show extensionSchedulerProvider;
import 'package:skystream/common/extensions/host_checks.dart';
import 'package:skystream/common/extensions/provider_kinds.dart'
    show ProviderKind;
import 'package:skystream/common/extensions/search_sources.dart'
    show searchSourcesProvider;
import 'package:skystream/common/extensions/searchable_providers.dart';
import 'package:skystream/common/extensions/title_facts.dart';
import 'package:skystream/common/extensions/title_service.dart';
import 'package:skystream/features/title/application/title_sources.dart';

import '../../support/search_fakes.dart';
import 'support/page_support.dart';
import 'support/page_view_support.dart' show seedOf;
import 'support/sources_fakes.dart';
import 'support/title_fakes.dart' show FakeTitleService;

final _alpha = skyEntry('alpha'), _beta = csEntry('Beta');
final _gamma = skyEntry('gamma');

/// A provider of live channels alone.
SearchableProvider _live(String name) => SearchableProvider(
  id: 'skystream:$name',
  system: ExtensionSystem.skystream,
  plugin: ExtensionId(ExtensionSystem.skystream, name),
  name: name,
  state: SearchableState.ready,
  kinds: const {ProviderKind.live},
);

/// A title page with its search, and every state that this took.
final class _Page {
  _Page(this.page, this.service, this.sources, this.checks, this._views) {
    _views.onListen = () => reads++;
    page.container.listen<TitleSourcesState>(
      page.key.sources,
      (_, next) => states.add(next),
      fireImmediately: true,
    );
  }

  final HeldPage page;
  final FakeTitleService service;
  final FakeSearchSources sources;
  final FakeSearchHostChecks checks;
  final StreamController<SearchableProviders> _views;

  /// How often the list was read since the page opened.
  int reads = 0;

  final states = <TitleSourcesState>[];

  TitleSources get search => page.container.read(page.key.sources.notifier);
  TitleSourcesState get now => page.container.read(page.key.sources);

  Future<void> list(List<SearchableProvider> providers) =>
      give(_views, viewOf(providers));

  /// The list of the person's providers can't be read. An [Error], as here
  /// unless [failure] is another, isn't read again by itself.
  Future<void> cannotList([Object? failure]) async {
    _views.addError(failure ?? StateError('made up'));
    await pumpEventQueue();
  }

  Future<void> start() async {
    search.start();
    await pumpEventQueue();
  }

  Future<void> land(LoadedTitle title) async {
    service.loads.last.answer(title);
    await pumpEventQueue();
  }

  /// The title's load fails, for want of a network.
  Future<void> fall() async {
    service.loads.last.fail(const TmdbOffline());
    await pumpEventQueue();
  }

  /// The last search of [provider] finds [titles].
  Future<void> finds(
    SearchableProvider provider,
    List<String> titles, {
    Map<String, int> years = const {},
  }) async {
    sources.searchOf(provider).answer(titles, years: years);
    await pumpEventQueue();
  }

  /// The last search of [provider] fails, for want of a network unless
  /// [failure] is another.
  Future<void> fails(SearchableProvider provider, [Object? failure]) async {
    sources
        .searchOf(provider)
        .fail(failure ?? ExtensionNetworkFailed(provider.plugin, 'made up'));
    await pumpEventQueue();
  }

  /// What was asked, in order: whom, and by which name.
  List<String> get asked => [
    for (final one in sources.searches) '${one.provider.name}: ${one.query}',
  ];

  /// What a person has seen, each only once in a row: the slot, how many have
  /// it of how many asked, how many didn't answer, and "…" while it goes on.
  List<String> get story {
    final seen = <String>[];
    for (final state in states) {
      final text =
          '${state.slot.name} ${state.having}/${state.asked}'
          '${state.unanswered == 0 ? '' : ' -${state.unanswered}'}'
          '${state.isSearching ? ' …' : ''}';
      if (seen.isEmpty || seen.last != text) seen.add(text);
    }
    return seen;
  }

  List<String> get cards => [for (final card in now.cards) card.hit.title];
}

Future<_Page> _open(
  LoadedTitle title, {
  List<SearchableProvider>? providers,
  TitleSeed? seed,
  SafeStartDecision decision = SafeStartDecision.normal,
  LaneLimits lanes = const LaneLimits(js: 8, cloudstream: 8, http: 8),
  bool isListed = true,
}) async {
  final service = FakeTitleService();
  final sources = FakeSearchSources();
  final checks = FakeSearchHostChecks();
  final views = viewStream();
  final page = _Page(
    openPageOf(
      targetOf(title).target,
      service,
      views,
      seed: seed,
      more: [
        searchSourcesProvider.overrideWithValue(sources),
        hostChecksProvider.overrideWithValue(checks),
        safeStartDecisionProvider.overrideWithValue(decision),
        extensionSchedulerProvider.overrideWith((ref) {
          final scheduler = LaneScheduler(limits: lanes);
          ref.onDispose(scheduler.close);
          return scheduler;
        }),
      ],
    ),
    service,
    sources,
    checks,
    views,
  );
  if (isListed) await page.list(providers ?? [_alpha, _beta]);
  return page;
}

final _film = tmdbLoaded(title: 'Glass Harbor');

/// [_film] as it was called where it was made.
LoadedTitle _called(String original) => LoadedTitle(
  _film.item,
  _film.origin,
  facts: TitleFacts(source: const TmdbSource(), originalTitle: original),
);

void main() {
  group("providers whose list can't be read", () {
    test('it stops searching and says so, and Retry reads the list again, '
        'until it is there', () async {
      final page = await _open(_film, isListed: false);
      await page.start();
      expect(page.story, ['asking 0/0 …']);
      await page.cannotList();
      expect(page.story, ['asking 0/0 …', 'unread 0/0']);
      page.search.retry();
      await pumpEventQueue();
      await page.cannotList();
      expect(page.now.slot, SourcesSlot.unread);
      page.search.retry();
      await pumpEventQueue();
      await page.list([_alpha]);
      expect(page.asked, ['alpha: Glass Harbor']);
      expect(page.story, ['asking 0/0 …', 'unread 0/0', 'asking 0/1 …']);
      await page.finds(_alpha, ['Glass Harbor']);
      expect(page.story.last, 'cards 1/1');
    });

    test(
      'it is known also where that was found out before the search began, or '
      'while the page was covered',
      () async {
        var page = await _open(_film, isListed: false);
        await page.cannotList();
        await page.start();
        expect(page.now.slot, SourcesSlot.unread);

        page = await _open(_film, isListed: false);
        await page.start();
        page.search.cover();
        await page.cannotList();
        page.search.uncover();
        await pumpEventQueue();
        expect(page.now.slot, SourcesSlot.unread);
        await page.list([_alpha]);
        expect(page.now.slot, SourcesSlot.asking);
        expect(page.asked, ['alpha: Glass Harbor']);
      },
    );

    test('a failure that is over with the second read is never told', () async {
      final page = await _open(_film, isListed: false);
      await page.start();
      page.reads = 0;
      await page.cannotList(const FormatException('made up'));
      // The app reads it again after 200 ms.
      while (page.reads == 0) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      await page.list([_alpha]);
      expect(page.story, ['asking 0/0 …', 'asking 0/1 …']);
      expect(page.asked, ['alpha: Glass Harbor']);
    });

    test('a list that was there once and then fails changes nothing', () async {
      final page = await _open(_film);
      await page.start();
      await page.cannotList();
      expect(page.now.slot, SourcesSlot.asking);
      await page.finds(_alpha, ['Glass Harbor']);
      await page.finds(_beta, ['Glass Harbor']);
      expect(page.story.last, 'cards 2/2');
    });
  });

  group('whom it asks, and when', () {
    test('nobody until the page says so, and then each once, by the name the '
        'card had, before the title is here', () async {
      final page = await _open(
        _film,
        seed: seedOf(_film, type: MultimediaContentType.movie, year: 2024),
        providers: [_alpha, _beta, addonEntry('addon.test'), nuvioEntry],
      );
      expect(page.asked, isEmpty);
      expect(page.now.slot, SourcesSlot.asking);
      await page.start();
      await page.start();
      expect(page.asked, ['alpha: Glass Harbor', 'Beta: Glass Harbor']);
      expect(page.sources.stremio, isEmpty);
      expect(page.sources.tmdb, isEmpty);
      expect(
        page.sources.searches.map((search) => search.priority),
        everyElement(CallPriority.onScreen),
      );
      await page.land(_film);
      expect(page.asked, hasLength(2));
    });

    test('nobody who has only live channels', () async {
      final page = await _open(_film, providers: [_alpha, _live('tv')]);
      await page.start();
      expect(page.asked, ['alpha: Glass Harbor']);
      expect(page.now.asked, 1);
    });

    test('no one is on: said at once, and one that is switched on is '
        'asked', () async {
      final page = await _open(
        _film,
        providers: [_live('tv'), addonEntry('addon.test')],
      );
      await page.start();
      expect(page.now.slot, SourcesSlot.nobodyOn);
      expect(page.now.isSearching, isFalse);
      await page.list([_alpha]);
      expect(page.asked, ['alpha: Glass Harbor']);
      expect(page.now.slot, SourcesSlot.asking);
    });

    test('nobody while extensions are off for this launch', () async {
      final page = await _open(
        _film,
        decision: const SafeStartDecision(
          skipExtensions: true,
          failedStarts: 3,
        ),
      );
      await page.start();
      expect(page.now.slot, SourcesSlot.safeStart);
      expect(page.asked, isEmpty);
    });

    test('one that still loads is waited for, asked once it is ready, and '
        'gone from the count when it has only live channels', () async {
      final loading = skyEntry('gamma', state: SearchableState.pending);
      final page = await _open(_film, providers: [_alpha, loading]);
      await page.start();
      await page.finds(_alpha, const []);
      await page.land(_film);
      expect(page.now.slot, SourcesSlot.asking);
      expect(page.now.asked, 2);
      await page.list([_alpha, _gamma]);
      expect(page.asked.last, 'gamma: Glass Harbor');
      await page.finds(_gamma, ['Glass Harbor']);
      expect(page.now.having, 1);
      page.page.container.dispose();

      final live = await _open(_film, providers: [_alpha, loading]);
      await live.start();
      await live.finds(_alpha, const []);
      await live.land(_film);
      await live.list([_alpha, _live('gamma')]);
      expect(live.asked, hasLength(1));
      expect(live.story.last, 'none 0/1');
    });
  });

  group('what a person sees', () {
    test('of a fast provider and a slow one', () async {
      final page = await _open(_film);
      await page.land(_film);
      await page.start();
      await page.finds(_beta, ['Glass Harbor', 'The Glass Harbor Road']);
      await page.finds(_alpha, ['Glass Harbor (2024) 1080p']);
      expect(page.story, [
        'asking 0/0 …',
        'asking 0/2 …',
        'cards 1/2 …',
        'cards 2/2',
      ]);
      expect(page.cards, [
        'Glass Harbor',
        'The Glass Harbor Road',
        'Glass Harbor (2024) 1080p',
      ]);
      expect(
        [for (final card in page.now.cards) card.isClose],
        [true, false, true],
      );
      expect(page.now.cards.first.providerName, 'Beta');
      expect(page.now.cards.first.providerId, _beta.id);
    });

    test('when nobody has it', () async {
      final page = await _open(_film);
      await page.start();
      await page.finds(_alpha, const []);
      await page.finds(_beta, ['Another film']);
      // The title may bring a second name.
      expect(page.now.slot, SourcesSlot.asking);
      await page.land(_film);
      expect(page.story.last, 'none 0/2');
      expect(page.now.cards, isEmpty);
    });

    test('when some fail, and when all fail for want of a network', () async {
      final page = await _open(_film);
      await page.land(_film);
      await page.start();
      await page.fails(_alpha);
      expect(page.now.slot, SourcesSlot.asking);
      await page.finds(_beta, const []);
      expect(page.story.last, 'none 0/2 -1');
      page.page.container.dispose();

      final offline = await _open(_film);
      await offline.land(_film);
      await offline.start();
      await offline.fails(_alpha);
      await offline.fails(_beta);
      expect(offline.story.last, 'offline 0/2 -2');
      offline.page.container.dispose();

      final broken = await _open(_film);
      await broken.land(_film);
      await broken.start();
      await broken.fails(_alpha);
      await broken.fails(_beta, StateError('made up'));
      expect(broken.story.last, 'none 0/2 -2');
    });

    test('of one that could not be loaded: it did not answer', () async {
      final page = await _open(
        _film,
        providers: [
          _alpha,
          skyEntry('gamma', state: SearchableState.failed),
        ],
      );
      await page.land(_film);
      await page.start();
      expect(page.asked, ['alpha: Glass Harbor']);
      await page.finds(_alpha, ['Glass Harbor']);
      expect(page.story.last, 'cards 1/2 -1');
    });

    test('of one switched on in the middle, and of one switched off', () async {
      final page = await _open(_film);
      await page.land(_film);
      await page.start();
      await page.finds(_alpha, ['Glass Harbor']);
      await page.list([_gamma, _alpha, _beta]);
      expect(page.asked, hasLength(3));
      expect(page.now.asked, 3);
      await page.finds(_gamma, ['Glass Harbor HD']);
      expect(page.cards, ['Glass Harbor', 'Glass Harbor HD']);
      // One that owes an answer leaves the count, one that gave one stays.
      await page.list([_gamma]);
      expect(page.cards, ['Glass Harbor', 'Glass Harbor HD']);
      expect(page.story.last, 'cards 2/2');
    });
  });

  group('the second name', () {
    test('is asked of those that found nothing, and it never says "none" '
        'between', () async {
      final page = await _open(_film);
      await page.start();
      await page.finds(_alpha, const []);
      await page.finds(_beta, ['Glass Harbor']);
      expect(page.asked, hasLength(2));
      await page.land(_called('Port de verre'));
      expect(page.asked.skip(2), ['alpha: Port de verre']);
      await page.finds(_alpha, ['Port de verre VF']);
      expect(page.now.cards.last.isClose, isTrue);
      expect(page.story, [
        'asking 0/0 …',
        'asking 0/2 …',
        'cards 1/2 …',
        'cards 2/2',
      ]);
    });

    test('that finds nothing either ends it', () async {
      final page = await _open(_film, providers: [_alpha]);
      await page.start();
      await page.finds(_alpha, const []);
      await page.land(_called('Port de verre'));
      await page.finds(_alpha, const []);
      expect(page.asked, hasLength(2));
      expect(page.story, ['asking 0/0 …', 'asking 0/1 …', 'none 0/1']);
    });

    test('is none in another script, one that says the same, or that of a '
        'title that does not load', () async {
      for (final original in ['硝子の港', 'GLASS HARBOR', ' ']) {
        final page = await _open(_film, providers: [_alpha]);
        await page.land(_called(original));
        await page.start();
        await page.finds(_alpha, const []);
        expect(page.asked, hasLength(1), reason: original);
        expect(page.now.slot, SourcesSlot.none, reason: original);
        page.page.container.dispose();
      }
      final page = await _open(_film, providers: [_alpha]);
      await page.start();
      await page.finds(_alpha, const []);
      expect(page.now.slot, SourcesSlot.asking);
      page.service.loads.single.fail(const TmdbOffline());
      await pumpEventQueue();
      expect(page.asked, hasLength(1));
      expect(page.now.slot, SourcesSlot.none);
    });

    test('of an anime is its romaji one, and its search waits for the '
        'title', () async {
      final bare = aniListLoaded(title: 'Frost Lantern Final Season');
      final anime = LoadedTitle(
        bare.item,
        bare.origin,
        facts: const TitleFacts(
          source: AniListSource(),
          entry: AnimeNames(
            english: 'Frost Lantern Final Season',
            romaji: 'Toumei no Akari',
          ),
        ),
      );
      final page = await _open(anime, providers: [_alpha]);
      await page.start();
      expect(page.asked, isEmpty);
      expect(page.now.slot, SourcesSlot.asking);
      await page.land(anime);
      expect(page.asked, ['alpha: frost lantern']);
      await page.finds(_alpha, const []);
      expect(page.asked.last, 'alpha: Toumei no Akari');
      await page.finds(_alpha, ['Toumei no Akari']);
      expect(page.story.last, 'cards 1/1');
    });

    test('is not waited for when an anime does not load: its card\'s name is '
        'asked by', () async {
      final anime = aniListLoaded(title: 'Toumei no Akari');
      final page = await _open(anime, providers: [_alpha], seed: seedOf(anime));
      await page.start();
      expect(page.asked, isEmpty);
      await page.fall();
      expect(page.asked, ['alpha: Toumei no Akari']);
      await page.finds(_alpha, ['Toumei no Akari']);
      expect(page.story.last, 'cards 1/1');
    });

    test('and with no name at all it ends, with nobody asked', () async {
      final page = await _open(
        aniListLoaded(title: ''),
        providers: [_alpha, _beta],
      );
      await page.start();
      expect(page.now.slot, SourcesSlot.asking);
      await page.fall();
      expect(page.asked, isEmpty);
      expect(page.story.last, 'none 0/2');
    });
  });

  group('the cards', () {
    test('of a provider come close ones first, and behind all that '
        'stand', () async {
      final page = await _open(_film);
      await page.land(_film);
      await page.start();
      await page.finds(_alpha, ['Glass Harbor Nights', 'Glass Harbor']);
      expect(page.cards, ['Glass Harbor', 'Glass Harbor Nights']);
      await page.finds(_beta, ['Glass Harbor 720p']);
      expect(page.cards, [
        'Glass Harbor',
        'Glass Harbor Nights',
        'Glass Harbor 720p',
      ]);
    });

    test('a film of another year stays, and is not the title', () async {
      final dated = LoadedTitle(_film.item.copyWith(year: 2024), _film.origin);
      final page = await _open(dated, providers: [_alpha]);
      await page.land(dated);
      await page.start();
      await page.finds(
        _alpha,
        ['Glass Harbor', 'Glass Harbor HD', 'Glass Harbor 720p'],
        years: {'Glass Harbor': 1987, 'Glass Harbor HD': 2023},
      );
      expect(page.cards, [
        'Glass Harbor HD',
        'Glass Harbor 720p',
        'Glass Harbor',
      ]);
      expect(
        [for (final card in page.now.cards) card.isClose],
        [true, true, false],
      );
    });

    test('of a name of one word are only those with that name', () async {
      final nightjar = tmdbLoaded(title: 'Nightjar');
      final page = await _open(nightjar, providers: [_alpha]);
      await page.land(nightjar);
      await page.start();
      await page.finds(_alpha, [
        'Children of Nightjar',
        'Nightjar Hindi Dubbed',
      ]);
      expect(page.cards, ['Nightjar Hindi Dubbed']);
    });

    test('are the very same list when only a number or a check '
        'changed', () async {
      final page = await _open(_film);
      await page.land(_film);
      await page.start();
      await page.finds(_alpha, ['Glass Harbor']);
      final cards = page.now.cards;
      await page.fails(_beta);
      expect(page.now.unanswered, 1);
      expect(page.now.cards, same(cards));
    });

    test('open their page with their own art, and the ids where they are the '
        'title', () async {
      final page = await _open(_film, providers: [_alpha]);
      await page.start();
      await page.finds(_alpha, ['Glass Harbor', 'Glass Harbor Nights']);
      final [close, other] = page.now.cards;
      expect(page.search.seedOf(close).tmdbId, 1);
      expect(page.search.seedOf(close).imdbId, isNull);
      await page.land(_film);
      final seed = page.search.seedOf(close);
      expect((seed.tmdbId, seed.imdbId), (1, 'tt900000001'));
      expect(seed.item.target, close.hit.target);
      expect(seed.item.title, 'Glass Harbor');
      expect(seed.known?.title.id, 1);
      expect(seed.known?.imdbId, 'tt900000001');
      final none = page.search.seedOf(other);
      expect((none.tmdbId, none.imdbId, none.known), (null, null, null));
    });

    test('and the ids too where only the name that came with the details is '
        "the card's", () async {
      final nights = LoadedTitle(
        _film.item.copyWith(title: 'Glass Harbor Nights'),
        _film.origin,
      );
      final page = await _open(
        nights,
        providers: [_alpha],
        seed: seedOf(nights, title: 'Glass Harbor'),
      );
      await page.start();
      await page.finds(_alpha, ['Glass Harbor Nights']);
      final card = page.now.cards.single;
      expect(card.isClose, isFalse);
      expect(page.search.seedOf(card).tmdbId, isNull);
      await page.land(nights);
      expect(page.now.cards.single, same(card));
      expect(page.search.seedOf(card).tmdbId, 1);
    });

    test('and not the ids of a namesake, once the year is known that its card '
        'came without', () async {
      final dated = LoadedTitle(_film.item.copyWith(year: 2026), _film.origin);
      final page = await _open(dated, providers: [_alpha], seed: seedOf(dated));
      await page.start();
      await page.finds(
        _alpha,
        ['Glass Harbor', 'Glass Harbor HD'],
        years: {'Glass Harbor': 1984, 'Glass Harbor HD': 2025},
      );
      await page.land(dated);
      final [old, right] = [for (final card in page.now.cards) card];
      final none = page.search.seedOf(old);
      expect((none.tmdbId, none.imdbId), (null, null));
      expect(page.search.seedOf(right).imdbId, 'tt900000001');
      expect(page.cards, ['Glass Harbor', 'Glass Harbor HD']);
    });
  });

  group('while something covers the page', () {
    test('nothing is asked, what ran is cancelled, and on the return only '
        'those are asked that owe an answer', () async {
      final page = await _open(_film, providers: [_alpha, _beta, _gamma]);
      await page.land(_film);
      await page.start();
      await page.finds(_alpha, ['Glass Harbor']);
      final before = page.states.length;
      page.search.cover();
      await pumpEventQueue();
      expect(page.sources.searchOf(_alpha).scope.isCancelled, isTrue);
      expect(page.sources.searchOf(_beta).scope.isCancelled, isTrue);
      expect(page.sources.searchOf(_gamma).scope.isCancelled, isTrue);
      await page.list([_alpha, _beta, _gamma, skyEntry('delta')]);
      expect(page.asked, hasLength(3));
      expect(
        page.states.skip(before).map((state) => state.cards.length),
        everyElement(1),
      );
      page.search.uncover();
      await pumpEventQueue();
      expect(
        page.asked.skip(3),
        unorderedEquals([
          'Beta: Glass Harbor',
          'gamma: Glass Harbor',
          'delta: Glass Harbor',
        ]),
      );
      await page.finds(_beta, const []);
      await page.finds(_gamma, const []);
      await page.finds(skyEntry('delta'), ['Glass Harbor']);
      expect(page.story.last, 'cards 2/4');
    });

    test('a title that lands then brings its second name on the '
        'return', () async {
      final page = await _open(_film, providers: [_alpha]);
      await page.start();
      await page.finds(_alpha, const []);
      page.search.cover();
      await page.land(_called('Port de verre'));
      expect(page.asked, hasLength(1));
      page.search.uncover();
      await pumpEventQueue();
      expect(page.asked.last, 'alpha: Port de verre');
      expect(page.story, isNot(contains(startsWith('none'))));
    });
  });

  test('Retry asks those that did not answer, and nobody else', () async {
    final page = await _open(_film, providers: [_alpha, _beta, _gamma]);
    await page.land(_film);
    await page.start();
    await page.finds(_alpha, ['Glass Harbor']);
    await page.finds(_beta, const []);
    await page.fails(_gamma);
    expect(page.story.last, 'cards 1/3 -1');
    page.search.retry();
    await pumpEventQueue();
    expect(page.asked, hasLength(4));
    expect(page.asked.last, 'gamma: Glass Harbor');
    expect(page.story.last, 'cards 1/3 …');
    await page.finds(_gamma, ['Glass Harbor']);
    expect(page.story.last, 'cards 2/3');
  });

  test('and all of them, where several did not', () async {
    for (final everyone in [false, true]) {
      final page = await _open(_film, providers: [_alpha, _beta, _gamma]);
      await page.land(_film);
      await page.start();
      await page.fails(_alpha);
      await page.finds(_beta, const []);
      await page.fails(_gamma);
      page.search.retry(everyone: everyone);
      await pumpEventQueue();
      expect(page.asked.skip(3), [
        'alpha: Glass Harbor',
        // It has nothing, which may be the internet's doing.
        if (everyone) 'Beta: Glass Harbor',
        'gamma: Glass Harbor',
      ]);
    }
  });

  test('a provider whose site wants a person is not gone: its check shows, and '
      'once it is through, the provider is asked again', () async {
    await withClock(Clock.fixed(checkQueryAt), () async {
      final page = await _open(_film, providers: [_alpha]);
      await page.land(_film);
      await page.start();
      page.checks
        ..put(hostCheckOf('alpha.test', [_alpha], state: .checking))
        ..emit();
      await page.fails(_alpha);
      expect(page.now.checks.single.host, 'alpha.test');
      expect(page.now.slot, SourcesSlot.asking, reason: 'it may still open');
      page.checks
        ..put(hostCheckOf('alpha.test', [_alpha], state: .cleared, minutes: 2))
        ..emit();
      await pumpEventQueue();
      expect(page.asked, hasLength(2));
      await page.finds(_alpha, ['Glass Harbor']);
      expect(page.story.last, 'cards 1/1');
    });
  });

  test(
    'a page that goes ends it all, and a late answer lands nowhere',
    () async {
      final page = await _open(_film, providers: [_alpha]);
      await page.land(_film);
      await page.start();
      final asked = page.sources.searchOf(_alpha);
      final told = page.states.length;
      page.page.container.dispose();
      await pumpEventQueue();
      expect(asked.scope.isCancelled, isTrue);
      expect(page.checks.listening, 0);
      asked.answer(['Glass Harbor']);
      await pumpEventQueue();
      expect(page.states, hasLength(told));
    },
  );

  test(
    'forty providers that answer in one turn are told of a few times, and no '
    'step of it takes long',
    () async {
      var longest = Duration.zero;
      void timed(void Function() step) {
        final took = threadTime(step);
        if (took > longest) longest = took;
      }

      await runZoned(
        () async {
          final providers = [for (var i = 0; i < 40; i++) skyEntry('p$i')];
          final page = await _open(
            _film,
            providers: providers,
            lanes: const LaneLimits(js: 40, cloudstream: 1, http: 4),
          );
          await page.land(_film);
          await page.start();
          expect(page.asked, hasLength(40));
          final told = page.states.length;
          longest = Duration.zero;
          for (final provider in providers) {
            page.sources.searchOf(provider).answer([
              for (var i = 0; i < 20; i++) 'Glass Harbor $i',
            ]);
          }
          await pumpEventQueue();
          expect(page.now.cards, hasLength(800));
          expect(page.now.having, 40);
          expect(page.states.length - told, lessThanOrEqualTo(8));
        },
        zoneSpecification: ZoneSpecification(
          scheduleMicrotask: (self, parent, zone, step) =>
              parent.scheduleMicrotask(zone, () => timed(step)),
          createTimer: (self, parent, zone, duration, step) =>
              parent.createTimer(zone, duration, () => timed(step)),
        ),
      );
      expect(longest, lessThan(const Duration(milliseconds: 16)));
    },
  );
}
