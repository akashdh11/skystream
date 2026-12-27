// Search's status line (plan 3I, Task 3I-7b, decision 8; SRCH-11): what it says
// and where it stands, before the chips: on their line where they keep room
// enough beside it, else on one of its own over them. Nothing moves as it
// changes, and only the end is spoken.
//
// The search screen shows a query that the case holds. Right to left is Arabic
// (1E Ruling 30), which has no words of its own for the line. The goldens skip
// off Linux (skipGoldens). Every provider and title is made up.
import 'dart:async' show unawaited;
import 'dart:math' as math;

import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart' show Bidi;
import 'package:nightfall/nightfall.dart' show NfContext, NfIcons;
import 'package:sky_test/sky_test.dart' show FormFactorPreset, skipGoldens;
import 'package:skystream/common/extensions/search_fan_out.dart';
import 'package:skystream/common/extensions/searchable_providers.dart';
import 'package:skystream/common/search/search_results.dart'
    show SearchResultsState;
import 'package:skystream/common/search/search_summary.dart';
import 'package:skystream/common/widgets/label_width.dart';
import 'package:skystream/features/search/presentation/search_chips.dart'
    show SearchChipsBand;
import 'package:skystream/features/search/presentation/search_section_view.dart'
    show searchSectionGapOf;
import 'package:skystream/features/search/presentation/search_status.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../support/app_golden.dart';
import '../../support/search_fakes.dart' show nuvioEntry;
import 'support/held_screen.dart';
import 'support/held_search.dart';

final Finder _status = find.byType(SearchStatusLine);
final Finder _band = find.byType(SearchChipsBand);

/// The words the status line shows.
Text _words(WidgetTester tester) => tester.widget<Text>(
  find.descendant(of: _status, matching: find.byType(Text)),
);

/// The check glyph in front of them.
Finder _check() =>
    find.descendant(of: _status, matching: find.byIcon(NfIcons.check));

/// The query with [providers] standing as [ended] says, in source order; those
/// past its end search.
SearchResultsState _stands(
  List<SearchableProvider> providers,
  List<SearchSectionStatus> ended,
) => heldQuery([
  for (final (at, entry) in providers.indexed)
    if (at >= ended.length)
      heldSection(entry, SearchSectionStatus.searching)
    else
      heldSection(
        entry,
        ended[at],
        hits: ended[at] == SearchSectionStatus.results ? 3 : 0,
      ),
]);

const _results = SearchSectionStatus.results;
const _none = SearchSectionStatus.none;
const _failed = SearchSectionStatus.failed;

/// [count] providers that each answered with titles.
List<SearchSectionStatus> _answered(int count) => List.filled(count, _results);

/// Every window that the plan names, and whether the status shares the chips'
/// line there at 100 % text.
const List<(FormFactorPreset, Size?, bool)> _windows = [
  (FormFactorPreset.phonePortrait, Size(320, 640), false),
  (FormFactorPreset.phonePortrait, null, false),
  (FormFactorPreset.phoneLandscape, Size(640, 360), true),
  (FormFactorPreset.phoneLandscape, null, true),
  (FormFactorPreset.tabletPortrait, null, true),
  (FormFactorPreset.tabletLandscape, Size(1024, 768), true),
  (FormFactorPreset.desktop, null, true),
  (FormFactorPreset.tv, null, false),
];

void main() {
  setUpAll(loadAppTestFonts);

  test('the words for one provider, two and eight, in English, Hindi and '
      'Kannada: at most one part after those that answered, the site checks '
      'before the failures', () {
    String said(
      String code,
      int providers,
      int answered, {
      int failed = 0,
      int atCheck = 0,
    }) => searchStatusOf(
      lookupAppLocalizations(Locale(code)),
      SearchSummary(
        providers: providers,
        answered: answered,
        failed: failed,
        atCheck: atCheck,
      ),
      TextDirection.ltr,
    );
    expect(
      [
        said('en', 1, 0),
        said('en', 1, 1),
        said('en', 1, 0, failed: 1),
        said('en', 2, 1),
        said('en', 2, 2),
        said('en', 8, 3),
        said('en', 8, 7, failed: 1),
        said('en', 8, 7, atCheck: 1),
        said('en', 8, 4, failed: 1, atCheck: 3),
        said('en', 8, 8),
      ],
      [
        '1 provider · 0 answered',
        '1 provider · answered',
        '1 provider · 0 answered · 1 failed',
        '2 providers · 1 answered',
        '2 providers · all answered',
        '8 providers · 3 answered',
        '8 providers · 7 answered · 1 failed',
        '8 providers · 7 answered · 1 site check',
        '8 providers · 4 answered · 3 site checks',
        '8 providers · all answered',
      ],
    );
    expect(
      [
        said('hi', 1, 1),
        said('hi', 2, 1, failed: 1),
        said('hi', 8, 7, atCheck: 1),
        said('hi', 8, 8),
      ],
      [
        '1 प्रदाता · जवाब दिया',
        '2 प्रदाता · 1 ने जवाब दिया · 1 विफल',
        '8 प्रदाता · 7 ने जवाब दिया · 1 साइट जाँच',
        '8 प्रदाता · सभी ने जवाब दिया',
      ],
    );
    expect(
      [
        said('kn', 1, 1),
        said('kn', 2, 1, failed: 1),
        said('kn', 8, 6, atCheck: 2),
        said('kn', 8, 8),
      ],
      [
        '1 ಪ್ರೊವೈಡರ್ · ಉತ್ತರಿಸಿದೆ',
        '2 ಪ್ರೊವೈಡರ್‌ಗಳು · 1 ಉತ್ತರಿಸಿದೆ · 1 ವಿಫಲ',
        '8 ಪ್ರೊವೈಡರ್‌ಗಳು · 6 ಉತ್ತರಿಸಿವೆ · 2 ಸೈಟ್ ಪರಿಶೀಲನೆಗಳು',
        '8 ಪ್ರೊವೈಡರ್‌ಗಳು · ಎಲ್ಲವೂ ಉತ್ತರಿಸಿವೆ',
      ],
    );
  });

  testWidgets('right to left each part keeps its figure before its word, and '
      'the parts run from the right', (tester) async {
    final providers = madeUpProviders(8);
    await pumpHeldSearch(
      tester,
      providers: providers,
      query: _stands(providers, _answered(3)),
      locale: const Locale('ar'),
    );
    final paragraph = tester.renderObject<RenderParagraph>(
      find.descendant(of: _status, matching: find.byType(RichText)),
    );
    final text = paragraph.text.toPlainText();
    double leftOf(String part) {
      final at = text.indexOf(part);
      return paragraph
          .getBoxesForSelection(
            TextSelection(baseOffset: at, extentOffset: at + part.length),
          )
          .first
          .left;
    }

    final ar = lookupAppLocalizations(const Locale('ar'));
    final words = <String>[];
    for (final (count, part) in [
      (8, ar.searchStatusProviders(8)),
      (3, ar.searchStatusAnswered(3)),
    ]) {
      expect(part, startsWith('$count '));
      final word = part.substring('$count '.length);
      words.add(word);
      // Before it as its letters are read: at its left in Latin ones.
      expect(
        leftOf('$count'),
        Bidi.hasAnyRtl(word)
            ? greaterThan(leftOf(word))
            : lessThan(leftOf(word)),
        reason: part,
      );
    }
    expect(leftOf(words.last), lessThan(leftOf('8')), reason: 'to the left');
    expect(leftOf('3'), lessThan(leftOf('8')), reason: 'to the left');
  });

  testWidgets('it stands before the chips, on their line where they keep 240 '
      'dp beside it, else on its own over them; the page starts no lower than '
      'it did', (tester) async {
    final providers = madeUpProviders(8);
    for (final (preset, size, shares) in _windows) {
      for (final code in ['en', 'ar']) {
        for (final scale in [1.0, 2.0]) {
          final why = '${preset.name}, $size, $code, $scale×';
          await pumpHeldSearch(
            tester,
            providers: providers,
            query: _stands(providers, [_results]),
            preset: preset,
            size: size,
            locale: Locale(code),
            textScale: scale,
          );
          final list = tester.getRect(heldList);
          final status = tester.getRect(_status);
          final band = tester.getRect(_band);
          final chip = tester.getRect(heldChip(providers.first));
          final tokens = tester.element(_status).nf;
          final gutter = tokens.spacing.gutter;
          final rtl = code == 'ar';
          double start(Rect rect) =>
              rtl ? list.right - rect.right : rect.left - list.left;
          double end(Rect rect) =>
              rtl ? list.right - rect.left : rect.right - list.left;

          final shared = band.overlaps(status) || status.top >= band.top;
          if (scale == 1) expect(shared, shares, reason: why);
          expect(
            start(status) - start(chip),
            shared ? lessThan(0) : closeTo(0, 0.01),
            reason: why,
          );
          // The first section's heading, under the room that is its rail's own.
          final heading =
              tester.getRect(heldSectionOf(providers.first)).top +
              searchSectionGapOf(tester.element(_status));
          if (shared) {
            expect(
              status.center.dy,
              closeTo(band.center.dy, 0.51),
              reason: why,
            );
            expect(
              start(chip) - end(status),
              closeTo(tokens.spacing.s12, 0.01),
              reason: why,
            );
            expect(
              list.width - gutter - start(chip),
              greaterThanOrEqualTo(240),
              reason: '$why: the room the chips keep',
            );
            expect(heading - band.bottom, tokens.spacing.s16, reason: why);
          } else {
            expect(status.bottom + tokens.spacing.s4, band.top, reason: why);
            expect(heading - band.bottom, tokens.spacing.s16, reason: why);
          }
          expect(tester.takeException(), isNull, reason: why);
        }
      }
    }
  });

  testWidgets('in large text it says all of it on an upright phone, on as many '
      'lines as the longest it can say, and nothing moves (plan 7C)', (
    tester,
  ) async {
    final providers = madeUpProviders(8);
    for (final size in const [Size(320, 640), Size(390, 844)]) {
      for (final code in ['en', 'hi', 'kn', 'ar']) {
        for (final scale in [1.0, 1.5, 2.0]) {
          final places = <Rect>{};
          final cut = <String>[];
          for (final ended in [
            <SearchSectionStatus>[],
            [_results, _results, _results],
            [..._answered(7), _failed],
            _answered(8),
          ]) {
            await pumpHeldSearch(
              tester,
              providers: providers,
              query: _stands(providers, ended),
              size: size,
              locale: Locale(code),
              textScale: scale,
            );
            places.add(tester.getRect(_band));
            final words = find.descendant(
              of: _status,
              matching: find.byType(RichText),
            );
            for (final paragraph in tester.renderObjectList<RenderParagraph>(
              words,
            )) {
              if (paragraph.didExceedMaxLines) cut.add(_words(tester).data!);
              // What it needs, not the box it got. The fonts here make no line
              // higher, as Hindi and Kannada do on a device: that was measured
              // once with Android's own.
              if (scale > 1) {
                expect(
                  paragraph.getMaxIntrinsicHeight(paragraph.size.width),
                  lessThanOrEqualTo(tester.getSize(_status).height),
                  reason: '${size.width}, $code, $scale×',
                );
              }
            }
          }
          final why = '${size.width}, $code, $scale×';
          expect(places, hasLength(1), reason: why);
          if (scale > 1) expect(cut, isEmpty, reason: why);
        }
      }
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('in large text it has the lines that what it can say fills, and '
      'none to spare (plan 7C)', (tester) async {
    const providers = 12;
    for (final size in const [Size(320, 640), Size(390, 844)]) {
      for (final code in ['en', 'hi', 'kn', 'ar']) {
        for (final scale in [1.5, 2.0]) {
          await pumpHeldSearch(
            tester,
            providers: madeUpProviders(providers),
            query: _stands(madeUpProviders(providers), []),
            size: size,
            locale: Locale(code),
            textScale: scale,
          );
          final context = tester.element(_status);
          final shown = tester.widget<Text>(
            find.descendant(of: _status, matching: find.byType(Text)),
          );
          final glyph = shown.style!.fontSize! * scale + 4;
          var most = 0;
          for (var answered = 0; answered <= providers; answered++) {
            final left = providers - answered;
            for (var failed = 0; failed <= left; failed++) {
              for (final atCheck in {0, left - failed}) {
                final summary = SearchSummary(
                  providers: providers,
                  answered: answered,
                  failed: failed,
                  atCheck: atCheck,
                );
                final painter =
                    TextPainter(
                      text: TextSpan(
                        text: searchStatusOf(
                          AppLocalizations.of(context)!,
                          summary,
                          Directionality.of(context),
                        ),
                        style: DefaultTextStyle.of(context).style
                            .merge(shown.style),
                      ),
                      textDirection: Directionality.of(context),
                      textScaler: TextScaler.linear(scale),
                      locale: Locale(code),
                    )..layout(
                      maxWidth: size.width - 40 - (summary.ended ? glyph : 0),
                    );
                most = math.max(most, painter.computeLineMetrics().length);
                painter.dispose();
              }
            }
          }
          expect(
            tester.widget<SearchStatusLine>(_status).lines,
            most,
            reason: '${size.width}, $code, $scale×',
          );
        }
      }
    }
  });

  testWidgets(
    'on the chips\' line it is as wide as the widest that it can say, '
    'in every language: whole at every count, and no wider',
    (tester) async {
      for (final code in ['en', 'hi', 'kn', 'ar']) {
        for (final scale in [1.0, 1.3]) {
          await pumpHeldSearch(
            tester,
            providers: madeUpProviders(1),
            query: _stands(madeUpProviders(1), const []),
            preset: FormFactorPreset.desktop,
            locale: Locale(code),
            textScale: scale,
          );
          final context = tester.element(_status);
          final l10n = AppLocalizations.of(context)!;
          final style = _words(tester).style!;
          final glyph =
              MediaQuery.textScalerOf(context)
                  .scale(context.nf.typography.caption.fontSize!) +
              context.nf.spacing.s4;
          for (final providers in [1, 2, 8, 12]) {
            final why = '$code, $scale×, $providers';
            final beside = SearchHeadLayout.of(
              context,
              providers: providers,
              width: 1440,
            ).beside!;
            var widest = 0.0;
            for (var answered = 0; answered <= providers; answered++) {
              for (var other = 0; other <= providers - answered; other++) {
                for (final checks in [true, false]) {
                  final width = labelWidthOf(
                    context,
                    searchStatusOf(
                      l10n,
                      SearchSummary(
                        providers: providers,
                        answered: answered,
                        failed: checks ? 0 : other,
                        atCheck: checks ? other : 0,
                      ),
                      Directionality.of(context),
                    ),
                    style,
                  );
                  if (width > widest) widest = width;
                }
              }
            }
            expect(beside, greaterThanOrEqualTo(widest + glyph), reason: why);
            // Of 10 to 19, no two counts have two figures at once: the place is
            // a figure wider than they need.
            final figure = providers == 12
                ? labelWidthOf(context, '00', style) -
                      labelWidthOf(context, '0', style)
                : 0;
            expect(beside - widest - glyph, lessThan(3 + figure), reason: why);
          }
        }
      }
    },
  );

  testWidgets('through a whole search neither the status, the first chip nor '
      'the sections move, and on the shared line its words are never cut', (
    tester,
  ) async {
    final providers = madeUpProviders(12);
    const ends = [
      _results,
      _failed,
      _results,
      _none,
      _results,
      _failed,
      _results,
      _results,
      _none,
      _results,
      _results,
      _results,
    ];
    for (final (preset, size, shares) in _windows) {
      final why = '${preset.name}, $size';
      await pumpHeldSearch(
        tester,
        providers: providers,
        query: _stands(providers, const []),
        preset: preset,
        size: size,
      );
      (Rect, Offset, double) places() => (
        tester.getRect(_status),
        tester.getRect(heldChip(providers.first)).topLeft,
        tester.getRect(heldSectionOf(providers.first)).top,
      );
      final before = places();
      for (var ended = 1; ended <= ends.length; ended++) {
        await holdSearch(tester, _stands(providers, ends.sublist(0, ended)));
        expect(places(), before, reason: '$why: $ended ended');
        expect(
          _check(),
          ended == ends.length ? findsOneWidget : findsNothing,
          reason: '$why: $ended ended',
        );
        if (shares) {
          expect(
            tester
                .renderObject<RenderParagraph>(
                  find.descendant(
                    of: find.descendant(
                      of: _status,
                      matching: find.byType(Text),
                    ),
                    matching: find.byType(RichText),
                  ),
                )
                .didExceedMaxLines,
            isFalse,
            reason: '$why: ${_words(tester).data}',
          );
        }
      }
      expect(_words(tester).data, '12 providers · 10 answered · 2 failed');
    }
  });

  testWidgets('chips scrolled back are cut at its edge, the first one at rest '
      'whole with the room of its ring', (tester) async {
    for (final code in ['en', 'ar']) {
      final providers = madeUpProviders(20);
      await pumpHeldSearch(
        tester,
        providers: providers,
        query: _stands(providers, [_results]),
        preset: FormFactorPreset.desktop,
        locale: Locale(code),
      );
      final clip = find
          .ancestor(of: _band, matching: find.byType(ClipRect))
          .first;
      final clipped = tester.getRect(clip);
      final cut = tester
          .widget<ClipRect>(clip)
          .clipper!
          .getClip(clipped.size)
          .shift(clipped.topLeft);
      final sizes = tester.element(_band).nf.sizes;
      final ring = sizes.ringGap + sizes.ringWidth;
      final chip = tester.getRect(heldChip(providers.first)).inflate(ring);
      final status = tester.getRect(_status);
      expect(cut.top, lessThan(chip.top));
      expect(cut.bottom, greaterThan(chip.bottom));
      if (code == 'ar') {
        expect(cut.right, closeTo(chip.right, 0.01));
        expect(cut.right, lessThanOrEqualTo(status.left));
      } else {
        expect(cut.left, closeTo(chip.left, 0.01));
        expect(cut.left, greaterThanOrEqualTo(status.right));
      }
    }
  });

  testWidgets('its end alone is spoken, once and wherever the list stands: not '
      'a change on the way or after it, nor an end it was made with, and again '
      'after a Retry has ended', (tester) async {
    final semantics = tester.ensureSemantics();
    try {
      final providers = madeUpProviders(6);
      Future<void> pump(int ended) => pumpHeldSearch(
        tester,
        providers: providers,
        query: _stands(providers, _answered(ended)),
      );
      Future<void> stand(List<SearchSectionStatus> ends) =>
          holdSearch(tester, _stands(providers, ends));
      List<String> said() => [
        for (final one in tester.takeAnnouncements()) one.message,
      ];

      await pump(0);
      await stand(_answered(3));
      await stand(_answered(5));
      expect(said(), isEmpty);
      expect(
        tester.getSemantics(_status),
        isSemantics(label: '6 providers · 5 answered', isLiveRegion: false),
      );
      await stand([..._answered(5), _failed]);
      expect(said(), ['6 providers · 5 answered · 1 failed']);
      expect(
        tester.getSemantics(_status),
        isSemantics(
          label: '6 providers · 5 answered · 1 failed',
          isLiveRegion: false,
        ),
      );

      // Its Retry, which ends with the list scrolled away from the line.
      await stand(_answered(5));
      heldPosition(tester).jumpTo(heldPosition(tester).maxScrollExtent);
      await tester.pumpAndSettle();
      expect(_status, findsNothing);
      expect(said(), isEmpty);
      await stand(_answered(6));
      expect(said(), ['6 providers · all answered']);

      // The line comes back, and a page goes over it and away: nothing more.
      heldPosition(tester).jumpTo(0);
      await tester.pumpAndSettle();
      expect(_status, findsOneWidget);
      final navigator = Navigator.of(tester.element(_status));
      unawaited(
        navigator.push(
          PageRouteBuilder<void>(
            pageBuilder: (_, _, _) =>
                const ColoredBox(color: Color(0xFF000000)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      navigator.pop();
      await tester.pumpAndSettle();
      expect(said(), isEmpty);

      // A change after the end is no end.
      await stand([..._answered(5), _failed]);
      expect(said(), isEmpty);

      // Shown again over a search that has ended.
      await pump(6);
      expect(said(), isEmpty);

      // The end is the first change it hears of.
      await pump(0);
      await stand(_answered(6));
      expect(said(), ['6 providers · all answered']);
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('larger text while it shows measures its place again', (
    tester,
  ) async {
    final providers = madeUpProviders(12);
    Future<void> pump(double scale) => pumpHeldSearch(
      tester,
      providers: providers,
      query: _stands(providers, _answered(12)),
      preset: FormFactorPreset.desktop,
      textScale: scale,
    );
    (Rect, Rect) places() => (tester.getRect(_status), tester.getRect(_band));
    await pump(1.3);
    final large = places();
    await pump(1);
    expect(places(), isNot(large));
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    await tester.pumpAndSettle();
    expect(places(), large);
  });

  testWidgets('at rest it draws no frame, as it searches or has ended', (
    tester,
  ) async {
    final providers = madeUpProviders(3);
    for (final ends in [
      [_results],
      [_results, _failed, _none],
    ]) {
      await pumpHeldSearch(
        tester,
        providers: providers,
        query: _stands(providers, ends),
        preset: FormFactorPreset.desktop,
      );
      await tester.pump(const Duration(seconds: 1));
      expect(tester.binding.hasScheduledFrame, isFalse, reason: '$ends');
    }
  });

  // -- Goldens -------------------------------------------------------------------

  for (final preset in [
    FormFactorPreset.phonePortrait,
    FormFactorPreset.phoneLandscape,
    FormFactorPreset.tabletPortrait,
    FormFactorPreset.desktop,
    FormFactorPreset.tv,
  ]) {
    for (final (name, ends) in const [
      ('searching', [_results, _none]),
      ('answered', [_results, _none, _results, _results, _results, _results]),
      ('failed', [_results, _none, _results, _failed, _results, _results]),
    ]) {
      testWidgets('golden: the status and the chips, $name, ${preset.name}', (
        tester,
      ) async {
        final providers = [...madeUpProviders(5), nuvioEntry];
        await pumpHeldSearch(
          tester,
          providers: providers,
          query: _stands(providers, ends),
          preset: preset,
        );
        await expectLater(
          find.byType(WidgetsApp),
          matchesGoldenFile('goldens/search_status_${name}_${preset.name}.png'),
        );
      }, skip: skipGoldens);
    }
  }
}
