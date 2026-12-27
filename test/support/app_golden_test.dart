// The shared host for the app's own screens (1E Rulings 27 and 30): what a
// screen under lib/features/ is pumped on, and so what its goldens are drawn
// on. It stands in test/support/ beside the helper it tests.
import 'dart:async' show unawaited;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show FormFactor, NfContext, NfFonts;
import 'package:sky_test/sky_test.dart' show FormFactorPreset;
import 'package:skystream/l10n/generated/app_localizations.dart';

import 'app_golden.dart';

/// A provider a screen of the tests below reads.
final _answer = Provider<int>((ref) => 1);

void main() {
  setUpAll(loadAppTestFonts);

  testWidgets('a screen sits in a Scaffold on the app\'s black page, its text '
      'is not underlined and its strings are found', (tester) async {
    late BuildContext context;
    await pumpAppScreen(
      tester,
      Builder(
        builder: (c) {
          context = c;
          return const Text('screen');
        },
      ),
    );
    expect(Scaffold.maybeOf(context), isNotNull);
    expect(Theme.of(context).scaffoldBackgroundColor, context.nf.colors.base);
    expect(
      DefaultTextStyle.of(context).style.decoration,
      isNot(TextDecoration.underline),
      reason: 'Flutter\'s fallback style, where no Material sits above',
    );
    expect(AppLocalizations.of(context)?.settings, 'Settings');
  });

  testWidgets('it follows the preset, the locale and Reduce Motion', (
    tester,
  ) async {
    for (final (preset, locale, reduceMotion) in [
      (FormFactorPreset.phonePortrait, null, false),
      (FormFactorPreset.desktop, const Locale('hi'), true),
      (FormFactorPreset.tv, const Locale('ar'), true),
    ]) {
      late BuildContext context;
      await pumpAppScreen(
        tester,
        Builder(
          builder: (c) {
            context = c;
            return const SizedBox();
          },
        ),
        preset: preset,
        locale: locale,
        reduceMotion: reduceMotion,
      );
      expect(
        (
          context.nf.device,
          FormFactor.of(context).isTv,
          Localizations.localeOf(context).languageCode,
          MediaQuery.disableAnimationsOf(context),
        ),
        (
          preset.device,
          preset.isTv,
          locale?.languageCode ?? 'en',
          reduceMotion,
        ),
        reason: preset.name,
      );
    }
  });

  testWidgets('a right-to-left locale lays the screen out right to left, in '
      'its own strings; any other is left to right', (tester) async {
    for (final (locale, direction, settings) in [
      (null, TextDirection.ltr, 'Settings'),
      (const Locale('hi'), TextDirection.ltr, 'सेटिंग्स'),
      (const Locale('ar'), TextDirection.rtl, 'الإعدادات'),
    ]) {
      late BuildContext context;
      await pumpAppScreen(
        tester,
        Builder(
          builder: (c) {
            context = c;
            return const SizedBox();
          },
        ),
        locale: locale,
      );
      expect(
        (Directionality.of(context), AppLocalizations.of(context)!.settings),
        (direction, settings),
        reason: '${locale ?? 'no locale'}',
      );
    }
  });

  testWidgets('its overrides sit above the app: the home page reads them, and '
      'so does a route pushed later; with none the scope is there still', (
    tester,
  ) async {
    Widget page(BuildContext c, String name, {bool push = false}) => Consumer(
      builder: (_, ref, _) => GestureDetector(
        onTap: push
            ? () => unawaited(
                Navigator.of(c).push(
                  MaterialPageRoute<void>(builder: (c) => page(c, 'pushed')),
                ),
              )
            : null,
        child: Text('$name ${ref.watch(_answer)}'),
      ),
    );
    await pumpAppScreen(
      tester,
      Builder(builder: (c) => page(c, 'home', push: true)),
      overrides: [_answer.overrideWithValue(7)],
    );
    expect(find.text('home 7'), findsOneWidget);
    await tester.tap(find.text('home 7'));
    await tester.pumpAndSettle();
    expect(find.text('pushed 7'), findsOneWidget);
    await pumpAppScreen(tester, Builder(builder: (c) => page(c, 'home')));
    expect(find.text('home 1'), findsOneWidget);
  });

  test('Instrument Sans is loaded: "iiii" at 20 measures 19.2, where the '
      'test font gives 80', () {
    double width(String? family) {
      final painter = TextPainter(
        text: TextSpan(
          text: 'iiii',
          style: TextStyle(fontFamily: family, fontSize: 20),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final measured = painter.width;
      painter.dispose();
      return measured;
    }

    expect(width(NfFonts.qualifiedFamily), closeTo(19.2, 0.01));
    expect(
      width(null),
      80,
      reason: 'the test font is a square, an em wide, for every glyph',
    );
  });

  testWidgets('the Material Icons are loaded: two icons draw differently, '
      'where a missing font draws the same empty box for both', (tester) async {
    final key = GlobalKey();
    Future<List<int>> draw(IconData icon) async {
      await pumpAppScreen(
        tester,
        Center(
          child: RepaintBoundary(
            key: key,
            child: Icon(icon, size: 48, color: const Color(0xFFFFFFFF)),
          ),
        ),
      );
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final pixels = await tester.runAsync(() async {
        final image = await boundary.toImage();
        return (await image.toByteData())!.buffer.asUint8List();
      });
      return pixels!;
    }

    final link = await draw(Icons.link);
    final stream = await draw(Icons.stream);
    expect(listEquals(link, stream), isFalse);
  });
}
