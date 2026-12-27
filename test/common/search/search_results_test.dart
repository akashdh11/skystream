// Plan 3G (Task 3G-6a; Ruling 3G-7, Ruling 3G-22's state case): SearchResults,
// one query's sections, kept: its submit, its scope, its retries, its text
// and its weight. Task 3G-6b (Ruling 3G-8) and plan 3I's Task 3I-6 (decisions
// 12 to 14): the query's bot checks, over the fan-out for real; what a row is
// and what runs again is search_checks_test.dart's. Task 3G-9's fix round 1 (Ruling 3G-70,
// M3): the text case checks a tokened add-on's Search-section grid too, its
// text and its location (Ruling 3G-22's location case).
// Plan 3T (Task 3T-4; Rulings 3T-10 and 3T-22): its clear, Back's on a TV:
// the fan-out cancelled with every scope, the check rows forgotten, the
// empty state under a new generation, the last scope kept, and nothing
// asked.
//
// Each case runs the holder in a container of its own over the search fakes
// (test/support/search_fakes.dart): the views a stream the case feeds,
// listened to by a container-level listener of the case's own as the app's
// others listen (the holder's own listen keeps it active while its build
// lives, Ruling 3G-46), a scheduler of fixed lanes, a memory-pressure bus of
// the case's own, and host checks the case sets, which note each listen and
// read and wait for the case to answer each Verify. Every state the holder
// gives is heard through a weak listener, which neither builds it nor keeps
// it listened to; the case's own listener stands for the search screen while
// it shows.
//
// Every provider, title, host, address, key and token is made up. The
// toString cases compare the planted ones as truth values and counts alone,
// so that no failure prints one.
@Timeout(Duration(seconds: 60))
library;

import 'dart:async';

import 'package:clock/clock.dart';
import 'package:dio/dio.dart' show Dio;
import 'package:flutter/foundation.dart'
    show TargetPlatform, ValueNotifier, debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart' show TmdbClient;
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_net/sky_net.dart' show SkyHttpConfig, createSkyDio;
import 'package:sky_test/sky_test.dart' show ScriptedAdapter, ScriptedAnswer;
import 'package:skystream/common/extensions/extension_providers.dart'
    show extensionSchedulerProvider;
import 'package:skystream/common/extensions/host_checks.dart';
import 'package:skystream/common/extensions/search_fan_out.dart';
import 'package:skystream/common/extensions/search_sources.dart';
import 'package:skystream/common/extensions/searchable_providers.dart';
import 'package:skystream/common/extensions/stremio_addon_ref.dart';
import 'package:skystream/common/lifecycle/memory_pressure.dart'
    show MemoryPressureBus, memoryPressureBusProvider;
import 'package:skystream/common/search/search_checks.dart';
import 'package:skystream/common/search/search_results.dart';
import 'package:skystream/common/search/search_choice.dart';
import 'package:skystream/common/search/search_scope.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;

import '../../support/recording_clearance_hook.dart';
import '../../support/search_fakes.dart';
import '../../support/test_logging.dart' show expectLogHoldsNone;

void main() {
  // The bus adds itself to the binding.
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    "submit trims, ignores a blank query, and starts one fan-out at onScreen "
    "with the title words' keep",
    () async {
      final rig = _Rig()..show();
      final a = skyEntry('pkg-a');
      final b = csEntry('plug-b', provider: 'Prov B');
      await rig.give([a, b]);
      final notifier = rig.notifier;
      final told = rig.heard.length;

      // A blank query is ignored: no fan-out, nothing asked, nothing told.
      notifier
        ..submit('')
        ..submit(' \t  ');
      await pumpEventQueue();
      expect(notifier.debugFanOut, isNull);
      expect(rig.fake.searches, isEmpty);
      expect(rig.heard, hasLength(told));

      // Trimmed, and stamped by package:clock: one fan-out, each provider
      // asked once, at onScreen, while the screen shows.
      final at = DateTime.utc(2026, 12, 3, 9, 30);
      withClock(Clock.fixed(at), () => notifier.submit('  dune  '));
      final state = rig.last;
      expect(state.query, 'dune');
      expect(state.submittedAt, at);
      expect(state.generation, greaterThan(0));
      expect(state.scope, const SearchScope.all());
      expect(state.dropped, isFalse);
      expect(_statuses(state), [
        (a.id, SearchSectionStatus.searching),
        (b.id, SearchSectionStatus.searching),
      ]);
      final fanOut = notifier.debugFanOut!;
      expect(state.sections, fanOut.sections);
      expect(fanOut.debugPacer.paused, isFalse);
      expect(rig.fake.asked, [a.id, b.id]);
      expect(
        [
          for (final search in rig.fake.searches)
            (search.query, search.priority),
        ],
        [('dune', CallPriority.onScreen), ('dune', CallPriority.onScreen)],
      );

      // A blank query while it runs changes nothing: the same fan-out, its
      // calls live, the same generation.
      notifier.submit('   ');
      expect(identical(notifier.debugFanOut, fanOut), isTrue);
      expect(rig.fake.searchOf(a).scope.isCancelled, isFalse);
      expect(rig.last.generation, state.generation);
      expect(rig.last.query, 'dune');

      // The title words judge an answer: the titles holding "dune" alone.
      rig.fake.searchOf(a).answer([
        'Dune',
        'Barbie',
        'Dune: Part Two',
        'Arrival',
      ]);
      await pumpEventQueue();
      final section = rig.last.sections.first;
      expect(section.status, SearchSectionStatus.results);
      expect(
        [for (final hit in section.hits) hit.title],
        ['Dune', 'Dune: Part Two'],
      );
    },
  );

  test('a submit while nothing listens makes its fan-out paused: nothing is '
      'asked until a listener comes', () async {
    final rig = _Rig();
    final a = skyEntry('pkg-a');
    final b = csEntry('plug-b', provider: 'Prov B');
    await rig.give([a, b, nuvioEntry]);

    // Nothing listens: the notifier's read builds the holder, and its
    // momentary listen has ended by the submit.
    rig.notifier.submit('dune');
    final fanOut = rig.notifier.debugFanOut!;
    expect(fanOut.debugPacer.paused, isTrue);
    expect(rig.last.query, 'dune');
    expect(_statuses(rig.last), [
      (a.id, SearchSectionStatus.searching),
      (b.id, SearchSectionStatus.searching),
      (kNuvioSectionId, SearchSectionStatus.searching),
    ]);
    await pumpEventQueue();
    expect(rig.fake.searches, isEmpty);
    expect(rig.fake.tmdb, isEmpty, reason: "Nuvio's request held");
    expect(fanOut.debugPacer.debugWaiting(ExtensionLane.js), 1);
    expect(fanOut.debugPacer.debugWaiting(ExtensionLane.cloudstream), 1);

    // A listener comes: everything is asked, once.
    rig.show();
    await pumpEventQueue();
    expect(fanOut.debugPacer.paused, isFalse);
    expect(rig.fake.asked, [a.id, b.id]);
    expect([for (final search in rig.fake.tmdb) search.query], ['dune']);
  });

  test('a new submit cancels the last query\'s every scope before it starts, '
      'and moves the generation on', () async {
    final asking = _AskingSources();
    final fake = asking.fake;
    final rig = _Rig(sources: asking)..show();
    final a = skyEntry('pkg-a');
    final b = csEntry('plug-b', provider: 'Prov B');
    final c = addonEntry('addon.test');
    await rig.give([a, b, c, nuvioEntry]);
    rig.notifier.submit('first');
    final first = rig.notifier.debugFanOut!;
    final generation = rig.last.generation;

    // Every scope the first query made: each call's, each system's, Stremio's
    // stream's and TMDB's request's.
    final scopes = [
      for (final search in fake.searches) search.scope,
      fake.stremio.single.scope,
      fake.tmdb.single.scope,
      for (final system in ExtensionSystem.values)
        first.debugSystemScope(system)!,
    ];
    expect(scopes, hasLength(4 + ExtensionSystem.values.length));
    expect(scopes.where((scope) => scope.isCancelled), isEmpty);

    // Each ask of the second query notes whether the first's scopes were all
    // cancelled by then.
    final cancelledAtAsk = <bool>[];
    asking.onAsk = (query) {
      if (query == 'second') {
        cancelledAtAsk.add(scopes.every((scope) => scope.isCancelled));
      }
    };
    rig.notifier.submit('second');
    expect(
      cancelledAtAsk,
      [true, true, true, true],
      reason:
          'SkyStream, CloudStream, Stremio and TMDB asked, each after every '
          'scope of the first query was cancelled',
    );
    expect(scopes.where((scope) => !scope.isCancelled), isEmpty);
    final second = rig.last;
    expect(second.generation, greaterThan(generation));
    expect(second.query, 'second');
    expect(identical(rig.notifier.debugFanOut, first), isFalse);

    // The first query's late answers change nothing.
    fake.searches.first.answer(['first']);
    fake.tmdb.first.answer(['First']);
    await pumpEventQueue();
    expect(rig.last.sections, second.sections);
    expect(rig.last.generation, second.generation);
  });

  test('choose narrows and widens the running query, and a scoped provider '
      'that leaves the view falls back to All', () async {
    final rig = _Rig()..show();
    final a = skyEntry('pkg-a');
    final b = skyEntry('pkg-b');
    final c = skyEntry('pkg-c');
    await rig.give([a, b, c]);
    rig.notifier.submit('dune');
    final fanOut = rig.notifier.debugFanOut!;
    // Two JavaScript slots: a and b run, and c waits for its lane.
    expect(rig.fake.asked, [a.id, b.id]);
    expect(fanOut.debugPacer.debugWaiting(ExtensionLane.js), 1);

    // Narrowed to a: c's waiting call is withdrawn, and b, running, runs on
    // and lands, kept for All.
    rig.notifier.choose(onlyOf(a));
    expect(rig.last.scope, onlyScopeOf(a));
    expect(fanOut.scope, onlyScopeOf(a));
    await pumpEventQueue();
    expect(fanOut.debugPacer.debugWaiting(ExtensionLane.js), 0);
    rig.fake.searchOf(b).answer(['Dune']);
    await pumpEventQueue();
    expect(rig.fake.asked, [a.id, b.id], reason: 'c is out of the scope');
    expect(_statusOf(rig.last, b), SearchSectionStatus.results);

    // Widened to All: c is asked, once.
    rig.notifier.choose(const SearchChoice());
    await pumpEventQueue();
    expect(rig.last.scope, const SearchScope.all());
    expect(fanOut.scope, const SearchScope.all());
    expect(rig.fake.asked, [a.id, b.id, c.id]);

    // A scope whose provider is not in the view is All at once.
    rig.notifier
      ..choose(onlyOf(a))
      ..choose(onlyOf(skyEntry('pkg-gone')));
    expect(rig.last.scope, const SearchScope.all());
    expect(fanOut.scope, const SearchScope.all());

    // Narrowed to b, which then leaves the view: All again, the state's and
    // the query's.
    rig.notifier.choose(onlyOf(b));
    expect(rig.last.scope, onlyScopeOf(b));
    expect(fanOut.scope, onlyScopeOf(b));
    await rig.give([a, c]);
    expect(rig.last.scope, const SearchScope.all());
    expect(fanOut.scope, const SearchScope.all());

    // A new query keeps the scope while its provider is in the view.
    rig.notifier
      ..choose(onlyOf(a))
      ..submit('arrival');
    expect(rig.last.scope, onlyScopeOf(a));
    expect(rig.notifier.debugFanOut!.scope, onlyScopeOf(a));
    await pumpEventQueue();
    expect(
      [
        for (final search in rig.fake.searches)
          if (search.query == 'arrival') search.provider.id,
      ],
      [a.id],
    );
  });

  test('Movies & Shows and Live TV each ask their own sort, and a provider '
      'that finishes loading is asked only under its own', () async {
    final rig = _Rig()..show();
    final films = skyEntry('pkg-films');
    final live = skyEntry('pkg-live', kinds: liveKinds);
    final loads = skyEntry('pkg-loads', state: SearchableState.pending);
    await rig.give([films, live, loads]);
    rig.notifier.submit('dune');
    await pumpEventQueue();
    expect(rig.last.scope, const SearchScope.titles());
    expect(rig.fake.asked, [films.id]);

    // It loads as live only: nothing is asked of it for films and shows.
    final loaded = skyEntry('pkg-loads', kinds: liveKinds);
    await rig.give([films, live, loaded]);
    expect(rig.fake.asked, [films.id]);

    // Live TV asks both live ones, and films and shows keep what they have.
    rig.notifier.choose(const SearchChoice(live: true));
    rig.fake.searchOf(films).answer(['Dune']);
    await pumpEventQueue();
    expect(rig.last.scope, const SearchScope.live());
    expect(rig.fake.asked, [films.id, live.id, loaded.id]);
    expect(_statusOf(rig.last, films), SearchSectionStatus.results);
    rig.notifier.choose(const SearchChoice());
    await pumpEventQueue();
    expect(rig.last.scope, const SearchScope.titles());
    expect(rig.fake.asked, hasLength(3));
  });

  test('with providers of one sort a loading one that turns out to be of the '
      'other is not asked on the way', () async {
    final rig = _Rig()..show();
    final films = skyEntry('pkg-films');
    await rig.give([
      films,
      skyEntry('pkg-loads', state: SearchableState.pending),
    ]);
    rig.notifier.submit('dune');
    await pumpEventQueue();
    // Until then the query runs over everything.
    expect(rig.last.scope, const SearchScope.all());

    await rig.give([films, skyEntry('pkg-loads', kinds: liveKinds)]);
    expect(rig.last.scope, const SearchScope.titles());
    expect(rig.fake.asked, [films.id]);
  });

  test('Live TV ends with the last live provider while a query runs, and '
      'films and shows are asked', () async {
    final rig = _Rig()..show();
    final films = skyEntry('pkg-films');
    final live = skyEntry('pkg-live', kinds: liveKinds);
    await rig.give([films, live]);
    rig.notifier
      ..choose(const SearchChoice(live: true))
      ..submit('news');
    await pumpEventQueue();
    expect(rig.fake.asked, [live.id]);

    await rig.give([films]);
    expect(rig.container.read(searchLastChoiceProvider), const SearchChoice());
    expect(rig.last.scope, const SearchScope.all());
    expect(rig.fake.asked, [live.id, films.id]);
    // And it stays ended as a live provider comes back.
    await rig.give([films, live]);
    expect(rig.last.scope, const SearchScope.titles());
  });

  test('one provider stays chosen through an update of its plugin, and is '
      'asked once it is there again; without it the choice ends', () async {
    final rig = _Rig()..show();
    final other = skyEntry('pkg-other');
    final anime = skyEntry('pkg-a', sub: 'anime');
    final loads = skyEntry('pkg-a', state: SearchableState.pending);
    await rig.give([other, anime]);
    rig.notifier.choose(onlyOf(anime));

    // The plugin is replaced as the query comes: nothing is asked, least of
    // all the others.
    await rig.give([other, loads]);
    rig.notifier.submit('dune');
    await pumpEventQueue();
    expect(rig.last.scope, onlyScopeOf(anime));
    expect(rig.fake.asked, isEmpty);

    await rig.give([other, anime]);
    expect(rig.last.scope, onlyScopeOf(anime));
    expect(rig.fake.asked, [anime.id]);

    // Another update, whose version has no such provider.
    await rig.give([other, loads]);
    expect(rig.container.read(searchLastChoiceProvider), onlyOf(anime));
    await rig.give([other, skyEntry('pkg-a', sub: 'manga')]);
    expect(rig.container.read(searchLastChoiceProvider), const SearchChoice());
    expect(rig.last.scope, const SearchScope.all());
  });

  test('both halves of the choice are kept beyond a drop, and hold for the '
      'next query', () async {
    final rig = _Rig()..show();
    final films = skyEntry('pkg-films');
    final live = skyEntry('pkg-live', kinds: liveKinds);
    await rig.give([films, live]);
    final chosen = const SearchChoice(live: true).withOnly(films);
    rig.notifier
      ..choose(chosen)
      ..submit('dune');
    await pumpEventQueue();
    expect(rig.fake.asked, [films.id]);

    rig
      ..leave()
      ..warn(MemoryPressureLevel.critical);
    await pumpEventQueue();
    rig.show();
    expect(rig.last.query, isEmpty);
    expect(rig.container.read(searchLastChoiceProvider), chosen);
    rig.notifier.submit('dune');
    await pumpEventQueue();
    expect(rig.last.scope, onlyScopeOf(films));
    expect(rig.fake.asked, [films.id, films.id]);

    // The first half holds again once the provider is let go.
    rig.notifier.choose(chosen.withOnly(null));
    await pumpEventQueue();
    expect(rig.last.scope, const SearchScope.live());
    expect(rig.fake.asked, [films.id, films.id, live.id]);
  });

  test('retryFailed retries every failed or cut-short section in scope, and '
      'nothing else', () async {
    final rig = _Rig(lanes: const LaneLimits(js: 4, cloudstream: 1, http: 4))
      ..show();
    final a = skyEntry('pkg-a');
    final b = skyEntry('pkg-b');
    final c = skyEntry('pkg-c');
    final d = skyEntry('pkg-d');
    await rig.give([a, b, c, d]);
    rig.notifier.submit('dune');
    expect(rig.fake.asked, [a.id, b.id, c.id, d.id]);

    // a fails, b is cut short, c answers, d answers none.
    rig.fake.searchOf(a).fail(ExtensionFailed(a.plugin, 'A made-up failure.'));
    rig.fake.searchOf(b).fail(ExtensionCancelled(b.plugin));
    rig.fake.searchOf(c).answer(['Dune']);
    rig.fake.searchOf(d).answer(['Barbie']);
    await pumpEventQueue();
    expect(_statuses(rig.last), [
      (a.id, SearchSectionStatus.failed),
      (b.id, SearchSectionStatus.cutShort),
      (c.id, SearchSectionStatus.results),
      (d.id, SearchSectionStatus.none),
    ]);

    // Every failed or cut-short section runs again, and nothing else.
    rig.notifier.retryFailed();
    await pumpEventQueue();
    expect(rig.fake.asked.skip(4), [a.id, b.id]);
    expect(_statuses(rig.last), [
      (a.id, SearchSectionStatus.searching),
      (b.id, SearchSectionStatus.searching),
      (c.id, SearchSectionStatus.results),
      (d.id, SearchSectionStatus.none),
    ]);

    // Both end the same way again. Narrowed to b, b alone runs again.
    rig.fake.searchOf(a).fail(ExtensionFailed(a.plugin, 'A made-up failure.'));
    rig.fake.searchOf(b).fail(ExtensionCancelled(b.plugin));
    await pumpEventQueue();
    rig.notifier
      ..choose(onlyOf(b))
      ..retryFailed();
    await pumpEventQueue();
    expect(rig.fake.asked.skip(6), [b.id]);

    // At All again, retry runs the one section it names, and one that
    // answered runs nothing.
    rig.notifier
      ..choose(const SearchChoice())
      ..retry(a.id)
      ..retry(c.id);
    await pumpEventQueue();
    expect(rig.fake.asked.skip(7), [a.id]);
  });

  test(
    'its toString holds counts, never the query, a title, a key or an address',
    () async {
      const key = 'made-up-3g6a-key-7731';
      const token = 'made-up-3g6a-token-2209';
      const query = 'dune https://query.test/made-up-3g6a-query-5514';
      const title = 'Made-up Title 8812';
      final tmdb = _Tmdb(key);
      final fake = FakeSearchSources();
      final rig = _Rig(sources: _TmdbThroughClient(fake, tmdb.client))..show();
      final sky = skyEntry('pkg-a');
      final addon = addonEntry('addon.test/$token');
      expect(addon.plugin.id.contains(token), isTrue, reason: 'its address');
      await rig.give([sky, addon, nuvioEntry]);
      tmdb.answer({
        'page': 1,
        'results': [
          for (var i = 1; i <= 2; i++)
            {
              'id': i,
              'media_type': 'movie',
              'title': '$title T$i',
              'release_date': '${2000 + i}-05-01',
              'poster_path': '/poster-$i.jpg',
            },
        ],
        'total_pages': 1,
        'total_results': 2,
      });

      rig.notifier.submit(query);
      fake.searchOf(sky).answer(['$title S']);
      final stream = fake.stremio.single
        ..batch(addon.plugin, ['$title A', '$title B', '$title C']);
      unawaited(stream.close());
      await _settle(() => rig.last.sections.every(_ended));
      // TMDB was asked the query with the key: both went out.
      final asked = tmdb.adapter.calls.single.uri.queryParameters;
      expect(asked['api_key'] == key, isTrue, reason: 'the key went out');
      expect(asked['query'] == query, isTrue, reason: 'the query went out');
      rig.notifier.choose(onlyOf(addon));

      // The format, on a state that holds no planted value: an Only scope,
      // three sections and five hits.
      final plain = SearchResultsState(
        query: 'arrival',
        scope: onlyScopeOf(sky),
        generation: 7,
        sections: [
          SearchSection(provider: sky, status: SearchSectionStatus.none),
          SearchSection(
            provider: skyEntry('pkg-b'),
            status: SearchSectionStatus.results,
            hits: [for (var i = 0; i < 2; i++) _plainHit(sky)],
          ),
          SearchSection(
            provider: skyEntry('pkg-c'),
            status: SearchSectionStatus.results,
            hits: [for (var i = 0; i < 3; i++) _plainHit(sky)],
          ),
        ],
      );
      expect(
        plain.toString(),
        'SearchResultsState(generation: 7, scope: only, sections: 3, hits: 5, '
        'checks: 0)',
      );

      // The planted state's texts, as truth values and counts alone, so no
      // failure prints them.
      final state = rig.last;
      expect(_statuses(state), [
        (sky.id, SearchSectionStatus.none),
        (addon.id, SearchSectionStatus.results),
        (kNuvioSectionId, SearchSectionStatus.results),
      ]);
      final own = state.toString();
      expect(
        own ==
            'SearchResultsState(generation: ${state.generation}, scope: only, '
                'sections: 3, hits: 5, checks: 0)',
        isTrue,
        reason: 'the format, with its counts',
      );
      final texts = [
        own,
        state.scope.toString(),
        for (final section in state.sections) ...[
          section.toString(),
          for (final hit in section.hits) hit.toString(),
        ],
      ];
      expect(texts.length, 2 + 3 + 5);
      for (final text in texts) {
        expect(text.contains(key), isFalse, reason: 'the key');
        expect(text.contains(token), isFalse, reason: 'the token');
        expect(text.contains(query), isFalse, reason: 'the query');
        expect(text.contains('query.test'), isFalse, reason: "its address");
      }
      // The state's own text holds no title, word of the query or address.
      expect(own.contains(title), isFalse, reason: 'a title');
      expect(own.contains('dune'), isFalse, reason: 'a word of the query');
      expect(own.contains('://'), isFalse, reason: 'an address');
      expect(own.contains(addon.id), isFalse, reason: 'the section id');

      // The add-on's section's grid, as its View all opens it (Task 3G-9's
      // fix round 1; Ruling 3G-22's location case): its text holds none of
      // the planted values, and its location holds the query as typed and
      // the section's id, never the key, the token or the add-on's address.
      final grid = SearchSectionGrid(query, addon.id);
      final gridText = grid.toString();
      expect(gridText.contains(key), isFalse, reason: "the grid's key");
      expect(gridText.contains(token), isFalse, reason: "the grid's token");
      expect(gridText.contains(query), isFalse, reason: "the grid's query");
      expect(
        gridText.contains('query.test'),
        isFalse,
        reason: "the query's address",
      );
      expect(
        gridText.contains('addon.test'),
        isFalse,
        reason: "the add-on's address",
      );
      final location = Uri(
        path: '/search/grid',
        queryParameters: grid.toQuery(),
      ).toString();
      expect(location.contains(key), isFalse, reason: "the location's key");
      expect(location.contains(token), isFalse, reason: "the location's token");
      expect(
        location.contains('addon.test'),
        isFalse,
        reason: "the add-on's address in the location",
      );
      expect(grid.toQuery()['q'] == query, isTrue, reason: 'q as typed');
      expect(
        grid.toQuery()['section'] == addon.id,
        isTrue,
        reason: "the section's id",
      );

      // At All, the scope reads all.
      rig.notifier.choose(const SearchChoice());
      expect(
        rig.last.toString().contains('scope: all,'),
        isTrue,
        reason: 'the scope at All',
      );
    },
  );

  test('searchResultsBytesOf grows with the hits, and 60 sections of 20 weigh '
      'under 512 KB', () {
    final a = skyEntry('pkg-a', sub: 'sub-a', name: 'Provider A');
    // Nothing but the query: 2 bytes a unit.
    expect(searchResultsBytesOf(const SearchResultsState()), 0);
    expect(searchResultsBytesOf(const SearchResultsState(query: 'dune')), 8);
    // An Only scope's id.
    expect(
      searchResultsBytesOf(SearchResultsState(scope: onlyScopeOf(a))),
      2 * a.id.length,
    );
    // A section: 256, and 2 bytes a unit of its provider's id, plugin,
    // provider and name.
    final sectionBytes =
        256 +
        2 *
            (a.id.length +
                a.plugin.id.length +
                a.provider!.length +
                a.name.length);
    expect(
      searchResultsBytesOf(
        SearchResultsState(
          sections: [
            SearchSection(provider: a, status: SearchSectionStatus.none),
          ],
        ),
      ),
      sectionBytes,
    );

    // A hit: 64, and 2 bytes a unit of its title, its poster, each poster
    // header's name and value, and every string of its target.
    const poster = 'https://img.test/p/1.jpg';
    const headers = {'Referer': 'https://site.test/', 'X-Made-Up': 'v1'};
    final hit = SearchHit(
      title: 'Dune',
      target: ProviderTitle(
        a.plugin,
        'https://site.test/pkg-a/1',
        provider: 'sub-a',
        name: 'Dune',
      ),
      posterUrl: poster,
      posterHeaders: headers,
      type: MultimediaContentType.movie,
      year: 2021,
    );
    final hitUnits =
        'Dune'.length +
        poster.length +
        'Referer'.length +
        'https://site.test/'.length +
        'X-Made-Up'.length +
        'v1'.length +
        a.plugin.id.length +
        'https://site.test/pkg-a/1'.length +
        'sub-a'.length +
        'Dune'.length;
    SearchResultsState holding(List<SearchHit> hits) => SearchResultsState(
      query: 'dune',
      sections: [
        SearchSection(
          provider: a,
          status: SearchSectionStatus.results,
          hits: hits,
        ),
      ],
    );
    var last = searchResultsBytesOf(holding(const []));
    expect(last, 8 + sectionBytes);
    for (var count = 1; count <= kSearchSectionMax; count++) {
      final bytes = searchResultsBytesOf(holding(List.filled(count, hit)));
      expect(bytes - last, 64 + 2 * hitUnits, reason: 'hit $count');
      last = bytes;
    }

    // A longer title, and a poster header more, weigh what they hold.
    final long = SearchHit(
      title: 'Dune' * 50,
      target: hit.target,
      posterUrl: poster,
      posterHeaders: {...headers, 'Cookie': 'made-up=${'x' * 100}'},
    );
    expect(
      searchResultsBytesOf(holding([long])) -
          searchResultsBytesOf(holding([hit])),
      2 * ('Dune'.length * 49 + 'Cookie'.length + 'made-up='.length + 100),
    );

    // Every target's strings: a Stremio title's type, id, add-on ref and
    // name; a TMDB or an AniList title's name.
    final addon = addonEntry('addon.test');
    final ref = stremioAddonRef(addon.plugin);
    int targetBytes(TitleTarget target) =>
        searchResultsBytesOf(holding([SearchHit(title: '', target: target)])) -
        searchResultsBytesOf(holding(const [])) -
        64;
    expect(
      targetBytes(StremioTitle('movie', 'tt0001', addonRef: ref, name: 'Dune')),
      2 * ('movie'.length + 'tt0001'.length + ref.length + 'Dune'.length),
    );
    expect(
      targetBytes(const TmdbTitle(TmdbKind.movie, 438631, name: 'Dune')),
      2 * 'Dune'.length,
    );
    expect(targetBytes(const AniListTitle(21, name: 'Dune')), 2 * 4);

    // A large query: 60 sections of 20 hits, about what a provider answers, of
    // the sizes it answers with (a title of 20 units, an address of 44, a
    // poster of 59, no headers), weighs under 512 KB.
    final sections = [
      for (var s = 0; s < 60; s++)
        () {
          final provider = s < 40
              ? skyEntry('com.made.up.provider${'$s'.padLeft(2, '0')}')
              : csEntry('plugin${'$s'.padLeft(2, '0')}', provider: 'Prov $s');
          return SearchSection(
            provider: provider,
            status: SearchSectionStatus.results,
            hits: [
              for (var h = 0; h < 20; h++)
                () {
                  final at = '$s-$h'.padLeft(7, '0');
                  final name = 'Made-up Film $at';
                  return SearchHit(
                    title: name,
                    target: ProviderTitle(
                      provider.plugin,
                      'https://site.test/watch/made-up-film-$at',
                      provider: provider.provider,
                      name: name,
                    ),
                    posterUrl:
                        'https://image.site.test/t/p/w500/made-up-poster-'
                        '$at.jpg',
                    type: MultimediaContentType.movie,
                    year: 2000 + h,
                  );
                }(),
            ],
          );
        }(),
    ];
    final full = SearchResultsState(
      query: 'made-up film',
      generation: 3,
      sections: sections,
    );
    final hits = sections.first.hits.first;
    expect(hits.title.length, 20);
    expect((hits.target as ProviderTitle).address.length, 44);
    expect(hits.posterUrl!.length, 59);
    expect(
      full.toString(),
      'SearchResultsState(generation: 3, scope: all, sections: 60, '
      'hits: 1200, checks: 0)',
    );
    expect(searchResultsBytesOf(full), lessThan(512 * 1024));
  });

  // Plan 3I (Task 3I-6, decisions 12 to 14): the checks of every provider the
  // query asked, followed from its submit.
  test('the host checks are listened to from the submit on, then read once, '
      'then at each change; with none met, the state is told of nothing '
      'more', () async {
    final rig = _Rig()..show();
    final a = skyEntry('com.made.up.alpha');
    final b = csEntry('plug-b', provider: 'Prov B');
    await rig.give([a, b]);
    final checks = rig.checks;
    final heard = rig.heard.length;
    withClock(Clock.fixed(_at), () => rig.notifier.submit('dune'));
    expect(checks.log, ['listen', 'since']);
    expect(checks.readTimes, [_at]);
    expect(checks.readSources, [
      {_sourceOf(a), _sourceOf(b)},
    ]);

    // None met: each end, and a change of another site's, reads nothing by
    // itself and tells the state nothing.
    rig.fake
      ..searchOf(a).answer(const [])
      ..searchOf(b).fail(ExtensionFailed(b.plugin, 'made-up'));
    await pumpEventQueue();
    checks.emit();
    await pumpEventQueue();
    expect(checks.log, ['listen', 'since', 'since']);
    expect(rig.last.checks, isEmpty);
    expect(rig.last.checksOpen, isFalse);
    // The submit, and the two ends.
    expect(rig.heard, hasLength(heard + 3));

    // One met: its row at the change, whatever a came to.
    checks
      ..put(
        _check('one.site.test', HostCheckState.checking, _after(2), {
          _sourceOf(a),
        }),
      )
      ..emit();
    await pumpEventQueue();
    expect(rig.last.checks, [
      SearchCheck(
        host: 'one.site.test',
        state: HostCheckState.checking,
        sectionIds: {a.id},
      ),
    ]);
    expect(checks.listening, 1);
    expect(checks.readTimes, everyElement(_at));
  });

  test('a provider that found nothing and one that failed, each behind a '
      'check: the row, Verify, the second ask, and their titles', () async {
    final rig = _Rig(lanes: const LaneLimits(js: 4, cloudstream: 1, http: 4))
      ..show();
    final a = skyEntry('com.made.up.alpha');
    final b = csEntry('plug-b', provider: 'Prov B');
    final c = skyEntry('com.made.up.gamma');
    await rig.give([a, b, c]);
    final met = {_sourceOf(a), _sourceOf(b), _sourceOf(c)};
    withClock(Clock.fixed(_at), () => rig.notifier.submit('dune'));
    rig.fake
      ..searchOf(a).answer(const [])
      ..searchOf(b).fail(ExtensionFailed(b.plugin, 'made-up 403'))
      ..searchOf(c).answer(['Dune']);
    final checks = rig.checks
      ..put(_check('one.site.test', HostCheckState.needsPerson, _after(1), met))
      ..emit();
    await pumpEventQueue();
    SearchCheck row(HostCheckState state, {bool searchingAgain = false}) =>
        SearchCheck(
          host: 'one.site.test',
          state: state,
          sectionIds: {a.id, b.id, c.id},
          searchingAgain: searchingAgain,
        );
    expect(rig.last.checks, [row(HostCheckState.needsPerson)]);

    final verified = rig.notifier.verify('one.site.test');
    expect(checks.verifyCalls, ['one.site.test']);
    expect(rig.last.checks, [row(HostCheckState.opening)]);
    checks
      ..put(_check('one.site.test', HostCheckState.cleared, _after(2), met))
      ..emit()
      ..answer('one.site.test', cleared: true);
    expect(await verified, isTrue);
    await pumpEventQueue();
    // Both are asked again, once; c, which has titles, isn't.
    expect(rig.fake.asked, [a.id, b.id, c.id, a.id, b.id]);
    expect(rig.last.checks, [
      row(HostCheckState.cleared, searchingAgain: true),
    ]);
    expect(_statusOf(rig.last, a), SearchSectionStatus.searching);

    rig.fake
      ..searchOf(a).answer(['Dune'])
      ..searchOf(b).answer(['Dune: Part Two']);
    await pumpEventQueue();
    expect(
      [for (final section in rig.last.sections) section.hits.single.title],
      ['Dune', 'Dune: Part Two', 'Dune'],
    );
    // Its row stays for the query, and moves nothing under it.
    expect(rig.last.checks, [row(HostCheckState.cleared)]);
  });

  test("a check the query's first request meets as it is asked has its row, "
      'and so has the same site in the next search', () async {
    final asking = _AskingSources();
    final rig = _Rig(sources: asking)..show();
    final a = skyEntry('com.made.up.alpha');
    await rig.give([a]);
    // A clock that moves on at each look, as time does.
    var now = _at;
    final running = Clock(() => now = now.add(const Duration(milliseconds: 1)));
    // The site waits for the person since before the search; its request is
    // refused at once, which renews when it was met.
    final checks = rig.checks;
    asking.onAsk = (_) => checks.put(
      HostCheck(
        host: 'one.site.test',
        state: HostCheckState.needsPerson,
        since: _at,
        metAt: clock.now(),
        sources: {_sourceOf(a)},
      ),
    );
    for (final query in ['dune', 'arrival']) {
      withClock(running, () => rig.notifier.submit(query));
      expect([for (final row in rig.last.checks) row.host], ['one.site.test']);
      asking.fake.searchOf(a).answer(const []);
      await pumpEventQueue();
      expect(rig.last.checks.single.state, HostCheckState.needsPerson);
    }
    // A search that never meets it shows no row.
    asking.onAsk = (_) {};
    withClock(running, () => rig.notifier.submit('heat'));
    asking.fake.searchOf(a).answer(['Heat']);
    await pumpEventQueue();
    expect(rig.last.checks, isEmpty);
  });

  test("an add-on's check, which its failure names: the row, and once it "
      'cleared, the add-on alone again', () async {
    final sources = _FedStremio();
    final rig = _Rig(sources: sources)..show();
    final one = addonEntry('one.test');
    final two = addonEntry('two.test');
    await rig.give([one, two]);
    final checks = rig.checks;
    withClock(Clock.fixed(_at), () => rig.notifier.submit('dune'));
    checks
      ..put(
        _check('one.test', HostCheckState.needsPerson, _after(1), {
          _sourceOf(one),
        }),
      )
      ..emit();
    sources.stremio.single.add(
      CallError(one.plugin, ExtensionNeedsPerson(one.plugin, 'one.test')),
    );
    await pumpEventQueue();
    expect(rig.last.checks.single.sectionIds, {one.id});
    checks
      ..put(
        _check('one.test', HostCheckState.cleared, _after(2), {_sourceOf(one)}),
      )
      ..emit();
    await pumpEventQueue();
    expect(sources.stremio, hasLength(2));
    expect(_statusOf(rig.last, one), SearchSectionStatus.searching);
    expect(rig.last.checks.single.searchingAgain, isTrue);
  });

  test('the rows, Verify and what runs again are the scope\'s; a section '
      'brought back into it whose site cleared runs again then', () async {
    final rig = _Rig(lanes: const LaneLimits(js: 4, cloudstream: 1, http: 4))
      ..show();
    final a = skyEntry('com.made.up.alpha');
    final b = skyEntry('com.made.up.beta');
    final c = skyEntry('com.made.up.gamma');
    await rig.give([a, b, c]);
    final both = {_sourceOf(a), _sourceOf(b)};
    final checks = rig.checks
      ..put(_check('h1.site.test', HostCheckState.needsPerson, _after(1), both))
      ..put(
        _check('h2.site.test', HostCheckState.needsPerson, _after(1), {
          _sourceOf(c),
        }),
      );
    withClock(Clock.fixed(_at), () => rig.notifier.submit('dune'));
    for (final entry in [a, b, c]) {
      rig.fake.searchOf(entry).answer(const []);
    }
    await pumpEventQueue();
    expect(rig.last.checks, hasLength(2));

    // Only a: h1's row alone, naming a alone, and Verify all asks for it
    // alone.
    rig.notifier.choose(onlyOf(a));
    expect(rig.last.checks, [
      SearchCheck(
        host: 'h1.site.test',
        state: HostCheckState.needsPerson,
        sectionIds: {a.id},
      ),
    ]);
    final all = rig.notifier.verifyAll(stands: _stands);
    checks
      ..put(_check('h1.site.test', HostCheckState.cleared, _after(2), both))
      ..emit()
      ..answer('h1.site.test', cleared: true);
    await all;
    await pumpEventQueue();
    expect(checks.verifyCalls, ['h1.site.test']);
    expect(rig.fake.asked, [a.id, b.id, c.id, a.id]);

    // All: b, whose site cleared, runs again now.
    rig.notifier.choose(const SearchChoice());
    await pumpEventQueue();
    expect(rig.fake.asked, [a.id, b.id, c.id, a.id, b.id]);
    expect(
      [for (final row in rig.last.checks) row.host],
      ['h1.site.test', 'h2.site.test'],
    );
  });

  test("verifyAll verifies one host at a time, in the rows' order; a Verify "
      'that runs already is waited for, and asked once', () async {
    final rig = _Rig(lanes: const LaneLimits(js: 4, cloudstream: 1, http: 4))
      ..show();
    final entries = [
      for (final name in ['alpha', 'beta', 'gamma', 'delta'])
        skyEntry('com.made.up.$name'),
    ];
    final [a, b, c, d] = entries;
    await rig.give(entries);
    final checks = rig.checks;
    final hosts = [for (var i = 1; i <= 4; i++) 'h$i.site.test'];
    for (final (index, entry) in entries.indexed) {
      checks.put(
        _check(hosts[index], HostCheckState.needsPerson, _after(1), {
          _sourceOf(entry),
        }),
      );
    }
    withClock(Clock.fixed(_at), () => rig.notifier.submit('dune'));
    for (final entry in entries) {
      rig.fake
          .searchOf(entry)
          .fail(ExtensionNeedsPerson(entry.plugin, 'made-up'));
    }
    await pumpEventQueue();
    expect([for (final row in rig.last.checks) row.host], hosts);

    // h1's by hand, and then all.
    final hand = rig.notifier.verify(hosts[0]);
    var done = false;
    unawaited(rig.notifier.verifyAll(stands: _stands).then((_) => done = true));
    await pumpEventQueue();
    expect(checks.verifyCalls, [hosts[0]], reason: 'h1 alone, and once');
    expect(_rowStates(rig.last), [
      HostCheckState.opening,
      HostCheckState.needsPerson,
      HostCheckState.needsPerson,
      HostCheckState.needsPerson,
    ]);

    // h1 didn't clear: then h2.
    checks.answer(hosts[0], cleared: false);
    expect(await hand, isFalse);
    await pumpEventQueue();
    expect(checks.verifyCalls, [hosts[0], hosts[1]]);

    // Meanwhile h4 clears elsewhere: d runs again.
    checks
      ..put(_check(hosts[3], HostCheckState.cleared, _after(2), {_sourceOf(d)}))
      ..emit();
    await pumpEventQueue();
    expect(rig.fake.asked.skip(4), [d.id]);

    // h2 clears: b runs again, then h3 is verified.
    checks
      ..put(_check(hosts[1], HostCheckState.cleared, _after(3), {_sourceOf(b)}))
      ..emit()
      ..answer(hosts[1], cleared: true);
    await pumpEventQueue();
    expect(rig.fake.asked.skip(4), [d.id, b.id]);
    expect(checks.verifyCalls, [hosts[0], hosts[1], hosts[2]]);
    expect(done, isFalse);

    // h3 didn't clear; h4, cleared, is asked nothing, and verifyAll ends.
    checks.answer(hosts[2], cleared: false);
    await pumpEventQueue();
    expect(checks.verifyCalls, [hosts[0], hosts[1], hosts[2]]);
    expect(done, isTrue);
    expect(rig.fake.asked, [a.id, b.id, c.id, d.id, d.id, b.id]);
  });

  // 3G-6b's review, m-2.
  test("a new submit ends the last query's checks, its listen with them, and "
      'closes its rows; the new one listens and reads from its own submit; a '
      'Verify running goes on, its answer shared', () async {
    final rig = _Rig(lanes: const LaneLimits(js: 4, cloudstream: 1, http: 4))
      ..show();
    final a = skyEntry('com.made.up.alpha');
    final b = skyEntry('com.made.up.beta');
    await rig.give([a, b]);
    final checks = rig.checks
      ..put(
        _check('h1.site.test', HostCheckState.needsPerson, _after(1), {
          _sourceOf(a),
        }),
      )
      ..put(
        _check('h2.site.test', HostCheckState.needsPerson, _after(1), {
          _sourceOf(b),
        }),
      );
    withClock(Clock.fixed(_at), () => rig.notifier.submit('dune'));
    rig.notifier.setChecksOpen(open: true);
    expect(rig.last.checksOpen, isTrue);
    expect(rig.last.checks, hasLength(2));
    // h2's Verify runs, the person on its page.
    final verifying = rig.notifier.verify('h2.site.test');
    expect(checks.verifyCalls, ['h2.site.test']);

    final newAt = _after(10);
    withClock(Clock.fixed(newAt), () => rig.notifier.submit('arrival'));
    expect(rig.last.checks, isEmpty, reason: "the last query's rows go");
    expect(rig.last.checksOpen, isFalse, reason: 'closed at first');
    expect(checks.log.skip(checks.log.indexOf('cancel')), [
      'cancel',
      'listen',
      'since',
    ]);
    expect(checks.readTimes.last, newAt);
    expect(checks.listening, 1);

    // The new query meets h2 too: its row says that its check's page is on
    // its way, and a press gets the same answer, asking nothing again.
    checks
      ..put(
        _check('h2.site.test', HostCheckState.needsPerson, _after(11), {
          _sourceOf(b),
        }),
      )
      ..emit();
    await pumpEventQueue();
    expect(rig.last.checks, [
      SearchCheck(
        host: 'h2.site.test',
        state: HostCheckState.opening,
        sectionIds: {b.id},
      ),
    ]);
    final again = rig.notifier.verify('h2.site.test');
    expect(checks.verifyCalls, ['h2.site.test'], reason: 'asked once');
    checks.answer('h2.site.test', cleared: false);
    expect(await verifying, isFalse);
    expect(await again, isFalse);
    expect(_rowStates(rig.last), [HostCheckState.needsPerson]);
  });

  test('a Verify whose check throws answers false: its row needs you again, '
      'the throw is logged by its type alone, and verifyAll goes on', () async {
    // Talker's console box for each throw is kept off the console; the case
    // reads talker's history, which printing nothing leaves as it is.
    final printing = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {};
    try {
      final rig = _Rig(lanes: const LaneLimits(js: 4, cloudstream: 1, http: 4))
        ..show();
      final a = skyEntry('com.made.up.alpha');
      final b = skyEntry('com.made.up.beta');
      await rig.give([a, b]);
      final checks = rig.checks;
      for (final (host, entry) in [('h1.site.test', a), ('h2.site.test', b)]) {
        checks.put(
          _check(host, HostCheckState.needsPerson, _after(1), {
            _sourceOf(entry),
          }),
        );
      }
      withClock(Clock.fixed(_at), () => rig.notifier.submit('dune'));
      rig.fake
        ..searchOf(a).fail(ExtensionNeedsPerson(a.plugin, 'h1.site.test'))
        ..searchOf(b).fail(ExtensionNeedsPerson(b.plugin, 'h2.site.test'));
      await pumpEventQueue();
      talker.cleanHistory();
      checks.verifyThrows = StateError(
        'made-up failure at https://h1.site.test/made-up-path?made-up-key=1',
      );

      var done = false;
      unawaited(
        rig.notifier.verifyAll(stands: _stands).then((_) => done = true),
      );
      await pumpEventQueue();
      expect(checks.verifyCalls, ['h1.site.test', 'h2.site.test']);
      expect(done, isTrue, reason: 'verifyAll went on, and ended');
      expect(_rowStates(rig.last), [
        HostCheckState.needsPerson,
        HostCheckState.needsPerson,
      ], reason: 'each row needs you again');
      expect(rig.fake.asked, [a.id, b.id], reason: 'nothing runs again');
      expect(
        talker.history.where(
          (entry) => entry.message?.contains('StateError') ?? false,
        ),
        hasLength(2),
        reason: 'each throw logged, by its type',
      );
      expectLogHoldsNone(['made-up failure', '/made-up-path', 'made-up-key']);
    } finally {
      debugPrint = printing;
      talker.cleanHistory();
    }
  });

  test('while Search is away nothing is listened to and nothing runs again; '
      'the return reads the checks afresh, and the rows are open as they '
      'were', () async {
    final rig = _Rig(lanes: const LaneLimits(js: 4, cloudstream: 1, http: 4))
      ..show();
    final a = skyEntry('com.made.up.alpha');
    final b = skyEntry('com.made.up.beta');
    await rig.give([a, b]);
    final both = {_sourceOf(a), _sourceOf(b)};
    final checks = rig.checks
      ..put(_check('h1.site.test', HostCheckState.cleared, _after(1), both));
    withClock(Clock.fixed(_at), () => rig.notifier.submit('dune'));
    rig.notifier.setChecksOpen(open: true);

    // Search goes. Meanwhile h1 asks again, and b fails for it: the last
    // read, which found h1 cleared, runs nothing again.
    rig.leave();
    await pumpEventQueue();
    expect(checks.listening, 0);
    checks
      ..put(_check('h1.site.test', HostCheckState.needsPerson, _after(3), both))
      ..emit();
    rig.fake.searchOf(b).fail(ExtensionNeedsPerson(b.plugin, 'h1.site.test'));
    await pumpEventQueue();
    expect(_rowStates(rig.last), [HostCheckState.cleared]);

    rig.show();
    await pumpEventQueue();
    expect(checks.listening, 1);
    expect(rig.fake.asked, [a.id, b.id], reason: 'b runs nothing again');
    expect(_rowStates(rig.last), [HostCheckState.needsPerson]);
    expect(rig.last.checksOpen, isTrue);
  });

  test("a silenced host is taken back through the app's host checks, and its "
      'row says so at once', () async {
    final rig = _Rig()..show();
    final a = skyEntry('com.made.up.alpha');
    await rig.give([a]);
    final checks = rig.checks
      ..put(
        _check('h1.site.test', HostCheckState.needsPerson, _after(1), {
          _sourceOf(a),
        }).standing(silenced: true),
      );
    withClock(Clock.fixed(_at), () => rig.notifier.submit('dune'));
    expect(rig.last.checks.single.silenced, isTrue);
    rig.notifier.unsilence('h1.site.test');
    expect(checks.unsilenceCalls, ['h1.site.test']);
    expect(rig.last.checks.single.silenced, isFalse);
  });

  test("its toString counts the checks, never a host's address", () async {
    const token = 'made-up-3g6b-token-6620';
    final sources = _FedStremio();
    final rig = _Rig(sources: sources)..show();
    final sky = skyEntry('com.made.up.alpha');
    final addon = addonEntry('addon.test/$token');
    expect(addon.plugin.id.contains(token), isTrue, reason: 'its address');
    await rig.give([sky, addon]);
    final checks = rig.checks
      ..put(
        _check('one.site.test', HostCheckState.needsPerson, _after(1), {
          _sourceOf(sky),
        }),
      )
      ..put(
        _check('addon.test', HostCheckState.checking, _after(1), {
          _sourceOf(addon),
        }),
      );
    withClock(Clock.fixed(_at), () => rig.notifier.submit('dune'));
    sources.fake
        .searchOf(sky)
        .fail(ExtensionNeedsPerson(sky.plugin, 'one.site.test'));
    sources.stremio.single.add(
      CallError(addon.plugin, ExtensionNeedsPerson(addon.plugin, 'addon.test')),
    );
    await pumpEventQueue();

    // No source the checks were read for holds the token or an address.
    expect(checks.readSources, isNotEmpty);
    for (final read in checks.readSources) {
      for (final source in read!) {
        expect(source.contains(token), isFalse, reason: 'the token');
        expect(source.contains('://'), isFalse, reason: 'an address');
      }
    }

    // Both failed for a check: a row each, compared as truth values.
    final state = rig.last;
    expect(_statuses(state), [
      (sky.id, SearchSectionStatus.failed),
      (addon.id, SearchSectionStatus.failed),
    ]);
    expect(
      [for (final check in state.checks) check.state],
      [HostCheckState.needsPerson, HostCheckState.checking],
    );
    expect(
      state.checks.first.host == 'one.site.test',
      isTrue,
      reason: "the first row's host",
    );
    expect(
      state.checks.last.host == 'addon.test',
      isTrue,
      reason: "the add-on's row's host",
    );

    // Its text counts them.
    final own = state.toString();
    expect(
      own ==
          'SearchResultsState(generation: ${state.generation}, scope: all, '
              'sections: 2, hits: 0, checks: 2)',
      isTrue,
      reason: 'the format, with its counts',
    );
    // No text of the state's or its rows' holds the token or an address; the
    // state's own holds no host.
    final texts = [
      own,
      for (final check in state.checks) ...[
        check.toString(),
        check.host,
        ...check.sectionIds,
      ],
    ];
    for (final text in texts) {
      expect(text.contains(token), isFalse, reason: 'the token');
      expect(text.contains('://'), isFalse, reason: 'an address');
    }
    expect(own.contains('site.test'), isFalse, reason: 'a host');
    expect(own.contains('addon.test'), isFalse, reason: "the add-on's host");

    // The format, on a state that holds no planted value: one check.
    expect(
      SearchResultsState(
        generation: 3,
        checks: [
          SearchCheck(
            host: 'site.test',
            state: HostCheckState.needsPerson,
            sectionIds: {sky.id},
          ),
        ],
      ).toString(),
      'SearchResultsState(generation: 3, scope: all, sections: 0, hits: 0, '
      'checks: 1)',
    );
  });

  // Plan 3T (Task 3T-4; Rulings 3T-10 and 3T-22): the clear, Back's on a TV
  // through Search's controller.
  test('clear cancels the fan-out with every scope, forgets the check rows '
      'and leaves the empty state, its query blank', () async {
    final rig = _Rig()..show();
    final a = skyEntry('com.made.up.alpha');
    final b = csEntry('plug-b', provider: 'Prov B');
    final c = addonEntry('addon.test');
    await rig.give([a, b, c, nuvioEntry]);
    final checks = rig.checks
      ..put(
        _check('one.site.test', HostCheckState.needsPerson, _after(1), {
          _sourceOf(a),
        }),
      );
    withClock(Clock.fixed(_at), () => rig.notifier.submit('dune'));
    final query = rig.last;
    final fanOut = rig.notifier.debugFanOut!;

    // a fails for a check: its row stands, and the host checks are listened
    // to. The rest run: b's call, the add-on's stream and Nuvio's request.
    rig.fake.searchOf(a).fail(ExtensionNeedsPerson(a.plugin, 'one.site.test'));
    await pumpEventQueue();
    expect(rig.last.checks, [
      SearchCheck(
        host: 'one.site.test',
        state: HostCheckState.needsPerson,
        sectionIds: {a.id},
      ),
    ]);
    rig.notifier.setChecksOpen(open: true);
    expect(checks.listening, 1);
    final scopes = [
      rig.fake.searchOf(b).scope,
      rig.fake.stremio.single.scope,
      rig.fake.tmdb.single.scope,
      for (final system in ExtensionSystem.values)
        fanOut.debugSystemScope(system)!,
    ];
    expect(scopes, hasLength(3 + ExtensionSystem.values.length));
    expect(scopes.where((scope) => scope.isCancelled), isEmpty);
    final reads = checks.readTimes.length;

    rig.notifier.clear();
    // Every scope cancelled at once, and the fan-out let go.
    expect(scopes.where((scope) => !scope.isCancelled), isEmpty);
    expect(rig.notifier.debugFanOut, isNull);

    // The empty state, its query blank, under a new generation.
    final cleared = rig.last;
    expect(cleared.query, isEmpty);
    expect(cleared.sections, isEmpty);
    expect(cleared.checks, isEmpty);
    expect(cleared.checksOpen, isFalse);
    expect(cleared.submittedAt, isNull);
    expect(cleared.scope, const SearchScope.all());
    expect(cleared.dropped, isFalse);
    expect(cleared.generation, greaterThan(query.generation));
    expect(cleared, SearchResultsState(generation: cleared.generation));

    // The check rows forgotten: their listen ended, and a change of the host
    // checks reads nothing more.
    await pumpEventQueue();
    expect(checks.log.last, 'cancel');
    expect(checks.listening, 0);
    checks.emit();
    await pumpEventQueue();
    expect(checks.readTimes, hasLength(reads));
    expect(rig.last, same(cleared));
  });

  test('an answer to the cleared query is never taken up', () async {
    final rig = _Rig()..show();
    final a = skyEntry('pkg-a');
    final b = csEntry('plug-b', provider: 'Prov B');
    final c = addonEntry('addon.test');
    await rig.give([a, b, c, nuvioEntry]);
    rig.notifier.submit('dune');
    final query = rig.last;
    final first = rig.fake.tmdb.single;
    rig.fake.searchOf(a).answer(['Dune']);
    await pumpEventQueue();
    expect(_statusOf(rig.last, a), SearchSectionStatus.results);

    rig.notifier.clear();
    final cleared = rig.last;
    expect(cleared.generation, greaterThan(query.generation));
    expect(cleared.sections, isEmpty);
    final told = rig.heard.length;

    // The query's late answers, b's and the add-on's: nothing is taken up.
    rig.fake.searchOf(b).answer(['Dune']);
    rig.fake.stremio.single.batch(c.plugin, ['Dune']);
    await pumpEventQueue();
    expect(rig.heard.skip(told), isEmpty, reason: 'nothing taken up');
    expect(rig.last, same(cleared));

    // Nor by the same query run again: its sections are its own, and the
    // cleared query's last answer, Nuvio's, lands on none of them.
    rig.notifier.submit('dune');
    final again = rig.last;
    expect(again.generation, greaterThan(cleared.generation));
    expect(_statusOf(again, nuvioEntry), SearchSectionStatus.searching);
    first.answer(['Dune']);
    await pumpEventQueue();
    expect(_statusOf(rig.last, nuvioEntry), SearchSectionStatus.searching);
    expect(rig.last.generation, again.generation);
    expect(rig.fake.tmdb, hasLength(2), reason: 'the run again asks its own');
  });

  test('the next submit after a clear takes the last scope kept', () async {
    final rig = _Rig()..show();
    final a = skyEntry('pkg-a');
    // b on CloudStream, a system of its own: its call runs on through the
    // narrowing to a (Ruling 3G-6), and only the clear cancels it.
    final b = csEntry('plug-b', provider: 'Prov B');
    await rig.give([a, b]);
    rig.notifier.submit('dune');
    await pumpEventQueue();
    final running = rig.fake.searchOf(b);
    rig.notifier.choose(onlyOf(a));
    await pumpEventQueue();
    expect(rig.last.scope, onlyScopeOf(a));
    expect(
      running.scope.isCancelled,
      isFalse,
      reason: "the narrowing leaves b's running call running",
    );

    // The cleared state is the empty one, at All; the scope kept beyond it,
    // a's, is the one its next submit runs, which Search shows meanwhile.
    // The clear cancels every scope of the query, b's call out of a's scope
    // with it.
    rig.notifier.clear();
    expect(running.scope.isCancelled, isTrue, reason: "b's call cancelled");
    expect(rig.last.scope, const SearchScope.all());
    final kept = rig.container.read(searchLastChoiceProvider);
    expect(kept, onlyOf(a));
    expect(kept.scopeIn(viewOf([a, b]), tmdb: true), onlyScopeOf(a));

    final asked = rig.fake.searches.length;
    rig.notifier.submit('arrival');
    expect(rig.last.query, 'arrival');
    expect(rig.last.scope, onlyScopeOf(a));
    expect(rig.notifier.debugFanOut!.scope, onlyScopeOf(a));
    await pumpEventQueue();
    expect(
      [for (final search in rig.fake.searches.skip(asked)) search.provider.id],
      [a.id],
      reason: "a's section alone is asked",
    );
  });

  test('clear on a dropped or closed holder does nothing', () async {
    final rig = _Rig()..show();
    // The notifier, kept from before only to reach the clear's guard. Search's
    // controller keeps none: it reads the notifier afresh at each call, and
    // after a drop that read builds the holder again.
    final notifier = rig.notifier;
    final a = skyEntry('pkg-a');
    final b = skyEntry('pkg-b');
    await rig.give([a, b]);
    notifier
      ..submit('dune')
      ..choose(onlyOf(a));

    // Dropped: a critical warning while nothing listens. The clear tells
    // nothing, and builds nothing again.
    rig.leave();
    await pumpEventQueue();
    rig.warn(MemoryPressureLevel.critical);
    expect(rig.last, same(SearchResultsState.droppedState));
    var told = rig.heard.length;
    notifier.clear();
    await pumpEventQueue();
    expect(rig.heard, hasLength(told), reason: 'nothing told');
    expect(rig.last, same(SearchResultsState.droppedState));
    expect(notifier.debugFanOut, isNull);

    // The next listener builds it again, empty.
    rig.show();
    await pumpEventQueue();
    expect(rig.last, const SearchResultsState());

    // Closed: its build disposed while nothing listens, as an invalidate
    // does, and nothing has built it again.
    rig.leave();
    await pumpEventQueue();
    rig.container.invalidate(searchResultsProvider);
    told = rig.heard.length;
    notifier.clear();
    await pumpEventQueue();
    expect(rig.heard, hasLength(told), reason: 'nothing told');

    // Neither touched the scope kept: the next submit asks a's section alone.
    expect(rig.container.read(searchLastChoiceProvider), onlyOf(a));
    rig.show();
    await pumpEventQueue();
    expect(rig.last, const SearchResultsState());
    final asked = rig.fake.searches.length;
    notifier.submit('arrival');
    await pumpEventQueue();
    expect(
      [for (final search in rig.fake.searches.skip(asked)) search.provider.id],
      [a.id],
    );
  });

  test('clear asks no source and no host', () async {
    // Nuvio's section asks TMDB through the app's sources, over a client
    // whose network is scripted, with a made-up key that no line prints: a
    // request to a host is a call of its adapter.
    const key = 'made-up-3t4-tmdb-key-6620';
    final tmdb = _Tmdb(key);
    final fake = FakeSearchSources();
    final rig = _Rig(sources: _TmdbThroughClient(fake, tmdb.client))..show();
    final a = skyEntry('com.made.up.alpha');
    final b = skyEntry('com.made.up.beta');
    final c = skyEntry('com.made.up.gamma');
    final d = skyEntry('com.made.up.delta');
    await rig.give([a, b, c, d, nuvioEntry]);
    final checks = rig.checks
      ..put(
        _check('one.site.test', HostCheckState.needsPerson, _after(1), {
          _sourceOf(a),
        }),
      );
    // Nuvio's request is held in flight.
    final gate = Completer<ScriptedAnswer>();
    tmdb.adapter.enqueue(ScriptedAnswer.hold(gate));
    withClock(Clock.fixed(_at), () => rig.notifier.submit('dune'));
    await pumpEventQueue();

    // a fails for a check, and has its row; c takes its slot, and d waits
    // for one.
    fake.searchOf(a).fail(ExtensionNeedsPerson(a.plugin, 'one.site.test'));
    await pumpEventQueue();
    expect(fake.asked, [a.id, b.id, c.id]);
    expect(tmdb.adapter.calls.length, 1, reason: "Nuvio's request in flight");
    expect(checks.listening, 1);
    final asked = fake.searches.length;
    final logged = checks.log.length;

    rig.notifier.clear();
    await pumpEventQueue();
    // The calls running answer late, and their lanes free: d's waiting call
    // was withdrawn, and is never asked.
    fake.searchOf(b).answer(['Dune']);
    fake.searchOf(c).answer(['Dune']);
    gate.complete(tmdbTitlesAnswer(['Dune']));
    await pumpEventQueue();
    expect(fake.searches, hasLength(asked), reason: 'no source asked');
    expect(tmdb.adapter.cancels, 1, reason: "Nuvio's request cancelled");
    expect(tmdb.adapter.calls.length, 1, reason: 'no request to a host');
    expect(checks.log.skip(logged), [
      'cancel',
    ], reason: 'the host checks asked nothing: their listen ended');
    expect(checks.verifyCalls, isEmpty);

    // Nor after it: a change of the host checks, a listener's return, and a
    // change of the view ask nothing.
    checks.emit();
    rig.leave();
    await pumpEventQueue();
    rig.show();
    await rig.give([a, b, c, d, nuvioEntry, skyEntry('com.made.up.epsilon')]);
    expect(fake.searches, hasLength(asked));
    expect(tmdb.adapter.calls.length, 1);
    expect(checks.log.skip(logged), ['cancel']);
    expect(rig.last.query, isEmpty);
  });
}

/// The lanes of every case unless it says otherwise: two JavaScript slots,
/// one CloudStream slot.
const _lanes = LaneLimits(js: 2, cloudstream: 1, http: 4);

/// A case's container: the holder over [fake] (or [sources]), the views the
/// case gives ([give]) listened to by a container-level listener, a scheduler
/// of [lanes], a memory-pressure bus of the case's own, and [checks] as the
/// app's host checks. Each state the holder gives is heard in [heard]. The
/// search screen shows while the case's own listener holds ([show]), until
/// it goes ([leave]).
final class _Rig {
  _Rig({SearchSources? sources, LaneLimits lanes = _lanes}) : bus = _bus() {
    final views = _views;
    addTearDown(views.close);
    container = ProviderContainer.test(
      overrides: [
        searchSourcesProvider.overrideWithValue(sources ?? fake),
        searchableProvidersProvider.overrideWith((ref) => views.stream),
        extensionSchedulerProvider.overrideWith((ref) {
          final scheduler = LaneScheduler(limits: lanes);
          ref.onDispose(scheduler.close);
          return scheduler;
        }),
        memoryPressureBusProvider.overrideWithValue(bus),
        hostChecksProvider.overrideWithValue(checks),
      ],
    );
    container
      ..listen<SearchResultsState>(
        searchResultsProvider,
        (_, next) => heard.add(next),
        weak: true,
      )
      ..listen(searchableProvidersProvider, (_, _) {});
  }

  final fake = FakeSearchSources();
  final MemoryPressureBus bus;
  final _views = StreamController<SearchableProviders>.broadcast();
  late final ProviderContainer container;

  /// The app's host checks, as the case sets them.
  final checks = FakeSearchHostChecks();

  /// Every state the holder gave, in order.
  final heard = <SearchResultsState>[];

  ProviderSubscription<SearchResultsState>? _screen;

  /// The holder's notifier, read once: the same across its builds.
  late final SearchResults notifier = container.read(
    searchResultsProvider.notifier,
  );

  /// The last state the holder gave.
  SearchResultsState get last => heard.last;

  /// The search screen shows: an active listener.
  void show() => _screen = container.listen<SearchResultsState>(
    searchResultsProvider,
    (_, _) {},
  );

  /// The search screen goes.
  void leave() {
    _screen?.close();
    _screen = null;
  }

  /// The view of [entries] comes.
  Future<void> give(List<SearchableProvider> entries) async {
    _views.add(viewOf(entries));
    await pumpEventQueue();
  }

  /// Tells [bus] a warning at [level], with talker's line kept off the
  /// console.
  void warn(MemoryPressureLevel level) => _quietly(() => bus.emit(level));
}

/// [SearchSources] that are [fake]'s, each ask told to [onAsk] with its query
/// before [fake] records it.
final class _AskingSources implements SearchSources {
  final fake = FakeSearchSources();

  /// Told of each ask, SkyStream's, CloudStream's, Stremio's and TMDB's.
  void Function(String query) onAsk = (_) {};

  @override
  bool get canSearchTmdb => fake.canSearchTmdb;

  @override
  Future<ProviderAnswer> search(
    SearchableProvider provider,
    String query, {
    required CallScope scope,
    CallPriority priority = CallPriority.onScreen,
  }) {
    onAsk(query);
    return fake.search(provider, query, scope: scope, priority: priority);
  }

  @override
  List<ExtensionId> stremioCatalogs(Set<ExtensionId> addons) =>
      fake.stremioCatalogs(addons);

  @override
  Stream<CallResult<StremioSearchBatch>> searchStremio(
    String query, {
    required Set<ExtensionId> addons,
    required CallScope scope,
    required FanOutPacer pacer,
  }) {
    onAsk(query);
    return fake.searchStremio(
      query,
      addons: addons,
      scope: scope,
      pacer: pacer,
    );
  }

  @override
  List<SearchHit> stremioHits(StremioSearchBatch batch) =>
      fake.stremioHits(batch);

  @override
  Future<List<SearchHit>> searchTmdb(String query, {required CallScope scope}) {
    onAsk(query);
    return fake.searchTmdb(query, scope: scope);
  }
}

/// [SearchSources] whose SkyStream, CloudStream and Stremio are [_fake]'s,
/// and whose TMDB is the app's sources over [client]: its key read at each
/// call, as the app's.
final class _TmdbThroughClient implements SearchSources {
  _TmdbThroughClient(this._fake, TmdbClient client)
    : _app = AppSearchSources(
        skyStream: () => throw StateError('SkyStream is the fake'),
        cloudStream: () => throw StateError('CloudStream is the fake'),
        stremio: () => throw StateError('Stremio is the fake'),
        tmdb: () => client,
      );

  final FakeSearchSources _fake;
  final AppSearchSources _app;

  @override
  bool get canSearchTmdb => _app.canSearchTmdb;

  @override
  Future<ProviderAnswer> search(
    SearchableProvider provider,
    String query, {
    required CallScope scope,
    CallPriority priority = CallPriority.onScreen,
  }) => _fake.search(provider, query, scope: scope, priority: priority);

  @override
  List<ExtensionId> stremioCatalogs(Set<ExtensionId> addons) =>
      _fake.stremioCatalogs(addons);

  @override
  Stream<CallResult<StremioSearchBatch>> searchStremio(
    String query, {
    required Set<ExtensionId> addons,
    required CallScope scope,
    required FanOutPacer pacer,
  }) => _fake.searchStremio(query, addons: addons, scope: scope, pacer: pacer);

  @override
  List<SearchHit> stremioHits(StremioSearchBatch batch) =>
      _fake.stremioHits(batch);

  @override
  Future<List<SearchHit>> searchTmdb(
    String query, {
    required CallScope scope,
  }) => _app.searchTmdb(query, scope: scope);
}

/// TMDB's client on sky_net's HTTP client, the app's kind, whose network is a
/// scripted adapter and whose clearance only notes each request, with the
/// made-up key [key].
final class _Tmdb {
  _Tmdb(this._key);

  final String _key;
  final adapter = ScriptedAdapter();

  late final Dio _dio = createSkyDio(
    const SkyHttpConfig(),
    clearance: RecordingClearanceHook(),
  )..httpClientAdapter = adapter;

  late final TmdbClient client = TmdbClient(
    dio: () => _dio,
    apiKey: () => _key,
    log: (_, _) {},
  );

  /// Queues [body] as a 200.
  void answer(Object body) => adapter.enqueue(ScriptedAnswer.json(body));
}

/// A hit of [entry]'s that holds no planted value.
SearchHit _plainHit(SearchableProvider entry) => SearchHit(
  title: 'Arrival',
  target: ProviderTitle(
    entry.plugin,
    'https://site.test/arrival',
    name: 'Arrival',
  ),
);

/// Waits a turn of the event queue at a time, 50 at most, until [done].
Future<void> _settle(bool Function() done) async {
  for (var turn = 0; turn < 50 && !done(); turn++) {
    await pumpEventQueue();
  }
  expect(done(), isTrue, reason: 'settled');
}

/// Whether [section] has ended: neither searching nor waiting.
bool _ended(SearchSection section) =>
    section.status != SearchSectionStatus.searching;

/// [state]'s sections, each its id and where it stands.
List<(String, SearchSectionStatus)> _statuses(SearchResultsState state) => [
  for (final section in state.sections) (section.provider.id, section.status),
];

/// Where [entry]'s section of [state] stands.
SearchSectionStatus _statusOf(
  SearchResultsState state,
  SearchableProvider entry,
) => state.sections
    .singleWhere((section) => section.provider.id == entry.id)
    .status;

/// A memory-pressure bus of a case's own, on iOS, where a warning's level
/// comes from the foreground: no trim channel. Disposed at the case's end.
MemoryPressureBus _bus() {
  final bus = MemoryPressureBus(
    foreground: ValueNotifier(true),
    platform: TargetPlatform.iOS,
  );
  addTearDown(bus.dispose);
  return bus;
}

/// Runs [body] with talker's console lines silenced and its history emptied
/// after.
void _quietly(void Function() body) {
  final printing = debugPrint;
  debugPrint = (String? message, {int? wrapWidth}) {};
  try {
    body();
  } finally {
    debugPrint = printing;
    talker.cleanHistory();
  }
}

/// When each check case's query is submitted.
final _at = DateTime.utc(2026, 12, 4, 9);

/// [minutes] after [_at].
DateTime _after(int minutes) => _at.add(Duration(minutes: minutes));

/// A page that stands until the end.
Future<bool> _stands() async => true;

/// [entry]'s check source, as the holder takes it (Ruling 3D-32(c)).
String _sourceOf(SearchableProvider entry) =>
    checkSourceOfProvider(entry.plugin, entry.provider);

/// A check of [host], in [state] since it was last met, at [metAt], by
/// requests of [sources].
HostCheck _check(
  String host,
  HostCheckState state,
  DateTime metAt,
  Set<String> sources,
) => HostCheck(
  host: host,
  state: state,
  since: metAt,
  metAt: metAt,
  sources: sources,
);

/// The states of [state]'s check rows, in order.
List<HostCheckState> _rowStates(SearchResultsState state) => [
  for (final check in state.checks) check.state,
];

/// [SearchSources] that are [fake]'s, but whose Stremio search is a stream
/// the case feeds ([stremio]), a catalog's failure among what it can give.
final class _FedStremio implements SearchSources {
  final fake = FakeSearchSources();

  /// Each Stremio search's stream, in order.
  final stremio = <StreamController<CallResult<StremioSearchBatch>>>[];

  @override
  bool get canSearchTmdb => fake.canSearchTmdb;

  @override
  Future<ProviderAnswer> search(
    SearchableProvider provider,
    String query, {
    required CallScope scope,
    CallPriority priority = CallPriority.onScreen,
  }) => fake.search(provider, query, scope: scope, priority: priority);

  @override
  List<ExtensionId> stremioCatalogs(Set<ExtensionId> addons) =>
      fake.stremioCatalogs(addons);

  @override
  Stream<CallResult<StremioSearchBatch>> searchStremio(
    String query, {
    required Set<ExtensionId> addons,
    required CallScope scope,
    required FanOutPacer pacer,
  }) {
    final events = StreamController<CallResult<StremioSearchBatch>>();
    addTearDown(events.close);
    stremio.add(events);
    return events.stream;
  }

  @override
  List<SearchHit> stremioHits(StremioSearchBatch batch) =>
      fake.stremioHits(batch);

  @override
  Future<List<SearchHit>> searchTmdb(
    String query, {
    required CallScope scope,
  }) => fake.searchTmdb(query, scope: scope);
}
