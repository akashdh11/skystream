import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';

import '../../support/kit_harness.dart';
import '../../support/probes.dart';

const _long = 'Season 12: The Extraordinarily Long Voyage of the Glass Harbor';

NfSeasonTile _tile({
  String name = 'Season 2',
  String? count = '12 Episodes',
  bool selected = false,
  VoidCallback? onTap,
}) => NfSeasonTile(
  name: name,
  count: count,
  posterUrl: null,
  selected: selected,
  onTap: onTap ?? () {},
  stopId: 'tile',
);

Widget _placed(Widget tile) => Align(
  alignment: AlignmentDirectional.topStart,
  child: Padding(padding: const EdgeInsets.all(20), child: tile),
);

final _found = find.byType(NfSeasonTile);
final _poster = find.byKey(const ValueKey('nf.art'));
final _check = find.byKey(const ValueKey('nf.check'));

void main() {
  testWidgets('it has the board’s sizes', (tester) async {
    for (final (preset, poster) in const [
      (FormFactorPreset.phonePortrait, Size(96, 144)),
      (FormFactorPreset.tabletPortrait, Size(112, 168)),
      (FormFactorPreset.desktop, Size(112, 168)),
      (FormFactorPreset.tv, Size(96, 144)),
    ]) {
      await pumpKit(tester, _placed(_tile(selected: true)), preset: preset);
      expect(tester.getSize(_poster), poster, reason: preset.name);
      expect(tester.getSize(_found).width, poster.width, reason: preset.name);
    }
    await pumpKit(tester, _placed(_tile(selected: true)));
    expect(tester.getSize(_check), const Size(22, 22));
  });

  testWidgets('its height is the same whatever it says, and holds all of its '
      'lines at every text size', (tester) async {
    for (final preset in const [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.tabletPortrait,
      FormFactorPreset.tv,
    ]) {
      for (final scale in const [1.0, 1.3, 2.0]) {
        for (final (name, count) in const [
          ('Season 2', '12 Episodes'),
          (_long, '1,200 Episodes'),
          ('Specials', null),
        ]) {
          final reason = '$name, ${preset.name} at $scale';
          await pumpKit(
            tester,
            _placed(_tile(name: name, count: count)),
            preset: preset,
            textScale: scale,
          );
          expect(tester.takeException(), isNull, reason: reason);
          final tile = tester.getRect(_found);
          final context = tester.element(_found);
          expect(tile.height, NfSeasonTile.heightOf(context), reason: reason);
          expect(tile.width, NfSeasonTile.widthOf(context), reason: reason);
          for (final text in [name, ?count]) {
            final line = tester.getRect(find.text(text));
            expect(line.bottom, lessThanOrEqualTo(tile.bottom + .5));
            if (text == _long) continue;
            expect(
              tester
                  .renderObject<RenderParagraph>(find.text(text))
                  .didExceedMaxLines,
              isFalse,
              reason: '$text, $reason',
            );
          }
        }
      }
    }
  });

  testWidgets(
    'the open one alone has a check, on the end corner of its poster, '
    'on either side',
    (tester) async {
      await pumpKit(tester, _placed(_tile()));
      expect(_check, findsNothing);
      for (final direction in TextDirection.values) {
        await pumpKit(
          tester,
          _placed(_tile(selected: true)),
          direction: direction,
        );
        final poster = tester.getRect(_poster), check = tester.getRect(_check);
        expect(check.top, lessThan(poster.center.dy));
        expect(
          check.center.dx > poster.center.dx,
          direction == TextDirection.ltr,
        );
      }
    },
  );

  testWidgets(
    'a screen reader hears one button, by its name and its count, and '
    'whether it is the open one',
    (tester) async {
      final handle = tester.ensureSemantics();
      await pumpKit(tester, _placed(_tile(selected: true)));
      expect(
        tester.getSemantics(find.byType(NfInteractive)),
        isSemantics(
          label: 'Season 2, 12 Episodes',
          isButton: true,
          isSelected: true,
          hasTapAction: true,
        ),
      );
      await pumpKit(tester, _placed(_tile(count: null)));
      expect(find.semantics.byLabel('Season 2'), findsOneWidget);
      handle.dispose();
    },
  );

  testWidgets('a tap anywhere on it', (tester) async {
    var taps = 0;
    await pumpKit(tester, _placed(_tile(onTap: () => taps++)));
    await tester.tapAt(tester.getCenter(_poster));
    await tester.tapAt(tester.getCenter(find.text('12 Episodes')));
    expect(taps, 2);
  });

  testWidgets('a pointer grows the poster alone', (tester) async {
    await pumpKit(tester, _placed(_tile()), preset: FormFactorPreset.desktop);
    final before = tester.getRect(_found);
    await hover(tester, find.text('Season 2'));
    await tester.pumpAndSettle();
    expect(visualScale(tester, _poster), closeTo(1.05, .001));
    expect(tester.getRect(_found), before);
  });

  testWidgets('on a TV the focus is a ring round the poster and a brighter '
      'name', (tester) async {
    await pumpKit(
      tester,
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          NfButton(label: 'Above', onPressed: () {}, autofocus: true),
          _tile(),
        ],
      ),
      preset: FormFactorPreset.tv,
    );
    await tester.pumpAndSettle();
    final colors = tester.element(_found).nf.colors;
    bool hasRing() => tester
        .widget<NfFocusRing>(
          find.descendant(of: _found, matching: find.byType(NfFocusRing)).first,
        )
        .visible;
    Color? ink() => tester.widget<Text>(find.text('Season 2')).style!.color;
    expect(hasRing(), isFalse);
    expect(ink(), colors.tvCaption);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(hasRing(), isTrue);
    expect(ink(), colors.text1);
  });

  testWidgets('golden: seasons, the chosen one and a long name', (
    tester,
  ) async {
    await pumpKit(
      tester,
      Row(
        mainAxisAlignment: MainAxisAlignment.center,
        spacing: 12,
        children: [
          _tile(name: 'Season 1', selected: true),
          _tile(name: _long),
          _tile(name: 'Specials', count: null),
        ],
      ),
    );
    await expectLater(
      find.byType(Row).first,
      matchesGoldenFile('../../goldens/nf_season_tile.png'),
    );
  }, skip: skipGoldens);
}
