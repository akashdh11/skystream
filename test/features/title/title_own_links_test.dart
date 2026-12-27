// A Stremio title that plays by itself (plan 4D, 4D-R9; Task 4D-7), without a
// widget: whether it has a Play; when its own add-on is asked, for what, and how
// long a press waits for it; what becomes of a torrent; and that the page never
// asks twice at once, nor once it is covered or has gone.
import 'dart:async' show StreamController;
import 'dart:math' as math;

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_extensions/sky_extensions.dart'
    show CallPriority, StremioAddon, StremioStream, StremioVideo;
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show safeStartDecisionProvider;
import 'package:skystream/common/extensions/debrid_service.dart'
    show DebridConfig;
import 'package:skystream/common/extensions/searchable_providers.dart';
import 'package:skystream/common/extensions/sources_request.dart';
import 'package:skystream/common/extensions/title_service.dart';
import 'package:skystream/features/title/application/sources_view.dart'
    show SourcesPick;
import 'package:skystream/features/title/application/title_own_links.dart';
import 'package:skystream/features/title/domain/play_plan.dart';

import 'support/page_support.dart';
import 'support/sources_fakes.dart';
import 'support/title_fakes.dart';
import 'support/watch_fakes.dart';

final _film = stremioLoaded();

StremioVideo _video(int? season, int episode) => StremioVideo(
  id: 'tt1:${season ?? 0}:$episode',
  title: 'Part $season.$episode',
  season: season,
  episode: episode,
);

/// Two seasons of two, and a Special.
final _series = stremioLoaded(
  type: 'series',
  id: 'tt1',
  videos: [
    _video(0, 1),
    _video(1, 1),
    _video(1, 2),
    _video(2, 1),
    _video(2, 2),
  ],
);

final _link = stremioStream(cinema, 'https://cdn.test/own.m3u8');
final _other = stremioStream(cinema, 'https://cdn.test/other.m3u8');
final _torrent = stremioTorrent(cinema);

/// A page of [loaded] in the time of [async]. Its own add-on is [own], and with
/// [isNamed] the card that opened it says which add-on listed the title.
final class _Page {
  _Page(
    this.async,
    this.loaded, {
    StremioAddon? own,
    bool isNamed = true,
    bool isStarting = false,
    FakeHistory? history,
    DebridConfig debrid = debridOff,
    SafeStartDecision decision = SafeStartDecision.normal,
  }) : links = FakeOwnLinks(own: own) {
    final StremioOrigin(:meta) = loaded.origin as StremioOrigin;
    if (isStarting) calls.startSlowly(ExtensionSystem.stremio);
    page = openPageOf(
      StremioTitle(
        meta.type,
        meta.id,
        addonRef: isNamed ? 'a-ref' : null,
        name: loaded.item.title,
      ),
      service,
      views,
      history: history,
      more: [
        ...sourcesOverrides(calls, own: links),
        ...debridOverrides(debrid, debridService),
        safeStartDecisionProvider.overrideWithValue(decision),
      ],
    );
  }

  final FakeAsync async;
  final LoadedTitle loaded;
  final FakeOwnLinks links;
  final service = FakeTitleService();
  final debridService = FakeDebridService();
  final calls = FakeSourcesCalls(nuvioActive: false);
  final views = StreamController<SearchableProviders>.broadcast();
  late final HeldPage page;

  /// What was played, by which press: null for no link.
  final played = <(Episode?, SourcesPick?)>[];

  bool isOnTop = true;

  OwnPlay get own => page.container.read(page.key.own);
  TitleOwnLinks get asker => page.container.read(page.key.own.notifier);
  List<FakeOwnAsk> get asks => links.asks;

  /// The calls that run.
  List<FakeOwnAsk> get running => [
    for (final ask in asks)
      if (ask.runs) ask,
  ];

  void settle([Duration time = const Duration(milliseconds: 1)]) =>
      async.elapse(time);

  /// The title comes.
  void land() {
    views.add(viewOf(const []));
    settle();
    service.loads.last.answer(loaded);
    settle();
  }

  void pressPlay() => page.container
      .read(page.key.press.notifier)
      .press(
        (plan) => played.add((plan.episode, null)),
        own: (
          isOnTop: () => isOnTop,
          isSaved: (_) => false,
          play: (plan, pick) => played.add((plan.episode, pick)),
        ),
      );

  void pressEpisode(Episode episode) => asker.press(
    SourcesRequest(title: loaded, episode: episode),
    isOnCard: true,
    isOnTop: () => isOnTop,
    then: (pick) => played.add((episode, pick)),
  );

  bool get waits => page.container.read(page.key.opensPlay);

  /// Answers the call that runs, or fails it with null.
  void answer(List<StremioStream>? links) {
    running.single.answer(links);
    settle();
  }

  void close() {
    page.close();
    page.container.dispose();
    async
      ..elapse(const Duration(minutes: 10))
      ..flushMicrotasks();
  }
}

void _inTime(String what, void Function(FakeAsync async) body) =>
    test(what, () => fakeAsync(body));

Episode _episode(int season, int number) => _series.item.episodes!.firstWhere(
  (it) => it.season == season && it.episode == number,
);

void main() {
  group('Play', () {
    _inTime('stands from the first frame where its own add-on has links, and '
        'for one that listed it alone', (async) {
      for (final (own, isNamed, isThere) in [
        (cinema, true, true),
        (null, true, false),
        // Nobody knows yet who describes it: it doesn't come later either.
        (cinema, false, false),
      ]) {
        final page = _Page(async, _film, own: own, isNamed: isNamed);
        final reason = 'own: ${own?.name}, named: $isNamed';
        expect(page.own.isThere, isThere, reason: reason);
        page.land();
        expect(page.own.isThere, isThere, reason: reason);
        expect(page.own.isGone, isFalse, reason: reason);
        page.close();
      }
    });

    _inTime('is there on a page that is come back to', (async) {
      final page = _Page(async, _film, own: cinema, isNamed: false)..land();
      page.page.cover();
      page.settle();
      page.page.uncover();
      page.settle();
      expect(page.own.isThere, isTrue);
      page.close();
    });

    _inTime('stands while the add-ons start, and goes when the one that listed '
        'the title has no links', (async) {
      for (final own in [cinema, null]) {
        final page = _Page(async, _film, own: own, isStarting: true);
        expect(page.own.isThere, isTrue);
        page.calls.started(ExtensionSystem.stremio);
        page.settle();
        expect(page.own, (
          isThere: own != null,
          isGone: own == null,
          opening: null,
        ));
        page.close();
      }
    });

    _inTime(
      'goes as its add-on is switched off, and with none of it asked for',
      (async) {
        final page = _Page(async, _film, own: cinema)..land();
        expect(page.running, hasLength(1));
        page.links.own = null;
        page.calls.switchOn();
        page.settle();
        expect(page.own.isThere, isFalse);
        expect(page.own.isGone, isTrue);
        expect(page.running, isEmpty);
        page.close();
      },
    );

    _inTime('has the add-on that described the title, once it has loaded', (
      async,
    ) {
      final page = _Page(async, _film, own: cinema);
      expect(page.links.describers, {null});
      page.land();
      expect(page.links.describers, {null, cinema});
      page.close();
    });

    _inTime('is not there after a start without the extensions, and nobody is '
        'asked', (async) {
      final page = _Page(
        async,
        _film,
        own: cinema,
        decision: const SafeStartDecision(
          skipExtensions: true,
          failedStarts: 2,
        ),
      )..land();
      expect(page.own.isThere, isFalse);
      expect(page.asks, isEmpty);
      page.close();
    });
  });

  group('in the background', () {
    _inTime('it asks once for the film, and takes Play away for none', (async) {
      for (final links in [
        [_link],
        const <StremioStream>[],
      ]) {
        final page = _Page(async, _film, own: cinema);
        expect(page.asks, isEmpty, reason: 'before it has loaded');
        page.land();
        final ask = page.asks.single;
        expect(ask.priority, CallPriority.background);
        expect(ask.addon, cinema);
        expect(ask.request.contentId, 'tt0816692');
        expect(ask.request.videoId, isNull);
        page.answer(links);
        expect(page.own.isThere, links.isNotEmpty);
        expect(page.own.isGone, links.isEmpty);
        page.settle(const Duration(minutes: 20));
        expect(page.asks, hasLength(1));
        page.close();
      }
    });

    _inTime(
      'a failure takes nothing away, and is asked again only by a press',
      (async) {
        final page = _Page(async, _film, own: cinema)..land();
        page.answer(null);
        expect(page.own, (isThere: true, isGone: false, opening: null));
        page.settle(const Duration(minutes: 1));
        expect(page.asks, hasLength(1));
        page.pressPlay();
        page.settle();
        expect(page.asks, hasLength(2));
        page.answer(null);
        expect(page.played, [(null, null)]);
        expect(page.own.isThere, isTrue);
        page.settle(const Duration(minutes: 1));
        expect(page.asks, hasLength(2));
        page.close();
      },
    );

    _inTime('nothing for one episode takes Play away for that alone', (async) {
      final history = FakeHistory(row: rowOf(_series.item.url, _episode(1, 1)));
      final page = _Page(async, _series, own: cinema, history: history)..land();
      page.answer(const []);
      expect(page.own.isThere, isFalse);
      expect(page.own.isGone, isTrue);
      expect(page.asker.mayHave(_episode(1, 1)), isFalse);
      expect(page.asker.mayHave(_episode(1, 2)), isTrue);
      page.pressEpisode(_episode(1, 2));
      page.settle();
      expect(page.running.single.request.videoId, 'tt1:1:2');
      page.answer([_link]);
      expect(page.played.single.$2!.picked.stremio, same(_link));
      expect(page.played.single.$2!.isPressed, isFalse, reason: 'Play took it');
      // Play moves on to it, and is there again.
      history.row.say(rowOf(_series.item.url, _episode(1, 2), time: 2000));
      page.settle();
      expect(page.own, (isThere: true, isGone: false, opening: null));
      expect(page.running.single.request.videoId, 'tt1:1:2');
      page.close();
    });

    _inTime('it asks for the episode that Play plays', (async) {
      final page = _Page(
        async,
        _series,
        own: cinema,
        history: FakeHistory(row: rowOf(_series.item.url, _episode(1, 2))),
      )..land();
      expect(page.asks.single.request.videoId, 'tt1:1:2');
      page.close();
    });

    _inTime('it goes on with Play, and never asks twice at once', (async) {
      final history = FakeHistory(row: rowOf(_series.item.url, _episode(1, 1)));
      final page = _Page(async, _series, own: cinema, history: history)..land();
      history.row.say(rowOf(_series.item.url, _episode(1, 2), time: 2000));
      page.settle();
      expect(
        [for (final ask in page.asks) (ask.request.videoId, ask.runs)],
        [('tt1:1:1', false), ('tt1:1:2', true)],
      );
      page.close();
    });

    _inTime('nobody is asked while the page is covered, and what was under way '
        'is asked again on return', (async) {
      final page = _Page(async, _film, own: cinema)..land();
      page.page.cover();
      page.settle();
      expect(page.running, isEmpty);
      page.settle(const Duration(minutes: 1));
      expect(page.asks, hasLength(1));
      page.page.uncover();
      page.settle();
      expect(page.asks, hasLength(2));
      expect(page.running, hasLength(1));
      page.page.close();
      page.settle();
      expect(page.running, isEmpty);
      page.close();
    });

    _inTime('nobody is asked while the links panel has the device', (async) {
      final page = _Page(async, _film, own: cinema)..land();
      page.asker.hold(isHeld: true);
      page.settle();
      expect(page.running, isEmpty);
      page.asker.hold(isHeld: false);
      page.settle();
      expect(page.running, hasLength(1));
      page.close();
    });
  });

  group('a press on Play', () {
    _inTime('plays at once what is here, best first, for 5 minutes', (async) {
      final page = _Page(async, _film, own: cinema)..land();
      page.answer([_link, _other]);
      page.settle(const Duration(minutes: 4, seconds: 59));
      page.pressPlay();
      final (episode, pick) = page.played.single;
      expect(episode, isNull);
      expect(pick!.picked.stremio, same(_link));
      expect(pick.links, hasLength(2));
      expect(page.asks, hasLength(1));
      expect(page.waits, isFalse);

      page.settle(const Duration(seconds: 2));
      page.pressPlay();
      page.settle();
      expect(page.played, hasLength(1));
      expect(page.running.single.priority, CallPriority.sources);
      page.answer([_other]);
      expect(page.played.last.$2!.picked.stremio, same(_other));
      page.close();
    });

    _inTime('before the title is here, or before the links are, waits for both '
        'and asks as a person', (async) {
      for (final isEarly in [true, false]) {
        final page = _Page(async, _film, own: cinema);
        if (isEarly) page.pressPlay();
        page.land();
        if (!isEarly) page.pressPlay();
        page.settle();
        expect(page.waits, isTrue);
        expect(page.running.single.priority, CallPriority.sources);
        expect(page.played, isEmpty);
        page.answer([_link]);
        expect(page.played.single.$2!.picked.stremio, same(_link));
        expect(page.waits, isFalse);
        page.close();
      }
    });

    _inTime('pressed in the moment the background answers it plays that', (
      async,
    ) {
      final page = _Page(async, _film, own: cinema)..land();
      page.asks.single.answer([_link]);
      page.pressPlay();
      page.settle();
      for (final ask in page.running) {
        ask.answer([_other]);
      }
      page.settle();
      expect(page.played, hasLength(1));
      expect(page.running, isEmpty);
      page.close();
    });

    _inTime('with nothing, and after 10 seconds, it plays without a link, and '
        'Play goes only with nothing', (async) {
      for (final isLate in [false, true]) {
        final page = _Page(async, _film, own: cinema)..land();
        page.pressPlay();
        page.settle();
        if (isLate) {
          page.settle(const Duration(milliseconds: 9990));
          expect(page.played, isEmpty);
          page.settle(const Duration(milliseconds: 20));
        } else {
          page.answer(const []);
        }
        expect(page.played, [(null, null)]);
        expect(page.waits, isFalse);
        expect(page.own.isThere, isLate);
        // What took too long isn't asked for again behind the person's back.
        page.settle(const Duration(minutes: 1));
        expect(page.running, isEmpty);
        expect(page.played, hasLength(1));
        page.close();
      }
    });

    _inTime('its time stands still while something it brought up is over the '
        'page', (async) {
      final page = _Page(async, _film, own: cinema)..land();
      page
        ..pressPlay()
        ..isOnTop = false
        ..settle(const Duration(seconds: 40));
      expect(page.played, isEmpty);
      // The site's check has gone, and the add-on is asked once more.
      page
        ..isOnTop = true
        ..settle(const Duration(seconds: 9));
      expect(page.played, isEmpty);
      page.answer([_link]);
      expect(page.played.single.$2, isNotNull);
      page.close();
    });

    _inTime('pressed again it goes on, and plays once', (async) {
      final page = _Page(async, _film, own: cinema)..land();
      page
        ..pressPlay()
        ..settle()
        ..pressPlay()
        ..settle();
      expect(page.asks, hasLength(2));
      page.answer([_link]);
      expect(page.played, hasLength(1));
      page.close();
    });

    _inTime('is dropped as the page is covered, or goes', (async) {
      for (final leaves in <void Function(_Page page)>[
        (page) => page.page.cover(),
        (page) => page.page.close(),
        (page) => page.page.container.read(page.page.key.press.notifier).drop(),
      ]) {
        final page = _Page(async, _film, own: cinema)..land();
        page
          ..pressPlay()
          ..settle();
        final ask = page.running.single;
        leaves(page);
        page.settle();
        expect(ask.runs, isFalse);
        page.settle(const Duration(seconds: 30));
        expect(page.played, isEmpty);
        page.close();
      }
    });
  });

  group('a torrent', () {
    _inTime('goes through debrid where that is set up, itself right after it', (
      async,
    ) {
      for (final (config, link, isDirect) in [
        (debridOn, debridLink, true),
        (debridOn, null, false),
        (debridOff, null, false),
      ]) {
        final page = _Page(async, _film, own: cinema, debrid: config)..land();
        page
          ..answer([_torrent, _link])
          ..pressPlay()
          ..settle();
        if (config == debridOn) {
          expect(page.played, isEmpty);
          expect(page.debridService.asked, hasLength(1));
          expect(page.debridService.asks.single.isEpisode, isFalse);
          page.debridService.answer(link);
          page.settle();
        }
        expect(page.asks, hasLength(1));
        final pick = page.played.single.$2!;
        expect(pick.direct != null, isDirect);
        expect(pick.picked.isTorrent, isTrue);
        expect(pick.links, hasLength(2));
        page.close();
      }
    });

    _inTime('that waits for debrid on a page that is covered opens nothing', (
      async,
    ) {
      final page = _Page(async, _film, own: cinema, debrid: debridOn)..land();
      page
        ..answer([_torrent])
        ..pressPlay()
        ..settle();
      expect(page.debridService.asks.single.scope.isCancelled, isFalse);
      page.page.cover();
      page.settle();
      expect(page.debridService.asks.single.scope.isCancelled, isTrue);
      page.settle(const Duration(seconds: 30));
      expect(page.played, isEmpty);
      page.close();
    });
  });

  group("an episode's press", () {
    _inTime('says which waits, takes the place of the one before, and plays', (
      async,
    ) {
      final page = _Page(async, _series, own: cinema)..land();
      page
        ..pressEpisode(_episode(2, 1))
        ..settle();
      expect(page.own.opening, _episode(2, 1));
      expect(page.running.single.request.videoId, 'tt1:2:1');
      page
        ..pressEpisode(_episode(2, 2))
        ..settle();
      expect(page.own.opening, _episode(2, 2));
      expect(page.running.single.request.videoId, 'tt1:2:2');
      page.answer([_link]);
      expect(page.own.opening, isNull);
      expect(page.played.single.$1, _episode(2, 2));
      expect(page.played.single.$2, isNotNull);
      page.close();
    });

    _inTime('without links leaves Play, which plays another', (async) {
      final page = _Page(async, _series, own: cinema)..land();
      page
        ..answer([_link])
        ..pressEpisode(_episode(2, 1))
        ..settle()
        ..answer(const []);
      expect(page.played, [(_episode(2, 1), null)]);
      expect(page.own, (isThere: true, isGone: false, opening: null));
      page.close();
    });
  });

  group('Search add-ons looks for', () {
    _inTime("Play's episode, and once a season is picked its first", (async) {
      final page = _Page(
        async,
        _series,
        history: FakeHistory(row: rowOf(_series.item.url, _episode(1, 2))),
      );
      expect(page.page.container.read(page.page.key.addonSearch), isNull);
      page.land();
      final sub = page.page.container.listen(
        page.page.key.addonSearch,
        (_, _) {},
      );
      expect(sub.read(), (episode: _episode(1, 2), season: 1));
      page.page.seasons.selectSeason(2);
      page.settle();
      expect(sub.read(), (episode: _episode(2, 1), season: 2));
      page.page.seasons.selectSeason(1);
      page.settle();
      expect(sub.read(), (episode: _episode(1, 1), season: 1));
      page.close();
    });

    _inTime('the film, and the first of a series without seasons', (async) {
      final film = _Page(async, _film)..land();
      final sub = film.page.container.listen(
        film.page.key.addonSearch,
        (_, _) {},
      );
      expect(sub.read(), (episode: null, season: null));
      film.close();
      final plain = stremioLoaded(
        type: 'series',
        id: 'tt1',
        videos: [_video(null, 1), _video(null, 2)],
      );
      final page = _Page(async, plain)..land();
      final its = page.page.container.listen(
        page.page.key.addonSearch,
        (_, _) {},
      );
      expect(its.read()!.season, 1);
      expect(its.read()!.episode!.episode, 1);
      page.close();
    });
  });

  test(
    'whatever happens on a page, its add-on is never asked twice at once, and '
    'never once the page is covered or has gone',
    () {
      for (var seed = 0; seed < 40; seed++) {
        fakeAsync((async) {
          final random = math.Random(seed);
          final history = FakeHistory(
            row: rowOf(_series.item.url, _episode(1, 1)),
          );
          final page = _Page(async, _series, own: cinema, history: history);
          var isCovered = false;
          var time = 2000;
          if (random.nextBool()) page.pressPlay();
          page.land();
          for (var step = 0; step < 20; step++) {
            switch (random.nextInt(8)) {
              case 0 when !isCovered:
                page.pressPlay();
              case 1 when !isCovered:
                page.pressEpisode(
                  _episode(1 + random.nextInt(2), 1 + random.nextInt(2)),
                );
              case 2:
                isCovered ? page.page.uncover() : page.page.cover();
                isCovered = !isCovered;
              case 3:
                history.row.say(
                  rowOf(
                    _series.item.url,
                    _episode(1 + random.nextInt(2), 1 + random.nextInt(2)),
                    time: time += 1000,
                  ),
                );
              case 4:
                for (final ask in page.running) {
                  ask.answer(random.nextInt(4) == 0 ? const [] : [_link]);
                }
              case 5:
                page.settle(Duration(seconds: random.nextInt(12)));
              case 6:
                page.calls.switchOn(addons: 1);
              default:
                page.asker.hold(isHeld: random.nextBool());
            }
            page.settle();
            expect(
              page.running.length,
              lessThanOrEqualTo(isCovered ? 0 : 1),
              reason: 'seed $seed, step $step',
            );
          }
          final played = page.played.length;
          page.page.close();
          page.settle(const Duration(minutes: 1));
          expect(page.running, isEmpty, reason: 'seed $seed');
          expect(page.played, hasLength(played), reason: 'seed $seed');
          page.close();
        });
      }
    },
  );

  test('a plan of nothing has no Play and asks nobody', () {
    fakeAsync((async) {
      final page = _Page(
        async,
        stremioLoaded(type: 'series', id: 'tt1'),
        own: cinema,
      )..land();
      expect(page.page.plan, isA<PlayNothing>());
      expect(page.asks, isEmpty);
      expect(page.page.container.read(page.page.key.first), (
        hasPlay: false,
        canPlay: true,
        hasFind: true,
      ));
      page.close();
    });
  });
}
