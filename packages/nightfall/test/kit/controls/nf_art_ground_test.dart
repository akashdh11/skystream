import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';

import '../../support/kit_harness.dart';
import '../../support/probes.dart';

// The owner, 26 December 2026: no black rim round what stands on a picture. A
// control there rests on a see-through black of its own.

void _pressed() {}

/// The controls whose own ground is solid, or none, and the page's.
const Map<String, Widget> _resting = {
  'button': NfButton(
    label: 'Bookmark',
    style: NfButtonStyle.tonal,
    onPressed: _pressed,
  ),
  'tonal disc': NfIconButton(
    icon: NfIcons.info,
    tooltip: 'Info',
    style: NfIconButtonStyle.tonal,
    onPressed: _pressed,
  ),
  'floating disc': NfIconButton(
    icon: NfIcons.refresh,
    tooltip: 'Refresh',
    style: NfIconButtonStyle.floating,
    onPressed: _pressed,
  ),
  'picker': NfPickerPill(label: 'Nimbus', onPressed: _pressed),
  'chip': NfChip(label: 'Films', onSelected: _chosen),
  'input chip': NfInputChip(
    label: 'Action',
    removeLabel: 'Remove',
    onRemove: _pressed,
  ),
  'field': SizedBox(
    width: 240,
    child: NfFieldButton(hint: 'Search films', onPressed: _pressed),
  ),
  'card badge': NfCardBadge(label: 'Nimbus', caps: false),
};

void _chosen(bool _) {}

/// What looks the same on a picture as on the page.
const Map<String, Widget> _itself = {
  'filled button': NfButton(
    label: 'Play',
    style: NfButtonStyle.filled,
    onPressed: _pressed,
  ),
  'danger button': NfButton(
    label: 'Remove',
    style: NfButtonStyle.tonal,
    danger: true,
    onPressed: _pressed,
  ),
  'a button that is off': NfButton(
    label: 'Bookmark',
    style: NfButtonStyle.tonal,
    onPressed: null,
  ),
  'a disc that is off': NfIconButton(
    icon: NfIcons.refresh,
    tooltip: 'Refresh',
    style: NfIconButtonStyle.floating,
    onPressed: null,
  ),
  'a bare glyph': NfIconButton(
    icon: NfIcons.refresh,
    tooltip: 'Refresh',
    onPressed: _pressed,
  ),
  'a picker that is off': NfPickerPill(label: 'Nimbus', onPressed: null),
  'chosen chip': NfChip(label: 'Films', selected: true, onSelected: _chosen),
  'a chip that is off': NfChip(label: 'Films'),
  'live badge': NfCardBadge(label: 'Live', tone: NfCardBadgeTone.live),
  'outlined badge': NfCardBadge(label: 'Film', tone: NfCardBadgeTone.outlined),
};

typedef _Look = ({Color? fill, BoxBorder? border});

Future<Map<String, _Look>> _looks(
  WidgetTester tester,
  Map<String, Widget> controls, {
  required FormFactorPreset preset,
  Color? ground,
  double own = 0,
  bool over = true,
}) async {
  final column = Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (final MapEntry(:key, :value) in controls.entries)
        KeyedSubtree(key: ValueKey(key), child: value),
    ],
  );
  await pumpKit(
    tester,
    Material(
      type: MaterialType.transparency,
      child: Center(
        child: over
            ? NfArtGround(color: ground, own: own, child: column)
            : column,
      ),
    ),
    preset: preset,
  );
  return {
    for (final name in controls.keys)
      name: (
        fill: surfaceColor(tester, find.byKey(ValueKey(name))),
        border: surfaceBorder(tester, find.byKey(ValueKey(name))),
      ),
  };
}

void main() {
  const presets = [
    FormFactorPreset.phonePortrait,
    FormFactorPreset.tabletLandscape,
    FormFactorPreset.desktop,
  ];

  testWidgets(
    'over a picture a control rests on the ground it is given, with no line round it',
    (tester) async {
      for (final preset in presets) {
        for (final ground in [NfOverArt.control, NfOverArt.ground]) {
          final looks = await _looks(
            tester,
            _resting,
            preset: preset,
            ground: ground,
          );
          for (final MapEntry(key: name, value: look) in looks.entries) {
            expect(look.fill, ground, reason: '${preset.name}: $name');
            expect(look.border, isNull, reason: '${preset.name}: $name');
          }
        }
      }
    },
  );

  testWidgets(
    'as the page comes up behind them they go over to their own look, and have it whole at the end',
    (tester) async {
      final page = await _looks(
        tester,
        _resting,
        preset: FormFactorPreset.phonePortrait,
        over: false,
      );
      final half = await _looks(
        tester,
        _resting,
        preset: FormFactorPreset.phonePortrait,
        ground: NfOverArt.control,
        own: .5,
      );
      final whole = await _looks(
        tester,
        _resting,
        preset: FormFactorPreset.phonePortrait,
        ground: NfOverArt.control,
        own: 1,
      );
      expect(whole, page);
      for (final name in _resting.keys) {
        expect(
          half[name]!.fill,
          Color.lerp(NfOverArt.control, page[name]!.fill, .5),
          reason: name,
        );
        final line = page[name]!.border?.top.color;
        expect(
          half[name]!.border?.top.color.a,
          line == null ? null : closeTo(line.a / 2, .001),
          reason: name,
        );
      }
    },
  );

  testWidgets(
    'without a colour, on a TV, and in what has a look of its own nothing changes',
    (tester) async {
      for (final preset in [...presets, FormFactorPreset.tv]) {
        final controls = {..._resting, ..._itself};
        final page = await _looks(
          tester,
          controls,
          preset: preset,
          over: false,
        );
        expect(
          await _looks(tester, controls, preset: preset),
          page,
          reason: preset.name,
        );
        final same = preset == FormFactorPreset.tv ? controls : _itself;
        final over = await _looks(
          tester,
          same,
          preset: preset,
          ground: NfOverArt.control,
        );
        for (final name in same.keys) {
          expect(over[name], page[name], reason: '${preset.name}: $name');
        }
      }
    },
  );

  testWidgets("a field's hint is in the ink of quiet words over a picture", (
    tester,
  ) async {
    Color? ink() => tester.widget<Text>(find.text('Search films')).style?.color;
    final field = {'field': _resting['field']!};
    await _looks(
      tester,
      field,
      preset: FormFactorPreset.phonePortrait,
      ground: NfOverArt.ground,
    );
    expect(ink(), NfOverArt.quiet);
    await _looks(
      tester,
      field,
      preset: FormFactorPreset.phonePortrait,
      over: false,
    );
    expect(ink(), isNot(NfOverArt.quiet));
  });
}
