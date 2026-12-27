// Plan 4E, Task 4E-12: "Preparing torrent…" over a page, with Cancel, while our
// own server gets a torrent ready for the person's other player.
import 'dart:async';

import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show confirmNf;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:sky_test/sky_test.dart';
import 'package:skystream/features/title/presentation/prepare_torrent.dart';

import '../../support/app_golden.dart';

const _presets = [
  FormFactorPreset.phonePortrait,
  FormFactorPreset.tabletPortrait,
  FormFactorPreset.desktop,
  FormFactorPreset.tv,
];

/// A page whose lower stop prepares something, for as long as the test says.
class _Page {
  _Page(this.tester);

  final WidgetTester tester;
  final works = <(CallScope, Completer<String>)>[];

  /// What each press came to, in the order they ended.
  final came = <String?>[];
  late BuildContext context;

  Future<void> pump({
    FormFactorPreset preset = FormFactorPreset.desktop,
    Locale? locale,
    double textScale = 1,
  }) async {
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpAppScreen(
      tester,
      Center(
        child: Builder(
          builder: (context) {
            this.context = context;
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const TestStop('above'),
                TestStop('play', autofocus: true, onActivate: play),
              ],
            );
          },
        ),
      ),
      preset: preset,
      locale: locale,
    );
    await tester.pump();
  }

  void play() => unawaited(
    whilePreparingTorrent<String>(context, (scope) {
      final work = Completer<String>();
      works.add((scope, work));
      return work.future;
    }).then(came.add),
  );

  Future<void> open() async {
    await press(tester, 'O');
    await settle();
  }

  /// Never `pumpAndSettle`: the alert's spinner is never still.
  Future<void> settle() async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 150));
    }
  }

  Future<void> ready(String address) async {
    works.last.$2.complete(address);
    await settle();
  }

  bool get isOpen => find.text('Preparing torrent…').evaluate().isNotEmpty;
}

void main() {
  setUpAll(loadAppTestFonts);

  for (final preset in _presets) {
    testWidgets('it says so until it is ready, and the focus goes back: '
        '${preset.name}', (tester) async {
      final page = _Page(tester);
      await page.pump(preset: preset);
      await page.open();
      expect(page.isOpen, isTrue);
      expectFocus('alert.cancel');
      expect(page.came, isEmpty);
      await page.ready('ready');
      expect(page.isOpen, isFalse);
      expect(page.came, ['ready']);
      expectFocus('play');
    });
  }

  testWidgets('Cancel, Back and Esc end the wait, and what comes after is '
      'dropped', (tester) async {
    final page = _Page(tester);
    await page.pump();
    for (final leave in [
      () => press(tester, 'O'),
      () => press(tester, 'B'),
      () => tester.sendKeyEvent(LogicalKeyboardKey.escape),
    ]) {
      await page.open();
      expect(page.isOpen, isTrue);
      final (scope, _) = page.works.last;
      expect(scope.isCancelled, isFalse);
      await leave();
      await tester.pump();
      expect(scope.isCancelled, isTrue);
      await page.settle();
      expect(page.isOpen, isFalse);
      expect(page.came.removeLast(), isNull);
      await page.ready('late');
      expect(page.came, isEmpty);
      expectFocus('play');
    }
  });

  testWidgets('a second OK on Play is no Cancel', (tester) async {
    final page = _Page(tester);
    await page.pump(preset: FormFactorPreset.tv);
    await press(tester, 'OO', between: const Duration(milliseconds: 100));
    await page.settle();
    expect(page.isOpen, isTrue);
    expect(page.works.single.$1.isCancelled, isFalse);
  });

  testWidgets('it takes the page with it, and one that has gone or lies under '
      'something begins nothing', (tester) async {
    final page = _Page(tester);
    await page.pump();
    await page.open();
    final (scope, _) = page.works.single;
    unawaited(
      confirmNf(
        page.context,
        title: 'Another question',
        confirmLabel: 'Yes',
        cancelLabel: 'No',
      ),
    );
    await page.settle();
    // It would close the question in the place of its own alert.
    await page.ready('ready');
    expect(find.text('Another question'), findsOneWidget);
    expect(page.came, isEmpty);
    page.play();
    await tester.pump();
    expect(page.works, hasLength(1));
    expect(page.came, [null]);
    await press(tester, 'B');
    await page.settle();
    expect(page.isOpen, isFalse);
    expect(page.came, [null, 'ready']);
    expect(scope.isCancelled, isTrue, reason: 'it is over');

    await page.open();
    await tester.pumpWidget(const SizedBox());
    expect(page.works.last.$1.isCancelled, isTrue);
  });

  for (final (preset, locale, scale) in const [
    (FormFactorPreset.phonePortrait, Locale('kn'), 2.0),
    (FormFactorPreset.phonePortrait, Locale('ar'), 1.0),
    (FormFactorPreset.tv, Locale('hi'), 1.0),
  ]) {
    testWidgets('it fits: ${preset.name}, $locale, text x$scale', (
      tester,
    ) async {
      final page = _Page(tester);
      await page.pump(preset: preset, locale: locale, textScale: scale);
      await page.open();
      expect(page.works, hasLength(1));
      expect(tester.takeException(), isNull);
    });
  }
}
