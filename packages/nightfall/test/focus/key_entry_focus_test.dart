// The first focus of a page that a key opened, off a TV (28 December 2026: the
// phone as a computer's remote, and a keyboard).
import 'dart:async' show unawaited;

import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';

const _small = Size(80, 40);

Widget _stops(List<String> ids) =>
    Column(children: [for (final id in ids) TestStop(id, size: _small)]);

Widget _field(FocusNode node) => Material(
  child: FocusStop(
    id: 'field',
    focusNode: node,
    child: TextField(focusNode: node),
  ),
);

/// A page with a card that opens [page], by a key and by a pointer.
class _First extends StatelessWidget {
  const _First(this.page, {this.after = Duration.zero});

  final Widget page;

  /// How long the card waits before it opens the page.
  final Duration after;

  Future<void> _open(BuildContext context) async {
    final navigator = Navigator.of(context);
    if (after > Duration.zero) await Future<void>.delayed(after);
    unawaited(
      navigator.push(
        MaterialPageRoute<void>(builder: (_) => KeyEntryFocus(child: page)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => KeyEntryFocus(
    child: Column(
      children: [
        const TestStop('top', size: _small),
        GestureDetector(
          onTap: () => unawaited(_open(context)),
          behavior: HitTestBehavior.opaque,
          child: TestStop(
            'card',
            size: _small,
            onActivate: () => unawaited(_open(context)),
          ),
        ),
      ],
    ),
  );
}

Future<void> _pump(
  WidgetTester tester,
  Widget page, {
  FormFactorPreset preset = FormFactorPreset.desktop,
  Duration after = Duration.zero,
}) => pumpNf(tester, _First(page, after: after), preset: preset);

/// Goes to the card by keys and opens its page with OK.
Future<void> _openByKey(WidgetTester tester) async {
  await press(tester, 'DD');
  expectFocus('card');
  await press(tester, 'O');
}

Future<void> _openByMouse(WidgetTester tester) async {
  await tester.tapAt(tester.getCenter(findStop('card')));
  await tester.pump();
}

void main() {
  for (final preset in [
    FormFactorPreset.desktop,
    FormFactorPreset.tabletLandscape,
    FormFactorPreset.phonePortrait,
  ]) {
    testWidgets(
      '${preset.name}: a page that a key opened starts at the stop its '
      'InitialFocus names, one that a pointer opened at none',
      (tester) async {
        final page = InitialFocus(
          stopId: 'play',
          child: _stops(['back', 'play']),
        );
        await _pump(tester, page, preset: preset);
        await _openByKey(tester);
        await tester.pumpAndSettle();
        expectFocus('play');

        await _pump(tester, page, preset: preset);
        await _openByMouse(tester);
        await tester.pumpAndSettle();
        expect(focusedStopId(), isNull);
        // The first arrow then enters it, as ever.
        await press(tester, 'D');
        expectFocus('back');
      },
    );
  }

  testWidgets('the first page of an app takes none before a key', (
    tester,
  ) async {
    await pumpNf(
      tester,
      KeyEntryFocus(
        child: InitialFocus(stopId: 'b', child: _stops(['a', 'b'])),
      ),
      preset: FormFactorPreset.desktop,
    );
    await tester.pumpAndSettle();
    expect(focusedStopId(), isNull);
  });

  testWidgets('a field that focuses itself keeps it', (tester) async {
    final field = FocusNode(debugLabel: 'the field');
    addTearDown(field.dispose);
    await _pump(
      tester,
      InitialFocus(
        stopId: 'play',
        child: Column(
          children: [
            Material(child: TextField(focusNode: field, autofocus: true)),
            const TestStop('play', size: _small),
          ],
        ),
      ),
    );
    await _openByKey(tester);
    await tester.pumpAndSettle();
    expect(field.hasPrimaryFocus, isTrue);
  });

  testWidgets('a field is never where it starts, though it is named', (
    tester,
  ) async {
    final field = FocusNode(debugLabel: 'the field');
    addTearDown(field.dispose);
    await _pump(
      tester,
      InitialFocus(
        stopId: 'field',
        child: Column(
          children: [
            _field(field),
            const TestStop('row', size: _small),
          ],
        ),
      ),
    );
    await _openByKey(tester);
    await tester.pumpAndSettle();
    expectFocus('row');
  });

  group('the page named none', () {
    testWidgets('it starts at its first stop in sight once it stands still', (
      tester,
    ) async {
      await _pump(tester, _stops(['back', 'row']));
      await _openByKey(tester);
      expect(focusedStopId(), isNull, reason: 'it is still coming in');
      await tester.pumpAndSettle();
      expectFocus('back');
    });

    testWidgets('not at a field, which would open the keyboard', (
      tester,
    ) async {
      final field = FocusNode(debugLabel: 'the field');
      addTearDown(field.dispose);
      await _pump(
        tester,
        Column(
          children: [
            _field(field),
            const TestStop('row', size: _small),
          ],
        ),
      );
      await _openByKey(tester);
      await tester.pumpAndSettle();
      expectFocus('row');
    });

    testWidgets(
      'it gives way to the stop named once the page has loaded, until '
      'a key goes down',
      (tester) async {
        Future<void> run({required bool move}) async {
          final loaded = ValueNotifier(false);
          addTearDown(loaded.dispose);
          await _pump(
            tester,
            ValueListenableBuilder(
              valueListenable: loaded,
              builder: (_, isLoaded, _) => Column(
                children: [
                  const TestStop('back', size: _small),
                  const TestStop('more', size: _small),
                  if (isLoaded)
                    const InitialFocus(
                      stopId: 'play',
                      child: TestStop('play', size: _small),
                    ),
                ],
              ),
            ),
          );
          await _openByKey(tester);
          await tester.pumpAndSettle();
          expectFocus('back');
          if (move) await press(tester, 'D');
          // A page may load for longer than a key counts for.
          await tester.pump(const Duration(seconds: 20));
          loaded.value = true;
          await tester.pumpAndSettle();
        }

        await run(move: false);
        expectFocus('play');
        await run(move: true);
        expectFocus('more');
      },
    );
  });

  testWidgets('a press of a pointer while the page loads ends the wait', (
    tester,
  ) async {
    final loaded = ValueNotifier(false);
    addTearDown(loaded.dispose);
    await _pump(
      tester,
      InitialFocus(
        stopId: 'play',
        child: ValueListenableBuilder(
          valueListenable: loaded,
          builder: (_, isLoaded, _) => _stops(['back', if (isLoaded) 'play']),
        ),
      ),
    );
    await _openByKey(tester);
    await tester.pumpAndSettle();
    expect(focusedStopId(), isNull, reason: 'what is named is still to come');
    await tester.tapAt(const Offset(5, 400));
    loaded.value = true;
    await tester.pumpAndSettle();
    expect(focusedStopId(), isNull);
  });

  testWidgets('a page takes none that opens long after the last key', (
    tester,
  ) async {
    final page = InitialFocus(stopId: 'play', child: _stops(['back', 'play']));
    for (final (after, stop) in [
      (KeyEntryFocus.opensWithin ~/ 2, 'play'),
      (KeyEntryFocus.opensWithin * 2, null),
    ]) {
      await _pump(tester, page, after: after);
      await _openByKey(tester);
      await tester.pump(after);
      await tester.pumpAndSettle();
      expect(focusedStopId(), stop, reason: '$after');
    }
  });

  group('it never scrolls', () {
    Widget list(ScrollController down, {required int cards}) => InitialFocus(
      stopId: 'card9',
      child: ListView(
        controller: down,
        children: [
          for (var i = 0; i < cards; i++)
            TestStop('card$i', size: const Size(200, 120)),
        ],
      ),
    );

    testWidgets('a named stop under the fold leaves it to the first in sight', (
      tester,
    ) async {
      final down = ScrollController();
      addTearDown(down.dispose);
      await _pump(tester, list(down, cards: 12));
      await _openByKey(tester);
      await tester.pumpAndSettle();
      expectFocus('card0');
      expect(down.offset, 0);
    });

    testWidgets('on a page that stands scrolled down, the first in sight', (
      tester,
    ) async {
      final down = ScrollController(initialScrollOffset: 200);
      addTearDown(down.dispose);
      await _pump(
        tester,
        InitialFocus(
          stopId: 'card0',
          child: ListView(
            controller: down,
            children: [
              for (var i = 0; i < 12; i++)
                TestStop('card$i', size: const Size(200, 120)),
            ],
          ),
        ),
      );
      await _openByKey(tester);
      await tester.pumpAndSettle();
      expectFocus('card2');
      expect(down.offset, 200);
    });
  });

  group('back on the page before', () {
    testWidgets('it goes to the stop that was left', (tester) async {
      await _pump(tester, _stops(['back', 'row']));
      await _openByKey(tester);
      await tester.pumpAndSettle();
      await press(tester, 'B');
      await tester.pumpAndSettle();
      expectFocus('card');
    });

    testWidgets('a page that was left by a pointer keeps none', (tester) async {
      await _pump(tester, _stops(['back', 'row']));
      await _openByMouse(tester);
      await tester.pumpAndSettle();
      await press(tester, 'DB');
      await tester.pumpAndSettle();
      expect(focusedStopId(), isNull);
    });
  });

  testWidgets('what has the focus beside the page keeps it', (tester) async {
    final page = ValueNotifier(0);
    addTearDown(page.dispose);
    await pumpNf(
      tester,
      Column(
        children: [
          const TestStop('tab', size: _small),
          Expanded(
            child: ValueListenableBuilder(
              valueListenable: page,
              builder: (_, at, _) => Navigator(
                requestFocus: false, // a page takes no focus itself
                pages: [
                  MaterialPage<void>(
                    key: ValueKey('/$at'),
                    child: KeyEntryFocus(
                      child: InitialFocus(
                        stopId: 'page$at',
                        child: TestStop('page$at', size: _small),
                      ),
                    ),
                  ),
                ],
                onDidRemovePage: (_) {},
              ),
            ),
          ),
        ],
      ),
      preset: FormFactorPreset.desktop,
    );
    stopNode('tab')!.requestFocus();
    await press(tester, 'O');
    expectFocus('tab');
    page.value = 1;
    await tester.pumpAndSettle();
    expectFocus('tab');
  });

  testWidgets('on a TV it adds nothing: the InitialFocus is all there is', (
    tester,
  ) async {
    await pumpNf(
      tester,
      KeyEntryFocus(child: _stops(['a', 'b'])),
      preset: FormFactorPreset.tv,
    );
    await tester.pumpAndSettle();
    expect(focusedStopId(), isNull);
    await tester.sendKeyEvent(LogicalKeyboardKey.audioVolumeUp);
    await tester.pumpAndSettle();
    expect(focusedStopId(), isNull);
  });
}
