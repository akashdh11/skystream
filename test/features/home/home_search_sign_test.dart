// The search sign directly before the name of Home's provider, in the same pill but on a
// TV (the owner, 28 December 2026): where it stands, what it is called, when it is there,
// and what goes where the room is short. The provider's name keeps its letters: the
// wordmark gives up its own name first, then Refresh goes where a finger does the same
// by pulling the page down, and the sign itself only where there is nothing else to go.
//
// What its press does in Search is home_to_search_test's.
//
// Every provider is made up.
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show
        FocusEngine,
        FocusMemory,
        NfArtworkScope,
        NfContext,
        NfPagePill,
        NfPickerPill,
        PassThroughArtworkUrlResolver;
import 'package:sky_core/sky_core.dart'
    show AppDestination, ExtensionId, ExtensionSystem;
import 'package:sky_data/in_memory.dart' show InMemoryProfileStore;
import 'package:sky_data/sky_data.dart' show Profile;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, findStop, focusedStopId, press;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/extensions/searchable_providers.dart'
    show SearchableState;
import 'package:skystream/common/home/home_choice.dart';
import 'package:skystream/common/home/home_feed.dart';
import 'package:skystream/common/home/home_providers.dart';
import 'package:skystream/common/navigation/shell_insets.dart';
import 'package:skystream/common/profiles/profile_choice.dart';
import 'package:skystream/common/profiles/profiles.dart';
import 'package:skystream/common/search/search_choice.dart';
import 'package:skystream/common/search/search_field_call.dart';
import 'package:skystream/common/search/search_handover.dart';
import 'package:skystream/common/search/search_results.dart';
import 'package:skystream/common/widgets/wordmark.dart';
import 'package:skystream/features/home/home.dart';
import 'package:skystream/features/home/presentation/home_header_layout.dart';

import '../../app/support/test_preferences.dart';
import '../../support/app_golden.dart';
import '../../support/silent_cache_manager.dart';
import '../developer/support/fakes.dart' show FakeNavigator;
import 'support/home_screen_fakes.dart';

HomeProvider _named(
  String name, {
  SearchableState state = SearchableState.ready,
}) => HomeProvider(
  id: 'skystream:dev.skystream.home.named',
  plugin: const ExtensionId(
    ExtensionSystem.skystream,
    'dev.skystream.home.named',
  ),
  name: name,
  registration: '1',
  state: state,
);

const _harbor = 'Harbor Films';

final _refresh = findStop('home-refresh');
final _search = findStop('home-search');
final _pill = findStop('home-pill');

bool _shows(Finder stop) => stop.evaluate().isNotEmpty;

/// The provider's pill with what stands in it: the page's own, or the picker's.
final _whole = find.byWidgetPredicate(
  (widget) => widget is NfPagePill || widget is NfPickerPill,
);

/// Whether the provider's name stands in its pill with all of its letters.
bool _isWhole(WidgetTester tester, String name) {
  final text = find.descendant(of: _pill, matching: find.text(name));
  // Where hardly a letter would fit, the pill has none.
  if (text.evaluate().isEmpty) return false;
  return !tester
      .renderObject<RenderParagraph>(
        find.descendant(of: text, matching: find.byType(RichText)),
      )
      .didExceedMaxLines;
}

/// Pumps Home in a window of [size] at [scale], [provider] chosen, or in the state that
/// [choice], [view] and [feed] make; with [picture], of two profiles, whose picture ends
/// the header's line.
Future<FakeNavigator> _pump(
  WidgetTester tester, {
  required FormFactorPreset preset,
  Size? size,
  double scale = 1,
  Locale? locale,
  HomeProvider? provider,
  HomeChoiceState? choice,
  HomeProviders? view,
  HomeFeedState? feed,
  bool picture = false,
}) async {
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  addTearDown(tester.view.reset);
  final chosen = provider ?? _named(_harbor);
  final navigator = FakeNavigator();
  final settings = await testPreferences();
  await tester.pumpWidget(const SizedBox.shrink());
  await pumpAppScreen(
    tester,
    ShellInsets(
      insets: switch (preset) {
        FormFactorPreset.phonePortrait || FormFactorPreset.desktopNarrow =>
          const EdgeInsetsDirectional.only(bottom: 84),
        FormFactorPreset.phoneLandscape ||
        FormFactorPreset.tabletPortrait ||
        FormFactorPreset.tabletLandscape ||
        FormFactorPreset.desktop => const EdgeInsetsDirectional.only(top: 80),
        FormFactorPreset.tv => const EdgeInsetsDirectional.only(start: 40),
      },
      child: NfArtworkScope(
        resolver: const PassThroughArtworkUrlResolver(),
        cacheManager: SilentCacheManager(),
        child: HomeScreen(
          openPicker: (context, {required choice}) async => null,
        ),
      ),
    ),
    preset: preset,
    locale: locale,
    overrides: [
      ...homeScreenOverrides(
        choice: choice ?? HomeChosen(chosen.id),
        view: AsyncData(view ?? HomeProviders([chosen])),
        feed: feed ?? (choice == null ? rowsFeed(provider: chosen) : null),
        continueWatching: const [],
        navigator: navigator,
        facts: preset.isTv ? tvMidFacts : homePhoneFacts,
      ),
      profileStoreProvider.overrideWithValue(
        InMemoryProfileStore(
          profiles: [
            const Profile(id: Profile.firstId, position: 0, name: 'Sam'),
            if (picture) const Profile(id: 'second', position: 1, name: 'Maya'),
          ],
        ),
      ),
      preferencesProvider.overrideWithValue(settings),
      profileChoiceProvider.overrideWithValue(
        ProfileChoice()..make(Profile.firstId),
      ),
    ],
  );
  if (size != null) {
    tester.view.physicalSize = size * preset.devicePixelRatio;
  }
  for (var i = 0; i < 4; i++) {
    await tester.pump();
  }
  return navigator;
}

/// Every window a header is laid out for, the narrowest of each first.
const _windows = [
  (FormFactorPreset.phonePortrait, Size(320, 640)),
  (FormFactorPreset.phonePortrait, Size(360, 800)),
  (FormFactorPreset.phonePortrait, Size(390, 844)),
  (FormFactorPreset.phonePortrait, Size(412, 915)),
  (FormFactorPreset.phoneLandscape, Size(568, 320)),
  (FormFactorPreset.phoneLandscape, Size(740, 360)),
  (FormFactorPreset.phoneLandscape, Size(844, 390)),
  (FormFactorPreset.phoneLandscape, Size(932, 430)),
  (FormFactorPreset.tabletPortrait, Size(744, 1133)),
  (FormFactorPreset.tabletPortrait, Size(834, 1194)),
  (FormFactorPreset.tabletLandscape, Size(1194, 834)),
  (FormFactorPreset.desktopNarrow, Size(360, 640)),
  (FormFactorPreset.desktop, Size(700, 700)),
  (FormFactorPreset.desktop, Size(834, 900)),
  (FormFactorPreset.desktop, Size(1280, 720)),
  (FormFactorPreset.tv, null),
];

void main() {
  setUpAll(loadAppTestFonts);

  testWidgets('it stands directly before the name, after Refresh, is heard by '
      "the provider's name, and goes to Search for that one alone", (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    for (final locale in const [Locale('en'), Locale('ar')]) {
      final rtl = locale.languageCode == 'ar';
      for (final preset in FormFactorPreset.values) {
        final why = '${preset.name}, ${locale.languageCode}';
        final navigator = await _pump(tester, preset: preset, locale: locale);
        final width = tester.getSize(find.byType(HomeScreen)).width;
        // As it stands from the line's start.
        ({double start, double end}) of(Finder stop) {
          final rect = tester.getRect(stop);
          return rtl
              ? (start: width - rect.right, end: width - rect.left)
              : (start: rect.left, end: rect.right);
        }

        final sign = of(_search);
        // In one pill the name begins where the sign's half ends, 12 dp from its glyph.
        expect(
          preset.isTv
              ? of(_pill).start - sign.end
              : of(find.descendant(of: _pill, matching: find.text(_harbor)))
                        .start -
                    sign.end,
          inInclusiveRange(-.01, preset.isTv ? 16 : 2),
          reason: '$why: beside the name',
        );
        expect(
          tester.getCenter(_search).dy,
          closeTo(tester.getCenter(_pill).dy, .5),
          reason: why,
        );
        // In one pill with it. On a TV it is a disc: a remote goes to either.
        expect(
          find.descendant(of: _whole, matching: _search),
          preset.isTv ? findsNothing : findsOneWidget,
          reason: why,
        );
        if (_shows(_refresh)) {
          expect(
            sign.start,
            greaterThanOrEqualTo(of(_refresh).end - .01),
            reason: '$why: after Refresh',
          );
        }
        if (!rtl) {
          expect(
            tester.getSemantics(_search),
            isSemantics(
              label: 'Search in: $_harbor',
              isButton: true,
              hasTapAction: true,
            ),
            reason: why,
          );
        }
        // As large as a finger needs it.
        if (preset != FormFactorPreset.desktop &&
            preset != FormFactorPreset.desktopNarrow &&
            !preset.isTv) {
          expect(sign.end - sign.start, greaterThanOrEqualTo(48), reason: why);
        }
        await tester.tap(_search);
        await tester.pump();
        expect(navigator.tabs, [AppDestination.search], reason: why);
        final container = ProviderScope.containerOf(
          tester.element(find.byType(HomeScreen)),
          listen: false,
        );
        final provider = _named(_harbor);
        expect(
          container.read(searchLastChoiceProvider),
          SearchChoice(
            only: ChosenProvider(
              id: provider.id,
              plugin: provider.plugin,
              provider: null,
              name: _harbor,
            ),
          ),
          reason: why,
        );
        expect(container.read(searchHandoverProvider), '', reason: why);
        expect(container.read(searchFieldCallProvider), isTrue, reason: why);
      }
    }
    semantics.dispose();
  });

  testWidgets('it is there while a provider is chosen that can be searched, '
      'loading or not, and not else', (tester) async {
    final ready = _named(_harbor);
    final loading = _named(_harbor, state: SearchableState.pending);
    final chosen = HomeChosen(ready.id);
    for (final preset in const [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.desktop,
      FormFactorPreset.tv,
    ]) {
      for (final (what, choice, view, feed, isThere)
          in <(String, HomeChoiceState, HomeProviders, HomeFeedState?, bool)>[
            (
              'its home shows',
              chosen,
              HomeProviders([ready]),
              rowsFeed(provider: ready),
              true,
            ),
            (
              'its home loads',
              chosen,
              HomeProviders([ready]),
              rowsFeed(
                provider: ready,
                sections: 0,
                phase: HomeFeedPhase.loading,
              ),
              true,
            ),
            ('it loads itself', chosen, HomeProviders([loading]), null, true),
            (
              'it has nothing for Home',
              chosen,
              HomeProviders([ready]),
              rowsFeed(provider: ready, sections: 0),
              true,
            ),
            (
              'none is chosen yet',
              const HomeUnchosen(),
              HomeProviders([ready]),
              null,
              false,
            ),
            (
              'None is chosen',
              const HomeShowsNothing(),
              HomeProviders([ready]),
              null,
              false,
            ),
            (
              "it isn't there",
              chosen,
              const HomeProviders([]),
              HomeFeedUnavailable(providerId: ready.id, name: _harbor),
              false,
            ),
            (
              'all are switched off',
              chosen,
              const HomeProviders([], allOff: true),
              HomeFeedUnavailable(providerId: ready.id, name: _harbor),
              false,
            ),
            (
              'nothing is installed',
              const HomeUnchosen(),
              const HomeProviders([]),
              null,
              false,
            ),
          ]) {
        await _pump(
          tester,
          preset: preset,
          choice: choice,
          view: view,
          feed: feed,
        );
        expect(
          _search,
          isThere ? findsOneWidget : findsNothing,
          reason: '${preset.name}: $what',
        );
      }
    }
  });

  testWidgets(
    'the arrows and Tab come to it between Refresh and the name, both '
    'ways, and the header is still entered on the name',
    (tester) async {
      for (final locale in const [Locale('en'), Locale('ar')]) {
        final rtl = locale.languageCode == 'ar';
        for (final preset in const [
          FormFactorPreset.phonePortrait,
          FormFactorPreset.phoneLandscape,
          FormFactorPreset.tabletPortrait,
          FormFactorPreset.desktop,
          FormFactorPreset.tv,
        ]) {
          final why = '${preset.name}, ${locale.languageCode}';
          await _pump(tester, preset: preset, locale: locale);
          void focus(String stop) =>
              FocusEngine.of(tester.element(find.byType(HomeScreen))).focusStop(
                FocusMemory.routeKeyOf(tester.element(find.byType(HomeScreen))),
                stop,
              );
          focus('home-hero.art');
          await tester.pump();
          await press(tester, 'U');
          expectFocus('home-pill');
          final stops = [
            'home-pill',
            'home-search',
            if (_shows(_refresh)) 'home-refresh',
          ];
          final (back, on) = rtl ? ('R', 'L') : ('L', 'R');
          for (final stop in stops.skip(1)) {
            await press(tester, back);
            expect(focusedStopId(), stop, reason: '$why: $back');
          }
          for (final stop in stops.reversed.skip(1)) {
            await press(tester, on);
            expect(focusedStopId(), stop, reason: '$why: $on');
          }
          focus(stops.last);
          await tester.pump();
          for (final stop in stops.reversed.skip(1)) {
            await tester.sendKeyEvent(LogicalKeyboardKey.tab);
            await tester.pump();
            expect(focusedStopId(), stop, reason: '$why: Tab');
          }
        }
      }
    },
  );

  for (final picture in [false, true]) {
    testWidgets('the name keeps its letters beside it in every window'
        '${picture ? ", also beside a profile's picture" : ''}: the wordmark '
        'gives up its name first, then Refresh goes where a pull does the '
        'same, and the sign last', (tester) async {
      for (final (preset, size) in _windows) {
        for (final (scale, locale) in const [
          (1.0, Locale('en')),
          (1.0, Locale('ar')),
          (2.0, Locale('en')),
        ]) {
          for (final name in const [
            'Nimbus',
            _harbor,
            'Harbor Films and Shows',
            'Harbor Films and Shows of Every Kind',
            'Harbor Films and Shows of Every Kind From All Over the World',
          ]) {
            final why =
                '${preset.name} ${size?.width}, ${locale.languageCode} '
                '×$scale: $name';
            await _pump(
              tester,
              preset: preset,
              size: size,
              scale: scale,
              locale: locale,
              provider: _named(name),
              picture: picture,
            );
            expect(tester.takeException(), isNull, reason: why);
            final context = tester.element(find.byType(HomeScreen));
            final layout = HomeHeaderLayout.of(context, hasPicture: picture);
            final (refreshes, searches) = (_shows(_refresh), _shows(_search));
            final whole = _isWhole(tester, name);
            final touch =
                !preset.isTv &&
                preset != FormFactorPreset.desktop &&
                preset != FormFactorPreset.desktopNarrow;
            if (HomeHeaderLayout.hasRefresh(context) && touch) {
              // Search has Refresh's place where one of them has to go.
              expect(searches, isTrue, reason: why);
              if (refreshes) expect(whole, isTrue, reason: why);
            } else {
              expect(refreshes, !touch, reason: '$why: nothing pulls there');
              // A pill of its own cuts a name at 280 dp, however much room there is.
              final pill = find.byType(NfPickerPill);
              final most =
                  pill.evaluate().isNotEmpty &&
                  tester.getSize(pill).width >=
                      NfPickerPill.widthOf(
                        tester.element(pill),
                        name,
                        withAction: searches && !preset.isTv,
                      );
              if (searches) expect(whole || most, isTrue, reason: why);
            }
            // The wordmark says the app's name only where that costs nothing, and
            // wherever it does: with its mark alone the line has less left than the name
            // takes.
            final isNamed = find.text('SkyStream').evaluate().isNotEmpty;
            if (isNamed) expect(searches, isTrue, reason: why);
            final isTitle = layout.form == HomeHeaderForm.title;
            final double besideMark;
            if (isTitle) {
              final mark = tester.getRect(find.byType(Wordmark));
              final first = tester.getRect(refreshes ? _refresh : _whole);
              besideMark =
                  (locale.languageCode == 'ar'
                      ? mark.left - first.right
                      : first.left - mark.right) -
                  context.nf.spacing.s8;
              if (!isNamed) {
                expect(
                  besideMark,
                  lessThan(Wordmark.widthOf(context) - Wordmark.markWidth),
                  reason: '$why: $besideMark dp are left',
                );
              }
            } else {
              besideMark = 0;
            }
            if (searches && (refreshes || !touch) || scale > 1) continue;

            // What went had no room: the line has less left than one sign takes, which
            // is less in the picker's pill than in the page's.
            final own = find.byType(NfPagePill);
            final double left;
            if (own.evaluate().isNotEmpty) {
              left =
                  layout.place!.most -
                  tester
                      .getSize(
                        find.descendant(
                          of: own,
                          matching: find.byKey(
                            const ValueKey<String>('nf.pill'),
                          ),
                        ),
                      )
                      .width;
            } else if (isTitle && !searches) {
              left = besideMark;
            } else {
              continue;
            }
            expect(
              left,
              lessThan(isTitle ? 33 : 49),
              reason: '$why: $left dp are left',
            );
          }
        }
      }
    });
  }

  testWidgets(
    'a provider of a usual name has it in every window but a narrow one '
    'of a computer, beside the whole name',
    (tester) async {
      for (final (preset, size) in _windows) {
        final why = '${preset.name} ${size?.width}';
        await _pump(tester, preset: preset, size: size);
        final width = size?.width ?? 960;
        // A computer's narrow window has room for Refresh and the name alone.
        if (preset == FormFactorPreset.desktopNarrow ||
            preset == FormFactorPreset.desktop && width < 760) {
          expect(_search, findsNothing, reason: why);
          expect(_refresh, findsOneWidget, reason: why);
          expect(_isWhole(tester, _harbor), isTrue, reason: why);
          continue;
        }
        expect(_search, findsOneWidget, reason: why);
        if (preset != FormFactorPreset.phoneLandscape || width > 600) {
          expect(_isWhole(tester, _harbor), isTrue, reason: why);
        }
        // A finger pulls the page down where it is gone.
        final narrow =
            preset == FormFactorPreset.phonePortrait ||
            preset == FormFactorPreset.phoneLandscape && width < 800;
        expect(_refresh, narrow ? findsNothing : findsOneWidget, reason: why);
      }
    },
  );
}
