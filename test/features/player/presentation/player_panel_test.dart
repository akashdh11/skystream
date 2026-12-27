// The frame of the options panel: where it stands, how it opens and closes,
// where the focus is all the while, and what goes on in it as the film does.
import 'dart:async' show unawaited;

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show DeviceClass, NfButton, NfIconButton, NfIcons, NfTabs, NfToastClearance;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, focusedStopId, press, stopNode, tabTo;
import 'package:skystream/features/player/presentation/screen/panel/player_panel.dart';

import '../support/screen_colours.dart';
import 'player_panel_stage.dart';

const _tv = FormFactorPreset.tv;
const _phone = FormFactorPreset.phonePortrait;
const _phoneOnItsSide = FormFactorPreset.phoneLandscape;
const _tablet = FormFactorPreset.tabletLandscape;
const _desktop = FormFactorPreset.desktop;

const _strip = PlayerPanel.strip;
const _close = PlayerPanel.closeStop;

/// Opens it with a key, as a remote and a keyboard do.
Future<void> _open(WidgetTester tester) async {
  await tabTo(tester, PanelStage.opener);
  await tester.sendKeyEvent(LogicalKeyboardKey.enter);
  await tester.pumpAndSettle();
  expect(panel, findsOneWidget);
}

Future<void> _press(WidgetTester tester, String keys) async {
  await press(tester, keys);
  await tester.pumpAndSettle();
}

Future<void> _tab(WidgetTester tester, {bool back = false}) async {
  if (back) await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
  await tester.sendKeyEvent(LogicalKeyboardKey.tab);
  if (back) await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
  await tester.pumpAndSettle();
}

final Finder _x = find
    .widgetWithIcon(NfIconButton, NfIcons.close)
    .hitTestable();

/// The window is another size from now on.
Future<void> _resize(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size * tester.view.devicePixelRatio;
  await tester.pumpAndSettle();
}

/// The surface, wherever it stands.
Rect _surface(WidgetTester tester) => tester.getRect(
  find
      .descendant(of: find.byType(NfToastClearance).last, matching: _boxes)
      .first,
);
final Finder _boxes = find.byType(DecoratedBox);

/// Takes the focus once the frame is done in which nothing lies over it any
/// more, as the player does for a card that came meanwhile.
class _Claims extends StatefulWidget {
  const _Claims();

  @override
  State<_Claims> createState() => _ClaimsState();
}

class _ClaimsState extends State<_Claims> {
  bool _covered = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final covered = ModalRoute.isCurrentOf(context) == false;
    if (_covered && !covered) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => stopNode('claims')!.requestFocus(),
      );
    }
    _covered = covered;
  }

  @override
  Widget build(BuildContext context) => Align(
    alignment: AlignmentDirectional.topStart,
    child: NfButton(label: 'Play now', stopId: 'claims', onPressed: () {}),
  );
}

void main() {
  group('It opens', () {
    testWidgets('on the row that is on, with the focus there', (tester) async {
      final stage = PanelStage();
      await stage.pump(tester, _tv);
      expect(stage.built, isEmpty);
      await _open(tester);
      expectFocus(rowOf('sources', 'Link 5'));
      expect(stage.built.toSet(), {'sources'}, reason: 'the tab that shows');
    });

    testWidgets('on the tab that was asked for, which is not remembered', (
      tester,
    ) async {
      final stage = PanelStage();
      await stage.pump(tester, _tv, tab: PlayerPanelTab.audio);
      await _open(tester);
      expectFocus(rowOf('audio', 'Hindi'));
      expect(stage.memory.last, isNull);
    });

    testWidgets('again on the tab the person chose', (tester) async {
      final stage = PanelStage();
      await stage.pump(tester, _desktop);
      await _open(tester);
      await tester.tap(pressable('Audio'));
      await tester.pumpAndSettle();
      expect(stage.memory.last, PlayerPanelTab.audio);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(panel, findsNothing);
      await _open(tester);
      expectFocus(rowOf('audio', 'Hindi'));
    });

    testWidgets('for a finger it takes no focus', (tester) async {
      final stage = PanelStage();
      await stage.pump(tester, _phone, focusOnOpen: false);
      await tester.tap(pressable('Options'));
      await tester.pumpAndSettle();
      expect(focusedStopId(), isNot(startsWith('player.panel')));
    });

    testWidgets('sliding for 200 ms, and nothing of it fades', (tester) async {
      final stage = PanelStage();
      await stage.pump(tester, _desktop);
      await tabTo(tester, PanelStage.opener);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      final half = tester.getTopLeft(find.text('Link 5')).dx;
      expect(
        find.descendant(of: panel, matching: find.byType(FadeTransition)),
        findsNothing,
      );
      await tester.pump(const Duration(milliseconds: 141));
      final there = tester.getTopLeft(find.text('Link 5')).dx;
      expect(half, greaterThan(there));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.text('Link 5')).dx, there);
    });

    testWidgets('on a weak phone as on any other', (tester) async {
      final stage = PanelStage();
      await stage.pump(tester, _phone, focusOnOpen: false, weak: true);
      await tester.tap(pressable('Options'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      final half = tester.getTopLeft(find.text('Link 5'));
      await tester.pumpAndSettle();
      expect(half, isNot(tester.getTopLeft(find.text('Link 5'))));
    });

    for (final (name, weak, reduced) in [
      ('on a weak TV', true, false),
      ('with Reduce Motion', false, true),
    ]) {
      testWidgets('$name at once, and closes so', (tester) async {
        final stage = PanelStage();
        await stage.pump(tester, _tv, weak: weak, reduceMotion: reduced);
        await tabTo(tester, PanelStage.opener);
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pump();
        await tester.pump();
        expect(_surface(tester).right, 960);
        await press(tester, 'B');
        await tester.pump();
        expect(panel, findsNothing);
      });
    }
  });

  group('What is on changes under it', () {
    testWidgets('the tick moves, and the focus and the row stay', (
      tester,
    ) async {
      final stage = PanelStage();
      await stage.pump(tester, _tv);
      await _open(tester);
      await _press(tester, 'D D');
      expectFocus(rowOf('sources', 'Link 7'));
      final at = tester.getRect(find.text('Link 7'));

      // The source fails: another one is on, and two late ones come before it.
      stage.data.value = linksOf(['A', 'B', ...links(12)], playing: 9);
      await tester.pump();
      expectFocus(rowOf('sources', 'Link 7'));
      expect(tester.getRect(find.text('Link 7')), at);
      expect(find.byIcon(NfIcons.check), findsOneWidget);
      expect(
        tester.getCenter(find.byIcon(NfIcons.check)).dy,
        moreOrLessEquals(tester.getCenter(find.text('Link 8')).dy, epsilon: 24),
      );

      // The same again, as a poll says it.
      stage.data.value = linksOf(['A', 'B', ...links(12)], playing: 9);
      await tester.pump();
      expectFocus(rowOf('sources', 'Link 7'));
      expect(tester.getRect(find.text('Link 7')), at);
    });

    testWidgets('its tab goes: the first one stands in, until it is back', (
      tester,
    ) async {
      final stage = PanelStage(
        data: linksOf(links(9), playing: 4, heights: [1080, 720], height: 720),
      );
      await stage.pump(tester, _tv, tab: PlayerPanelTab.quality);
      await _open(tester);
      expectFocus(rowOf('quality', '720'));

      stage.data.value = linksOf(links(9), playing: 4);
      await tester.pumpAndSettle();
      expect(find.text('Quality'), findsNothing);
      expectFocus(rowOf('sources', 'Link 5'));

      stage.data.value = linksOf(links(9), heights: [1080, 720], height: 720);
      await tester.pumpAndSettle();
      expectFocus(rowOf('quality', '720'));
    });

    testWidgets('with the focus on the strip it goes to the open tab', (
      tester,
    ) async {
      final stage = PanelStage(
        data: linksOf(links(3), heights: [1080, 720], height: 720),
      );
      await stage.pump(tester, _tv, tab: PlayerPanelTab.quality);
      await _open(tester);
      await _press(tester, 'U U');
      expectFocus('$_strip.quality');
      stage.data.value = linksOf(links(3));
      await tester.pumpAndSettle();
      expectFocus('$_strip.sources');
      expect(find.text('Link 1'), findsOneWidget);
      // Going on into it is no choice, and a press on it is one.
      await _press(tester, 'D U');
      expect(stage.memory.last, isNull);
      await _press(tester, 'O');
      expect(stage.memory.last, PlayerPanelTab.sources);
    });

    testWidgets('while it is closed nothing of it is built', (tester) async {
      final stage = PanelStage();
      await stage.pump(tester, _phone);
      stage.data.value = linksOf(links(3));
      await tester.pumpAndSettle();
      expect(stage.built, isEmpty);
      await _open(tester);
      await _press(tester, 'B');
      stage.built.clear();
      stage.data.value = linksOf(links(4));
      await tester.pumpAndSettle();
      expect(stage.built, isEmpty);
    });
  });

  group('It closes, and the focus is on its button again:', () {
    for (final preset in [_tv, _desktop, _tablet, _phone, _phoneOnItsSide]) {
      for (final (name, close)
          in <(String, Future<void> Function(WidgetTester))>[
            ('Back', (tester) => press(tester, 'B')),
            (
              'Escape',
              (tester) => tester.sendKeyEvent(LogicalKeyboardKey.escape),
            ),
            // A TV has none: its remote has a Back.
            if (preset != _tv) ('×', (tester) => tester.tap(_x)),
            (
              'a press beside it',
              (tester) => tester.tapAt(const Offset(30, 60)),
            ),
          ]) {
        testWidgets('$name, ${preset.name}', (tester) async {
          final stage = PanelStage();
          await stage.pump(tester, preset);
          await _open(tester);
          await close(tester);
          await tester.pumpAndSettle();
          expect(panel, findsNothing);
          expect(stage.closed, isTrue);
          expectFocus(PanelStage.opener);
        });
      }
    }

    testWidgets('×, in “Full screen mode” too, for the mouse; a TV has none', (
      tester,
    ) async {
      final stage = PanelStage();
      await stage.pump(tester, _desktop, device: DeviceClass.tv);
      await _open(tester);
      await tester.tap(_x);
      await tester.pumpAndSettle();
      expect(panel, findsNothing);
      expectFocus(PanelStage.opener);

      await stage.pump(tester, _tv);
      await _open(tester);
      expect(find.byIcon(NfIcons.close), findsNothing);
    });

    testWidgets('but not when something else has the screen by then', (
      tester,
    ) async {
      final stage = PanelStage();
      await stage.pump(tester, _tv);
      await _open(tester);
      final navigator = Navigator.of(tester.element(panel))..pop();
      navigator.push(
        PageRouteBuilder<void>(
          pageBuilder: (_, _, _) => const Focus(
            autofocus: true,
            child: SizedBox.expand(key: ValueKey('other')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('other')), findsOneWidget);
      expect(focusedStopId(), isNull);
    });

    testWidgets('with the player that goes from under it', (tester) async {
      final stage = PanelStage();
      await stage.pump(tester, _tv);
      await _open(tester);
      final below = ModalRoute.of(tester.element(find.text('Options')))!;
      final navigator = Navigator.of(tester.element(panel));
      navigator.replace<void>(
        oldRoute: below,
        newRoute: PageRouteBuilder<void>(
          pageBuilder: (_, _, _) => const SizedBox(),
        ),
      );
      await tester.pumpAndSettle();
      expect(panel, findsNothing);
      expect(stage.closed, isTrue);
    });
  });

  testWidgets('Who opened it can say where the focus goes after it', (
    tester,
  ) async {
    for (final givesBack in [true, false]) {
      final stage = PanelStage();
      await stage.pump(
        tester,
        _tv,
        behind: const _Claims(),
        givesFocusBack: givesBack,
      );
      await _open(tester);
      await _press(tester, 'B');
      expect(panel, findsNothing);
      expectFocus(givesBack ? PanelStage.opener : 'claims');
    }
  });

  testWidgets('News builds the open tab again, and not the strip', (
    tester,
  ) async {
    final stage = PanelStage(data: linksOf(links(3)));
    await stage.pump(tester, _tv);
    await _open(tester);
    final strip = tester.widget(find.byType(NfTabs));
    stage.built.clear();
    stage.data.value = linksOf(links(4));
    await tester.pumpAndSettle();
    expect(find.text('Link 4'), findsOneWidget);
    expect(stage.built, ['sources']);
    expect(tester.widget(find.byType(NfTabs)), same(strip));

    stage.data.value = linksOf(links(4), heights: [1080, 720]);
    await tester.pumpAndSettle();
    expect(find.text('Quality'), findsOneWidget);
  });

  group('A page', () {
    Future<PanelStage> opened(
      WidgetTester tester,
      FormFactorPreset preset,
    ) async {
      final stage = PanelStage();
      stage.tracks.value = ['English', 'Hindi', 'Tamil'];
      await stage.pump(tester, preset, tab: PlayerPanelTab.subtitles);
      await _open(tester);
      await _press(tester, 'D D D');
      expectFocus(rowOf('subtitles', 'style'));
      await _press(tester, 'O');
      expectFocus(rowOf('style', 'size'));
      return stage;
    }

    for (final preset in [_tv, _desktop]) {
      testWidgets('goes back to its row after the list grew, ${preset.name}', (
        tester,
      ) async {
        final stage = await opened(tester, preset);
        // Far more than are laid out.
        stage.tracks.value = [
          for (var i = 0; i < 60; i++) 'New $i',
          'English',
          'Hindi',
          'Tamil',
        ];
        await tester.pumpAndSettle();
        expectFocus(rowOf('style', 'size'));
        await _press(tester, 'B');
        expect(panel, findsOneWidget, reason: 'one step');
        expectFocus(rowOf('subtitles', 'style'));
        expect(
          _surface(tester)
              .contains(tester.getCenter(find.text('Subtitle style'))),
          isTrue,
        );
        await _press(tester, 'B');
        expect(panel, findsNothing);
        expectFocus(PanelStage.opener);
      });
    }

    testWidgets('goes back to the tab that stands in for its own', (
      tester,
    ) async {
      final stage = PanelStage(
        data: linksOf(links(9), playing: 4, heights: [1080, 720]),
      );
      stage.instead = {PlayerPanelTab.quality: stage.subtitles};
      await stage.pump(tester, _tv, tab: PlayerPanelTab.quality);
      await _open(tester);
      await _press(tester, 'D O');
      expectFocus(rowOf('style', 'size'));
      stage.data.value = linksOf(links(9), playing: 4);
      await tester.pumpAndSettle();
      expectFocus(rowOf('style', 'size'));
      await _press(tester, 'B');
      expectFocus(rowOf('sources', 'Link 5'));
    });

    testWidgets('that a mouse opened goes back to its row', (tester) async {
      final stage = PanelStage()..tracks.value = links(60);
      await stage.pump(tester, _desktop, tab: PlayerPanelTab.subtitles);
      await _open(tester);
      expectFocus(rowOf('subtitles', 'Link 1'));
      final mouse = TestPointer(1, PointerDeviceKind.mouse);
      await tester.sendEventToBinding(mouse.hover(_surface(tester).center));
      for (var i = 0; i < 30; i++) {
        await tester.sendEventToBinding(mouse.scroll(const Offset(0, 400)));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await tester.pumpAndSettle();
      await tester.tap(
        pressable('Subtitle style'),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pumpAndSettle();
      expectFocus(rowOf('style', 'size'));
      await tester.tap(
        find.widgetWithIcon(NfIconButton, NfIcons.back),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pumpAndSettle();
      expectFocus(rowOf('subtitles', 'style'));
      expect(pressable('Subtitle style'), findsOneWidget);
    });

    testWidgets('hears the news, and the tab under it only once it has gone', (
      tester,
    ) async {
      final stage = await opened(tester, _tv);
      stage.built.clear();
      stage.data.value = linksOf(links(3));
      await tester.pumpAndSettle();
      expect(stage.built, isEmpty);
      await _press(tester, 'B');
      expect(stage.built, contains('subtitles'));
      await _press(tester, 'U U U U L L L');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      expect(find.text('Link 3'), findsOneWidget);
      expect(find.text('Link 4'), findsNothing);
    });

    testWidgets('that closes under a dialog leaves the focus to it', (
      tester,
    ) async {
      late PanelHost host;
      late BuildContext within;
      final stage = PanelStage();
      stage.instead = {
        PlayerPanelTab.subtitles: (context, panel, data) {
          host = panel;
          within = context;
          return stage.subtitles(context, panel, data);
        },
      };
      await stage.pump(tester, _tv, tab: PlayerPanelTab.subtitles);
      await _open(tester);
      await _press(tester, 'D O');
      expectFocus(rowOf('style', 'size'));
      unawaited(
        Navigator.of(within).push(
          PageRouteBuilder<void>(
            opaque: false,
            pageBuilder: (context, _, _) => Center(
              child: NfButton(
                label: 'All languages',
                stopId: 'dialog',
                autofocus: true,
                onPressed: () => Navigator.pop(context),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expectFocus('dialog');
      host.closePage();
      await tester.pumpAndSettle();
      expectFocus('dialog');
      await _press(tester, 'O');
      expect(find.text('All languages'), findsNothing);
      expectFocus(rowOf('subtitles', 'style'));
    });

    testWidgets('is told to a screen reader by its name', (tester) async {
      final handle = tester.ensureSemantics();
      await opened(tester, _phone);
      expect(
        tester.getSemantics(
          find
              .byWidgetPredicate(
                (widget) =>
                    widget is Semantics &&
                    widget.properties.label == 'Subtitle style' &&
                    widget.properties.namesRoute == true,
              )
              .first,
        ),
        isSemantics(
          label: 'Subtitle style',
          scopesRoute: true,
          namesRoute: true,
        ),
      );
      handle.dispose();
    });

    testWidgets('has its Back in “Full screen mode” too, for the mouse', (
      tester,
    ) async {
      final stage = PanelStage();
      await stage.pump(
        tester,
        _desktop,
        tab: PlayerPanelTab.subtitles,
        device: DeviceClass.tv,
      );
      await _open(tester);
      await _press(tester, 'D O');
      await tester.tap(find.widgetWithIcon(NfIconButton, NfIcons.back));
      await tester.pumpAndSettle();
      expect(find.text('Text size'), findsNothing);
      expectFocus(rowOf('subtitles', 'style'));
    });

    testWidgets('goes back by a row of its own', (tester) async {
      await opened(tester, _tv);
      await _press(tester, 'D O');
      expectFocus(rowOf('subtitles', 'style'));
    });

    testWidgets('has a Back of its own off a TV, and none on one', (
      tester,
    ) async {
      await opened(tester, _desktop);
      expect(find.byIcon(NfIcons.back), findsOneWidget);
      await tester.tap(find.widgetWithIcon(NfIconButton, NfIcons.back));
      await tester.pumpAndSettle();
      expect(find.text('Text size'), findsNothing);
      expectFocus(rowOf('subtitles', 'style'));

      await opened(tester, _tv);
      expect(find.byIcon(NfIcons.back), findsNothing);
      expect(find.text('Subtitles › Subtitle style'), findsOneWidget);
      await _press(tester, 'U');
      expectFocus(rowOf('style', 'size'));
    });

    testWidgets('closes with everything by a press beside it', (tester) async {
      await opened(tester, _desktop);
      await tester.tapAt(const Offset(30, 60));
      await tester.pumpAndSettle();
      expect(panel, findsNothing);
      expectFocus(PanelStage.opener);
    });
  });

  group('With a remote', () {
    testWidgets('one walks from the row to the tabs, and Back goes out', (
      tester,
    ) async {
      final stage = PanelStage(data: linksOf(links(3)));
      await stage.pump(tester, _tv);
      await _open(tester);
      expectFocus(rowOf('sources', 'Link 1'));
      await _press(tester, 'U');
      expectFocus('$_strip.sources');
      // Resting on a tab opens it.
      await press(tester, 'R');
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pumpAndSettle();
      expectFocus('$_strip.audio');
      expect(find.text('Tamil'), findsOneWidget);
      expect(stage.memory.last, PlayerPanelTab.audio);
      await _press(tester, 'D');
      expectFocus(rowOf('audio', 'Hindi'));
      await _press(tester, 'U U');
      expectFocus('$_strip.audio');
      // Past the last there is nothing more.
      await _press(tester, 'R R R');
      expectFocus('$_strip.subtitles');
      await _press(tester, 'D');
      expectFocus(rowOf('subtitles', 'English'));
      await _press(tester, 'B');
      expect(panel, findsNothing);
      expectFocus(PanelStage.opener);
    });

    testWidgets('in “Full screen mode” one walks on to the × and out', (
      tester,
    ) async {
      final stage = PanelStage(data: linksOf(links(3)));
      await stage.pump(tester, _desktop, device: DeviceClass.tv);
      await _open(tester);
      expectFocus(rowOf('sources', 'Link 1'));
      await _press(tester, 'U');
      expectFocus('$_strip.sources');
      // A computer's tab opens with a press alone.
      await _press(tester, 'R');
      await tester.pump(const Duration(milliseconds: 200));
      expectFocus('$_strip.audio');
      expect(find.text('Tamil'), findsNothing);
      await _press(tester, 'O');
      expectFocus('$_strip.audio');
      expect(find.text('Tamil'), findsOneWidget);
      expect(stage.memory.last, PlayerPanelTab.audio);
      await _press(tester, 'D');
      expectFocus(rowOf('audio', 'Hindi'));
      await _press(tester, 'U U');
      expectFocus('$_strip.audio');
      await _press(tester, 'R R');
      expectFocus(_close);
      await _press(tester, 'R');
      expectFocus(_close);
      // The focus only passed Subtitles.
      await _press(tester, 'D');
      expectFocus(rowOf('audio', 'English'));
      await _press(tester, 'U');
      expectFocus('$_strip.audio');
      await _press(tester, 'R R O');
      expect(panel, findsNothing);
      expectFocus(PanelStage.opener);
    });

    testWidgets('Down goes on into the tab before it has rested', (
      tester,
    ) async {
      final stage = PanelStage(data: linksOf(links(3)));
      await stage.pump(tester, _tv);
      await _open(tester);
      await press(tester, 'U R D');
      await tester.pumpAndSettle();
      expectFocus(rowOf('audio', 'Hindi'));
    });

    testWidgets('left of the panel there is nothing to go to', (tester) async {
      final stage = PanelStage();
      await stage.pump(tester, _tv);
      await _open(tester);
      await _press(tester, 'L L');
      expectFocus(rowOf('sources', 'Link 5'));
    });
  });

  for (final preset in [_desktop, _tv]) {
    testWidgets('Tab goes round in it, ${preset.name}', (tester) async {
      final stage = PanelStage(data: linksOf(links(2)));
      await stage.pump(tester, preset);
      await _open(tester);
      for (final back in [false, true]) {
        final been = <String?>{};
        for (var i = 0; i < 12; i++) {
          await _tab(tester, back: back);
          been.add(focusedStopId());
        }
        expect(been, {
          '$_strip.sources',
          if (preset != _tv) _close,
          rowOf('sources', 'Link 1'),
          rowOf('sources', 'Link 2'),
        });
      }
    });
  }

  group('Its shape', () {
    testWidgets(
      'is square beside the film and round only over it, with no line '
      'anywhere',
      (tester) async {
        for (final (preset, corners) in [
          (_tv, 0.0),
          (_desktop, 0.0),
          (_tablet, 0.0),
          (_phoneOnItsSide, 0.0),
          (_phone, 20.0),
        ]) {
          final stage = PanelStage();
          await stage.pump(tester, preset, focusOnOpen: false);
          await tester.tap(pressable('Options'));
          await tester.pumpAndSettle();
          final surface =
              tester
                      .widget<DecoratedBox>(
                        find
                            .descendant(
                              of: find.byType(NfToastClearance).last,
                              matching: _boxes,
                            )
                            .first,
                      )
                      .decoration
                  as BoxDecoration;
          expect(surface.border, isNull);
          expect(surface.boxShadow, isNull);
          expect(
            surface.borderRadius ?? BorderRadius.zero,
            BorderRadius.vertical(top: Radius.circular(corners)),
            reason: preset.name,
          );
          for (final box in tester.widgetList<DecoratedBox>(
            find.descendant(of: panel, matching: _boxes),
          )) {
            if (box.decoration case BoxDecoration(:final border?)) {
              fail('${preset.name}: a line, $border');
            }
          }
          await tester.pumpWidget(const SizedBox());
        }
      },
    );

    testWidgets('follows the window, and tab, place and focus stay', (
      tester,
    ) async {
      final stage = PanelStage(data: linksOf(links(40), playing: 20));
      await stage.pump(tester, _phoneOnItsSide);
      await _open(tester);
      expect(_surface(tester), const Rect.fromLTRB(504, 0, 844, 390));
      await _press(tester, 'D D');
      expectFocus(rowOf('sources', 'Link 23'));
      final state = tester.state(panel);

      await _resize(tester, const Size(390, 844));
      expect(_surface(tester).width, 390);
      expect(_surface(tester).bottom, 844);
      expect(_surface(tester).height, moreOrLessEquals(844 * .6));
      expect(tester.state(panel), same(state));
      expectFocus(rowOf('sources', 'Link 23'));
      expect(pressable('Link 23'), findsOneWidget);

      await _resize(tester, const Size(844, 390));
      expect(_surface(tester), const Rect.fromLTRB(504, 0, 844, 390));
      expectFocus(rowOf('sources', 'Link 23'));
      expect(pressable('Link 23'), findsOneWidget);
    });

    testWidgets('leaves the film beside it as bright as it was', (
      tester,
    ) async {
      const film = Color(0xFF3B6EA8);
      for (final preset in [_tv, _phone, _phoneOnItsSide, _tablet, _desktop]) {
        final stage = PanelStage();
        await stage.pump(tester, preset, behind: const ColoredBox(color: film));
        await _open(tester);
        final Rect(:left, :top, :center) = _surface(tester);
        final free = left > 0
            ? Offset(left / 2, center.dy)
            : Offset(center.dx, top / 2);
        expect(await coloursAt(tester, [free]), [film], reason: preset.name);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('keeps the messages clear of it', (tester) async {
      final stage = PanelStage();
      await stage.pump(tester, _phoneOnItsSide);
      await _open(tester);
      NfToastClearance clear() =>
          tester.widget(find.byType(NfToastClearance).last);
      expect((clear().end, clear().bottom), (340, 0));
      await _resize(tester, const Size(390, 844));
      expect(clear().end, 0);
      expect(clear().bottom, moreOrLessEquals(844 * .6));
    });

    testWidgets('from below a drag down closes it, and a short one not', (
      tester,
    ) async {
      final stage = PanelStage();
      await stage.pump(tester, _phone, focusOnOpen: false);
      await tester.tap(pressable('Options'));
      await tester.pumpAndSettle();
      final open = _surface(tester);
      final grabber = open.topCenter + const Offset(0, 8);
      final finger = await tester.startGesture(grabber);
      await finger.moveBy(const Offset(0, 30));
      await finger.moveBy(const Offset(0, 60));
      await tester.pump();
      expect(_surface(tester).top, greaterThan(open.top + 50));
      await tester.pump(const Duration(milliseconds: 200));
      await finger.up();
      await tester.pumpAndSettle();
      expect(_surface(tester), open);

      await tester.dragFrom(grabber, const Offset(0, 320));
      await tester.pumpAndSettle();
      expect(panel, findsNothing);
    });

    testWidgets('turned while a finger pulls it, it hangs as before', (
      tester,
    ) async {
      final stage = PanelStage();
      await stage.pump(tester, _phone, focusOnOpen: false);
      await tester.tap(pressable('Options'));
      await tester.pumpAndSettle();
      final open = _surface(tester);
      final finger = await tester.startGesture(
        open.topCenter + const Offset(0, 8),
      );
      await finger.moveBy(const Offset(0, 30));
      await finger.moveBy(const Offset(0, 60));
      await tester.pump();
      expect(_surface(tester).top, greaterThan(open.top + 50));
      await _resize(tester, const Size(844, 390));
      await finger.up();
      await _resize(tester, const Size(390, 844));
      expect(_surface(tester), open);
    });

    testWidgets('a drag in its list scrolls that, and closes nothing', (
      tester,
    ) async {
      final stage = PanelStage(data: linksOf(links(40), playing: 20));
      await stage.pump(tester, _phone, focusOnOpen: false);
      await tester.tap(pressable('Options'));
      await tester.pumpAndSettle();
      final open = _surface(tester);
      final before = tester.getCenter(find.text('Link 21')).dy;
      await tester.dragFrom(open.center, const Offset(0, 120));
      await tester.pumpAndSettle();
      expect(_surface(tester), open);
      expect(tester.getCenter(find.text('Link 21')).dy, greaterThan(before));
    });

    testWidgets('at the side a drag moves nothing', (tester) async {
      final stage = PanelStage();
      await stage.pump(tester, _phoneOnItsSide, focusOnOpen: false);
      await tester.tap(pressable('Options'));
      await tester.pumpAndSettle();
      final open = _surface(tester);
      await tester.dragFrom(
        open.topCenter + const Offset(0, 10),
        const Offset(0, 300),
      );
      await tester.pump();
      expect(_surface(tester), open);
      expect(panel, findsOneWidget);
    });
  });

  testWidgets('In Arabic it stands on the left, and the strip runs that way', (
    tester,
  ) async {
    for (final preset in [_tv, _desktop]) {
      final stage = PanelStage(data: linksOf(links(3)));
      await stage.pump(tester, preset, locale: const Locale('ar'));
      await _open(tester);
      expect(_surface(tester).left, 0);
      double at(String stop) => stopNode(stop)!.rect.center.dx;
      expect(at('$_strip.sources'), greaterThan(at('$_strip.audio')));
      if (preset == _desktop) {
        expect(at(_close), lessThan(at('$_strip.subtitles')));
      }
      await _press(tester, 'U');
      await press(tester, 'L');
      await tester.pumpAndSettle(const Duration(milliseconds: 200));
      expectFocus('$_strip.audio');
      await tester.pumpWidget(const SizedBox());
    }
  });

  for (final preset in [_tv, _desktop, _tablet, _phone, _phoneOnItsSide]) {
    for (final text in [1.3, 2.0]) {
      testWidgets('At $text times the text nothing runs out, ${preset.name}', (
        tester,
      ) async {
        final stage = PanelStage(
          data: linksOf(links(3), heights: [1080, 720], height: 720),
        );
        await stage.pump(tester, preset, text: text);
        await _open(tester);
        final edge = _surface(tester);
        if (preset != _tv) {
          expect(
            edge.contains(tester.getCenter(find.byIcon(NfIcons.close))),
            isTrue,
          );
        }
        expect(pressable('Sources'), findsOneWidget);
        // An overflow is an exception, which fails the test by itself.
        await tester.ensureVisible(find.text('Subtitles'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Subtitles'));
        await tester.pumpAndSettle();
        expect(find.text('Subtitle style'), findsOneWidget);
      });
    }
  }

  testWidgets('At rest it draws no frame', (tester) async {
    final stage = PanelStage();
    await stage.pump(tester, _tv);
    await _open(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('A screen reader is told the panel’s name, and its tabs', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final stage = PanelStage();
    await stage.pump(tester, _phone);
    await _open(tester);
    expect(
      tester.getSemantics(
        find
            .descendant(of: panel, matching: find.bySemanticsLabel('Options'))
            .first,
      ),
      matchesSemantics(label: 'Options', scopesRoute: true, namesRoute: true),
    );
    expect(
      tester.getSemantics(find.text('Sources')),
      isSemantics(label: 'Sources', isButton: true, isSelected: true),
    );
    handle.dispose();
  });

  testWidgets('A mouse’s wheel moves tabs that are too many for it', (
    tester,
  ) async {
    final stage = PanelStage(
      data: linksOf(links(3), heights: [1080, 720], height: 720),
    );
    await stage.pump(tester, FormFactorPreset.desktopNarrow, text: 1.5);
    await _open(tester);
    final before = tester.getTopLeft(find.text('Sources')).dx;
    final mouse = TestPointer(1, PointerDeviceKind.mouse);
    await tester.sendEventToBinding(
      mouse.hover(tester.getCenter(find.text('Sources'))),
    );
    await tester.sendEventToBinding(mouse.scroll(const Offset(0, 400)));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('Sources')).dx, lessThan(before));
    expect(pressable('Subtitles'), findsOneWidget);
  });
}
