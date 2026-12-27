import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';

import '../../support/kit_harness.dart';

// Plan 3S, Task 3S-9 (SRCH-23): the pushed page's header with an icon beside
// its subtitle, as an add-on's catalog has it: under the title on a phone,
// and on the title's line on a larger device and a TV. A header with no icon
// is nf_page_header_test.dart's.

const Color _text1 = Color(0xFFF5F5F5);
const Color _text2 = Color(0xFFABABAB);

const String _title = 'Popular · Series';
const String _subtitle = 'Cinemeta';
const Key _icon = ValueKey('icon');

/// The header at the top of the page, as wide as the page, with a Back off a
/// TV.
Widget _header({
  String title = _title,
  String? subtitle = _subtitle,
  Widget? icon = const ColoredBox(key: _icon, color: Color(0xFF8C7BFF)),
}) => Column(
  crossAxisAlignment: CrossAxisAlignment.stretch,
  children: [
    NfPageHeader(
      title: title,
      subtitle: subtitle,
      subtitleIcon: icon,
      onBack: () {},
      backLabel: 'Back',
    ),
  ],
);

/// The disc of the header's Back.
final Finder _disc = find.descendant(
  of: find.byType(NfIconButton),
  matching: find.byKey(const ValueKey('nf.surface')),
);

RenderParagraph _paragraph(WidgetTester tester, String text) =>
    tester.renderObject<RenderParagraph>(find.text(text));

void main() {
  testWidgets(
    'on a phone the icon and the subtitle are one line under the title: 16 dp '
    'with corners of 4, then 6 dp',
    (tester) async {
      await pumpKit(tester, _header());
      final type = NfType.forDevice(DeviceClass.phone);
      final title = tester.getRect(find.text(_title));
      final icon = tester.getRect(find.byKey(_icon));
      final subtitle = tester.getRect(find.text(_subtitle));
      expect(
        [
          icon.size,
          icon.left,
          subtitle.left - icon.right,
          subtitle.top,
          icon.center.dy,
        ],
        [const Size(16, 16), title.left, 6, title.bottom, subtitle.center.dy],
      );
      // As high as its Back's touch target, so a subtitle that comes later
      // moves nothing under the header.
      expect(tester.getSize(find.byType(NfPageHeader)).height, 48);
      expect(
        tester.widget<Text>(find.text(_subtitle)).style,
        type.label.copyWith(color: _text2, fontWeight: FontWeight.w400),
      );
      expect(_radius(tester), 4);
    },
  );

  testWidgets(
    'on a larger device and a TV they are on the title\'s line, 12 dp after '
    'it, in the middle of it',
    (tester) async {
      for (final (preset, size, radius, gap) in [
        (FormFactorPreset.tabletPortrait, 20.0, 6.0, 8.0),
        (FormFactorPreset.tabletLandscape, 20.0, 6.0, 8.0),
        (FormFactorPreset.desktop, 20.0, 6.0, 8.0),
        (FormFactorPreset.tv, 15.0, 4.5, 4.0),
      ]) {
        final why = preset.name;
        await pumpKit(tester, _header(), preset: preset);
        final type = NfType.forDevice(preset.device);
        final title = tester.getRect(find.text(_title));
        final icon = tester.getRect(find.byKey(_icon));
        final subtitle = tester.getRect(find.text(_subtitle));
        expect(
          [
            icon.size,
            icon.left - title.right,
            subtitle.left - icon.right,
            icon.center.dy,
            subtitle.center.dy,
            _radius(tester),
          ],
          [
            Size(size, size),
            moreOrLessEquals(12, epsilon: .01),
            moreOrLessEquals(gap, epsilon: .01),
            moreOrLessEquals(title.center.dy, epsilon: .01),
            moreOrLessEquals(title.center.dy, epsilon: .01),
            radius,
          ],
          reason: why,
        );
        expect(
          [
            tester.widget<Text>(find.text(_title)).style,
            tester.widget<Text>(find.text(_subtitle)).style,
          ],
          [
            type.titleL.copyWith(color: _text1),
            type.label.copyWith(color: _text2, fontWeight: FontWeight.w400),
          ],
          reason: why,
        );
        if (preset.isTv) {
          expect([title.top, title.left], [28, 48], reason: why);
        } else {
          expect(title.left - tester.getRect(_disc).right, 12, reason: why);
        }
      }
    },
  );

  testWidgets('each keeps one line, and a long title leaves the subtitle '
      'room', (tester) async {
    final long = List.filled(20, 'Popular').join(' ');
    for (final preset in FormFactorPreset.values) {
      for (final textScale in [1.0, 2.0]) {
        final why = '${preset.name} at ${textScale * 100} %';
        await pumpKit(
          tester,
          _header(title: long, subtitle: '$long.'),
          preset: preset,
          textScale: textScale,
        );
        expect(tester.takeException(), isNull, reason: why);
        final title = _paragraph(tester, long);
        final subtitle = _paragraph(tester, '$long.');
        expect(
          [title.didExceedMaxLines, subtitle.didExceedMaxLines],
          [true, true],
          reason: why,
        );
        // On one line the title takes seven tenths of the room at most.
        final line = tester.getRect(find.text(long));
        final name = tester.getRect(find.text('$long.'));
        expect(name.right, lessThanOrEqualTo(preset.logicalSize.width));
        if (preset.device != DeviceClass.phone) {
          expect(name.width, greaterThan(line.width / 4), reason: why);
          expect(name.width, lessThan(line.width / 2), reason: why);
        }
      }
    }
  });

  testWidgets('on the title\'s line a short title or a short name leaves its '
      'room to the other', (tester) async {
    for (final preset in [
      FormFactorPreset.tabletPortrait,
      FormFactorPreset.desktop,
      FormFactorPreset.tv,
    ]) {
      // A name wider than three tenths of the line, beside a short title.
      final name = List.filled(
        preset.device == DeviceClass.tablet ? 5 : 9,
        _subtitle,
      ).join(' ');
      await pumpKit(tester, _header(subtitle: name), preset: preset);
      expect(
        [
          _paragraph(tester, _title).didExceedMaxLines,
          _paragraph(tester, name).didExceedMaxLines,
        ],
        [false, false],
        reason: preset.name,
      );
      expect(
        tester.getSize(find.text(name)).width,
        greaterThan(preset.logicalSize.width * .3),
        reason: '${preset.name}: the case has a name past its share',
      );

      // A title with no end, beside a short name: it gives way to the name
      // alone, and ends 12 dp before it.
      final long = List.filled(40, 'Popular').join(' ');
      await pumpKit(tester, _header(title: long), preset: preset);
      final title = tester.getRect(find.text(long));
      expect(
        _paragraph(tester, _subtitle).didExceedMaxLines,
        isFalse,
        reason: preset.name,
      );
      final gutter = NfSpacing.forDevice(preset.device).gutter;
      expect(
        preset.logicalSize.width -
            gutter -
            tester.getRect(find.text(_subtitle)).right,
        inInclusiveRange(0, 1),
        reason: preset.name,
      );
      expect(
        tester.getRect(find.byKey(_icon)).left - title.right,
        inInclusiveRange(12, 13),
        reason: preset.name,
      );
    }
  });

  testWidgets('in RTL the icon is at the subtitle\'s right, and both follow '
      'the title to the left', (tester) async {
    await pumpKit(tester, _header(), direction: TextDirection.rtl);
    var title = tester.getRect(find.text(_title));
    var icon = tester.getRect(find.byKey(_icon));
    var subtitle = tester.getRect(find.text(_subtitle));
    expect([icon.right, icon.left - subtitle.right], [title.right, 6]);

    await pumpKit(
      tester,
      _header(),
      preset: FormFactorPreset.desktop,
      direction: TextDirection.rtl,
    );
    title = tester.getRect(find.text(_title));
    icon = tester.getRect(find.byKey(_icon));
    subtitle = tester.getRect(find.text(_subtitle));
    expect(
      [title.left - icon.right, icon.left - subtitle.right],
      [moreOrLessEquals(12, epsilon: .01), moreOrLessEquals(8, epsilon: .01)],
    );
  });

  testWidgets('the title alone is the heading, and the icon says nothing', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pumpKit(
      tester,
      _header(
        icon: Semantics(label: 'logo', child: const SizedBox.expand()),
      ),
      preset: FormFactorPreset.desktop,
    );
    expect(
      tester.getSemantics(find.text(_title)),
      isSemantics(isHeader: true, label: _title),
    );
    expect(
      tester.getSemantics(find.text(_subtitle)),
      isSemantics(isHeader: false, label: _subtitle),
    );
    expect(find.bySemanticsLabel('logo'), findsNothing);
    handle.dispose();
  });

  testWidgets('an icon with no subtitle is not drawn', (tester) async {
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.desktop,
    ]) {
      await pumpKit(tester, _header(subtitle: null), preset: preset);
      expect(find.byKey(_icon), findsNothing, reason: preset.name);
    }
  });

  kitGolden(
    'nf_page_header_icon',
    () => const _HeaderSpecimen(),
    presets: const [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.tabletPortrait,
      FormFactorPreset.desktop,
      FormFactorPreset.tv,
    ],
  );
}

/// The radius the icon's corners are clipped at.
double _radius(WidgetTester tester) =>
    (tester
                .widget<ClipRRect>(
                  find.ancestor(
                    of: find.byKey(_icon),
                    matching: find.byType(ClipRRect),
                  ),
                )
                .borderRadius
            as BorderRadius)
        .topLeft
        .x;

/// The golden's specimen: a catalog's header.
class _HeaderSpecimen extends StatelessWidget {
  const _HeaderSpecimen();

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [_header()],
  );
}
