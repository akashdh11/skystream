// What the tests of the title page's screen share: title_screen_test.dart and its
// _seasons, _states, _debrid and _golden neighbours.
//
// The page is hosted as the shell hosts a screen (pumpAppScreen), over a
// FakeTitleService whose loads the test answers and the test's views
// (title_fakes.dart); its sources panel over a FakeSourcesCalls (sources_fakes.dart).
// Right to left is Arabic (1E Ruling 30), and Reduce Motion is read as the
// developer page's test reads it. Every address is synthetic.
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart' show FocusStop, NfContext, NfTokens;
import 'package:sky_core/sky_core.dart';
import 'package:sky_test/sky_test.dart' show FormFactorPreset;
import 'package:skystream/common/extensions/searchable_providers.dart';
import 'package:skystream/common/extensions/title_service.dart';
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/features/title/application/title_page_key.dart';
import 'package:skystream/features/title/application/title_shelf.dart';
import 'package:skystream/features/title/application/title_view_state.dart';
import 'package:skystream/features/title/title.dart';

import '../../../support/app_golden.dart';
import '../../developer/support/fakes.dart';
import 'sources_fakes.dart';
import 'title_fakes.dart';
import 'watch_fakes.dart' show FakeHistory, begunAt;

/// A ready SkyStream base provider, and its title.
final pluginEntry = skyEntry('com.example.plugin');
final pluginTitle = titleOf(pluginEntry);

/// A film, with its one episode.
LoadedTitle aFilm() => loadedTitle(
  title: 'Glass Harbor',
  episodes: episodesOf(1),
  description:
      'Every night one more ship is missing from the harbour of a small town.',
);

/// A series of two seasons: four episodes, then three.
LoadedTitle aSeries() => loadedTitle(
  title: 'Hollow Peak',
  year: 2022,
  episodes: [...episodesOf(4), ...episodesOf(3, season: 2)],
  description: 'A rescue pilot and a mountain guide look for a lost village.',
);

/// The page's header: a widget that marks a header for a screen reader.
final Finder pageHeader = find.byWidgetPredicate(
  (widget) => widget is Semantics && (widget.properties.header ?? false),
);

NfTokens tokensOf(WidgetTester tester) =>
    tester.element(find.byType(TitleScreen)).nf;

/// The window in dp.
Size windowOf(WidgetTester tester) =>
    tester.view.physicalSize / tester.view.devicePixelRatio;

/// Pumps the page of [target] as the shell hosts it, over [service], the
/// view [view] and [navigator], and lets the view arrive: the page then
/// loads, when [view] has its provider ready.
Future<void> pumpTitlePage(
  WidgetTester tester, {
  required FakeTitleService service,
  required SearchableProviders view,
  TitleTarget? target,
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  Locale? locale,
  bool reduceMotion = false,
  FakeNavigator? navigator,
  FakeHistory? history,
  List<Override> more = const [],
  Widget Function(Widget screen)? around,
}) async {
  final screen = TitleScreen(target: target ?? pluginTitle);
  await pumpAppScreen(
    tester,
    around == null ? screen : around(screen),
    preset: preset,
    locale: locale,
    reduceMotion: reduceMotion,
    overrides: [
      ...titleOverrides(
        service: service,
        views: Stream.value(view),
        history: history,
      ),
      appNavigatorProvider.overrideWithValue(navigator ?? FakeNavigator()),
      ...more,
    ],
  );
  await tester.pump();
}

/// Lets a change of the page's state show: the change lands, and the page is
/// built again in the frame after.
Future<void> showChange(WidgetTester tester) async {
  await tester.pump();
  await tester.pump();
}

/// Answers the page's load with [title] and lets it show: its fade, which
/// starts in the frame that builds it, ends, and on a TV its first stop takes
/// focus.
Future<void> answerLoad(
  WidgetTester tester,
  FakeTitleService service,
  LoadedTitle? title, {
  bool alreadyAnswered = false,
}) async {
  if (!alreadyAnswered) service.loads.last.answer(title);
  await letLand(tester);
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pump();
}

/// The page on the screen, whose key its three states are read by.
TitlePageKey pageKeyOf(WidgetTester tester) =>
    titlePageOf(tester.element(find.byType(TitleScreen)));

/// The title as the page loaded it, or why there is none.
TitleViewState pageStateOf(WidgetTester tester) =>
    containerOf(tester).read(pageKeyOf(tester).load);

/// The season the page has open, and its episodes.
TitleShelfState shelfOf(WidgetTester tester) =>
    containerOf(tester).read(pageKeyOf(tester).shelf)!;

/// The ids of every stop built now, on screen or off it.
Set<String> builtStopIds() => {
  for (final element in find.byType(FocusStop, skipOffstage: false).evaluate())
    (element.widget as FocusStop).id,
};

/// The container above the page, or above [at] when given.
ProviderContainer containerOf(WidgetTester tester, [Finder? at]) =>
    ProviderScope.containerOf(
      tester.element(at ?? find.byType(TitleScreen)),
      listen: false,
    );

/// TMDB's stand-in's series 1001, of [seasons], with a year and a
/// description, as its page loads it.
LoadedTitle datedTmdbSeries({List<int> seasons = const [1, 2]}) {
  final series = tmdbLoaded(
    kind: TmdbKind.tv,
    id: 1001,
    title: 'Stand-in Series 1001',
    imdbId: 'tt910001001',
    seasons: seasons,
  );
  return LoadedTitle(
    series.item.copyWith(
      year: 2019,
      description: "A made-up series, as TMDB's stand-in serves it.",
    ),
    series.origin,
  );
}

/// Pumps the page of [series], a TMDB series, [datedTmdbSeries]'s by default,
/// over [service], answers its load, and its first season's ask with
/// [firstSeason] when that is given, and lets it show: its fade ends, and on
/// a TV its first stop takes focus.
Future<void> pumpTmdbSeries(
  WidgetTester tester,
  FakeTitleService service, {
  LoadedTitle? series,
  List<Episode>? firstSeason,
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  Locale? locale,
  bool reduceMotion = false,
}) async {
  final loaded = series ?? datedTmdbSeries();
  final (:target, :view) = targetOf(loaded);
  await pumpTitlePage(
    tester,
    service: service,
    view: view,
    target: target,
    preset: preset,
    locale: locale,
    reduceMotion: reduceMotion,
    // It was begun, and somebody finds links for it: Play stands first (4D-R5).
    history: begunAt(
      loaded.item.url,
      Episode(name: '', url: '', season: 1, episode: 1),
    ),
    more: sourcesOverrides(FakeSourcesCalls()),
  );
  service.loads.single.answer(loaded);
  await letLand(tester);
  if (firstSeason != null) service.episodeLoads.single.answer(firstSeason);
  makeRoomForSources(tester);
  await answerLoad(tester, service, null, alreadyAnswered: true);
}

/// What Available Sources offers on a TMDB or an AniList title's page here,
/// where no provider is there to be asked.
const extensionsStop = 'title-sources-extensions';

/// An AniList title shown from AniList's own details, as its page loads it:
/// the AniList stand-in's title 3, with a year and a description, and [why]
/// it has nothing to play.
LoadedTitle datedAnime({AniListNoSources why = AniListNoSources.notLinked}) {
  final anime = aniListLoaded(why: why);
  return LoadedTitle(
    anime.item.copyWith(
      year: 2021,
      description: "A made-up anime, as AniList's stand-in serves it.",
    ),
    anime.origin,
  );
}
