// Android's small window comes and goes in two steps, in no fixed order: the
// window has another size, and the system says what it is. Nothing of the
// controls may show between the two.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/player/presentation/screen/app_in_pip.dart';

const _whole = Size(844, 390);
const _pip = Size(240, 135);

/// A tablet's own small window, which has room for the bars.
const _large = Size(460, 259);

final class _Window {
  _Window(this.tester, {this.canBe = true});

  final WidgetTester tester;
  final bool canBe;
  Size size = _whole;
  bool said = false;

  /// What each frame was drawn as, one after another.
  final drawn = <bool>[];

  Future<void> show() async {
    await tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData(size: size),
        child: AppInPip(
          canBe: canBe,
          now: said,
          builder: (_, {required alone}) {
            drawn.add(alone);
            return const SizedBox();
          },
        ),
      ),
    );
  }

  Future<void> resize(Size to) {
    size = to;
    return show();
  }

  Future<void> say({required bool on}) {
    said = on;
    return show();
  }

  bool get alone => drawn.last;
}

void main() {
  const between = Duration(milliseconds: 400);

  for (final small in [_pip, _large]) {
    testWidgets('it comes as ${small.width.round()} wide: the size first, then '
        'the word', (tester) async {
      final window = _Window(tester);
      await window.show();
      expect(window.alone, isFalse);
      window.drawn.clear();
      await window.resize(small);
      await tester.pump(between);
      await window.say(on: true);
      await tester.pump(AppInPip.apart);
      expect(window.drawn, everyElement(isTrue));
    });

    testWidgets('it comes as ${small.width.round()} wide: the word first, then '
        'the size', (tester) async {
      final window = _Window(tester);
      await window.show();
      window.drawn.clear();
      await window.say(on: true);
      await tester.pump(between);
      await window.resize(small);
      await tester.pump(AppInPip.apart);
      expect(window.drawn, everyElement(isTrue));
    });

    testWidgets(
      'it goes from ${small.width.round()} wide: the word first, then '
      'the size, and the controls are there at once',
      (tester) async {
        final window = _Window(tester);
        await window.show();
        await window.say(on: true);
        await window.resize(small);
        window.drawn.clear();
        await window.say(on: false);
        await tester.pump(between);
        expect(window.drawn, everyElement(isTrue));
        await window.resize(_whole);
        expect(window.alone, isFalse);
      },
    );

    testWidgets(
      'it goes from ${small.width.round()} wide: the size first, then '
      'the word',
      (tester) async {
        final window = _Window(tester);
        await window.show();
        await window.resize(small);
        await window.say(on: true);
        window.drawn.clear();
        await window.resize(_whole);
        await tester.pump(between);
        expect(window.drawn, everyElement(isTrue));
        await window.say(on: false);
        expect(window.alone, isFalse);
      },
    );
  }

  testWidgets(
    'a window that the viewer has made small has its controls after a '
    'moment',
    (tester) async {
      final window = _Window(tester);
      await window.show();
      await window.resize(_pip);
      expect(window.alone, isTrue);
      await tester.pump(AppInPip.apart);
      expect(window.alone, isFalse);
      // From there it is as any other: a little smaller is no small window.
      await window.resize(const Size(200, 120));
      expect(window.alone, isFalse);
    },
  );

  testWidgets('a window that is turned, or gives up a third, or is one half of '
      'a split screen, is no small one', (tester) async {
    final window = _Window(tester);
    await window.show();
    await window.resize(_whole.flipped);
    await window.resize(const Size(560, 390));
    await window.resize(_whole);
    // The bar between the two halves takes its share.
    await window.resize(Size(_whole.width / 2 - 16, _whole.height));
    expect(window.drawn, everyElement(isFalse));
  });

  testWidgets('it is over when the player goes in the middle of it', (
    tester,
  ) async {
    final window = _Window(tester);
    await window.show();
    await window.resize(_pip);
    // A timer that runs on would fail the test.
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('where the app is never the small window its size says nothing', (
    tester,
  ) async {
    final window = _Window(tester, canBe: false);
    await window.show();
    await window.resize(_pip);
    expect(window.drawn, everyElement(isFalse));
  });
}
