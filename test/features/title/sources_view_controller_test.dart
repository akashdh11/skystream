// Plan 4A (Task 4A-6): the controller of one open sources panel: when it makes
// a view, whom it asks and what it tests, and that nothing of it outlives the
// panel. What a view says is `sources_view_test.dart`'s.
import 'dart:async' show Completer;

import 'package:flutter/scheduler.dart' show SchedulerBinding;
import 'package:flutter/services.dart' show ByteData;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_secure_storage/flutter_secure_storage.dart'
    show FlutterSecureStorage;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show Episode, ExtensionId, ExtensionSystem, TmdbKind;
import 'package:sky_data/sky_data.dart' show Preferences;
import 'package:sky_extensions/sky_extensions.dart';
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/extensions/host_checks.dart'
    show hostChecksProvider;
import 'package:skystream/common/extensions/searchable_providers.dart'
    show SearchableProviders, searchableProvidersProvider;
import 'package:skystream/common/extensions/sources_calls.dart';
import 'package:skystream/common/extensions/sources_request.dart'
    show SourcesRequest;
import 'package:skystream/common/extensions/title_service.dart'
    show LoadedTitle;
import 'package:skystream/common/l10n/app_locale.dart' show appLocaleProvider;
import 'package:skystream/common/l10n/app_texts.dart';
import 'package:skystream/common/sources/source_filter_strip.dart'
    show SourceFilter;
import 'package:skystream/core/utils/stream_quality_sorter.dart'
    show heightOrderOf, heightOrderProvider;
import 'package:skystream/features/settings/settings.dart'
    show QualityPreference;
import 'package:skystream/features/title/application/sources_by_hand.dart'
    show NuvioAim;
import 'package:skystream/features/title/application/sources_view_controller.dart';

import '../../app/support/test_preferences.dart';
import '../../support/search_fakes.dart' show FakeSearchHostChecks;
import 'support/sources_view_support.dart';

/// One open panel: whom it asks and what it tests, both answered by hand.
final class _Open {
  /// Watched from now on, or by a widget alone ([isWatched] false).
  _Open({
    LoadedTitle? title,
    Episode? episode,
    bool hasTmdbKey = false,
    bool isWatched = true,
    this.heights,
    this.prefs,
    FakeSourcesCalls? calls,
  }) : request = SourcesRequest(title: title ?? tmdbLoaded(), episode: episode),
       calls = calls ?? FakeSourcesCalls(hasTmdbKey: hasTmdbKey) {
    if (isWatched) _panel = container.listen(provider, (_, _) {});
  }

  final SourcesRequest request;
  final FakeSourcesCalls calls;

  /// Says which height is best on this device; without it the highest is.
  final Future<HeightOrder?> Function()? heights;

  /// The settings that have the app's language; without them it is English.
  final Preferences? prefs;
  final probe = FakeLinkProbe();
  late final provider = sourcesViewControllerProvider(request);
  late final container = ProviderContainer.test(overrides: overrides(calls));
  ProviderSubscription<SourcesView>? _panel;

  /// What it stands on, asking through [calls].
  List<Override> overrides(SourcesCalls calls) => [
    sourcesCallsProvider.overrideWithValue(calls),
    linkProbeServiceProvider.overrideWithValue(probe),
    hostChecksProvider.overrideWithValue(FakeSearchHostChecks()),
    heightOrderProvider.overrideWithValue(heights ?? () async => null),
    searchableProvidersProvider.overrideWithValue(
      const AsyncData(SearchableProviders([])),
    ),
    if (prefs case final prefs?)
      preferencesProvider.overrideWithValue(prefs)
    else
      appLocaleProvider.overrideWithBuild((ref, _) => const Locale('en')),
  ];

  SourcesViewController get controller => container.read(provider.notifier);
  SourcesView get view => container.read(provider);

  /// Its chip called [name].
  SourceFilter chip(String name) =>
      view.filters.singleWhere((chip) => chip.name == name);

  /// The line of Details that is called [name].
  SourcesFinder line(String name) =>
      view.details.finders.singleWhere((line) => line.name == name);

  /// Stremio's add-ons say how far they are, and give [links].
  void addons(
    Map<StremioAddon, StremioQueryOutcome> outcomes, [
    List<StremioStream> links = const [],
  ]) => calls.stremioCalls.last.send(
    StremioStreamsProgress(
      statuses: [
        for (final MapEntry(key: addon, value: outcome) in outcomes.entries)
          stremioStatus(addon, outcome),
      ],
      streams: links,
      ids: const ['tt900000001'],
      isLoading: true,
    ),
  );

  /// Stremio has no add-on that is on.
  void noAddons() => calls.stremioCalls.last.send(
    const StremioStreamsProgress(gap: StremioStreamsGap.noStreamAddons),
  );

  /// Nuvio's scrapers say how far they are, and give [links].
  void scrapers(
    Map<ExtensionId, NuvioRunOutcome> outcomes, [
    List<NuvioStream> links = const [],
  ]) => calls.nuvioCalls.last.send(
    NuvioStreamsProgress(
      statuses: [
        for (final MapEntry(key: scraper, value: outcome) in outcomes.entries)
          nuvioStatus(scraper, outcome),
      ],
      streams: links,
      isLoading: true,
    ),
  );

  /// The panel goes: nobody watches it any more.
  void close() => _panel!.close();
}

/// A panel with Nuvio alone, after its scraper gave a link of each of
/// [heights], called and numbered from 1 on, and their tests began.
Future<_Open> _nuvioPanel(WidgetTester tester, List<int> heights) async {
  final panel = _Open();
  await _giveHeights(tester, panel, heights);
  return panel;
}

/// [panel]'s one scraper gives a link of each of [heights].
Future<void> _giveHeights(
  WidgetTester tester,
  _Open panel,
  List<int> heights,
) async {
  await tester.pump();
  panel
    ..noAddons()
    ..scrapers(
      {scraperOne: NuvioRunOutcome.links},
      [
        for (final (i, height) in heights.indexed)
          nuvioStream(
            scraperOne,
            'https://cdn.test/${i + 1}',
            quality: '${height}p',
          ),
      ],
    );
  await tester.idle();
  await tester.pump();
}

const _links = StremioQueryOutcome.links;
const _pending = StremioQueryOutcome.pending;

/// Whether a frame was asked for.
bool get _isFrameDue => SchedulerBinding.instance.hasScheduledFrame;

void main() {
  group('the order of the heights', () {
    testWidgets('is the one that suits this device: the first is what covers '
        'its screen', (tester) async {
      final panel = _Open(
        heights: () async => heightOrderOf(QualityPreference.automatic),
      );
      await _giveHeights(tester, panel, [2160, 720, 1080]);
      expect(rowsOf(panel.view), {
        'top': [3],
        'ready': [1, 2],
      });
      // In another language too.
      panel.container.read(appLocaleProvider.notifier).state = const Locale(
        'hi',
      );
      await tester.pump();
      expect(rowsOf(panel.view), {
        'top': [3],
        'ready': [1, 2],
      });
    });

    testWidgets('no link is shown before it is known, and nothing moves then', (
      tester,
    ) async {
      final known = Completer<HeightOrder?>();
      final panel = _Open(heights: () => known.future);
      await _giveHeights(tester, panel, [2160, 720, 1080]);
      expect(rowsOf(panel.view), isEmpty);
      known.complete(heightOrderOf(QualityPreference.q720));
      await tester.idle();
      await tester.pump();
      expect(rowsOf(panel.view), {
        'top': [2],
        'ready': [3, 1],
      });
    });

    testWidgets('a height that a test found counts by it too', (tester) async {
      final panel = _Open(
        heights: () async => heightOrderOf(QualityPreference.automatic),
      );
      await _giveHeights(tester, panel, [1080, 720]);
      expect(rowsOf(panel.view)['top'], [1]);
      panel.probe['1'].answer(tested(LinkTestOutcome.works, height: 480));
      panel.probe['2'].answer(tested(LinkTestOutcome.works, height: 1080));
      await tester.idle();
      await tester.pump();
      expect(rowsOf(panel.view)['top'], [2]);
    });
  });

  group('a view is made', () {
    testWidgets('at once, for the frame the panel opens in, and nobody is '
        'asked before that one is drawn', (tester) async {
      final panel = _Open(isWatched: false);
      final drawn = <SourcesView>[];
      int? asked;
      tester.binding.addPostFrameCallback(
        (_) => asked = panel.calls.scopes.length,
      );
      await tester.pumpWidget(_Drawn(panel, drawn.add));
      expect(asked, 0);
      expect(panel.calls.scopes, hasLength(2));
      expect(
        drawn.single.status,
        const SourcesStatus(text: 'Searching for sources…', isGathering: true),
      );
      expect(drawn.single.isWaiting, isTrue);
      expect(drawn.single.empty, isNull);
      expect(chipsOf(drawn.single), ['1080p+']);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('once for ten answers in one frame, and drawn in that very '
        'frame', (tester) async {
      final panel = _Open();
      final drawn = <SourcesView>[];
      await tester.pumpWidget(_Drawn(panel, drawn.add));
      await tester.pump();
      drawn.clear();
      final made = panel.controller.debugViews;

      final addons = [
        for (var n = 1; n <= 10; n++)
          stremioAddon('https://a$n.test/manifest.json', 'Addon $n'),
      ];
      for (var n = 1; n <= 10; n++) {
        panel.addons(
          {
            for (final (i, addon) in addons.indexed)
              addon: i < n ? _links : _pending,
          },
          [
            for (final addon in addons.take(n))
              stremioStream(addon, 'https://cdn.test/${addon.name}'),
          ],
        );
        await tester.idle();
      }
      expect(panel.controller.debugViews, made);
      await tester.pump();
      expect(panel.controller.debugViews, made + 1);
      expect(drawn, hasLength(1));
      expect(drawn.single.status.text, 'Searching for sources… 10/10');
      expect(rowsOf(drawn.single).values.expand((rows) => rows), hasLength(10));
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('never without news: no frame is asked for', (tester) async {
      final panel = _Open();
      await tester.pump();
      await tester.pump();
      final made = panel.controller.debugViews;
      for (var n = 0; n < 3; n++) {
        expect(_isFrameDue, isFalse);
        await tester.pump(const Duration(seconds: 1));
      }
      expect(panel.controller.debugViews, made);

      panel.addons({addonA: _pending});
      await tester.idle();
      expect(_isFrameDue, isTrue);
      await tester.pump();
      expect(panel.view.status.text, 'Searching for sources… 0/1');
      expect(_isFrameDue, isFalse);
    });

    testWidgets('not while a finger is down, and once when it is up', (
      tester,
    ) async {
      final panel = _Open();
      await tester.pump();
      await tester.pump();
      // A frame that was asked for before the finger came waits as well.
      panel.addons({addonA: _pending, addonB: _pending});
      await tester.idle();
      final made = panel.controller.debugViews;
      panel.controller.hold(true);
      await tester.pump();
      for (final outcome in [_pending, _links]) {
        panel.addons(
          {addonA: _links, addonB: outcome},
          [stremioStream(addonA, 'https://cdn.test/1')],
        );
        await tester.idle();
        expect(_isFrameDue, isFalse);
        await tester.pump();
      }
      expect(panel.controller.debugViews, made);
      expect(panel.view.sections, isEmpty);

      panel.controller.hold(false);
      expect(panel.controller.debugViews, made);
      expect(_isFrameDue, isTrue);
      await tester.pump();
      expect(panel.controller.debugViews, made + 1);
      expect(rowsOf(panel.view), {
        'top': [1],
      });
    });

    testWidgets('once the last of two fingers is up; one that brought no news '
        'asks for nothing', (tester) async {
      final panel = _Open();
      await tester.pump();
      await tester.pump();
      panel.controller
        ..hold(true)
        ..hold(false);
      expect(_isFrameDue, isFalse);

      // One too many says nothing of the next finger.
      panel.controller
        ..hold(false)
        ..hold(true)
        ..hold(true);
      panel.addons({addonA: _pending});
      await tester.idle();
      panel.controller.hold(false);
      expect(_isFrameDue, isFalse);
      panel.controller.hold(false);
      expect(_isFrameDue, isTrue);
      await tester.pump();
      expect(panel.view.status.text, 'Searching for sources… 0/1');
    });
  });

  group('it asks', () {
    testWidgets('for the episode it was opened for', (tester) async {
      final panel = _Open(
        title: tmdbLoaded(
          kind: TmdbKind.tv,
          id: 1001,
          title: 'Stand-in Series 1001',
          imdbId: 'tt910001001',
          seasons: const [1, 2],
        ),
        episode: tmdbEpisodesAt(1001, 2, 3)[0],
      );
      await tester.pump();
      final addons = panel.calls.stremioCalls.single.request;
      expect((addons.season, addons.episode), (2, 1));
      final scrapers = panel.calls.nuvioCalls.single.request;
      expect((scrapers.season, scrapers.episode), (2, 1));
      expect(panel.view.details.asked, 'Stand-in Series 1001 S2 E1');
    });

    testWidgets('scrapers for a title with an IMDb id alone only when there is '
        'a TMDB key', (tester) async {
      final without = _Open(title: stremioLoaded());
      final withKey = _Open(title: stremioLoaded(), hasTmdbKey: true);
      await tester.pump();
      await tester.pump();
      expect(without.calls.stremioCalls, hasLength(1));
      expect(without.calls.nuvioCalls, isEmpty);
      expect(without.line('Nuvio').text, 'This title needs a TMDB key');
      expect(withKey.calls.nuvioCalls.single.request.tmdbId, 'tt0816692');
    });

    testWidgets(
      "no scraper for a show's only video without a number, and it is "
      'not said that a key would help',
      (tester) async {
        final show = _Open(
          title: stremioLoaded(
            type: 'series',
            videos: const [StremioVideo(id: 'pilot', title: 'Pilot')],
          ),
          hasTmdbKey: true,
        );
        await tester.pump();
        await tester.pump();
        expect(show.calls.stremioCalls, hasLength(1));
        expect(show.calls.nuvioCalls, isEmpty);
        expect(show.line('Nuvio').text, "It doesn't handle this kind of title");
      },
    );

    testWidgets(
      'by hand for the only episode of a show, as for its own title',
      (tester) async {
        final show = _Open(
          title: stremioLoaded(
            type: 'series',
            moviedbId: 1001,
            videos: const [
              StremioVideo(id: 'one', title: 'One', season: 1, episode: 1),
            ],
          ),
        );
        await tester.pump();
        await tester.pump();
        show.controller.searchByHand(const NuvioAim(id: '1399'));
        await tester.pump();
        expect(
          [
            for (final FakeNuvioCall(:request) in show.calls.nuvioCalls)
              (request.normalizedId, request.type, request.season),
          ],
          [('1001', 'tv', 1), ('1399', 'tv', 1)],
        );
      },
    );
  });

  // What becomes of the list then is link_gatherer_test.dart's.
  group('while it is open it asks', () {
    /// A panel with an answer of add-on A, over which something came and went
    /// where it [wasCovered].
    Future<_Open> opened(WidgetTester tester, {bool wasCovered = true}) async {
      final panel = _Open(calls: _CallsOfTheApp());
      await tester.pump();
      panel.addons({addonA: _links});
      await tester.pump();
      if (wasCovered) {
        panel.controller
          ..cover(true)
          ..cover(false);
      }
      await tester.pump(const Duration(seconds: 1));
      return panel;
    }

    /// Whom each ask of Stremio's was for.
    List<Set<ExtensionId>?> asked(_Open panel) => [
      for (final call in panel.calls.stremioCalls) call.only,
    ];

    testWidgets('nobody for what the registries say as they are listened to, '
        'though who is on has nothing for the title', (tester) async {
      final panel = _Open(
        calls: _CallsOfTheApp()..ids[ExtensionSystem.nuvio] = {scraperOne},
      );
      await tester.pump();
      panel.noAddons();
      panel.calls.nuvioCalls.single.send(const NuvioStreamsProgress());
      await tester.pump(const Duration(seconds: 1));
      panel.controller
        ..cover(true)
        ..cover(false);
      await tester.pump(const Duration(seconds: 1));
      expect(asked(panel), [null]);
      expect(panel.calls.nuvioCalls, hasLength(1));
    });

    testWidgets('for one whose install began before it was opened', (
      tester,
    ) async {
      final panel = await opened(tester, wasCovered: false);
      expect(asked(panel), [null]);
      panel.calls.switchOn(addons: 2, ids: {addonA.id, addonB.id});
      await tester.pump(const Duration(seconds: 1));
      expect(asked(panel), [
        null,
        {addonB.id},
      ]);
      await tester.pump(const Duration(seconds: 1));
      expect(asked(panel), hasLength(2));
    });

    testWidgets('for those who come after the return, once for several at a '
        'time', (tester) async {
      final panel = await opened(tester);
      expect(asked(panel), [null]);
      final (three, four) = (
        stremioAddon('https://three.test/manifest.json', 'Three'),
        stremioAddon('https://four.test/manifest.json', 'Four'),
      );
      panel.calls
        ..switchOn(addons: 2, ids: {addonA.id, addonB.id})
        ..switchOn(addons: 3, ids: {addonA.id, addonB.id, three.id});
      await tester.pump(const Duration(seconds: 1));
      expect(asked(panel), [
        null,
        {addonB.id, three.id},
      ]);
      panel.addons({addonB: _links, three: _pending});
      await tester.pump();
      panel.calls.switchOn(
        addons: 4,
        ids: {addonA.id, addonB.id, three.id, four.id},
      );
      await tester.pump(const Duration(seconds: 1));
      expect(asked(panel).last, {four.id});
      expect(asked(panel), hasLength(3));
    });

    testWidgets('for one who comes just before it is covered again on the next '
        'return, and not under that', (tester) async {
      final panel = await opened(tester);
      panel.calls.switchOn(addons: 2, ids: {addonA.id, addonB.id});
      await tester.idle();
      panel.controller.cover(true);
      await tester.pump(const Duration(seconds: 1));
      expect(asked(panel), [null]);
      panel.controller.cover(false);
      await tester.pump(const Duration(seconds: 1));
      expect(asked(panel), [
        null,
        {addonB.id},
      ]);
    });

    testWidgets('nobody once the panel has gone', (tester) async {
      final panel = await opened(tester);
      panel.calls.switchOn(addons: 2, ids: {addonA.id, addonB.id});
      await tester.idle();
      panel.close();
      await tester.pump(const Duration(seconds: 1));
      expect(asked(panel), [null]);
    });
  });

  group('a TMDB key that was entered over it', () {
    /// A panel of a title with an IMDb id alone, without a key.
    Future<_Open> opened(WidgetTester tester, {bool nuvio = true}) async {
      final panel = _Open(
        title: stremioLoaded(),
        calls: FakeSourcesCalls(nuvioActive: nuvio),
      );
      await tester.pump();
      await tester.pump();
      return panel;
    }

    /// What each ask of Nuvio's scrapers was for.
    List<String> asked(_Open panel) => [
      for (final call in panel.calls.nuvioCalls) call.request.normalizedId,
    ];

    /// Something lies over [panel], [change]s the calls and goes.
    Future<void> under(
      WidgetTester tester,
      _Open panel,
      void Function(FakeSourcesCalls calls) change,
    ) async {
      panel.controller.cover(true);
      change(panel.calls);
      await tester.pump();
      panel.controller.cover(false);
      await tester.pump();
      await tester.pump();
    }

    testWidgets('has the scrapers asked, once, and nobody else', (
      tester,
    ) async {
      final panel = await opened(tester);
      expect(panel.line('Nuvio').text, 'This title needs a TMDB key');
      await under(tester, panel, (_) {});
      expect(asked(panel), isEmpty);
      await under(tester, panel, (calls) => calls.hasTmdbKey = true);
      expect(asked(panel), ['tt0816692']);
      panel.scrapers({scraperOne: NuvioRunOutcome.empty});
      await tester.pump();
      await tester.pump();
      expect(panel.line('Scraper One').text, isNot(contains('TMDB')));
      await under(tester, panel, (_) {});
      expect(asked(panel), hasLength(1));
      expect(panel.calls.stremioCalls, hasLength(1));
    });

    testWidgets('has one asked that was switched on with it', (tester) async {
      final panel = await opened(tester, nuvio: false);
      await under(tester, panel, (calls) {
        calls
          ..hasTmdbKey = true
          ..switchOn(scrapers: 1, ids: {scraperOne});
      });
      expect(asked(panel), ['tt0816692']);
    });

    testWidgets('changes nothing for a title that was named by hand', (
      tester,
    ) async {
      final panel = await opened(tester);
      panel.controller.searchByHand(const NuvioAim(id: '1399'));
      await tester.pump();
      await under(tester, panel, (calls) => calls.hasTmdbKey = true);
      expect(asked(panel), ['1399']);
    });
  });

  group('the links', () {
    testWidgets('are tested in the order they are shown, hidden ones last, and '
        'all of them', (tester) async {
      final panel = _Open();
      await tester.pump();
      panel.noAddons();
      await tester.idle();
      await tester.pump();
      panel.controller.toggle(panel.chip('1080p'));
      panel.scrapers(
        {scraperOne: NuvioRunOutcome.links},
        [
          for (final (name, quality) in [
            ('sd', '480p'),
            ('hd', '720p'),
            ('full', '1080p'),
            ('four', '2160p'),
          ])
            nuvioStream(scraperOne, 'https://cdn.test/$name', quality: quality),
        ],
      );
      await tester.idle();
      expect(panel.probe.asked, isEmpty);
      await tester.pump();
      expect(panel.probe.names, ['four', 'full', 'hd', 'sd']);
      expect(rowsOf(panel.view), {
        'top': [4],
        'ready': [3],
      });
      expect(rowOf(panel.view, 4).reach, SourceReach.checking);
    });

    testWidgets('one that fails its test goes down in the next frame; the one '
        'that is held goes when the hold ends', (tester) async {
      final panel = await _nuvioPanel(tester, [2160, 1080, 720]);
      expect(rowsOf(panel.view), {
        'top': [1],
        'ready': [2, 3],
      });
      panel.controller.held(1);
      expect(_isFrameDue, isFalse);
      panel.probe['1'].answer(testRefused);
      panel.probe['2'].answer(testRefused);
      await tester.idle();
      await tester.pump();
      expect(rowsOf(panel.view), {
        'top': [1],
        'ready': [3],
        'unavailable': [2],
      });
      expect(rowOf(panel.view, 1).reason, 'Blocked (403)');

      panel.controller.held(null);
      expect(_isFrameDue, isTrue);
      await tester.pump();
      expect(rowsOf(panel.view), {
        'top': [3],
        'unavailable': [1, 2],
      });
      // Nothing is kept back any more, so the next ones are no news.
      panel.controller
        ..held(3)
        ..held(null);
      expect(_isFrameDue, isFalse);
    });

    testWidgets('what a test finds moves a link, and goes to the player with '
        'it; its text is not read again', (tester) async {
      final panel = await _nuvioPanel(tester, [1080, 720]);
      final read = LinkFacts.debugReads;
      panel.probe['2'].answer(tested(LinkTestOutcome.works, height: 2160));
      await tester.idle();
      await tester.pump();
      expect(rowsOf(panel.view), {
        'top': [2],
        'ready': [1],
      });
      final pick = panel.controller.pick(1)!;
      expect([for (final link in pick.links) link.id], [1, 2]);
      expect(pick.links.last.toStreamResult()!.quality, 2160);
      expect(panel.controller.pick(3), isNull);
      expect(LinkFacts.debugReads, read);
    });
  });

  group('the person', () {
    testWidgets('presses chips, which a refresh keeps; it asks everyone anew, '
        'and gives new numbers', (tester) async {
      final panel = _Open();
      await tester.pump();
      List<StremioStream> links() => [
        stremioStream(addonA, 'https://cdn.test/1', name: '720p'),
        stremioStream(addonA, 'https://cdn.test/2'),
      ];
      panel.addons({addonA: _links}, links());
      await tester.idle();
      await tester.pump();
      expect(rowsOf(panel.view), {
        'top': [2],
        'ready': [1],
      });
      panel.controller.toggle(panel.chip('1080p'));
      await tester.pump();
      expect(rowsOf(panel.view), {
        'top': [2],
      });

      panel.controller.refresh();
      await tester.pump();
      expect(panel.view.sections, isEmpty);
      expect(panel.view.isWaiting, isTrue);
      expect(chipsOf(panel.view), ['[1080p+]']);
      expect(panel.calls.stremioCalls, hasLength(2));
      expect(panel.calls.stremioCalls.first.cancelled, isTrue);
      expect(panel.calls.stremioCalls.last.again, isTrue);
      expect(panel.calls.nuvioCalls.last.again, isTrue);
      panel.addons({addonA: _links}, links());
      await tester.idle();
      await tester.pump();
      expect(rowsOf(panel.view), {
        'top': [4],
      });
    });

    testWidgets('takes every chip off at once', (tester) async {
      final panel = await _nuvioPanel(tester, [720, 480]);
      panel.controller
        ..toggle(panel.chip('1080p'))
        ..toggle(panel.chip('tested'));
      await tester.pump();
      expect(chipsOf(panel.view), ['[1080p+]', '[Tested]']);
      expect(panel.view.sections, isEmpty);
      panel.controller.clearFilters();
      await tester.pump();
      expect(chipsOf(panel.view), ['1080p+', 'Tested']);
      expect(rowsOf(panel.view), {
        'top': [1],
        'ready': [2],
      });
    });

    testWidgets('a chip that went with a refresh is off when a Retry brings '
        'such links', (tester) async {
      final panel = _Open();
      Future<void> answer(
        Map<StremioAddon, StremioQueryOutcome> outcomes,
        List<StremioStream> links,
      ) async {
        panel.addons(outcomes, links);
        await tester.idle();
        await tester.pump();
      }

      final direct = stremioStream(addonA, 'https://cdn.test/1');
      final torrent = stremioTorrent(addonB);
      await tester.pump();
      panel.scrapers(const {});
      await answer({addonA: _links, addonB: _links}, [direct, torrent]);
      panel.controller
        ..toggle(panel.chip('torrent'))
        ..refresh();
      await tester.pump();
      expect(chipsOf(panel.view), ['1080p+', 'All', '[Torrent]']);
      panel.scrapers(const {});
      await answer(
        {addonA: _links, addonB: StremioQueryOutcome.failed},
        [direct],
      );
      expect(chipsOf(panel.view), ['1080p+']);

      panel.controller.retry(panel.line('Addon B'));
      await answer({addonB: _links}, [torrent]);
      expect(chipsOf(panel.view), ['1080p+', '[All]', 'Direct', 'Torrent']);
    });

    testWidgets('opens and closes the ones that are unavailable, until a '
        'refresh', (tester) async {
      final panel = await _nuvioPanel(tester, [1080]);
      Future<void> refuse() async {
        panel.probe['1'].answer(testRefused);
        await tester.idle();
        await tester.pump();
      }

      await refuse();
      expect(panel.view.sections.single.open, isTrue);
      panel.controller.openUnavailable(false);
      await tester.pump();
      expect(panel.view.sections.single.open, isFalse);
      panel.controller.openUnavailable(true);
      await tester.pump();
      expect(panel.view.sections.single.open, isTrue);

      panel.controller
        ..openUnavailable(false)
        ..refresh();
      await tester.idle();
      panel
        ..noAddons()
        ..scrapers(
          {scraperOne: NuvioRunOutcome.links},
          [nuvioStream(scraperOne, 'https://cdn.test/1')],
        );
      await tester.idle();
      await tester.pump();
      await refuse();
      expect(panel.view.sections.single.open, isTrue);
    });

    testWidgets('asks one finder again, or all that failed: a system that '
        'stopped too', (tester) async {
      final panel = _Open();
      await tester.pump();
      const down = StremioQueryOutcome.failed;
      panel.addons(
        {addonA: _links, addonB: down, cinema: down},
        [stremioStream(addonA, 'https://cdn.test/1')],
      );
      panel.calls.nuvioCalls.single.fail(StateError('It broke'));
      await tester.idle();
      await tester.pump();
      expect(panel.line('Addon B').canRetry, isTrue);
      expect(panel.line('Nuvio').canRetry, isTrue);

      panel.controller.retry(panel.line('Addon B'));
      expect(panel.calls.stremioCalls.last.only, {addonB.id});
      expect(panel.calls.stremioCalls.last.again, isTrue);
      expect(panel.calls.nuvioCalls, hasLength(1));
      await tester.pump();
      expect(panel.line('Addon B').text, 'Waiting…');

      panel.controller.retry();
      expect(panel.calls.stremioCalls.last.only, {cinema.id});
      expect(panel.calls.nuvioCalls, hasLength(2));
      panel.calls.nuvioCalls.last.fail(StateError('It broke again'));
      await tester.idle();
      await tester.pump();
      panel.controller.retry(panel.line('Nuvio'));
      expect(panel.calls.nuvioCalls, hasLength(3));
    });

    testWidgets('speaks another language: the words change, and nobody is '
        'asked again', (tester) async {
      final panel = _Open();
      await tester.pump();
      panel.addons(
        {addonA: _links},
        [stremioStream(addonA, 'https://cdn.test/1')],
      );
      await tester.idle();
      await tester.pump();
      panel.container.read(appLocaleProvider.notifier).state = const Locale(
        'hi',
      );
      await tester.pump();
      final hindi = lookupAppLocalizations(const Locale('hi'));
      expect(panel.view.title, hindi.sources);
      expect(panel.view.sections.single.heading, hindi.sourcesTopPick);
      expect(rowsOf(panel.view), {
        'top': [1],
      });
      // Nor when what it asks through is made anew.
      final anew = FakeSourcesCalls();
      panel.container.updateOverrides(panel.overrides(anew));
      expect(panel.container.read(sourcesCallsProvider), same(anew));
      await tester.pump(const Duration(seconds: 1));
      expect(rowsOf(panel.view), {
        'top': [1],
      });
      expect([...panel.calls.scopes, ...anew.scopes], hasLength(2));
    });

    testWidgets('speaks a language whose texts are still being read: the words '
        'are English until they are there', (tester) async {
      final file = Completer<ByteData>();
      final fromDisk = debugReadTexts;
      addTearDown(() => debugReadTexts = fromDisk);
      debugReadTexts = (_) => file.future;
      keepTexts(const Locale('en'));
      // With settings, the debrid keys are asked for too.
      FlutterSecureStorage.setMockInitialValues({});
      final panel = _Open(prefs: await testPreferences({'language': 'hi'}));
      await tester.pump();
      expect(panel.view.title, 'Sources');
      final asked = panel.calls.scopes.length;
      file.complete(await fromDisk!('lib/l10n/generated/texts/hi.json'));
      await tester.pump();
      await tester.pump();
      expect(
        panel.view.title,
        lookupAppLocalizations(const Locale('hi')).sources,
      );
      expect(
        panel.calls.scopes,
        hasLength(asked),
        reason: 'nobody is asked again',
      );
    });
  });

  group('the panel goes', () {
    testWidgets('in the middle of everything: every call and every test ends, '
        'and nothing is waited for or heard any more', (tester) async {
      final panel = await _nuvioPanel(tester, [2160, 1080]);
      // One scraper runs, one test has ended and one runs, a frame is due.
      panel.probe['1'].answer(testWorks);
      panel.scrapers({
        scraperOne: NuvioRunOutcome.links,
        scraperTwo: NuvioRunOutcome.running,
      });
      await tester.idle();
      expect(_isFrameDue, isTrue);
      final controller = panel.controller;
      final made = controller.debugViews;

      panel.close();
      await tester.pump(const Duration(seconds: 1));
      expect(
        panel.calls.scopes.map((scope) => scope.isCancelled),
        everyElement(isTrue),
      );
      expect(panel.calls.stremioCalls.single.listened, isFalse);
      expect(panel.calls.nuvioCalls.single.listened, isFalse);
      expect(panel.probe['2'].scope.isCancelled, isTrue);
      expect(SchedulerBinding.instance.transientCallbackCount, 0);
      panel.scrapers({scraperTwo: NuvioRunOutcome.links});
      await tester.idle();
      expect(_isFrameDue, isFalse);
      expect(controller.debugViews, made);
    });

    testWidgets('while a finger is down on it', (tester) async {
      final panel = await _nuvioPanel(tester, [2160]);
      final controller = panel.controller..hold(true);
      panel.probe['1'].answer(testWorks);
      await tester.idle();
      panel.close();
      await tester.pump(const Duration(seconds: 1));
      // It is up after the panel has gone.
      controller.hold(false);
      expect(_isFrameDue, isFalse);
      expect(SchedulerBinding.instance.transientCallbackCount, 0);
    });

    testWidgets('before it has asked anybody: then it asks nobody', (
      tester,
    ) async {
      final panel = _Open();
      panel.container.dispose();
      await tester.pump(const Duration(seconds: 1));
      expect(panel.calls.scopes, isEmpty);
      expect(_isFrameDue, isFalse);
    });
  });

  testWidgets('300 links of 12 finders: no text is read again after its stream '
      'was made, and no frame makes more than one view', (tester) async {
    const heights = ['2160p', '1440p', '1080p', '720p', '480p'];
    final addons = [
      for (var i = 0; i < 6; i++)
        stremioAddon('https://a$i.test/manifest.json', 'Addon $i'),
    ];
    final scrapers = [for (var i = 0; i < 6; i++) nuvioScraper('s$i')];
    final addonLinks = [
      for (final addon in addons)
        for (var n = 0; n < 25; n++)
          stremioStream(
            addon,
            'https://cdn.test/${addon.name}/$n',
            name: heights[n % 5],
          ),
    ];
    final scraperLinks = [
      for (final scraper in scrapers)
        for (var n = 0; n < 25; n++)
          nuvioStream(
            scraper,
            'https://cdn.test/${scraper.id}/$n',
            quality: heights[n % 5],
          ),
    ];
    final read = LinkFacts.debugReads;

    final panel = _Open();
    await tester.pump();
    var frames = 0;
    Future<void> frame() async {
      await tester.idle();
      if (_isFrameDue) frames++;
      await tester.pump();
    }

    await frame();
    final made = panel.controller.debugViews;
    frames = 0;
    for (var n = 1; n <= 6; n++) {
      panel
        ..addons({
          for (final (i, addon) in addons.indexed)
            addon: i < n ? _links : _pending,
        }, addonLinks.take(n * 25).toList())
        ..scrapers({
          for (final (i, scraper) in scrapers.indexed)
            scraper: i < n ? NuvioRunOutcome.links : NuvioRunOutcome.running,
        }, scraperLinks.take(n * 25).toList());
      await frame();
    }
    // Six tests at a time, so these are all of them.
    for (var n = 0; n < 25; n++) {
      for (final (i, test) in panel.probe.running.indexed) {
        test.answer(i == 0 ? testRefused : testWorks);
      }
      await frame();
    }
    expect(panel.probe.running, isEmpty);
    expect(panel.view.status.text, '300 sources, 25 unavailable');
    expect(rowsOf(panel.view).values.expand((rows) => rows), hasLength(300));
    expect(rowsOf(panel.view)['unavailable'], hasLength(25));
    expect(LinkFacts.debugReads, read);
    expect(frames, 31);
    expect(panel.controller.debugViews, made + frames);
  });
}

/// Calls whose registries say twice that they changed as they are listened to,
/// as the app's own do: once for each of the two runtimes.
final class _CallsOfTheApp extends FakeSourcesCalls {
  @override
  Stream<void> get registriesChanged => Stream.multi((heard) {
    heard
      ..add(null)
      ..add(null);
    final changes = super.registriesChanged.listen(heard.add);
    heard.onCancel = changes.cancel;
  });
}

/// Draws [panel] as a widget of it would, and says with which view.
class _Drawn extends StatelessWidget {
  const _Drawn(this.panel, this.onBuild);

  final _Open panel;
  final ValueChanged<SourcesView> onBuild;

  @override
  Widget build(BuildContext context) => UncontrolledProviderScope(
    container: panel.container,
    child: Consumer(
      builder: (context, ref, _) {
        onBuild(ref.watch(panel.provider));
        return const SizedBox();
      },
    ),
  );
}
