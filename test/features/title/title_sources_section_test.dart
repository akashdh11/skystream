// Available Sources on the title page (plan 4D, 4D-R6 and R7; Task 4D-4): what
// a person sees of the search, on every kind of device, where the focus goes, and
// what a press opens. Whom the search asks is title_available_sources_test.dart's.
import 'dart:async' show StreamController, unawaited;

import 'package:clock/clock.dart' show clock;
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_test/sky_test.dart';
import 'package:skystream/common/browse/title_seeds.dart';
import 'package:skystream/common/extensions/sources_calls.dart' show FindersOn;
import 'package:skystream/common/extensions/host_checks.dart';
import 'package:skystream/common/extensions/searchable_providers.dart';
import 'package:skystream/common/extensions/title_service.dart'
    show LoadedTitle;
import 'package:skystream/common/net/sign_in_probe.dart'
    show signInProbeProvider;
import 'package:skystream/common/widgets/site_checks_box.dart';
import 'package:skystream/features/title/presentation/title_actions.dart'
    show titlePlayStop;
import 'package:skystream/features/title/presentation/title_find_actions.dart'
    show titleFindStreamsStop;
import 'package:skystream/features/title/presentation/title_sources_section.dart';
import 'package:skystream/features/title/title.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../support/app_golden.dart';
import '../../support/fake_sign_in_probe.dart';
import '../../support/own_way.dart' show expectOwnWay;
import '../../support/page_names.dart' show announced;
import '../../support/search_fakes.dart';
import 'support/page_view_support.dart';
import 'support/sources_fakes.dart';
import 'support/title_fakes.dart' show letLand;
import 'support/watch_fakes.dart' show begunAt;

const _phone = FormFactorPreset.phonePortrait;
const _tv = FormFactorPreset.tv;
const _name = 'Glass Harbor';
const _host = 'vega.test';

final _l10n = AppLocalizationsEn();
final _alpha = skyEntry('alpha', name: 'Alpha');
final _beta = csEntry('Beta', provider: 'Beta');
final _gamma = skyEntry('gamma', name: 'Gamma');

/// A launch without extensions.
const _leftOut = SafeStartDecision(skipExtensions: true, failedStarts: 2);

final _film = tmdbLoaded(id: 7, title: _name, imdbId: 'tt900000007');

final _series = tmdbLoaded(
  kind: TmdbKind.tv,
  id: 8,
  title: _name,
  seasons: const [1, 2],
);

/// The list of the person's providers, which can't be read until it is [now].
final class _Unread {
  SearchableProviders? now;

  late final stream = Stream<SearchableProviders>.multi((listener) {
    if (now case final list?) return listener.add(list);
    listener.addError(StateError('made up'));
  });
}

/// The person has providers, and has switched them all off.
const _allOff = SearchableProviders([], offIn: {ExtensionSystem.skystream});

String _stop(SearchableProvider provider, int index) =>
    'title-source.${provider.id}.$index';

final _section = find.byType(TitleSourcesSection);
final _cards = find.byType(NfSourceCard);
final _slot = find.byKey(const ValueKey('title-sources-slot'));
final _box = find.byType(SiteChecksBox);

/// The page of [title], landed, its search begun among [providers].
Future<OpenPage> _open(
  WidgetTester tester, {
  LoadedTitle? title,
  List<SearchableProvider>? providers,
  FormFactorPreset preset = _phone,
  double textScale = 1,
  Locale? locale,
  bool reduceMotion = false,
  SafeStartDecision decision = SafeStartDecision.normal,
  bool begun = false,
  Map<ExtensionSystem, FindersOn> others = const {},
  Stream<SearchableProviders>? views,
  FakeSignInProbe? wifi,
}) async {
  final page = await openTitle(
    tester,
    title ?? _film,
    history: begun ? begunAt((title ?? _film).item.url) : null,
    prepare: begun ? findsLinks : (page) => page.calls.switchOn(others: others),
    views: views ?? Stream.value(viewOf(providers ?? [_alpha, _beta])),
    preset: preset,
    textScale: textScale,
    locale: locale,
    reduceMotion: reduceMotion,
    decision: decision,
    more: [if (wifi != null) signInProbeProvider.overrideWithValue(wifi)],
  );
  await page.land();
  // A series waits for the season Play is in.
  for (final season in page.service.episodeLoads) {
    season.answer(tmdbEpisodesAt(8, 1, 8));
  }
  await letLand(tester);
  await tester.pumpAndSettle();
  return page;
}

Future<void> _finds(
  OpenPage page,
  SearchableProvider provider,
  List<String> titles,
) async {
  page.sources.searchOf(provider).answer(titles);
  await letLand(page.tester);
  await page.tester.pumpAndSettle();
}

Future<void> _fails(OpenPage page, SearchableProvider provider) async {
  page.sources
      .searchOf(provider)
      .fail(ExtensionTimedOut(provider.plugin, const Duration(seconds: 90)));
  await letLand(page.tester);
  await page.tester.pumpAndSettle();
}

Future<void> _isOffline(OpenPage page, SearchableProvider provider) async {
  page.sources
      .searchOf(provider)
      .fail(ExtensionNetworkFailed(provider.plugin, 'made up'));
  await letLand(page.tester);
  await page.tester.pumpAndSettle();
}

/// [provider]'s site has a check, which stands as [state] says.
Future<void> _meets(
  OpenPage page,
  SearchableProvider provider,
  HostCheckState state, {
  bool silenced = false,
}) async {
  final now = clock.now().add(const Duration(seconds: 1));
  page.checks
    ..put(
      HostCheck(
        host: _host,
        state: state,
        silenced: silenced,
        since: now,
        metAt: now,
        sources: {checkSourceOfProvider(provider.plugin, provider.provider)},
      ),
    )
    ..emit();
  await letLand(page.tester);
}

/// Where the cards stand.
List<Rect> _places(WidgetTester tester) => [
  for (final card in _cards.evaluate())
    tester.getRect(find.byElementPredicate((element) => element == card)),
];

Rect _rectOf(WidgetTester tester, String stop) =>
    tester.getRect(findStop(stop));

void main() {
  setUpAll(loadAppTestFonts);

  group('the slot', () {
    testWidgets('is as high in every state, on every device, and cuts nothing '
        'at any text size', (tester) async {
      final states =
          <String, Future<OpenPage> Function(FormFactorPreset, double)>{
            'asking': (preset, scale) =>
                _open(tester, preset: preset, textScale: scale),
            'cards': (preset, scale) async {
              final page = await _open(
                tester,
                preset: preset,
                textScale: scale,
              );
              await _finds(page, _alpha, [
                '$_name: The Restored and Extended Cut',
              ]);
              await _fails(page, _beta);
              return page;
            },
            'none, and one that failed': (preset, scale) async {
              final page = await _open(
                tester,
                preset: preset,
                textScale: scale,
              );
              await _finds(page, _alpha, const []);
              await _fails(page, _beta);
              return page;
            },
            'none': (preset, scale) async {
              final page = await _open(
                tester,
                preset: preset,
                textScale: scale,
              );
              await _finds(page, _alpha, const []);
              await _finds(page, _beta, const []);
              return page;
            },
            'offline': (preset, scale) async {
              final page = await _open(
                tester,
                preset: preset,
                textScale: scale,
              );
              await _isOffline(page, _alpha);
              await _isOffline(page, _beta);
              return page;
            },
            'nobody on': (preset, scale) => _open(
              tester,
              providers: const [],
              preset: preset,
              textScale: scale,
            ),
            // The longest of the sentences that say why.
            'nobody on who has this kind': (preset, scale) => _open(
              tester,
              providers: const [],
              others: {
                ExtensionSystem.stremio: FindersOn.links,
                ExtensionSystem.nuvio: FindersOn.links,
              },
              preset: preset,
              textScale: scale,
            ),
            'only lists': (preset, scale) => _open(
              tester,
              providers: const [],
              others: {ExtensionSystem.stremio: FindersOn.lists},
              preset: preset,
              textScale: scale,
            ),
            'all switched off': (preset, scale) => _open(
              tester,
              views: Stream.value(_allOff),
              preset: preset,
              textScale: scale,
            ),
            'unread': (preset, scale) => _open(
              tester,
              views: Stream.error(StateError('made up')),
              preset: preset,
              textScale: scale,
            ),
            'safe start': (preset, scale) => _open(
              tester,
              preset: preset,
              textScale: scale,
              decision: _leftOut,
            ),
          };
      for (final (preset, scales, board) in const [
        (_phone, [1.0, 1.3, 2.0], 168.0),
        (FormFactorPreset.tabletPortrait, [1.0, 2.0], 168.0),
        (FormFactorPreset.desktop, [1.0, 1.3, 2.0], 168.0),
        (_tv, [1.0], 126.0),
      ]) {
        for (final scale in scales) {
          final heights = <String, double>{};
          final headers = <String, double>{};
          for (final MapEntry(key: name, value: open) in states.entries) {
            await open(preset, scale);
            // With large text it starts under the window's foot.
            makeRoomForSources(tester, textScale: scale);
            await tester.pump();
            expect(
              tester.takeException(),
              isNull,
              reason: '$name, ${preset.name} at $scale',
            );
            heights[name] = tester.getSize(_slot).height;
            headers[name] =
                tester.getRect(_slot).top -
                tester.getRect(find.text(_l10n.availableSources)).top;
          }
          final reason = '${preset.name} at $scale: $heights $headers';
          expect(heights.values.toSet(), hasLength(1), reason: reason);
          expect(headers.values.toSet(), hasLength(1), reason: reason);
          if (scale == 1) expect(heights.values.first, board, reason: reason);
        }
      }
    });

    testWidgets('its heading is drawn smaller in large text before it is cut', (
      tester,
    ) async {
      await _open(tester, preset: _phone, textScale: 2);
      for (final (width, isSmaller) in [(320.0, true), (640.0, false)]) {
        tester.view.physicalSize =
            Size(width, 900) * tester.view.devicePixelRatio;
        await tester.pump();
        makeRoomForSources(tester, textScale: 2);
        await tester.pump();
        final heading = find.text(_l10n.availableSources);
        final words = tester.renderObject<RenderParagraph>(
          find.descendant(of: heading, matching: find.byType(RichText)),
        );
        expect(words.didExceedMaxLines, isFalse, reason: '$width');
        final drawn = tester.getRect(heading).width;
        expect(
          drawn / words.size.width,
          isSmaller ? inExclusiveRange(.5, 1) : 1,
          reason: '$width',
        );
      }
    });

    testWidgets('says why there is no card, and offers the one thing that '
        'helps', (tester) async {
      var page = await _open(tester);
      await _finds(page, _alpha, const []);
      await _finds(page, _beta, const []);
      expect(find.text(_l10n.noResultsFound), findsOneWidget);
      expect(find.text('Searched 2 providers'), findsOneWidget);
      await tester.ensureVisible(find.text(_l10n.goToExtensions));
      await tester.tap(find.text(_l10n.goToExtensions));
      expect(page.navigator.pages, hasLength(1));

      page = await _open(tester);
      await _finds(page, _alpha, const []);
      await _fails(page, _beta);
      expect(find.text('Searched 2 providers'), findsOneWidget);
      expect(find.text("1 provider didn't answer"), findsOneWidget);
      expect(find.text(_l10n.goToExtensions), findsNothing);
      await tester.ensureVisible(find.text(_l10n.retry));
      await tester.tap(find.text(_l10n.retry));
      await letLand(tester);
      expect(page.sources.asked, [_alpha.id, _beta.id, _beta.id]);
      expect(find.text(_l10n.noResultsFound), findsNothing);

      page = await _open(tester);
      await _isOffline(page, _alpha);
      await _isOffline(page, _beta);
      expect(find.text(_l10n.noInternetConnection), findsOneWidget);
      expect(find.text(_l10n.retry), findsOneWidget);

      page = await _open(tester, providers: const []);
      expect(find.text(_l10n.homeFirstRunTitle), findsOneWidget);
      expect(find.text(_l10n.goToExtensions), findsOneWidget);

      page = await _open(tester, decision: _leftOut);
      expect(find.text(_l10n.extensionsOffThisLaunch), findsOneWidget);
      expect(page.sources.searches, isEmpty);
    });

    testWidgets('where nobody answered on a Wi-Fi that wants a sign-in it says '
        'so, and asks them again once that is done', (tester) async {
      final wifi = FakeSignInProbe()..wanted = true;
      final page = await _open(tester, wifi: wifi);
      await _isOffline(page, _alpha);
      expect(wifi.asks, 0);
      await _isOffline(page, _beta);
      expect(wifi.asks, 1);
      expect(find.text(_l10n.wifiSignInTitle), findsOneWidget);
      expect(find.text(_l10n.noInternetConnection), findsNothing);
      await tester.ensureVisible(find.text(_l10n.wifiSignInOpen));
      await tester.tap(find.text(_l10n.wifiSignInOpen));
      expect(wifi.opened, 1);
      expect(page.sources.asked, [_alpha.id, _beta.id]);

      wifi.wanted = false;
      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await letLand(tester);
      expect(page.sources.asked, [_alpha.id, _beta.id, _alpha.id, _beta.id]);
      expect(find.text(_l10n.wifiSignInTitle), findsNothing);
    });

    testWidgets(
      'where all of them have nothing on such a Wi-Fi it says so too, '
      'and asks all of them again; a remote stays in the slot',
      (tester) async {
        final wifi = FakeSignInProbe()
          ..wanted = true
          ..holds = true;
        final page = await _open(tester, preset: _tv, wifi: wifi);
        await press(tester, 'D');
        await _finds(page, _alpha, const []);
        await _finds(page, _beta, const []);
        expectFocus(titleSourcesExtensionsStop);
        wifi.land(wanted: true);
        await tester.pumpAndSettle();
        expect(find.text(_l10n.wifiSignInTitle), findsOneWidget);
        expectFocus(titleSourcesSignInStop);
        await tester.pump(const Duration(seconds: 1));
        await press(tester, 'O');
        expect(wifi.opened, 1);

        wifi
          ..wanted = false
          ..holds = false;
        tester.binding
          ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
          ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await letLand(tester);
        await tester.pumpAndSettle();
        expect(page.sources.asked, [_alpha.id, _beta.id, _alpha.id, _beta.id]);
        expectFocus(titleSourcesWaitStop);
        await _finds(page, _alpha, [_name]);
        expectFocus(_stop(_alpha, 0));
      },
    );

    testWidgets('who has switched everything off is told to switch one on, and '
        'nobody else is', (tester) async {
      const stremio = ExtensionSystem.stremio, nuvio = ExtensionSystem.nuvio;
      const off = FindersOn.off, lists = FindersOn.lists;
      for (final (views, others, isAllOff) in [
        (_allOff, const <ExtensionSystem, FindersOn>{}, true),
        (_allOff, {stremio: off, nuvio: off}, true),
        // Add-ons or scrapers are all that this person has.
        (const SearchableProviders([]), {stremio: off}, true),
        (const SearchableProviders([]), {nuvio: off}, true),
        // An add-on that only lists titles is on.
        (_allOff, {stremio: lists}, true),
        (const SearchableProviders([]), {stremio: lists, nuvio: off}, false),
        (const SearchableProviders([]), {stremio: lists}, false),
        (
          const SearchableProviders([]),
          const <ExtensionSystem, FindersOn>{},
          false,
        ),
      ]) {
        await _open(tester, views: Stream.value(views), others: others);
        final reason = '${views.offIn} $others';
        final count = isAllOff ? findsOneWidget : findsNothing;
        expect(find.text(_l10n.providersAllOff), count, reason: reason);
        expect(find.text(_l10n.providersAllOffBody), count, reason: reason);
        expect(find.text(_l10n.goToExtensions), findsOneWidget, reason: reason);
        expect(
          find.text(_l10n.sourcesEmptyNoneOn),
          others.containsValue(lists) && !isAllOff
              ? findsOneWidget
              : findsNothing,
          reason: reason,
        );
      }
    });

    testWidgets("where the list of providers can't be read it says so, and "
        'Retry reads it again', (tester) async {
      final list = _Unread();
      final page = await _open(tester, views: list.stream);
      expect(find.text(_l10n.catalogErrorUnexpected), findsOneWidget);
      expect(find.text(_l10n.searchOneSearching), findsNothing);
      expect(find.text(_l10n.goToExtensions), findsNothing);
      await tester.ensureVisible(find.text(_l10n.retry));
      list.now = viewOf([_alpha]);
      await tester.tap(find.text(_l10n.retry));
      await letLand(tester);
      await tester.pump();
      expect(find.text(_l10n.catalogErrorUnexpected), findsNothing);
      await _finds(page, _alpha, [_name]);
      expect(_cards, findsOneWidget);
    });

    testWidgets('where nobody could be asked there is no Retry, which would '
        'do nothing', (tester) async {
      await _open(
        tester,
        providers: [
          skyEntry('broken', name: 'Broken', state: SearchableState.failed),
        ],
      );
      expect(find.text("1 provider didn't answer"), findsOneWidget);
      expect(find.text(_l10n.retry), findsNothing);
      expect(find.text(_l10n.goToExtensions), findsOneWidget);
    });
  });

  testWidgets('the count stands from the first card on and grows, and Retry '
      'beside cards asks only those that failed', (tester) async {
    final page = await _open(
      tester,
      providers: [_alpha, _beta, _gamma],
      preset: FormFactorPreset.desktop,
    );
    await tester.ensureVisible(_slot);
    await tester.pumpAndSettle();
    expect(find.textContaining(' of 3 providers'), findsNothing);
    await _finds(page, _alpha, [_name]);
    expect(find.text('1 of 3 providers'), findsOneWidget);
    final first = _places(tester);
    await _finds(page, _gamma, [_name]);
    expect(find.text('2 of 3 providers'), findsOneWidget);
    expect(_places(tester).first, first.single);
    await _fails(page, _beta);
    expect(find.text("1 provider didn't answer"), findsOneWidget);
    expect(_places(tester).first, first.single);
    await tester.tap(find.text(_l10n.retry));
    await letLand(tester);
    expect(page.sources.asked.skip(3), [_beta.id]);
    await _finds(page, _beta, [_name]);
    expect(find.text('3 of 3 providers'), findsOneWidget);
    expect(find.text(_l10n.retry), findsNothing);
  });

  testWidgets('one find builds one card, and an answer without one builds '
      'none', (tester) async {
    final page = await _open(
      tester,
      providers: [_alpha, _beta, _gamma],
      preset: FormFactorPreset.desktop,
    );
    var built = 0;
    debugOnRebuildDirtyWidget = (element, _) {
      if (element.widget is NfSourceCard) built++;
    };
    try {
      final counts = <int>[];
      for (final (provider, titles) in [
        (_alpha, [_name]),
        (_beta, <String>[]),
        (_gamma, [_name]),
      ]) {
        built = 0;
        await _finds(page, provider, titles);
        counts.add(built);
      }
      expect(counts, [1, 0, 1]);
    } finally {
      debugOnRebuildDirtyWidget = null;
    }
  });

  testWidgets('of forty providers with twenty finds each only what is seen is '
      'built', (tester) async {
    final providers = [for (var i = 0; i < 40; i++) skyEntry('many$i')];
    final page = await _open(tester, providers: providers);
    for (var round = 0; round < 6; round++) {
      for (final search in [...page.sources.searches]) {
        if (search.answered) continue;
        search.answer([for (var i = 0; i < 20; i++) '$_name $i']);
      }
      await letLand(tester);
    }
    await tester.pumpAndSettle();
    expect(find.text('40 of 40 providers'), findsOneWidget);
    expect(_cards.evaluate().length, lessThan(5));
    await tester.ensureVisible(_slot);
    await tester.fling(_slot, const Offset(-600, 0), 4000);
    await tester.pumpAndSettle();
    expect(_cards.evaluate().length, lessThan(6));
  });

  testWidgets('a card fades in where it stands; with Reduce Motion it is there '
      'at once', (tester) async {
    double opacity() => tester
        .widget<FadeTransition>(
          find
              .ancestor(of: _cards, matching: find.byType(FadeTransition))
              .first,
        )
        .opacity
        .value;
    for (final isReduced in [false, true]) {
      final page = await _open(tester, reduceMotion: isReduced);
      page.sources.searchOf(_alpha).answer([_name]);
      for (var i = 0; i < 20 && _cards.evaluate().isEmpty; i++) {
        await tester.pump(Duration.zero);
      }
      expect(opacity(), isReduced ? 1 : lessThan(.5), reason: '$isReduced');
      await tester.pump(const Duration(milliseconds: 130));
      expect(opacity(), 1);
      await tester.pumpAndSettle();
    }
  });

  group('a press', () {
    testWidgets(
      'opens the provider’s page once, with the art, and for the same '
      'title its ids',
      (tester) async {
        final page = await _open(tester);
        final seeds = ProviderScope.containerOf(
          tester.element(find.byType(TitleScreen)),
        ).read(titleSeedsProvider);
        await _finds(page, _alpha, [_name, '$_name Rising']);
        await tester.ensureVisible(_cards.first);
        await tester.pumpAndSettle();
        await tester.tap(_cards.first);
        await tester.tap(_cards.first);
        await tester.pump();
        expect(page.navigator.targets, hasLength(1));
        final seed = seeds.take(page.navigator.targets.single)!;
        expect(seed.item.title, _name);
        expect((seed.tmdbId, seed.imdbId), (7, 'tt900000007'));
        await tester.drag(_slot, const Offset(-200, 0));
        await tester.pumpAndSettle();
        await tester.tap(_cards.at(1));
        await tester.pump();
        expect(page.navigator.targets, hasLength(2));
        final other = seeds.take(page.navigator.targets.last)!;
        expect((other.tmdbId, other.imdbId), (null, null));
      },
    );

    testWidgets('held opens the menu of every poster', (tester) async {
      final page = await _open(tester);
      await _finds(page, _alpha, [_name]);
      await tester.ensureVisible(_cards.first);
      await tester.pumpAndSettle();
      await tester.longPress(_cards.first);
      await tester.pumpAndSettle();
      expect(find.text(_l10n.viewDetailsAction), findsOneWidget);
      await tester.tap(find.text(_l10n.viewDetailsAction));
      await tester.pumpAndSettle();
      expect(page.navigator.targets, hasLength(1));
    });
  });

  testWidgets(
    'a screen reader hears the heading, then the count, and each card '
    'as one sentence',
    (tester) async {
      final handle = tester.ensureSemantics();
      final page = await _open(
        tester,
        providers: [skyEntry('n', name: 'Nimbus')],
      );
      page.sources.searches.single.answer(['$_name: Extended']);
      await letLand(tester);
      await tester.pumpAndSettle();
      final heading = tester
          .getSemantics(find.text(_l10n.availableSources))
          .getSemanticsData();
      expect(heading.label, _l10n.availableSources);
      expect(heading.headingLevel, 2);
      expect(find.semantics.byLabel('1 of 1 provider'), findsOne);
      expect(
        find.semantics.byLabel('$_name: Extended, Nimbus'),
        isSemantics(isButton: true, hasTapAction: true),
      );
      // Beside the count stands who didn't answer: that is heard after it.
      final desktop = await _open(tester, preset: FormFactorPreset.desktop);
      await _finds(desktop, _alpha, [_name]);
      await _fails(desktop, _beta);
      final heard = [
        for (final node in tester.semantics.simulatedAccessibilityTraversal())
          node.label,
      ];
      final from = heard.indexOf(_l10n.availableSources);
      expect(heard.skip(from).take(5), [
        _l10n.availableSources,
        '1 of 2 providers',
        "1 provider didn't answer",
        _l10n.retry,
        '$_name, Alpha',
      ]);
      handle.dispose();
    },
  );

  group('the site checks', () {
    testWidgets('stand under the cards, and one that comes or goes moves '
        'none', (tester) async {
      final page = await _open(tester);
      await _finds(page, _alpha, [_name]);
      final cards = _places(tester);
      expect(_box, findsNothing);
      await _meets(page, _beta, HostCheckState.needsPerson);
      await tester.pumpAndSettle();
      expect(_box, findsOneWidget);
      expect(
        tester.getRect(_box).top,
        greaterThan(tester.getRect(_slot).bottom),
      );
      expect(_places(tester), cards);
      await tester.ensureVisible(_box);
      await tester.pumpAndSettle();
      await tester.tap(find.text(_l10n.clearanceVerify));
      await letLand(tester);
      expect(page.checks.verifyCalls, [_host]);
    });

    testWidgets('on a TV the focused episode under them stays where it is', (
      tester,
    ) async {
      final page = await _open(tester, title: _series, preset: _tv);
      await _finds(page, _alpha, [_name]);
      for (var i = 0; i < 6; i++) {
        await press(tester, 'D');
        await tester.pumpAndSettle();
      }
      final stop = focusedStopId()!;
      expect(stop, isNot(startsWith('title-source')));
      final place = _rectOf(tester, stop);
      await _meets(page, _beta, HostCheckState.needsPerson);
      for (var frame = 0; frame < 5; frame++) {
        await tester.pump(const Duration(milliseconds: 50));
        expect(_rectOf(tester, stop), place, reason: 'frame $frame');
      }
      expect(focusedStopId(), stop);
    });
  });

  group('the focus on a TV', () {
    testWidgets(
      'Down from Find sources waits at the first grey place, and the first '
      'card takes it over',
      (tester) async {
        final page = await _open(tester, preset: _tv);
        expectFocus(titleFindStreamsStop);
        await press(tester, 'D');
        expectFocus(titleSourcesWaitStop);
        await _finds(page, _beta, [_name]);
        expectFocus(_stop(_beta, 0));
        await press(tester, 'U');
        expectFocus(titleFindStreamsStop);
        await press(tester, 'D');
        expectFocus(_stop(_beta, 0));
      },
    );

    testWidgets('without a card it goes to what the slot offers', (
      tester,
    ) async {
      var page = await _open(tester, preset: _tv);
      await press(tester, 'D');
      await _finds(page, _alpha, const []);
      expectFocus(titleSourcesWaitStop);
      await _finds(page, _beta, const []);
      expectFocus(titleSourcesExtensionsStop);

      page = await _open(tester, preset: _tv);
      await press(tester, 'D');
      await _finds(page, _alpha, const []);
      await _fails(page, _beta);
      expectFocus(titleSourcesRetryStop);
      await press(tester, 'O');
      await letLand(tester);
      await tester.pumpAndSettle();
      expectFocus(titleSourcesWaitStop);
      await _finds(page, _beta, [_name]);
      expectFocus(_stop(_beta, 0));

      page = await _open(tester, preset: _tv);
      await press(tester, 'D');
      await _isOffline(page, _alpha);
      await _isOffline(page, _beta);
      expectFocus(titleSourcesRetryStop);
    });

    testWidgets("where the list of providers can't be read it goes to Retry, "
        'and from there to what comes', (tester) async {
      final list = _Unread();
      final page = await _open(tester, preset: _tv, views: list.stream);
      await press(tester, 'D');
      expectFocus(titleSourcesRetryStop);
      await press(tester, 'O');
      await letLand(tester);
      await tester.pumpAndSettle();
      expectFocus(titleSourcesRetryStop);
      await tester.pump(const Duration(seconds: 1));
      list.now = viewOf([_alpha]);
      await press(tester, 'O');
      await letLand(tester);
      await tester.pumpAndSettle();
      expectFocus(titleSourcesWaitStop);
      await _finds(page, _alpha, [_name]);
      expectFocus(_stop(_alpha, 0));
    });

    testWidgets(
      'stays on its card, which stays where it is, as others come and '
      'as a check comes and goes',
      (tester) async {
        final page = await _open(
          tester,
          providers: [_alpha, _beta, _gamma],
          preset: _tv,
        );
        await _finds(page, _alpha, [_name, '$_name 2', '$_name 3', '$_name 4']);
        await press(tester, 'DRR');
        await tester.pumpAndSettle();
        final stop = _stop(_alpha, 2);
        expectFocus(stop);
        final place = _rectOf(tester, stop);
        await _finds(page, _gamma, [_name]);
        expectFocus(stop);
        expect(_rectOf(tester, stop), place);
        await _meets(page, _beta, HostCheckState.needsPerson);
        await tester.pumpAndSettle();
        expectFocus(stop);
        expect(_rectOf(tester, stop), place);
        await press(tester, 'D');
        expectFocus('$titleSourcesChecksGroup.verify');
        await press(tester, 'U');
        expectFocus(stop);
      },
    );

    testWidgets('Retry beside cards is over them, and gives the focus back to '
        'the card', (tester) async {
      final page = await _open(tester, preset: _tv);
      await _finds(page, _alpha, [_name]);
      await _fails(page, _beta);
      await press(tester, 'D');
      expectFocus(_stop(_alpha, 0));
      await press(tester, 'U');
      expectFocus(titleSourcesRetryStop);
      await press(tester, 'O');
      await letLand(tester);
      await tester.pumpAndSettle();
      expectFocus(_stop(_alpha, 0));
      expect(page.sources.asked.last, _beta.id);
    });

    testWidgets('the second of two quick presses on Ask again shows no check', (
      tester,
    ) async {
      final page = await _open(tester, preset: _tv);
      await _meets(page, _alpha, HostCheckState.needsPerson, silenced: true);
      await tester.pumpAndSettle();
      await press(tester, 'DD');
      expect(focusedStopId(), startsWith(titleSourcesChecksGroup));
      if (focusedStopId() != '$titleSourcesChecksGroup.sites') {
        await press(tester, 'R');
      }
      expectFocus('$titleSourcesChecksGroup.sites');
      await press(tester, 'O');
      await tester.pumpAndSettle();
      await press(tester, 'D');
      expectFocus('$titleSourcesChecksGroup.ask-0');
      await press(tester, 'O');
      await _meets(page, _alpha, HostCheckState.needsPerson);
      await tester.pump(const Duration(milliseconds: 100));
      expect(focusedStopId(), startsWith(titleSourcesChecksGroup));
      await press(tester, 'O');
      expect(page.checks.unsilenceCalls, [_host]);
      expect(page.checks.verifyCalls, isEmpty);
    });

    for (final other in [true, false]) {
      testWidgets('the second of two quick presses on Retry opens nothing, '
          '${other ? 'beside cards' : 'in their place'}', (tester) async {
        final page = await _open(tester, preset: _tv);
        await _finds(page, _alpha, [if (other) _name]);
        await _fails(page, _beta);
        await press(tester, other ? 'DU' : 'D');
        expectFocus(titleSourcesRetryStop);
        await press(tester, 'O');
        page.sources.searchOf(_beta).answer([_name]);
        await letLand(tester);
        await tester.pump(const Duration(milliseconds: 200));
        expectFocus(_stop(other ? _alpha : _beta, 0));
        await press(tester, 'O');
        expect(page.navigator.targets, isEmpty);
        await tester.pump(const Duration(milliseconds: 600));
        await press(tester, 'O');
        expect(page.navigator.targets, hasLength(1));
      });
    }

    testWidgets('right to left, Left goes on to the next card', (tester) async {
      final page = await _open(tester, preset: _tv, locale: const Locale('ar'));
      await _finds(page, _alpha, [_name, '$_name 2']);
      expectOwnWay(tester, _name);
      await press(tester, 'DL');
      expectFocus(_stop(_alpha, 1));
      await press(tester, 'R');
      expectFocus(_stop(_alpha, 0));
    });

    testWidgets('focusSources brings the section to the top, and the focus to '
        'the first card', (tester) async {
      final page = await _open(tester, title: _series, preset: _tv);
      await _finds(page, _alpha, [_name]);
      tester.state<TitleSourcesSectionState>(_section).focusSources();
      await tester.pumpAndSettle();
      expectFocus(_stop(_alpha, 0));
      final top = tester.getRect(find.text(_l10n.availableSources)).top;
      expect(top, closeTo(48, 8));
    });
  });

  // From a walk by hand on a phone (25 December): "Find sources" went to cards that
  // were in sight already, so it looked dead.
  group('the main button of a title that nobody has begun', () {
    String label(WidgetTester tester) => tester
        .widget<NfButton>(
          find
              .ancestor(
                of: findStop(titleFindStreamsStop),
                matching: find.byType(NfButton),
              )
              .first,
        )
        .label;

    Future<void> tap(WidgetTester tester) async {
      await tester.tap(findStop(titleFindStreamsStop));
      await tester.pump(const Duration(milliseconds: 100));
    }

    Finder toast(String words) => find.descendant(
      of: find.byKey(const ValueKey('nf.toast')),
      matching: find.textContaining(words),
    );

    testWidgets("says that it searches, then Play, which opens the provider's "
        'page to play', (tester) async {
      for (final preset in [_phone, FormFactorPreset.desktop, _tv]) {
        final page = await _open(tester, preset: preset);
        expect(label(tester), _l10n.searchOneSearching);
        final before = standing(tester)
          ..removeWhere((what, _) => !what.startsWith('button title-'))
          ..removeWhere((what, _) => what.contains('title-source'));
        await _finds(page, _alpha, ['$_name Rising', _name]);
        expect(label(tester), _l10n.play);
        expectStill(tester, before, preset.name);
        if (preset == _tv) {
          expectFocus(titleFindStreamsStop);
          await press(tester, 'O');
          await tester.pump();
        } else {
          await tap(tester);
        }
        expect(page.navigator.autoPlays, [true], reason: preset.name);
        final seed = ProviderScope.containerOf(
          tester.element(find.byType(TitleScreen)),
        ).read(titleSeedsProvider).take(page.navigator.targets.single)!;
        expect(seed.item.title, _name);
        expect(seed.tmdbId, 7);
      }
    });

    testWidgets('plays the one of its year before one that has none, and never '
        'one of another year', (tester) async {
      final item = _film.item.copyWith(year: 2021);
      final page = await _open(
        tester,
        title: LoadedTitle(item, _film.origin),
        providers: [_alpha, _beta, _gamma],
      );
      page.sources.searchOf(_alpha).answer([_name], years: {_name: 2020});
      await letLand(tester);
      await tester.pumpAndSettle();
      expect(label(tester), _l10n.searchOneSearching);
      await _finds(page, _beta, [_name]);
      expect(label(tester), _l10n.play);
      page.sources.searchOf(_gamma).answer([_name], years: {_name: 2021});
      await letLand(tester);
      await tester.pumpAndSettle();
      await tap(tester);
      final seed = ProviderScope.containerOf(
        tester.element(find.byType(TitleScreen)),
      ).read(titleSeedsProvider).take(page.navigator.targets.single)!;
      expect(seed.item.year, 2021);
    });

    testWidgets('plays none of two of its name that one provider lists, but '
        "another one's", (tester) async {
      final page = await _open(tester);
      await _finds(page, _alpha, [_name, _name]);
      expect(label(tester), _l10n.searchOneSearching);
      await _finds(page, _beta, [_name]);
      expect(label(tester), _l10n.play);
      await tap(tester);
      expect(
        (page.navigator.targets.single as ProviderTitle).plugin,
        _beta.plugin,
      );
    });

    testWidgets('asks to choose where there are only titles like it, or a '
        'series, and says where', (tester) async {
      for (final (title, found) in [
        (_film, '$_name (2026) - Trailer 1 [4K UHD]'),
        (_film, '$_name [4K UHD] Trailer 2'),
        (_film, '$_name [4K UHD] Part Two'),
        (_film, '$_name: Part Two'),
        (_series, _name),
      ]) {
        final page = await _open(tester, title: title);
        await _finds(page, _alpha, [found]);
        // Beta may still have it.
        expect(label(tester), _l10n.searchOneSearching, reason: found);
        await _finds(page, _beta, const []);
        expect(label(tester), _l10n.playerStartupHeld, reason: found);
        await tap(tester);
        await tester.pump(const Duration(milliseconds: 300));
        expect(toast(_l10n.selectSourceToPlay), findsOneWidget);
        expect(page.navigator.targets, isEmpty);
      }
    });

    testWidgets('plays no series of its name, and no channel', (tester) async {
      for (final type in MultimediaContentType.values) {
        final page = await _open(tester, providers: [_alpha]);
        page.sources.searchOf(_alpha).answer([_name], types: {_name: type});
        await letLand(tester);
        await tester.pumpAndSettle();
        expect(label(tester), switch (type) {
          MultimediaContentType.movie ||
          MultimediaContentType.other => _l10n.play,
          _ => _l10n.playerStartupHeld,
        }, reason: type.name);
      }
    });

    testWidgets('plays from nobody who was switched off since', (tester) async {
      final views = StreamController<SearchableProviders>();
      addTearDown(views.close);
      views.add(viewOf([_alpha, _beta]));
      final page = await openTitle(
        tester,
        _film,
        prepare: (page) => page.calls.switchOn(),
        views: views.stream,
      );
      await page.land();
      await tester.pumpAndSettle();
      await _finds(page, _alpha, [_name]);
      expect(label(tester), _l10n.play);
      views.add(viewOf([_beta]));
      await letLand(tester);
      await tester.pumpAndSettle();
      expect(label(tester), _l10n.searchOneSearching);
      await _finds(page, _beta, [_name]);
      expect(label(tester), _l10n.play);
      await tap(tester);
      expect(
        (page.navigator.targets.single as ProviderTitle).plugin,
        _beta.plugin,
      );
    });

    testWidgets('a screen reader hears how many have it, at the first and at '
        'the end', (tester) async {
      final semantics = tester.ensureSemantics();
      final page = await _open(tester, providers: [_alpha, _beta, _gamma]);
      announced(tester);
      await _finds(page, _alpha, [_name]);
      expect(announced(tester), [
        '${_l10n.availableSources}, 1 of 3 providers',
      ]);
      await _finds(page, _beta, [_name]);
      expect(announced(tester), isEmpty);
      await _finds(page, _gamma, [_name]);
      expect(announced(tester), [
        '${_l10n.availableSources}, 3 of 3 providers',
      ]);
      semantics.dispose();
    });

    testWidgets('says why there is none once all have answered', (
      tester,
    ) async {
      final page = await _open(tester);
      await tap(tester);
      expect(find.byKey(const ValueKey('nf.toast')), findsNothing);
      await _finds(page, _alpha, const []);
      expect(label(tester), _l10n.searchOneSearching);
      await _finds(page, _beta, const []);
      expect(label(tester), _l10n.titleFindStreams);
      await tap(tester);
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byKey(const ValueKey('nf.toast')), findsOneWidget);
      expect(page.navigator.targets, isEmpty);
    });

    testWidgets('stays Find sources behind the Play of a film that was begun', (
      tester,
    ) async {
      final page = await _open(tester, begun: true);
      expect(findStop(titlePlayStop), findsOneWidget);
      expect(label(tester), _l10n.titleFindStreams);
      await _finds(page, _alpha, [_name]);
      expect(label(tester), _l10n.titleFindStreams);
      await tap(tester);
      expect(page.navigator.targets, isEmpty);
    });
  });

  group('when it asks', () {
    testWidgets('nothing while a page covers it, and again on the return', (
      tester,
    ) async {
      final page = await _open(tester);
      expect(page.sources.asked, [_alpha.id, _beta.id]);
      final navigator = Navigator.of(tester.element(find.byType(TitleScreen)));
      unawaited(
        navigator.push(
          PageRouteBuilder<void>(
            pageBuilder: (_, _, _) => const SizedBox.expand(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        [for (final search in page.sources.searches) search.scope.isCancelled],
        [true, true],
      );
      expect(page.sources.asked, hasLength(2));
      navigator.pop();
      await tester.pumpAndSettle();
      await letLand(tester);
      expect(page.sources.asked.skip(2), [_alpha.id, _beta.id]);
    });

    testWidgets('nothing while the panel of links is open', (tester) async {
      final page = await _open(
        tester,
        preset: FormFactorPreset.desktop,
        begun: true,
      );
      await tester.tap(findStop(titlePlayStop));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(
        [for (final search in page.sources.searches) search.scope.isCancelled],
        [true, true],
      );
      Navigator.of(tester.element(find.byType(TitleScreen))).pop();
      await tester.pump(const Duration(milliseconds: 500));
      await letLand(tester);
      expect(page.sources.asked, hasLength(4));
    });
  });

  testWidgets('a provider’s title has no such section, an AniList title has', (
    tester,
  ) async {
    await openTitle(tester, skyLoaded());
    expect(_section, findsNothing);
    await openTitle(tester, aniListLoaded());
    expect(_section, findsOneWidget);
  });
}
