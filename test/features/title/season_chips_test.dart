// The chips of a series' seasons (plan 4C, Task 4C-3): what each says, by who
// named it, and a row of sixty of them.
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfChip;
import 'package:sky_core/sky_core.dart' show SeasonName;
import 'package:sky_test/sky_test.dart';
import 'package:skystream/common/extensions/title_facts.dart' show SeasonFacts;
import 'package:skystream/features/title/presentation/season_chips.dart';
import 'package:skystream/features/title/presentation/title_words.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../support/app_golden.dart';

final _en = lookupAppLocalizations(const Locale('en'));
final _hi = lookupAppLocalizations(const Locale('hi'));

/// The row alone, which a test may show another season in.
class _Row extends StatefulWidget {
  const _Row({required this.seasons, required this.season, this.width});

  final Map<int, String> seasons;
  final int season;

  /// How wide the row is, or null for as wide as the window.
  final double? width;

  @override
  State<_Row> createState() => _RowState();
}

class _RowState extends State<_Row> {
  late int season = widget.season;

  void show(int other) => setState(() => season = other);

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: SizedBox(
      width: widget.width,
      child: SeasonChips(
        seasons: widget.seasons,
        season: season,
        onSelect: show,
      ),
    ),
  );
}

Future<_RowState> _pump(
  WidgetTester tester,
  Map<int, String> seasons,
  int season, {
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  Locale? locale,
  double? width,
}) async {
  await pumpAppScreen(
    tester,
    _Row(seasons: seasons, season: season, width: width),
    preset: preset,
    locale: locale,
  );
  return tester.state<_RowState>(find.byType(_Row));
}

Map<int, String> _numbered(int count) =>
    seasonTextsOf([for (var n = 1; n <= count; n++) n], _en);

void main() {
  setUpAll(loadAppTestFonts);

  group('a chip says', () {
    test('the number of a season without a name, and Specials for 0', () {
      expect(seasonTextsOf([1, 2, 0], _en), {
        1: 'Season 1',
        2: 'Season 2',
        0: 'Specials',
      });
      expect(seasonTextsOf([2], _hi), {2: _hi.seasonWithNumber(2)});
    });

    test("a provider's own name as v2 did, and by its own count", () {
      const sent = [
        SeasonName(season: 1, name: 'Floodline', displaySeason: 1),
        SeasonName(season: 2, name: ' Arc of the Ridge '),
        SeasonName(season: 3, displaySeason: 1),
        SeasonName(season: 4, name: 'Season 4', displaySeason: 4),
        SeasonName(season: 5, name: '  ', displaySeason: 2),
      ];
      expect(seasonTextsOf([1, 2, 3, 4, 5, 6], _en, sent: sent), {
        1: 'Season 1: Floodline',
        2: 'Arc of the Ridge',
        3: 'Season 1',
        4: 'Season 4',
        5: 'Season 2',
        6: 'Season 6',
      });
    });

    test("TMDB's name with its number, unless it has that already", () {
      const facts = [
        SeasonFacts(0, name: 'Specials'),
        SeasonFacts(1, name: 'Season 1'),
        SeasonFacts(2, name: 'Floodline'),
        SeasonFacts(3, name: 'सीज़न 3'),
        SeasonFacts(4, name: 'Part 14'),
      ];
      expect(seasonTextsOf([1, 2, 3, 4, 0], _hi, facts: facts), {
        1: _hi.seasonWithNumber(1),
        2: _hi.seasonNumberAndName(2, 'Floodline'),
        3: 'सीज़न 3',
        4: _hi.seasonNumberAndName(4, 'Part 14'),
        0: _hi.seasonSpecials,
      });
      expect(
        seasonTextsOf(
          [2],
          _en,
          sent: const [SeasonName(season: 2, name: 'Own', displaySeason: 2)],
          facts: facts,
        ),
        {2: 'Season 2: Own'},
        reason: "the provider's comes first",
      );
    });
  });

  for (final locale in [null, const Locale('ar')]) {
    testWidgets('sixty seasons: the chosen one is in view in the first frame, '
        'and only those near it are built: ${locale ?? 'en'}', (tester) async {
      for (final season in [1, 2, 30, 57, 60]) {
        final row = await _pump(tester, _numbered(60), season, locale: locale);
        for (var frame = 0; frame < 3; frame++) {
          await tester.pump();
        }
        final chip = tester.getRect(findStop(seasonStop(season)));
        expect(chip.left, greaterThanOrEqualTo(20 - .1), reason: '$season');
        expect(chip.right, lessThanOrEqualTo(370 + .1), reason: '$season');
        expect(find.byType(NfChip).evaluate().length, lessThan(14));
        expect(tester.hasRunningAnimations, isFalse, reason: 'nothing glides');
        // Another one, chosen from elsewhere, comes into view too.
        row.show(season == 60 ? 1 : 60);
        await tester.pumpAndSettle();
        final other = tester.getRect(findStop(seasonStop(row.season)));
        expect(other.left, greaterThanOrEqualTo(20 - .1), reason: '$season');
        expect(other.right, lessThanOrEqualTo(370 + .1), reason: '$season');
      }
    });
  }

  testWidgets('in one half of a wide window the chosen one is in view from the '
      'first frame', (tester) async {
    for (final season in [9, 14]) {
      await _pump(
        tester,
        _numbered(14),
        season,
        preset: FormFactorPreset.desktop,
        width: 560,
      );
      final row = tester.getRect(find.byType(SeasonChips));
      final chip = tester.getRect(findStop(seasonStop(season)));
      expect(chip.left, greaterThanOrEqualTo(row.left), reason: '$season');
      expect(chip.right, lessThanOrEqualTo(row.right), reason: '$season');
    }
  });

  testWidgets('a few seasons stand at the start, whichever is chosen', (
    tester,
  ) async {
    await _pump(tester, _numbered(3), 3);
    await tester.pump();
    expect(tester.getRect(findStop(seasonStop(1))).left, 20);
  });

  testWidgets('a name longer than the row is cut at its end', (tester) async {
    await _pump(tester, {1: 'Season 1', 2: 'The long way down ' * 6}, 2);
    await tester.pumpAndSettle();
    final chip = tester.getRect(findStop(seasonStop(2)));
    expect(chip.width, 350);
    expect(chip.left, closeTo(20, .1));
    final label = tester.renderObject<RenderParagraph>(
      find
          .descendant(
            of: findStop(seasonStop(2)),
            matching: find.byType(RichText),
          )
          .last,
    );
    expect(label.didExceedMaxLines, isTrue);
  });

  testWidgets('the arrow keys walk along the chips, and a press chooses', (
    tester,
  ) async {
    final row = await _pump(
      tester,
      _numbered(60),
      2,
      preset: FormFactorPreset.desktop,
    );
    await tabTo(tester, seasonStop(1));
    await press(tester, 'R R R');
    expectFocus(seasonStop(4));
    expect(row.season, 2);
    await press(tester, 'O');
    expect(row.season, 4);
    expectFocus(seasonStop(4));
  });
}
