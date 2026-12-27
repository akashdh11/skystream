import 'dart:async' show unawaited;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart' show RenderClipRect;
import 'package:flutter/semantics.dart' show SemanticsNode;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';

import '../support/kit_harness.dart';
import '../support/overlay_support.dart';

/// What the final review of 1C found in the overlays, and the backlog of 1C-17
/// and 1C-18, pinned: where a popover opens (1C Ruling 150), a surface whose
/// content brings its own scroll view and the presenters' options (Ruling 153),
/// a dialog's title in a short room (Ruling 156), a route named once (Ruling
/// 158), and the drag's slop, the popover's growth origin and the clip's reach
/// (1C-17 review; Ruling 132).
void main() {
  group('where a popover opens (1C Ruling 150)', () {
    for (final itemContext in [false, true]) {
      testWidgets(
        'the Menu key opens a card\'s menu under the card, with the ${itemContext ? 'lazy list\'s' : 'screen\'s'} context (P6)',
        (tester) async {
          await pumpKit(
            tester,
            _RailPage(itemContext: itemContext),
            preset: FormFactorPreset.desktop,
          );
          await tester.pumpAndSettle();
          await press(tester, 'R R R R R');
          await tester.pumpAndSettle();
          expect(focusedStopId(), 'r.4');
          // The box the card's focus is on, which the focus engine moves by.
          final card = FocusManager.instance.primaryFocus!.rect;
          await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
          await tester.pumpAndSettle();
          final menu = tester.getRect(find.byType(NfPopoverSurface));
          // Under the card, its start edge on the card's: not at the window's
          // corner (the screen's box) nor in its middle (a sliver has none).
          expect(menu.topLeft, card.bottomLeft);
        },
      );
    }

    // The wave's re-review, P6b (1C Ruling 161): TalkBack moves no input focus
    // of its own, and its long-press passes no point. The card takes input
    // focus first, settled, so the menu opens under it, whatever had focus
    // before: nothing, or the card a key left it on.
    for (final itemContext in [false, true]) {
      for (final keyFirst in [false, true]) {
        testWidgets(
          'tablet: a screen reader\'s long-press on card 5 opens its menu under it, ${keyFirst ? 'with focus left on card 2 by a key' : 'with nothing focused'}, with the ${itemContext ? 'lazy list\'s' : 'screen\'s'} context (P6b)',
          (tester) async {
            final handle = tester.ensureSemantics();
            await pumpKit(
              tester,
              _RailPage(itemContext: itemContext),
              preset: FormFactorPreset.tabletLandscape,
            );
            await tester.pumpAndSettle();
            if (keyFirst) {
              await press(tester, 'R R');
              await tester.pumpAndSettle();
              expect(focusedStopId(), 'r.1');
            } else {
              expect(focusedStopId(), isNull);
            }
            final card = tester
                .widget<FocusStop>(
                  find.byWidgetPredicate(
                    (w) => w is FocusStop && w.id == 'r.4',
                  ),
                )
                .focusNode
                .rect;
            // As TalkBack sends it: the long-press alone, no focus action.
            tester.semantics.longPress(find.semantics.byLabel('Title 4'));
            await tester.pumpAndSettle();
            expect(
              tester.getRect(find.byType(NfPopoverSurface)).topLeft,
              card.bottomLeft,
            );
            // The menu has focus, and gives it back to the card it opened
            // from.
            expect(focusedStopId(), 'menu.0');
            await tester.sendKeyEvent(LogicalKeyboardKey.escape);
            await tester.pumpAndSettle();
            expect(focusedStopId(), 'r.4');
            handle.dispose();
          },
        );
      }
    }

    testWidgets(
      'a button that passes its own box opens its menu under it, whatever has focus; a point beats a box',
      (tester) async {
        Rect? anchor;
        Offset? at;
        await pumpKit(
          tester,
          Builder(
            builder: (page) => Align(
              alignment: AlignmentDirectional.topStart,
              child: Padding(
                padding: const EdgeInsets.all(200),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 40,
                  children: [
                    NfButton(
                      label: 'Play',
                      stopId: 'play',
                      autofocus: true,
                      onPressed: () {},
                    ),
                    Builder(
                      builder: (more) => NfIconButton(
                        icon: NfIcons.more,
                        tooltip: 'More',
                        stopId: 'more',
                        onPressed: () {
                          final box = more.findRenderObject()! as RenderBox;
                          anchor = box.localToGlobal(Offset.zero) & box.size;
                          unawaited(
                            showNfMenu<int>(
                              page,
                              at: at,
                              anchor: anchor,
                              actions: const [
                                NfMenuAction(label: 'Details', value: 1),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          preset: FormFactorPreset.desktop,
        );
        await tester.pumpAndSettle();
        // A tap leaves focus on Play: the box passed in is the anchor, and the
        // control that has focus is not.
        await tester.tap(find.byType(NfIconButton));
        await tester.pumpAndSettle();
        expect(focusedStopId(), 'menu.0');
        expect(
          tester.getRect(find.byType(NfPopoverSurface)).topLeft,
          anchor!.bottomLeft,
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        // With a point too, the point wins: a pointer asked there.
        at = const Offset(700, 500);
        await tester.tap(find.byType(NfIconButton));
        await tester.pumpAndSettle();
        expect(tester.getRect(find.byType(NfPopoverSurface)).topLeft, at);
      },
    );

    testWidgets(
      'a control that has focus on another page is not the opener: the menu opens under the context\'s box',
      (tester) async {
        final chrome = FocusNode(debugLabel: 'chrome');
        addTearDown(chrome.dispose);
        late BuildContext card;
        await pumpKit(
          tester,
          Align(
            alignment: AlignmentDirectional.bottomEnd,
            child: Builder(
              builder: (context) {
                card = context;
                return const SizedBox(key: _content, width: 120, height: 80);
              },
            ),
          ),
          preset: FormFactorPreset.desktop,
          // A control outside the page, as the shell's chrome is.
          around: (navigator) => Column(
            children: [
              Focus(
                focusNode: chrome,
                child: const SizedBox(height: 40, width: 40),
              ),
              Expanded(child: navigator),
            ],
          ),
        );
        chrome.requestFocus();
        await tester.pump();
        expect(FocusManager.instance.primaryFocus, chrome);
        // A screen reader's long press passes no point.
        unawaited(
          showNfMenu<int>(
            card,
            actions: const [NfMenuAction(label: 'Details', value: 1)],
          ),
        );
        await tester.pumpAndSettle();
        final box = tester.getRect(find.byKey(_content));
        final menu = tester.getRect(find.byType(NfPopoverSurface));
        // No room under the box at the bottom of the window: above it, its
        // bottom edge on the box's top, and not under the chrome.
        expect(menu.bottom, box.top);
      },
    );

    testWidgets(
      'the popover grows from its anchor where the navigator sits below a title bar (1C-17 review)',
      (tester) async {
        await pumpKit(
          tester,
          Builder(
            builder: (page) => Align(
              alignment: AlignmentDirectional.topStart,
              child: Padding(
                padding: const EdgeInsetsDirectional.only(start: 300, top: 60),
                child: NfButton(
                  label: 'Open',
                  stopId: 'opener',
                  autofocus: true,
                  onPressed: () =>
                      unawaited(showNfPopover<void>(page, builder: body)),
                ),
              ),
            ),
          ),
          preset: FormFactorPreset.desktop,
          // The navigator 300 dp below the window's top, as under a tall
          // title bar: the overlay is not the window.
          around: (navigator) => Padding(
            padding: const EdgeInsetsDirectional.only(top: 300),
            child: navigator,
          ),
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pump();
        // The first frame of the entrance, at 96 %: the corner under the
        // opener is where it will rest, because the popover grows from there.
        await tester.pump(const Duration(milliseconds: 16));
        final growing = tester.getRect(find.byType(NfPopoverSurface)).topLeft;
        await tester.pumpAndSettle();
        final rest = tester.getRect(find.byType(NfPopoverSurface)).topLeft;
        expect((growing - rest).distance, lessThan(0.01));
      },
    );
  });

  group('a content that brings its own scroll view (1C Ruling 153)', () {
    for (final (name, preset, surface, open) in _lazyKinds) {
      testWidgets(
        '$name: a lazy list of 300 rows builds the rows that show, and scrolls (P1)',
        (tester) async {
          final built = <int>{};
          await openWith(
            tester,
            (c) => open(
              c,
              (_) => ListView.builder(
                itemCount: 300,
                itemBuilder: (_, i) {
                  built.add(i);
                  return SizedBox(height: 48, child: Text('Row $i'));
                },
              ),
            ),
            preset: preset,
          );
          expect(tester.takeException(), isNull);
          expect(find.text('Row 0'), findsOneWidget);
          expect(built.length, lessThan(40));
          // The surface is as tall as the room lets it be, and no taller.
          expect(
            tester.getSize(find.byType(surface)).height,
            lessThanOrEqualTo(preset.logicalSize.height),
          );
          await tester.drag(find.text('Row 2'), const Offset(0, -2000));
          await tester.pumpAndSettle();
          expect(built.length, lessThan(100));
          expect(find.text('Row 0'), findsNothing);
          expect(tester.takeException(), isNull);
        },
      );
    }

    testWidgets(
      'without a scroll view the content keeps the padding and the clip of the surface',
      (tester) async {
        for (final (name, preset, surface, open) in _lazyKinds) {
          ({Rect content, Rect clip}) read() => (
            content: tester.getRect(find.byKey(_content)),
            clip: _clipOf(tester, surface),
          );
          final rows = <({Rect content, Rect clip})>[];
          for (final scrollable in [true, false]) {
            await openWith(
              tester,
              (c) => open(
                c,
                (_) => const SizedBox(key: _content, height: 120),
                scrollable: scrollable,
              ),
              preset: preset,
            );
            rows.add(read());
          }
          // The same box for the content, and the same reach of the clip.
          expect(rows.last.content.topLeft, rows.first.content.topLeft);
          expect(rows.last.clip, rows.first.clip, reason: name);
        }
      },
    );

    testWidgets(
      'showNfAdaptive passes scrollable and dismissible on to the presenter it picks',
      (tester) async {
        await openWith(
          tester,
          (c) => showNfAdaptive<void>(
            c,
            intent: OverlayIntent.form,
            builder: body,
            title: 'Form',
            scrollable: false,
            dismissible: false,
          ),
          preset: FormFactorPreset.desktop,
        );
        final route =
            ModalRoute.of(tester.element(find.byType(NfDialogSurface)))!
                as NfOverlayRoute;
        expect([route.scrollable, route.dismissible], [false, false]);
        expect(
          tester
              .widget<NfDialogSurface>(find.byType(NfDialogSurface))
              .scrollable,
          isFalse,
        );
        // The scrim takes no tap: the dialog stays.
        await tester.tapAt(const Offset(10, 10));
        await tester.pumpAndSettle();
        expect(find.byType(NfDialogSurface), findsOneWidget);
      },
    );

    testWidgets(
      'showNfTvPanel takes dismissible: an air mouse\'s click on the scrim closes it, or does not',
      (tester) async {
        for (final dismissible in [true, false]) {
          await openWith(
            tester,
            (c) => showNfTvPanel<void>(
              c,
              builder: body,
              title: 'Panel',
              dismissible: dismissible,
            ),
            preset: FormFactorPreset.tv,
          );
          await tester.tapAt(const Offset(40, 270));
          await tester.pumpAndSettle();
          expect(
            find.byType(NfTvPanelSurface),
            dismissible ? findsNothing : findsOneWidget,
          );
        }
        // Back closes it either way.
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(find.byType(NfTvPanelSurface), findsNothing);
      },
    );

    testWidgets(
      'a dialog is 560 wide with its own padding, unless it is given both, as a small card gives the alert\'s',
      (tester) async {
        Future<(double, EdgeInsets)> measured({required bool card}) async {
          await openWith(
            tester,
            (c) => showNfDialog<void>(
              c,
              builder: (_) => const SizedBox(
                key: ValueKey('content'),
                width: double.infinity,
                height: 80,
              ),
              width: card ? c.nf.sizes.alertWidth : null,
              padding: card ? c.nf.sizes.alertPadding : null,
            ),
            preset: FormFactorPreset.desktop,
          );
          final dialog = tester.getRect(find.byType(NfDialogSurface));
          final content = tester.getRect(find.byKey(const ValueKey('content')));
          await tester.sendKeyEvent(LogicalKeyboardKey.escape);
          await tester.pumpAndSettle();
          return (
            dialog.width,
            EdgeInsets.fromLTRB(
              content.left - dialog.left,
              content.top - dialog.top,
              dialog.right - content.right,
              dialog.bottom - content.bottom,
            ),
          );
        }

        expect(await measured(card: false), (
          560,
          const EdgeInsets.fromLTRB(28, 28, 28, 24),
        ));
        final sizes = NfTokens.forDevice(DeviceClass.desktop).sizes;
        expect(await measured(card: true), (
          sizes.alertWidth,
          sizes.alertPadding.resolve(TextDirection.ltr),
        ));
      },
    );

    testWidgets(
      'a popover is NfSizes.menuWidth wide unless it is given a width, and the route holds none of its own',
      (tester) async {
        await openWith(
          tester,
          (c) => showNfPopover<void>(c, builder: body),
          preset: FormFactorPreset.desktop,
        );
        final element = tester.element(find.byType(NfPopoverSurface));
        expect((ModalRoute.of(element)! as NfOverlayRoute).width, isNull);
        expect(
          tester.getSize(find.byType(NfPopoverSurface)).width,
          element.nf.sizes.menuWidth,
        );
      },
    );
  });

  group('the dialog\'s title (1C Ruling 156)', () {
    testWidgets(
      'an alert with a 40-character title fits at 200 % on a phone held sideways: the title scrolls with the body (P4b)',
      (tester) async {
        late Future<bool> answer;
        await openWith(
          tester,
          (c) => answer = confirmNf(
            c,
            title: 'Uninstall this extension from SkyStream?',
            body: 'It cannot be undone.',
            confirmLabel: 'Uninstall',
            danger: true,
          ),
          preset: FormFactorPreset.phoneLandscape,
          textScale: 2.0,
        );
        expect(tester.takeException(), isNull);
        final scroll = find.descendant(
          of: find.byType(NfDialogSurface),
          matching: find.byType(SingleChildScrollView),
        );
        expect(
          find.descendant(
            of: scroll,
            matching: find.text('Uninstall this extension from SkyStream?'),
          ),
          findsOneWidget,
        );
        // The buttons are there to scroll to, and to press.
        await tester.ensureVisible(find.widgetWithText(NfButton, 'Cancel'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(NfButton, 'Cancel'));
        await tester.pumpAndSettle();
        expect(await answer, isFalse);
      },
    );

    // The final review's P4: at 200 % on a phone, either way up, an alert with
    // a long title and a body, and a menu sheet with a long title and long
    // rows, fit the window and overflow nowhere.
    for (final preset in [
      FormFactorPreset.phoneLandscape,
      FormFactorPreset.phonePortrait,
    ]) {
      testWidgets(
        'at 200 % on ${preset.name} a long alert and a long menu fit the window, and nothing overflows (P4)',
        (tester) async {
          Rect window() =>
              Offset.zero &
              tester.view.physicalSize / tester.view.devicePixelRatio;
          await openWith(
            tester,
            (c) => unawaited(
              confirmNf(
                c,
                title:
                    'Remove this extension and every title it added to your '
                    'library?',
                body:
                    'The titles stay in your history, and you can install the '
                    'extension again from its repository at any time.',
                confirmLabel: 'Remove extension',
                danger: true,
              ),
            ),
            preset: preset,
            textScale: 2.0,
          );
          expect(tester.takeException(), isNull);
          final dialog = tester.getRect(find.byType(NfDialogSurface));
          expect(
            window().intersect(dialog),
            dialog,
            reason: 'the alert is inside the window',
          );
          await openWith(
            tester,
            (c) => unawaited(
              showNfMenu<int>(
                c,
                title: 'A rather long title for this menu of options',
                actions: [
                  for (var i = 0; i < 6; i++)
                    NfMenuAction(
                      label: 'Action number $i with a long label',
                      value: i,
                      icon: NfIcons.info,
                    ),
                ],
              ),
            ),
            preset: preset,
            textScale: 2.0,
          );
          expect(tester.takeException(), isNull);
          final sheet = tester.getRect(find.byType(NfSheetSurface));
          expect(
            window().intersect(sheet),
            sheet,
            reason: 'the menu is inside the window',
          );
        },
      );
    }

    testWidgets(
      'while the room holds it, the title stays put and the body scrolls under it',
      (tester) async {
        await openWith(
          tester,
          (c) => showNfDialog<void>(
            c,
            title: 'Add repository',
            builder: (_) => const SizedBox(height: 3000),
          ),
          preset: FormFactorPreset.desktop,
        );
        final scroll = find.descendant(
          of: find.byType(NfDialogSurface),
          matching: find.byType(SingleChildScrollView),
        );
        expect(
          find.descendant(of: scroll, matching: find.text('Add repository')),
          findsNothing,
        );
        final title = tester.getRect(find.text('Add repository'));
        await tester.drag(scroll, const Offset(0, -400));
        await tester.pumpAndSettle();
        expect(tester.getRect(find.text('Add repository')), title);
      },
    );

    testWidgets(
      'the content keeps its state as the title goes in and out of the scroll view',
      (tester) async {
        await openWith(
          tester,
          (c) => showNfDialog<void>(
            c,
            title: 'Uninstall this extension from SkyStream?',
            builder: (_) => const _Counter(),
          ),
          preset: FormFactorPreset.phonePortrait,
          textScale: 2.0,
        );
        final scroll = find.descendant(
          of: find.byType(NfDialogSurface),
          matching: find.byType(SingleChildScrollView),
        );
        bool titleScrolls() => find
            .descendant(
              of: scroll,
              matching: find.text('Uninstall this extension from SkyStream?'),
            )
            .evaluate()
            .isNotEmpty;
        expect(titleScrolls(), isFalse);
        final state = tester.state(find.byType(_Counter));
        // The phone turns on its side: the room is short now.
        tester.view.physicalSize = FormFactorPreset.phoneLandscape.physicalSize;
        await tester.pumpAndSettle();
        expect(titleScrolls(), isTrue);
        expect(tester.state(find.byType(_Counter)), same(state));
        tester.view.physicalSize = FormFactorPreset.phonePortrait.physicalSize;
        await tester.pumpAndSettle();
        expect(titleScrolls(), isFalse);
        expect(tester.state(find.byType(_Counter)), same(state));
      },
    );
  });

  group('the route is named once (1C Ruling 158)', () {
    testWidgets(
      'a dialog\'s title is one node, the heading that names the route, and a traversal says it once (P5)',
      (tester) async {
        final handle = tester.ensureSemantics();
        await openWith(
          tester,
          (c) => showNfDialog<void>(c, title: 'Add repository', builder: body),
          preset: FormFactorPreset.desktop,
        );
        final named = <SemanticsNode>[];
        void visit(SemanticsNode node) {
          if (node.getSemanticsData().label == 'Add repository') {
            named.add(node);
          }
          node.visitChildren((child) {
            visit(child);
            return true;
          });
        }

        visit(
          tester
              .binding
              .renderViews
              .first
              .owner!
              .semanticsOwner!
              .rootSemanticsNode!,
        );
        expect(named, hasLength(1));
        final data = named.single.getSemanticsData();
        expect(
          [
            data.flagsCollection.isHeader,
            data.headingLevel,
            data.flagsCollection.namesRoute,
          ],
          [true, 1, true],
        );
        expect([
          for (final node in tester.semantics.simulatedAccessibilityTraversal())
            if (node.label == 'Add repository') node,
        ], hasLength(1));
        handle.dispose();
      },
    );
  });

  group('a drag on a sheet (1C-17 review)', () {
    testWidgets(
      'a finger that shakes as it taps leaves a side sheet and a sheet where they are',
      (tester) async {
        for (final (preset, surface, open, jitter) in [
          (
            FormFactorPreset.desktop,
            NfSideSheetSurface,
            (BuildContext c) =>
                showNfSideSheet<void>(c, title: 'Filters', builder: body),
            const Offset(8, 90),
          ),
          (
            FormFactorPreset.phonePortrait,
            NfSheetSurface,
            (BuildContext c) =>
                showNfSheet<void>(c, title: 'Sort', builder: body),
            const Offset(4, 8),
          ),
        ]) {
          await openWith(tester, open, preset: preset);
          final rest = tester.getRect(find.byType(surface));
          final gesture = await tester.startGesture(
            tester.getCenter(find.byType(surface)),
          );
          await gesture.moveBy(jitter);
          await tester.pump();
          expect(
            tester.getRect(find.byType(surface)),
            rest,
            reason: '$surface',
          );
          await gesture.up();
          await tester.pumpAndSettle();
          expect(
            tester.getRect(find.byType(surface)),
            rest,
            reason: '$surface',
          );
        }
      },
    );

    testWidgets(
      'past the slop a drag carries the sheet the whole way the finger went, slop included',
      (tester) async {
        await openWith(
          tester,
          (c) => showNfSheet<void>(c, title: 'Sort', builder: body),
        );
        final sheet = find.byType(NfSheetSurface);
        final rest = tester.getTopLeft(sheet).dy;
        final gesture = await tester.startGesture(
          tester.getCenter(find.byKey(const ValueKey('nf.grabber'))),
        );
        await gesture.moveBy(const Offset(0, 30));
        await tester.pump();
        expect(tester.getTopLeft(sheet).dy - rest, closeTo(30, 0.01));
        await gesture.moveBy(const Offset(0, 20));
        await tester.pump();
        expect(tester.getTopLeft(sheet).dy - rest, closeTo(50, 0.01));
        await gesture.up();
        await tester.pumpAndSettle();
      },
    );
  });

  group('the clip of a body reaches what focus needs above and below it (1C Ruling 132)', () {
    for (final (name, preset, surface, open, reach) in _reachKinds) {
      testWidgets(
        '$name: the sides to the padding, $reach dp above and below, so scrolled content stays out of the title and the bottom padding',
        (tester) async {
          await openWith(
            tester,
            (c) => open(c, (_) => const SizedBox(key: _content, height: 3000)),
            preset: preset,
          );
          final box = _bodyBox(tester, surface);
          final clip = _clipOf(tester, surface);
          final edge = tester.getRect(find.byType(surface));
          expect(clip.top, closeTo(box.top - reach.$1, 0.01), reason: name);
          expect(
            clip.bottom,
            closeTo(box.bottom + reach.$2, 0.01),
            reason: name,
          );
          // At the sides the clip reaches the surface's padding, which ends at
          // its edge.
          expect(clip.left, greaterThanOrEqualTo(edge.left), reason: name);
          expect(clip.right, lessThanOrEqualTo(edge.right), reason: name);
          if (surface != NfSheetSurface) {
            expect(clip.left, lessThan(box.left), reason: name);
          }
        },
      );
    }
  });

  group('content that reaches the sides (toSides)', () {
    for (final (preset, type, padding, open) in [
      (
        FormFactorPreset.phonePortrait,
        NfSheetSurface,
        20.0,
        (BuildContext page, WidgetBuilder content) => showNfSheet<void>(
          page,
          title: 'Sources',
          scrollable: false,
          toSides: true,
          builder: content,
        ),
      ),
      (
        FormFactorPreset.desktop,
        NfSideSheetSurface,
        20.0,
        (BuildContext page, WidgetBuilder content) => showNfSideSheet<void>(
          page,
          title: 'Sources',
          scrollable: false,
          toSides: true,
          builder: content,
        ),
      ),
      (
        FormFactorPreset.tv,
        NfTvPanelSurface,
        24.0,
        (BuildContext page, WidgetBuilder content) => showNfTvPanel<void>(
          page,
          title: 'Sources',
          scrollable: false,
          toSides: true,
          builder: content,
        ),
      ),
    ]) {
      testWidgets(
        '$type: it has the whole width, is touched at both edges and goes on to the lower one, through what the system covers; the title keeps to the padding',
        (tester) async {
          late BuildContext page;
          var taps = 0;
          await pumpKit(
            tester,
            Builder(
              builder: (context) {
                page = context;
                return const SizedBox.expand();
              },
            ),
            preset: preset,
          );
          final bar = FakeViewPadding(
            bottom: 34 * tester.view.devicePixelRatio,
          );
          tester.view.padding = bar;
          tester.view.viewPadding = bar;
          addTearDown(tester.view.reset);
          unawaited(
            open(
              page,
              (_) => GestureDetector(
                key: const ValueKey('content'),
                behavior: HitTestBehavior.opaque,
                onTap: () => taps++,
                child: const SizedBox.expand(),
              ),
            ),
          );
          await tester.pumpAndSettle();
          final content = tester.getRect(find.byKey(const ValueKey('content')));
          final surface = tester.getRect(
            find.descendant(
              of: find.byType(type),
              matching: find.byKey(const ValueKey('nf.surface')),
            ),
          );
          expect((content.left, content.right), (surface.left, surface.right));
          expect(content.bottom, surface.bottom);
          expect(
            MediaQuery.paddingOf(
              tester.element(find.byKey(const ValueKey('content'))),
            ).bottom,
            34,
            reason: 'a list keeps its last row clear of the bar itself',
          );
          expect(
            tester.getRect(find.text('Sources')).left - surface.left,
            padding,
          );
          await tester.tapAt(content.centerLeft + const Offset(1, 0));
          await tester.tapAt(content.centerRight - const Offset(1, 0));
          expect(taps, 2);
        },
      );
    }
  });
}

/// The key of the content a test puts in a surface.
const ValueKey<String> _content = ValueKey<String>('content');

/// How a presenter opens [builder]'s content, with [scrollable].
typedef _Open = Future<void> Function(
  BuildContext context,
  WidgetBuilder builder, {
  bool scrollable,
});

/// The surfaces a lazy list goes in: a phone's sheet, a desktop's dialog and
/// a TV's panel, and a desktop's side sheet and popover.
final List<(String, FormFactorPreset, Type, _Open)> _lazyKinds = [
  (
    'sheet',
    FormFactorPreset.phonePortrait,
    NfSheetSurface,
    (c, b, {scrollable = false}) =>
        showNfSheet<void>(c, title: 'Pick', builder: b, scrollable: scrollable),
  ),
  (
    'dialog',
    FormFactorPreset.desktop,
    NfDialogSurface,
    (c, b, {scrollable = false}) => showNfDialog<void>(
      c,
      title: 'Pick',
      builder: b,
      scrollable: scrollable,
    ),
  ),
  (
    'TV panel',
    FormFactorPreset.tv,
    NfTvPanelSurface,
    (c, b, {scrollable = false}) => showNfTvPanel<void>(
      c,
      title: 'Pick',
      builder: b,
      scrollable: scrollable,
    ),
  ),
  (
    'side sheet',
    FormFactorPreset.desktop,
    NfSideSheetSurface,
    (c, b, {scrollable = false}) => showNfSideSheet<void>(
      c,
      title: 'Pick',
      builder: b,
      scrollable: scrollable,
    ),
  ),
  (
    'popover',
    FormFactorPreset.desktop,
    NfPopoverSurface,
    (c, b, {scrollable = false}) => showNfPopover<void>(
      c,
      title: 'Pick',
      builder: b,
      scrollable: scrollable,
    ),
  ),
];

/// The surfaces whose body clips, with what a body's clip reaches above it and
/// below it: the ring's 5 dp off a TV and 12 on a TV, and nothing below a
/// sheet, whose padding is inside its scroll view.
final List<(String, FormFactorPreset, Type, _Open, (double, double))>
_reachKinds = [
  for (final (name, preset, surface, open) in _lazyKinds)
    (
      name,
      preset,
      surface,
      open,
      switch (surface) {
        const (NfSheetSurface) => (5.0, 0.0),
        const (NfTvPanelSurface) => (12.0, 12.0),
        _ => (5.0, 5.0),
      },
    ),
];

/// The box of the body of [surface]: the clip round its scroll view.
Rect _bodyBox(WidgetTester tester, Type surface) => tester.getRect(
  find
      .descendant(of: find.byType(surface), matching: find.byType(ClipRect))
      .first,
);

/// Where the body of [surface] clips, in the window's coordinates.
Rect _clipOf(WidgetTester tester, Type surface) {
  final clip = tester.renderObject<RenderClipRect>(
    find
        .descendant(of: find.byType(surface), matching: find.byType(ClipRect))
        .first,
  );
  final local = clip.clipper!.getClip(clip.size);
  return MatrixUtils.transformRect(clip.getTransformTo(null), local);
}

/// A page with a rail of eight cards 300 dp down, whose cards ask for a menu
/// with the screen's context or with the lazy list's.
class _RailPage extends StatelessWidget {
  const _RailPage({required this.itemContext});

  /// Whether a card asks with the context the rail's item builder is given,
  /// which is a sliver's and draws no box.
  final bool itemContext;

  @override
  Widget build(BuildContext context) {
    void options(BuildContext from, Offset? at) => unawaited(
      showNfMenu<int>(
        from,
        at: at,
        actions: const [
          NfMenuAction(label: 'Details', value: 1),
          NfMenuAction(label: 'Remove', value: 2, danger: true),
        ],
      ),
    );
    return ListView(
      children: [
        const SizedBox(height: 300),
        NfRail(
          id: 'r',
          title: 'Trending',
          art: NfRailArt.poster,
          itemCount: 8,
          itemBuilder: (item, i) => NfPosterCard(
            artwork: const ColoredBox(color: Color(0xFF333333)),
            title: 'Title $i',
            stopId: 'r.$i',
            order: i,
            onTap: () {},
            onOptions: (at) => options(itemContext ? item : context, at),
          ),
        ),
      ],
    );
  }
}

/// A content with a state of its own.
class _Counter extends StatefulWidget {
  const _Counter();

  @override
  State<_Counter> createState() => _CounterState();
}

class _CounterState extends State<_Counter> {
  @override
  Widget build(BuildContext context) => const SizedBox(height: 80);
}
