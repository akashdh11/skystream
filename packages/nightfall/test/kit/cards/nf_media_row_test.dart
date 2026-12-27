import 'dart:math' as math;
import 'dart:typed_data' show ByteData;

import 'package:flutter/foundation.dart' show precisionErrorTolerance;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:nightfall/src/tokens/nf_type.dart' show scaledLineHeight;
import 'package:sky_test/sky_test.dart';

import '../../flutter_test_config.dart' show findMaterialIconsFont;
import '../../support/kit_harness.dart';
import '../../support/media_rows.dart';
import '../../support/probes.dart';

const phone = FormFactorPreset.phonePortrait;
const tablet = FormFactorPreset.tabletPortrait;
const desktop = FormFactorPreset.desktop;
const tv = FormFactorPreset.tv;

final longTitle = 'Glass Harbor and the ' * 15;

const _more = NfMediaRowAction.more(order: 20, label: 'More options');

/// Where the box of [e] lies on the page.
Rect _rectOf(Element e) {
  final box = e.renderObject! as RenderBox;
  return box.localToGlobal(Offset.zero) & box.size;
}

void main() {
  NfMediaRow film({
    String title = 'Midnight Ferry',
    String? subtitle,
    NfMediaRowStatus? status = done,
    String? note,
    Widget? progress,
    List<NfMediaRowAction>? actions,
    NfCheckValue? check,
    VoidCallback? onTap,
    void Function(Offset? at)? onOptions,
    bool autofocus = false,
    Widget art = rowArt,
  }) => NfMediaRow(
    art: art,
    title: title,
    subtitle: subtitle,
    status: status,
    note: note,
    progress: progress,
    actions: actions ?? [playAction(), moreAction()],
    check: check,
    onTap: onTap ?? () {},
    onOptions: onOptions,
    stopId: 'film',
    autofocus: autofocus,
  );
  NfMediaRow episode({
    String title = 'S2 E4: Lantern Hill',
    NfMediaRowStatus? status = done,
    Widget? progress,
    List<NfMediaRowAction>? actions,
    NfCheckValue? check,
    bool autofocus = false,
  }) => NfMediaRow.compact(
    title: title,
    status: status,
    progress: progress,
    actions: actions ?? [playAction(), moreAction()],
    check: check,
    onTap: () {},
    stopId: 'episode',
    autofocus: autofocus,
  );
  NfMediaRow show({
    bool expanded = false,
    VoidCallback? onExpand,
    VoidCallback? onTap,
    NfCheckValue? check,
    List<NfMediaRowAction>? actions,
  }) => NfMediaRow(
    art: rowArt,
    title: 'Kettle & Crow',
    status: const NfMediaRowStatus(
      icon: NfIcons.library,
      text: '3 episodes · 1 done',
    ),
    note: '4.1 GB',
    actions: actions ?? [moreAction()],
    expanded: expanded,
    onExpand: onExpand ?? () {},
    expandLabel: expanded ? 'Close' : 'Open',
    check: check,
    onTap: onTap ?? () {},
    stopId: 'show',
  );
  const progress = NfMediaRowProgress(
    value: .42,
    caption: '0.8 of 1.9 GB',
    percent: '42%',
  );

  /// Pumps [row] at the top of [preset]'s page.
  Future<void> one(
    WidgetTester tester,
    Widget row, {
    FormFactorPreset preset = phone,
    TextDirection direction = TextDirection.ltr,
    double textScale = 1,
    bool reduceMotion = false,
  }) => pumpKit(
    tester,
    rowPage(preset, [row]),
    preset: preset,
    direction: direction,
    textScale: textScale,
    reduceMotion: reduceMotion,
  );

  /// Where [f] lies in the row's box, from its start and its top.
  Rect at(WidgetTester tester, Finder f) =>
      tester.getRect(f).shift(-tester.getTopLeft(rowBox()));

  Finder disc(String label) => find.byWidgetPredicate(
    (w) => w is NfIconButton && w.tooltip == label,
    description: 'the disc "$label"',
  );
  Finder surface(Finder button) =>
      find.descendant(of: button, matching: part('nf.surface'));

  /// Whether the ring round the art shows.
  bool artRing(WidgetTester tester) => tester
      .widgetList<NfFocusRing>(
        find.ancestor(of: rowArtBox(), matching: find.byType(NfFocusRing)),
      )
      .any((ring) => ring.visible);

  group('sizes', () {
    testWidgets(
      'the art, the text beside it, the discs and the bar lie where the board has them, on each device',
      (tester) async {
        for (final (preset, art, padding, space, size, gap, extent) in [
          (phone, const Size(64, 96), 10.0, 14.0, 40.0, 8.0, 126.0),
          (tablet, const Size(72, 108), 10.0, 14.0, 40.0, 8.0, 138.0),
          (desktop, const Size(72, 108), 10.0, 14.0, 40.0, 8.0, 138.0),
          (tv, const Size(48, 72), 7.5, 10.5, 30.0, 12.0, 93.0),
        ]) {
          final reason = preset.name;
          await one(tester, film(progress: progress), preset: preset);
          final width = rowWidth(preset);
          expect(
            tester.getSize(find.byType(NfMediaRow)),
            Size(width, extent),
            reason: reason,
          );
          final box = Offset.zero & tester.getSize(rowBox());
          final artAt = at(tester, rowArtBox());
          expect(artAt.size, art, reason: reason);
          expect(artAt.left, padding, reason: reason);
          expect(artAt.center.dy, box.center.dy, reason: reason);
          // The bar and its caption, under text and actions both.
          final start = padding + art.width + space;
          final end = width - padding;
          final slot = at(tester, rowSlot());
          expect([slot.left, slot.right], [start, end], reason: reason);
          final bar = at(tester, find.byType(NfProgressBar));
          expect([bar.left, bar.right], [start, end], reason: reason);
          expect(bar.top, slot.top, reason: reason);
          // The last disc's edge is the content's, and the text ends before
          // the first.
          final play = at(tester, surface(disc('Play'))),
              more = at(tester, surface(disc('More options')));
          expect(
            [play.size, more.size],
            [Size.square(size), Size.square(size)],
            reason: reason,
          );
          expect(more.right, end, reason: reason);
          expect(more.left - play.right, gap, reason: reason);
          final lines = at(tester, rowLines());
          expect(lines.left, start, reason: reason);
          expect(
            lines.right,
            play.left - (preset == tv ? 9 : 12),
            reason: reason,
          );
          // Text and discs share their middle, and with the bar under them the
          // middle of the art.
          expect(play.center.dy, closeTo(lines.center.dy, .5), reason: reason);
          expect(
            math.max(lines.bottom, play.bottom) + (preset == tv ? 6 : 8),
            closeTo(slot.top, .5),
            reason: reason,
          );
          expect(
            (math.min(lines.top, play.top) + slot.bottom) / 2,
            closeTo(artAt.center.dy, .5),
            reason: reason,
          );
        }
      },
    );

    testWidgets(
      'without a bar the text lies in the middle of the art, and the discs beside it',
      (tester) async {
        for (final preset in [phone, tablet, desktop, tv]) {
          await one(tester, film(subtitle: 'S2 E5'), preset: preset);
          final middle = at(tester, rowArtBox()).center.dy;
          for (final f in [
            rowLines(),
            disc('Play'),
            disc('More options'),
            rowBox(),
          ]) {
            expect(
              at(tester, f).center.dy,
              closeTo(middle, .01),
              reason: '${preset.name} $f',
            );
          }
        }
      },
    );

    testWidgets(
      'an episode: its line runs through the gap, at 24 and then 14 to the text; the row ends where the others end',
      (tester) async {
        for (final (preset, line, hair, space, padding, extent, gap) in [
          (phone, 24.0, 1.0, 14.0, 10.0, 64.0, 4.0),
          (tablet, 24.0, 1.0, 14.0, 10.0, 66.0, 4.0),
          (desktop, 24.0, 1.0, 14.0, 10.0, 66.0, 4.0),
          (tv, 18.0, .75, 10.5, 7.5, 50.0, 3.0),
        ]) {
          for (final direction in TextDirection.values) {
            final reason = '${preset.name} ${direction.name}';
            await pumpKit(
              tester,
              rowPage(preset, [
                episode(),
                NfMediaRow.compact(
                  title: 'S2 E5: The Ash Road',
                  status: done,
                  actions: [playAction()],
                  onTap: () {},
                  stopId: 'next',
                ),
              ]),
              preset: preset,
              direction: direction,
            );
            final rows = find.byType(NfMediaRow);
            final whole = tester.getRect(rows.first);
            expect(whole.height, extent, reason: reason);
            final ltr = direction == TextDirection.ltr;
            double from(double x) => ltr ? x - whole.left : whole.right - x;
            double start(Rect r) => from(ltr ? r.left : r.right);
            double end(Rect r) => from(ltr ? r.right : r.left);
            final content = padding + line + hair + space;
            final box = tester.getRect(rowBox(rows.first));
            expect(
              [start(box), end(box), whole.bottom - box.bottom],
              [content - padding, whole.width, gap],
              reason: reason,
            );
            expect(
              start(tester.getRect(rowLines(rows.first))),
              content,
              reason: reason,
            );
            // The line, unbroken from one row to the next.
            final lines = [
              for (final f in [rows.first, rows.last])
                tester.getRect(part('nf.line', f)),
            ];
            expect(
              [start(lines[0]), end(lines[0])],
              [padding + line, padding + line + hair],
              reason: reason,
            );
            expect(
              [lines[0].top, lines[0].bottom, lines[1].bottom],
              [whole.top, lines[1].top, tester.getRect(rows.last).bottom],
              reason: reason,
            );
          }
        }
        expect(rowArtBox(), findsNothing);
      },
    );

    testWidgets(
      'extentOf is what a row takes, and all it holds fits, for every combination at 100, 150 and 200 % on each preset',
      (tester) async {
        for (final preset in FormFactorPreset.values) {
          for (final scale in [1.0, 1.5, 2.0]) {
            final combinations = <Widget>[];
            final expected = <double>[];
            final tokens = NfTokens.forDevice(preset.device);
            // A TV's text never grows.
            final scaler = TextScaler.linear(preset.isTv ? 1 : scale);
            for (var bits = 0; bits < 128; bits++) {
              final compact = bits & 1 != 0,
                  subtitle = bits & 2 != 0,
                  note = bits & 4 != 0,
                  bar = bits & 8 != 0,
                  actions = bits & 16 != 0;
              final lines = bits ~/ 32;
              const sentence =
                  "Can't reach its folder. Is the card or drive connected? "
                  'Then plug it in again and wait for a moment, please.';
              final status = lines == 0
                  ? null
                  : NfMediaRowStatus(
                      icon: NfIcons.alert,
                      text: sentence * 4,
                      detail: '1.9 GB',
                      lines: lines,
                    );
              final does = [
                if (actions) playAction(),
                if (actions) moreAction(),
              ];
              combinations.add(
                compact
                    ? NfMediaRow.compact(
                        title: longTitle,
                        subtitle: subtitle ? longTitle : null,
                        status: status,
                        note: note ? longTitle : null,
                        progress: bar ? progress : null,
                        actions: does,
                        onTap: () {},
                        stopId: 'row$bits',
                      )
                    : NfMediaRow(
                        art: rowArt,
                        title: longTitle,
                        subtitle: subtitle ? longTitle : null,
                        status: status,
                        note: note ? longTitle : null,
                        progress: bar ? progress : null,
                        actions: does,
                        onTap: () {},
                        stopId: 'row$bits',
                      ),
              );
              expected.add(
                NfMediaRow.extentOf(
                  tokens: tokens,
                  scaler: scaler,
                  window: WindowClass.forWidth(preset.logicalSize.width),
                  compact: compact,
                  subtitle: subtitle,
                  statusLines: lines,
                  note: note,
                  progress: bar,
                  actions: actions,
                ),
              );
            }
            await pumpKit(
              tester,
              rowPage(preset, combinations),
              preset: preset,
              textScale: scale,
            );
            expect(tester.takeException(), isNull);
            final sizes = tokens.sizes;
            final rows = find.byType(NfMediaRow).evaluate().toList();
            for (final (i, row) in rows.indexed) {
              final reason = '${preset.name} ${(scale * 100).round()} % $i';
              expect(row.widget, same(combinations[i]), reason: reason);
              expect(row.size!.height, expected[i], reason: reason);
              // One walk of the row finds its parts: a hundred and twenty-eight
              // rows are too many for a finder each.
              final parts = <String, Rect>{};
              final buttons = <Rect>[];
              void walk(Element e, {bool button = false}) {
                final key = e.widget.key;
                if (key is ValueKey<String>) {
                  final rect = _rectOf(e);
                  if (button && key.value == 'nf.surface') {
                    buttons.add(rect);
                  } else {
                    parts.putIfAbsent(key.value, () => rect);
                  }
                }
                final inside = button || e.widget is NfIconButton;
                e.visitChildren((child) => walk(child, button: inside));
              }

              walk(row);
              // They lie, each full, one under the other inside the padding,
              // and leave no more over than the art, a disc or a tap target
              // asks for.
              final box = parts['nf.row']!.deflate(sizes.mediaRowPadding);
              final lines = parts['nf.lines']!;
              final slot = parts['nf.progress'], art = parts['nf.art'];
              expect(buttons, hasLength(i & 16 != 0 ? 2 : 0), reason: reason);
              for (final part in [lines, ...buttons, ?slot]) {
                expect(
                  part.top,
                  greaterThanOrEqualTo(box.top - 1),
                  reason: reason,
                );
                expect(
                  part.bottom,
                  lessThanOrEqualTo(box.bottom + 1),
                  reason: reason,
                );
              }
              if (slot != null) {
                for (final part in [lines, ...buttons]) {
                  expect(
                    slot.top,
                    greaterThanOrEqualTo(part.bottom),
                    reason: reason,
                  );
                }
              }
              final stacked =
                  buttons.isNotEmpty && buttons.first.top >= lines.bottom;
              expect(
                stacked,
                buttons.isNotEmpty &&
                    scale >= 1.5 &&
                    preset.logicalSize.width < 600,
                reason: reason,
              );
              // Over the actions the text and the art share their middle.
              final all = [lines, ...buttons, ?slot, ?art];
              final used =
                  all.map((p) => p.bottom).reduce(math.max) -
                  all.map((p) => p.top).reduce(math.min);
              final least = math.max(
                art?.height ?? 0,
                sizes.touchTarget - 2 * sizes.mediaRowPadding,
              );
              if (used > least + 1) {
                // The disc lies in the middle of its 48 dp target.
                final slack = stacked && slot == null ? 4 : 0;
                expect(box.height, closeTo(used + slack, 1), reason: reason);
              }
            }
          }
        }
      },
    );

    testWidgets(
      'statusLinesOf is how many lines the row draws: for each kind of row, with its actions, at every width, text scale and direction',
      (tester) async {
        const reason = 'This drive can hold no files larger than four GB';
        NfMediaRowStatus says(String text, {String? detail, int lines = 1}) =>
            NfMediaRowStatus(
              icon: NfIcons.alert,
              text: text,
              detail: detail,
              lines: lines,
            );
        // Each as it is, and while somebody is picking.
        final kinds =
            <(String, NfMediaRow Function(NfMediaRowStatus, NfCheckValue?))>[
              ('film', (it, check) => film(status: it, check: check)),
              for (final actions in [
                [retryAction(), moreAction()],
                [moreAction()],
                <NfMediaRowAction>[],
              ])
                (
                  'film with ${actions.length}',
                  (it, check) =>
                      film(status: it, check: check, actions: actions),
                ),
              (
                'episode',
                (it, check) => episode(
                  status: it,
                  check: check,
                  actions: [retryAction(), moreAction()],
                ),
              ),
              (
                'show',
                (it, check) => NfMediaRow(
                  art: rowArt,
                  title: 'Show',
                  status: it,
                  check: check,
                  actions: [moreAction()],
                  expanded: false,
                  onExpand: () {},
                  expandLabel: 'Open',
                  onTap: () {},
                  stopId: 'show',
                ),
              ),
            ];
        final seen = <int>{};
        for (final (preset, narrower) in [
          (phone, 0.0),
          (phone, 30.0),
          (tablet, 0.0),
          (tablet, 340.0),
          (desktop, 700.0),
          (tv, 500.0),
        ]) {
          final width = rowWidth(preset) - narrower;
          for (final scale in [1.0, 1.3, 2.0]) {
            for (final direction in TextDirection.values) {
              for (final (name, row) in kinds) {
                for (final (text, detail) in [
                  ('Paused', null),
                  ('Completed', '888.8 GB'),
                  ('Failed', reason),
                  ('$reason, and $reason', '1.9 GB'),
                  // A word longer than some lines: broken, it can take fewer
                  // lines in the less room.
                  ('24 afleveringen · 3 klaar · 12 mislukt', null),
                ]) {
                  final why =
                      '$name on ${preset.name} $width wide at $scale '
                      '${direction.name}: $text';
                  final [whole, picking] = [
                    for (final check in [null, NfCheckValue.off])
                      row(
                        says(
                          text,
                          detail: detail,
                          lines: NfMediaRowStatus.mostLines,
                        ),
                        check,
                      ),
                  ];
                  late int lines;
                  await pumpKit(
                    tester,
                    Align(
                      alignment: Alignment.topCenter,
                      child: SizedBox(
                        width: width,
                        child: Builder(
                          builder: (context) {
                            lines = NfMediaRow.statusLinesOf(
                              context,
                              says(text, detail: detail),
                              width: width,
                              compact: whole.art == null,
                              actions: whole.actions,
                              expands: whole.expanded != null,
                            );
                            return SingleChildScrollView(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [whole, picking],
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                    preset: preset,
                    direction: direction,
                    textScale: scale,
                  );
                  final type = NfTokens.forDevice(preset.device).typography;
                  final line = scaledLineHeight(
                    TextScaler.linear(preset.isTv ? 1 : scale),
                    type.caption,
                  );
                  final drawn = [
                    for (final it in tester.renderObjectList<RenderParagraph>(
                      find.textContaining(text, findRichText: true),
                    ))
                      (it.size.height / line).round(),
                  ];
                  expect(drawn, hasLength(2), reason: why);
                  expect(lines, drawn.reduce(math.max), reason: why);
                  seen.add(lines);
                }
              }
            }
          }
        }
        expect(seen, containsAll([1, 2, 3, 4, 5]));
      },
    );

    test('extentOf in numbers, for the rows of the board', () {
      double of(
        DeviceClass device, {
        WindowClass window = WindowClass.large,
        double scale = 1,
        bool compact = false,
        bool subtitle = false,
        int statusLines = 1,
        bool note = false,
        bool progress = false,
        bool actions = true,
      }) => NfMediaRow.extentOf(
        tokens: NfTokens.forDevice(device),
        scaler: TextScaler.linear(scale),
        window: window,
        compact: compact,
        subtitle: subtitle,
        statusLines: statusLines,
        note: note,
        progress: progress,
        actions: actions,
      );
      List<double> row(DeviceClass device, WindowClass window) => [
        of(device, window: window),
        of(device, window: window, subtitle: true, progress: true),
        of(device, window: window, note: true),
        of(device, window: window, compact: true),
        of(device, window: window, compact: true, progress: true),
      ];
      expect(row(DeviceClass.phone, WindowClass.compact), [
        // The art, 96, between 10 and 10, and 8 to the next row.
        124.0,
        // 22 + 4 + 18 + 4 + 16, 8, and the bar's 26.
        126.0,
        124.0,
        // A disc, 40, between 10 and 10, and 4.
        64.0,
        98.0,
      ]);
      // On a phone three lines of why it failed cost a film's row nothing, with
      // two lines of title or with one and its episode: 44 + 4 + 48, and
      // 22 + 4 + 18 + 4 + 48.
      for (final subtitle in [false, true]) {
        expect(
          of(
            DeviceClass.phone,
            window: WindowClass.compact,
            subtitle: subtitle,
            statusLines: 3,
          ),
          124,
        );
      }
      expect(row(DeviceClass.tablet, WindowClass.medium), [
        138.0,
        138.0,
        138.0,
        66.0,
        102.0,
      ]);
      expect(
        row(DeviceClass.desktop, WindowClass.large),
        row(DeviceClass.tablet, WindowClass.medium),
      );
      expect(row(DeviceClass.tv, WindowClass.expanded), [
        93.0,
        101.5,
        93.0,
        50.0,
        77.5,
      ]);
      // An episode with a title alone is still 48 dp to press, and on a TV as
      // high as its line, 15, between 7.5 and 7.5.
      double title(DeviceClass device) =>
          of(device, compact: true, statusLines: 0, actions: false);
      expect(title(DeviceClass.phone), 48 + 4);
      expect(title(DeviceClass.tv), 15 + 15 + 3);
    });

    testWidgets(
      'in a compact window a title without a second line may take two, and an episode keeps one',
      (tester) async {
        for (final (preset, two) in [
          (phone, true),
          (FormFactorPreset.desktopNarrow, true),
          (tablet, false),
          (tv, false),
        ]) {
          Future<int> linesOf(Widget row) async {
            await one(tester, row, preset: preset);
            final text = tester.renderObject<RenderParagraph>(
              find.text(longTitle),
            );
            return (text.size.height / text.getMaxIntrinsicHeight(9999))
                .round();
          }

          final reason = preset.name;
          expect(
            await linesOf(film(title: longTitle)),
            two ? 2 : 1,
            reason: reason,
          );
          expect(
            await linesOf(film(title: longTitle, subtitle: 'S2 E5')),
            1,
            reason: reason,
          );
          expect(await linesOf(episode(title: longTitle)), 1, reason: reason);
        }
      },
    );
  });

  group('look', () {
    TextStyle style(WidgetTester tester, String text) {
      TextStyle? found;
      for (final p in tester.renderObjectList<RenderParagraph>(
        find.byType(RichText),
      )) {
        p.text.visitChildren((span) {
          if (span is TextSpan && (span.text ?? '').contains(text)) {
            found = (p.text.style ?? const TextStyle()).merge(span.style);
          }
          return true;
        });
      }
      return found!;
    }

    testWidgets(
      'the lines take the ramp\'s roles and the status its tone, on each device',
      (tester) async {
        for (final (preset, title, second, small) in [
          (phone, 15.0, 13.0, 12.0),
          (tablet, 16.0, 14.0, 13.0),
          (desktop, 16.0, 14.0, 13.0),
          (tv, 12.0, 11.0, 10.0),
        ]) {
          final onTv = preset == tv;
          await one(
            tester,
            film(
              subtitle: 'S2 E5: The Ash Road',
              note: '4.1 GB',
              progress: progress,
            ),
            preset: preset,
          );
          for (final (text, size, weight, color) in [
            (
              'Midnight Ferry',
              title,
              FontWeight.w600,
              onTv ? 0xFFCCCCCC : 0xFFF5F5F5,
            ),
            ('S2 E5', second, FontWeight.w400, onTv ? 0xFF808080 : 0xFFABABAB),
            ('Completed', small, FontWeight.w600, 0xFF3DD68C),
            ('1.9 GB', small, FontWeight.w500, 0xFF808080),
            ('4.1 GB', small, FontWeight.w500, 0xFF808080),
            ('0.8 of', small, FontWeight.w500, 0xFF808080),
            ('42%', small, FontWeight.w600, 0xFFABABAB),
          ]) {
            final it = style(tester, text);
            final reason = '${preset.name} $text';
            expect(it.fontSize, size, reason: reason);
            expect(it.fontWeight, weight, reason: reason);
            expectColor(it.color!, color, reason: reason);
          }
          for (final text in ['0.8 of', '42%']) {
            expect(
              style(tester, text).fontFeatures,
              contains(const FontFeature.tabularFigures()),
            );
          }
          // The status's glyph in its colour, before it.
          final glyph = tester.widget<Icon>(find.byIcon(NfIcons.check));
          expect(glyph.size, switch (preset) {
            phone => 14,
            tv => 11.5,
            _ => 15,
          });
          expectColor(glyph.color!, 0xFF3DD68C);
          for (final (status, color) in [
            (failed, 0xFFFF8A8A),
            (running, 0xFFABABAB),
          ]) {
            await one(tester, film(status: status), preset: preset);
            expectColor(style(tester, status.text).color!, color);
            await one(tester, episode(status: status), preset: preset);
            expectColor(style(tester, status.text).color!, color);
          }
          // An episode's title is the ramp's label.
          expect(style(tester, 'S2 E4').fontSize, second);
        }
      },
    );

    testWidgets(
      'off a TV the first action is tonal and the others have no fill, on a TV all are tonal; a destructive one is red',
      (tester) async {
        final three = [
          playAction(),
          moreAction(),
          NfMediaRowAction(
            id: 'gone',
            order: 30,
            icon: NfIcons.trash,
            label: 'Delete',
            danger: true,
            onPressed: () {},
          ),
        ];
        for (final preset in [phone, tablet, desktop, tv]) {
          await one(tester, film(actions: three), preset: preset);
          expect(
            [
              for (final label in ['Play', 'More options', 'Delete'])
                surfaceColor(tester, disc(label)),
            ],
            [
              const Color(0xFF232323),
              for (var i = 0; i < 2; i++)
                preset == tv ? const Color(0xFF232323) : null,
            ],
            reason: preset.name,
          );
          expectColor(
            tester
                .widget<Icon>(
                  find.descendant(
                    of: disc('Delete'),
                    matching: find.byType(Icon),
                  ),
                )
                .color!,
            0xFFFF8A8A,
          );
        }
        // One that stands alone and is no main action, as a ⋯ never is.
        for (final alone in [
          NfMediaRowAction(
            id: 'delete',
            order: 20,
            icon: NfIcons.trash,
            label: 'Delete',
            quiet: true,
            onPressed: () {},
          ),
          _more,
        ]) {
          for (final preset in [phone, tv]) {
            await one(
              tester,
              film(actions: [alone], onOptions: (_) {}),
              preset: preset,
            );
            expect(
              surfaceColor(tester, disc(alone.label)),
              preset == tv ? const Color(0xFF232323) : null,
              reason: '${alone.label} ${preset.name}',
            );
          }
        }
      },
    );

    testWidgets(
      'a labelled action shows its glyph alone when the text would keep less than two fifths of the line',
      (tester) async {
        final row = film(
          status: failed,
          actions: [retryAction(), moreAction()],
        );
        Future<void> wide(double width) => pumpKit(
          tester,
          Align(
            alignment: Alignment.topLeft,
            child: SizedBox(width: width, child: row),
          ),
          preset: tablet,
        );
        final labelled = find.widgetWithText(NfButton, 'Retry');
        await wide(rowWidth(tablet));
        expect(labelled, findsOneWidget);
        final retry = tester.getSize(labelled).width;
        // The line that text and actions share: past the art, inside the
        // padding. The text keeps what the actions and 12 leave.
        final least = (retry + 8 + 40 + 12) / (1 - 2 / 5);
        const before = 10.0 + 72 + 14, after = 10.0;
        await wide(before + least + after + .01);
        expect(labelled, findsOneWidget);
        expect(tester.getSize(rowLines()).width / least, closeTo(2 / 5, .001));
        // The label's edge, 8 to the disc after it, whose edge is the row's.
        expect(
          at(tester, surface(disc('More options'))).left -
              at(tester, surface(labelled)).right,
          closeTo(8, .01),
        );
        await wide(before + least + after - .5);
        expect(labelled, findsNothing);
        expect(disc('Retry'), findsOneWidget);
        expect(surfaceColor(tester, disc('Retry')), const Color(0xFF232323));
        // A TV has the room, and its Retry says so.
        await one(tester, row, preset: tv);
        expect(labelled, findsOneWidget);
        expect(
          at(tester, surface(disc('More options'))).left -
              at(tester, surface(labelled)).right,
          closeTo(12, .01),
        );
      },
    );

    testWidgets(
      "in a compact window a labelled action beside the text is its glyph, 48 dp to press and called by its label, and under large text it's the pill",
      (tester) async {
        final labelled = find.widgetWithText(NfButton, 'Retry');
        final actions = [retryAction(), moreAction()];
        for (final (preset, scale, pill) in [
          (phone, 1.0, false),
          (phone, 1.3, false),
          (FormFactorPreset.desktopNarrow, 1.0, false),
          (phone, 2.0, true),
          (tablet, 1.0, true),
        ]) {
          for (final row in [
            film(status: failed, actions: actions),
            episode(status: failed, actions: actions),
          ]) {
            final reason = '${preset.name} $scale ${row.stopId}';
            await one(tester, row, preset: preset, textScale: scale);
            expect(
              labelled,
              pill ? findsOneWidget : findsNothing,
              reason: reason,
            );
            expect(
              disc('Retry'),
              pill ? findsNothing : findsOneWidget,
              reason: reason,
            );
            if (pill) continue;
            final box = tester.getSize(disc('Retry'));
            expect(box.shortestSide, greaterThanOrEqualTo(48), reason: reason);
            expect(find.bySemanticsLabel('Retry'), findsOneWidget);
          }
        }
      },
    );

    testWidgets(
      'a show has a chevron at its end, up while it is open: a button off a TV and a picture on one',
      (tester) async {
        for (final preset in [phone, tablet, desktop, tv]) {
          for (final expanded in [false, true]) {
            final reason = '${preset.name} $expanded';
            var opened = 0, tapped = 0;
            await one(
              tester,
              show(
                expanded: expanded,
                onExpand: () => opened++,
                onTap: () => tapped++,
              ),
              preset: preset,
            );
            final glyph = find.byIcon(
              expanded ? NfIcons.chevronUp : NfIcons.chevronDown,
            );
            final icon = tester.widget<Icon>(glyph);
            expect(icon.size, preset == tv ? 15 : 20, reason: reason);
            expectColor(icon.color!, 0xFFABABAB, reason: reason);
            final box = at(tester, rowBox());
            final end = box.right - (preset == tv ? 7.5 : 10);
            expect(
              at(tester, glyph).center,
              offsetMoreOrLessEquals(
                Offset(end - (preset == tv ? 12 : 20), box.center.dy),
              ),
              reason: reason,
            );
            // The actions lie before it.
            expect(
              at(tester, surface(disc('More options'))).right,
              preset == tv ? end - 24 - 12 : end - 40 - 8,
              reason: reason,
            );
            await tester.tap(glyph, warnIfMissed: false);
            expect(
              [opened, tapped],
              preset == tv ? [0, 1] : [1, 0],
              reason: reason,
            );
          }
        }
      },
    );
  });

  group('states', () {
    testWidgets(
      'focus is the artwork\'s ring round the art alone, and round the whole of an episode; nothing fills or grows',
      (tester) async {
        for (final preset in [desktop, tv]) {
          await one(tester, film(autofocus: true), preset: preset);
          await press(tester, 'L');
          final ring = find.descendant(
            of: find.byType(NfMediaRow),
            matching: find.byWidgetPredicate(
              (w) => w is NfFocusRing && w.visible,
            ),
          );
          expect(ring, findsOneWidget, reason: preset.name);
          expect(
            tester.widget<NfFocusRing>(ring).placement,
            NfRingPlacement.artwork,
          );
          expect(tester.getRect(ring), tester.getRect(rowArtBox()));
          expect(surfaceColor(tester, rowBox()), isNull);
          expect(visualScale(tester, rowArtBox()), 1);
          // On an action the art's ring goes.
          await press(tester, 'R');
          expect(artRing(tester), isFalse);

          await one(tester, episode(autofocus: true), preset: preset);
          await press(tester, 'L');
          expect(tester.getRect(ring), tester.getRect(rowBox()));
          expect(
            tester.widget<NfFocusRing>(ring).shape,
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(preset == tv ? 12 : 16),
            ),
          );
          expect(surfaceColor(tester, rowBox()), isNull);
        }
      },
    );

    testWidgets(
      'a TV brightens the title and the second line with the row\'s focus, and not with an action\'s',
      (tester) async {
        await one(
          tester,
          film(subtitle: 'S2 E5', status: running, autofocus: true),
          preset: tv,
        );
        await tester.pumpAndSettle();
        Color? of(String text) =>
            tester.widget<Text>(find.textContaining(text)).style?.color;
        expectColor(of('Midnight Ferry')!, 0xFFF5F5F5);
        expectColor(of('S2 E5')!, 0xFFABABAB);
        await press(tester, 'R');
        await tester.pumpAndSettle();
        expectColor(of('Midnight Ferry')!, 0xFFCCCCCC);
        expectColor(of('S2 E5')!, 0xFF808080);
      },
    );

    testWidgets(
      'a pointer fills the whole row at 8 % and grows the art, and onto an action it keeps both',
      (tester) async {
        Color? note() =>
            tester.widget<Text>(find.textContaining('Alpha')).style?.color;
        for (final preset in [desktop, tablet]) {
          await one(tester, film(note: 'From Alpha'), preset: preset);
          expect(surfaceColor(tester, rowBox()), isNull);
          expectColor(note()!, 0xFF808080);
          for (final f in [
            rowLines(),
            disc('Play'),
            disc('More options'),
            rowArtBox(),
          ]) {
            await hover(tester, f);
            await tester.pumpAndSettle();
            expectColor(surfaceColor(tester, rowBox())!, 0x14F5F5F5);
            expect(visualScale(tester, rowArtBox()), 1.05, reason: '$f');
            // Its quietest words stand out from the brighter ground.
            expectColor(note()!, 0xFFABABAB);
          }
          expect(ringVisible(tester, find.byType(NfMediaRow)), isFalse);
          // Off the row again: the page's middle.
          await hover(tester, find.byType(ColoredBox).first);
          await tester.pumpAndSettle();
          expect(surfaceColor(tester, rowBox()), isNull);
          expect(visualScale(tester, rowArtBox()), 1);
        }
        await one(tester, film(), preset: desktop, reduceMotion: true);
        await hover(tester, disc('Play'));
        expectColor(surfaceColor(tester, rowBox())!, 0x14F5F5F5);
        expect(visualScale(tester, rowArtBox()), 1);
        // On a TV an air mouse gives the focused look, and nothing more.
        await one(tester, film(), preset: tv);
        await hover(tester, rowLines());
        await tester.pumpAndSettle();
        expect(artRing(tester), isTrue);
        expect(surfaceColor(tester, rowBox()), isNull);
        expect(visualScale(tester, rowArtBox()), 1);
      },
    );

    testWidgets(
      'an episode fills its own box alone under a pointer, and an open show with it stays as it is',
      (tester) async {
        await pumpKit(
          tester,
          rowPage(desktop, [show(expanded: true), episode()]),
          preset: desktop,
        );
        final rows = find.byType(NfMediaRow);
        await hover(tester, disc('Play'));
        expect(surfaceColor(tester, rowBox(rows.first)), isNull);
        expectColor(surfaceColor(tester, rowBox(rows.last))!, 0x14F5F5F5);
      },
    );

    testWidgets(
      'a press lays its layer on the whole row, not on the art alone',
      (tester) async {
        await one(tester, film(), preset: desktop);
        final body = find.byType(NfInteractive).first;
        expect(tester.getRect(body), tester.getRect(rowBox()));
        final ink = tester.widget<InkWell>(
          find.descendant(of: body, matching: find.byType(InkWell)).first,
        );
        expect(
          ink.customBorder,
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        );
        expectColor(
          ink.overlayColor!.resolve({WidgetState.pressed})!,
          0x1AF5F5F5,
        );
        expect(ink.overlayColor!.resolve({WidgetState.hovered})!.a, 0);
      },
    );
  });

  group('selecting', () {
    testWidgets(
      'the check stands in front, the actions go, the text takes their room, and the row keeps its height',
      (tester) async {
        for (final (preset, size, padding, space) in [
          (phone, 24.0, 10.0, 14.0),
          (desktop, 24.0, 10.0, 14.0),
          (tv, 18.0, 7.5, 10.5),
        ]) {
          for (final (row, art) in [
            (
              ({NfCheckValue? check}) => film(check: check, progress: progress),
              true,
            ),
            (({NfCheckValue? check}) => episode(check: check), false),
          ]) {
            final reason = '${preset.name} $art';
            await one(tester, row(), preset: preset);
            final height = tester.getSize(find.byType(NfMediaRow)).height;
            final middle = at(tester, rowLines()).center.dy;
            final slot = art ? at(tester, rowSlot()).top : 0.0;
            await one(tester, row(check: NfCheckValue.off), preset: preset);
            expect(
              tester.getSize(find.byType(NfMediaRow)).height,
              height,
              reason: reason,
            );
            final check = at(tester, find.byType(NfCheck));
            expect(check.size, Size.square(size), reason: reason);
            expect(check.left, padding, reason: reason);
            expect(check.center.dy, at(tester, rowBox()).center.dy);
            if (art) {
              expect(
                at(tester, rowArtBox()).left,
                padding + size + space,
                reason: reason,
              );
              expect(at(tester, rowSlot()).top, slot, reason: reason);
            }
            expect(find.byType(NfIconButton), findsNothing, reason: reason);
            expect(at(tester, rowLines()).center.dy, middle, reason: reason);
            expect(
              at(tester, rowLines()).right,
              at(tester, rowBox()).right - padding,
              reason: reason,
            );
          }
        }
      },
    );

    testWidgets(
      'a ticked row has the accent at 8 %, a mixed one and one that is not have none; a pointer adds its own',
      (tester) async {
        for (final preset in [phone, desktop, tv]) {
          for (final value in NfCheckValue.values) {
            await one(tester, film(check: value), preset: preset);
            final fill = surfaceColor(tester, rowBox());
            value == NfCheckValue.on
                ? expectColor(fill!, 0x14E6E6E6)
                : expect(fill, isNull, reason: value.name);
          }
        }
        await one(tester, film(check: NfCheckValue.on), preset: desktop);
        await hover(tester, rowLines());
        expect(surfaceColor(tester, rowBox())!.a, greaterThan(.12));
      },
    );

    testWidgets(
      'a partly ticked show still opens by its chevron, and the row ticks',
      (tester) async {
        for (final preset in [phone, desktop]) {
          var opened = 0, ticked = 0;
          await one(
            tester,
            show(
              check: NfCheckValue.mixed,
              onExpand: () => opened++,
              onTap: () => ticked++,
            ),
            preset: preset,
          );
          expect(
            tester.widget<NfCheck>(find.byType(NfCheck)).value,
            NfCheckValue.mixed,
          );
          expect(disc('More options'), findsNothing);
          await tester.tap(disc('Open'));
          expect([opened, ticked], [1, 0]);
          await tester.tap(rowLines(), warnIfMissed: false);
          expect([opened, ticked], [1, 1]);
        }
      },
    );

    testWidgets(
      'the art keeps its state when the check comes and goes, and when the row\'s parts change',
      (tester) async {
        final states = <State>{};
        final art = _StatefulArt(states.add);
        final row = ValueNotifier<Widget>(film(art: art));
        addTearDown(row.dispose);
        await pumpKit(
          tester,
          rowPage(phone, [
            ValueListenableBuilder(
              valueListenable: row,
              builder: (_, row, _) => row,
            ),
          ]),
        );
        for (final next in [
          film(art: art, check: NfCheckValue.off),
          film(art: art, check: NfCheckValue.on),
          film(art: art, status: failed, actions: [retryAction()]),
          film(art: art, progress: progress, actions: const []),
          film(art: art, subtitle: 'S2 E5', note: '4.1 GB'),
        ]) {
          row.value = next;
          await tester.pump();
        }
        expect(states, hasLength(1));
      },
    );
  });

  group('taps', () {
    testWidgets(
      'the 48 dp box round a disc is the action\'s, and all the rest is the row\'s',
      (tester) async {
        for (final preset in [phone, tablet, desktop]) {
          final log = <String>[];
          await one(
            tester,
            film(
              onTap: () => log.add('row'),
              actions: [
                playAction(() => log.add('play')),
                moreAction(() => log.add('more')),
              ],
            ),
            preset: preset,
          );
          final play = tester.getCenter(disc('Play')),
              more = tester.getCenter(disc('More options'));
          for (final (centre, name) in [(play, 'play'), (more, 'more')]) {
            for (final off in const [
              Offset.zero,
              Offset(-23.5, 0),
              Offset(23.5, 0),
              Offset(0, -23.5),
              Offset(0, 23.5),
              Offset(-22, 22),
            ]) {
              log.clear();
              await tester.tapAt(centre + off);
              await tester.pump(const Duration(milliseconds: 300));
              expect(log, [name], reason: '${preset.name} $name $off');
            }
          }
          final box = tester.getRect(rowBox());
          for (final spot in [
            box.topLeft + const Offset(4, 20),
            tester.getCenter(rowArtBox()),
            tester.getCenter(rowLines()),
            play - const Offset(24.5, 0),
            play + const Offset(0, 24.5),
            box.topRight + const Offset(-20, 4),
          ]) {
            log.clear();
            await tester.tapAt(spot);
            await tester.pump(const Duration(milliseconds: 300));
            expect(log, ['row'], reason: '${preset.name} $spot');
          }
        }
      },
    );
  });

  group('text', () {
    testWidgets(
      'large text: from 150 % in a compact window the actions stand under the text, which may take two lines each; wider, they stay beside it',
      (tester) async {
        for (final (preset, scale, under) in [
          // Android 14 makes 1.44 of a setting of 150 %, so the line is at 1.4.
          (phone, 1.35, false),
          (phone, 1.44, true),
          (phone, 1.5, true),
          (phone, 2.0, true),
          (FormFactorPreset.desktopNarrow, 2.0, true),
          (tablet, 2.0, false),
          (desktop, 2.0, false),
          (tv, 2.0, false),
        ]) {
          final reason = '${preset.name} $scale';
          await one(
            tester,
            film(title: longTitle, subtitle: longTitle, progress: progress),
            preset: preset,
            textScale: scale,
          );
          expect(tester.takeException(), isNull, reason: reason);
          final lines = at(tester, rowLines()),
              play = at(tester, surface(disc('Play'))),
              more = at(tester, surface(disc('More options')));
          expect(play.top >= lines.bottom, under, reason: reason);
          expect(
            more.right,
            at(tester, rowBox()).right - (preset == tv ? 7.5 : 10),
            reason: reason,
          );
          if (under) {
            expect(
              lines.right,
              at(tester, rowBox()).right - 10,
              reason: reason,
            );
            expect(at(tester, rowSlot()).top, greaterThan(play.bottom));
            expect(
              at(tester, rowArtBox()).center.dy,
              closeTo(lines.center.dy, .01),
              reason: reason,
            );
          }
          final texts = tester
              .renderObjectList<RenderParagraph>(find.text(longTitle))
              .toList();
          for (final text in texts) {
            final one = text.getMaxIntrinsicHeight(9999);
            expect(
              (text.size.height / one).round(),
              under ? 2 : 1,
              reason: reason,
            );
            expect(text.didExceedMaxLines, isTrue, reason: reason);
          }
        }
      },
    );

    testWidgets(
      'letters from a second font, as Hindi has them, are not cut at the foot of their lines',
      (tester) async {
        // Its letters stand lower than the kit's, as Kannada's do. It takes the
        // name of the font every style of the kit falls back on.
        await tester.runAsync(() async {
          final font = await findMaterialIconsFont()!.readAsBytes();
          final loader = FontLoader(NfFonts.fallback.first)
            ..addFont(Future.value(ByteData.sublistView(font)));
          await loader.load();
        });
        final letters = String.fromCharCode(NfIcons.check.codePoint) * 3;
        final text = List.filled(30, '$letters 2').join(' ');
        for (final preset in [phone, tablet, desktop, tv]) {
          for (final scale in [1.0, 1.15, 1.3, 1.5, 2.0]) {
            const probe = ValueKey('probe');
            await pumpKit(
              tester,
              SingleChildScrollView(
                child: Column(
                  children: [
                    Builder(
                      builder: (context) => Text(
                        text,
                        key: probe,
                        maxLines: 1,
                        style: context.nf.typography.body,
                      ),
                    ),
                    SizedBox(
                      width: 330,
                      child: Column(
                        children: [
                          NfToolbar(
                            id: 'bar',
                            icon: NfIcons.library,
                            title: text,
                          ),
                          NfMediaRow(
                            art: rowArt,
                            title: text,
                            status: NfMediaRowStatus(
                              icon: NfIcons.alert,
                              text: text,
                              tone: NfMediaRowTone.danger,
                              lines: 2,
                            ),
                            note: text,
                            progress: NfMediaRowProgress(
                              value: .4,
                              caption: text,
                              percent: '40 $letters',
                            ),
                            onTap: () {},
                            stopId: 'a',
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              preset: preset,
              textScale: scale,
            );
            final reason = '${preset.name} $scale';
            double natural(RenderParagraph p) => p
                .getDryLayout(BoxConstraints(maxWidth: p.constraints.maxWidth))
                .height;
            final plain = tester.renderObject<RenderParagraph>(
              find.descendant(
                of: find.byKey(probe),
                matching: find.byType(RichText),
              ),
            );
            // Without help such a line is too high for its box.
            expect(
              natural(plain),
              greaterThan(
                scaledLineHeight(plain.textScaler, plain.text.style!),
              ),
              reason: reason,
            );
            final texts = tester
                .renderObjectList<RenderParagraph>(find.byType(RichText))
                .where((p) => p != plain && p.text.toPlainText().contains(' 2'))
                .toList();
            expect(texts, hasLength(5), reason: reason);
            for (final p in texts) {
              expect(
                natural(p),
                lessThanOrEqualTo(p.size.height),
                reason: '$reason ${p.text.style!.fontSize}',
              );
            }
          }
        }
      },
    );

    testWidgets(
      '300 letters, Arabic, Hindi and Kannada at 100 and 200 %, both ways: nothing overflows and nothing runs into an action',
      (tester) async {
        for (final (title, second, state, retry) in [
          (longTitle, longTitle, "Can't reach its folder", 'Retry'),
          (
            'ميناء الزجاج والطريق الطويل إلى البيت القديم',
            'الموسم ٢ الحلقة ٥: طريق الرماد',
            'فشل التنزيل، تحقق من الاتصال بالشبكة',
            'إعادة المحاولة',
          ),
          (
            'काँच का बंदरगाह और घर तक का लंबा रास्ता',
            'सीज़न 2, एपिसोड 5: राख की सड़क',
            'फ़ाइल नहीं मिली। उसे हटाया या मिटाया गया है।',
            'फिर से कोशिश करें',
          ),
          (
            'ಗಾಜಿನ ಬಂದರು ಮತ್ತು ಮನೆಗೆ ಹೋಗುವ ಉದ್ದನೆಯ ದಾರಿ',
            'ಸೀಸನ್ 2, ಸಂಚಿಕೆ 5: ಬೂದಿಯ ರಸ್ತೆ',
            'ಫೈಲ್ ಸಿಗಲಿಲ್ಲ. ಅದನ್ನು ಸರಿಸಲಾಗಿದೆ ಅಥವಾ ಅಳಿಸಲಾಗಿದೆ.',
            'ಮತ್ತೆ ಪ್ರಯತ್ನಿಸಿ',
          ),
        ]) {
          for (final preset in [phone, tablet, desktop, tv]) {
            for (final scale in [1.0, 2.0]) {
              for (final direction in TextDirection.values) {
                final reason = '$retry ${preset.name} $scale ${direction.name}';
                final actions = [
                  NfMediaRowAction(
                    id: 'retry',
                    order: 10,
                    icon: NfIcons.refresh,
                    label: retry,
                    showLabel: true,
                    onPressed: () {},
                  ),
                  moreAction(),
                ];
                final status = NfMediaRowStatus(
                  icon: NfIcons.alert,
                  text: state,
                  detail: '1.9 GB',
                  tone: NfMediaRowTone.danger,
                  lines: 2,
                );
                await pumpKit(
                  tester,
                  rowPage(preset, [
                    NfMediaRow(
                      art: rowArt,
                      title: title,
                      subtitle: second,
                      status: status,
                      note: second,
                      progress: NfMediaRowProgress(
                        value: .4,
                        caption: '$state $state',
                        percent: '100 %',
                      ),
                      actions: actions,
                      onTap: () {},
                      stopId: 'a',
                    ),
                    NfMediaRow.compact(
                      title: title,
                      status: status,
                      actions: actions,
                      onTap: () {},
                      stopId: 'b',
                    ),
                  ]),
                  preset: preset,
                  direction: direction,
                  textScale: scale,
                );
                expect(tester.takeException(), isNull, reason: reason);
                for (final f in [
                  find.byType(NfMediaRow).first,
                  find.byType(NfMediaRow).last,
                ]) {
                  final lines = tester.getRect(rowLines(f));
                  final inside = tester
                      .getRect(rowBox(f))
                      .inflate(precisionErrorTolerance);
                  for (final e
                      in find
                          .descendant(
                            of: f,
                            matching: find.byWidgetPredicate(
                              (w) => w is NfIconButton || w is NfButton,
                            ),
                          )
                          .evaluate()) {
                    final button = tester.getRect(
                      surface(find.byWidget(e.widget)),
                    );
                    expect(button.overlaps(lines), isFalse, reason: reason);
                    expect(
                      inside.contains(button.topLeft) &&
                          inside.contains(button.bottomRight),
                      isTrue,
                      reason: '$reason $button in $inside',
                    );
                  }
                }
                // The percent is whole, and the caption gives way.
                final percent = tester.renderObject<RenderParagraph>(
                  find.text('100 %'),
                );
                expect(percent.didExceedMaxLines, isFalse, reason: reason);
                expect(
                  percent.size.width,
                  closeTo(percent.getMaxIntrinsicWidth(999), 1),
                  reason: reason,
                );
              }
            }
          }
        }
      },
    );

    testWidgets('right to left the row is mirrored', (tester) async {
      await one(
        tester,
        film(progress: progress, check: null),
        direction: TextDirection.rtl,
      );
      final box = tester.getRect(rowBox());
      expect(tester.getRect(rowArtBox()).right, box.right - 10);
      expect(tester.getRect(surface(disc('More options'))).left, box.left + 10);
      final bar = find.byType(NfProgressBar);
      expect(tester.getRect(bar).right, box.right - 88);
      final width = tester.getSize(bar).width;
      expect(
        bar,
        paints
          ..rrect()
          ..rrect(
            rrect: RRect.fromLTRBR(
              width * (1 - .42),
              0,
              width,
              4,
              const Radius.circular(2),
            ),
          ),
      );
    });
  });

  // A download with focus and its bar, one that failed, an open show and two of
  // its episodes; and while selecting, a ticked film with focus, a partly ticked
  // show, and a ticked episode over one that isn't.
  kitGolden('nf_media_row', () => const _Specimen());
  kitGolden('nf_media_row_selecting', () => const _Specimen(selecting: true));
}

/// The rows of CARD-13 on the page of the device, no higher than a TV's window.
class _Specimen extends StatelessWidget {
  const _Specimen({this.selecting = false});

  final bool selecting;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    return SizedBox(
      width:
          MediaQuery.sizeOf(context).width -
          2 * (tokens.spacing.gutter - tokens.sizes.mediaRowPadding),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: selecting ? _picked : _downloads,
      ),
    );
  }

  static List<Widget> get _downloads => [
    NfMediaRow(
      art: rowArt,
      title: 'Tidewater',
      subtitle: 'S1 E5: Slack Water',
      status: running,
      progress: const NfMediaRowProgress(
        value: .63,
        caption: '1.1 of 1.8 GB · 5.2 MB/s',
        percent: '63%',
      ),
      actions: [playAction(), _more],
      autofocus: true,
      onTap: () {},
      onOptions: (_) {},
      stopId: 'running',
    ),
    NfMediaRow(
      art: rowArt,
      title: 'Midnight Ferry',
      status: failed,
      actions: [retryAction(), _more],
      onTap: () {},
      onOptions: (_) {},
      stopId: 'failed',
    ),
    _show(),
    NfMediaRow.compact(
      title: 'S2 E4: Lantern Hill',
      status: done,
      actions: [playAction(), deleteAction()],
      onTap: () {},
      onOptions: (_) {},
      stopId: 'e4',
    ),
    NfMediaRow.compact(
      title: 'S2 E5: The Ash Road',
      status: running,
      progress: const NfMediaRowProgress(caption: '0.4 GB'),
      actions: [deleteAction()],
      onTap: () {},
      onOptions: (_) {},
      stopId: 'e5',
    ),
  ];

  static List<Widget> get _picked => [
    NfMediaRow(
      art: rowArt,
      title: 'Midnight Ferry',
      status: done,
      check: NfCheckValue.on,
      autofocus: true,
      onTap: () {},
      onOptions: (_) {},
      stopId: 'film',
    ),
    _show(check: NfCheckValue.mixed),
    for (final (title, check) in [
      ('S2 E4: Lantern Hill', NfCheckValue.on),
      ('S2 E5: The Ash Road', NfCheckValue.off),
    ])
      NfMediaRow.compact(
        title: title,
        status: done,
        check: check,
        onTap: () {},
        onOptions: (_) {},
        stopId: title,
      ),
  ];

  static Widget _show({NfCheckValue? check}) => NfMediaRow(
    art: rowArt,
    title: 'Kettle & Crow',
    status: const NfMediaRowStatus(
      icon: NfIcons.library,
      text: '2 episodes · 1 done',
    ),
    note: '4.1 GB',
    actions: const [_more],
    expanded: true,
    onExpand: () {},
    expandLabel: 'Hide the episodes',
    check: check,
    onTap: () {},
    onOptions: (_) {},
    stopId: 'show',
  );
}

class _StatefulArt extends StatefulWidget {
  const _StatefulArt(this.onState);

  final void Function(State state) onState;

  @override
  State<_StatefulArt> createState() => _StatefulArtState();
}

class _StatefulArtState extends State<_StatefulArt> {
  @override
  void initState() {
    super.initState();
    widget.onState(this);
  }

  @override
  Widget build(BuildContext context) => rowArt;
}
