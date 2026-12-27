// The page of "For you" (batch 2, part E): all of the list as posters with their
// year, over the app's own grid and its own source, and "Not interested" in their
// menu. The list is held at what the case gives.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show
        NfArtworkScope,
        NfMenuRow,
        NfPosterCard,
        NfToastHost,
        PassThroughArtworkUrlResolver;
import 'package:sky_core/sky_core.dart' show ForYouGrid, TmdbKind, TmdbTitle;
import 'package:sky_data/sky_data.dart' show ForYouTitle;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, focusedStopId, press;
import 'package:skystream/common/data/data_providers.dart'
    show bookmarkStoreProvider, preferencesProvider;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/for_you/for_you.dart' show forYouProvider;
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/features/browse/browse.dart' show GridPage;

import '../../app/support/test_preferences.dart';
import '../../features/developer/support/fakes.dart' show FakeNavigator;
import '../../features/home/support/home_screen_fakes.dart'
    show FixedForYou, homePhoneFacts;
import '../../support/app_golden.dart';
import '../../support/silent_cache_manager.dart';
import 'support/for_you_fakes.dart';

Future<({FakeNavigator navigator, FixedForYou forYou})> _pump(
  WidgetTester tester,
  List<ForYouTitle> titles, {
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
}) async {
  final navigator = FakeNavigator();
  final forYou = FixedForYou(titles);
  final preferences = await testPreferences();
  await pumpAppScreen(
    tester,
    NfArtworkScope(
      resolver: const PassThroughArtworkUrlResolver(),
      cacheManager: SilentCacheManager(),
      child: const NfToastHost(
        suppressed: AlwaysStoppedAnimation<bool>(false),
        child: GridPage(target: ForYouGrid()),
      ),
    ),
    preset: preset,
    overrides: [
      deviceFactsProvider.overrideWithValue(homePhoneFacts),
      preferencesProvider.overrideWithValue(preferences),
      forYouProvider.overrideWith(() => forYou),
      bookmarkStoreProvider.overrideWithValue(NoBookmarks()),
      appNavigatorProvider.overrideWithValue(navigator),
    ],
  );
  await tester.pumpAndSettle();
  return (navigator: navigator, forYou: forYou);
}

List<String> _titles(WidgetTester tester) => [
  for (final card in tester.widgetList<NfPosterCard>(
    find.byType(NfPosterCard, skipOffstage: false),
  ))
    card.title,
];

Finder _card(String title) => find.widgetWithText(NfPosterCard, title);

void main() {
  testWidgets('it shows each title with its year, under its name, and a press '
      'opens one', (tester) async {
    final page = await _pump(tester, [
      suggestion(1, name: 'The First'),
      suggestion(2, name: 'The Second', kind: TmdbKind.tv),
    ]);
    expect(find.text('For you'), findsWidgets);
    expect(_titles(tester), ['The First', 'The Second']);
    expect(find.textContaining('2020'), findsNWidgets(2));
    await tester.tap(_card('The Second'));
    await tester.pumpAndSettle();
    expect(page.navigator.targets, [
      const TmdbTitle(TmdbKind.tv, 2, name: 'The Second'),
    ]);
  });

  testWidgets(
    '"Not interested" takes one out where it stands, and Undo puts it '
    'back',
    (tester) async {
      final page = await _pump(tester, [
        for (var id = 1; id <= 3; id++) suggestion(id),
      ]);
      await tester.longPress(_card('Film 2'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(NfMenuRow, 'Not interested'));
      await tester.pumpAndSettle();
      expect(page.forYou.calls, ['not movie/2']);
      expect(_titles(tester), ['Film 1', 'Film 3']);

      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(page.forYou.calls, ['not movie/2', 'again movie/2']);
      expect(_titles(tester), ['Film 1', 'Film 2', 'Film 3']);
    },
  );

  testWidgets('on a TV focus is on the card that takes its place', (
    tester,
  ) async {
    await _pump(tester, [
      for (var id = 1; id <= 3; id++) suggestion(id),
    ], preset: FormFactorPreset.tv);
    for (var i = 0; i < 4 && !'${focusedStopId()}'.endsWith('.0'); i++) {
      await press(tester, 'D');
      await tester.pumpAndSettle();
    }
    await press(tester, 'R');
    await tester.pumpAndSettle();
    final at = focusedStopId();
    expect(at, endsWith('.1'));
    await press(tester, 'M');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(NfMenuRow, 'Not interested'));
    await tester.pumpAndSettle();
    expect(_titles(tester), ['Film 1', 'Film 3']);
    expect(focusedStopId(), at);
  });
}
