// What decides the main buttons of a TMDB or an AniList title's page, and what
// stands for its direct links (plan 4D, 4D-R5 and R8; Task 4D-5), without a
// widget: how the person's own history and marks are asked, once and early; who
// may have links; and what becomes of both as the title lands or doesn't.
import 'dart:async' show Completer;

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart'
    show TmdbNoKey, TmdbNotFound, TmdbOffline, TmdbRefused, episodeMarkKey;
import 'package:sky_extensions/sky_extensions.dart' show StremioVideo;
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderSubscription;
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show safeStartDecisionProvider;
import 'package:skystream/common/downloads/title_downloads.dart'
    show DownloadId, DownloadedCopy, titleDownloadsProvider;
import 'package:skystream/common/extensions/title_service.dart';
import 'package:skystream/features/title/application/title_finders.dart';
import 'package:skystream/features/title/application/title_first.dart';
import 'package:skystream/features/title/application/title_play.dart'
    show playedItemOf;

import '../../support/fake_title_downloads.dart';
import 'support/page_support.dart';
import 'support/sources_fakes.dart';
import 'support/title_fakes.dart';
import 'support/watch_fakes.dart';

final _film = tmdbLoaded();
final _series = tmdbSeries();

void main() {
  late FakeTitleService service;
  late FakeSourcesCalls calls;
  late List<ProviderSubscription<Object?>> held;

  setUp(() {
    service = FakeTitleService();
    calls = FakeSourcesCalls(nuvioActive: false);
  });

  /// The page of [title], its load still under way. [own] says what a Stremio
  /// title's add-ons have.
  HeldPage open(
    LoadedTitle title, {
    FakeHistory? history,
    FakeMarks? marks,
    FakeOwnLinks? own,
    FakeTitleDownloads? downloads,
    SafeStartDecision decision = SafeStartDecision.normal,
  }) {
    final (:target, :view) = targetOf(title);
    final views = viewStream();
    final page = openPageOf(
      target,
      service,
      views,
      history: history,
      marks: marks,
      more: [
        ...sourcesOverrides(calls, own: own),
        safeStartDecisionProvider.overrideWithValue(decision),
        if (downloads != null)
          titleDownloadsProvider.overrideWithValue(downloads),
      ],
    );
    views.add(view);
    held = [
      page.container.listen(page.key.first, (_, _) {}),
      page.container.listen(page.key.directLinks, (_, _) {}),
    ];
    return page;
  }

  TitleFirst? first(HeldPage page) => page.container.read(page.key.first);
  Begun? begun(HeldPage page) => page.container.read(page.key.begun);
  DirectLinks? links(HeldPage page) =>
      page.container.read(page.key.directLinks);

  FakeHistory rowOfFilm({double at = 0.4}) =>
      FakeHistory(row: rowOf(_film.item.url, null, at: at));

  group('begun', () {
    test('by its row, and where it was left', () async {
      for (final (at, isMidway) in [(0.4, true), (0.0, false)]) {
        final page = open(_film, history: rowOfFilm(at: at));
        expect(begun(page), isNull);
        await pumpEventQueue();
        expect(begun(page), (
          isBegun: true,
          row: _film.item.url,
          isMidway: isMidway,
        ));
      }
    });

    test('by a mark on an episode, not by one taken off', () async {
      for (final watched in [true, false]) {
        for (final (season, number) in [(1, 1), (1, 30), (7, 3)]) {
          final page = open(
            _series,
            marks: FakeMarks({
              episodeMarkKey(
                _series.item.url,
                Episode(name: '', url: '', season: season, episode: number),
              ): (
                watched: watched,
                atMs: 1,
              ),
            }),
          );
          await pumpEventQueue();
          expect(
            begun(page)!.isBegun,
            watched,
            reason: 'S$season E$number, $watched',
          );
        }
      }
    });

    test('never of an anime, whose row is known with its details', () {
      expect(begun(open(aniListLoaded()))!.isBegun, isFalse);
    });

    test('not when the store fails or takes too long, and a row that comes '
        'later changes nothing', () async {
      final failing = open(_film, history: FakeHistory()..row.fail());
      await pumpEventQueue();
      expect(begun(failing)!.isBegun, isFalse);

      final history = rowOfFilm()..row.hold();
      final slow = open(_film, history: history);
      await pumpEventQueue();
      expect(first(slow), isNull);
      await Future<void>.delayed(
        TitleBegun.longestWait + const Duration(milliseconds: 100),
      );
      expect(begun(slow)!.isBegun, isFalse);
      history.row.letGo();
      await pumpEventQueue();
      expect(begun(slow)!.isBegun, isFalse);
    });
  });

  group('the buttons', () {
    test(
      'Play while someone is on, from the start of the app as well',
      () async {
        calls.starting[ExtensionSystem.nuvio] = Completer();
        final page = open(_film, history: rowOfFilm());
        await pumpEventQueue();
        expect(first(page), (hasPlay: true, canPlay: true, hasFind: true));
        calls.started(ExtensionSystem.nuvio);
        await pumpEventQueue();
        expect(first(page)!.hasPlay, isFalse);
        calls.switchOn(addons: 1);
        await pumpEventQueue();
        expect(first(page)!.hasPlay, isTrue);
        calls.switchOn();
        await pumpEventQueue();
        expect(first(page), (hasPlay: false, canPlay: true, hasFind: true));
      },
    );

    test('without the title Play is out of use, and both stay', () async {
      calls.switchOn(scrapers: 1);
      final page = open(_film, history: rowOfFilm());
      await pumpEventQueue();
      service.loads.single.fail(const TmdbOffline());
      await pumpEventQueue();
      expect(first(page), (hasPlay: true, canPlay: false, hasFind: true));
    });

    test('an anime whose details failed is searched by its card, and not '
        'without a name', () async {
      for (final title in ['Stand-in Anime 3', '']) {
        final page = open(aniListLoaded(title: title));
        await pumpEventQueue();
        expect(first(page)!.hasFind, isTrue, reason: 'it loads');
        service.loads.last.fail(const TmdbOffline());
        await pumpEventQueue();
        expect(first(page)!.hasFind, title.isNotEmpty, reason: '"$title"');
      }
    });
  });

  group('the buttons of a Stremio title', () {
    final film = stremioLoaded();
    final series = stremioLoaded(
      type: 'series',
      id: 'tt1',
      videos: [
        for (final n in [1, 2, 3])
          StremioVideo(id: 'tt1:1:$n', title: 'Part $n', season: 1, episode: n),
      ],
    );
    FakeHistory rowIn(LoadedTitle title) =>
        FakeHistory(row: rowOf(title.item.url, title.item.episodes?.first));

    test('Play where it was begun and somebody has links for such a title, as '
        'on every page that no provider gave', () async {
      for (final title in [film, series]) {
        for (final addons in [2, 0]) {
          for (final isBegun in [true, false]) {
            final page = open(
              title,
              history: isBegun ? rowIn(title) : null,
              own: FakeOwnLinks(addons: addons),
            );
            await pumpEventQueue();
            final before = first(page);
            expect(before, (
              hasPlay: isBegun && addons > 0,
              canPlay: true,
              hasFind: addons > 0,
            ), reason: '${title.item.contentType}, $addons, begun: $isBegun');
            service.loads.last.answer(title);
            await pumpEventQueue();
            expect(first(page), before, reason: 'once the title is here');
          }
        }
      }
    });

    test('nothing before it is known, for half a second at most, unless its '
        'own add-on has links', () async {
      for (final own in [null, cinema]) {
        final history = rowIn(film)..row.hold();
        final page = open(
          film,
          history: history,
          own: FakeOwnLinks(own: own, addons: 2),
        );
        await pumpEventQueue();
        expect(first(page)?.hasPlay, own == null ? isNull : isTrue);
        await Future<void>.delayed(
          TitleBegun.longestWait + const Duration(milliseconds: 100),
        );
        expect(first(page), (
          hasPlay: own != null,
          canPlay: true,
          hasFind: true,
        ));
        history.row.letGo();
        await pumpEventQueue();
        expect(first(page)!.hasPlay, own != null);
      }
    });

    test('begun by a mark alone, whatever its add-on calls it, unless it is '
        'a film', () async {
      for (final type in ['series', 'anime', 'cartoon', 'movie']) {
        final title = stremioLoaded(
          type: type,
          id: 'tt1',
          videos: [
            for (final n in [1, 2, 3])
              StremioVideo(
                id: 'tt1:1:$n',
                title: 'Part $n',
                season: 1,
                episode: n,
              ),
          ],
        );
        final second = Episode(name: '', url: '', season: 1, episode: 2);
        final page = open(
          title,
          marks: FakeMarks({
            episodeMarkKey(title.item.url, second): (watched: true, atMs: 1),
          }),
          own: FakeOwnLinks(addons: 2),
        );
        await pumpEventQueue();
        expect(first(page)!.hasPlay, type != 'movie', reason: type);
      }
    });

    test(
      'Play at once where it is saved, before the history answers',
      () async {
        final history = rowIn(film)..row.hold();
        final downloads = FakeTitleDownloads()
          ..save(
            DownloadId.of(playedItemOf(film)),
            const DownloadedCopy(path: '/media/film.mkv'),
          );
        final page = open(
          film,
          history: history,
          own: FakeOwnLinks(addons: 2),
          downloads: downloads,
        );
        await pumpEventQueue();
        expect(first(page)?.hasPlay, isTrue);
        history.row.letGo();
        await pumpEventQueue();
        expect(first(page)?.hasPlay, isTrue);
      },
    );

    test('neither once its load has failed', () async {
      final page = open(
        film,
        history: rowIn(film),
        own: FakeOwnLinks(addons: 2),
      );
      await pumpEventQueue();
      expect(first(page)!.hasPlay, isTrue);
      service.loads.last.fail(const TmdbNotFound());
      await pumpEventQueue();
      expect(first(page), (hasPlay: false, canPlay: true, hasFind: false));
    });
  });

  group('direct links', () {
    test('nothing while nobody is on, and at a safe start', () async {
      expect(links(open(_film)), isNull);
      calls.switchOn(scrapers: 3);
      final safe = open(
        _film,
        decision: const SafeStartDecision(
          skipExtensions: true,
          failedStarts: 2,
        ),
      );
      expect(links(safe), isNull);
    });

    test('a place while a system starts, then who is on', () async {
      calls.starting[ExtensionSystem.stremio] = Completer();
      final page = open(_series);
      expect(links(page), isA<DirectLinksPlace>());
      calls
        ..addons = 2
        ..started(ExtensionSystem.stremio);
      await pumpEventQueue();
      expect(
        links(page),
        const DirectLinksCard(
          addons: 2,
          scrapers: 0,
          ask: DirectLinksAsk.episode,
        ),
      );
    });

    test('switched on in Settings it has a place once the page is come back '
        'to', () async {
      final page = open(_film);
      page.cover();
      for (final it in held) {
        it.pause();
      }
      calls.switchOn(scrapers: 1);
      await pumpEventQueue();
      expect(links(page), isNull);
      page.uncover();
      for (final it in held) {
        it.resume();
      }
      await pumpEventQueue();
      expect(links(page), isA<DirectLinksCard>());
    });

    test('an anime says which it is once that is known', () async {
      calls.switchOn(scrapers: 1);
      final page = open(aniListLoaded());
      expect(links(page), isA<DirectLinksPlace>());
      await pumpEventQueue();
      service.loads.single.answer(aniListLoaded());
      await pumpEventQueue();
      expect(links(page), const DirectLinksMissing(AniListNoSources.notLinked));
    });

    for (final (failure, why) in [
      (const TmdbNoKey(), AniListNoSources.needsTmdbKey),
      (const TmdbRefused(), AniListNoSources.tmdbKeyRefused),
      (const TmdbOffline(), AniListNoSources.tmdbUnreachable),
    ]) {
      test('none after $failure, and why', () async {
        calls.switchOn(scrapers: 1);
        final page = open(_film);
        await pumpEventQueue();
        service.loads.single.fail(failure);
        await pumpEventQueue();
        expect(links(page), DirectLinksMissing(why));
      });
    }

    for (final why in AniListNoSources.values) {
      test('an anime asks for a key itself only where one would help: '
          '${why.name}', () async {
        calls.switchOn(scrapers: 1);
        final page = open(aniListLoaded());
        await pumpEventQueue();
        service.loads.single.answer(aniListLoaded(why: why));
        await pumpEventQueue();
        expect(
          links(page),
          DirectLinksMissing(
            why,
            asksForKey: switch (why) {
              AniListNoSources.needsTmdbKey ||
              AniListNoSources.tmdbKeyRefused => true,
              AniListNoSources.notLinked ||
              AniListNoSources.tmdbUnreachable => false,
            },
          ),
        );
      });
    }
  });
}
