// What stands at the foot of a title's page (plan 4D, Task 4D-6): who produced
// it, what else is known of it, the names of its trailers, and who made it, in a
// line under its story. Which words those are is title_detail_words_test.dart's.
// Every address is synthetic.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart' show initializeDateFormatting;
import 'package:nightfall/nightfall.dart';
import 'package:sky_core/sky_core.dart' show TmdbKind;
import 'package:sky_test/sky_test.dart';
import 'package:skystream/common/extensions/title_facts.dart';
import 'package:skystream/common/extensions/title_service.dart'
    show LoadedTitle;
import 'package:skystream/features/title/domain/title_extras.dart'
    show ShownTrailer, videosOf;
import 'package:skystream/features/title/presentation/title_details_list.dart';
import 'package:skystream/features/title/presentation/title_production.dart';
import 'package:skystream/features/title/presentation/title_trailers.dart';
import 'package:skystream/features/title/title.dart' show TitleScreen;
import 'package:skystream/l10n/generated/app_localizations.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import 'support/page_view_support.dart';
import 'support/sources_fakes.dart';

final _l10n = AppLocalizationsEn();

const _logo = 'https://img.test/northlight.png';

final _facts = TitleFacts(
  source: const TmdbSource(),
  tagline: 'Nine orbits. One way down.',
  status: 'Released',
  releaseDate: DateTime.utc(2026, 3, 6),
  originalLanguage: 'en',
  countries: const ['GB'],
  budget: 48000000,
  revenue: 212000000,
  directors: const ['Mara Okafor'],
  companies: const [
    CompanyFacts('Northlight', logoUrl: _logo),
    CompanyFacts('Halcyon'),
    CompanyFacts('Halcyon'),
  ],
  trailers: const [
    TitleTrailer('aaaaaaaaaaa', name: 'Official Trailer', official: true),
    TitleTrailer('bbbbbbbbbbb', name: 'Teaser', kind: TrailerKind.teaser),
  ],
);

LoadedTitle _film(TitleFacts? facts) {
  final film = tmdbLoaded(title: 'Low Orbit');
  return LoadedTitle(
    film.item.copyWith(description: 'The last crew aboard a station.'),
    film.origin,
    facts: facts,
  );
}

/// The page of a film with [facts], landed, in a window high enough for all of it.
Future<OpenPage> _open(
  WidgetTester tester,
  TitleFacts? facts, {
  Size window = const Size(390, 2400),
  double textScale = 1,
  Locale? locale,
}) async {
  final page = await openTitle(
    tester,
    _film(facts),
    window: window,
    textScale: textScale,
    locale: locale,
  );
  await page.land();
  return page;
}

AppLocalizations _l10nOf(WidgetTester tester) =>
    AppLocalizations.of(tester.element(find.byType(TitleScreen)))!;

double _topOf(WidgetTester tester, String text) =>
    tester.getTopLeft(find.text(text)).dy;

void main() {
  setUpAll(initializeDateFormatting);

  test('a video of YouTube has its name, its still, and stands once', () {
    expect(
      videosOf([..._facts.trailers, const TitleTrailer('aaaaaaaaaaa')]),
      const [
        ShownTrailer(
          'https://www.youtube.com/watch?v=aaaaaaaaaaa',
          name: 'Official Trailer',
          still: 'https://i.ytimg.com/vi/aaaaaaaaaaa/mqdefault.jpg',
        ),
        ShownTrailer(
          'https://www.youtube.com/watch?v=bbbbbbbbbbb',
          name: 'Teaser',
          still: 'https://i.ytimg.com/vi/bbbbbbbbbbb/mqdefault.jpg',
        ),
      ],
    );
  });

  testWidgets('a film says who made it under its story, and at the foot who '
      'produced it and what else is known', (tester) async {
    await _open(tester, _facts);
    final tops = [
      for (final text in [
        'The last crew aboard a station.',
        'Director: Mara Okafor',
        'Official Trailer',
        'Production',
        _l10n.movieDetails,
        '“Nine orbits. One way down.”',
        'Status',
        _l10n.releaseDate,
        _l10n.originalLanguage,
        _l10n.originCountry,
        'Budget',
        'Revenue',
      ])
        _topOf(tester, text),
    ];
    expect(tops, [...tops]..sort());
    expect(find.text('Teaser'), findsOneWidget);
    // Each company once.
    expect(find.text('Halcyon'), findsOneWidget);
    // On a phone the value stands at the end of its label's line.
    expect(_topOf(tester, 'Released'), _topOf(tester, 'Status'));
    expect(tester.getTopRight(find.text('Released')).dx, 390 - 20);
    expect(find.text(r'$212,000,000'), findsOneWidget);
  });

  testWidgets('what nobody sent has no heading and no gap', (tester) async {
    await _open(tester, const TitleFacts(source: TmdbSource()));
    expect(find.byType(TitleProduction), findsNothing);
    expect(find.byType(TitleDetailsList), findsNothing);
    expect(find.byType(TitleTrailerRow), findsNothing);
    expect(find.textContaining('Director'), findsNothing);
  });

  testWidgets('from 1200 dp the details stand beside each other', (
    tester,
  ) async {
    await _open(tester, _facts, window: const Size(1440, 2400));
    expect({
      for (final label in ['Status', _l10n.releaseDate, 'Budget', 'Revenue'])
        _topOf(tester, label),
    }, hasLength(1));
    expect(
      _topOf(tester, 'Released'),
      greaterThan(tester.getBottomLeft(find.text('Status')).dy),
    );
  });

  testWidgets('a long value goes under its label, with large text on a small '
      'phone', (tester) async {
    await _open(
      tester,
      TitleFacts(
        source: const AddonSource('Cinemeta'),
        awards: 'Won 2 Oscars. 14 wins & 25 nominations in total',
        companies: _facts.companies,
        directors: const ['Mara Okafor', 'Ann Poe', 'Jane Roe', 'Max Moe'],
      ),
      window: const Size(320, 5200),
      textScale: 2,
    );
    expect(tester.takeException(), isNull);
    final label = tester.getRect(find.text('Awards'));
    final value = tester.getRect(find.textContaining('Won 2 Oscars'));
    expect(value.top, greaterThanOrEqualTo(label.bottom));
    expect(value.left, label.left);
    expect(value.right, lessThanOrEqualTo(320 - 20));
  });

  testWidgets('a company shows its name until its logo is there, on a light '
      'ground, and again when that fails; nothing moves', (tester) async {
    final page = await _open(tester, _facts);
    final row = find.byType(TitleProduction);
    final name = find.descendant(of: row, matching: find.text('Northlight'));
    Color groundOf(Finder tile) =>
        (tester
                    .widget<DecoratedBox>(
                      find
                          .ancestor(
                            of: tile,
                            matching: find.byType(DecoratedBox),
                          )
                          .first,
                    )
                    .decoration
                as BoxDecoration)
            .color!;
    final artwork = find.descendant(of: row, matching: find.byType(NfArtwork));
    final colors = tester.element(row).nf.colors;
    expect(name, findsOneWidget);
    expect(
      Color.alphaBlend(groundOf(name), colors.base),
      isSameColorAs(colors.surface1),
    );
    final before = tester.getRect(find.text('Halcyon'));

    await page.pictures.give(tester, _logo);
    expect(name, findsNothing);
    expect(groundOf(artwork), colors.text1);
    expect(tester.getRect(find.text('Halcyon')), before);

    final other = await _open(tester, _facts);
    await other.pictures.refuse(tester, _logo);
    expect(name, findsOneWidget);
    expect(
      Color.alphaBlend(groundOf(name), colors.base),
      isSameColorAs(colors.surface1),
    );
    expect(tester.getRect(find.text('Halcyon')), before);
  });

  testWidgets(
    'a screen reader hears a label with its value, and each company',
    (tester) async {
      final semantics = tester.ensureSemantics();
      await _open(tester, _facts);
      expect(find.bySemanticsLabel('Northlight'), findsOneWidget);
      expect(
        tester.getSemantics(find.text('Status')),
        isSemantics(label: 'Status\nReleased'),
      );
      semantics.dispose();
    },
  );

  testWidgets('in Arabic the label is at the right and the value at the left', (
    tester,
  ) async {
    await _open(tester, _facts, locale: const Locale('ar'));
    // A language's name is English in every language.
    final value = tester.getRect(find.textContaining('English'));
    final label = tester.getRect(find.text(_l10nOf(tester).originalLanguage));
    expect(value.left, 20);
    expect(label.right, 370);
  });

  testWidgets('on a TV one more Down shows the foot of the page, which has no '
      'stop, and Up goes back', (tester) async {
    final page = await openTitle(
      tester,
      _film(_facts),
      preset: FormFactorPreset.tv,
    );
    await page.land();
    // Down to the trailers, the last band, and once more.
    for (var presses = 0; presses < 8; presses++) {
      if (focusedStopId()?.startsWith('title-trailer') ?? false) break;
      await press(tester, 'D');
    }
    final last = focusedStopId();
    expect(last, startsWith('title-trailers'));
    await press(tester, 'D');
    await tester.pumpAndSettle();
    expect(focusedStopId(), last);
    // A TV has no line for the credits on its first screen.
    expect(find.text('Director: Mara Okafor'), findsNothing);
    for (final text in ['Production', 'Director', 'Mara Okafor', 'Revenue']) {
      final place = tester.getRect(find.text(text));
      expect(place.bottom, lessThanOrEqualTo(540), reason: text);
      expect(place.top, greaterThanOrEqualTo(0), reason: text);
    }
    await press(tester, 'U');
    await tester.pumpAndSettle();
    expect(focusedStopId(), isNot(last));
  });

  testWidgets('on a TV a foot higher than the window is read a step a press, '
      'and Up comes back the same way', (tester) async {
    final companies = [
      for (var i = 0; i < 10; i++)
        CompanyFacts('Company $i of ${'very ' * 6}many'),
    ];
    final page = await openTitle(
      tester,
      _film(
        TitleFacts(
          source: _facts.source,
          tagline: _facts.tagline,
          status: _facts.status,
          releaseDate: _facts.releaseDate,
          originalLanguage: 'en',
          countries: const ['GB', 'IN', 'JP', 'US', 'FR', 'DE'],
          budget: _facts.budget,
          revenue: _facts.revenue,
          directors: const ['Mara Okafor', 'Ines Falk', 'Tomas Reyes'],
          companies: companies,
          trailers: _facts.trailers,
        ),
      ),
      preset: FormFactorPreset.tv,
    );
    await page.land();
    for (var presses = 0; presses < 8; presses++) {
      if (focusedStopId()?.startsWith('title-trailer') ?? false) break;
      await press(tester, 'D');
    }
    final last = focusedStopId()!;
    expect(last, startsWith('title-trailers'));
    final at = tester.getRect(findStop(last));

    // Every line can be read in one of the steps.
    // Of the companies a TV shows those that fit in one row.
    final unread = {'Company 0', 'Director', 'Budget', 'Revenue'};
    var steps = 0;
    for (; steps < 6 && unread.isNotEmpty; steps++) {
      await press(tester, 'D');
      await tester.pumpAndSettle();
      expect(focusedStopId(), last);
      unread.removeWhere((text) {
        // What is far from the window isn't built.
        final found = find.textContaining(text);
        if (found.evaluate().isEmpty) return false;
        final place = tester.getRect(found.first);
        return place.top >= 0 && place.bottom <= 540;
      });
    }
    expect(unread, isEmpty);
    expect(tester.getRect(findStop(last)).top, lessThan(0));

    for (var i = 0; i < steps; i++) {
      if (tester.getRect(findStop(last)).top >= 0) break;
      await press(tester, 'U');
      await tester.pumpAndSettle();
      expect(focusedStopId(), last);
    }
    expect(tester.getRect(findStop(last)).top, inInclusiveRange(0, at.top));
    await press(tester, 'U');
    await tester.pumpAndSettle();
    expect(focusedStopId(), isNot(last));
  });

  testWidgets('a series names its creator, and its details are a show\'s', (
    tester,
  ) async {
    final series = tmdbLoaded(kind: TmdbKind.tv, seasons: const [1]);
    final page = await openTitle(
      tester,
      LoadedTitle(
        series.item,
        series.origin,
        facts: TitleFacts(
          source: const TmdbSource(),
          status: 'Returning Series',
          releaseDate: DateTime.utc(2025, 9, 12),
          creators: const ['Ines Varga'],
          seasons: const [SeasonFacts(1, episodeCount: 3)],
        ),
      ),
      window: const Size(390, 2400),
    );
    await page.land();
    expect(find.text('Creator: Ines Varga'), findsOneWidget);
    expect(find.text(_l10n.showDetails), findsOneWidget);
    expect(find.text('Returning series'), findsOneWidget);
  });
}
