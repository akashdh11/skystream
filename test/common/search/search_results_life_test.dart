// Plan 3G (Task 3G-6a; Ruling 3G-7, with Ruling 3G-31's N2): SearchResults'
// life across a tab switch and a covering page: its fan-out paused while
// nothing listens, resumed a microtask after a listener comes back, kept for
// the next listener, and dropped at a critical memory warning by 3H's
// PressureDrop. Task 3G-6b (Ruling 3G-8): its listen to the host checks'
// changes, ended while nothing listens and made again only in the return's
// microtask.
//
// - The plain cases run the holder in a container of their own over the
//   search fakes (test/support/search_fakes.dart): the views a stream the
//   case feeds, a scheduler of fixed lanes, a memory-pressure bus of the
//   case's own, told through its emit, and host checks the case sets, which
//   note each listen to their changes, each cancel and each read. The
//   holder's own listen keeps the view active while its build lives (Ruling
//   3G-46); a container-level listener of the case's own, unless the case
//   says otherwise, stands for the app's others, which hear the view before
//   Search does. Every state the holder gives is heard through a weak
//   listener, which neither builds it nor keeps it listened to. The case's
//   own listener stands for the search screen's controller while Search
//   shows; a tab switch takes it away.
// - The widget cases run Search as the app does: a ConsumerWidget, the first
//   route of a navigator, watches an auto-dispose controller that listens to
//   the holder, and reads the screen's size. A page pushed over it pauses the
//   screen's watch, and so the controller's listen; the pop resumes them. A
//   rotation rebuilds the screen, covered or not.
//
// Every provider, title, host and address is made up.
@Timeout(Duration(seconds: 60))
library;

import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show ExtensionSystem, MemoryPressureLevel;
import 'package:sky_extensions/sky_extensions.dart'
    show ExtensionLane, ExtensionNeedsPerson, LaneLimits, LaneScheduler;
import 'package:skystream/common/extensions/extension_providers.dart'
    show extensionSchedulerProvider;
import 'package:skystream/common/extensions/host_checks.dart';
import 'package:skystream/common/extensions/search_fan_out.dart';
import 'package:skystream/common/extensions/search_sources.dart'
    show SearchSources, searchSourcesProvider;
import 'package:skystream/common/extensions/searchable_providers.dart';
import 'package:skystream/common/lifecycle/memory_pressure.dart'
    show MemoryPressureBus, memoryPressureBusProvider;
import 'package:skystream/common/search/search_checks.dart';
import 'package:skystream/common/search/search_results.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;

import '../../support/search_fakes.dart';

void main() {
  // The bus adds itself to the binding.
  TestWidgetsFlutterBinding.ensureInitialized();

  test('with nothing listening the fan-out is paused: no waiting call starts, '
      'and a running call lands and is kept', () async {
    final rig = _Rig(lanes: _oneSlot)..show();
    final a = skyEntry('pkg-a');
    final b = skyEntry('pkg-b');
    await rig.give([a, b]);
    rig.notifier.submit('dune');
    final fanOut = rig.notifier.debugFanOut!;
    // One JavaScript slot: a runs, and b waits for it.
    expect(rig.fake.asked, [a.id]);
    expect(fanOut.debugPacer.debugWaiting(ExtensionLane.js), 1);

    // Search goes: the fan-out pauses at once.
    rig.leave();
    expect(fanOut.debugPacer.paused, isTrue);

    // a lands while nothing listens, and is kept; b, waiting, never starts.
    rig.fake.searchOf(a).answer(['Dune']);
    await pumpEventQueue();
    expect(rig.fake.asked, [a.id]);
    expect(fanOut.debugPacer.debugWaiting(ExtensionLane.js), 1);
    expect(_statuses(rig.last), [
      (a.id, SearchSectionStatus.results),
      (b.id, SearchSectionStatus.searching),
    ]);
    expect(_titles(rig.last), ['Dune']);

    // Search comes back: the same sections, and b starts.
    rig.show();
    await pumpEventQueue();
    expect(fanOut.debugPacer.paused, isFalse);
    expect(rig.fake.asked, [a.id, b.id]);
    expect(_titles(rig.last), ['Dune']);
    expect(identical(rig.notifier.debugFanOut, fanOut), isTrue);
  });

  test('a Nuvio entry joining the view while Search is away sends no TMDB '
      'request until the return', () async {
    final rig = _Rig()..show();
    final a = skyEntry('pkg-a');
    await rig.give([a]);
    rig.notifier.submit('dune');
    expect(rig.fake.asked, [a.id]);
    rig.leave();

    // Nuvio's entry joins the view, which the holder's own listen keeps
    // active: the holder hears it while away, and its section searches, its
    // request held.
    await rig.give([a, nuvioEntry]);
    expect(_statuses(rig.last), [
      (a.id, SearchSectionStatus.searching),
      (kNuvioSectionId, SearchSectionStatus.searching),
    ]);
    await pumpEventQueue();
    expect(rig.fake.tmdb, isEmpty);

    // The return: one TMDB request, a microtask on.
    rig.show();
    expect(rig.fake.tmdb, isEmpty);
    await Future<void>.microtask(() {});
    expect([for (final search in rig.fake.tmdb) search.query], ['dune']);
    rig.fake.tmdb.single.answer(['Dune']);
    await pumpEventQueue();
    expect(rig.fake.tmdb, hasLength(1));
    expect(_statuses(rig.last), [
      (a.id, SearchSectionStatus.searching),
      (kNuvioSectionId, SearchSectionStatus.results),
    ]);
  });

  test('the resume runs a microtask after the listener comes back, and the '
      'onResume callback reads, sets and invalidates nothing', () async {
    // Riverpod reports what a lifecycle callback throws, its debug asserts
    // included, to the zone its container was made in: this one keeps it.
    final errors = <Object>[];
    final rig = _Rig(lanes: _oneSlot, errors: errors)..show();

    // The premise, in debug: a read in an onResume callback asserts, and the
    // zone keeps the assert.
    rig.container.listen(_readsInOnResume, (_, _) {}).close();
    rig.container.listen(_readsInOnResume, (_, _) {});
    expect(errors, [isA<AssertionError>()]);
    errors.clear();

    final a = skyEntry('pkg-a');
    final b = skyEntry('pkg-b');
    await rig.give([a, b]);
    rig.notifier.submit('dune');
    final fanOut = rig.notifier.debugFanOut!;
    rig.leave();
    // While away, Nuvio's request is held and b waits behind a, which lands.
    await rig.give([a, b, nuvioEntry]);
    rig.fake.searchOf(a).answer(['Dune']);
    await pumpEventQueue();
    expect(rig.fake.asked, [a.id]);
    expect(rig.fake.tmdb, isEmpty);
    final told = rig.heard.length;

    // The listener comes back. Within the callback nothing is read, set,
    // invalidated or resumed.
    rig.show();
    expect(errors, isEmpty);
    expect(fanOut.debugPacer.paused, isTrue);
    expect(rig.heard, hasLength(told));
    expect(rig.fake.asked, [a.id]);
    expect(rig.fake.tmdb, isEmpty);

    // A microtask on: resumed, Nuvio's request sent, and b let in.
    await Future<void>.microtask(() {});
    expect(fanOut.debugPacer.paused, isFalse);
    expect(rig.fake.tmdb, hasLength(1));
    await pumpEventQueue();
    expect(rig.fake.asked, [a.id, b.id]);
    // The same build and fan-out, and its sections kept.
    expect(identical(rig.notifier.debugFanOut, fanOut), isTrue);
    expect(_titles(rig.last), ['Dune']);
    expect(errors, isEmpty);
  });

  test('a listener coming back resumes it with the view\'s newest value, '
      'whatever Riverpod replays', () async {
    // The view listened to by the app's others too: the holder hears each
    // value while away, and its return goes on from the newest.
    final kept = _Rig(lanes: _oneSlot)..show();
    final a = skyEntry('pkg-a');
    final b = skyEntry('pkg-b');
    final c = skyEntry('pkg-c');
    final d = skyEntry('pkg-d');
    await kept.give([a, b, c]);
    kept.notifier.submit('dune');
    expect(kept.fake.asked, [a.id]);
    kept.leave();
    // c leaves, then d joins: c's waiting call is withdrawn, its section cut
    // short in its place, and d's section, right after b, waits; nothing is
    // asked.
    await kept.give([a, b]);
    await kept.give([a, b, d]);
    expect(_statuses(kept.last), [
      (a.id, SearchSectionStatus.searching),
      (b.id, SearchSectionStatus.searching),
      (d.id, SearchSectionStatus.searching),
      (c.id, SearchSectionStatus.cutShort),
    ]);
    expect(kept.fake.asked, [a.id]);
    kept.show();
    await pumpEventQueue();
    kept.fake.searchOf(a).answer(['Dune']);
    await pumpEventQueue();
    kept.fake.searchOf(b).answer(['Dune']);
    await pumpEventQueue();
    expect(kept.fake.asked, [a.id, b.id, d.id], reason: 'c is never asked');
    expect(_statusOf(kept.last, c), SearchSectionStatus.cutShort);

    // No listener of the app's others: the holder's own container-level
    // listen still keeps the view active, and Riverpod neither pauses its
    // stream nor replays it at the return (Ruling 3G-46). Each value is heard
    // as it comes, while away, and nothing is asked until the return, which
    // goes on from the newest.
    final alone = _Rig(viewKept: false)..show();
    await alone.give([a]);
    alone.notifier.submit('dune');
    alone.leave();
    await alone.give([a, nuvioEntry]);
    await alone.give([a, b, nuvioEntry]);
    expect(_statuses(alone.last), [
      (a.id, SearchSectionStatus.searching),
      (b.id, SearchSectionStatus.searching),
      (kNuvioSectionId, SearchSectionStatus.searching),
    ]);
    expect(alone.fake.asked, [a.id]);
    expect(alone.fake.tmdb, isEmpty);
    alone.show();
    await pumpEventQueue();
    expect(_statuses(alone.last), [
      (a.id, SearchSectionStatus.searching),
      (b.id, SearchSectionStatus.searching),
      (kNuvioSectionId, SearchSectionStatus.searching),
    ]);
    expect(alone.fake.asked, [a.id, b.id]);
    expect(alone.fake.tmdb, hasLength(1));
  });

  test('the holder keeps the view active itself: with no other listener, a '
      'provider removed while Search is away is withdrawn before the return, '
      'and nothing is sent to it', () async {
    // No listener of the case's own on the view: the holder's alone.
    final rig = _Rig(viewKept: false)..show();
    final a = skyEntry('pkg-a');
    final b = skyEntry('pkg-b');
    await rig.give([a, b, nuvioEntry]);
    rig.leave();
    await pumpEventQueue();
    expect(rig.viewEvents, isEmpty, reason: 'the view stays active');

    // A submit while away: its fan-out paused, a's and b's calls waiting at
    // the pacer, and Nuvio's request held.
    rig.notifier.submit('dune');
    await pumpEventQueue();
    expect(rig.fake.searches, isEmpty);
    expect(rig.fake.tmdb, isEmpty);

    // b and Nuvio leave the view while Search is away: the holder hears it,
    // and their asks are withdrawn, their sections cut short, before the
    // return.
    await rig.give([a]);
    expect(_statuses(rig.last), [
      (a.id, SearchSectionStatus.searching),
      (b.id, SearchSectionStatus.cutShort),
      (kNuvioSectionId, SearchSectionStatus.cutShort),
    ]);

    // The return: a alone is asked; nothing is sent to b, or to TMDB.
    rig.show();
    await pumpEventQueue();
    expect(rig.fake.asked, [a.id]);
    expect(rig.fake.tmdb, isEmpty);
    rig.fake.searchOf(a).answer(['Dune']);
    await pumpEventQueue();
    expect(rig.fake.asked, [a.id]);
    expect(rig.fake.tmdb, isEmpty);
    expect(_statuses(rig.last), [
      (a.id, SearchSectionStatus.results),
      (b.id, SearchSectionStatus.cutShort),
      (kNuvioSectionId, SearchSectionStatus.cutShort),
    ]);
  });

  test(
    'a read of the holder while nothing listens starts no waiting call',
    () async {
      final rig = _Rig(lanes: _oneSlot)..show();
      final a = skyEntry('pkg-a');
      final b = skyEntry('pkg-b');
      await rig.give([a, b]);
      rig.notifier.submit('dune');
      final fanOut = rig.notifier.debugFanOut!;
      rig.leave();
      // While away, Nuvio's request is held and b waits behind a, which lands.
      await rig.give([a, b, nuvioEntry]);
      rig.fake.searchOf(a).answer(['Dune']);
      await pumpEventQueue();
      expect(rig.fake.asked, [a.id]);
      expect(rig.fake.tmdb, isEmpty);

      // A read: a momentary listen, which resumes and cancels the holder
      // within the one call. It gives the kept sections, and through the next
      // microtask, and after, nothing starts.
      final read = rig.container.read(searchResultsProvider);
      expect(_titles(read), ['Dune']);
      await Future<void>.microtask(() {});
      expect(rig.fake.asked, [a.id]);
      expect(rig.fake.tmdb, isEmpty);
      expect(fanOut.debugPacer.paused, isTrue);
      await pumpEventQueue();
      expect(rig.fake.asked, [a.id]);
      expect(rig.fake.tmdb, isEmpty);

      // A read of its notifier is one too.
      rig.container.read(searchResultsProvider.notifier);
      await Future<void>.microtask(() {});
      await pumpEventQueue();
      expect(rig.fake.asked, [a.id]);
      expect(rig.fake.tmdb, isEmpty);
      expect(fanOut.debugPacer.paused, isTrue);
    },
  );

  testWidgets('a page pushed over a screen that watches a listening '
      'controller pauses the holder, and the pop resumes it', (tester) async {
    final search = _Search(tester, lanes: _oneSlot);
    await search.show();
    final a = skyEntry('pkg-a');
    final b = skyEntry('pkg-b');
    await search.give([a, b]);
    search.notifier.submit('dune');
    final fanOut = search.notifier.debugFanOut!;
    expect(fanOut.debugPacer.paused, isFalse);
    expect(search.fake.asked, [a.id]);

    // A page covers Search: the screen's watch pauses, the controller goes
    // inactive and deactivates its listen, and the holder pauses its
    // fan-out.
    await search.push();
    expect(fanOut.debugPacer.paused, isTrue);
    search.fake.searchOf(a).answer(['Dune']);
    await tester.pump();
    expect(search.fake.asked, [a.id], reason: 'b waits under the page');
    // The covered controller hears a's answer: its listen is deactivated,
    // not paused.
    expect(_titles(search.heard.last), ['Dune']);

    // The pop: the holder resumes a microtask on, its sections kept, and b
    // is asked.
    await search.pop();
    expect(fanOut.debugPacer.paused, isFalse);
    expect(search.fake.asked, [a.id, b.id]);
    expect(identical(search.notifier.debugFanOut, fanOut), isTrue);
    expect(_titles(search.heard.last), ['Dune']);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'after a drop, a listener that comes back by reactivation (a pushed page '
    'popped) rebuilds the holder watched: a submit asks at once, and a '
    'critical warning marks the drop due',
    (tester) async {
      final search = _Search(tester);
      await search.show();
      final a = skyEntry('pkg-a');
      await search.give([a]);
      search.notifier.submit('dune');
      final first = search.fake.searchOf(a);

      // A page covers Search, and a critical warning comes under it: the
      // holder drops at once, and the covered controller hears it.
      await search.push();
      search.warn(MemoryPressureLevel.critical);
      expect(search.heard.last, same(SearchResultsState.droppedState));
      expect(search.notifier.debugFanOut, isNull);
      expect(first.scope.isCancelled, isTrue);
      await tester.pump();
      expect(
        search.heard.last,
        same(SearchResultsState.droppedState),
        reason: 'nothing builds it again under the page',
      );

      // The pop: the controller's listen comes back by reactivation, and
      // rebuilds the holder under it, with no onResume and no new listener.
      await search.pop();
      expect(search.heard.last, const SearchResultsState());

      // The new build reads watched: a submit's fan-out is made unpaused,
      // and its call is asked at once, with no resume.
      search.notifier.submit('arrival');
      final second = search.notifier.debugFanOut!;
      expect(second.debugPacer.paused, isFalse);
      expect(search.fake.searchOf(a).query, 'arrival');
      await tester.pump();
      expect(
        [for (final asked in search.fake.searches) asked.query],
        ['dune', 'arrival'],
      );
      search.fake.searchOf(a).answer(['Arrival']);
      await tester.pump();
      final shown = search.heard.last;
      expect(_titles(shown), ['Arrival']);

      // A critical warning while Search shows marks the drop due: the state
      // stays as it was, and no dropped state is told.
      final warned = search.heard.length;
      search.warn(MemoryPressureLevel.critical);
      await tester.pump();
      expect(search.heard.skip(warned), isEmpty);
      expect(search.heard.last, same(shown));
      expect(identical(search.notifier.debugFanOut, second), isTrue);

      // The listener goes as a page covers Search: then the drop.
      await search.push();
      expect(search.heard.skip(warned), [
        same(SearchResultsState.droppedState),
      ]);
      expect(search.notifier.debugFanOut, isNull);

      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'after a drop under a covering page, a rebuild of the covered screen and '
    'a kept query run before the pop: the pop resumes the fan-out, which asks',
    (tester) async {
      final search = _Search(tester);
      await search.show();
      final a = skyEntry('pkg-a');
      await search.give([a]);
      search.notifier.submit('dune');
      expect(search.fake.searches, hasLength(1));

      // A page covers Search, and a critical warning under it drops the
      // holder at once.
      await search.push();
      search.warn(MemoryPressureLevel.critical);
      expect(search.heard.last, same(SearchResultsState.droppedState));
      await tester.pump();
      expect(search.heard.last, same(SearchResultsState.droppedState));

      // The covered screen rebuilds (a rotation): its paused watch reads the
      // controller, whose listen builds the holder again under the page,
      // while nothing watches it and with no listener change. The covered
      // controller hears the empty state, and runs its kept query once the
      // frame ends, since no provider may change while widgets build: before
      // the frame's microtasks. Its fan-out is made paused, and nothing is
      // asked.
      final told = search.heard.length;
      tester.binding.addPostFrameCallback(
        (_) => search.notifier.submit('dune'),
      );
      await search.rotate();
      expect(search.heard.skip(told).first, const SearchResultsState());
      expect(search.heard.last.query, 'dune');
      final fanOut = search.notifier.debugFanOut!;
      expect(fanOut.debugPacer.paused, isTrue);
      await tester.pump();
      expect(
        search.fake.searches,
        hasLength(1),
        reason: 'nothing is asked under the page',
      );

      // The pop: the holder resumes the fan-out a microtask on, and the kept
      // query asks.
      await search.pop();
      expect(
        [for (final asked in search.fake.searches) asked.query],
        ['dune', 'dune'],
      );
      expect(fanOut.debugPacer.paused, isFalse);
      expect(identical(search.notifier.debugFanOut, fanOut), isTrue);

      await tester.pumpWidget(const SizedBox());
    },
  );

  test('the holder outlives its last listener and gives the same sections to '
      'the next', () async {
    final rig = _Rig()..show();
    final a = skyEntry('pkg-a');
    final b = skyEntry('pkg-b');
    await rig.give([a, b]);
    rig.notifier.submit('dune');
    rig.fake.searchOf(a).answer(['Dune', 'Dune: Part Two']);
    await pumpEventQueue();
    final kept = rig.last;
    final fanOut = rig.notifier.debugFanOut!;

    // Its last listener goes: the keep-alive holder stays.
    rig.leave();
    await pumpEventQueue();
    expect(rig.container.read(searchResultsProvider.exists), isTrue);

    // The next listener is given the same state, sections and fan-out, and
    // nothing is asked again.
    final given = <SearchResultsState>[];
    rig.container.listen<SearchResultsState>(
      searchResultsProvider,
      (_, next) => given.add(next),
      fireImmediately: true,
    );
    expect(given, [same(kept)]);
    await pumpEventQueue();
    expect(given, [same(kept)]);
    expect(rig.last, same(kept));
    expect(identical(rig.notifier.debugFanOut, fanOut), isTrue);
    expect(rig.fake.asked, [a.id, b.id]);
    expect(_titles(kept), ['Dune', 'Dune: Part Two']);
  });

  test('a critical warning while nothing listens drops at once: '
      'droppedState, the fan-out cancelled, no hit held', () async {
    final rig = _Rig()..show();
    final a = skyEntry('pkg-a');
    final b = csEntry('plug-b', provider: 'Prov B');
    await rig.give([a, b, nuvioEntry]);
    rig.notifier.submit('dune');
    rig.fake.searchOf(a).answer(['Dune']);
    await pumpEventQueue();
    final fanOut = rig.notifier.debugFanOut!;
    final running = rig.fake.searchOf(b);
    final tmdb = rig.fake.tmdb.single;
    expect(_titles(rig.last), ['Dune']);
    rig.leave();
    await pumpEventQueue();
    final told = rig.heard.length;

    rig.warn(MemoryPressureLevel.critical);
    // At once: the dropped state told, no section in it, the fan-out
    // cancelled with every scope it made, and none held.
    expect(rig.heard.skip(told), [same(SearchResultsState.droppedState)]);
    expect(rig.last.sections, isEmpty);
    expect(rig.last.dropped, isTrue);
    expect(rig.notifier.debugFanOut, isNull);
    expect(running.scope.isCancelled, isTrue);
    expect(tmdb.scope.isCancelled, isTrue);
    for (final system in [
      ExtensionSystem.skystream,
      ExtensionSystem.cloudstream,
      ExtensionSystem.nuvio,
    ]) {
      expect(fanOut.debugSystemScope(system)!.isCancelled, isTrue);
    }

    // What still ran lands on nothing: no hit comes back, and nothing
    // builds the holder again while nothing listens.
    running.answer(['Dune']);
    tmdb.answer(['Dune']);
    await pumpEventQueue();
    expect(rig.heard.skip(told), [same(SearchResultsState.droppedState)]);
    expect(rig.notifier.debugFanOut, isNull);
  });

  test('a critical warning while listened to drops once the listener goes; '
      'a background warning drops nothing', () async {
    final rig = _Rig()..show();
    final a = skyEntry('pkg-a');
    await rig.give([a]);
    rig.notifier.submit('dune');
    rig.fake.searchOf(a).answer(['Dune']);
    await pumpEventQueue();
    final kept = rig.last;
    final fanOut = rig.notifier.debugFanOut!;

    // A background warning drops nothing, listened to or not.
    rig.warn(MemoryPressureLevel.background);
    rig.leave();
    rig.warn(MemoryPressureLevel.background);
    await pumpEventQueue();
    expect(rig.last, same(kept));
    expect(identical(rig.notifier.debugFanOut, fanOut), isTrue);

    // Listened to again, a critical warning drops nothing yet.
    rig.show();
    await pumpEventQueue();
    final told = rig.heard.length;
    rig.warn(MemoryPressureLevel.critical);
    await pumpEventQueue();
    expect(rig.heard.skip(told), isEmpty);
    expect(rig.last, same(kept));
    expect(identical(rig.notifier.debugFanOut, fanOut), isTrue);

    // Its listener goes: the drop runs a microtask on, since a lifecycle
    // callback may set no state.
    rig.leave();
    expect(rig.heard.skip(told), isEmpty);
    await Future<void>.microtask(() {});
    expect(rig.heard.skip(told), [same(SearchResultsState.droppedState)]);
    expect(rig.notifier.debugFanOut, isNull);
  });

  test("the holder's view listen ends with its build: after a drop the view "
      'has no listener left, and the next build listens again', () async {
    // No listener of the case's own on the view: the holder's alone.
    final rig = _Rig(viewKept: false)..show();
    final a = skyEntry('pkg-a');
    await rig.give([a]);
    rig.notifier.submit('dune');
    rig.leave();
    await pumpEventQueue();
    expect(rig.viewEvents, isEmpty, reason: 'kept active while away');

    // The drop disposes the build, which closes its listen: the view's last.
    rig.warn(MemoryPressureLevel.critical);
    expect(rig.last, same(SearchResultsState.droppedState));
    expect(rig.viewEvents, ['cancel']);

    // The next listener builds the holder again, whose listen takes the view
    // up again, as it stands.
    rig.show();
    await pumpEventQueue();
    expect(rig.viewEvents, ['cancel', 'resume']);
    expect(rig.last, const SearchResultsState());
    rig.notifier.submit('dune');
    expect(rig.fake.asked, [a.id, a.id]);
  });

  test('a drop in the turn of a build made while nothing listens stays '
      'dropped: the priming builds nothing again', () async {
    final rig = _Rig();
    final a = skyEntry('pkg-a');
    await rig.give([a]);

    // A read of the notifier builds the holder while nothing listens, and a
    // critical warning drops it in the same turn, before the build's
    // microtask runs.
    rig.notifier.submit('dune');
    rig.warn(MemoryPressureLevel.critical);
    expect(rig.last, same(SearchResultsState.droppedState));
    final told = rig.heard.length;

    // The microtask finds the build closed, and listens to nothing: nothing
    // builds the holder again while nothing listens.
    await pumpEventQueue();
    expect(rig.heard.skip(told), isEmpty);
    expect(rig.fake.searches, isEmpty);

    // The next listener builds it again.
    rig.show();
    await pumpEventQueue();
    expect(rig.last, const SearchResultsState());
  });

  test("a submit after the holder's build was disposed, before anything "
      'builds it again, makes no fan-out and tells nothing', () async {
    final rig = _Rig()..show();
    // The notifier, kept from before, as the search screen's controller
    // keeps it: a read of it after the disposal would build the holder again.
    final notifier = rig.notifier;
    final a = skyEntry('pkg-a');
    await rig.give([a]);
    rig.leave();
    await pumpEventQueue();

    // The build disposed while nothing listens, as an invalidate does:
    // Riverpod builds it again only for a listener or a read.
    rig.container.invalidate(searchResultsProvider);
    final told = rig.heard.length;
    notifier.submit('dune');
    await pumpEventQueue();
    expect(rig.heard, hasLength(told));
    expect(rig.fake.searches, isEmpty);
    expect(notifier.debugFanOut, isNull);

    // The next listener builds it again, empty, and its submit asks.
    rig.show();
    await pumpEventQueue();
    expect(rig.last, const SearchResultsState());
    notifier.submit('dune');
    expect(rig.fake.asked, [a.id]);
  });

  test('the generation only grows, across a drop and a rebuild', () async {
    final rig = _Rig()..show();
    final a = skyEntry('pkg-a');
    await rig.give([a]);
    rig.notifier.submit('one');
    final one = rig.last.generation;
    rig.notifier.submit('two');
    final two = rig.last.generation;
    expect(two, greaterThan(one));

    // A drop while away, then the next listener builds the holder again.
    rig
      ..leave()
      ..warn(MemoryPressureLevel.critical);
    expect(rig.last, same(SearchResultsState.droppedState));
    rig.show();
    await pumpEventQueue();
    expect(rig.last, const SearchResultsState());
    rig.notifier.submit('three');
    final three = rig.last.generation;
    expect(three, greaterThan(two));

    // Another container's holder goes on from it: one counter for every
    // build.
    final other = _Rig()..show();
    await other.give([a]);
    other.notifier.submit('four');
    expect(other.last.generation, greaterThan(three));
  });

  test(
    'no subscription to changes while nothing listens to the holder',
    () async {
      // Riverpod reports what a lifecycle callback throws to the zone its
      // container was made in: this one keeps it.
      final errors = <Object>[];
      final rig = _Rig(errors: errors)..show();
      final a = skyEntry('com.made.up.alpha');
      final b = skyEntry('com.made.up.beta');
      await rig.give([a, b]);
      final checks = rig.checks
        ..put(
          _check('one.site.test', HostCheckState.needsPerson, _after(1), {
            _sourceOf(a),
            _sourceOf(b),
          }),
        );
      withClock(Clock.fixed(_at), () => rig.notifier.submit('dune'));
      expect(rig.fake.asked, [a.id, b.id]);
      rig.fake
          .searchOf(a)
          .fail(ExtensionNeedsPerson(a.plugin, 'one.site.test'));
      await pumpEventQueue();
      expect(checks.listening, 1);
      expect(checks.log, ['listen', 'since']);

      // Search goes: the listen ends at once, at onCancel, and nothing is
      // reported.
      rig.leave();
      expect(checks.listening, 0);
      expect(checks.log, ['listen', 'since', 'cancel']);

      // While away, a change, and b failing for the check, are neither
      // listened to nor read: the rows are made of the last read.
      checks.emit();
      rig.fake
          .searchOf(b)
          .fail(ExtensionNeedsPerson(b.plugin, 'one.site.test'));
      await pumpEventQueue();
      expect(checks.listening, 0);
      expect(checks.log, ['listen', 'since', 'cancel']);
      expect(_statusOf(rig.last, b), SearchSectionStatus.failed);
      expect(rig.last.checks, [
        SearchCheck(
          host: 'one.site.test',
          state: HostCheckState.needsPerson,
          sectionIds: {a.id, b.id},
        ),
      ]);
      expect(errors, isEmpty);
    },
  );

  test("the return's microtask subscribes to changes again and reads since "
      'once; the onResume callback subscribes to nothing', () async {
    final errors = <Object>[];
    final rig = _Rig(errors: errors)..show();
    final a = skyEntry('com.made.up.alpha');
    await rig.give([a]);
    final checks = rig.checks
      ..put(
        _check('one.site.test', HostCheckState.needsPerson, _after(1), {
          _sourceOf(a),
        }),
      );
    withClock(Clock.fixed(_at), () => rig.notifier.submit('dune'));
    rig.fake.searchOf(a).fail(ExtensionNeedsPerson(a.plugin, 'one.site.test'));
    await pumpEventQueue();
    rig.leave();
    expect(checks.log, ['listen', 'since', 'cancel']);

    // While away, the host clears elsewhere: nothing hears it.
    checks
      ..put(
        _check('one.site.test', HostCheckState.cleared, _after(2), {
          _sourceOf(a),
        }),
      )
      ..emit();
    await pumpEventQueue();
    expect(checks.log, ['listen', 'since', 'cancel']);
    expect(rig.fake.asked, [a.id]);

    // Search comes back. Within the onResume callback nothing is listened to
    // or read.
    rig.show();
    expect(checks.listening, 0);
    expect(checks.log, ['listen', 'since', 'cancel']);
    expect(errors, isEmpty);

    // A microtask on: the changes are listened to again, then read once,
    // from the submit.
    await Future<void>.microtask(() {});
    expect(checks.listening, 1);
    expect(checks.log, ['listen', 'since', 'cancel', 'listen', 'since']);
    expect(checks.readTimes, [_at, _at]);

    // The host cleared: a runs again, its row cleared while it runs.
    await pumpEventQueue();
    expect(rig.fake.asked, [a.id, a.id]);
    expect(rig.last.checks, [
      SearchCheck(
        host: 'one.site.test',
        state: HostCheckState.cleared,
        sectionIds: {a.id},
        searchingAgain: true,
      ),
    ]);
    expect(checks.log, ['listen', 'since', 'cancel', 'listen', 'since']);
    expect(errors, isEmpty);
  });

  test(
    'a read of the holder while nothing listens subscribes to nothing',
    () async {
      final errors = <Object>[];
      final rig = _Rig(errors: errors);
      final checks = rig.checks;

      // A build made by a read while nothing listens, then its priming, whose
      // listen brings a return and whose close a leave with no listen to the
      // changes to end: nothing is listened to, read or thrown.
      rig.container.read(searchResultsProvider);
      await pumpEventQueue();
      expect(checks.log, isEmpty);
      expect(errors, isEmpty);

      // A query whose section waits on a check, while Search shows; then
      // Search goes.
      rig.show();
      final a = skyEntry('com.made.up.alpha');
      await rig.give([a]);
      checks.put(
        _check('one.site.test', HostCheckState.needsPerson, _after(1), {
          _sourceOf(a),
        }),
      );
      withClock(Clock.fixed(_at), () => rig.notifier.submit('dune'));
      rig.fake
          .searchOf(a)
          .fail(ExtensionNeedsPerson(a.plugin, 'one.site.test'));
      await pumpEventQueue();
      expect(checks.log, ['listen', 'since']);
      rig.leave();
      expect(checks.log, ['listen', 'since', 'cancel']);

      // Reads of the holder and of its notifier, each a momentary listen:
      // nothing is listened to or read, then or after their returns'
      // microtasks, and the rows are the last read's.
      final rows = rig.container.read(searchResultsProvider).checks;
      rig.container.read(searchResultsProvider.notifier);
      expect(checks.listening, 0);
      await Future<void>.microtask(() {});
      await pumpEventQueue();
      expect(checks.listening, 0);
      expect(checks.log, ['listen', 'since', 'cancel']);
      expect(rows, [
        SearchCheck(
          host: 'one.site.test',
          state: HostCheckState.needsPerson,
          sectionIds: {a.id},
        ),
      ]);
      expect(rig.container.read(searchResultsProvider).checks, rows);
      expect(errors, isEmpty);
    },
  );
}

/// The lanes of every case unless it says otherwise: two JavaScript slots,
/// one CloudStream slot.
const _lanes = LaneLimits(js: 2, cloudstream: 1, http: 4);

/// One JavaScript slot, so that a second SkyStream call waits for the first.
const _oneSlot = LaneLimits(js: 1, cloudstream: 1, http: 4);

/// A keep-alive provider whose `onResume` reads another, as no lifecycle
/// callback may: the premise of the callback case.
final _readsInOnResume = Provider<int>((ref) {
  ref.onResume(() => ref.read(_read));
  return 0;
});

final _read = Provider<int>((ref) => 1);

/// The overrides of a case's container: [sources], the views of [views],
/// whose provider notes in [viewEvents] each time its last active listener
/// goes ('cancel') and one comes back ('resume'), a scheduler of [lanes],
/// [bus], and [checks] as the app's host checks.
List<Override> _overrides({
  required SearchSources sources,
  required Stream<SearchableProviders> views,
  required LaneLimits lanes,
  required MemoryPressureBus bus,
  required HostChecks checks,
  List<String>? viewEvents,
}) => [
  searchSourcesProvider.overrideWithValue(sources),
  searchableProvidersProvider.overrideWith((ref) {
    if (viewEvents != null) {
      ref
        ..onCancel(() => viewEvents.add('cancel'))
        ..onResume(() => viewEvents.add('resume'));
    }
    return views;
  }),
  extensionSchedulerProvider.overrideWith((ref) {
    final scheduler = LaneScheduler(limits: lanes);
    ref.onDispose(scheduler.close);
    return scheduler;
  }),
  memoryPressureBusProvider.overrideWithValue(bus),
  hostChecksProvider.overrideWithValue(checks),
];

/// A plain case's container: the holder over [fake], the views the case gives
/// ([give]), listened to by a container-level listener of the case's own
/// unless [viewKept] is false, a scheduler of [lanes], a memory-pressure bus
/// of the case's own, and [checks] as the app's host checks. Made in a zone
/// that keeps what Riverpod reports in [errors], when given. Each state the
/// holder gives is heard in [heard], and the view's comings and goings are in
/// [viewEvents]. Search shows while the case's own listener holds ([show]),
/// until it goes ([leave]).
final class _Rig {
  _Rig({LaneLimits lanes = _lanes, bool viewKept = true, List<Object>? errors})
    : bus = _bus() {
    final views = _views;
    addTearDown(views.close);
    ProviderContainer make() => ProviderContainer.test(
      overrides: _overrides(
        sources: fake,
        views: views.stream,
        lanes: lanes,
        bus: bus,
        checks: checks,
        viewEvents: viewEvents,
      ),
    );
    container = errors == null
        ? make()
        : runZonedGuarded(make, (error, _) => errors.add(error))!;
    container.listen<SearchResultsState>(
      searchResultsProvider,
      (_, next) => heard.add(next),
      weak: true,
    );
    if (viewKept) container.listen(searchableProvidersProvider, (_, _) {});
  }

  final fake = FakeSearchSources();
  final MemoryPressureBus bus;
  final _views = StreamController<SearchableProviders>.broadcast();
  late final ProviderContainer container;

  /// The app's host checks, as the case sets them.
  final checks = FakeSearchHostChecks();

  /// Every state the holder gave, in order.
  final heard = <SearchResultsState>[];

  /// Each time the view's last active listener went ('cancel'), and one came
  /// back ('resume'), in order.
  final viewEvents = <String>[];

  ProviderSubscription<SearchResultsState>? _screen;

  /// The holder's notifier, read once: the same across its builds.
  late final SearchResults notifier = container.read(
    searchResultsProvider.notifier,
  );

  /// The last state the holder gave.
  SearchResultsState get last => heard.last;

  /// Search shows: an active listener.
  void show() => _screen = container.listen<SearchResultsState>(
    searchResultsProvider,
    (_, _) {},
  );

  /// Search goes, as a tab switch disposes its controller.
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

/// A widget case's Search: the screen, the first route of a navigator,
/// watches [controller], an auto-dispose provider that listens to the holder
/// as the search screen's controller does, and keeps what it hears in
/// [heard]. The screen reads its size, the navigator's [size], so a rotation
/// rebuilds it, covered or not. The views listened to by a container-level
/// listener, as the app's others listen.
final class _Search {
  _Search(this.tester, {LaneLimits lanes = _lanes}) : bus = _bus() {
    final views = _views;
    addTearDown(views.close);
    addTearDown(size.dispose);
    container = ProviderContainer.test(
      overrides: _overrides(
        sources: fake,
        views: views.stream,
        lanes: lanes,
        bus: bus,
        checks: FakeSearchHostChecks(),
      ),
    );
    container.listen(searchableProvidersProvider, (_, _) {});
    controller = Provider.autoDispose<void>((ref) {
      ref.listen<SearchResultsState>(
        searchResultsProvider,
        (_, next) => heard.add(next),
        fireImmediately: true,
      );
    });
  }

  final WidgetTester tester;
  final fake = FakeSearchSources();
  final MemoryPressureBus bus;
  final _views = StreamController<SearchableProviders>.broadcast();
  late final ProviderContainer container;
  late final Provider<void> controller;
  final _navigator = GlobalKey<NavigatorState>();

  /// The navigator's size, which the screen reads: a phone held upright.
  final size = ValueNotifier(const Size(400, 800));

  /// Every state the controller heard, in order.
  final heard = <SearchResultsState>[];

  /// The holder's notifier, read once Search shows: the same across its
  /// builds.
  late final SearchResults notifier = container.read(
    searchResultsProvider.notifier,
  );

  /// Search shows.
  Future<void> show() async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: ValueListenableBuilder<Size>(
            valueListenable: size,
            builder: (_, value, navigator) => MediaQuery(
              data: MediaQueryData(size: value),
              child: navigator!,
            ),
            child: Navigator(
              key: _navigator,
              onGenerateRoute: (_) => _page(_SearchScreen(controller)),
            ),
          ),
        ),
      ),
    );
  }

  /// The device turns, and the frame that follows ends.
  Future<void> rotate() async {
    size.value = size.value.flipped;
    await tester.pump();
  }

  /// The view of [entries] comes.
  Future<void> give(List<SearchableProvider> entries) async {
    _views.add(viewOf(entries));
    await tester.pump();
  }

  /// A page is pushed over Search, and its push ends.
  Future<void> push() async {
    unawaited(_navigator.currentState!.push(_page(const SizedBox())));
    await tester.pump();
    await tester.pump();
  }

  /// The page is popped, and its pop ends.
  Future<void> pop() async {
    _navigator.currentState!.pop();
    await tester.pump();
    await tester.pump();
  }

  /// Tells [bus] a warning at [level], with talker's line kept off the
  /// console.
  void warn(MemoryPressureLevel level) => _quietly(() => bus.emit(level));
}

/// A route of [child] that comes and goes with no transition.
PageRouteBuilder<void> _page(Widget child) => PageRouteBuilder<void>(
  pageBuilder: (_, _, _) => child,
  transitionDuration: Duration.zero,
  reverseTransitionDuration: Duration.zero,
);

/// The search screen as the holder sees it: a widget that reads its size, as
/// a layout does, and watches its controller.
final class _SearchScreen extends ConsumerWidget {
  const _SearchScreen(this.controller);

  final Provider<void> controller;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    MediaQuery.sizeOf(context);
    ref.watch(controller);
    return const SizedBox();
  }
}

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

/// The titles of [state]'s first section.
List<String> _titles(SearchResultsState state) => [
  for (final hit in state.sections.first.hits) hit.title,
];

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
