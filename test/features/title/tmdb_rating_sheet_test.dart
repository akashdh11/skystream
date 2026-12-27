// The sheet with ten stars (batch 2, part B): by a finger, by keys, with the remote, to
// a screen reader, and in the languages that read the other way.
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfButton, NfIcons;
import 'package:sky_test/sky_test.dart';
import 'package:skystream/features/title/presentation/tmdb_rating_sheet.dart';

import '../../support/app_golden.dart';

/// What came of the sheet, once it has closed.
final class _Answer {
  bool isThere = false;
  TmdbRatingPicked? picked;

  /// The stars that were picked, or null for none.
  int? get stars => switch (picked) {
    TmdbStarsPicked(:final stars) => stars,
    _ => null,
  };
}

Future<_Answer> _open(
  WidgetTester tester, {
  double? rating,
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  Locale? locale,
  double textScale = 1,
}) async {
  final answer = _Answer();
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  late BuildContext page;
  await pumpAppScreen(
    tester,
    Builder(
      builder: (context) {
        page = context;
        return const SizedBox.expand();
      },
    ),
    preset: preset,
    locale: locale,
  );
  showTmdbRating(page, name: 'Glass Harbor', rating: rating).then((picked) {
    answer
      ..isThere = true
      ..picked = picked;
  }).ignore();
  await tester.pumpAndSettle();
  return answer;
}

/// How many stars are filled.
int _filled(WidgetTester tester) =>
    tester.widget<TmdbStars>(find.byType(TmdbStars)).stars;

/// The middle of star [number].
Offset _star(WidgetTester tester, int number) {
  final stars = find.descendant(
    of: find.byType(TmdbStars),
    matching: find.byIcon(NfIcons.starFilled),
  );
  return tester.getCenter(stars.at(number - 1));
}

NfButton _button(WidgetTester tester, String label) =>
    tester.widget<NfButton>(find.widgetWithText(NfButton, label));

void main() {
  setUpAll(loadAppTestFonts);

  testWidgets('a tap fills the stars up to it, and Save gives them', (
    tester,
  ) async {
    final answer = await _open(tester);
    expect(find.text('Rate on TMDB'), findsOneWidget);
    expect(find.text('Glass Harbor'), findsOneWidget);
    expect((_filled(tester), find.text('–').evaluate().length), (0, 1));
    expect(_button(tester, 'Save').onPressed, isNull);
    await tester.tapAt(_star(tester, 4));
    await tester.pumpAndSettle();
    expect(_filled(tester), 4);
    // Another tap picks anew, and saves nothing yet.
    await tester.tapAt(_star(tester, 6));
    await tester.pumpAndSettle();
    expect(_filled(tester), 6);
    await tester.tapAt(_star(tester, 4));
    await tester.pumpAndSettle();
    expect((answer.isThere, _filled(tester)), (false, 4));
    expect(find.text('4'), findsOneWidget);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect((answer.isThere, answer.stars), (true, 4));
  });

  testWidgets('a finger that is drawn over them fills them as it goes, and not '
      'past the ends', (tester) async {
    await _open(tester);
    final drag = await tester.startGesture(_star(tester, 3));
    await drag.moveTo(_star(tester, 5));
    await drag.moveTo(_star(tester, 9));
    await tester.pump();
    expect(_filled(tester), 9);
    await drag.moveBy(const Offset(600, 0));
    await tester.pump();
    expect(_filled(tester), 10);
    await drag.moveBy(const Offset(-1200, 0));
    await tester.pump();
    expect(_filled(tester), 1);
    await drag.up();
  });

  testWidgets("a rating by halves, which TMDB's own site gives, is shown as it "
      'is, and stays unless another is picked', (tester) async {
    final answer = await _open(tester, rating: 7.5);
    expect((_filled(tester), find.text('7.5').evaluate().length), (7, 1));
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect((answer.isThere, answer.picked), (true, null));
  });

  testWidgets(
    'a rating is taken back by a button that is there only with one',
    (tester) async {
      final answer = await _open(tester, rating: 7);
      expect(find.text('Cancel'), findsNothing);
      await tester.tap(find.text('Remove rating'));
      await tester.pumpAndSettle();
      expect(answer.picked, isA<TmdbRatingTakenBack>());
    },
  );

  testWidgets('with keys', (tester) async {
    final answer = await _open(
      tester,
      rating: 7,
      preset: FormFactorPreset.desktop,
    );
    Future<int> key(LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
      return _filled(tester);
    }

    expect(await key(LogicalKeyboardKey.arrowRight), 8);
    expect(await key(LogicalKeyboardKey.home), 1);
    expect(await key(LogicalKeyboardKey.arrowLeft), 1);
    expect(await key(LogicalKeyboardKey.end), 10);
    expect(await key(LogicalKeyboardKey.arrowRight), 10);
    expect(await key(LogicalKeyboardKey.arrowLeft), 9);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(answer.stars, 9);
  });

  testWidgets(
    'with the remote: the stars have the focus, ← and → stay on them, '
    'and Down goes to the buttons',
    (tester) async {
      final answer = await _open(
        tester,
        rating: 7,
        preset: FormFactorPreset.tv,
      );
      expectFocus('form.stars');
      await press(tester, 'RR');
      expectFocus('form.stars');
      expect(_filled(tester), 9);
      await press(tester, 'D');
      expect(focusedStopId(), isNot('form.stars'));
      await press(tester, 'U');
      expectFocus('form.stars');
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expect(answer.stars, 9);
    },
  );

  testWidgets('an OK on stars that nobody has changed does nothing', (
    tester,
  ) async {
    final answer = await _open(tester, preset: FormFactorPreset.tv);
    expectFocus('form.stars');
    await press(tester, 'O');
    await tester.pumpAndSettle();
    expect(answer.isThere, isFalse);
    expectFocus('form.stars');
  });

  testWidgets('from right to left the first star is on the right', (
    tester,
  ) async {
    await _open(
      tester,
      preset: FormFactorPreset.desktop,
      locale: const Locale('ar'),
    );
    expect(_star(tester, 1).dx, greaterThan(_star(tester, 10).dx));
    await tester.tapAt(_star(tester, 3));
    await tester.pumpAndSettle();
    expect(_filled(tester), 3);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle();
    expect(_filled(tester), 4);
  });

  testWidgets('to a screen reader they are one slider', (tester) async {
    final semantics = tester.ensureSemantics();
    await _open(tester, rating: 7);
    final node = tester.getSemantics(findStop('form.stars'));
    expect(
      node,
      isSemantics(
        label: 'Rate on TMDB',
        value: '7 of 10 stars',
        increasedValue: '8 of 10 stars',
        decreasedValue: '6 of 10 stars',
        hasIncreaseAction: true,
        hasDecreaseAction: true,
      ),
    );
    tester.semantics.performAction(
      find.semantics.byValue('7 of 10 stars'),
      SemanticsAction.increase,
    );
    await tester.pumpAndSettle();
    expect(_filled(tester), 8);
    semantics.dispose();
  });

  for (final (preset, scale) in [
    (FormFactorPreset.phonePortrait, 2.0),
    (FormFactorPreset.phoneLandscape, 2.0),
    (FormFactorPreset.tv, 1.0),
    (FormFactorPreset.tabletPortrait, 1.0),
  ]) {
    testWidgets('all of it fits: ${preset.name} at $scale', (tester) async {
      await _open(tester, rating: 7.5, preset: preset, textScale: scale);
      final window =
          Offset.zero & tester.view.physicalSize / tester.view.devicePixelRatio;
      final row = tester.getRect(find.byType(TmdbStars));
      expect(window.contains(row.topLeft), isTrue);
      expect(window.contains(row.bottomRight), isTrue);
      await tester.ensureVisible(find.text('Save'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}
