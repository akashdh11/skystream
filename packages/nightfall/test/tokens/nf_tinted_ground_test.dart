import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';

import '../support/contrast.dart';
import '../support/kit_harness.dart';
import '../support/probes.dart';

// A page that may have a colour in its black (`NfTitleGround`, the owner, 27 December
// 2026): a solid grey there would be darker than its page.

/// About the lightest ground there is: the colour of a picture, where it is whole.
const _brown = Color(0xFF201406);
const _black = Color(0xFF000000);

void _pressed() {}

const Map<String, Widget> _greys = {
  'a grey shape': NfSkeleton.box(width: 80, height: 40),
  'a picture without an address': NfArtwork(
    url: null,
    kind: ArtworkKind.poster,
    width: 80,
    height: 120,
  ),
  'a picker': NfPickerPill(label: 'Season 1', onPressed: _pressed),
  'tags': NfTags(['Drama']),
  'a grey button': NfButton(
    label: 'Bookmark',
    style: NfButtonStyle.tonal,
    onPressed: _pressed,
  ),
  'a grey disc': NfIconButton(
    icon: NfIcons.refresh,
    tooltip: 'Refresh',
    style: NfIconButtonStyle.tonal,
    onPressed: _pressed,
  ),
  'a badge': NfBadge(label: 'Beta', tone: NfBadgeTone.filled),
};

void main() {
  for (final preset in [
    FormFactorPreset.phonePortrait,
    FormFactorPreset.desktop,
    FormFactorPreset.tv,
  ]) {
    testWidgets('on ${preset.name} a grey surface there is the grey it is on '
        'black, and lighter than its page on a colour', (tester) async {
      for (final MapEntry(key: name, value: child) in _greys.entries) {
        await pumpKit(tester, Center(child: child), preset: preset);
        final solid = surfaceColor(tester, find.byWidget(child))!;
        expect(solid.a, 1, reason: name);

        await pumpKit(
          tester,
          NfTintedGround(child: Center(child: child)),
          preset: preset,
        );
        final sheer = surfaceColor(tester, find.byWidget(child))!;
        expect(
          Color.alphaBlend(sheer, _black),
          isSameColorAs(solid),
          reason: name,
        );
        expect(
          contrastRatio(Color.alphaBlend(sheer, _brown), _brown),
          greaterThan(contrastRatio(solid, _black) - .06),
          reason: '$name is as easy to see as on black',
        );
      }
    });
  }

  testWidgets('on a picture it changes nothing, and a disc that floats covers '
      'what goes by', (tester) async {
    const badge = NfBadge(label: 'Beta', tone: NfBadgeTone.filled);
    const disc = NfIconButton(
      icon: NfIcons.back,
      tooltip: 'Back',
      style: NfIconButtonStyle.floating,
      onPressed: _pressed,
    );
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.tv,
    ]) {
      Future<Color> fillOf(Widget child, Widget page) async {
        await pumpKit(tester, page, preset: preset);
        return surfaceColor(tester, find.byWidget(child))!;
      }

      const onArt = NfArtGround(
        color: NfOverArt.control,
        child: Center(child: badge),
      );
      expect(
        await fillOf(badge, const NfTintedGround(child: onArt)),
        await fillOf(badge, onArt),
        reason: preset.name,
      );
      expect(
        (await fillOf(
          disc,
          const NfTintedGround(child: Center(child: disc)),
        )).a,
        1,
        reason: preset.name,
      );
    }
  });

  test('quiet words read on every such surface that lies on a colour', () {
    const colors = NfColors();
    for (final surface in [colors.surface1, colors.surface2, colors.surface3]) {
      final sheer = surface.withValues(
        alpha: surface.r,
        red: 1,
        green: 1,
        blue: 1,
      );
      final ground = Color.alphaBlend(sheer, _brown);
      expect(contrastRatio(colors.text2, ground), greaterThanOrEqualTo(4.5));
      expect(contrastRatio(colors.text3, ground), lessThan(4.5));
    }
  });
}
