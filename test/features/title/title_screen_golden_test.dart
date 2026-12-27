// The title page's pictures: its states on every device, in both directions
// (plan 2J, Ruling 2J-22; plan 3K, Ruling 3K-18).
//
// They skip off Linux (skipGoldens); the kit-goldens workflow draws their
// masters, and none is committed (Ruling 2J-22 (6)).

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart' show TmdbNoKey, TmdbOffline;
import 'package:sky_extensions/sky_extensions.dart' show ExtensionTimedOut;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, findStop, press, skipGoldens;
import 'package:skystream/common/extensions/searchable_providers.dart';
import 'package:skystream/features/title/presentation/season_chips.dart'
    show seasonStop;
import 'package:skystream/features/title/title.dart';

import '../../support/app_golden.dart';
import 'support/sources_fakes.dart';
import 'support/title_fakes.dart';
import 'support/title_screen_support.dart';

/// Pumps [datedTmdbSeries]'s page with its first season's three episodes, picks
/// its second season, and leaves it loading, or, when [failed], failed
/// offline: on a TV by the remote, down from Play to the chips and along them to
/// Season 2, else by a tap on its chip.
Future<void> _pumpSeasonState(
  WidgetTester tester, {
  required bool failed,
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  Locale? locale,
  bool reduceMotion = false,
}) async {
  final service = FakeTitleService();
  await pumpTmdbSeries(
    tester,
    service,
    firstSeason: tmdbEpisodesAt(1001, 1, 3),
    preset: preset,
    locale: locale,
    reduceMotion: reduceMotion,
  );
  if (preset.isTv) {
    // The card that finds direct links stands over the seasons. The arrows are
    // the screen's sides: right to left, Season 2 is on the left of Season 1.
    await press(tester, 'D');
    expectFocus('title-direct-links');
    await press(tester, locale == null ? 'DRO' : 'DLO');
    expectFocus(seasonStop(2));
  } else {
    await tester.tap(findStop(seasonStop(2)));
  }
  await showChange(tester);
  if (failed) {
    service.episodeLoads.last.fail(const TmdbOffline());
    await showChange(tester);
  }
  await tester.pumpAndSettle();
}

/// Pumps the page of the file's golden of [kind] and lets it show:
/// - `film` and `series`: [aFilm]'s and [aSeries]'s, loaded;
/// - `failed`: [pluginTitle]'s, its load timed out;
/// - `missing`: [pluginTitle]'s, its extension not installed;
/// - `tmdb-key`: TMDB's stand-in's film 1, which there is no TMDB key to
///   ask for (plan 3K, Ruling 3K-18);
/// - `anilist-unlinked`: [datedAnime]'s, which ani.zip links to no TMDB title.
Future<void> _pumpGolden(
  WidgetTester tester,
  String kind, {
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  Locale? locale,
  bool reduceMotion = false,
}) async {
  final service = FakeTitleService();
  final ({TitleTarget target, SearchableProviders view}) page = switch (kind) {
    'tmdb-key' => targetOf(tmdbLoaded()),
    'anilist-unlinked' => targetOf(datedAnime()),
    _ => (
      target: pluginTitle,
      view: viewOf([if (kind != 'missing') pluginEntry]),
    ),
  };
  await pumpTitlePage(
    tester,
    service: service,
    view: page.view,
    target: page.target,
    preset: preset,
    locale: locale,
    reduceMotion: reduceMotion,
  );
  switch (kind) {
    case 'film':
      await answerLoad(tester, service, aFilm());
    case 'series':
      await answerLoad(tester, service, aSeries());
    case 'failed':
      service.loads.single.fail(
        ExtensionTimedOut(pluginEntry.plugin, const Duration(seconds: 90)),
      );
      await showChange(tester);
    case 'tmdb-key':
      service.loads.single.fail(const TmdbNoKey());
      await showChange(tester);
    case 'anilist-unlinked':
      await answerLoad(tester, service, datedAnime());
  }
}

void main() {
  setUpAll(loadAppTestFonts);

  for (final preset in [
    FormFactorPreset.phonePortrait,
    FormFactorPreset.tabletPortrait,
    FormFactorPreset.desktop,
    FormFactorPreset.tv,
  ]) {
    for (final (dir, locale) in [('ltr', null), ('rtl', const Locale('ar'))]) {
      // Ruling 3K-18 (Task 3K-5) adds the key's state and an AniList title
      // not linked to TMDB.
      for (final kind in [
        'film',
        'series',
        'failed',
        'missing',
        'tmdb-key',
        'anilist-unlinked',
      ]) {
        testWidgets('golden: title, $kind, ${preset.name}, $dir', (
          tester,
        ) async {
          await _pumpGolden(tester, kind, preset: preset, locale: locale);
          expect(tester.takeException(), isNull);
          await expectLater(
            find.byType(TitleScreen),
            matchesGoldenFile('goldens/title_${kind}_${preset.name}_$dir.png'),
          );
        }, skip: skipGoldens);
      }
    }
  }

  // Ruling 3K-18 (Task 3K-4b): a TMDB series' second season loading and
  // failed, on a phone and a TV, in both directions; and each on a phone,
  // left to right, under Reduce Motion. The masters come from the owner's
  // run, and the Ubuntu VM's goldens step draws them.
  for (final preset in [FormFactorPreset.phonePortrait, FormFactorPreset.tv]) {
    for (final (dir, locale) in [('ltr', null), ('rtl', const Locale('ar'))]) {
      for (final kind in ['season-loading', 'season-failed']) {
        testWidgets('golden: title, $kind, ${preset.name}, $dir', (
          tester,
        ) async {
          await _pumpSeasonState(
            tester,
            failed: kind == 'season-failed',
            preset: preset,
            locale: locale,
          );
          expect(tester.takeException(), isNull);
          await expectLater(
            find.byType(TitleScreen),
            matchesGoldenFile('goldens/title_${kind}_${preset.name}_$dir.png'),
          );
        }, skip: skipGoldens);
      }
    }
  }
  for (final kind in ['season-loading', 'season-failed']) {
    testWidgets('golden: title, $kind, phonePortrait, ltr, Reduce Motion', (
      tester,
    ) async {
      await _pumpSeasonState(
        tester,
        failed: kind == 'season-failed',
        reduceMotion: true,
      );
      expect(tester.takeException(), isNull);
      await expectLater(
        find.byType(TitleScreen),
        matchesGoldenFile('goldens/title_${kind}_phonePortrait_ltr_rm.png'),
      );
    }, skip: skipGoldens);
  }

  // Ruling 3K-18 (Task 3K-5): the key's state and an AniList title not
  // linked to TMDB, each on a phone, left to right, under Reduce Motion.
  for (final kind in ['tmdb-key', 'anilist-unlinked']) {
    testWidgets('golden: title, $kind, phonePortrait, ltr, Reduce Motion', (
      tester,
    ) async {
      await _pumpGolden(tester, kind, reduceMotion: true);
      expect(tester.takeException(), isNull);
      await expectLater(
        find.byType(TitleScreen),
        matchesGoldenFile('goldens/title_${kind}_phonePortrait_ltr_rm.png'),
      );
    }, skip: skipGoldens);
  }
}
