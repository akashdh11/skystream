// Plan 3S (Task 3S-6; decision 10): the picker of Explore's source,
// showExploreSourcePicker, opened from the header's source as a person does.
//
// - What it is: titled Explore source, a sheet on a phone, a popover under the
//   source on a tablet and a desktop, and the side panel on a TV; a row a
//   source, each with its glyph, its name and where it comes from; the one
//   shown checked, with focus on it.
// - What it does: a pick closes it, once, and shows that source; the one that
//   shows already asks for nothing new; Back leaves all as it is; focus goes
//   back to the source.
// - By the remote, by a screen reader, at 200 % text on the narrowest phone, in
//   Hindi and Kannada, and right to left, which is Arabic (1E Ruling 30).
//
// Its goldens are explore_screen_test's.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show
        FocusEngine,
        NfIcons,
        NfMenuRow,
        NfPopoverSurface,
        NfSheetSurface,
        NfTvPanelSurface;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, findStop, focusedStopId, press;
import 'package:skystream/common/metadata/explore_feed.dart'
    show exploreFeedProvider;
import 'package:skystream/common/metadata/explore_words.dart' show ExploreMode;
import 'package:skystream/features/explore/presentation/explore_header.dart';
import 'package:skystream/l10n/generated/app_localizations.dart'
    show lookupAppLocalizations;
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../support/app_golden.dart';
import 'support/explore_fakes.dart';
import 'support/explore_header_stack.dart';

final _l10n = AppLocalizationsEn();

/// The stops of the source and of the three rows.
const String _source = 'explore-source';
const String _movies = 'explore-sources.tmdb';
const String _anime = 'explore-sources.anime';
const String _stremio = 'explore-sources.stremio';

/// Pumps Explore's header showing [mode] on [preset], in [locale], in a window
/// of [size] when given and at [textScale], and returns the fixed feed, no call
/// noted yet.
Future<FixedExploreFeed> _pump(
  WidgetTester tester, {
  ExploreMode mode = ExploreMode.tmdb,
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  Size? size,
  double textScale = 1,
  Locale? locale,
}) async {
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await pumpAppScreen(
    tester,
    const ExploreHeaderStack(),
    preset: preset,
    locale: locale,
    overrides: exploreScreenOverrides(
      state: exploreLive(mode: mode),
      facts: preset.isTv ? exploreTvMidFacts : explorePhoneFacts,
      locale: locale ?? const Locale('en'),
    ),
  );
  if (size != null) {
    tester.view.physicalSize = size * preset.devicePixelRatio;
    await tester.pump();
  }
  final feed = ProviderScope.containerOf(
    tester.element(find.byType(ExploreHeaderStack)),
  ).read(exploreFeedProvider.notifier) as FixedExploreFeed;
  return feed..calls.clear();
}

/// Opens the picker by a tap on the source, and lets it settle.
Future<void> _open(WidgetTester tester) async {
  await tester.tap(findStop(_source));
  await tester.pumpAndSettle();
}

/// The picker's rows.
List<NfMenuRow> _rows(WidgetTester tester) =>
    tester.widgetList<NfMenuRow>(find.byType(NfMenuRow)).toList();

void main() {
  setUpAll(loadAppTestFonts);

  testWidgets(
    'it is titled Explore source: a sheet on a phone, a popover under '
    'the source on a tablet and a desktop, the side panel on a TV',
    (tester) async {
      for (final (preset, surface) in [
        (FormFactorPreset.phonePortrait, NfSheetSurface),
        (FormFactorPreset.phoneLandscape, NfSheetSurface),
        (FormFactorPreset.tabletPortrait, NfPopoverSurface),
        (FormFactorPreset.desktop, NfPopoverSurface),
        (FormFactorPreset.tv, NfTvPanelSurface),
      ]) {
        final why = preset.name;
        await _pump(tester, preset: preset);
        await _open(tester);
        expect(find.byType(surface), findsOneWidget, reason: why);
        if (surface != NfPopoverSurface) {
          expect(find.text('Explore source'), findsOneWidget, reason: why);
          continue;
        }
        // From the source's end, which is the page's: it lies in the window.
        final source = tester.getRect(findStop(_source));
        final popover = tester.getRect(find.byType(NfPopoverSurface));
        expect(popover.top, greaterThanOrEqualTo(source.bottom), reason: why);
        expect(popover.right, closeTo(source.right, 8), reason: why);
        expect(popover.width, 300, reason: why);
      }
    },
  );

  testWidgets(
    'a row a source, with its glyph and where it comes from; the one shown is checked and has focus',
    (tester) async {
      final handle = tester.ensureSemantics();
      for (final mode in ExploreMode.values) {
        for (final preset in [
          FormFactorPreset.phonePortrait,
          FormFactorPreset.desktop,
          FormFactorPreset.tv,
        ]) {
          final why = '${mode.name}, ${preset.name}';
          await _pump(tester, mode: mode, preset: preset);
          await _open(tester);
          expect(
            [
              for (final row in _rows(tester))
                (row.label, row.caption, row.icon, row.selected),
            ],
            [
              (
                _l10n.exploreSourceMovies,
                'Movies and series from TMDB',
                NfIcons.film,
                mode == ExploreMode.tmdb,
              ),
              (
                'Anime',
                'Anime from AniList',
                NfIcons.anime,
                mode == ExploreMode.anime,
              ),
              (
                _l10n.stremioAddons,
                'Catalogs from your add-ons',
                NfIcons.puzzle,
                mode == ExploreMode.stremio,
              ),
            ],
            reason: why,
          );
          expect(focusedStopId(), 'explore-sources.${mode.name}', reason: why);
          // Heard: the name, where it comes from, and which one is shown.
          for (final (stop, name, from, on) in [
            (
              _movies,
              _l10n.exploreSourceMovies,
              'Movies and series from TMDB',
              mode == ExploreMode.tmdb,
            ),
            (_anime, 'Anime', 'Anime from AniList', mode == ExploreMode.anime),
            (
              _stremio,
              _l10n.stremioAddons,
              'Catalogs from your add-ons',
              mode == ExploreMode.stremio,
            ),
          ]) {
            final node = tester.getSemantics(findStop(stop));
            expect(
              node,
              isSemantics(
                isButton: true,
                hasSelectedState: true,
                isSelected: on,
              ),
              reason: '$why: $stop',
            );
            expect(
              node.label,
              allOf(contains(name), contains(from)),
              reason: '$why: $stop',
            );
          }
        }
      }
      handle.dispose();
    },
  );

  testWidgets(
    'a pick closes it and shows that source; the one that shows, a tap '
    'beside it and Back change nothing',
    (tester) async {
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.desktop,
      ]) {
        final why = preset.name;
        final feed = await _pump(tester, preset: preset);
        await _open(tester);
        await tester.tap(findStop(_anime));
        await tester.pumpAndSettle();
        expect(find.byType(NfMenuRow), findsNothing, reason: why);
        expect(feed.calls, ['setMode anime'], reason: why);

        feed.calls.clear();
        await _open(tester);
        await tester.tap(findStop(_movies));
        await tester.pumpAndSettle();
        expect(find.byType(NfMenuRow), findsNothing, reason: why);
        expect(feed.calls, isEmpty, reason: '$why: the source that shows');

        await _open(tester);
        await tester.tapAt(
          tester.getBottomRight(find.byKey(ExploreHeaderStack.header)) -
              const Offset(2, 2),
        );
        await tester.pumpAndSettle();
        expect(find.byType(NfMenuRow), findsNothing, reason: '$why: beside it');
        expect(feed.calls, isEmpty, reason: '$why: beside it');
      }
    },
  );

  testWidgets('two picks in one frame close it once, and leave the page under '
      'it', (tester) async {
    final feed = await _pump(tester);
    await _open(tester);
    final rows = _rows(tester);
    rows[1].onPressed!();
    rows[0].onPressed!();
    await tester.pumpAndSettle();
    expect(find.byType(NfMenuRow), findsNothing);
    expect(find.byType(ExploreHeader), findsOneWidget);
    expect(feed.calls, ['setMode anime']);
  });

  testWidgets('a pick counts with the phone turned under the sheet, though the '
      'control that opened it is gone', (tester) async {
    final feed = await _pump(tester);
    final control = tester.element(findStop(_source));
    await _open(tester);
    tester.view.physicalSize =
        FormFactorPreset.phoneLandscape.logicalSize *
        FormFactorPreset.phoneLandscape.devicePixelRatio;
    await tester.pumpAndSettle();
    expect(control.mounted, isFalse, reason: 'the premise');
    expect(find.byType(NfSheetSurface), findsOneWidget);
    await tester.tap(findStop(_anime));
    await tester.pumpAndSettle();
    expect(find.byType(NfSheetSurface), findsNothing);
    expect(feed.calls, ['setMode anime']);
  });

  testWidgets('with the remote: OK on the source opens it on the source shown, '
      'Up and Down go through it, OK picks, Back leaves it, and focus is back on '
      'the source', (tester) async {
    for (final locale in const [Locale('en'), Locale('ar')]) {
      final why = locale.languageCode;
      final feed = await _pump(
        tester,
        preset: FormFactorPreset.tv,
        locale: locale,
      );
      expect(
        FocusEngine.of(tester.element(find.byType(ExploreHeader)))
            .requestEntry('explore-header'),
        isTrue,
      );
      await tester.pump();
      await press(tester, locale.languageCode == 'ar' ? 'R' : 'L');
      expectFocus(_source);
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expectFocus(_movies);
      await press(tester, 'U');
      expectFocus(_movies);
      await press(tester, 'D');
      expectFocus(_anime);
      await press(tester, 'D');
      expectFocus(_stremio);
      await press(tester, 'D');
      expectFocus(_stremio);

      await press(tester, 'B');
      await tester.pumpAndSettle();
      expect(find.byType(NfTvPanelSurface), findsNothing, reason: why);
      expectFocus(_source);
      expect(feed.calls, isEmpty, reason: '$why: Back');

      await press(tester, 'O');
      await tester.pumpAndSettle();
      await press(tester, 'D');
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expect(find.byType(NfTvPanelSurface), findsNothing, reason: why);
      expect(feed.calls, ['setMode anime'], reason: why);
      expectFocus(_source);
    }
  });

  testWidgets(
    'at 200 % text on the narrowest phone, in Hindi, Kannada and right '
    'to left, nothing runs over',
    (tester) async {
      for (final code in ['en', 'hi', 'kn', 'ar']) {
        final l10n = lookupAppLocalizations(Locale(code));
        await _pump(
          tester,
          size: const Size(320, 568),
          textScale: 2,
          locale: Locale(code),
        );
        await _open(tester);
        expect(tester.takeException(), isNull, reason: code);
        expect(find.text(l10n.exploreSource), findsOneWidget, reason: code);
        expect(
          [for (final row in _rows(tester)) (row.label, row.caption)],
          [
            (l10n.exploreSourceMovies, l10n.exploreSourceMoviesFrom),
            (l10n.anime, l10n.exploreSourceAnimeFrom),
            (l10n.stremioAddons, l10n.exploreSourceStremioFrom),
          ],
          reason: code,
        );
        for (final row in [_movies, _anime, _stremio]) {
          final box = tester.getRect(findStop(row));
          expect(box.left, greaterThanOrEqualTo(0), reason: '$code: $row');
          expect(box.right, lessThanOrEqualTo(320), reason: '$code: $row');
          expect(box.height, greaterThanOrEqualTo(48), reason: '$code: $row');
        }
      }
    },
  );
}
