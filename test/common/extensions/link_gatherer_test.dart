// Phase 4 (4A-5; 4A-R3, 4A-R5): the links to one title, gathered from every
// add-on and scraper, with what became of each: the whole list, its members,
// its counter, the ids that were tried, and a list that keeps its links'
// numbers while it changes.
import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart' show ExtensionIds;
import 'package:sky_extensions/sky_extensions.dart';
import 'package:skystream/common/extensions/failure_reason.dart';
import 'package:skystream/common/extensions/link_gatherer.dart';
import 'package:skystream/common/sources/source_link.dart';

import '../../features/title/support/sources_fakes.dart';

/// A film that both systems have an id of.
const _stremioFilm = StremioStreamRequest(type: 'movie', contentId: 'tt1');
const _nuvioFilm = NuvioStreamRequest(tmdbId: '5', mediaType: 'movie');

/// A gather of the film over [calls], its scope, and how often it told of a
/// change.
final class _Gather {
  _Gather({
    FakeSourcesCalls? calls,
    StremioStreamRequest? stremio = _stremioFilm,
    NuvioStreamRequest? nuvio = _nuvioFilm,
    CallPriority priority = CallPriority.sources,
    bool again = false,
  }) : calls = calls ?? FakeSourcesCalls() {
    gatherer = LinkGatherer(
      calls: this.calls,
      stremio: stremio,
      nuvio: nuvio,
      scope: scope,
      onChange: () => told++,
      priority: priority,
      again: again,
    );
  }

  final FakeSourcesCalls calls;
  final scope = CallScope();
  late final LinkGatherer gatherer;
  int told = 0;

  FakeStremioCall get stremio => calls.stremioCalls.last;
  FakeNuvioCall get nuvio => calls.nuvioCalls.last;

  /// The list, once every event sent has been heard.
  Future<GatheredLinks> get list async {
    await pumpEventQueue();
    return gatherer.snapshot;
  }
}

/// A Stremio fan-out's event.
StremioStreamsProgress _addons(
  List<StremioAddonStatus> statuses, [
  List<StremioStream> streams = const [],
]) => StremioStreamsProgress(
  statuses: statuses,
  streams: streams,
  ids: const ['tt1'],
  isLoading: true,
);

/// A Nuvio fan-out's event.
NuvioStreamsProgress _scrapers(
  List<NuvioScraperStatus> statuses, [
  List<NuvioStream> streams = const [],
]) =>
    NuvioStreamsProgress(statuses: statuses, streams: streams, isLoading: true);

const _pending = StremioQueryOutcome.pending;
const _links = StremioQueryOutcome.links;
const _empty = StremioQueryOutcome.empty;
const _failed = StremioQueryOutcome.failed;

/// A direct link of [addon] at [url] that says [text].
StremioStream _link(StremioAddon addon, String url, [String text = 'Film']) =>
    StremioStream(
      addon: addon.id,
      addonName: addon.name,
      url: url,
      title: text,
    );

/// Each link's address with its number.
Map<String, int> _numbers(GatheredLinks list) => {
  for (final link in list.links) link.address: link.id,
};

/// Each finder's line: its name, where it stands, its links and its problem.
List<String> _lines(GatheredLinks list) => [
  for (final finder in list.finders)
    [
      finder.name,
      finder.state.name,
      '${finder.linkCount}',
      ?finder.problem?.kind.name,
      ?finder.problem?.status,
      ?finder.problem?.host,
    ].join(' '),
];

/// Every order of [items].
Iterable<List<T>> _ordersOf<T>(List<T> items) sync* {
  if (items.isEmpty) yield const [];
  for (final (i, first) in items.indexed) {
    for (final rest in _ordersOf([...items]..removeAt(i))) {
      yield [first, ...rest];
    }
  }
}

void main() {
  group('what is asked', () {
    test('both systems at once, under a scope of the list\'s own, with the '
        'answers kept', () async {
      final g = _Gather();
      expect(g.stremio.request, same(_stremioFilm));
      expect(g.nuvio.request, same(_nuvioFilm));
      expect(g.calls.scopes, everyElement(isNot(same(g.scope))));
      expect((g.stremio.only, g.stremio.again), (null, false));
      expect((g.nuvio.only, g.nuvio.again), (null, false));
      final list = g.gatherer.snapshot;
      expect(list.isGathering, isTrue);
      expect(list.finders, isEmpty);
      expect(list.links, isEmpty);
      expect(list.gaps, isEmpty);
    });

    test('at the priority of sources, or at the one that is given, which a '
        'retry and a refresh keep', () async {
      final panel = _Gather();
      expect(panel.stremio.priority, CallPriority.sources);
      expect(panel.nuvio.priority, CallPriority.sources);

      final g = _Gather(priority: CallPriority.background);
      g.stremio.send(_addons([stremioStatus(addonA, _failed)]));
      g.nuvio.send(
        _scrapers([nuvioStatus(scraperOne, NuvioRunOutcome.failed)]),
      );
      await g.list;
      g.gatherer
        ..retry()
        ..refresh();
      expect(g.calls.stremioCalls.map((call) => call.again), [
        false,
        true,
        true,
      ]);
      expect(g.calls.nuvioCalls, hasLength(3));
      expect([
        for (final call in g.calls.stremioCalls) call.priority,
        for (final call in g.calls.nuvioCalls) call.priority,
      ], everyElement(CallPriority.background));
    });

    test('past every kept answer from the first, when that is asked', () {
      final g = _Gather(again: true);
      expect((g.stremio.only, g.stremio.again), (null, true));
      expect((g.nuvio.only, g.nuvio.again), (null, true));
    });
  });

  group('each one that was asked', () {
    test('has a line: what it gave, or what kept it from giving, with the '
        'site and the number', () async {
      final slow = stremioAddon('https://slow.test/manifest.json', 'Slow');
      final g = _Gather();
      g.stremio.send(
        _addons(
          [
            stremioStatus(addonA, _links),
            stremioStatus(
              addonB,
              _failed,
              failure: ExtensionHttpFailed(addonB.id, 503, 'b.test'),
            ),
            stremioStatus(cinema, StremioQueryOutcome.unsupported),
            stremioStatus(slow, _pending),
          ],
          [
            _link(addonA, 'https://a.test/1'),
            _link(addonA, 'https://a.test/2'),
          ],
        ),
      );
      g.nuvio.send(
        _scrapers([
          nuvioStatus(scraperOne, NuvioRunOutcome.running),
          nuvioStatus(
            scraperTwo,
            NuvioRunOutcome.failed,
            failure: ExtensionBlocked(scraperTwo, 'two.test'),
          ),
        ]),
      );
      final list = await g.list;
      expect(_lines(list), [
        'Addon A answered 2',
        'Addon B failed 0 siteError 503 b.test',
        'Cinema answered 0 notHandled',
        'Slow waiting 0',
        'Scraper One waiting 0',
        'Scraper Two failed 0 blocked two.test',
      ]);
      expect(list.finders.map((finder) => finder.system), [
        for (var i = 0; i < 4; i++) ExtensionSystem.stremio,
        for (var i = 0; i < 2; i++) ExtensionSystem.nuvio,
      ]);
      expect((list.answered, list.asked, list.isGathering), (4, 6, true));
      expect(list.gaps, isEmpty);
    });

    test('that takes no title of this kind is over and has not failed: it has '
        'no Retry, and a retry of the failed ones leaves it out', () async {
      final g = _Gather(nuvio: null);
      g.stremio.send(
        _addons([
          stremioStatus(addonA, StremioQueryOutcome.unsupported),
          stremioStatus(
            addonB,
            _failed,
            failure: ExtensionTimedOut(addonB.id, const Duration(seconds: 55)),
          ),
        ]),
      );
      final [notHandled, failed] = (await g.list).finders;
      expect(notHandled.problem, ExtensionProblem.notHandled);
      expect(notHandled.state, LinkFinderState.answered);
      expect((notHandled.canRetry, failed.canRetry), (false, true));

      g.gatherer.retry();
      expect(g.stremio.only, {addonB.id});
    });

    test('is told by name with the ids that were tried, Stremio\'s and '
        'Nuvio\'s, each once', () async {
      final film = _Gather();
      film.stremio.send(
        StremioStreamsProgress(
          statuses: [stremioStatus(addonA, _pending)],
          ids: const ['tt1', 'tmdb:5'],
        ),
      );
      film.nuvio.send(
        _scrapers([nuvioStatus(scraperOne, NuvioRunOutcome.pending)]),
      );
      expect((await film.list).ids, ['tt1', 'tmdb:5']);
      // They stand, though a later event names none.
      film.stremio.send(
        StremioStreamsProgress(statuses: [stremioStatus(addonA, _empty)]),
      );
      expect((await film.list).ids, ['tt1', 'tmdb:5']);

      for (final (id, said) in [
        ('5', 'tmdb:5:1:2'),
        ('tmdb:5', 'tmdb:5:1:2'),
        ('tt5', 'tt5:1:2'),
      ]) {
        final episode = _Gather(
          stremio: null,
          nuvio: NuvioStreamRequest(
            tmdbId: id,
            mediaType: 'tv',
            season: 1,
            episode: 2,
          ),
        );
        episode.nuvio.send(
          _scrapers([nuvioStatus(scraperOne, NuvioRunOutcome.pending)]),
        );
        expect((await episode.list).ids, [said]);
      }
    });
  });

  group('a system that asked nobody says why', () {
    test('the title has no id for it', () {
      final g = _Gather(stremio: null, nuvio: null);
      expect(g.gatherer.snapshot.gaps, {
        ExtensionSystem.stremio: LinkGap.noId,
        ExtensionSystem.nuvio: LinkGap.noId,
      });
      expect(g.gatherer.snapshot.isGathering, isFalse);
      expect(g.calls.stremioCalls, isEmpty);
      expect(g.calls.nuvioCalls, isEmpty);
    });

    test('nobody of it is switched on', () async {
      final g = _Gather(calls: FakeSourcesCalls(nuvioActive: false));
      expect(g.calls.nuvioCalls, isEmpty);
      g.stremio.send(
        const StremioStreamsProgress(gap: StremioStreamsGap.noStreamAddons),
      );
      final list = await g.list;
      expect(list.gaps, {
        ExtensionSystem.stremio: LinkGap.noneOn,
        ExtensionSystem.nuvio: LinkGap.noneOn,
      });
      expect(list.isGathering, isFalse);
    });

    test('no scraper has links for the kind, or no id was found by the '
        'title\'s name', () async {
      final g = _Gather();
      g.stremio
        ..send(_addons([stremioStatus(addonA, _pending)]))
        ..send(
          StremioStreamsProgress(
            statuses: [stremioStatus(addonA, _pending)],
            gap: StremioStreamsGap.noIdCandidates,
          ),
        );
      g.nuvio.send(const NuvioStreamsProgress());
      await Future.wait([g.stremio.close(), g.nuvio.close()]);
      final list = await g.list;
      expect(list.gaps, {
        ExtensionSystem.stremio: LinkGap.noId,
        ExtensionSystem.nuvio: LinkGap.notHandled,
      });
      expect(list.finders, isEmpty);
      expect(list.isGathering, isFalse);
    });

    test('it stopped before it named anyone, whether it closed, failed or '
        'could not start; a retry asks all of it again', () async {
      final g = _Gather(calls: _ThrowingCalls());
      expect(g.told, 0, reason: 'its list is read, not told of');
      await g.stremio.close();
      final list = await g.list;
      expect(list.gaps, {
        ExtensionSystem.stremio: LinkGap.stopped,
        ExtensionSystem.nuvio: LinkGap.stopped,
      });
      expect(list.isGathering, isFalse);

      g.gatherer.retry();
      expect(g.calls.stremioCalls, hasLength(2));
      expect((g.stremio.only, g.stremio.again), (null, true));
      g.stremio.send(_addons([stremioStatus(addonA, _empty)]));
      final again = await g.list;
      expect(again.gaps, {ExtensionSystem.nuvio: LinkGap.stopped});
      expect(_lines(again), ['Addon A answered 0']);
    });

    test('a retry of what failed asks one that had nobody on again, as they '
        'may be on by now, and leaves alone one that has no id', () async {
      final g = _Gather(
        calls: FakeSourcesCalls(nuvioActive: false),
        stremio: null,
      );
      g.gatherer.retry({addonA.id});
      expect(g.gatherer.snapshot.gaps, {
        ExtensionSystem.stremio: LinkGap.noId,
        ExtensionSystem.nuvio: LinkGap.noneOn,
      });

      g.calls.nuvioActive = true;
      g.gatherer.retry();
      expect(g.told, 1);
      expect(g.gatherer.snapshot.gaps, {ExtensionSystem.stremio: LinkGap.noId});
      expect(g.calls.stremioCalls, isEmpty);
      expect((g.nuvio.only, g.nuvio.again), (null, true));
      g.nuvio.send(_scrapers([nuvioStatus(scraperOne, NuvioRunOutcome.empty)]));
      expect(_lines(await g.list), ['Scraper One answered 0']);

      // Stremio says so of itself, by its first event.
      final other = _Gather(nuvio: null);
      const nobody = StremioStreamsProgress(
        gap: StremioStreamsGap.noStreamAddons,
      );
      other.stremio.send(nobody);
      expect((await other.list).gaps[ExtensionSystem.stremio], LinkGap.noneOn);
      other.gatherer.retry();
      expect(other.calls.stremioCalls, hasLength(2));
      other.stremio.send(_addons([stremioStatus(addonA, _empty)]));
      expect(_lines(await other.list), ['Addon A answered 0']);
    });
  });

  group('a system that is still starting', () {
    const stremio = ExtensionSystem.stremio;
    const nuvio = ExtensionSystem.nuvio;

    /// Calls whose [systems] don't know yet what is installed.
    FakeSourcesCalls starting(
      List<ExtensionSystem> systems, {
      bool nuvioActive = true,
    }) {
      final calls = FakeSourcesCalls(nuvioActive: nuvioActive);
      for (final system in systems) {
        calls.starting[system] = Completer();
      }
      return calls;
    }

    test('counts as being asked, with nobody named and no gap, while the '
        'other one answers; it is asked by itself, in its own place, as soon '
        'as it knows who is on', () async {
      final g = _Gather(calls: starting([stremio]));
      expect(g.calls.stremioCalls, isEmpty);
      g.nuvio.send(
        _scrapers(
          [nuvioStatus(scraperOne, NuvioRunOutcome.links)],
          [nuvioStream(scraperOne, 'https://one.test/1')],
        ),
      );
      await g.nuvio.close();
      final waiting = await g.list;
      expect(_lines(waiting), ['Scraper One answered 1']);
      expect(waiting.gaps, isEmpty);
      expect((waiting.answered, waiting.isGathering), (1, true));
      // There is nothing to ask again, and it is not asked early.
      g.gatherer.retry();
      expect(g.calls.stremioCalls, isEmpty);

      final told = g.told;
      g.calls.started(stremio);
      expect((await g.list).isGathering, isTrue);
      expect(g.told, told + 1);
      expect(g.calls.stremioCalls, hasLength(1));
      expect((g.stremio.only, g.stremio.again), (null, false));
      g.stremio.send(
        _addons(
          [stremioStatus(addonA, _links)],
          [_link(addonA, 'https://a.test/1')],
        ),
      );
      await g.stremio.close();
      final list = await g.list;
      expect(_lines(list), ['Addon A answered 1', 'Scraper One answered 1']);
      expect(list.isGathering, isFalse);
    });

    test('where nobody turns out to be on says so then, and not before; one '
        'that knew it from the first says so at once', () async {
      final late = _Gather(
        calls: starting([nuvio], nuvioActive: false),
        stremio: null,
      );
      final waiting = await late.list;
      expect(waiting.gaps, {stremio: LinkGap.noId});
      expect(waiting.isGathering, isTrue);
      late.calls.started(nuvio);
      final list = await late.list;
      expect(list.gaps[nuvio], LinkGap.noneOn);
      expect(list.isGathering, isFalse);
      expect(late.calls.nuvioCalls, isEmpty);

      final known = _Gather(
        calls: FakeSourcesCalls(nuvioActive: false),
        stremio: null,
      );
      expect(known.gatherer.snapshot.gaps[nuvio], LinkGap.noneOn);
      expect(known.gatherer.snapshot.isGathering, isFalse);
    });

    test('has the same gap in the end as one that had started, where the '
        'title has no id: nobody on, or no id', () async {
      for (final on in [false, true]) {
        final g = _Gather(
          calls: starting([stremio, nuvio], nuvioActive: on),
          stremio: null,
          nuvio: null,
        );
        final waiting = await g.list;
        expect(waiting.gaps, isEmpty);
        expect(waiting.isGathering, isTrue);
        g.calls
          ..started(stremio)
          ..started(nuvio);
        final list = await g.list;
        final known = _Gather(
          calls: FakeSourcesCalls(nuvioActive: on),
          stremio: null,
          nuvio: null,
        );
        expect(list.gaps, known.gatherer.snapshot.gaps);
        expect(list.gaps[nuvio], on ? LinkGap.noId : LinkGap.noneOn);
        expect(list.isGathering, isFalse);
      }
    });

    test('is asked half a second later when its add-ons come then, and no '
        'timer is left', () {
      fakeAsync((async) {
        final g = _Gather(calls: starting([stremio, nuvio]));
        Timer(
          const Duration(milliseconds: 500),
          () => g.calls
            ..started(stremio)
            ..started(nuvio),
        );
        async.elapse(const Duration(milliseconds: 499));
        expect(g.calls.scopes, isEmpty);
        async.elapse(const Duration(milliseconds: 1));
        expect(g.calls.stremioCalls, hasLength(1));
        expect(g.calls.nuvioCalls, hasLength(1));
        expect(async.pendingTimers, isEmpty);
      });
    });

    test('is waited for again when its runtime is built again meanwhile, 10 s '
        'in all: then it is asked as things stand', () {
      fakeAsync((async) {
        final g = _Gather(calls: starting([stremio]), nuvio: null);
        // The old one ends the wait for it, and the new one was not told yet.
        for (var i = 0; i < 3; i++) {
          async.elapse(const Duration(seconds: 3));
          final old = g.calls.starting[stremio]!;
          g.calls.starting[stremio] = Completer();
          old.complete();
          async.flushMicrotasks();
          expect(g.calls.stremioCalls, isEmpty);
          expect(g.gatherer.snapshot.isGathering, isTrue);
        }
        async.elapse(const Duration(milliseconds: 999));
        expect(g.calls.stremioCalls, isEmpty);
        async.elapse(const Duration(milliseconds: 1));
        expect(g.calls.stremioCalls, hasLength(1));
        expect(async.pendingTimers, isEmpty);

        // What it is told after that changes nothing by itself.
        g.calls.started(stremio);
        async.flushMicrotasks();
        expect(g.calls.stremioCalls, hasLength(1));
      });
    });

    test('that nobody ever tells is waited for once more by a retry', () {
      fakeAsync((async) {
        final g = _Gather(
          calls: starting([nuvio], nuvioActive: false),
          stremio: null,
        );
        async.elapse(LinkGatherer.startLimit);
        expect(g.gatherer.snapshot.gaps[nuvio], LinkGap.noneOn);
        expect(g.gatherer.snapshot.isGathering, isFalse);

        g.gatherer.retry();
        expect(g.gatherer.snapshot.gaps[nuvio], isNull);
        expect(g.gatherer.snapshot.isGathering, isTrue);
        g.calls
          ..nuvioActive = true
          ..started(nuvio);
        async.flushMicrotasks();
        expect((g.nuvio.only, g.nuvio.again), (null, true));
        expect(async.pendingTimers, isEmpty);
      });
    });

    test('is left alone once its list is closed, with no timer', () {
      fakeAsync((async) {
        final g = _Gather(calls: starting([stremio, nuvio]));
        async.elapse(const Duration(seconds: 1));
        g.scope.cancel();
        async.flushMicrotasks();
        expect(async.pendingTimers, isEmpty);
        g.calls
          ..started(stremio)
          ..started(nuvio);
        async.elapse(const Duration(minutes: 1));
        expect(g.calls.scopes, isEmpty);
        expect(g.told, 0);
      });
    });

    test('is asked for the new list alone when the old one is refreshed '
        'meanwhile, past its kept answers', () {
      fakeAsync((async) {
        final g = _Gather(calls: starting([stremio]), nuvio: null);
        async.elapse(const Duration(seconds: 6));
        g.gatherer.refresh();
        async.flushMicrotasks();
        expect(async.pendingTimers, hasLength(1), reason: 'the new list\'s');
        // The new list has 10 s of its own.
        async.elapse(const Duration(seconds: 6));
        expect(g.calls.stremioCalls, isEmpty);
        g.calls.started(stremio);
        async.flushMicrotasks();
        expect(g.calls.stremioCalls, hasLength(1));
        expect((g.stremio.only, g.stremio.again), (null, true));
        expect(async.pendingTimers, isEmpty);
      });
    });

    test('is asked all the same when its calls say "now" for ever', () async {
      final g = _Gather(calls: _AlwaysStarting(), nuvio: null);
      await pumpEventQueue();
      expect(g.calls.stremioCalls, hasLength(1));
    });
  });

  group('another title for the scrapers alone', () {
    const other = NuvioStreamRequest(tmdbId: '9', mediaType: 'movie');

    test("their links go at once and the other title's come, while an add-on's "
        'keep their numbers', () async {
      final g = _Gather();
      g.stremio.send(
        _addons(
          [stremioStatus(addonA, StremioQueryOutcome.links)],
          [_link(addonA, 'https://a.test/1')],
        ),
      );
      g.nuvio.send(
        _scrapers(
          [
            nuvioStatus(scraperOne, NuvioRunOutcome.links),
            nuvioStatus(scraperTwo, NuvioRunOutcome.running),
          ],
          [nuvioStream(scraperOne, 'https://n.test/1')],
        ),
      );
      final before = await g.list;
      expect(before.links, hasLength(2));
      final (stremio, first) = (g.stremio, g.nuvio);
      final told = g.told;

      g.gatherer.repoint(other);
      expect(g.told, told + 1);
      expect(g.nuvio, isNot(same(first)));
      expect(g.nuvio.request, same(other));
      expect((g.nuvio.only, g.nuvio.again), (null, false));
      expect(g.gatherer.snapshot.links.single.id, before.links.first.id);
      expect(g.gatherer.snapshot.isGathering, isTrue);
      // What the first ask still says is about the other film.
      first.send(
        _scrapers(
          [nuvioStatus(scraperTwo, NuvioRunOutcome.links)],
          [nuvioStream(scraperTwo, 'https://n.test/2')],
        ),
      );
      expect((await g.list).links, hasLength(1));
      expect(first.scope.isCancelled, isTrue);
      expect(first.cancelled, isTrue);
      expect(stremio.scope.isCancelled, isFalse);
      expect(g.calls.stremioCalls, hasLength(1));

      g.nuvio.send(
        _scrapers(
          [nuvioStatus(scraperOne, NuvioRunOutcome.links)],
          [nuvioStream(scraperOne, 'https://n.test/3')],
        ),
      );
      final after = await g.list;
      expect(
        [for (final link in after.links) link.address],
        ['https://a.test/1', 'https://n.test/3'],
      );
      expect(after.links.last.id, greaterThan(before.links.last.id));
      expect(after.ids, ['tt1', 'tmdb:9']);
    });

    test('is what Retry and Refresh ask for too, until it goes back', () async {
      final g = _Gather();
      g.gatherer.repoint(other);
      g.nuvio.send(
        _scrapers([nuvioStatus(scraperOne, NuvioRunOutcome.failed)]),
      );
      await g.list;
      g.gatherer.retry();
      expect(g.nuvio.request, same(other));
      expect(g.nuvio.again, isTrue);
      g.gatherer.refresh();
      expect(g.nuvio.request, same(other));
      g.gatherer.repoint(_nuvioFilm);
      expect(g.nuvio.request, same(_nuvioFilm));
    });

    test('gives a title without an id for them something to ask', () async {
      final g = _Gather(nuvio: null);
      expect((await g.list).gaps[ExtensionSystem.nuvio], LinkGap.noId);
      g.gatherer.repoint(other);
      expect((await g.list).gaps[ExtensionSystem.nuvio], isNull);
      g.gatherer.repoint(null);
      expect((await g.list).gaps[ExtensionSystem.nuvio], LinkGap.noId);
      expect(g.calls.nuvioCalls.single.scope.isCancelled, isTrue);
    });

    test('is nobody asked for once the list has ended', () {
      final g = _Gather();
      g.scope.cancel();
      g.gatherer.repoint(other);
      expect(g.calls.nuvioCalls, hasLength(1));
    });
  });

  test('those still out when their fan-out ends have failed: cut short, or '
      'for the error that ended it', () async {
    final g = _Gather();
    g.stremio.send(
      _addons([stremioStatus(addonA, _empty), stremioStatus(addonB, _pending)]),
    );
    g.nuvio.send(_scrapers([nuvioStatus(scraperOne, NuvioRunOutcome.pending)]));
    await g.stremio.close();
    g.nuvio.fail(const ExtensionNetworkFailed(csPlugin, 'connection reset'));
    final list = await g.list;
    expect(_lines(list), [
      'Addon A answered 0',
      'Addon B failed 0 cutShort',
      'Scraper One failed 0 noNetwork',
    ]);
    expect(list.isGathering, isFalse);
  });

  test('the list is the same whoever answers first, and keeps the links that '
      'open another app', () async {
    // One answer each of two add-ons and two scrapers.
    final one = [
      _link(addonA, 'https://a.test/1'),
      _link(addonA, 'https://a.test/2'),
    ];
    final opens = StremioStream(
      addon: addonB.id,
      addonName: addonB.name,
      externalUrl: 'https://service.test/watch',
    );
    final s1 = nuvioStream(scraperOne, 'https://one.test/1');
    final s2 = nuvioStream(scraperTwo, 'https://two.test/1');

    final seen = <String>{};
    for (final order in _ordersOf(['A', 'B', '1', '2'])) {
      final g = _Gather();
      final done = <String>{};
      void send() {
        g.stremio.send(
          _addons(
            [
              stremioStatus(addonA, done.contains('A') ? _links : _pending),
              stremioStatus(addonB, done.contains('B') ? _links : _pending),
            ],
            [
              // As the runtime ranks them: who came first is no matter.
              if (done.contains('B')) opens,
              if (done.contains('A')) ...one,
            ],
          ),
        );
        g.nuvio.send(
          _scrapers(
            [
              for (final (key, scraper) in [
                ('1', scraperOne),
                ('2', scraperTwo),
              ])
                nuvioStatus(
                  scraper,
                  done.contains(key)
                      ? NuvioRunOutcome.links
                      : NuvioRunOutcome.running,
                ),
            ],
            [
              for (final key in done) ...[
                if (key == '1') s1,
                if (key == '2') s2,
              ],
            ],
          ),
        );
      }

      send();
      for (final finder in order) {
        done.add(finder);
        send();
        await pumpEventQueue();
      }
      final list = await g.list;
      expect(list.links.map((link) => link.id).toSet(), hasLength(5));
      seen.add(
        [
          for (final link in list.links) '${link.finderName} ${link.address}',
          ..._lines(list),
          for (final link in rankLinks(list.links)) link.address,
        ].join('\n'),
      );
    }
    expect(seen, hasLength(1));
    expect(
      seen.single,
      startsWith(
        'Addon A https://a.test/1\nAddon A https://a.test/2\n'
        'Addon B https://service.test/watch\n'
        'Scraper One https://one.test/1\nScraper Two https://two.test/1\n',
      ),
    );
  });

  group('one asked again', () {
    /// A list of two add-ons' links, addon B's asked again.
    Future<_Gather> again(List<StremioStream> before) async {
      final g = _Gather(nuvio: null);
      g.stremio.send(
        _addons(
          [stremioStatus(addonA, _links), stremioStatus(addonB, _links)],
          [_link(addonA, 'https://a.test/1'), ...before],
        ),
      );
      await g.list;
      g.gatherer.retry({addonB.id});
      return g;
    }

    test('is asked past its kept answer, and replaces its links as its new '
        'answer comes, not before', () async {
      final g = await again([
        _link(addonB, 'https://b.test/1', 'One'),
        _link(addonB, 'https://b.test/2', 'Two'),
      ]);
      expect(g.stremio.only, {addonB.id});
      expect(g.stremio.again, isTrue);
      g.stremio.send(_addons([stremioStatus(addonB, _pending)]));
      final waiting = await g.list;
      expect(_lines(waiting), ['Addon A answered 1', 'Addon B waiting 2']);
      expect(waiting.links, hasLength(3));
      expect((waiting.answered, waiting.isGathering), (1, true));

      g.stremio.send(
        _addons(
          [stremioStatus(addonB, _links)],
          [_link(addonB, 'https://b.test/3', 'Three')],
        ),
      );
      final list = await g.list;
      expect(list.links.map((link) => link.address), [
        'https://a.test/1',
        'https://b.test/3',
      ]);
      expect(_lines(list), ['Addon A answered 1', 'Addon B answered 1']);
    });

    test('that fails now, or finds nothing, keeps the links it had', () async {
      for (final (status, line) in [
        (
          stremioStatus(
            addonB,
            _failed,
            failure: ExtensionNeedsPerson(addonB.id, 'b.test'),
          ),
          'Addon B failed 1 siteCheck b.test',
        ),
        (stremioStatus(addonB, _empty), 'Addon B answered 1'),
      ]) {
        final g = await again([_link(addonB, 'https://b.test/1')]);
        final before = g.gatherer.snapshot.links;
        g.stremio.send(_addons([status]));
        final list = await g.list;
        expect(_lines(list), ['Addon A answered 1', line]);
        // The very links, so nothing of theirs is made anew.
        expect(list.links, before);
      }
    });

    test('that is switched off by then has stopped, and takes nobody else\'s '
        'links with it', () async {
      final g = await again([_link(addonB, 'https://b.test/1')]);
      final before = g.gatherer.snapshot.links;
      // Its system asked nobody: of the one it was narrowed to, none is on.
      g.stremio.send(
        const StremioStreamsProgress(gap: StremioStreamsGap.noStreamAddons),
      );
      await g.stremio.close();
      final list = await g.list;
      expect(_lines(list), ['Addon A answered 1', 'Addon B failed 1 cutShort']);
      expect(list.links, before);
      expect(list.gaps, {ExtensionSystem.nuvio: LinkGap.noId});

      final scrapers = _Gather(stremio: null);
      scrapers.nuvio.send(
        _scrapers(
          [
            nuvioStatus(scraperOne, NuvioRunOutcome.links),
            nuvioStatus(scraperTwo, NuvioRunOutcome.empty),
          ],
          [nuvioStream(scraperOne, 'https://one.test/1')],
        ),
      );
      await scrapers.list;
      scrapers.gatherer.retry({scraperTwo});
      scrapers.nuvio.send(const NuvioStreamsProgress());
      await scrapers.nuvio.close();
      expect(_lines(await scrapers.list), [
        'Scraper One answered 1',
        'Scraper Two failed 0 cutShort',
      ]);
      expect(scrapers.gatherer.snapshot.gaps, {
        ExtensionSystem.stremio: LinkGap.noId,
      });
    });

    test('gives the numbers its links had: to those at one address, and to a '
        'signed one whose address alone changed', () async {
      final g = await again([
        _link(addonB, 'https://b.test/kept', 'Old words'),
        _link(addonB, 'https://b.test/signed?s=1', 'Film 1080p 2 GB'),
        _link(addonB, 'https://b.test/twin?s=1', 'Twin 720p'),
        _link(addonB, 'https://b.test/gone', 'Gone'),
      ]);
      final before = _numbers(g.gatherer.snapshot);
      final streams = [
        _link(addonB, 'https://b.test/new', 'New'),
        // Two links alike in all but their address: neither is known for the
        // one there was.
        _link(addonB, 'https://b.test/twin?s=2', 'Twin 720p'),
        _link(addonB, 'https://b.test/twin?s=3', 'Twin 720p'),
        _link(addonB, 'https://b.test/signed?s=2', 'Film 1080p 2 GB'),
        _link(addonB, 'https://b.test/kept', 'New words'),
      ];
      LinkFacts.debugReads = 0;
      g.stremio.send(_addons([stremioStatus(addonB, _links)], streams));
      final list = await g.list;
      expect(LinkFacts.debugReads, 0, reason: 'their texts were read already');

      final after = _numbers(list);
      expect(after['https://b.test/kept'], before['https://b.test/kept']);
      expect(
        after['https://b.test/signed?s=2'],
        before['https://b.test/signed?s=1'],
      );
      expect(
        list.links.singleWhere((link) => link.address.endsWith('/kept')).detail,
        contains('New words'),
      );
      // No other number was ever another link's.
      final fresh = [
        for (final (address, number) in [
          for (final MapEntry(:key, :value) in after.entries) (key, value),
        ])
          if (address.contains('/new') || address.contains('/twin')) number,
      ];
      expect(fresh.toSet(), hasLength(3));
      expect(before.values.toSet().intersection(fresh.toSet()), isEmpty);
    });

    test('gives a second link at an address it had a number of its '
        'own', () async {
      const address = 'https://b.test/one';
      final g = await again([_link(addonB, address, 'Hindi')]);
      final before = _numbers(g.gatherer.snapshot)[address];
      g.stremio.send(
        _addons(
          [stremioStatus(addonB, _links)],
          [_link(addonB, address, 'English'), _link(addonB, address, 'Hindi')],
        ),
      );
      final [_, english, hindi] = (await g.list).links;
      expect(hindi.id, before);
      expect(english.id, isNot(before));
    });

    test('tells two links of one address apart by their text', () async {
      const address = 'https://b.test/one';
      final g = await again([
        _link(addonB, address, 'Hindi'),
        _link(addonB, address, 'English'),
      ]);
      Map<String, int> named(GatheredLinks list) => {
        for (final link in list.links)
          if (link.address == address) link.detail!: link.id,
      };
      final before = named(g.gatherer.snapshot);
      expect(before, hasLength(2));
      g.stremio.send(
        _addons(
          [stremioStatus(addonB, _links)],
          [_link(addonB, address, 'English'), _link(addonB, address, 'Hindi')],
        ),
      );
      expect(named(await g.list), before);
    });

    test('is asked once more though it answered, while one still out goes on; '
        'what an earlier ask still says of it changes nothing', () async {
      final g = _Gather(nuvio: null);
      final first = g.stremio;
      first.send(
        _addons(
          [stremioStatus(addonA, _links), stremioStatus(addonB, _pending)],
          [_link(addonA, 'https://a.test/1')],
        ),
      );
      await g.list;
      g.gatherer.retry({addonA.id, addonB.id});
      expect(g.stremio.only, {addonA.id}, reason: 'B is still out');

      first.send(
        _addons(
          [
            stremioStatus(addonA, _links),
            stremioStatus(
              addonB,
              _failed,
              failure: ExtensionFailed(addonB.id, 'boom'),
            ),
          ],
          [_link(addonA, 'https://a.test/1')],
        ),
      );
      expect(_lines(await g.list), [
        'Addon A waiting 1',
        'Addon B failed 0 other',
      ]);
      await first.close();
      expect(_lines(await g.list).first, 'Addon A waiting 1');
      await g.stremio.close();
      expect(_lines(await g.list).first, 'Addon A failed 1 cutShort');
    });

    test(
      'brings no link a second time that another install of the same add-on '
      'or scraper has: the one that was there stays, with its number',
      () async {
        StremioStream shared(StremioAddon install) => StremioStream(
          addon: install.id,
          addonName: install.name,
          manifestId: 'one.addon',
          url: 'https://files.test/1',
          title: 'Film',
        );
        NuvioStream copy(ExtensionId scraper) =>
            nuvioStream(scraper, 'https://files.test/2');
        final other = ExtensionIds.nuvio('https://other.test/m.json', 's1');

        final g = _Gather();
        g.stremio.send(
          _addons(
            [
              stremioStatus(
                addonA,
                _failed,
                failure: ExtensionFailed(addonA.id, 'boom'),
              ),
              stremioStatus(addonB, _links),
            ],
            [shared(addonB)],
          ),
        );
        g.nuvio.send(
          _scrapers(
            [
              nuvioStatus(
                scraperOne,
                NuvioRunOutcome.failed,
                failure: ExtensionFailed(scraperOne, 'boom'),
              ),
              nuvioStatus(other, NuvioRunOutcome.links),
            ],
            [copy(other)],
          ),
        );
        final before = (await g.list).links;

        g.gatherer.retry();
        expect(g.stremio.only, {addonA.id});
        expect(g.nuvio.only, {scraperOne});
        g.stremio.send(
          _addons(
            [stremioStatus(addonA, _links)],
            [shared(addonA), _link(addonA, 'https://a.test/own')],
          ),
        );
        g.nuvio.send(
          _scrapers(
            [nuvioStatus(scraperOne, NuvioRunOutcome.links)],
            [copy(scraperOne)],
          ),
        );
        final list = await g.list;
        expect(list.links, containsAll(before));
        expect(list.links, hasLength(3));
        expect(_lines(list), [
          'Addon A answered 1',
          'Addon B answered 1',
          'Scraper One answered 0',
          'Scraper Two answered 1',
        ]);
      },
    );
  });

  test(
    'a refresh starts a new, empty list: the last one\'s calls end, everyone '
    'is asked past every kept answer, and no number comes back',
    () async {
      final g = _Gather();
      final (oldStremio, oldNuvio) = (g.stremio, g.nuvio);
      final answer = _addons(
        [stremioStatus(addonA, _links)],
        [_link(addonA, 'https://a.test/1')],
      );
      oldStremio.send(answer);
      final before = await g.list;

      g.gatherer.refresh();
      expect(g.gatherer.snapshot.links, isEmpty);
      expect(g.gatherer.snapshot.finders, isEmpty);
      expect(g.gatherer.snapshot.isGathering, isTrue);
      await pumpEventQueue();
      expect((oldStremio.cancelled, oldNuvio.cancelled), (true, true));
      expect(
        (oldStremio.scope.isCancelled, g.scope.isCancelled),
        (true, false),
      );
      expect((g.stremio.only, g.stremio.again), (null, true));
      expect((g.nuvio.only, g.nuvio.again), (null, true));

      g.stremio.send(answer);
      final after = await g.list;
      expect(after.links.single.address, before.links.single.address);
      expect(after.links.single.id, isNot(before.links.single.id));
    },
  );

  group('who was switched on since the others were asked', () {
    const stremio = ExtensionSystem.stremio, nuvio = ExtensionSystem.nuvio;

    /// A list with a link of add-on A, which add-on B has joined.
    Future<_Gather> joined() async {
      final g = _Gather(nuvio: null);
      g.stremio.send(
        _addons(
          [stremioStatus(addonA, _links)],
          [_link(addonA, 'https://a.test/1')],
        ),
      );
      await g.list;
      g.calls.ids[stremio] = {addonA.id, addonB.id};
      g.gatherer.askNewcomers();
      return g;
    }

    test('is asked alone, not past a kept answer, and what is there '
        'stays', () async {
      final g = await joined();
      final before = g.gatherer.snapshot.links.single;
      expect(g.calls.stremioCalls, hasLength(2));
      expect(g.stremio.only, {addonB.id});
      expect(g.stremio.again, isFalse);
      g.stremio.send(_addons([stremioStatus(addonB, _pending)]));
      final waiting = await g.list;
      expect(_lines(waiting), ['Addon A answered 1', 'Addon B waiting 0']);
      expect(waiting.links.single, same(before));
      expect(waiting.isGathering, isTrue);
      g.stremio.send(
        _addons(
          [stremioStatus(addonB, _links)],
          [_link(addonB, 'https://b.test/1')],
        ),
      );
      await g.stremio.close();
      final list = await g.list;
      expect(_lines(list), ['Addon A answered 1', 'Addon B answered 1']);
      expect(_numbers(list), {
        'https://a.test/1': before.id,
        'https://b.test/1': isNot(before.id),
      });
      expect(list.isGathering, isFalse);
    });

    // A run knows of no other: a scraper asked for twice runs twice. And an ask
    // is a person's here, so a site's check opens by itself for whom it finds
    // behind one.
    test('has nobody else asked with it: not one that still runs, nor one that '
        'failed at the check of a site', () async {
      final three = ExtensionIds.nuvio('https://repo.test/manifest.json', 's3');
      final g = _Gather();
      g.stremio.send(
        _addons([
          stremioStatus(
            addonA,
            _failed,
            failure: ExtensionNeedsPerson(addonA.id, 'a.test'),
          ),
        ]),
      );
      final first = g.nuvio
        ..send(
          _scrapers([
            nuvioStatus(scraperOne, NuvioRunOutcome.running),
            nuvioStatus(
              scraperTwo,
              NuvioRunOutcome.failed,
              failure: ExtensionNeedsPerson(scraperTwo, 'two.test'),
            ),
          ]),
        );
      await g.list;
      g.calls.ids
        ..[stremio] = {addonA.id}
        ..[nuvio] = {scraperOne, scraperTwo, three};
      g.gatherer.askNewcomers();
      expect(g.calls.stremioCalls, hasLength(1), reason: 'none of them is new');
      expect(g.calls.nuvioCalls, hasLength(2));
      expect(g.nuvio.only, {three});
      expect(g.nuvio.again, isFalse);
      expect(first.scope.isCancelled, isFalse);
      g.nuvio.send(
        _scrapers([
          NuvioScraperStatus(
            scraper: three,
            name: 'Scraper Three',
            outcome: NuvioRunOutcome.empty,
          ),
        ]),
      );
      expect(_lines(await g.list), [
        'Addon A failed 0 siteCheck a.test',
        'Scraper One waiting 0',
        'Scraper Two failed 0 siteCheck two.test',
        'Scraper Three answered 0',
      ]);
      first.send(
        _scrapers(
          [nuvioStatus(scraperOne, NuvioRunOutcome.links)],
          [nuvioStream(scraperOne, 'https://one.test/1')],
        ),
      );
      expect(_lines(await g.list)[1], 'Scraper One answered 1');
      g.gatherer.askNewcomers();
      expect(g.calls.nuvioCalls, hasLength(2), reason: 'all are in the list');
    });

    test('is asked with everybody where the list has nobody, and it says why '
        'where nobody is on', () async {
      final g = _Gather(
        calls: FakeSourcesCalls(nuvioActive: false),
        stremio: null,
      );
      g.gatherer.askNewcomers();
      expect(g.gatherer.snapshot.gaps, {
        stremio: LinkGap.noId,
        nuvio: LinkGap.noneOn,
      });
      g.calls
        ..nuvioActive = true
        ..ids[nuvio] = {scraperOne};
      g.gatherer.askNewcomers();
      expect((g.nuvio.only, g.nuvio.again), (null, false));
      g.nuvio.send(_scrapers([nuvioStatus(scraperOne, NuvioRunOutcome.empty)]));
      final list = await g.list;
      expect(_lines(list), ['Scraper One answered 0']);
      expect(list.gaps, {stremio: LinkGap.noId});
    });

    test('is asked once, also where it has nothing for such a title and is '
        'named nowhere', () async {
      final calls = FakeSourcesCalls()
        ..ids[stremio] = {addonA.id}
        ..ids[nuvio] = {scraperOne};
      final g = _Gather(calls: calls);
      g.stremio.send(_addons([stremioStatus(addonA, _links)]));
      g.nuvio.send(const NuvioStreamsProgress());
      expect((await g.list).gaps, {nuvio: LinkGap.notHandled});
      g.gatherer.askNewcomers();
      expect(calls.stremioCalls, hasLength(1));
      expect(calls.nuvioCalls, hasLength(1), reason: 'nobody is new');

      calls.ids
        ..[stremio] = {addonA.id, addonB.id}
        ..[nuvio] = {scraperOne, scraperTwo};
      g.gatherer.askNewcomers();
      expect(g.stremio.only, {addonB.id});
      expect(g.nuvio.only, isNull, reason: 'the list has nobody of them');
      g.stremio.send(const StremioStreamsProgress());
      g.nuvio.send(const NuvioStreamsProgress());
      final list = await g.list;
      expect(_lines(list), ['Addon A answered 0']);
      expect(list.gaps, {nuvio: LinkGap.notHandled});
      g.gatherer.askNewcomers();
      expect(calls.stremioCalls, hasLength(2));
      expect(calls.nuvioCalls, hasLength(2));
    });

    test('is among those of a first ask that has named nobody yet: there is no '
        'second', () async {
      final g = _Gather(calls: FakeSourcesCalls()..startSlowly(stremio));
      expect(g.calls.stremioCalls, isEmpty, reason: 'it is still starting');
      g.calls.ids
        ..[stremio] = {addonA.id}
        ..[nuvio] = {scraperOne};
      g.gatherer.askNewcomers();
      g.calls.started(stremio);
      await g.list;
      g.gatherer.askNewcomers();
      expect(g.calls.stremioCalls, hasLength(1));
      expect(g.calls.nuvioCalls, hasLength(1));
    });

    test('takes nothing away when it has no links to give, stops before it is '
        'named, or stops after that', () async {
      for (final (end, line) in <(void Function(_Gather), String?)>[
        (
          (g) => g.stremio.send(
            const StremioStreamsProgress(gap: StremioStreamsGap.noStreamAddons),
          ),
          null,
        ),
        ((_) {}, null),
        (
          (g) => g.stremio.send(_addons([stremioStatus(addonB, _pending)])),
          'Addon B failed 0 cutShort',
        ),
      ]) {
        final g = await joined();
        end(g);
        await g.stremio.close();
        final list = await g.list;
        expect(_lines(list), ['Addon A answered 1', ?line]);
        expect(list.links, hasLength(1));
        expect(list.gaps, {nuvio: LinkGap.noId});
        expect(list.isGathering, isFalse);
      }
    });

    test('is new still when its system stopped before it said anything, and '
        'not when it had nothing to say of it', () async {
      for (final (progress, asks) in [
        (null, 3),
        (const StremioStreamsProgress(), 2),
      ]) {
        final g = await joined();
        if (progress != null) g.stremio.send(progress);
        await g.stremio.close();
        await g.list;
        g.gatherer.askNewcomers();
        expect(g.calls.stremioCalls, hasLength(asks), reason: '$progress');
        expect(g.stremio.only, {addonB.id});
      }
    });

    test('brings no link that another install of the same add-on has: the one '
        'that is there stays, with its number', () async {
      StremioStream shared(StremioAddon install) => StremioStream(
        addon: install.id,
        addonName: install.name,
        manifestId: 'one.addon',
        url: 'https://files.test/1',
        title: 'Film',
      );
      final g = _Gather(nuvio: null);
      g.stremio.send(
        _addons([stremioStatus(addonA, _links)], [shared(addonA)]),
      );
      final before = (await g.list).links.single;
      g.calls.ids[stremio] = {addonA.id, addonB.id};
      g.gatherer.askNewcomers();
      g.stremio.send(
        _addons([stremioStatus(addonB, _links)], [shared(addonB)]),
      );
      expect((await g.list).links.single, same(before));
    });

    test('is nobody once the list has ended', () async {
      final g = await joined();
      g.scope.cancel();
      g.calls.ids[stremio] = {addonA.id, addonB.id, scraperOne};
      g.gatherer.askNewcomers();
      expect(g.calls.stremioCalls, hasLength(2));
    });
  });

  group('what it tells', () {
    test('ten answers are told of once, until somebody looks', () async {
      final g = _Gather(nuvio: null);
      for (var i = 0; i < 10; i++) {
        g.stremio.send(
          _addons([
            for (var j = 0; j < 10; j++)
              stremioStatus(
                stremioAddon('https://$j.test/manifest.json', 'Addon $j'),
                j <= i ? _empty : _pending,
              ),
          ]),
        );
      }
      await pumpEventQueue();
      expect(g.told, 1);
      expect(g.gatherer.snapshot.answered, 10);
      expect(g.gatherer.snapshot, same(g.gatherer.snapshot));

      await g.stremio.close();
      await pumpEventQueue();
      expect(g.told, 1, reason: 'its end changed nothing');
      g.gatherer.retry({ExtensionIds.stremio('https://3.test/manifest.json')});
      expect(g.told, 2);
    });

    test('closing the panel ends every call, and nothing is told after, nor '
        'asked', () async {
      final g = _Gather();
      g.stremio.send(_addons([stremioStatus(addonA, _pending)]));
      await g.list;
      final told = g.told;

      // One answer is on its way, and so is the end of the other system.
      g.stremio.send(_addons([stremioStatus(addonA, _empty)]));
      final nuvioEnds = g.nuvio.close();
      g.scope.cancel();
      g.stremio.send(_addons([stremioStatus(addonA, _empty)]));
      await nuvioEnds;
      await pumpEventQueue();
      expect(g.calls.scopes.every((scope) => scope.isCancelled), isTrue);
      expect((g.stremio.cancelled, g.nuvio.cancelled), (true, true));
      expect(g.told, told);
      expect(_lines(g.gatherer.snapshot), ['Addon A waiting 0']);
      expect(g.gatherer.snapshot.gaps, isEmpty);

      g.gatherer
        ..retry({addonA.id})
        ..refresh();
      expect(g.calls.stremioCalls, hasLength(1));
      expect(g.told, told);
    });
  });

  test('no address is in what it says of itself: not in a finder, a problem, '
      'an id or a list', () async {
    // Addon B's own address holds a made-up key, and so do its links and an
    // id of its own.
    final g = _Gather();
    g.stremio.send(
      StremioStreamsProgress(
        statuses: [
          stremioStatus(
            addonB,
            _failed,
            failure: ExtensionFailed(addonB.id, 'GET ${addonB.manifestUrl}'),
          ),
          stremioStatus(addonA, _links),
        ],
        streams: [_link(addonA, 'https://a.test/k3y/film.mkv')],
        ids: ['tt1', 'https://b.test/k3y/title/1'],
      ),
    );
    final list = await g.list;
    final said = [
      '$list',
      ...list.finders.map((finder) => '$finder ${finder.problem}'),
      ...list.links.map((link) => '$link'),
      ...list.ids,
    ].join('\n');
    expect(said, isNot(contains('k3y')));
    expect(list.ids, ['tt1', 'https://b.test/…']);
  });
}

/// Calls whose systems never know what is installed, and always say that they
/// do by now: a mistake, which this ends rather than hang.
final class _AlwaysStarting extends FakeSourcesCalls {
  int _asked = 0;

  @override
  Future<void>? untilReady(ExtensionSystem system) => ++_asked < 10000
      ? Future.value()
      : throw StateError('asked $_asked times');
}

/// Calls whose Nuvio fan-out can't be started.
final class _ThrowingCalls extends FakeSourcesCalls {
  @override
  Stream<NuvioStreamsProgress> nuvioStreams(
    NuvioStreamRequest request, {
    required CallScope scope,
    Set<ExtensionId>? only,
    CallPriority priority = CallPriority.sources,
    bool fresh = false,
  }) => throw StateError('no runtime');
}
