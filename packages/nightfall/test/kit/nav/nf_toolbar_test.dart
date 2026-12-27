import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';

import '../../support/kit_harness.dart';
import '../../support/media_rows.dart' show rowWidth;
import '../../support/probes.dart';

// The toolbar over the downloads, at rest and while several are being picked.

const phone = FormFactorPreset.phonePortrait;
const tablet = FormFactorPreset.tabletPortrait;
const desktop = FormFactorPreset.desktop;
const tv = FormFactorPreset.tv;

NfToolbarAction pause([VoidCallback? onPressed]) => NfToolbarAction(
  id: 'pause',
  icon: NfIcons.pause,
  label: 'Pause all',
  glyphIsEnough: true,
  onPressed: onPressed ?? () {},
);
NfToolbarAction resume([VoidCallback? onPressed]) => NfToolbarAction(
  id: 'resume',
  icon: NfIcons.play,
  label: 'Resume all',
  glyphIsEnough: true,
  onPressed: onPressed ?? () {},
);
NfToolbarAction select([VoidCallback? onPressed]) => NfToolbarAction(
  id: 'select',
  icon: NfIcons.select,
  label: 'Select',
  onPressed: onPressed ?? () {},
);
NfToolbar queue({
  String title = 'Download queue',
  List<NfToolbarAction>? actions,
}) => NfToolbar(
  id: 'queue',
  icon: NfIcons.library,
  title: title,
  actions: actions ?? [pause(), resume(), select()],
);
NfToolbar selecting({
  String count = '3 selected',
  VoidCallback? onClose,
  VoidCallback? onDelete,
}) => NfToolbar.selecting(
  id: 'queue',
  count: count,
  closeLabel: 'Stop selecting',
  onClose: onClose ?? () {},
  actions: [
    NfToolbarAction(
      id: 'delete',
      icon: NfIcons.trash,
      label: 'Delete selected',
      danger: true,
      glyphIsEnough: true,
      onPressed: onDelete ?? () {},
    ),
  ],
);

final Finder toolbar = find.byType(NfToolbar);

/// The button called [label], whether the label shows or not.
Finder button(String label) => find.byWidgetPredicate(
  (w) =>
      (w is NfButton && w.label == label) ||
      (w is NfIconButton && w.tooltip == label),
  description: 'the button "$label"',
);
Finder surface(String label) => find.descendant(
  of: button(label),
  matching: find.byKey(const ValueKey('nf.surface')),
);

void main() {
  /// Pumps [child] at the top of [preset]'s page, as wide as its rows or
  /// [width] wide, which may be wider than the window.
  Future<void> bar(
    WidgetTester tester,
    Widget child, {
    FormFactorPreset preset = phone,
    double? width,
    double textScale = 1,
    TextDirection direction = TextDirection.ltr,
  }) => pumpKit(
    tester,
    Align(
      alignment: Alignment.topLeft,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SizedBox(width: width ?? rowWidth(preset), child: child),
      ),
    ),
    preset: preset,
    textScale: textScale,
    direction: direction,
  );
  Rect at(WidgetTester tester, Finder f) =>
      tester.getRect(f).shift(-tester.getTopLeft(toolbar));
  RenderParagraph text(WidgetTester tester, String text) =>
      tester.renderObject<RenderParagraph>(find.text(text));

  group('look', () {
    testWidgets(
      'the glyph, the title at 600 and the tonal buttons lie on one line, on the edges of the rows under it, on each device',
      (tester) async {
        for (final (preset, height, padding, glyph, lead, size, gap) in [
          (phone, 48.0, 10.0, 20.0, 8.0, 15.0, 8.0),
          (tablet, 48.0, 10.0, 20.0, 8.0, 16.0, 8.0),
          (desktop, 48.0, 10.0, 20.0, 8.0, 16.0, 8.0),
          (tv, 30.0, 7.5, 14.0, 6.0, 12.0, 12.0),
        ]) {
          final reason = preset.name;
          await bar(tester, queue(), preset: preset);
          expect(tester.getSize(toolbar).height, height, reason: reason);
          final icon = tester.widget<Icon>(find.byIcon(NfIcons.library));
          expect(icon.size, glyph, reason: reason);
          expectColor(icon.color!, 0xFFABABAB, reason: reason);
          expect(
            at(tester, find.byIcon(NfIcons.library)).left,
            padding,
            reason: reason,
          );
          final title = tester.widget<Text>(find.text('Download queue'));
          expect(title.style!.fontSize, size, reason: reason);
          expect(title.style!.fontWeight, FontWeight.w600, reason: reason);
          expectColor(title.style!.color!, 0xFFF5F5F5, reason: reason);
          expect(
            at(tester, find.text('Download queue')).left,
            padding + glyph + lead,
            reason: reason,
          );
          final buttons = [
            for (final label in ['Pause all', 'Resume all', 'Select'])
              at(tester, surface(label)),
          ];
          expect(
            buttons.last.right,
            closeTo(tester.getSize(toolbar).width - padding, .001),
            reason: reason,
          );
          for (var i = 0; i < 3; i++) {
            expect(buttons[i].height, preset == tv ? 30 : 40, reason: reason);
            expect(buttons[i].center.dy, height / 2, reason: reason);
            if (i > 0) {
              expect(
                buttons[i].left - buttons[i - 1].right,
                closeTo(gap, .001),
                reason: reason,
              );
            }
          }
          for (final label in ['Pause all', 'Resume all', 'Select']) {
            expect(
              surfaceColor(tester, button(label)),
              const Color(0xFF232323),
              reason: '$reason $label',
            );
          }
        }
      },
    );

    testWidgets(
      'while selecting it has × in the glyph\'s place, without a fill and on a TV tonal, the number as its title, and a red Delete with its label or without',
      (tester) async {
        for (final (preset, padding, disc, lead) in [
          (phone, 10.0, 40.0, 8.0),
          (tablet, 10.0, 40.0, 8.0),
          (desktop, 10.0, 40.0, 8.0),
          (tv, 7.5, 30.0, 6.0),
        ]) {
          final reason = preset.name;
          for (final width in [900.0, 200.0]) {
            await bar(tester, selecting(), preset: preset, width: width);
            final close = at(tester, surface('Stop selecting'));
            expect(close.left, padding, reason: reason);
            expect(close.size, Size.square(disc), reason: reason);
            expect(
              surfaceColor(tester, button('Stop selecting')),
              preset == tv ? const Color(0xFF232323) : null,
              reason: reason,
            );
            expect(
              at(tester, find.text('3 selected')).left,
              padding + disc + lead,
              reason: reason,
            );
            expect(
              tester.widget(button('Delete selected')),
              width == 900 ? isA<NfButton>() : isA<NfIconButton>(),
              reason: reason,
            );
            expect(
              at(tester, surface('Delete selected')).right,
              closeTo(width - padding, .001),
              reason: reason,
            );
            expectColor(
              surfaceColor(tester, button('Delete selected'))!,
              0x24FF5D5D,
              reason: reason,
            );
            expectColor(
              tester.widget<Icon>(find.byIcon(NfIcons.trash)).color!,
              0xFFFF8A8A,
              reason: reason,
            );
          }
        }
      },
    );
  });

  group('labels', () {
    testWidgets(
      'show while all fits beside the whole title; first those whose glyph is enough go, then all, at the exact width, and the title is cut last',
      (tester) async {
        for (final (preset, scale) in [
          (phone, 1.0),
          (phone, 2.0),
          (desktop, 1.0),
          (desktop, 1.5),
          (tv, 1.0),
        ]) {
          for (final direction in TextDirection.values) {
            Future<void> wide(double width) => bar(
              tester,
              queue(),
              preset: preset,
              width: width,
              textScale: scale,
              direction: direction,
            );
            await wide(3000);
            final onTv = preset == tv;
            final disc = onTv ? 30.0 : 40.0, gap = onTv ? 12.0 : 8.0;
            final before =
                2 * (onTv ? 7.5 : 10) +
                (onTv ? 14 + 6 : 20 + 8) +
                text(
                  tester,
                  'Download queue',
                ).getMaxIntrinsicWidth(double.infinity) +
                3 * gap;
            final [first, second, third] = [
              for (final label in ['Pause all', 'Resume all', 'Select'])
                tester.getSize(surface(label)).width,
            ];
            final all = before + first + second + third;
            final some = before + 2 * disc + third;
            final none = before + 3 * disc;
            for (final (width, labels, whole) in [
              (all, ['Pause all', 'Resume all', 'Select'], true),
              (all - .5, ['Select'], true),
              (some, ['Select'], true),
              (some - .5, <String>[], true),
              (none, <String>[], true),
              // A large title goes on in a second line first.
              (none - 20, <String>[], scale >= 1.5),
            ]) {
              await wide(width);
              final reason =
                  '${preset.name} $scale ${direction.name} $width of '
                  '$all, $some, $none';
              expect(tester.takeException(), isNull, reason: reason);
              expect(
                [
                  for (final b in tester.widgetList<NfButton>(
                    find.byType(NfButton),
                  ))
                    b.label,
                ],
                labels,
                reason: reason,
              );
              expect(
                find.byType(NfIconButton),
                findsNWidgets(3 - labels.length),
                reason: reason,
              );
              expect(
                text(tester, 'Download queue').didExceedMaxLines,
                !whole,
                reason: reason,
              );
            }
          }
        }
      },
    );

    testWidgets(
      'nothing overflows at 200 %, in Hindi and Kannada, both ways, at the width of each window: a title too long is cut and never runs into a button',
      (tester) async {
        for (final (title, labels) in [
          ('Download queue ' * 20, ['Pause all', 'Resume all', 'Select']),
          ('डाउनलोड की कतार', ['सभी रोकें', 'सभी फिर से शुरू करें', 'चुनें']),
          (
            'ಡೌನ್‌ಲೋಡ್ ಸರತಿ',
            ['ಎಲ್ಲವನ್ನೂ ವಿರಾಮಗೊಳಿಸಿ', 'ಎಲ್ಲವನ್ನೂ ಮುಂದುವರಿಸಿ', 'ಆಯ್ಕೆಮಾಡಿ'],
          ),
        ]) {
          for (final preset in FormFactorPreset.values) {
            for (final scale in [1.0, 2.0]) {
              for (final direction in TextDirection.values) {
                await bar(
                  tester,
                  queue(
                    title: title,
                    actions: [
                      for (final (i, label) in labels.indexed)
                        NfToolbarAction(
                          id: '$i',
                          icon: NfIcons.pause,
                          label: label,
                          glyphIsEnough: i < 2,
                          onPressed: () {},
                        ),
                    ],
                  ),
                  preset: preset,
                  textScale: scale,
                  direction: direction,
                );
                final reason =
                    '${labels.first} ${preset.name} $scale ${direction.name}';
                expect(tester.takeException(), isNull, reason: reason);
                final box = tester.getRect(toolbar);
                final name = tester.getRect(find.text(title));
                final words = tester.renderObject<RenderParagraph>(
                  find.descendant(
                    of: find.text(title),
                    matching: find.byType(RichText),
                  ),
                );
                expect(
                  words.textSize.height,
                  lessThanOrEqualTo(words.size.height + .001),
                  reason: '$reason: its line is whole',
                );
                for (final label in labels) {
                  final it = tester.getRect(surface(label));
                  expect(it.overlaps(name), isFalse, reason: reason);
                  expect(
                    it.left >= box.left - .001 && it.right <= box.right + .001,
                    isTrue,
                    reason: '$reason $it in $box',
                  );
                }
              }
            }
          }
        }
      },
    );

    testWidgets(
      'with large text a title that has no room in a line takes a second one, and the bar grows with it',
      (tester) async {
        for (final direction in TextDirection.values) {
          for (final (scale, title) in [
            (1.0, 'Download queue ' * 5),
            (2.0, 'Download queue'),
          ]) {
            await bar(
              tester,
              queue(title: title),
              preset: phone,
              width: 360,
              textScale: scale,
              direction: direction,
            );
            final reason = '$scale ${direction.name}';
            final isLarge = scale == 2;
            expect(
              text(tester, title).didExceedMaxLines,
              !isLarge,
              reason: reason,
            );
            expect(
              tester.getSize(toolbar).height,
              isLarge ? greaterThan(60) : 48,
              reason: reason,
            );
            expect(tester.takeException(), isNull, reason: reason);
          }
        }
      },
    );

    testWidgets(
      'a lost label is still the button\'s name and its tooltip, and the button acts the same',
      (tester) async {
        final handle = tester.ensureSemantics();
        final pressed = <String>[];
        for (final width in [1000.0, 320.0]) {
          pressed.clear();
          await bar(
            tester,
            queue(
              actions: [
                pause(() => pressed.add('pause')),
                resume(() => pressed.add('resume')),
                select(() => pressed.add('select')),
              ],
            ),
            preset: desktop,
            width: width,
          );
          expect(
            find.byType(NfIconButton),
            findsNWidgets(width == 1000 ? 0 : 3),
          );
          for (final label in ['Pause all', 'Resume all', 'Select']) {
            expect(
              tester.getSemantics(button(label)),
              isSemantics(label: label, isButton: true, hasTapAction: true),
            );
            await tester.tap(button(label));
          }
          expect(pressed, ['pause', 'resume', 'select']);
        }
        await hover(tester, button('Pause all'));
        await tester.pump(const Duration(milliseconds: 600));
        expect(find.text('Pause all'), findsOneWidget);
        handle.dispose();
      },
    );
  });

  testWidgets(
    'its buttons are one row for the keys, entered on the first and then on the one that had focus last, and Up and Down leave it',
    (tester) async {
      for (final direction in TextDirection.values) {
        final (end, start) = direction == TextDirection.ltr
            ? ('R', 'L')
            : ('L', 'R');
        await pumpKit(
          tester,
          FocusGroup(
            id: 'page',
            kind: FocusGroupKind.panel,
            child: Column(
              children: [
                NfButton(
                  label: 'Above',
                  onPressed: () {},
                  stopId: 'above',
                  autofocus: true,
                ),
                queue(),
                NfButton(label: 'Below', onPressed: () {}, stopId: 'below'),
              ],
            ),
          ),
          preset: tv,
          direction: direction,
        );
        for (final (key, stop) in [
          ('D', 'queue.pause'),
          (end, 'queue.resume'),
          (end, 'queue.select'),
          (end, 'queue.select'),
          ('D', 'below'),
          ('U', 'queue.select'),
          (start, 'queue.resume'),
          (start, 'queue.pause'),
          ('U', 'above'),
          ('D', 'queue.pause'),
        ]) {
          await press(tester, key);
          expectFocus(stop);
        }
      }
    },
  );

  testWidgets(
    'as its actions come and go the keys follow the line, and focus goes to what stands in the place of a button that went',
    (tester) async {
      final running = ValueNotifier(true), paused = ValueNotifier(false);
      addTearDown(running.dispose);
      addTearDown(paused.dispose);
      await bar(
        tester,
        ListenableBuilder(
          listenable: Listenable.merge([running, paused]),
          builder: (_, _) => queue(
            actions: [
              if (running.value) pause(() => running.value = false),
              if (paused.value) resume(),
              select(),
            ],
          ),
        ),
        preset: tv,
      );
      await press(tester, 'D');
      expectFocus('queue.pause');
      // One comes in between.
      paused.value = true;
      await tester.pump();
      for (final (key, stop) in [
        ('R', 'queue.resume'),
        ('R', 'queue.select'),
        ('L', 'queue.resume'),
        ('L', 'queue.pause'),
      ]) {
        await press(tester, key);
        expectFocus(stop);
      }
      // The one with focus goes.
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expect(button('Pause all'), findsNothing);
      expectFocus('queue.resume');
    },
  );

  testWidgets('a button keeps focus as its label goes and comes back', (
    tester,
  ) async {
    final count = ValueNotifier('9 selected');
    addTearDown(count.dispose);
    Widget picked(String count) => NfToolbar.selecting(
      id: 'queue',
      count: count,
      closeLabel: 'Stop selecting',
      onClose: () {},
      actions: [
        NfToolbarAction(
          id: 'all',
          icon: NfIcons.select,
          label: 'Select all',
          onPressed: () {},
        ),
      ],
    );
    await bar(
      tester,
      ValueListenableBuilder(
        valueListenable: count,
        builder: (_, count, _) => picked(count),
      ),
      preset: tv,
      width: 220,
    );
    await press(tester, 'DR');
    expectFocus('queue.all');
    for (final (next, label) in [
      ('9 selected', true),
      ('128 of 1024 selected', false),
      ('9 selected', true),
    ]) {
      count.value = next;
      await tester.pumpAndSettle();
      expect(
        find.byType(NfButton),
        label ? findsOneWidget : findsNothing,
        reason: next,
      );
      expectFocus('queue.all');
    }
  });

  group('a button that keeps its label', () {
    NfToolbar picked({
      bool stacked = false,
      String all = 'All 2,400',
      String unwatched = 'Unwatched',
      bool saves = false,
    }) => NfToolbar.selecting(
      id: 'queue',
      count: '128 selected',
      closeLabel: 'Stop selecting',
      onClose: () {},
      stacked: stacked,
      actions: [
        NfToolbarAction(
          id: 'all',
          icon: NfIcons.select,
          label: all,
          keepsLabel: true,
          onPressed: () {},
        ),
        NfToolbarAction(
          id: 'watched',
          icon: NfIcons.eye,
          label: 'Watched',
          onPressed: () {},
        ),
        NfToolbarAction(
          id: 'unwatched',
          icon: NfIcons.eyeOff,
          label: unwatched,
          onPressed: () {},
        ),
        if (saves)
          NfToolbarAction(
            id: 'download',
            icon: NfIcons.download,
            label: 'Download',
            glyphIsEnough: true,
            onPressed: () {},
          ),
      ],
    );

    bool isCut(WidgetTester tester, String text) => tester
        .renderObject<RenderParagraph>(
          find.descendant(of: find.text(text), matching: find.byType(RichText)),
        )
        .didExceedMaxLines;

    testWidgets('has it when the others have lost theirs, on one line', (
      tester,
    ) async {
      await bar(tester, picked(), preset: phone, width: 340);
      expect(find.text('All 2,400'), findsOneWidget);
      expect(isCut(tester, 'All 2,400'), isFalse);
      expect(find.text('Watched'), findsNothing);
      expect(button('Watched'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('stacked it lies beside the title, and the others share the '
        'line under it', (tester) async {
      await bar(tester, picked(stacked: true), preset: phone, width: 360);
      final close = tester.getRect(button('Stop selecting'));
      final [all, watched, unwatched] = [
        for (final label in ['All 2,400', 'Watched', 'Unwatched'])
          tester.getRect(button(label)),
      ];
      expect(all.center.dy, close.center.dy);
      expect(watched.top, greaterThanOrEqualTo(all.bottom));
      expect(watched.center.dy, unwatched.center.dy);
      expect(watched.width, closeTo(unwatched.width, .01));
      expect(tester.getSize(toolbar).height, 96);
      for (final text in ['128 selected', 'All 2,400', 'Watched']) {
        expect(isCut(tester, text), isFalse, reason: text);
      }
    });

    testWidgets('stacked, one whose glyph is enough gives its words up where '
        'the line has no room for all, and stands at its end', (tester) async {
      await bar(
        tester,
        picked(stacked: true, saves: true),
        preset: phone,
        width: 360,
      );
      final [watched, unwatched, download, all] = [
        for (final label in ['Watched', 'Unwatched', 'Download', 'All 2,400'])
          tester.getRect(button(label)),
      ];
      expect(find.text('Download'), findsNothing);
      expect(tester.getSize(toolbar).height, 96);
      expect(download.center.dy, watched.center.dy);
      expect(download.shortestSide, greaterThanOrEqualTo(48));
      expect(watched.width, closeTo(unwatched.width, .01));
      expect(unwatched.right, lessThanOrEqualTo(download.left));
      // What is drawn of it ends where the line above does.
      expect(download.right - 4, closeTo(all.right, .01));
      for (final text in ['Watched', 'Unwatched']) {
        expect(isCut(tester, text), isFalse, reason: text);
      }

      await bar(
        tester,
        picked(stacked: true, saves: true),
        preset: phone,
        width: 590,
      );
      expect(find.text('Download'), findsOneWidget);
      expect(tester.getSize(toolbar).height, 96);
    });

    testWidgets('stacked they take as few lines as their words need, and keep '
        'them where a glyph alone saves none', (tester) async {
      await bar(
        tester,
        picked(stacked: true, saves: true),
        preset: phone,
        width: 320,
      );
      final [watched, unwatched, download] = [
        for (final label in ['Watched', 'Unwatched', 'Download'])
          tester.getRect(button(label)),
      ];
      expect(tester.getSize(toolbar).height, 144);
      expect(watched.center.dy, unwatched.center.dy);
      expect(download.top, greaterThanOrEqualTo(watched.bottom));
      expect(download.left, watched.left);
      expect(download.right, closeTo(unwatched.right, .01));
      for (final text in ['All 2,400', 'Watched', 'Unwatched', 'Download']) {
        expect(isCut(tester, text), isFalse, reason: text);
      }
    });

    testWidgets('stacked, a word too long for half of the line has what it '
        'needs', (tester) async {
      await bar(
        tester,
        picked(stacked: true, unwatched: 'Not watched at all'),
        preset: phone,
        width: 360,
      );
      final [short, long] = [
        for (final label in ['Watched', 'Not watched at all'])
          tester.getRect(button(label)),
      ];
      expect(tester.getSize(toolbar).height, 96);
      expect(short.center.dy, long.center.dy);
      expect(long.width, greaterThan(short.width));
      for (final text in ['Watched', 'Not watched at all']) {
        expect(isCut(tester, text), isFalse, reason: text);
      }
    });

    for (final (width, saves) in [
      (320.0, false),
      (360.0, false),
      (320.0, true),
      (360.0, true),
    ]) {
      testWidgets('stacked it is whole at twice the text size, $width wide'
          '${saves ? ', with Download' : ''}', (tester) async {
        await bar(
          tester,
          picked(stacked: true, saves: saves),
          preset: phone,
          width: width,
          textScale: 2,
        );
        expect(tester.takeException(), isNull);
        for (final text in [
          'All 2,400',
          'Watched',
          'Unwatched',
          if (saves) 'Download',
        ]) {
          expect(isCut(tester, text), isFalse, reason: text);
        }
      });
    }

    testWidgets('stacked the keys go along its lines and between them', (
      tester,
    ) async {
      await bar(tester, picked(stacked: true), preset: phone, width: 360);
      await tabTo(tester, 'queue.close', max: 4);
      for (final (key, stop) in [
        ('R', 'queue.all'),
        ('D', 'queue.unwatched'),
        ('L', 'queue.watched'),
        ('U', 'queue.close'),
      ]) {
        await press(tester, key);
        expectFocus(stop);
      }
    });
  });

  testWidgets('while selecting the × is the first stop, and closes', (
    tester,
  ) async {
    var closed = 0, deleted = 0;
    await bar(
      tester,
      selecting(onClose: () => closed++, onDelete: () => deleted++),
      preset: tv,
    );
    await press(tester, 'D');
    expectFocus('queue.close');
    await press(tester, 'O');
    await press(tester, 'R');
    expectFocus('queue.delete');
    await press(tester, 'O');
    expect([closed, deleted], [1, 1]);
  });

  testWidgets('while selecting it is entered on the action it names, whatever '
      'had the focus last', (tester) async {
    Widget page(String entry) => FocusGroup(
      id: 'page',
      kind: FocusGroupKind.list,
      child: Column(
        children: [
          NfToolbar.selecting(
            id: 'queue',
            count: '3 selected',
            closeLabel: 'Stop selecting',
            onClose: () {},
            entry: entry,
            actions: [select(), pause()],
          ),
          const TestStop('row', autofocus: true),
        ],
      ),
    );
    await pumpKit(tester, page('select'), preset: tv);
    expectFocus('row');
    await press(tester, 'U');
    expectFocus('queue.select');
    await press(tester, 'R');
    expectFocus('queue.pause');
    await press(tester, 'DU');
    expectFocus('queue.select');
  });

  testWidgets('an action that a press turns off keeps the focus where it says '
      'so, and a second press does nothing', (tester) async {
    var presses = 0;
    late StateSetter set;
    VoidCallback? all = () => presses++;
    await pumpKit(
      tester,
      StatefulBuilder(
        builder: (context, setState) {
          set = setState;
          return NfToolbar.selecting(
            id: 'queue',
            count: '3 selected',
            closeLabel: 'Stop selecting',
            onClose: () {},
            stacked: true,
            actions: [
              NfToolbarAction(
                id: 'all',
                icon: NfIcons.select,
                label: 'Select all',
                keepsLabel: true,
                focusableWhenOff: true,
                onPressed: all,
              ),
              pause(() => presses += 100),
            ],
          );
        },
      ),
      preset: tv,
    );
    await press(tester, 'DR');
    expectFocus('queue.all');
    await press(tester, 'O');
    set(() => all = null);
    await tester.pump();
    expectFocus('queue.all');
    await press(tester, 'O');
    expect(presses, 1);
    // It lies beside the count, and the others on the line under it.
    await press(tester, 'D');
    expectFocus('queue.pause');
    await press(tester, 'U');
    expectFocus('queue.all');
  });

  testWidgets('an action with nothing to do is off, and no key stops at it', (
    tester,
  ) async {
    await bar(
      tester,
      queue(
        actions: [
          pause(),
          const NfToolbarAction(
            id: 'resume',
            icon: NfIcons.play,
            label: 'Resume all',
            onPressed: null,
          ),
          select(),
        ],
      ),
      preset: tv,
    );
    await press(tester, 'DR');
    expectFocus('queue.select');
  });

  testWidgets(
    'a screen reader hears the title as a heading, the number as it changes, and each button by its name',
    (tester) async {
      final handle = tester.ensureSemantics();
      final count = ValueNotifier<String?>(null);
      addTearDown(count.dispose);
      await bar(
        tester,
        ValueListenableBuilder(
          valueListenable: count,
          builder: (_, count, _) =>
              count == null ? queue() : selecting(count: count),
        ),
      );
      Iterable<String> heard() => tester.semantics
          .simulatedAccessibilityTraversal()
          .map((node) => node.label);
      expect(heard(), ['Download queue', 'Pause all', 'Resume all', 'Select']);
      expect(
        tester.getSemantics(find.text('Download queue')),
        isSemantics(label: 'Download queue', isHeader: true),
      );
      for (final next in ['1 selected', '2 selected']) {
        count.value = next;
        await tester.pump();
        expect(
          tester.getSemantics(find.text(next)),
          isSemantics(label: next, isHeader: true, isLiveRegion: true),
        );
        expect(heard(), ['Stop selecting', next, 'Delete selected']);
      }
      handle.dispose();
    },
  );

  testWidgets('a toolbar at rest asks for no frame', (tester) async {
    for (final preset in FormFactorPreset.values) {
      for (final it in [queue(), selecting()]) {
        await bar(tester, it, preset: preset);
        await tester.pumpAndSettle();
        expect(tester.binding.hasScheduledFrame, isFalse, reason: preset.name);
      }
    }
  });

  kitGolden(
    'nf_toolbar',
    () => Builder(
      builder: (context) {
        final width = MediaQuery.sizeOf(context).width;
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final it in [queue(), selecting()])
              for (final room in [width - 20, width / 2])
                SizedBox(width: room, child: it),
          ],
        );
      },
    ),
  );
}
