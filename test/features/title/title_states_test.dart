// Every state of the title page with one column (plan 4B, Task 4B-6): what it
// says, the one thing that helps, what stays of the title, and where the focus
// is. What a load ends in is title_load_test.dart's; the box of site checks has
// tests of its own.
import 'dart:async';

import 'package:clock/clock.dart' show clock;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart'
    show AniListOffline, TmdbNoKey, TmdbNotFound, TmdbRefused;
import 'package:sky_extensions/sky_extensions.dart'
    show
        ExtensionBlocked,
        ExtensionCancelled,
        ExtensionHttpFailed,
        ExtensionNeedsPerson,
        ExtensionNetworkFailed,
        ExtensionTimedOut;
import 'package:sky_test/sky_test.dart';
import 'package:skystream/common/browse/title_seeds.dart' show TitleSeed;
import 'package:skystream/common/extensions/host_checks.dart'
    show HostCheck, HostCheckState;
import 'package:skystream/common/extensions/searchable_providers.dart'
    show SearchableProviders, SearchableState;
import 'package:skystream/common/extensions/title_service.dart'
    show AskedAddon, LoadedTitle;
import 'package:skystream/common/net/sign_in_probe.dart'
    show signInProbeProvider;
import 'package:skystream/common/widgets/site_checks_box.dart';
import 'package:skystream/features/title/presentation/episode_section.dart'
    show EpisodeSkeletons;
import 'package:skystream/features/title/presentation/title_states.dart'
    show TitleTextPlace;
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../support/app_golden.dart';
import '../../support/fake_sign_in_probe.dart';
import 'support/bookmark_fakes.dart';
import 'support/page_support.dart';
import 'support/page_view_support.dart';
import 'support/sources_fakes.dart';
import 'support/title_fakes.dart';
import 'support/watch_fakes.dart' show begunAt;

const _phone = FormFactorPreset.phonePortrait;
const _tablet = FormFactorPreset.tabletPortrait;
const _host = 'vega.test';

LoadedTitle _series({int episodes = 3}) => skyLoaded(
  title: 'Hollow Peak',
  type: MultimediaContentType.series,
  episodes: episodesAt('https://site.test', episodes),
);

/// What a card knew of [loaded], a series.
TitleSeed _seed(LoadedTitle loaded) => seedOf(
  loaded,
  posterUrl: 'https://img.test/poster.jpg',
  backdropUrl: 'https://img.test/backdrop.jpg',
  type: MultimediaContentType.series,
  year: 2021,
);

const _slow = ExtensionTimedOut(skyPlugin, Duration(seconds: 90));
const _gone = ExtensionNetworkFailed(skyPlugin, 'no route to h.test');
const _check = ExtensionNeedsPerson(skyPlugin, _host);

/// The title's extension has just met a check of [host], or that check now
/// stands so, and the page has heard.
Future<void> _meets(
  WidgetTester tester,
  OpenPage page, {
  String host = _host,
  HostCheckState state = HostCheckState.needsPerson,
}) async {
  page.checks
    ..put(_met(page, host, state))
    ..emit();
  await letLand(tester);
}

HostCheck _met(OpenPage page, String host, HostCheckState state) {
  final now = clock.now();
  return HostCheck(
    host: host,
    state: state,
    since: now,
    metAt: now,
    elsewhere: state == HostCheckState.sentElsewhere ? 'parked.test' : null,
    canUpdate: state == HostCheckState.outdated,
    // Every source of the page's, whatever it calls itself.
    sources: page.checks.readSources.last!,
  );
}

Finder _text(String text) => find.text(text);
final _box = find.byType(SiteChecksBox);
final _block = find.byType(NfEmptyState);
final _play = findStop('title-play');
final _retry = findStop('title-retry');
final _bookmark = findStop('title-bookmark');

void main() {
  setUpAll(loadAppTestFonts);

  group('what it says and offers', () {
    for (final (what, LoadedTitle Function() title, failure, sentence, offers)
        in <(String, LoadedTitle Function(), Object?, String, List<String>)>[
          ('too slow', _series, _slow, 'It took too long', ['title-retry']),
          (
            'cut short',
            _series,
            const ExtensionCancelled(skyPlugin),
            'It stopped before answering',
            ['title-retry'],
          ),
          ('out of reach', _series, _gone, "Couldn't connect", ['title-retry']),
          (
            'refused',
            _series,
            const ExtensionBlocked(skyPlugin, _host),
            _host,
            ['title-retry'],
          ),
          (
            'an error of the site',
            _series,
            const ExtensionHttpFailed(skyPlugin, 503, _host),
            '503',
            ['title-retry'],
          ),
          (
            'a check no row stands for',
            _series,
            _check,
            '$_host needs a quick check',
            ['title-verify', 'title-retry'],
          ),
          (
            'not at TMDB any more',
            tmdbLoaded,
            const TmdbNotFound(),
            'There are no details for this title',
            ['title-retry'],
          ),
          (
            'no TMDB key',
            tmdbLoaded,
            const TmdbNoKey(),
            'This title needs a TMDB key',
            ['title-key'],
          ),
          (
            'a key TMDB refused',
            tmdbLoaded,
            const TmdbRefused(),
            'TMDB refused the key',
            ['title-key'],
          ),
          (
            'AniList out of reach',
            aniListLoaded,
            const AniListOffline(),
            "Couldn't connect",
            ['title-retry'],
          ),
          (
            'nobody describes it',
            stremioLoaded,
            null,
            'No add-on could describe this title',
            ['title-retry'],
          ),
        ]) {
      testWidgets(what, (tester) async {
        final loaded = title();
        final page = await openTitle(tester, loaded, seed: _seed(loaded));
        if (failure == null) {
          page.service.loads.single.answer(null);
          await letLand(tester);
        } else {
          await page.fail(failure);
        }
        final (String said, List<String?> stops) = switch (targetOf(loaded)
            .target) {
          // Such a title's page says it in the place of its text (4D-R5).
          TmdbTitle() || AniListTitle() => (
            tester
                .widget<Text>(
                  find.byKey(const ValueKey<String>('title-notice')),
                )
                .data!,
            [
              for (final button in tester.widgetList<NfButton>(
                find.descendant(
                  of: find.byType(TitleTextPlace),
                  matching: find.byType(NfButton),
                ),
              ))
                button.stopId,
            ],
          ),
          _ => switch (tester.widget<NfEmptyState>(_block)) {
            final block => (
              block.title,
              [?block.primary?.stopId, ?block.secondary?.stopId],
            ),
          },
        };
        expect(said, contains(sentence));
        expect(said, isNot(contains('h.test')));
        expect(stops, offers);
        for (final stop in offers) {
          expect(findStop(stop), findsOneWidget);
        }
        expect(_play, findsNothing);
        expect(find.byType(NfSkeleton), findsNothing);
        expect(find.byType(EpisodeSkeletons), findsNothing);
      });
    }

    for (final (what, SearchableProviders view, sentence, isOffered) in [
      (
        'missing',
        viewOf([skyEntry('com.other')]),
        "This title's extension isn't installed, or it's switched off",
        true,
      ),
      (
        'its extension failed',
        viewOf([skyEntry('com.example.plugin', state: SearchableState.failed)]),
        "Its extension couldn't load",
        true,
      ),
      (
        'safe start',
        const SearchableProviders([], safeStart: true),
        "Extensions are off for this launch, because the app didn't start "
            'properly. They load again next time.',
        false,
      ),
    ]) {
      testWidgets('$what: it asks nobody', (tester) async {
        final page = await openTitle(
          tester,
          _series(),
          views: Stream.value(view),
        );
        expect(tester.widget<NfEmptyState>(_block).title, sentence);
        expect(page.service.loads, isEmpty);
        expect(_retry, findsNothing);
        final extensions = findStop('title-extensions');
        expect(extensions, isOffered ? findsOneWidget : findsNothing);
        if (!isOffered) return;
        await tester.tap(extensions);
        expect(page.navigator.pages, [SettingsPage.skystream]);
      });
    }

    for (final preset in [_phone, _tablet, FormFactorPreset.desktop]) {
      testWidgets('the way to a TMDB key stands right beside the sentence that '
          'asks for it, ${preset.name}', (tester) async {
        final page = await openTitle(tester, tmdbLoaded(), preset: preset);
        await page.fail(const TmdbNoKey());
        await tester.pump(const Duration(milliseconds: 300));
        final says = tester.getRect(
          find.byKey(const ValueKey<String>('title-notice')),
        );
        final key = tester.getRect(findStop('title-key'));
        expect(key.left - says.right, closeTo(12, 0.5));
        expect(key.center.dy, closeTo(says.center.dy, 0.5));
        expect(key.top, tester.getRect(find.byType(TitleTextPlace)).top);
      });
    }

    testWidgets('a series without an episode: Retry loads it anew', (
      tester,
    ) async {
      // What a provider sends so counts as a film, and plays by itself
      // (`titleKindOf`).
      LoadedTitle series(List<int> seasons) => tmdbLoaded(
        kind: TmdbKind.tv,
        id: 1001,
        title: 'Stand-in Series 1001',
        seasons: seasons,
      );
      final page = await openTitle(
        tester,
        series(const []),
        history: begunAt(series(const []).item.url),
        prepare: findsLinks,
      );
      makeRoomForSources(tester);
      await page.land();
      expect(_text('No episodes found'), findsOneWidget);
      expect(_play, findsNothing);
      expect(_bookmark, findsOneWidget);
      await tester.tap(_retry);
      await tester.pump();
      expect(_block, findsNothing);
      page.service.loads.last.answer(series(const [1]));
      await letLand(tester);
      expect(_text('No episodes found'), findsNothing);
      expect(_play, findsOneWidget);
      expect(page.service.loads, hasLength(2));
    });
  });

  group('the title', () {
    for (final preset in [_phone, _tablet]) {
      testWidgets('${preset.name}: what its card knew stays where it is as the '
          'load fails, and as it loads after all', (tester) async {
        final loaded = _series();
        final page = await openTitle(
          tester,
          loaded,
          preset: preset,
          seed: _seed(loaded),
        );
        Map<String, Rect> hero() => {
          for (final MapEntry(:key, :value) in standing(tester).entries)
            if (key.contains('Hollow Peak') ||
                key.contains('2021') ||
                key.startsWith('picture'))
              key: value,
        };
        final before = hero();
        expect(before, hasLength(greaterThanOrEqualTo(3)));
        await page.fail(_slow);
        expect(hero(), before);
        await tester.tap(_retry);
        await tester.pump();
        expect(hero(), before);
        page.service.loads.last.answer(loaded);
        await letLand(tester);
        expect(hero(), before);
      });
    }

    testWidgets('one that is in the bookmarks can be taken out, and Bookmark '
        'goes then; one that is in none has no Bookmark', (tester) async {
      final loaded = _series();
      final none = await openTitle(tester, loaded, seed: _seed(loaded));
      expect(_bookmark, findsOneWidget);
      await none.fail(_slow);
      expect(_bookmark, findsNothing);

      final kept = bookmarkOf(loaded.item.url, madeFrom: loaded.item.url);
      final page = await openTitle(
        tester,
        loaded,
        seed: _seed(loaded),
        bookmarks: FakeBookmarks([kept]),
      );
      await page.fail(_slow);
      expect(_text('Bookmarked'), findsOneWidget);
      await tester.tap(_bookmark);
      await letLand(tester);
      expect(page.bookmarks.rows.value, isEmpty);
      expect(_bookmark, findsNothing);
    });

    testWidgets('the state stands in the middle of the room that is left, and '
        'nothing scrolls that fits', (tester) async {
      final loaded = _series();
      final page = await openTitle(tester, loaded, seed: _seed(loaded));
      await page.fail(_slow);
      final position = tester
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position;
      expect(position.maxScrollExtent, 0);
      final block = tester.getRect(_block);
      final above = tester.getRect(findStop('title-back')).bottom;
      expect(block.top, greaterThan(above));
      expect(block.bottom, lessThan(844));
    });
  });

  group('while it loads', () {
    testWidgets('it says that it takes longer after eight seconds, over still '
        'grey places, until it has loaded', (tester) async {
      final loaded = _series();
      final page = await openTitle(tester, loaded, seed: _seed(loaded));
      final slow = _text('Still loading. This one takes longer than usual.');
      expect(find.byType(EpisodeSkeletons), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 7900));
      expect(slow, findsNothing);
      await tester.pump(const Duration(milliseconds: 200));
      expect(slow, findsOneWidget);
      expect(
        tester.getRect(slow).bottom,
        lessThan(tester.getRect(find.byType(NfSkeleton).last).top),
      );
      await page.land();
      expect(slow, findsNothing);
      expect(find.byType(EpisodeSkeletons), findsNothing);
    });

    testWidgets('no timer is left when it has loaded, or has gone', (
      tester,
    ) async {
      final page = await openTitle(tester, _series());
      await page.land();
      // The test fails by itself for a timer that is still pending.
      await openTitle(tester, _series());
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('a film has no grey places of episodes', (tester) async {
      final film = tmdbLoaded();
      await openTitle(
        tester,
        film,
        seed: seedOf(film, type: MultimediaContentType.movie),
      );
      expect(find.byType(EpisodeSkeletons), findsNothing);
    });

    testWidgets('it says at once that it waits for its extension, and loads '
        'when that is there', (tester) async {
      final loaded = _series();
      final views = StreamController<SearchableProviders>()
        ..add(
          viewOf([
            skyEntry('com.example.plugin', state: SearchableState.pending),
          ]),
        );
      addTearDown(views.close);
      final page = await openTitle(
        tester,
        loaded,
        seed: _seed(loaded),
        views: views.stream,
      );
      await tester.pump();
      expect(_text('Waiting for its extension to load'), findsOneWidget);
      expect(_play, findsOneWidget);
      expect(page.service.loads, isEmpty);
      views.add(viewOf([skyEntry('com.example.plugin')]));
      await tester.pump();
      await tester.pump();
      expect(_text('Waiting for its extension to load'), findsNothing);
      await page.land();
      expect(_play, findsOneWidget);
    });
  });

  group('a site check', () {
    testWidgets('it stands over the grey places while the load runs, and the '
        'load goes on', (tester) async {
      final loaded = _series();
      final page = await openTitle(tester, loaded, seed: _seed(loaded));
      expect(_box, findsNothing);
      await _meets(tester, page);
      expect(tester.widget<SiteChecksBox>(_box).open, isFalse);
      expect(_play, findsOneWidget);
      await _meets(tester, page, state: HostCheckState.cleared);
      expect(page.service.loads, hasLength(1));
      await page.land();
      expect(_box, findsNothing);
    });

    testWidgets('when the load ended in it, it is open over Retry, with no '
        'sentence; once it clears the title loads by itself, once', (
      tester,
    ) async {
      final loaded = _series();
      final page = await openTitle(tester, loaded, seed: _seed(loaded));
      await _meets(tester, page);
      await page.fail(_check);
      expect(tester.widget<SiteChecksBox>(_box).open, isTrue);
      expect(_block, findsNothing);
      expect(tester.getRect(_box).bottom, lessThan(tester.getRect(_retry).top));
      await tester.tap(findStop('title-checks.verify'));
      await tester.pump();
      expect(page.checks.verifyCalls, [_host]);
      page.checks.answer(_host, cleared: true);
      await _meets(tester, page, state: HostCheckState.cleared);
      page.checks.emit();
      await letLand(tester);
      expect(page.service.loads, hasLength(2));
      expect(find.byType(EpisodeSkeletons), findsOneWidget);
      page.service.loads.last.answer(loaded);
      await letLand(tester);
      expect(_box, findsNothing);
      expect(_play, findsOneWidget);
    });

    testWidgets('closed without clearing it, it stays', (tester) async {
      final page = await openTitle(tester, _series());
      await _meets(tester, page);
      await page.fail(_check);
      await tester.tap(findStop('title-checks.verify'));
      await tester.pump();
      page.checks.answer(_host, cleared: false);
      await letLand(tester);
      expect(_box, findsOneWidget);
      expect(_retry, findsOneWidget);
      expect(page.service.loads, hasLength(1));
    });

    for (final (state, says) in [
      (HostCheckState.ineffective, 'still refuses SkyStream'),
      (HostCheckState.blocked, 'Blocked by the site'),
      (HostCheckState.unreachable, "Couldn't reach the site"),
      (HostCheckState.sentElsewhere, 'Sends the browser to parked.test'),
      (HostCheckState.outdated, 'Update Android System WebView'),
    ]) {
      testWidgets(
        'a site that is ${state.name} says so over what the load failed with, '
        'also when it is known later, and opens by itself once a load',
        (tester) async {
          for (final isLater in [false, true]) {
            final page = await openTitle(tester, _series());
            await _meets(tester, page, state: HostCheckState.checking);
            if (!isLater) await _meets(tester, page, state: state);
            await page.fail(_slow);
            if (isLater) await _meets(tester, page, state: state);
            final why = 'later: $isLater';
            expect(
              tester.widget<SiteChecksBox>(_box).open,
              isTrue,
              reason: why,
            );
            expect(find.textContaining(says), findsWidgets, reason: why);
            // What a person can do for such a site, if anything, is on its row:
            // Update, or Verify for one that blocks.
            expect(
              findStop('title-checks.0'),
              state == HostCheckState.outdated ||
                      state == HostCheckState.blocked
                  ? findsOneWidget
                  : findsNothing,
              reason: why,
            );
            expect(
              find.descendant(
                of: _block,
                matching: _text('It took too long to answer'),
              ),
              findsOneWidget,
              reason: why,
            );
            expect(
              tester.getRect(_box).bottom,
              lessThan(tester.getRect(_block).top),
              reason: why,
            );
            expect(_retry, findsOneWidget, reason: why);
            // A person who closes it isn't asked again, also when another page
            // meets the check anew.
            await tester.tap(findStop('title-checks.sites'));
            await letLand(tester);
            await _meets(tester, page, state: HostCheckState.checking);
            await _meets(tester, page, state: state);
            expect(
              tester.widget<SiteChecksBox>(_box).open,
              isFalse,
              reason: why,
            );
            // The next load is another matter.
            await tester.ensureVisible(_retry);
            await tester.tap(_retry);
            await letLand(tester);
            await _meets(tester, page, state: state);
            await page.fail(_slow);
            expect(
              tester.widget<SiteChecksBox>(_box).open,
              isTrue,
              reason: why,
            );
          }
        },
      );
    }

    testWidgets('one that was passed is no reason: the sentence stands', (
      tester,
    ) async {
      final page = await openTitle(tester, _series());
      await _meets(tester, page);
      await _meets(tester, page, state: HostCheckState.cleared);
      // It is asked for again by itself, now that the site lets the app in, and
      // no more than twice.
      for (var i = 0; i < 3 && _retry.evaluate().isEmpty; i++) {
        await page.fail(_slow);
      }
      expect(_box, findsNothing);
      expect(_text('It took too long to answer'), findsOneWidget);
    });

    testWidgets('one that no row stands for opens over no page the person '
        'went on to', (tester) async {
      final page = await openTitle(tester, _series());
      await page.fail(_check);
      await tester.tap(findStop('title-verify'));
      await tester.pump();
      final wanted = page.checks.verifyWanted[_host]!;
      expect(wanted(), isTrue);
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      unawaited(
        navigator.push(
          PageRouteBuilder<void>(
            pageBuilder: (_, _, _) =>
                const ColoredBox(color: Color(0xFF000000)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(wanted(), isFalse, reason: 'another page covers it');
      navigator.pop();
      await tester.pumpAndSettle();
      expect(wanted(), isTrue, reason: 'the person is back');
      page.isOpen.value = false;
      await letLand(tester);
      expect(wanted(), isFalse, reason: 'the page has gone');
    });

    testWidgets('one of two sites that clears loads the title again', (
      tester,
    ) async {
      final page = await openTitle(tester, _series());
      await _meets(tester, page);
      await _meets(tester, page, host: 'other.test');
      await page.fail(_check);
      expect(tester.widget<SiteChecksBox>(_box).rows, hasLength(2));
      await _meets(tester, page, state: HostCheckState.cleared);
      expect(page.service.loads, hasLength(2));
      expect(tester.widget<SiteChecksBox>(_box).rows, hasLength(2));
    });
  });

  group('a site check of a Stremio title', () {
    // One of them is at an address that holds a key.
    final own = (id: addonB.id, name: 'Addon B');
    final last = (id: addonA.id, name: 'Addon A');

    /// [addon]'s request has just met its site's check, or that now stands so.
    Future<void> meets(
      WidgetTester tester,
      OpenPage page,
      AskedAddon addon, {
      HostCheckState state = HostCheckState.needsPerson,
    }) async {
      final now = clock.now();
      page.checks
        ..put(
          HostCheck(
            host: _host,
            state: state,
            since: now,
            metAt: now,
            sources: {addon.id.label},
          ),
        )
        ..emit();
      await letLand(tester);
    }

    Future<OpenPage> open(
      WidgetTester tester,
      List<AskedAddon> addons, {
      bool isSeries = false,
    }) {
      final loaded = stremioLoaded(
        type: isSeries ? 'series' : 'movie',
        id: 'kitsu:1',
      );
      return openTitle(
        tester,
        loaded,
        seed: isSeries ? _seed(loaded) : null,
        prepare: (page) => page.service.addons = addons,
      );
    }

    final slow = ExtensionTimedOut(addonB.id, const Duration(seconds: 40));

    testWidgets('it stands there while the load waits for that add-on alone, '
        'and is named by it', (tester) async {
      final page = await open(tester, [own]);
      expect(_box, findsNothing);
      await meets(tester, page, own, state: HostCheckState.checking);
      final box = tester.widget<SiteChecksBox>(_box);
      expect(box.open, isFalse);
      expect(box.rows.single.host, _host);
      expect(box.names.values, ['Addon B']);
      expect('${box.rows} ${box.names}', isNot(contains('k3y')));
      await page.land();
      expect(_box, findsNothing);
    });

    testWidgets('while another add-on may still bring the title nothing comes '
        'or moves; once none did, it is there', (tester) async {
      final page = await open(tester, [own, last], isSeries: true);
      List<Rect> places() => [
        for (final element in find.byType(NfSkeleton).evaluate())
          tester.getRect(find.byElementPredicate((it) => it == element)),
      ];
      final before = places();
      expect(before, isNotEmpty);
      await meets(tester, page, own);
      expect(_box, findsNothing);
      expect(places(), before);
      await page.fail(slow);
      expect(_box, findsOneWidget);
    });

    testWidgets('a load that ran out of time meanwhile ended at it: it is open '
        'over Retry, and nothing says that it took too long', (tester) async {
      for (final state in [
        HostCheckState.checking,
        HostCheckState.opening,
        HostCheckState.needsPerson,
        HostCheckState.stillNotCleared,
      ]) {
        final page = await open(tester, [own, last]);
        await meets(tester, page, own, state: state);
        await page.fail(slow);
        expect(
          tester.widget<SiteChecksBox>(_box).open,
          isTrue,
          reason: state.name,
        );
        expect(_block, findsNothing, reason: state.name);
        expect(
          _text('It took too long to answer'),
          findsNothing,
          reason: state.name,
        );
        expect(
          tester.getRect(_box).bottom,
          lessThan(tester.getRect(_retry).top),
          reason: state.name,
        );
      }
    });

    testWidgets('once it clears the title loads by itself, once', (
      tester,
    ) async {
      final page = await open(tester, [own, last]);
      await meets(tester, page, own);
      await page.fail(slow);
      await meets(tester, page, own, state: HostCheckState.cleared);
      page.checks.emit();
      await letLand(tester);
      expect(page.service.loads, hasLength(2));
      page.service.loads.last.answer(page.loaded);
      await letLand(tester);
      expect(_box, findsNothing);
      expect(_retry, findsNothing);
    });

    testWidgets('a page under another one loads only as it is seen again', (
      tester,
    ) async {
      final page = await open(tester, [own]);
      await meets(tester, page, own);
      await page.fail(slow);
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      unawaited(
        navigator.push(
          PageRouteBuilder<void>(
            pageBuilder: (_, _, _) =>
                const ColoredBox(color: Color(0xFF000000)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await meets(tester, page, own, state: HostCheckState.cleared);
      expect(page.service.loads, hasLength(1));
      navigator.pop();
      await tester.pumpAndSettle();
      expect(page.service.loads, hasLength(2));
    });

    testWidgets('without one, or with one that was passed, a slow add-on '
        'still took too long', (tester) async {
      for (final isPassed in [false, true]) {
        final page = await open(tester, [own]);
        if (isPassed) {
          await meets(tester, page, own, state: HostCheckState.cleared);
        }
        for (var i = 0; i < 3 && _retry.evaluate().isEmpty; i++) {
          await page.fail(slow);
        }
        expect(_box, findsNothing, reason: 'passed: $isPassed');
        expect(
          _text('It took too long to answer'),
          findsOneWidget,
          reason: 'passed: $isPassed',
        );
      }
    });

    testWidgets('a load that ended for another reason says that, under it', (
      tester,
    ) async {
      final page = await open(tester, [own]);
      await meets(tester, page, own);
      await page.fail(ExtensionHttpFailed(addonB.id, 404, 'b.test'));
      expect(_box, findsOneWidget);
      expect(_block, findsOneWidget);
      expect(tester.getRect(_box).bottom, lessThan(tester.getRect(_block).top));
    });
  });

  group('on a Wi-Fi that wants a sign-in', () {
    testWidgets('a title that failed says so, opens it, and loads by itself '
        'once that is done', (tester) async {
      final wifi = FakeSignInProbe()..wanted = true;
      final page = await openTitle(
        tester,
        _series(),
        more: [signInProbeProvider.overrideWithValue(wifi)],
      );
      expect(wifi.asks, 0);
      await page.fail(_slow);
      await tester.pump();
      expect(wifi.asks, 1);
      expect(_text('This Wi-Fi needs a sign-in'), findsOneWidget);
      expect(_retry, findsOneWidget);
      await tester.tap(findStop('title-sign-in'));
      expect(wifi.opened, 1);
      expect(page.service.loads, hasLength(1));

      wifi.wanted = false;
      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await letLand(tester);
      expect(page.service.loads, hasLength(2));
      expect(_text('This Wi-Fi needs a sign-in'), findsNothing);
    });

    testWidgets('on a TV the remote stays on Retry as the page says so', (
      tester,
    ) async {
      final wifi = FakeSignInProbe()..holds = true;
      final page = await openTitle(
        tester,
        _series(),
        preset: FormFactorPreset.tv,
        more: [signInProbeProvider.overrideWithValue(wifi)],
      );
      await page.fail(_slow);
      await tester.pumpAndSettle();
      expectFocus('title-retry');
      wifi.land(wanted: true);
      await tester.pumpAndSettle();
      expect(findStop('title-sign-in'), findsOneWidget);
      expectFocus('title-retry');
    });

    testWidgets('a device without a network is asked for none', (tester) async {
      final wifi = FakeSignInProbe()..wanted = true;
      final page = await openTitle(
        tester,
        _series(),
        more: [signInProbeProvider.overrideWithValue(wifi)],
      );
      page.network.say(isUp: false);
      await page.fail(_gone);
      expect(_text("You're offline"), findsOneWidget);
      expect(wifi.asks, 0);
    });
  });

  group('without a network', () {
    testWidgets('it says so, and offers what plays without one', (
      tester,
    ) async {
      final page = await openTitle(tester, _series());
      page.network.say(isUp: false);
      await page.fail(_gone);
      expect(_text("You're offline"), findsOneWidget);
      await tester.tap(findStop('title-downloads'));
      expect(page.navigator.libraryTabs, [LibraryTab.downloads]);
    });

    testWidgets('once it is back the title loads by itself, once', (
      tester,
    ) async {
      final page = await openTitle(tester, _series());
      expect(page.network.listening, 0);
      page.network.say(isUp: false);
      await page.fail(_gone);
      expect(page.network.listening, 1);
      page.network.say(isUp: true);
      await letLand(tester);
      expect(page.service.loads, hasLength(2));
      expect(page.network.listening, 0);
      // It fails for another reason, and isn't tried again.
      await page.fail(_slow);
      expect(_text("You're offline"), findsNothing);
      page.network
        ..say(isUp: false)
        ..say(isUp: true);
      await letLand(tester);
      expect(page.service.loads, hasLength(2));
      expect(page.network.listening, 0);
    });

    testWidgets('a device that says both is asked once', (tester) async {
      final page = await openTitle(tester, _series());
      page.network.answer = Completer()..complete(false);
      await page.fail(_gone);
      await letLand(tester);
      expect(page.service.loads, hasLength(2), reason: 'it hears "up" at once');
      await page.fail(_gone);
      await letLand(tester);
      expect(page.service.loads, hasLength(2));
      expect(_text("You're offline"), findsOneWidget);
    });

    testWidgets('a page under another one waits until it is seen again', (
      tester,
    ) async {
      final page = await openTitle(tester, _series());
      page.network.say(isUp: false);
      await page.fail(_gone);
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      unawaited(
        navigator.push(
          PageRouteBuilder<void>(
            pageBuilder: (_, _, _) =>
                const ColoredBox(color: Color(0xFF000000)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      page.network.say(isUp: true);
      await letLand(tester);
      expect(page.service.loads, hasLength(1));
      navigator.pop();
      await tester.pumpAndSettle();
      expect(page.service.loads, hasLength(2));
    });

    testWidgets('a device that takes its time holds nothing back for longer '
        'than a moment, and is believed later', (tester) async {
      final page = await openTitle(tester, _series());
      final answer = page.network.answer = Completer();
      page.network.say(isUp: false);
      page.service.loads.single.fail(_gone);
      await tester.pump();
      expect(_block, findsNothing);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      expect(_text("Couldn't connect"), findsOneWidget);
      answer.complete(false);
      await letLand(tester);
      expect(_text("You're offline"), findsOneWidget);
    });

    testWidgets('one that goes while a load succeeds says nothing', (
      tester,
    ) async {
      final page = await openTitle(tester, _series());
      page.network.say(isUp: false);
      await page.land();
      expect(_play, findsOneWidget);
      expect(page.network.asked, 1, reason: 'as the page opened, and no more');
    });
  });

  group('Retry and the focus', () {
    testWidgets('two presses are one load, and the page is back in its loading '
        'look at once', (tester) async {
      final loaded = _series();
      final page = await openTitle(tester, loaded, seed: _seed(loaded));
      await page.fail(_slow);
      final at = tester.getCenter(_retry);
      await tester.tapAt(at);
      await tester.tapAt(at);
      await tester.pump();
      expect(page.service.loads, hasLength(2));
      expect(find.byType(EpisodeSkeletons), findsOneWidget);
      expect(_play, findsOneWidget);
    });

    testWidgets('with a keyboard it goes from Play to Retry, and back to Play '
        'as the title loads anew, where it stays', (tester) async {
      final loaded = _series();
      final page = await openTitle(
        tester,
        loaded,
        preset: _tablet,
        seed: _seed(loaded),
      );
      await _focusOnPlay(tester);
      await page.fail(_slow);
      await tester.pumpAndSettle();
      expectFocus('title-retry');
      await press(tester, 'O');
      await tester.pump();
      await tester.pump();
      expectFocus('title-play');
      page.service.loads.last.answer(loaded);
      await letLand(tester);
      await tester.pumpAndSettle();
      expectFocus('title-play');
      expect(page.navigator.launches, isEmpty);
    });

    testWidgets('it goes to what the state offers: Verify in the box, else '
        'Find sources, which stays, else Back', (tester) async {
      final page = await openTitle(tester, _series(), preset: _tablet);
      await _focusOnPlay(tester);
      await _meets(tester, page);
      await page.fail(_check);
      await tester.pumpAndSettle();
      expectFocus('title-checks.verify');

      final film = tmdbLoaded();
      final keyless = await openTitle(
        tester,
        film,
        preset: _tablet,
        seed: _seed(film),
        history: begunAt(film.item.url),
        prepare: findsLinks,
      );
      await _focusOnPlay(tester);
      await keyless.fail(const TmdbNoKey());
      await tester.pumpAndSettle();
      expectFocus('title-find-streams');

      final missing = await openTitle(tester, _series(), preset: _tablet);
      await _focusOnPlay(tester);
      missing.service.loads.single.answer(null);
      await letLand(tester);
      await tester.pumpAndSettle();
      expectFocus('title-retry');

      final views = viewStream();
      await openTitle(
        tester,
        _series(),
        preset: _tablet,
        seed: _seed(_series()),
        views: views.stream,
      );
      await _focusOnPlay(tester);
      views.add(const SearchableProviders([], safeStart: true));
      await tester.pumpAndSettle();
      expectFocus('title-back');
    });
  });

  // Android's and iOS' engines say the live node's own words, and nothing where
  // a node inside it has them (plan 7C).
  testWidgets('a screen reader hears each state from one node, which holds its '
      'words', (tester) async {
    final semantics = tester.ensureSemantics();
    try {
      final loaded = _series();
      final page = await openTitle(tester, loaded, seed: _seed(loaded));
      // The grey episodes under it are live as well, and say "Loading…".
      void expectHeard(String words) => expect(
        find.semantics.byPredicate(
          (node) =>
              node.flagsCollection.isLiveRegion && node.label.contains(words),
        ),
        findsOne,
        reason: words,
      );
      await tester.pump(const Duration(milliseconds: 8100));
      expectHeard('Still loading');
      await page.fail(_slow);
      expectHeard('It took too long');
    } finally {
      semantics.dispose();
    }
  });

  for (final (locale, text) in const [
    (Locale('en'), 2.0),
    (Locale('hi'), 2.0),
    (Locale('kn'), 2.0),
    (Locale('ar'), 1.0),
  ]) {
    testWidgets('${locale.languageCode} at $text: every state fits 320 dp', (
      tester,
    ) async {
      final l10n = lookupAppLocalizations(locale);
      for (final failure in <Object>[
        _slow,
        _gone,
        const ExtensionHttpFailed(skyPlugin, 503, 'a-very-long-name.$_host'),
        _check,
      ]) {
        final loaded = _series();
        final page = await openTitle(
          tester,
          loaded,
          seed: _seed(loaded),
          window: const Size(320, 568),
          textScale: text,
          locale: locale,
        );
        page.network.say(isUp: failure != _gone);
        await page.fail(failure);
        expect(tester.takeException(), isNull);
        final position = tester
            .state<ScrollableState>(find.byType(Scrollable).first)
            .position;
        position.jumpTo(position.maxScrollExtent);
        await tester.pump();
        expect(_retry.hitTestable(), findsOneWidget);
        expect(_text(l10n.retry), findsOneWidget);
      }
    });
  }
}

/// Puts the focus on Play by a keyboard.
Future<void> _focusOnPlay(WidgetTester tester) async {
  for (var i = 0; i < 6 && focusedStopId() != 'title-play'; i++) {
    await press(tester, 'D');
  }
  expectFocus('title-play');
}
