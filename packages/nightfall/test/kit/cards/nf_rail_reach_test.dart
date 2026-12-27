import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart';
import 'package:nightfall/src/tokens/nf_type.dart' show scaledLineHeight;
import 'package:sky_test/sky_test.dart';

import '../../support/kit_harness.dart';

// Plan 3I, decision 17 (Task 3I-10b): a rail owns the gap above it, and the
// 48 dp in which its header's end can be tapped lie partly in that gap. So a
// row stands as far under the one before it as it is drawn, and a tap never
// goes to another row.

/// The four devices, one form each.
const List<FormFactorPreset> _devices = [
  FormFactorPreset.phonePortrait,
  FormFactorPreset.tabletPortrait,
  FormFactorPreset.desktop,
  FormFactorPreset.tv,
];

const String _title = 'Trending';

/// Row [row]'s first card's art.
ValueKey<String> _art(int row) => ValueKey<String>('art.$row');

/// What stands for an end of [kind] in the header: the arrow behind the title of
/// a row with a page, or the button's words.
Finder _endOf(NfRailEndKind kind) => kind == NfRailEndKind.page
    ? find.byKey(const ValueKey<String>('nf.arrow'))
    : find.text(_labelOf(kind)!);

/// The words of an end of [kind]; null for none.
String? _labelOf(NfRailEndKind kind) => switch (kind) {
  NfRailEndKind.none => null,
  NfRailEndKind.page => 'View all',
  NfRailEndKind.action => 'Clear all',
};

/// A rail of [art] under [gap] of its own. What is tapped in it goes to
/// [hits]: `end 0` for row 0's end, `card 0` for any of its cards.
NfRail _rail({
  int row = 0,
  NfRailArt art = NfRailArt.poster,
  NfRailEndKind end = NfRailEndKind.page,
  double gap = 0,
  List<String>? hits,
}) => NfRail(
  id: 'row.$row',
  title: _title,
  itemCount: 12,
  art: art,
  gap: gap,
  end: switch (_labelOf(end)) {
    null => null,
    final label => NfRailEnd(
      label: label,
      onPressed: () => hits?.add('end $row'),
      isPage: end == NfRailEndKind.page,
    ),
  },
  itemBuilder: (_, i) {
    final artwork = ColoredBox(
      key: i == 0 ? _art(row) : null,
      color: const Color(0xFF223344),
    );
    void tapped() => hits?.add('card $row');
    return art == NfRailArt.poster
        ? NfPosterCard(
            artwork: artwork,
            title: 'Card $i',
            subtitle: '2024',
            onTap: tapped,
            stopId: 'row.$row.$i',
            order: i,
          )
        : NfWideCard(
            artwork: artwork,
            title: 'Card $i',
            subtitle: '2024',
            onTap: tapped,
            stopId: 'row.$row.$i',
            order: i,
            size: art == NfRailArt.wide
                ? NfWideCardSize.landscape
                : NfWideCardSize.continueWatching,
          );
  },
);

/// [rows] under each other from the page's top, each as high as it lays itself
/// out, and on below the page's end.
Widget _page(List<Widget> rows) => OverflowBox(
  alignment: AlignmentDirectional.topStart,
  minWidth: 0,
  minHeight: 0,
  maxHeight: double.infinity,
  child: Column(mainAxisSize: MainAxisSize.min, children: rows),
);

/// What a tap goes to at each whole dp down the page at [x], from [from] to
/// [to]: the first and the last dp of each run of the same answer. A dp where
/// nothing is hit has no answer.
Future<List<(String, double, double)>> _downThePage(
  WidgetTester tester,
  List<String> hits, {
  required double x,
  required double from,
  required double to,
}) async {
  final runs = <(String, double, double)>[];
  for (var y = from; y <= to; y++) {
    hits.clear();
    await tester.tapAt(Offset(x, y));
    await tester.pump();
    expect(hits.length, lessThan(2), reason: 'one tap at $y');
    if (hits.isEmpty) continue;
    if (runs case [..., (final what, final start, final end)]
        when what == hits.single && end == y - 1) {
      runs.last = (what, start, y);
    } else {
      runs.add((hits.single, y, y));
    }
  }
  return runs;
}

void main() {
  testWidgets('its height is what it draws, with its own gap above it and '
      'without, on every device', (tester) async {
    for (final preset in _devices) {
      for (final scale in [1.0, 1.3, 2.0]) {
        for (final art in NfRailArt.values) {
          for (final end in NfRailEndKind.values) {
            for (final gapped in [false, true]) {
              final why =
                  '${preset.name} ×$scale ${art.name} ${end.name} '
                  '${gapped ? 'under its gap' : 'no gap'}';
              late double gap;
              await pumpKit(
                tester,
                Builder(
                  builder: (context) {
                    gap = gapped ? context.nf.spacing.rowGap : 0;
                    return _page([_rail(art: art, end: end, gap: gap)]);
                  },
                ),
                preset: preset,
                textScale: scale,
              );
              expect(tester.takeException(), isNull, reason: why);
              final context = tester.element(find.byType(NfRail));
              final bare = NfRail.heightOf(context, art: art, end: end);
              final height = NfRail.heightOf(
                context,
                art: art,
                end: end,
                gap: gap,
              );
              expect(
                [tester.getSize(find.byType(NfRail)).height, height],
                [gap + bare, gap + bare],
                reason: why,
              );
            }
          }
        }
      }
    }
  });

  testWidgets('its header lies right under the gap, as high as it is drawn, '
      "and the art the board's gap under it", (tester) async {
    for (final (preset, header, under) in [
      // A heading that opens its page; a title's line on a TV.
      (FormFactorPreset.phonePortrait, 28.0, 14.0),
      (FormFactorPreset.tabletPortrait, 32.0, 14.0),
      (FormFactorPreset.desktop, 32.0, 14.0),
      (FormFactorPreset.tv, null, 12.0),
    ]) {
      for (final gapped in [false, true]) {
        final why = '${preset.name}, ${gapped ? 'its gap' : 'no gap'}';
        late double gap;
        await pumpKit(
          tester,
          Builder(
            builder: (context) {
              gap = gapped ? context.nf.spacing.rowGap : 0;
              return _page([_rail(gap: gap)]);
            },
          ),
          preset: preset,
        );
        final tokens = tester.element(find.byType(NfRail)).nf;
        final high = header ?? tester.getSize(find.text(_title)).height;
        expect(tokens.spacing.headerToCards, under, reason: why);
        expect(
          [
            tester.getCenter(find.text(_title)).dy,
            tester.getTopLeft(find.byKey(_art(0))).dy,
          ],
          [moreOrLessEquals(gap + high / 2, epsilon: .5), gap + high + under],
          reason: why,
        );
      }
    }
  });

  testWidgets('48 dp round its end are the end, or all of a heading that large '
      'text makes higher, and the rows above and below keep their own', (
    tester,
  ) async {
    for (final (preset, ends) in [
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.tabletPortrait,
      ])
        (preset, [NfRailEndKind.page, NfRailEndKind.action]),
      // A desktop's button is as high as it is drawn; its headings are not.
      (FormFactorPreset.desktop, [NfRailEndKind.page]),
    ]) {
      for (final scale in [1.0, 2.0]) {
        for (final direction in TextDirection.values) {
          for (final end in ends) {
            final why = '${preset.name} ×$scale ${direction.name} ${end.name}';
            final hits = <String>[];
            await pumpKit(
              tester,
              Builder(
                builder: (context) => _page([
                  for (final row in [0, 1])
                    _rail(
                      row: row,
                      end: end,
                      gap: context.nf.spacing.rowGap,
                      hits: hits,
                    ),
                ]),
              ),
              preset: preset,
              direction: direction,
              textScale: scale,
            );
            final label = tester.getCenter(_endOf(end).last);
            // Where a card of each row is under the end, down to its last
            // line and up to its art's first.
            final rails = find.byType(NfRail);
            final split = tester.getTopLeft(rails.last).dy;
            final captions = tester
                .getRect(
                  find
                      .descendant(of: rails.first, matching: find.text('2024'))
                      .first,
                )
                .bottom;
            final first = tester.getRect(find.byKey(_art(1)));
            final art = first.top;
            final runs = await _downThePage(
              tester,
              hits,
              // A long heading's middle may lie between two cards.
              x: end == NfRailEndKind.action
                  ? label.dx
                  : direction == TextDirection.ltr
                  ? math.min(label.dx, first.center.dx)
                  : math.max(label.dx, first.center.dx),
              from: (captions - 20).floorToDouble() + .5,
              to: art.floorToDouble() + 10.5,
            );
            expect(
              [for (final (what, _, _) in runs) what],
              ['card 0', 'end 1', 'card 1'],
              reason: why,
            );
            final [above, own, below] = runs;
            expect(
              above.$3,
              inInclusiveRange(captions - 1, split),
              reason: why,
            );
            final context = tester.element(rails.first);
            final half = end == NfRailEndKind.page
                ? math.max(
                    24.0,
                    scaledLineHeight(
                          MediaQuery.textScalerOf(context),
                          context.nf.typography.titleM,
                        ) /
                        2,
                  )
                : 24.0;
            expect(
              [label.dy - own.$2, own.$3 - label.dy],
              everyElement(inInclusiveRange(half - 1, half)),
              reason: '$why: $half dp each way',
            );
            expect(below.$2, inInclusiveRange(art - 5, art + 1), reason: why);
          }
        }
      }
    }
  });

  testWidgets('with no gap, or a smaller one, the target ends at the rail\'s '
      'own top and reaches as far down', (tester) async {
    for (final (preset, drawn) in [
      (FormFactorPreset.phonePortrait, 28.0),
      (FormFactorPreset.tabletPortrait, 32.0),
      (FormFactorPreset.desktop, 32.0),
    ]) {
      for (final gap in [0.0, 4.0, 200.0]) {
        final why = '${preset.name}, $gap';
        final hits = <String>[];
        await pumpKit(
          tester,
          _page([const SizedBox(height: 60), _rail(gap: gap, hits: hits)]),
          preset: preset,
        );
        final label = tester.getCenter(_endOf(NfRailEndKind.page));
        final runs = await _downThePage(
          tester,
          hits,
          x: label.dx,
          from: 20.5,
          to: label.dy.floorToDouble() + 28.5,
        );
        final (_, first, last) = runs.firstWhere((run) => run.$1 == 'end 0');
        expect(
          last - first + 1,
          gap == 200 ? 48 : drawn + 2 * gap,
          reason: why,
        );
        expect(first, greaterThanOrEqualTo(60), reason: why);
        expect(
          label.dy - first,
          moreOrLessEquals(last - label.dy, epsilon: 1),
          reason: why,
        );
      }
    }
  });

  testWidgets('how far it reaches: 10 dp on a phone, 8 on a tablet and a '
      'desktop, 8 for a button, nothing on a TV, nor for a desktop\'s button', (
    tester,
  ) async {
    for (final (preset, reach) in [
      (FormFactorPreset.phonePortrait, 10.0),
      (FormFactorPreset.phoneLandscape, 10.0),
      (FormFactorPreset.tabletPortrait, 8.0),
      (FormFactorPreset.desktop, 8.0),
      (FormFactorPreset.tv, 0.0),
    ]) {
      await pumpKit(tester, _page([_rail()]), preset: preset);
      final context = tester.element(find.byType(NfRail));
      double of(NfRailEndKind end, double gap) =>
          NfRail.reachOf(context, end: end, gap: gap);
      final gap = context.nf.spacing.rowGap;
      expect(
        [
          of(NfRailEndKind.page, gap),
          of(NfRailEndKind.page, 4),
          of(NfRailEndKind.page, 0),
          of(NfRailEndKind.none, gap),
          of(NfRailEndKind.action, gap),
        ],
        [
          reach,
          reach == 0 ? 0 : 4,
          0,
          0,
          preset == FormFactorPreset.desktop || reach == 0 ? 0 : 8,
        ],
        reason: preset.name,
      );
    }
    await pumpKit(tester, _page([_rail()]), textScale: 3);
    final context = tester.element(find.byType(NfRail));
    final height = NfRail.heightOf(
      context,
      art: NfRailArt.poster,
      end: NfRailEndKind.page,
    );
    expect(tester.getSize(find.byType(NfRail)).height, height);
    expect(tester.takeException(), isNull);
  });
}
