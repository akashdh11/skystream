// Home's feed when nothing comes (plan 3I, decisions 22 and 23): a load that
// landed nothing asks the device whether it has a connection before it ends,
// and a site's check in the way of a load shows while it runs and once the load
// ended on it. Every provider, host and title is made up.
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_extensions/sky_extensions.dart'
    show
        ExtensionCancelled,
        ExtensionFailed,
        ExtensionFailure,
        ExtensionNeedsPerson,
        ExtensionTimedOut;
import 'package:skystream/common/data/data_providers.dart'
    show homeSnapshotStoreProvider;
import 'package:skystream/common/extensions/failure_reason.dart';
import 'package:skystream/common/extensions/host_checks.dart'
    show HostCheck, HostCheckState, checkSourceOfProvider;
import 'package:skystream/common/home/home_check.dart';
import 'package:skystream/common/home/home_choice.dart';
import 'package:skystream/common/home/home_feed.dart';
import 'package:skystream/common/home/home_providers.dart';
import 'package:skystream/common/home/home_sources.dart';
import 'package:skystream/common/net/offline_probe.dart';

import '../../support/fake_connection.dart';
import 'support/feed_helpers.dart';
import 'support/home_fakes.dart';

/// A case's Home: [provider] chosen and ready, with [saved] stored first, its
/// load asked, on [device], with [checks].
final class _Home {
  _Home._(this.container, this.sources, this.views, this.states);

  final ProviderContainer container;
  final FakeHomeSources sources;
  final StreamController<HomeProviders> views;

  /// Each state the feed gave, in order.
  final List<HomeFeedState> states;

  static Future<_Home> open(
    WidgetTester tester, {
    HomeProvider provider = alphaBase,
    List<HomeProvider> listed = const [alphaBase],
    List<HomeSection> saved = const [],
    FakeConnection? device,
    FakeHostChecks? checks,
  }) async {
    final sources = FakeHomeSources();
    final views = homeViews();
    final container = homeContainer(
      preferences: await chosen(provider),
      sources: sources,
      checks: checks,
      providers: views.stream,
      overrides: [
        offlineProbeProvider.overrideWithValue(
          OfflineProbe(check: (device ?? FakeConnection()).check),
        ),
      ],
    );
    if (saved.isNotEmpty) {
      await tester.runAsync(
        () => container
            .read(homeSnapshotStoreProvider)
            .save(snapshotOf(provider, saved)),
      );
    }
    final home = _Home._(container, sources, views, listenToFeed(container));
    views.add(HomeProviders(listed));
    await settle(tester);
    return home;
  }

  HomeFeed get feed => container.read(homeFeedProvider.notifier);

  HomeFeedShown get shown => states.last as HomeFeedShown;

  /// What the load asked last comes to, with nothing landed.
  Future<void> fails(WidgetTester tester, [ExtensionFailure? failure]) async {
    failure == null ? sources.close() : sources.fail(failure);
    await settle(tester);
  }
}

void main() {
  /// The checks' source of [provider]'s requests.
  String sourceOf(HomeProvider provider) =>
      checkSourceOfProvider(provider.plugin, provider.provider);

  HostCheck check(
    String host,
    HostCheckState state, {
    DateTime? at,
    String? elsewhere,
    Set<String>? sources,
  }) => HostCheck(
    host: host,
    state: state,
    since: at ?? ten,
    metAt: at ?? ten,
    elsewhere: elsewhere,
    sources: sources ?? {sourceOf(alphaBase)},
  );

  group('No connection:', () {
    feedTest('a load that landed nothing is offline, whether its calls failed, '
        'hid it, or met a check', (tester) async {
      for (final failure in [
        ExtensionFailed(alphaBase.plugin, 'TypeError: fetch failed'),
        ExtensionTimedOut(alphaBase.plugin, const Duration(seconds: 90)),
        ExtensionNeedsPerson(alphaBase.plugin, 'site.test'),
        null,
      ]) {
        final device = FakeConnection()..offline = true;
        final checks = FakeHostChecks();
        if (failure is ExtensionNeedsPerson) {
          checks.checks.add(check('site.test', HostCheckState.needsPerson));
        }
        final home = await _Home.open(tester, device: device, checks: checks);
        await home.fails(tester, failure);
        expect(home.shown.phase, HomeFeedPhase.failed, reason: '$failure');
        expect(home.shown.failure, FailureReason.offline, reason: '$failure');
        expect(home.shown.check, isNull, reason: '$failure');
        expect(home.shown.fetchedAt, isNull, reason: '$failure');
        expect(device.asks, 1, reason: '$failure');
      }
    });

    feedTest('saved rows stay under it, and a Retry asks anew once the '
        'connection is back', (tester) async {
      final device = FakeConnection()..offline = true;
      final saved = [storedSection('A', alphaBase)];
      final home = await _Home.open(tester, saved: saved, device: device);
      expect(home.shown.sections, saved);
      await home.fails(tester);
      expect(home.shown.failure, FailureReason.offline);
      expect(home.shown.sections, saved);

      device.offline = false;
      home.feed.retry();
      await settle(tester);
      expect(home.shown.phase, HomeFeedPhase.loading);
      await home.fails(tester, ExtensionFailed(alphaBase.plugin, 'broke'));
      expect(home.shown.failure, FailureReason.other);
      expect(home.shown.sections, saved);
      expect(device.asks, 4, reason: 'as each load began, and as it ended');
    });

    feedTest("the load shows as loading until the answer, and a refresh's "
        'spinner turns until then', (tester) async {
      final device = FakeConnection()..holds = true;
      final home = await _Home.open(tester, device: device);
      var refreshed = false;
      unawaited(home.feed.refresh().then((_) => refreshed = true));
      final before = home.states.length;
      await home.fails(tester, ExtensionFailed(alphaBase.plugin, 'broke'));
      expect(home.states, hasLength(before));
      expect(home.shown.phase, HomeFeedPhase.loading);
      expect(refreshed, isFalse);
      expect(device.asks, 1);

      device.land(offline: true);
      await settle(tester);
      expect(home.shown.failure, FailureReason.offline);
      expect(refreshed, isTrue);
    });

    feedTest('an answer that comes after a Retry, a new pick or a tab left is '
        "nobody's", (tester) async {
      final device = FakeConnection()..holds = true;
      final home = await _Home.open(
        tester,
        listed: const [alphaBase, homeCs],
        device: device,
      );
      await home.fails(tester, ExtensionFailed(alphaBase.plugin, 'broke'));
      home.feed.retry();
      await settle(tester);
      expect(home.sources.calls, hasLength(2));
      device.land(offline: true);
      await settle(tester);
      expect(home.shown.phase, HomeFeedPhase.loading, reason: 'a Retry');

      await home.fails(tester, ExtensionFailed(alphaBase.plugin, 'broke'));
      await home.container.read(homeChoiceProvider.notifier).choose(homeCs);
      await settle(tester);
      expect(home.shown.providerId, homeCs.id);
      expect(home.sources.calls, hasLength(3));
      device.land(offline: true);
      await settle(tester);
      expect(home.shown.phase, HomeFeedPhase.loading, reason: 'a new pick');
    });

    feedTest('a load cut while the device is asked is asked again at the '
        'return', (tester) async {
      final device = FakeConnection()..holds = true;
      final sources = FakeHomeSources();
      final views = homeViews();
      final container = homeContainer(
        preferences: await chosen(alphaBase),
        sources: sources,
        providers: views.stream,
        overrides: [
          offlineProbeProvider.overrideWithValue(
            OfflineProbe(check: device.check),
          ),
        ],
      );
      var home = container.listen(homeFeedProvider, (_, _) {});
      views.add(const HomeProviders([alphaBase]));
      await settle(tester);
      sources.fail(ExtensionFailed(alphaBase.plugin, 'broke'));
      await settle(tester);
      home.close();
      device.land(offline: true);
      await settle(tester);
      expect(shownIn(container).phase, HomeFeedPhase.loading);

      home = container.listen(homeFeedProvider, (_, _) {});
      await settle(tester);
      expect(sources.calls, hasLength(2));
      expect(shownIn(container).phase, HomeFeedPhase.loading);
      home.close();
    });

    feedTestMoving('a load that landed rows, and a refresh in the background, '
        'ask nothing', (tester, at) async {
      final device = FakeConnection()..offline = true;
      final home = await _Home.open(tester, device: device);
      home.sources.answer(HomeAnswer(0, [liveSection('A', alphaBase)]));
      await home.fails(tester);
      expect(home.shown.phase, HomeFeedPhase.loaded);
      final loaded = home.shown;

      at(ten.add(kHomeFeedMaxAge));
      home.feed.refreshIfStale();
      await settle(tester);
      expect(home.sources.calls, hasLength(2));
      await home.fails(tester, ExtensionFailed(alphaBase.plugin, 'broke'));
      expect(home.shown, loaded);
      expect(device.asks, 0);
    });
  });

  group('A load over saved rows:', () {
    final saved = [storedSection('A', alphaBase)];
    final live = HomeAnswer(0, [liveSection('B', alphaBase)]);

    /// How each load the feed gave from the state at [from] on showed.
    List<HomeLoad> loads(_Home home, [int from = 0]) => [
      for (final state in home.states.skip(from).cast<HomeFeedShown>())
        if (state.phase == HomeFeedPhase.loading) state.load,
    ];

    feedTest("a start's own says nothing for its first two seconds", (
      tester,
    ) async {
      final home = await _Home.open(tester, saved: saved);
      expect(home.shown.phase, HomeFeedPhase.loading);
      expect(home.shown.load, HomeLoad.quiet);
      await tester.pump(kHomeQuietLoad - const Duration(milliseconds: 1));
      expect(home.shown.load, HomeLoad.quiet);
      await tester.pump(const Duration(milliseconds: 1));
      expect(home.shown.load, HomeLoad.shown);
      expect(home.shown.sections, saved);
    });

    feedTest('one that is over before then never says anything', (
      tester,
    ) async {
      final home = await _Home.open(tester, saved: saved);
      home.sources.answer(live);
      await settle(tester);
      expect(home.shown.sections, hasLength(2));
      home.sources.close();
      await settle(tester);
      expect(home.shown.phase, HomeFeedPhase.loaded);
      await tester.pump(kHomeQuietLoad);
      expect(home.shown.phase, HomeFeedPhase.loaded);
      expect(loads(home), everyElement(HomeLoad.quiet));
    });

    feedTest('with no connection it says so at once and runs on: a title that '
        'lands takes it back, and an end with none stands', (tester) async {
      for (final lands in [true, false]) {
        final device = FakeConnection()..offline = true;
        final home = await _Home.open(tester, saved: saved, device: device);
        expect(home.shown.load, HomeLoad.offline, reason: 'lands: $lands');
        await tester.pump(kHomeQuietLoad);
        expect(home.shown.load, HomeLoad.offline, reason: 'lands: $lands');
        expect(home.sources.calls.single.cancelled, isFalse);
        if (lands) {
          home.sources.answer(live);
          await settle(tester);
          expect(home.shown.load, HomeLoad.shown);
        }
        await home.fails(tester);
        expect(
          home.shown.phase,
          lands ? HomeFeedPhase.loaded : HomeFeedPhase.failed,
        );
        expect(home.shown.failure, lands ? null : FailureReason.offline);
        expect(home.shown.load, HomeLoad.shown, reason: 'none runs');
      }
    });

    feedTest('one a person asked for says at once that it runs, and so does '
        "a start's own that they refresh", (tester) async {
      final home = await _Home.open(tester, saved: saved);
      unawaited(home.feed.refresh());
      await settle(tester);
      expect(home.shown.load, HomeLoad.shown);
      expect(home.sources.calls, hasLength(1), reason: 'it waits for that one');

      await home.fails(tester, ExtensionFailed(alphaBase.plugin, 'broke'));
      final before = home.states.length;
      home.feed.retry();
      await settle(tester);
      await tester.pump(kHomeQuietLoad);
      expect(loads(home, before), everyElement(HomeLoad.shown));
      expect(home.shown.phase, HomeFeedPhase.loading);
    });

    feedTest('a Retry with no connection stays offline all through; with one '
        'again, it runs', (tester) async {
      final device = FakeConnection()..offline = true;
      final home = await _Home.open(tester, saved: saved, device: device);
      // While that load runs still, and once it has failed.
      for (final ended in [false, true]) {
        if (ended) await home.fails(tester);
        final before = home.states.length;
        home.feed.retry();
        await settle(tester);
        expect(home.shown.phase, HomeFeedPhase.loading);
        expect(
          [...loads(home, before), home.shown.load],
          everyElement(HomeLoad.offline),
          reason: 'ended: $ended',
        );
      }
      expect(home.sources.calls, hasLength(3));

      device.offline = false;
      unawaited(home.feed.refresh());
      await settle(tester);
      expect(
        home.sources.calls,
        hasLength(4),
        reason: 'what the last one waits for may never answer',
      );
      expect(home.shown.load, HomeLoad.shown);
      // The refresh waits for that load's end.
      await home.fails(tester, ExtensionFailed(alphaBase.plugin, 'broke'));
      expect(home.shown.phase, HomeFeedPhase.failed);
    });

    feedTest('with no row saved, one shows as it did, and asks the device '
        'nothing as it begins', (tester) async {
      final device = FakeConnection()..offline = true;
      final home = await _Home.open(tester, device: device);
      expect(home.shown.phase, HomeFeedPhase.loading);
      expect(home.shown.load, HomeLoad.shown);
      expect(device.asks, 0);
    });

    feedTest('one whose calls something else ended says so two seconds on, '
        'with rows saved or none, unless its provider is ready again by then', (
      tester,
    ) async {
      for (final (again, saved) in [
        (false, saved),
        (true, saved),
        (false, const <HomeSection>[]),
      ]) {
        final home = await _Home.open(tester, saved: saved);
        await tester.pump(kHomeQuietLoad);
        await home.fails(tester, ExtensionCancelled(alphaBase.plugin));
        expect(home.shown.phase, HomeFeedPhase.loading);
        expect(home.shown.load, HomeLoad.shown);
        if (again) {
          home.views.add(HomeProviders([pendingOf(alphaBase)]));
          await settle(tester);
          await tester.pump(kHomeQuietLoad);
          expect(home.shown.load, HomeLoad.shown, reason: 'it gets ready');
          home.views.add(const HomeProviders([alphaBase]));
          await settle(tester);
          expect(home.sources.calls, hasLength(2));
          expect(home.shown.load, HomeLoad.shown);
        } else {
          await tester.pump(kHomeQuietLoad);
          expect(home.shown.load, HomeLoad.stopped);
          expect(home.sources.calls, hasLength(1));
          home.feed.retry();
          await settle(tester);
          expect(home.sources.calls, hasLength(2));
          expect(home.shown.load, HomeLoad.shown);
        }
      }
    });
  });

  group("A site's check:", () {
    /// Moves the clock and the timers on by [by] together.
    Future<void> Function(Duration by) passing(
      WidgetTester tester,
      void Function(DateTime) at,
    ) {
      var now = ten;
      return (by) async {
        now = now.add(by);
        at(now);
        await tester.pump(by);
        await settle(tester);
      };
    }

    feedTestMoving('one that runs as Home loads shows from a second after it '
        'began, changes as it does, and is gone once it cleared', (
      tester,
      at,
    ) async {
      final pass = passing(tester, at);
      final checks = FakeHostChecks();
      final home = await _Home.open(tester, checks: checks);
      expect(checks.listening, isTrue);
      await pass(const Duration(seconds: 3));
      final began = ten.add(const Duration(seconds: 3));
      void stands(HostCheckState state) {
        checks.checks
          ..clear()
          ..add(check('site.test', state, at: began));
        checks.emit();
      }

      stands(HostCheckState.checking);
      await settle(tester);
      await pass(const Duration(milliseconds: 999));
      expect(home.shown.check, isNull);
      await pass(const Duration(milliseconds: 1));
      expect(home.shown.phase, HomeFeedPhase.loading);
      expect(
        home.shown.check,
        const HomeCheck('site.test', HostCheckState.checking),
      );
      expect(home.shown.failure, isNull);

      // Nothing ticks while it goes on.
      final heard = home.states.length;
      checks.emit();
      await pass(const Duration(seconds: 5));
      expect(home.states, hasLength(heard));

      stands(HostCheckState.needsPerson);
      await settle(tester);
      expect(home.shown.check, checkWanted('site.test'));

      stands(HostCheckState.cleared);
      await settle(tester);
      expect(home.shown.check, isNull);
      expect(home.shown.phase, HomeFeedPhase.loading);
      expect(home.sources.calls, hasLength(1), reason: 'the load goes on');

      // The rows land: nothing is listened to any more.
      home.sources.answer(HomeAnswer(0, [liveSection('A', alphaBase)]));
      await home.fails(tester);
      expect(home.shown.phase, HomeFeedPhase.loaded);
      expect(checks.listening, isFalse);
    });

    feedTestMoving('one that clears within its first second never shows, and '
        'one a minute old when the load meets it shows at once', (
      tester,
      at,
    ) async {
      final pass = passing(tester, at);
      final checks = FakeHostChecks();
      final home = await _Home.open(tester, checks: checks);
      checks.checks.add(check('site.test', HostCheckState.checking));
      checks.emit();
      await settle(tester);
      await pass(const Duration(milliseconds: 600));
      checks.checks[0] = check('site.test', HostCheckState.cleared);
      checks.emit();
      await pass(const Duration(seconds: 2));
      expect(
        home.states.whereType<HomeFeedShown>().map((s) => s.check).nonNulls,
        isEmpty,
      );

      checks.checks[0] = HostCheck(
        host: 'old.test',
        state: HostCheckState.needsPerson,
        since: ten.subtract(const Duration(minutes: 1)),
        metAt: ten.add(const Duration(seconds: 2)),
        sources: {sourceOf(alphaBase)},
      );
      checks.emit();
      await settle(tester);
      expect(home.shown.check, checkWanted('old.test'));
    });

    feedTestMoving(
      "another provider's check, and one met before the load, show "
      'nothing',
      (tester, at) async {
        final pass = passing(tester, at);
        final checks = FakeHostChecks();
        final home = await _Home.open(tester, checks: checks);
        checks.checks.addAll([
          check(
            'other.test',
            HostCheckState.needsPerson,
            sources: {sourceOf(homeCs)},
          ),
          check(
            'before.test',
            HostCheckState.needsPerson,
            at: ten.subtract(const Duration(seconds: 1)),
          ),
        ]);
        checks.emit();
        await pass(const Duration(seconds: 5));
        expect(home.shown.check, isNull);
        await home.fails(tester);
        expect(
          home.shown.phase,
          HomeFeedPhase.loaded,
          reason: 'nothing to show',
        );
      },
    );

    feedTestMoving('of two sites the one that still stands in the way shows', (
      tester,
      at,
    ) async {
      final pass = passing(tester, at);
      final checks = FakeHostChecks();
      final home = await _Home.open(tester, checks: checks);
      checks.checks.add(check('one.test', HostCheckState.checking));
      checks.emit();
      await pass(const Duration(seconds: 1));
      expect(home.shown.check?.host, 'one.test');

      // A second site, met later: at once, as the page waits already.
      final later = ten.add(const Duration(seconds: 1));
      checks.checks.add(check('two.test', HostCheckState.checking, at: later));
      checks.emit();
      await settle(tester);
      expect(home.shown.check?.host, 'two.test');

      checks.checks.last = check('two.test', HostCheckState.cleared, at: later);
      checks.emit();
      await settle(tester);
      expect(home.shown.check?.host, 'one.test');
    });

    feedTestMoving('a load that ends on one keeps it, follows it, and Home '
        'loads again once it cleared, after a bad end too', (tester, at) async {
      for (final (state, failure) in const [
        (HostCheckState.checking, FailureReason.needsCheck),
        (HostCheckState.opening, FailureReason.needsCheck),
        (HostCheckState.needsPerson, FailureReason.needsCheck),
        (HostCheckState.stillNotCleared, FailureReason.needsCheck),
        (HostCheckState.keepsAsking, FailureReason.needsCheck),
        (HostCheckState.unreachable, FailureReason.other),
        (HostCheckState.blocked, FailureReason.other),
        (HostCheckState.sentElsewhere, FailureReason.other),
        (HostCheckState.ineffective, FailureReason.other),
        (HostCheckState.outdated, FailureReason.other),
      ]) {
        at(ten);
        final why = state.name;
        final checks = FakeHostChecks();
        final home = await _Home.open(tester, checks: checks);
        checks.checks.add(
          check(
            'site.test',
            state,
            elsewhere: state == HostCheckState.sentElsewhere
                ? 'away.test'
                : null,
          ),
        );
        // An answer with nothing in it, as an extension that hid the refusal
        // gives.
        await home.fails(tester);
        expect(home.shown.phase, HomeFeedPhase.failed, reason: why);
        expect(home.shown.failure, failure, reason: why);
        expect(home.shown.check, HomeCheck.of(checks.checks.single));

        checks.checks[0] = check('site.test', HostCheckState.blocked);
        checks.emit();
        await settle(tester);
        expect(home.shown.check?.state, HostCheckState.blocked, reason: why);
        expect(home.shown.failure, FailureReason.other, reason: why);

        checks.checks[0] = check('site.test', HostCheckState.cleared);
        checks.emit();
        await settle(tester);
        expect(home.sources.calls, hasLength(2), reason: why);
        expect(home.shown.phase, HomeFeedPhase.loading, reason: why);
        expect(home.shown.check, isNull, reason: why);
        expect(home.shown.failure, isNull, reason: why);
      }
    });

    feedTest('a load that ends with nothing after one cleared loads once more, '
        'whether it cleared on the way or while the device was asked', (
      tester,
    ) async {
      final saved = [storedSection('A', alphaBase)];
      for (final (inAsk, sections, failure) in [
        (false, const <HomeSection>[], null),
        (false, saved, ExtensionFailed(alphaBase.plugin, 'refused')),
        (true, saved, null),
        (true, const <HomeSection>[], null),
        (true, saved, ExtensionNeedsPerson(alphaBase.plugin, 'site.test')),
      ]) {
        final why = 'in the ask: $inAsk, ${sections.length} saved, $failure';
        final device = FakeConnection()..holds = true;
        final checks = FakeHostChecks()
          ..checks.add(check('site.test', HostCheckState.needsPerson));
        final home = await _Home.open(
          tester,
          saved: sections,
          device: device,
          checks: checks,
        );
        var refreshed = false;
        unawaited(home.feed.refresh().then((_) => refreshed = true));
        Future<void> clears() async {
          checks.checks[0] = check('site.test', HostCheckState.cleared);
          checks.emit();
          await settle(tester);
        }

        if (!inAsk) await clears();
        await home.fails(tester, failure);
        if (inAsk) await clears();
        device.land(offline: false);
        await settle(tester);
        expect(home.sources.calls, hasLength(2), reason: why);
        expect(home.shown.phase, HomeFeedPhase.loading, reason: why);
        expect(home.shown.sections, sections, reason: why);
        expect(home.shown.failure, isNull, reason: why);
        expect(home.shown.check, isNull, reason: why);
        expect(refreshed, isFalse, reason: why);

        // Nothing comes of that one either: it ends there, however often the
        // site lets it through.
        await home.fails(tester);
        device.land(offline: false);
        await settle(tester);
        expect(home.sources.calls, hasLength(2), reason: why);
        expect(home.shown.phase, HomeFeedPhase.loaded, reason: why);
        expect(refreshed, isTrue, reason: why);
      }
    });

    feedTest('with no connection, or with another check still in the way, one '
        'that cleared changes nothing', (tester) async {
      for (final offline in [true, false]) {
        final checks = FakeHostChecks()
          ..checks.addAll([
            check('one.test', HostCheckState.cleared),
            if (!offline) check('two.test', HostCheckState.blocked),
          ]);
        final home = await _Home.open(
          tester,
          device: FakeConnection()..offline = offline,
          checks: checks,
        );
        await home.fails(tester);
        expect(home.sources.calls, hasLength(1), reason: 'offline: $offline');
        expect(home.shown.phase, HomeFeedPhase.failed);
        expect(home.shown.check?.host, offline ? isNull : 'two.test');
      }
    });

    test('its text holds hosts and a state, any address cut to its host', () {
      const check = HomeCheck(
        'https://site.test/a?b=c',
        HostCheckState.sentElsewhere,
        elsewhere: 'https://away.test/d',
      );
      expect('$check', allOf(contains('site.test'), contains('away.test')));
      expect('$check', contains('sentElsewhere'));
      expect('$check', isNot(anyOf(contains('b=c'), contains('/d'))));
    });

    feedTestMoving(
      'a pull that joins a refresh in the background shows the one '
      'the refresh has met',
      (tester, at) async {
        final pass = passing(tester, at);
        final checks = FakeHostChecks();
        final home = await _Home.open(tester, checks: checks);
        home.sources.answer(HomeAnswer(0, [liveSection('A', alphaBase)]));
        await home.fails(tester);
        home.views.add(
          HomeProviders([entryOf(alphaBase, registration: 'newer')]),
        );
        await settle(tester);
        expect(home.sources.calls, hasLength(2));
        expect(checks.listening, isFalse, reason: 'a refresh by itself');

        checks.checks.add(check('site.test', HostCheckState.needsPerson));
        await pass(kHomeCheckAfter);
        expect(home.shown.check, isNull);
        unawaited(home.feed.refresh());
        await settle(tester);
        expect(home.sources.calls, hasLength(2), reason: 'it joins the one');
        expect(home.shown.phase, HomeFeedPhase.loading);
        expect(home.shown.check, checkWanted('site.test'));
        // Its end is the pull's too, and ends the wait of kHomeRefreshMost.
        await home.fails(tester);
      },
    );

    feedTest('a refresh that meets one changes nothing', (tester) async {
      final checks = FakeHostChecks();
      final home = await _Home.open(tester, checks: checks);
      home.sources.answer(HomeAnswer(0, [liveSection('A', alphaBase)]));
      await home.fails(tester);
      final loaded = home.shown;
      home.views.add(
        HomeProviders([entryOf(alphaBase, registration: 'newer')]),
      );
      await settle(tester);
      expect(home.sources.calls, hasLength(2));
      expect(checks.listening, isFalse);
      checks.checks.add(check('site.test', HostCheckState.blocked));
      await home.fails(tester);
      expect(home.shown.sections, loaded.sections);
      expect(home.shown.phase, HomeFeedPhase.loaded);
      expect(home.shown.check, isNull);
    });

    feedTestMoving('left while one shows, Home hears nothing of it until it is '
        'back, and then as it stands', (tester, at) async {
      final pass = passing(tester, at);
      final checks = FakeHostChecks();
      final sources = FakeHomeSources();
      final views = homeViews();
      final container = homeContainer(
        preferences: await chosen(alphaBase),
        sources: sources,
        checks: checks,
        providers: views.stream,
      );
      final states = <HomeFeedState>[];
      container.listen(
        homeFeedProvider,
        (_, next) => states.add(next),
        weak: true,
      );
      var home = container.listen(homeFeedProvider, (_, _) {});
      views.add(const HomeProviders([alphaBase]));
      await settle(tester);
      checks.checks.add(check('site.test', HostCheckState.checking));
      checks.emit();
      await pass(const Duration(seconds: 1));
      expect((states.last as HomeFeedShown).check?.host, 'site.test');

      home.close();
      expect(checks.listening, isFalse);
      checks.checks[0] = check('site.test', HostCheckState.cleared);
      checks.emit();
      await pass(const Duration(seconds: 1));

      home = container.listen(homeFeedProvider, (_, _) {});
      await settle(tester);
      expect(sources.calls, hasLength(2));
      expect((states.last as HomeFeedShown).check, isNull);
      expect(checks.listening, isTrue);
      home.close();
    });
  });
}
