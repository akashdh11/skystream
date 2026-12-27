// What a title's page knows of its downloads (plan 4E, Task 4E-6): how each
// state looks, by which id an episode finds its own, whose page has a control,
// and when they are listened to. How it looks and is pressed is
// download_control_test.dart's.
import 'dart:async' show Completer;

import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderSubscription;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart' show TmdbOffline;
import 'package:skystream/common/browse/browse_item.dart';
import 'package:skystream/common/browse/title_seeds.dart';
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show safeStartDecisionProvider;
import 'package:skystream/common/downloads/download_shown.dart';
import 'package:skystream/common/downloads/title_downloads.dart';
import 'package:skystream/common/extensions/title_service.dart'
    show LoadedTitle;
import 'package:skystream/features/title/application/title_download.dart';
import 'package:skystream/features/title/application/title_play.dart'
    show playedItemOf;
import 'package:skystream/features/title/application/title_view_state.dart'
    show TitleLoaded, TitleLoading;

import 'support/download_support.dart';
import 'support/page_support.dart';
import 'support/page_view_support.dart' show seedOf;
import 'support/sources_fakes.dart';
import 'support/title_fakes.dart';

LoadedTitle _series(List<Episode> episodes) =>
    skyLoaded(type: MultimediaContentType.series, episodes: episodes);

/// Episode [number] of a season without a number of its own to say so, or with
/// one.
Episode _episode(
  int number, {
  String? name,
  DubStatus kind = DubStatus.none,
  String? url,
}) => Episode(
  name: name ?? 'The Descent $number',
  url: url ?? 'https://site.test/$number/${kind.name}',
  season: 1,
  episode: number,
  dubStatus: kind,
);

/// A page and what it holds of its downloads.
final class _Page {
  _Page(this.held) {
    _saves = held.container.listen(held.key.saves, (_, _) {});
    _own = held.container.listen(held.key.ownSave, (_, _) {});
  }

  final HeldPage held;
  late final ProviderSubscription<TitleSavesState?> _saves;
  late final ProviderSubscription<OwnSave?> _own;

  TitleSavesState? get saves => held.container.read(held.key.saves);
  OwnSave? get own => held.container.read(held.key.ownSave);

  void cover() {
    held.cover();
    _saves.pause();
    _own.pause();
  }

  void uncover() {
    held.uncover();
    _saves.resume();
    _own.resume();
  }

  void close() {
    _saves.close();
    _own.close();
    held.close();
  }
}

/// The page of [loaded] over [downloads], landed.
Future<_Page> _open(
  LoadedTitle loaded,
  TitleDownloads? Function() downloads,
) async {
  final (:target, :view) = targetOf(loaded);
  final service = FakeTitleService();
  final views = viewStream();
  final page = _Page(
    openPageOf(
      target,
      service,
      views,
      more: [
        titleDownloadsProvider.overrideWith((_) => downloads()),
        safeStartDecisionProvider.overrideWithValue(SafeStartDecision.normal),
      ],
    ),
  );
  await give(views, view);
  service.loads.single.answer(loaded);
  await pumpEventQueue();
  return page;
}

void main() {
  test('each phase has its look, and a busy site is waited for', () {
    expect(DownloadLook.of(null), DownloadLook.none);
    for (final phase in DownloadPhase.values) {
      final state = DownloadState(
        phase: phase,
        problem: phase == DownloadPhase.failed || phase == DownloadPhase.waiting
            ? DownloadProblem.siteBusy
            : null,
      );
      expect(DownloadLook.of(state).name, phase.name);
    }
  });

  test('the percent is never more than is true', () {
    int? percentOf({
      double? progress,
      int? received,
      int? total,
      DownloadPhase phase = DownloadPhase.running,
    }) => DownloadShown.of(
      DownloadState(
        phase: phase,
        progress: progress,
        receivedBytes: received,
        totalBytes: total,
        problem: phase == DownloadPhase.failed ? DownloadProblem.other : null,
      ),
    ).percent;

    expect(percentOf(), isNull);
    expect(percentOf(progress: 0), 0);
    for (var percent = 0; percent <= 100; percent++) {
      expect(percentOf(progress: percent / 100), percent);
    }
    expect(percentOf(progress: .9999), 99);
    // The bytes say it as Library does, whatever the progress is.
    expect(percentOf(received: 999, total: 1000, progress: 1), 99);
    expect(percentOf(received: 5, total: 0), isNull);
    expect(percentOf(received: 1200, total: 1000), 100);
    // What has arrived says nothing in these.
    for (final phase in [
      DownloadPhase.starting,
      DownloadPhase.failed,
      DownloadPhase.done,
    ]) {
      expect(percentOf(progress: .4, phase: phase), isNull);
    }
    expect(percentOf(progress: .4, phase: DownloadPhase.paused), 40);
  });

  test('two states that show the same are the same', () {
    const phase = DownloadPhase.running;
    final one = DownloadShown.of(
      const DownloadState(phase: phase, progress: .372, bytesPerSecond: 1),
    );
    final other = DownloadShown.of(
      const DownloadState(phase: phase, progress: .378, bytesPerSecond: 9),
    );
    expect(one, other);
    expect(one.hashCode, other.hashCode);
    expect(one, isNot(DownloadShown.of(runningAt(.38))));
  });

  group('an episode finds its own', () {
    test('by the title as the player and Library know it', () async {
      final downloads = HeardDownloads();
      final loaded = _series([_episode(1), _episode(2)]);
      final [first, second] = loaded.item.episodes!;
      downloads.put(loaded, second, savedOne);
      final page = await _open(loaded, () => downloads);
      expect(downloads.asked.single, playedItemOf(loaded));
      expect(page.saves!.item, playedItemOf(loaded));
      expect(page.saves!.stateOf(first), isNull);
      expect(page.saves!.stateOf(second), savedOne);
      expect(
        page.saves!.shownOf(first, isOut: true),
        const DownloadShown(DownloadLook.none),
      );
      // To come: nothing to download, but one that is there is shown.
      expect(page.saves!.shownOf(first, isOut: false), isNull);
      expect(
        page.saves!.shownOf(second, isOut: false),
        const DownloadShown(DownloadLook.done),
      );
      page.close();
    });

    test('the Sub and the Dub of one number are two', () async {
      final downloads = HeardDownloads();
      final loaded = _series([
        _episode(1, kind: DubStatus.subbed),
        _episode(1, kind: DubStatus.dubbed),
      ]);
      final [sub, dub] = loaded.item.episodes!;
      downloads.put(loaded, dub, savedOne);
      final page = await _open(loaded, () => downloads);
      expect(page.saves!.stateOf(sub), isNull);
      expect(page.saves!.stateOf(dub), savedOne);
      page.close();
    });

    test('episodes without a number, too', () async {
      final downloads = HeardDownloads();
      final loaded = _series([
        for (final name in ['Prologue', 'Epilogue'])
          _episode(0, name: name, url: 'https://site.test/$name'),
      ]);
      final [prologue, epilogue] = loaded.item.episodes!;
      downloads.put(loaded, epilogue, runningAt(.5));
      final page = await _open(loaded, () => downloads);
      expect(page.saves!.stateOf(prologue), isNull);
      expect(page.saves!.stateOf(epilogue), runningAt(.5));
      page.close();
    });

    // An episode's id gets its name too once the list has a row for each
    // language, and the contract gives a file by the ids of the list as it is
    // now. So the page asks with the list it shows.
    test('in a list that has a second language since', () async {
      final hindi = _episode(1, name: 'The Descent (Hindi)');
      final before = _series([hindi, _episode(2)]);
      final now = _series([
        hindi,
        _episode(1, name: 'The Descent (Tamil)', url: 'https://site.test/ta'),
        _episode(2),
      ]);
      expect(
        DownloadId.of(playedItemOf(now), hindi),
        isNot(DownloadId.of(playedItemOf(before), hindi)),
        reason: 'the test needs it',
      );
      final downloads = HeardDownloads()..put(now, hindi, savedOne);
      final page = await _open(now, () => downloads);
      final [hindiNow, tamilNow, _] = now.item.episodes!;
      expect(downloads.asked.single.episodes, hasLength(3));
      expect(page.saves!.stateOf(hindiNow), savedOne);
      expect(page.saves!.stateOf(tamilNow), isNull);
      page.close();
    });
  });

  test('nothing is known and nothing is listened to without downloads, on a '
      'live channel, and before a title is out', () async {
    final series = _series([_episode(1)]);
    final without = await _open(series, () => null);
    expect((without.saves, without.own), (null, null));
    without.close();

    final downloads = HeardDownloads();
    final film = skyLoaded(episodes: [_episode(1)]);
    for (final loaded in [
      skyLoaded(
        type: MultimediaContentType.livestream,
        episodes: [_episode(1)],
      ),
      LoadedTitle(series.item.copyWith(comingSoon: true), series.origin),
      LoadedTitle(film.item.copyWith(comingSoon: true), film.origin),
    ]) {
      final page = await _open(loaded, () => downloads);
      expect((page.saves, page.own), (null, null));
      page.close();
    }
    expect(downloads.asked, isEmpty);
  });

  test('a page that is covered listens to nothing, and has the latest as it '
      'is back', () async {
    final downloads = HeardDownloads();
    final loaded = _series([_episode(1)]);
    final first = loaded.item.episodes!.first;
    downloads.put(loaded, first, runningAt(.1));
    final page = await _open(loaded, () => downloads);
    expect(downloads.listening, 1);

    page.cover();
    await pumpEventQueue();
    expect(downloads.listening, 0);
    for (var step = 2; step < 9; step++) {
      downloads.put(loaded, first, runningAt(step / 10));
      await pumpEventQueue();
    }
    // What was known stays: nothing flickers as it comes back.
    expect(page.saves!.stateOf(first), runningAt(.1));

    page.uncover();
    await pumpEventQueue();
    expect(downloads.listening, 1);
    expect(page.saves!.stateOf(first), runningAt(.8));

    page.close();
    await pumpEventQueue();
    expect(downloads.listening, 0);
  });

  test(
    'downloads that come while a page is open are for the next one',
    () async {
      TitleDownloads? bound;
      final downloads = HeardDownloads();
      final loaded = _series([_episode(1)]);
      final page = await _open(loaded, () => bound);
      bound = downloads;
      page.held.container.invalidate(titleDownloadsProvider);
      await pumpEventQueue();
      expect(page.saves, isNull);
      expect(downloads.asked, isEmpty);
      // The same title on another route is another page.
      final next = await _open(loaded, () => bound);
      expect(next.saves!.isKnown, isTrue);
      page.close();
      next.close();
    },
  );

  test(
    'a title of TMDB offers one while somebody is on who finds its links, and '
    'shows what is there without',
    () async {
      final downloads = HeardDownloads();
      final loaded = tmdbSeries();
      final episodes = tmdbEpisodesAt(1001, 1, 3);
      final calls = FakeSourcesCalls(nuvioActive: false);
      final held = await openTmdb(
        FakeTitleService(),
        loaded,
        firstSeason: episodes,
        more: [
          titleDownloadsProvider.overrideWithValue(downloads),
          safeStartDecisionProvider.overrideWithValue(SafeStartDecision.normal),
          ...sourcesOverrides(calls),
        ],
      );
      final page = _Page(held);
      await pumpEventQueue();
      expect(page.saves!.offersNew, isFalse);
      expect(page.saves!.shownOf(episodes[1], isOut: true), isNull);
      downloads.put(loaded, episodes[1], runningAt(.4));
      await pumpEventQueue();
      expect(
        page.saves!.shownOf(episodes[1], isOut: true),
        const DownloadShown(DownloadLook.running, percent: 40),
      );
      expect(page.saves!.shownOf(episodes[0], isOut: true), isNull);
      expect(page.own, isNull);

      calls.switchOn(addons: 1);
      await pumpEventQueue();
      expect(page.saves!.offersNew, isTrue);
      expect(
        page.saves!.shownOf(episodes[0], isOut: true),
        const DownloadShown(DownloadLook.none),
      );
      // It is out next week, and nobody has it.
      expect(page.saves!.shownOf(episodes[0], isOut: false), isNull);
      // What is known of the downloads stays, and nobody is asked again.
      expect(page.saves!.shownOf(episodes[1], isOut: true)!.percent, 40);
      expect(downloads.asked, hasLength(1));
      calls.switchOn();
      await pumpEventQueue();
      expect(page.saves!.shownOf(episodes[0], isOut: true), isNull);
      expect(page.saves!.shownOf(episodes[1], isOut: true)!.percent, 40);
      page.close();
    },
  );

  test('a title that AniList alone knows offers none', () async {
    final loaded = aniListLoaded();
    final (:target, :view) = targetOf(loaded);
    final service = FakeTitleService();
    final views = viewStream();
    final held = openPageOf(
      target,
      service,
      views,
      more: [
        titleDownloadsProvider.overrideWithValue(HeardDownloads()),
        ...sourcesOverrides(FakeSourcesCalls()),
      ],
    );
    await give(views, view);
    service.loads.single.answer(loaded);
    await pumpEventQueue();
    expect(_Page(held).saves!.offersNew, isFalse);
    held.close();
  });

  group("the title's own", () {
    test("is the film's, or that of a title of one episode", () async {
      for (final loaded in [
        skyLoaded(episodes: [_episode(1)]),
        _series([_episode(1)]),
      ]) {
        final downloads = HeardDownloads();
        final entry = loaded.item.episodes!.single;
        final page = await _open(loaded, () => downloads);
        expect(page.own, (
          entry: entry,
          shown: const DownloadShown(DownloadLook.none),
        ));
        downloads.put(loaded, entry, runningAt(.4));
        await pumpEventQueue();
        expect(page.own, (
          entry: entry,
          shown: const DownloadShown(DownloadLook.running, percent: 40),
        ));
        page.close();
      }
    });

    test('is of the copy that Play opens, else of the one that has a '
        'download', () async {
      final downloads = HeardDownloads();
      final loaded = skyLoaded(
        episodes: [
          for (final name in ['Glass Harbor 720p', 'Glass Harbor 1080p'])
            _episode(0, name: name, url: 'https://site.test/$name'),
        ],
      );
      final [low, high] = loaded.item.episodes!;
      final page = await _open(loaded, () => downloads);
      expect(page.own, (
        entry: low,
        shown: const DownloadShown(DownloadLook.none),
      ));
      downloads.put(loaded, high, savedOne);
      await pumpEventQueue();
      expect(page.own, (
        entry: high,
        shown: const DownloadShown(DownloadLook.done),
      ));
      downloads.put(loaded, low, runningAt(.4));
      await pumpEventQueue();
      expect(page.own!.entry, low);
      page.close();
    });

    test('has its room before the title has landed, where its card said that '
        'it is a film', () async {
      final film = skyLoaded(episodes: [_episode(1)]);
      final target = targetOf(film).target;
      for (final (type, downloads, expected) in [
        (
          MultimediaContentType.movie,
          HeardDownloads(),
          (entry: null, shown: null),
        ),
        (MultimediaContentType.series, HeardDownloads(), null),
        (null, HeardDownloads(), null),
        (MultimediaContentType.movie, null, null),
      ]) {
        final page = _Page(
          openPageOf(
            target,
            FakeTitleService(),
            viewStream(),
            seed: TitleSeed(
              BrowseItem(title: 'Glass Harbor', target: target, type: type),
            ),
            more: [titleDownloadsProvider.overrideWithValue(downloads)],
          ),
        );
        await pumpEventQueue();
        expect(page.own, expected, reason: '$type');
        page.close();
      }
    });

    test(
      'of a film of TMDB or AniList has its room as soon while somebody is on '
      'who finds links',
      () async {
        for (final target in const <TitleTarget>[
          TmdbTitle(TmdbKind.movie, 603),
          AniListTitle(3),
        ]) {
          for (final isOn in [true, false]) {
            final page = _Page(
              openPageOf(
                target,
                FakeTitleService(),
                viewStream(),
                seed: TitleSeed(
                  BrowseItem(
                    title: 'Glass Harbor',
                    target: target,
                    type: MultimediaContentType.movie,
                  ),
                ),
                more: [
                  titleDownloadsProvider.overrideWithValue(HeardDownloads()),
                  safeStartDecisionProvider.overrideWithValue(
                    SafeStartDecision.normal,
                  ),
                  ...sourcesOverrides(
                    FakeSourcesCalls(nuvioActive: isOn, hasTmdbKey: true),
                  ),
                ],
              ),
            );
            await pumpEventQueue();
            expect(
              page.own,
              isOn ? (entry: null, shown: null) : null,
              reason: '$target, $isOn',
            );
            page.close();
          }
        }
      },
    );

    test('of a film of TMDB that is saved already has its room as soon, with '
        'nobody on', () async {
      final loaded = tmdbLoaded();
      final page = _Page(
        openPageOf(
          targetOf(loaded).target,
          FakeTitleService(),
          viewStream(),
          seed: seedOf(loaded, type: MultimediaContentType.movie),
          more: [
            titleDownloadsProvider.overrideWithValue(
              HeardDownloads()..put(loaded, null, savedOne),
            ),
            safeStartDecisionProvider.overrideWithValue(
              SafeStartDecision.normal,
            ),
            ...sourcesOverrides(FakeSourcesCalls(nuvioActive: false)),
          ],
        ),
      );
      await pumpEventQueue();
      expect(page.held.load, isA<TitleLoading>());
      expect(page.own, (entry: null, shown: null));
      page.close();
    });

    group('and keeps it', () {
      /// The page of [target], a film's by its card unless it has none, with
      /// somebody on, and its load begun.
      Future<(_Page, FakeTitleService)> open(
        TitleTarget target, {
        bool hasKey = true,
        bool hasCard = true,
      }) async {
        final service = FakeTitleService();
        final views = viewStream();
        final page = _Page(
          openPageOf(
            target,
            service,
            views,
            seed: hasCard
                ? TitleSeed(
                    BrowseItem(
                      title: 'Glass Harbor',
                      target: target,
                      type: MultimediaContentType.movie,
                    ),
                  )
                : null,
            more: [
              titleDownloadsProvider.overrideWithValue(HeardDownloads()),
              safeStartDecisionProvider.overrideWithValue(
                SafeStartDecision.normal,
              ),
              ...sourcesOverrides(FakeSourcesCalls(hasTmdbKey: hasKey)),
            ],
          ),
        );
        await give(views, viewOf(const []));
        return (page, service);
      }

      test("when AniList's own film lands, which nobody has links for; without "
          'a TMDB key it never had one, nor without a card that says that it is '
          'a film', () async {
        final loaded = aniListLoaded();
        final film = LoadedTitle(
          loaded.item.copyWith(contentType: MultimediaContentType.movie),
          loaded.origin,
        );
        for (final (hasKey, hasCard) in [
          (true, true),
          (false, true),
          (true, false),
        ]) {
          final (page, service) = await open(
            const AniListTitle(3),
            hasKey: hasKey,
            hasCard: hasCard,
          );
          final room = hasKey && hasCard ? (entry: null, shown: null) : null;
          expect(page.own, room);
          service.loads.single.answer(film);
          await pumpEventQueue();
          expect(page.held.load, isA<TitleLoaded>());
          expect(page.own, room);
          page.close();
        }
      });

      test('when a film of TMDB or AniList does not come', () async {
        for (final target in const <TitleTarget>[
          TmdbTitle(TmdbKind.movie, 603),
          AniListTitle(3),
        ]) {
          final (page, service) = await open(target);
          service.loads.single.fail(const TmdbOffline());
          await pumpEventQueue();
          expect(page.held.load, isNot(isA<TitleLoading>()));
          expect(page.own, (entry: null, shown: null), reason: '$target');
          page.close();
        }
      });

      test('when one that is saved has landed, and the downloads take a while '
          'to say so again', () async {
        final loaded = tmdbLoaded();
        final downloads = HeardDownloads()..put(loaded, null, savedOne);
        final service = FakeTitleService();
        final views = viewStream();
        final page = _Page(
          openPageOf(
            targetOf(loaded).target,
            service,
            views,
            seed: seedOf(loaded, type: MultimediaContentType.movie),
            more: [
              titleDownloadsProvider.overrideWithValue(downloads),
              safeStartDecisionProvider.overrideWithValue(
                SafeStartDecision.normal,
              ),
              ...sourcesOverrides(FakeSourcesCalls(nuvioActive: false)),
            ],
          ),
        );
        await give(views, viewOf(const []));
        final told = Completer<void>();
        downloads.answers = told.future;
        service.loads.single.answer(loaded);
        await pumpEventQueue();
        expect(page.saves?.isKnown, isFalse);
        expect(page.own, (entry: null, shown: null));
        told.complete();
        await pumpEventQueue();
        expect(page.own?.shown?.look, DownloadLook.done);
        page.close();
      });
    });

    test('of a film of TMDB is there while it has a download', () async {
      final downloads = HeardDownloads();
      final loaded = tmdbLoaded();
      final held = await openTmdb(
        FakeTitleService(),
        loaded,
        more: [
          titleDownloadsProvider.overrideWithValue(downloads),
          safeStartDecisionProvider.overrideWithValue(SafeStartDecision.normal),
          ...sourcesOverrides(FakeSourcesCalls(nuvioActive: false)),
        ],
      );
      final page = _Page(held);
      await pumpEventQueue();
      expect(page.own, isNull);
      downloads.put(loaded, null, runningAt(.4));
      await pumpEventQueue();
      expect(page.own, (
        entry: null,
        shown: const DownloadShown(DownloadLook.running, percent: 40),
      ));
      downloads.put(loaded, null, null);
      await pumpEventQueue();
      expect(page.own, isNull);
      page.close();
    });
  });
}
