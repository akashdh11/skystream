// The card for a title's direct links (plan 4D, 4D-R8; Task 4D-5): what it says
// for each system, that it asks nobody, why there is none, its place from the
// first frame, and how the keys and a screen reader come to it.
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfButton, NfSourceCard;
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart'
    show TmdbNoKey, TmdbOffline, TmdbRefused;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, findStop, focusedStopId, press;
import 'package:skystream/common/extensions/title_service.dart';
import 'package:skystream/features/title/application/title_finders.dart';
import 'package:skystream/features/title/presentation/title_direct_links.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../support/app_golden.dart' show loadAppTestFonts;
import 'support/page_support.dart';
import 'support/page_view_support.dart';
import 'support/sources_fakes.dart';
import 'support/title_fakes.dart';

final _l10n = AppLocalizationsEn();

const _phone = FormFactorPreset.phonePortrait;
const _desktop = FormFactorPreset.desktop;
const _tv = FormFactorPreset.tv;
const _stop = 'title-direct-links';

final _film = tmdbLoaded();
final _alpha = skyEntry('com.example.alpha');
final _card = find.byType(TitleDirectLinks);
final _slot = find.byKey(const ValueKey<String>('title-sources-slot'));

void main() {
  setUpAll(loadAppTestFonts);

  Future<OpenPage> open(
    WidgetTester tester, {
    LoadedTitle? title,
    FormFactorPreset preset = _phone,
    int scrapers = 0,
    int addons = 0,
    double textScale = 1,
    Locale? locale,
    void Function(OpenPage page)? prepare,
  }) async {
    final page = await openTitle(
      tester,
      title ?? _film,
      preset: preset,
      textScale: textScale,
      locale: locale,
      views: Stream.value(viewOf([_alpha])),
      prepare: (page) {
        page.calls.switchOn(scrapers: scrapers, addons: addons);
        prepare?.call(page);
      },
    );
    makeRoomForSources(tester, textScale: textScale);
    await tester.pump();
    return page;
  }

  for (final (scrapers, addons, says) in [
    (
      4,
      0,
      [
        _l10n.nuvioPlugins,
        '4 SCRAPERS',
        'Sources found by TMDB ID, best first.',
      ],
    ),
    (
      0,
      3,
      [_l10n.stremioAddons, '3 ADD-ONS', 'From your add-ons, best first.'],
    ),
    (
      4,
      1,
      [
        'More sources',
        '1 ADD-ON',
        '4 SCRAPERS',
        'From your add-ons and scrapers, best first.',
      ],
    ),
  ]) {
    testWidgets('$scrapers scrapers and $addons add-ons: ${says.first}, and '
        'nobody is asked', (tester) async {
      final page = await open(tester, scrapers: scrapers, addons: addons);
      for (final text in says) {
        expect(
          find.descendant(of: _card, matching: find.text(text)),
          findsOneWidget,
        );
      }
      await page.land();
      await tester.pump(const Duration(seconds: 3));
      expect(find.text('Search for sources'), findsOneWidget);
      expect(page.calls.scopes, isEmpty);

      await tester.tap(findStop(_stop));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(page.calls.scopes, isNotEmpty);
    });
  }

  testWidgets('a film is asked for as soon as it is known, once', (
    tester,
  ) async {
    final page = await open(tester, scrapers: 1);
    await tester.tap(findStop(_stop));
    await tester.pump();
    expect(
      find.descendant(of: _card, matching: find.text('Opening…')),
      findsOneWidget,
    );
    await page.land();
    expect(page.calls.nuvioCalls, hasLength(1));
  });

  testWidgets('a series asks for the episode, and nobody else is asked', (
    tester,
  ) async {
    final page = await openTitle(tester, tmdbSeries(), prepare: findsLinks);
    await page.land();
    for (final season in page.service.episodeLoads) {
      season.answer(tmdbEpisodesAt(1001, 1, 12));
    }
    await letLand(tester);
    await tester.scrollUntilVisible(
      find.text('Choose an episode'),
      100,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(findStop(_stop));
    await tester.pumpAndSettle();
    expect(find.text(_l10n.titleSelectEpisode), findsOneWidget);
    expect(findStop('pick-title-episode-1-1'), findsOneWidget);
    expect(page.calls.scopes, isEmpty);
  });

  testWidgets('nobody on: no card, and the row has the width', (tester) async {
    final page = await open(tester, preset: _desktop);
    expect(_card, findsNothing);
    await page.land();
    expect(_card, findsNothing);
  });

  for (final (name, title, failure, says) in [
    (
      'an anime that is not linked',
      aniListLoaded(),
      null,
      "This anime isn't linked to TMDB, so no more sources can be found.",
    ),
    (
      'an anime, TMDB out of reach',
      aniListLoaded(why: AniListNoSources.tmdbUnreachable),
      null,
      "Couldn't reach TMDB, so no more sources can be found.",
    ),
    (
      'no key',
      _film,
      const TmdbNoKey(),
      'The app has no TMDB key, so no more sources can be found.',
    ),
    (
      'a refused key',
      _film,
      const TmdbRefused(),
      'TMDB refused the key, so no more sources can be found.',
    ),
    (
      'no TMDB',
      _film,
      const TmdbOffline(),
      "Couldn't reach TMDB, so no more sources can be found.",
    ),
  ]) {
    testWidgets('$name: a line says why, no stop, in the same place', (
      tester,
    ) async {
      final page = await open(tester, title: title, scrapers: 1);
      final place = tester.getRect(_card);
      failure == null ? await page.land() : await page.fail(failure);
      await tester.pump(const Duration(seconds: 1));
      expect(
        find.descendant(of: _card, matching: find.text(says)),
        findsOneWidget,
      );
      expect(findStop(_stop), findsNothing);
      expect(tester.getRect(_card), place);
    });
  }

  for (final (preset, textScale) in [
    (_phone, 1.0),
    (_phone, 2.0),
    (_desktop, 1.0),
    (_tv, 1.0),
  ]) {
    testWidgets('an anime without a TMDB key: a card of the same size says why '
        'and asks for one, ${preset.name} at $textScale', (tester) async {
      final anime = aniListLoaded(why: AniListNoSources.needsTmdbKey);
      final page = await open(
        tester,
        title: anime,
        scrapers: 1,
        preset: preset,
        textScale: textScale,
      );
      final place = tester.getRect(_card);
      await page.land();
      await tester.pump(const Duration(seconds: 1));
      expect(tester.getRect(_card), place);
      for (final text in [
        'More sources',
        'The app has no TMDB key, so no more sources can be found.',
        'Enter a TMDB key',
      ]) {
        final words = find.descendant(of: _card, matching: find.text(text));
        expect(words, findsOneWidget);
        expect(
          tester.renderObject<RenderParagraph>(words).didExceedMaxLines,
          isFalse,
          reason: text,
        );
      }
      expect(findStop(_stop), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  group('its place', () {
    for (final preset in [_phone, _desktop, _tv]) {
      testWidgets('is kept while a system starts, for two seconds, '
          '${preset.name}', (tester) async {
        final page = await open(
          tester,
          preset: preset,
          prepare: (page) => page.calls.startSlowly(ExtensionSystem.nuvio),
        );
        final place = tester.getRect(_card);
        expect(findStop(_stop), findsNothing);
        page.calls.scrapers = 2;
        page.calls.nuvioActive = true;
        page.calls.started(ExtensionSystem.nuvio);
        await tester.pump();
        await tester.pump();
        expect(tester.getRect(_card), place);
        expect(findStop(_stop), findsOneWidget);
        await page.land();
        expect(tester.getRect(_card), place);
      });
    }

    testWidgets('goes after that, and does not come back under the eyes', (
      tester,
    ) async {
      final page = await open(
        tester,
        preset: _desktop,
        prepare: (page) => page.calls.startSlowly(ExtensionSystem.nuvio),
      );
      await tester.pump(TitleFinders.startLimit);
      await tester.pump();
      expect(_card, findsNothing);
      page.calls.scrapers = 2;
      page.calls.nuvioActive = true;
      page.calls.started(ExtensionSystem.nuvio);
      await tester.pump();
      await tester.pump();
      expect(_card, findsNothing);
    });

    testWidgets('beside the cards it is as high as they are, and under them on '
        'a phone over the full width', (tester) async {
      await open(tester, preset: _desktop, scrapers: 1);
      final slot = tester.getRect(_slot);
      expect(tester.getSize(_card).width, 330);
      expect(tester.getRect(_card).top, slot.top);
      expect(tester.getRect(_card).bottom, slot.bottom);
      expect(slot.height, NfSourceCard.heightOf(tester.element(_card)));

      await open(tester, scrapers: 1, addons: 1);
      expect(
        tester.getRect(_card).top,
        greaterThan(tester.getRect(_slot).bottom),
      );
      expect(tester.getSize(_card).width, 390 - 2 * 20);
      expect(tester.takeException(), isNull);
    });

    for (final preset in [_phone, _desktop, _tv]) {
      testWidgets('all of it has room at 200 %, ${preset.name}', (
        tester,
      ) async {
        for (final language in ['en', 'hi', 'kn']) {
          for (final (scrapers, addons) in [(12, 0), (0, 12), (12, 12)]) {
            await open(
              tester,
              preset: preset,
              scrapers: scrapers,
              addons: addons,
              textScale: 2,
              locale: Locale(language),
            );
            expect(tester.takeException(), isNull, reason: language);
          }
          for (final why in [
            AniListNoSources.needsTmdbKey,
            AniListNoSources.tmdbKeyRefused,
          ]) {
            final page = await open(
              tester,
              title: aniListLoaded(why: why),
              preset: preset,
              scrapers: 1,
              textScale: 2,
              locale: Locale(language),
            );
            await page.land();
            await tester.pump(const Duration(seconds: 1));
            expect(findStop(_stop), findsOneWidget);
            expect(tester.takeException(), isNull, reason: '$language $why');
          }
        }
      });
    }
  });

  group('the keys', () {
    testWidgets('on a TV Right from the last card comes to it, Left goes back, '
        'and it is one stop', (tester) async {
      final page = await open(tester, preset: _tv, scrapers: 1);
      await page.land();
      await tester.pumpAndSettle();
      page.sources.searchOf(_alpha).answer([
        'Stand-in Film 1',
        'Stand-in Film 1 2',
      ]);
      await letLand(tester);
      await tester.pumpAndSettle();
      await press(tester, 'D');
      expect(focusedStopId(), startsWith('title-source.'));
      await press(tester, 'R');
      expect(focusedStopId(), startsWith('title-source.'));
      await press(tester, 'R');
      expect(focusedStopId(), _stop);
      expect(
        find.descendant(of: _card, matching: find.byType(NfButton)),
        findsNothing,
      );
      await press(tester, 'L');
      expect(focusedStopId(), startsWith('title-source.'));
      await press(tester, 'R');
      await press(tester, 'O');
      await tester.pump(const Duration(milliseconds: 400));
      expect(page.calls.nuvioCalls, hasLength(1));
    });

    testWidgets('its card goes with the focus on it: the row gets that', (
      tester,
    ) async {
      final page = await open(tester, preset: _tv, scrapers: 1);
      await page.land();
      await tester.pumpAndSettle();
      await press(tester, 'D');
      await press(tester, 'R');
      expect(focusedStopId(), _stop);
      page.calls.switchOn();
      await tester.pump();
      await tester.pump();
      expect(focusedStopId(), 'title-sources-wait');
    });
  });

  testWidgets('a screen reader hears what it is, then its button', (
    tester,
  ) async {
    final reader = tester.ensureSemantics();
    await open(tester, scrapers: 4);
    final said = tester.getSemantics(find.text(_l10n.nuvioPlugins)).label;
    expect(
      said,
      '${_l10n.nuvioPlugins}\n4 scrapers\n'
      'Sources found by TMDB ID, best first.',
    );
    expect(
      tester.getSemantics(findStop(_stop)),
      isSemantics(label: 'Search for sources', isButton: true),
    );
    reader.dispose();
  });
}
