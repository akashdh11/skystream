import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';

import '../../support/artwork_fixtures.dart';
import '../../support/fake_cache_manager.dart';
import '../../support/kit_harness.dart';
import '../../support/probes.dart';

const _long =
    'The Extraordinarily Long Voyage of the Glass Harbor, Director’s Cut, '
    'Restored and Extended';

NfSourceCard _card({
  String title = 'Low Orbit: Extended',
  String source = 'Nimbus',
  String? posterUrl,
  String? semanticLabel,
  String? moreLabel,
  VoidCallback? onTap,
  void Function(Offset? at)? onOptions,
}) => NfSourceCard(
  title: title,
  source: source,
  posterUrl: posterUrl,
  semanticLabel: semanticLabel,
  moreLabel: moreLabel,
  onTap: onTap ?? () {},
  onOptions: onOptions ?? (_) {},
  stopId: 'card',
);

Widget _placed(Widget card) => Align(
  alignment: AlignmentDirectional.topStart,
  child: Padding(padding: const EdgeInsets.all(20), child: card),
);

final _found = find.byType(NfSourceCard);
final _poster = find.byKey(const ValueKey('nf.art'));
final _badge = find.byType(NfBadge);
final _chevron = find.byIcon(NfIcons.chevronForward);

/// The title of the card, not the poster's stand-in for it.
Finder _title([String title = 'Low Orbit: Extended']) =>
    find.descendant(of: _found, matching: find.text(title)).last;

double _heightOf(WidgetTester tester) =>
    NfSourceCard.heightOf(tester.element(_found));

void main() {
  testWidgets('it has the board’s sizes', (tester) async {
    for (final (preset, card, poster) in const [
      (FormFactorPreset.phonePortrait, Size(248, 168), Size(96, 144)),
      (FormFactorPreset.tabletLandscape, Size(280, 168), Size(96, 144)),
      (FormFactorPreset.desktop, Size(280, 168), Size(96, 144)),
      (FormFactorPreset.tv, Size(210, 126), Size(72, 108)),
    ]) {
      await pumpKit(tester, _placed(_card()), preset: preset);
      expect(tester.getSize(_found), card, reason: preset.name);
      expect(tester.getSize(_poster), poster, reason: preset.name);
    }
  });

  testWidgets('it grows higher with the text, and cuts no line: the badge, the '
      'title and the chevron stand under each other in it', (tester) async {
    for (final preset in const [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.desktop,
      FormFactorPreset.tv,
    ]) {
      var last = 0.0;
      for (final scale in const [1.0, 1.3, 2.0]) {
        final reason = '${preset.name} at $scale';
        await pumpKit(
          tester,
          _placed(_card(title: _long)),
          preset: preset,
          textScale: scale,
        );
        expect(tester.takeException(), isNull, reason: reason);
        final card = tester.getRect(_found);
        expect(card.height, _heightOf(tester), reason: reason);
        expect(card.height, greaterThanOrEqualTo(last), reason: reason);
        last = card.height;
        final title = tester.getRect(_title(_long));
        expect(title.top, greaterThanOrEqualTo(tester.getRect(_badge).bottom));
        expect(
          tester.getRect(_chevron).top,
          greaterThanOrEqualTo(title.bottom),
        );
        expect(card.contains(tester.getRect(_chevron).bottomRight), isTrue);
        // Three whole lines, however much more it would say, at the size that its
        // longest word leaves it.
        // Its box takes all the room there is, so the text itself is measured.
        final text = tester.renderObject<RenderParagraph>(_title(_long));
        final style = tester.widget<Text>(_title(_long)).style!;
        final scaler = text.textScaler;
        expect(
          scaler.scale(style.fontSize!),
          greaterThanOrEqualTo(style.fontSize!),
          reason: reason,
        );
        expect(
          text.textSize.height,
          closeTo(3 * scaler.scale(style.fontSize!) * style.height!, 3),
          reason: reason,
        );
        expect(
          text.size.height,
          greaterThanOrEqualTo(text.textSize.height),
          reason: reason,
        );
      }
    }
  });

  testWidgets('no word of its title is broken in large text', (tester) async {
    const title = 'The Lighthouse Keeper';
    for (final scale in const [1.0, 1.5, 2.0]) {
      await pumpKit(
        tester,
        _placed(_card(title: title)),
        preset: FormFactorPreset.phonePortrait,
        textScale: scale,
      );
      expect(tester.takeException(), isNull);
      final text = tester.renderObject<RenderParagraph>(
        find.descendant(of: _title(title), matching: find.byType(RichText)),
      );
      expect(
        text.getMinIntrinsicWidth(double.infinity),
        lessThanOrEqualTo(text.size.width + .5),
        reason: '$scale',
      );
      expect(text.textScaler.scale(10), greaterThanOrEqualTo(10));
      expect(
        tester.getSize(_found).height,
        _heightOf(tester),
        reason: '$scale',
      );
    }
  });

  testWidgets('without a picture the poster has a film’s sign, not the title '
      'again, which its narrow box would break', (tester) async {
    for (final preset in const [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.desktop,
      FormFactorPreset.tv,
    ]) {
      for (final scale in const [1.0, 2.0]) {
        final reason = '${preset.name} at $scale';
        await pumpKit(
          tester,
          _placed(_card(title: 'The Lighthouse Keeper')),
          preset: preset,
          textScale: scale,
        );
        expect(tester.takeException(), isNull, reason: reason);
        expect(
          find.descendant(of: _poster, matching: find.byType(Text)),
          findsNothing,
          reason: reason,
        );
        expect(find.text('The Lighthouse Keeper'), findsOne, reason: reason);
        final sign = find.descendant(
          of: _poster,
          matching: find.byIcon(NfIcons.film),
        );
        expect(
          tester.getCenter(sign),
          offsetMoreOrLessEquals(tester.getCenter(_poster), epsilon: .01),
          reason: reason,
        );
      }
    }
  });

  testWidgets('a picture that fails has the broken picture’s sign alone', (
    tester,
  ) async {
    await pumpKit(
      tester,
      _placed(_card(posterUrl: 'https://img.test/none.jpg')),
      around: (navigator) => NfArtworkScope(
        resolver: const PassThroughArtworkUrlResolver(),
        cacheManager: FakeArtworkCacheManager(),
        child: navigator,
      ),
    );
    await settle(tester);
    expect(
      find.descendant(of: _poster, matching: find.byIcon(NfIcons.imageOff)),
      findsOne,
    );
    expect(
      find.descendant(of: _poster, matching: find.byType(Text)),
      findsNothing,
    );
    expect(find.text('Low Orbit: Extended'), findsOne);
  });

  testWidgets("the source's name stands in its own letters, so that sixteen of "
      'them have room on every device', (tester) async {
    for (final preset in const [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.desktop,
      FormFactorPreset.tv,
    ]) {
      await pumpKit(
        tester,
        _placed(_card(source: 'Internet Archive')),
        preset: preset,
      );
      final name = tester.renderObject<RenderParagraph>(
        find.descendant(
          of: _badge,
          matching: find.text('Internet Archive', findRichText: true),
        ),
      );
      expect(name.didExceedMaxLines, isFalse, reason: preset.name);
    }
  });

  testWidgets('a screen reader hears one button by the title and the source', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pumpKit(tester, _placed(_card()));
    expect(
      tester.getSemantics(find.byType(NfInteractive)),
      isSemantics(
        label: 'Low Orbit: Extended, Nimbus',
        isButton: true,
        hasTapAction: true,
        hasLongPressAction: true,
      ),
    );
    expect(find.text('Nimbus'), findsOneWidget);
    await pumpKit(tester, _placed(_card(semanticLabel: 'Another name')));
    expect(find.semantics.byLabel('Another name'), findsOneWidget);
    expect(find.semantics.byLabel(RegExp('Nimbus')), findsNothing);
    handle.dispose();
  });

  testWidgets('a tap, a long press and a right click', (tester) async {
    var taps = 0;
    final asked = <Offset?>[];
    await pumpKit(
      tester,
      _placed(_card(onTap: () => taps++, onOptions: asked.add)),
    );
    await tester.tapAt(tester.getCenter(_chevron));
    expect(taps, 1);
    await tester.longPress(_found);
    expect(asked, hasLength(1));
    await tester.tap(_found, buttons: 2, kind: PointerDeviceKind.mouse);
    expect(asked, hasLength(2));
    expect(taps, 1);
  });

  testWidgets('a pointer grows the poster alone, and has a ⋯ on it', (
    tester,
  ) async {
    final asked = <Offset?>[];
    await pumpKit(
      tester,
      _placed(_card(moreLabel: 'More options', onOptions: asked.add)),
      preset: FormFactorPreset.desktop,
    );
    final before = tester.getRect(_found);
    expect(find.byIcon(NfIcons.more), findsNothing);
    await hover(tester, _title());
    await tester.pumpAndSettle();
    expect(visualScale(tester, _poster), closeTo(1.05, .001));
    expect(tester.getRect(_found), before);
    final more = find.byIcon(NfIcons.more);
    expect(tester.getRect(_poster).contains(tester.getCenter(more)), isTrue);
    await tester.tap(more);
    expect(asked, hasLength(1));
  });

  testWidgets('on a TV the focus is a ring round the poster and a brighter '
      'title, and grows nothing', (tester) async {
    await pumpKit(
      tester,
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          NfButton(label: 'Above', onPressed: () {}, autofocus: true),
          _card(moreLabel: 'More options'),
        ],
      ),
      preset: FormFactorPreset.tv,
    );
    await tester.pumpAndSettle();
    final colors = tester.element(_found).nf.colors;
    NfFocusRing ring() => tester.widget<NfFocusRing>(
      find.descendant(of: _found, matching: find.byType(NfFocusRing)).first,
    );
    Color? ink() => tester.widget<Text>(_title()).style!.color;
    expect(ring().visible, isFalse);
    expect(ink(), colors.tvCaption);
    final before = tester.getRect(_poster);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(ring().visible, isTrue);
    expect(ink(), colors.text1);
    expect(tester.getRect(_poster), before);
    expect(find.byIcon(NfIcons.more), findsNothing);
  });

  testWidgets('right to left the poster is at the right', (tester) async {
    await pumpKit(tester, _placed(_card()), direction: TextDirection.rtl);
    expect(
      tester.getRect(_poster).left,
      greaterThan(tester.getRect(_title()).right - 1),
    );
    expect(
      tester.getCenter(_chevron).dx,
      lessThan(tester.getCenter(_poster).dx),
    );
  });

  testWidgets('golden: a source card, also with a long title', (tester) async {
    await pumpKit(
      tester,
      Column(
        mainAxisAlignment: MainAxisAlignment.center,
        spacing: 16,
        children: [
          _card(),
          _card(title: _long),
        ],
      ),
    );
    await expectLater(
      find.byType(Column).first,
      matchesGoldenFile('../../goldens/nf_source_card.png'),
    );
  }, skip: skipGoldens);
}
