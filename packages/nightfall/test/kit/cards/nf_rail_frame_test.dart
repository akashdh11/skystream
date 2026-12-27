import 'package:flutter/rendering.dart' show RenderBox, RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';

import '../../support/kit_harness.dart';

// Plan 3S, Task 3S-2 (Ruling 3F-74): the frame of a row that has no rail.

const String _title = 'Trending';
const String _message = "This row didn't load.";

const ValueKey<String> _art = ValueKey<String>('art');

final Finder _frame = find.byType(NfRailFrame);
final Finder _skeleton = find.byKey(_art);

void _none() {}

/// The page's room at its sides, as a shell's rail and a camera's cut-out take
/// it.
const EdgeInsetsDirectional _sides = EdgeInsetsDirectional.only(
  start: 30,
  end: 12,
);

/// [child] in the slot of a rail of [art] with [captionLines] and an end of
/// [end]'s kind, at the top of the page: as high as the rail is, or [height].
Widget _slot(
  Widget child, {
  NfRailEndKind end = NfRailEndKind.page,
  NfRailArt art = NfRailArt.poster,
  int captionLines = 2,
  double gap = 0,
  double? height,
  double width = double.infinity,
}) => Align(
  alignment: AlignmentDirectional.topStart,
  child: Builder(
    builder: (context) => SizedBox(
      width: width,
      height:
          height ??
          NfRail.heightOf(
            context,
            art: art,
            captionLines: captionLines,
            end: end,
            gap: gap,
          ),
      child: child,
    ),
  ),
);

/// What a rail's end of [end]'s kind says; null for none.
String? _labelOf(NfRailEndKind end) => switch (end) {
  NfRailEndKind.none => null,
  NfRailEndKind.page => 'View all',
  NfRailEndKind.action => 'Clear all',
};

/// The rail that takes the frame's place once it has cards.
NfRail _rail(
  NfRailEndKind end, {
  String title = _title,
  String? tag,
  EdgeInsetsDirectional inset = EdgeInsetsDirectional.zero,
  double gap = 0,
}) => NfRail(
  id: 'row',
  gap: gap,
  title: title,
  tag: tag,
  itemCount: 12,
  art: NfRailArt.poster,
  end: switch (_labelOf(end)) {
    null => null,
    final label => NfRailEnd(
      label: label,
      onPressed: _none,
      isPage: end == NfRailEndKind.page,
    ),
  },
  inset: inset,
  itemBuilder: (_, i) => NfPosterCard(
    artwork: ColoredBox(
      key: i == 0 ? _art : null,
      color: const Color(0xFF223344),
    ),
    title: 'Card $i',
    subtitle: '2024',
    onTap: () {},
    stopId: 'row.$i',
    order: i,
  ),
);

/// The frame that the rail of [_rail] takes the place of: of a row that loads,
/// and of one that says [_message].
List<NfRailFrame> _frames(
  NfRailEndKind end, {
  String title = _title,
  String? tag,
  EdgeInsetsDirectional inset = EdgeInsetsDirectional.zero,
  double gap = 0,
}) => [
  NfRailFrame(
    title: title,
    tag: tag,
    end: end,
    inset: inset,
    gap: gap,
    child: const _Skeletons(),
  ),
  NfRailFrame.message(
    id: 'row',
    title: title,
    tag: tag,
    end: end,
    inset: inset,
    gap: gap,
    message: _message,
  ),
];

/// More skeleton posters than any page is wide.
class _Skeletons extends StatelessWidget {
  const _Skeletons();

  @override
  Widget build(BuildContext context) {
    final sizes = context.nf.sizes;
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: sizes.railGapPoster,
      children: [
        for (var i = 0; i < 20; i++)
          NfSkeleton.box(
            key: i == 0 ? _art : null,
            width: sizes.poster.width,
            height: sizes.poster.height,
          ),
      ],
    );
  }
}

/// The corner of [of] at its top and its start.
Offset _corner(WidgetTester tester, Finder of, TextDirection direction) =>
    direction == TextDirection.ltr
    ? tester.getTopLeft(of)
    : tester.getTopRight(of);

/// What a screen reader hears, in order.
List<String> _heard(WidgetTester tester) => [
  for (final node in tester.semantics.simulatedAccessibilityTraversal())
    node.label,
];

void main() {
  testWidgets(
    "its title and its first skeleton lie where the rail's title and first card will",
    (tester) async {
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.tabletPortrait,
        FormFactorPreset.desktop,
        FormFactorPreset.tv,
      ]) {
        for (final end in NfRailEndKind.values) {
          for (final (direction, textScale, inset, gap) in [
            (TextDirection.ltr, 1.0, EdgeInsetsDirectional.zero, 0.0),
            // Under a gap of its own (plan 3I, decision 17), whole and small.
            (TextDirection.ltr, 1.0, EdgeInsetsDirectional.zero, 32.0),
            (TextDirection.ltr, 1.0, EdgeInsetsDirectional.zero, 4.0),
            (TextDirection.ltr, 2.0, _sides, 32.0),
            (TextDirection.rtl, 1.0, _sides, 0.0),
          ]) {
            final why =
                '${preset.name}, ${end.name}, ${direction.name} ×$textScale, '
                'under $gap';
            final places = <List<Object>>[];
            for (final child in [
              _rail(end, inset: inset, gap: gap),
              _frames(end, inset: inset, gap: gap).first,
            ]) {
              await pumpKit(
                tester,
                _slot(child, end: end, gap: gap),
                preset: preset,
                direction: direction,
                textScale: textScale,
              );
              expect(tester.takeException(), isNull, reason: why);
              places.add([
                _corner(tester, find.text(_title), direction),
                tester.getSize(find.text(_title)).height,
                _corner(tester, _skeleton, direction),
                tester.getSize(_skeleton),
              ]);
            }
            expect(places.last, places.first, reason: why);
            // So does the title of a row that says why it is empty.
            await pumpKit(
              tester,
              _slot(
                _frames(end, inset: inset, gap: gap).last,
                end: end,
                gap: gap,
              ),
              preset: preset,
              direction: direction,
              textScale: textScale,
            );
            expect(
              _corner(tester, find.text(_title), direction),
              places.first.first,
              reason: '$why, a message',
            );
          }
        }
      }
    },
  );

  testWidgets(
    'neither its title nor its tag moves as the rail comes, where the tag has little room beside the end, or none',
    (tester) async {
      for (final (width, textScale, end, tagged) in [
        (390.0, 1.3, NfRailEndKind.page, true),
        (320.0, 1.3, NfRailEndKind.page, true),
        (390.0, 2.0, NfRailEndKind.page, true),
        (320.0, 2.0, NfRailEndKind.page, false),
        (320.0, 1.3, NfRailEndKind.none, true),
        (390.0, 2.0, NfRailEndKind.none, true),
      ]) {
        for (final direction in TextDirection.values) {
          final why = '$width dp, ${end.name}, ${direction.name} ×$textScale';
          final places = <List<Rect>>[];
          for (final child in [
            _rail(end, title: 'Nimbus', tag: 'SkyStream'),
            ..._frames(end, title: 'Nimbus', tag: 'SkyStream'),
          ]) {
            await pumpKit(
              tester,
              _slot(child, end: end, width: width),
              direction: direction,
              textScale: textScale,
            );
            expect(tester.takeException(), isNull, reason: why);
            places.add([
              tester.getRect(find.text('Nimbus')),
              if (tagged) tester.getRect(find.byType(NfCardBadge)),
            ]);
          }
          // The title is on the gutter, 20 dp, and the tag after it only
          // where there is room for it.
          final Rect(:left, :right) = places.first.first;
          final start = direction == TextDirection.ltr ? left : 390 - right;
          final tag = tester.renderObject<RenderBox>(find.byType(NfCardBadge));
          expect([start, tag.hasSize], [20, tagged], reason: why);
          expect(places[1], places.first, reason: '$why, while it loads');
          expect(places[2], places.first, reason: '$why, a message');
        }
      }
    },
  );

  testWidgets(
    "a long title is cut where the rail's is: before the arrow of a row that has a page, and where it has none inside the page's room and gutter",
    (tester) async {
      final long = List.filled(40, 'Long').join(' ');
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.desktop,
        FormFactorPreset.tv,
      ]) {
        for (final end in [NfRailEndKind.none, NfRailEndKind.page]) {
          for (final direction in TextDirection.values) {
            final why = '${preset.name}, ${end.name}, ${direction.name}';
            final places = <Rect>[];
            for (final child in [
              _rail(end, title: long, inset: _sides),
              ..._frames(end, title: long, inset: _sides),
            ]) {
              await pumpKit(
                tester,
                _slot(child, end: end),
                preset: preset,
                direction: direction,
              );
              places.add(tester.getRect(find.text(long)));
            }
            expect(places, everyElement(places.first), reason: why);
            final page = tester.getRect(_frame);
            final room = direction == TextDirection.ltr
                ? page.right - places.first.right
                : places.first.left - page.left;
            final gutter = tester.element(_frame).nf.spacing.gutter;
            expect(
              room,
              // A TV's end is a tile of the row.
              end == NfRailEndKind.none || preset.isTv
                  ? 12 + gutter
                  : greaterThan(12 + gutter + 24),
              reason: why,
            );
          }
        }
      }
    },
  );

  testWidgets(
    'its skeletons are cut at its sides, with the room of a focus ring round them',
    (tester) async {
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.tv,
      ]) {
        for (final direction in TextDirection.values) {
          final why = '${preset.name} ${direction.name}';
          await pumpKit(
            tester,
            _slot(
              const NfRailFrame(
                title: _title,
                end: NfRailEndKind.page,
                child: _Skeletons(),
              ),
            ),
            preset: preset,
            direction: direction,
          );
          final clip = tester.getRect(
            find.ancestor(
              of: _skeleton,
              matching: find.descendant(
                of: _frame,
                matching: find.byType(ClipRect),
              ),
            ),
          );
          final frame = tester.getRect(_frame);
          expect(
            [clip.left, clip.right],
            [frame.left, frame.right],
            reason: why,
          );
          // A ring lies 2 dp off the art and is 3 dp wide.
          final ring = tester.getRect(_skeleton).inflate(5);
          expect(clip.intersect(ring), ring, reason: why);
        }
      }
    },
  );

  testWidgets(
    'before its title is known a still bar lies in the title\'s place, and none of it is heard',
    (tester) async {
      final handle = tester.ensureSemantics();
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.tv,
      ]) {
        for (final direction in TextDirection.values) {
          final why = '${preset.name} ${direction.name}';
          Future<void> pump(String? title) => pumpKit(
            tester,
            _slot(
              NfRailFrame(
                title: title,
                end: NfRailEndKind.page,
                inset: _sides,
                child: const _Skeletons(),
              ),
            ),
            preset: preset,
            direction: direction,
          );
          await pump(_title);
          final titleAt = _corner(tester, find.text(_title), direction);
          final titleLine = tester.getCenter(find.text(_title)).dy;
          final cardAt = _corner(tester, _skeleton, direction);
          await pump(null);
          final bar = find.byWidgetPredicate(
            (w) => w is NfSkeleton && w.height == null,
          );
          expect(
            [
              _corner(tester, bar, direction).dx,
              tester.getCenter(bar).dy,
              tester.getSize(bar).width,
              _corner(tester, _skeleton, direction),
            ],
            [
              titleAt.dx,
              moreOrLessEquals(titleLine, epsilon: .5),
              tester.getSize(_skeleton).width * 1.25,
              cardAt,
            ],
            reason: why,
          );
          expect(_heard(tester), isEmpty, reason: why);
        }
      }
      handle.dispose();
    },
  );

  testWidgets(
    "a message lies where the cards' art would, in text-2, over small buttons side by side",
    (tester) async {
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.desktop,
        FormFactorPreset.tv,
      ]) {
        for (final direction in TextDirection.values) {
          final why = '${preset.name} ${direction.name}';
          await pumpKit(
            tester,
            _slot(_rail(NfRailEndKind.page, inset: _sides)),
            preset: preset,
            direction: direction,
          );
          final title = _corner(tester, find.text(_title), direction);
          final art = _corner(tester, _skeleton, direction);
          await pumpKit(
            tester,
            _slot(
              const NfRailFrame.message(
                id: 'row',
                title: _title,
                end: NfRailEndKind.page,
                inset: _sides,
                message: _message,
                action: NfAction(label: 'Verify', onPressed: _none),
                secondAction: NfAction(label: 'Retry', onPressed: _none),
              ),
            ),
            preset: preset,
            direction: direction,
          );
          expect(tester.takeException(), isNull, reason: why);
          expect(
            [
              _corner(tester, find.text(_title), direction),
              _corner(tester, find.text(_message), direction),
              tester.widget<Text>(find.text(_message)).style!.color,
            ],
            [title, art, const Color(0xFFABABAB)],
            reason: why,
          );
          final buttons = [
            for (final label in ['Verify', 'Retry'])
              find.widgetWithText(NfButton, label),
          ];
          expect(
            [
              for (final button in buttons)
                (
                  tester.widget<NfButton>(button).size,
                  tester.widget<NfButton>(button).style,
                ),
            ],
            [
              (NfButtonSize.s, NfButtonStyle.tonal),
              (NfButtonSize.s, NfButtonStyle.tonal),
            ],
            reason: why,
          );
          final first = tester.getRect(buttons.first);
          final second = tester.getRect(buttons.last);
          expect(
            [
              first.top - tester.getRect(find.text(_message)).bottom,
              _corner(tester, buttons.first, direction).dx,
              direction == TextDirection.ltr
                  ? second.left - first.right
                  : first.left - second.right,
              second.top,
            ],
            [12, art.dx, 12, first.top],
            reason: why,
          );
        }
      }
    },
  );

  testWidgets(
    'its buttons are one row of stops under its id, which the arrows walk and OK presses; with none it is no stop',
    (tester) async {
      final pressed = <String>[];
      Widget page(NfAction? action, NfAction? secondAction) => Column(
        children: [
          const NfButton(
            label: 'Above',
            onPressed: _none,
            stopId: 'above',
            autofocus: true,
          ),
          SizedBox(
            height: 240,
            child: NfRailFrame.message(
              id: 'row',
              title: _title,
              end: NfRailEndKind.page,
              message: _message,
              action: action,
              secondAction: secondAction,
            ),
          ),
          const NfButton(label: 'Below', onPressed: _none, stopId: 'below'),
        ],
      );
      await pumpKit(
        tester,
        page(
          NfAction(
            label: 'Verify',
            onPressed: () => pressed.add('verify'),
            stopId: 'row.verify',
          ),
          NfAction(label: 'Retry', onPressed: () => pressed.add('retry')),
        ),
        preset: FormFactorPreset.tv,
      );
      final group = tester.widget<FocusGroup>(
        find.descendant(of: _frame, matching: find.byType(FocusGroup)),
      );
      expect([group.id, group.kind], ['row', FocusGroupKind.row]);
      expectFocus('above');
      await press(tester, 'D');
      expectFocus('row.verify');
      await press(tester, 'O R');
      expectFocus('row.1');
      await press(tester, 'O');
      expect(pressed, ['verify', 'retry']);
      await press(tester, 'D');
      expectFocus('below');
      await pumpKit(tester, page(null, null), preset: FormFactorPreset.tv);
      expect(
        find.descendant(of: _frame, matching: find.byType(FocusGroup)),
        findsNothing,
      );
      expectFocus('above');
      await press(tester, 'D');
      expectFocus('below');
    },
  );

  testWidgets(
    "a screen reader hears its title as a heading, the message, and each button with the row's name",
    (tester) async {
      final handle = tester.ensureSemantics();
      await pumpKit(
        tester,
        _slot(
          const NfRailFrame.message(
            id: 'row',
            title: 'Nimbus',
            tag: 'SkyStream',
            end: NfRailEndKind.page,
            message: _message,
            action: NfAction(label: 'Verify', onPressed: _none),
            secondAction: NfAction(label: 'Retry', onPressed: _none),
          ),
        ),
      );
      expect(_heard(tester), [
        'Nimbus, SkyStream',
        _message,
        'Verify, Nimbus, SkyStream',
        'Retry, Nimbus, SkyStream',
      ]);
      expect(
        tester.getSemantics(find.text('Nimbus')),
        isSemantics(label: 'Nimbus, SkyStream', isHeader: true),
      );
      expect(
        tester.getSemantics(find.widgetWithText(NfButton, 'Retry')),
        isSemantics(isButton: true, hasTapAction: true),
      );
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      handle.dispose();
    },
  );

  testWidgets(
    'on a narrow phone at 200 % text its buttons go under each other; the text is two lines at most, from gutter to gutter, and gives way first in a low slot',
    (tester) async {
      const long =
          'This list needs a check in your browser before it can show its '
          'titles here, and that check has run out.';
      for (final direction in TextDirection.values) {
        for (final (art, captionLines, lines) in [
          (NfRailArt.poster, 2, 2),
          // Too low for two lines over two buttons.
          (NfRailArt.wide, 1, 1),
        ]) {
          final why = '${art.name} ${direction.name}';
          await pumpKit(
            tester,
            _slot(
              const NfRailFrame.message(
                id: 'row',
                title: _title,
                end: NfRailEndKind.none,
                inset: _sides,
                message: long,
                action: NfAction(label: 'Open the check', onPressed: _none),
                secondAction: NfAction(label: 'Try again', onPressed: _none),
              ),
              end: NfRailEndKind.none,
              art: art,
              captionLines: captionLines,
              width: 320,
            ),
            direction: direction,
            textScale: 2,
          );
          expect(tester.takeException(), isNull, reason: why);
          final frame = tester.getRect(_frame);
          final first = tester.getRect(find.byType(NfButton).first);
          final second = tester.getRect(find.byType(NfButton).last);
          expect(second.top, greaterThanOrEqualTo(first.bottom), reason: why);
          final said = tester.getRect(find.text(long));
          for (final part in [first, second, said]) {
            expect(frame.intersect(part), part, reason: why);
          }
          // The gutter is 20 dp here, inside the page's insets.
          final (start, end) = direction == TextDirection.ltr
              ? (said.left - frame.left, frame.right - said.right)
              : (frame.right - said.right, said.left - frame.left);
          expect([start, end], [30 + 20, 12 + 20], reason: why);
          final text = tester.renderObject<RenderParagraph>(find.text(long));
          expect(
            [text.didExceedMaxLines, text.size.height],
            // Its line is 44 dp at 200 %.
            [isTrue, lines == 2 ? 88.0 : allOf(greaterThan(0), lessThan(88))],
            reason: why,
          );
        }
      }
    },
  );

  test('a second action comes after a first', () {
    NfRailFrame frame({NfAction? action, NfAction? secondAction}) =>
        NfRailFrame.message(
          id: 'row',
          title: _title,
          end: NfRailEndKind.page,
          message: _message,
          action: action,
          secondAction: secondAction,
        );
    const retry = NfAction(label: 'Retry', onPressed: _none);
    expect(frame, returnsNormally);
    expect(() => frame(action: retry), returnsNormally);
    expect(() => frame(secondAction: retry), throwsAssertionError);
  });

  kitGolden(
    'nf_rail_frame',
    () => const _Specimen(),
  ); // a row that failed, with two buttons, over one that loads

  testWidgets(
    'the golden specimen is drawn on every preset, in both directions, inside the window, and rests',
    (tester) async {
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.desktop,
        FormFactorPreset.tv,
      ]) {
        for (final direction in TextDirection.values) {
          final why = '${preset.name} ${direction.name}';
          final shot = await pumpSpecimen(
            tester,
            const _Specimen(),
            preset: preset,
            direction: direction,
          );
          expect(tester.takeException(), isNull, reason: why);
          expect(_frame, findsNWidgets(2), reason: why);
          final window =
              tester.view.physicalSize / tester.view.devicePixelRatio;
          expect(
            (Offset.zero & window).intersect(tester.getRect(shot)),
            tester.getRect(shot),
            reason: why,
          );
          await tester.binding.delayed(const Duration(seconds: 2));
          expect(tester.binding.hasScheduledFrame, isFalse, reason: why);
        }
      }
    },
  );
}

/// The golden's specimen: a row that failed, with a message and two buttons,
/// over a row that loads under its title and its tag, each as high as a rail
/// of posters.
class _Specimen extends StatelessWidget {
  const _Specimen();

  @override
  Widget build(BuildContext context) {
    final height = NfRail.heightOf(
      context,
      art: NfRailArt.poster,
      end: NfRailEndKind.page,
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: height,
          child: const NfRailFrame.message(
            id: 'golden.failed',
            title: 'Popular movies',
            end: NfRailEndKind.page,
            message: _message,
            action: NfAction(label: 'Verify', onPressed: _none),
            secondAction: NfAction(label: 'Retry', onPressed: _none),
          ),
        ),
        SizedBox(
          height: height,
          child: const NfRailFrame(
            title: 'Nimbus',
            tag: 'SkyStream',
            end: NfRailEndKind.page,
            child: _Skeletons(),
          ),
        ),
      ],
    );
  }
}
