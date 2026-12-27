// The words of a title's page that its provider sent, at any text size and in the
// direction they are read in (plan 4B).
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfPageHeader;
import 'package:sky_core/sky_core.dart';
import 'package:sky_test/sky_test.dart';
import 'package:skystream/common/extensions/title_service.dart'
    show LoadedTitle;

import '../../support/app_golden.dart';
import 'support/page_view_support.dart';
import 'support/sources_fakes.dart';

LoadedTitle _series({String name = 'Gypsy Jugglery', String? text}) {
  final series = skyLoaded(
    title: name,
    type: MultimediaContentType.series,
    episodes: episodesAt('https://site.test', 24),
  );
  return LoadedTitle(series.item.copyWith(description: text), series.origin);
}

RenderParagraph _paragraph(WidgetTester tester, Finder of) =>
    tester.renderObject<RenderParagraph>(
      find.descendant(of: of, matching: find.byType(RichText)).first,
    );

void main() {
  setUpAll(loadAppTestFonts);

  for (final (preset, scale) in [
    (FormFactorPreset.phonePortrait, 1.0),
    (FormFactorPreset.phonePortrait, 1.6),
    (FormFactorPreset.phonePortrait, 2.0),
    (FormFactorPreset.tabletPortrait, 2.0),
  ]) {
    testWidgets("the bar has room for the whole line of the title's name: "
        '${preset.name} at $scale', (tester) async {
      final page = await openTitle(
        tester,
        _series(),
        preset: preset,
        textScale: scale,
      );
      await page.land();
      tester
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position
          .jumpTo(600);
      await tester.pump();
      final line = _paragraph(
        tester,
        find.descendant(
          // In a bar on a phone, and else on a ground of its own.
          of: find.byWidgetPredicate(
            (it) =>
                it is NfPageHeader ||
                it.key == const ValueKey<String>('title-bar-name'),
          ),
          matching: find.text('Gypsy Jugglery'),
        ),
      );
      expect(
        line.size.height,
        greaterThanOrEqualTo(line.getMinIntrinsicHeight(line.size.width)),
      );
    });
  }

  testWidgets('a text that larger letters cut while the page is open gets its '
      'Read more', (tester) async {
    final page = await openTitle(
      tester,
      _series(text: 'Five words and no more. ' * 5),
    );
    await page.land();
    expect(findStop('title-read-more'), findsNothing);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    await tester.pumpAndSettle();
    expect(
      _paragraph(tester, find.textContaining('Five words')).didExceedMaxLines,
      isTrue,
    );
    expect(findStop('title-read-more'), findsOneWidget);
  });

  for (final preset in [FormFactorPreset.phonePortrait, FormFactorPreset.tv]) {
    testWidgets('an English name and text keep their direction in an Arabic '
        'page, each line of it: ${preset.name}', (tester) async {
      final page = await openTitle(
        tester,
        _series(name: 'Who Goes?', text: 'First line.\nThe second.'),
        preset: preset,
        locale: const Locale('ar'),
      );
      await page.land();
      // The place of a mark at the end of a line: right of its last letter.
      void expectEnds(Finder of, String line) {
        final drawn = _paragraph(tester, of);
        final all = drawn.text.toPlainText();
        final end = all.indexOf(line) + line.length;
        double at(int i) => drawn
            .getBoxesForSelection(
              TextSelection(baseOffset: i, extentOffset: i + 1),
            )
            .single
            .left;
        expect(at(end - 1), greaterThan(at(end - 2)), reason: line);
      }

      expectEnds(find.byKey(const ValueKey<String>('title-name')), 'Who Goes?');
      expectEnds(find.textContaining('First line.'), 'First line.');
      expectEnds(find.textContaining('First line.'), 'The second.');
    });
  }
}
