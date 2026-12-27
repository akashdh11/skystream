import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:nightfall/src/kit/text/nf_label_width.dart';

import '../../support/kit_harness.dart';

// Plan 7C, R5: at 200 % no word is broken and no label is cut where a smaller
// size keeps it whole.

/// A scale as Android 14 has it: small text grows more than large text.
final class _Bent extends TextScaler {
  const _Bent();

  @override
  double scale(double fontSize) =>
      fontSize < 15 ? fontSize * 2 : fontSize * 1.7;

  @override
  double get textScaleFactor => 2;
}

const String _long = 'Unterbrechungsfrei';

void _none() {}

RenderParagraph _paragraph(WidgetTester tester, String text) =>
    tester.renderObject<RenderParagraph>(
      find.descendant(of: find.text(text), matching: find.byType(RichText)),
    );

/// How large [text] is drawn, as a share of what the page's scale makes of it.
double _shareOf(WidgetTester tester, String text, TextScaler own) {
  final it = _paragraph(tester, text);
  final size = it.text.style!.fontSize!;
  return it.textScaler.scale(size) / own.scale(size);
}

void main() {
  testWidgets(
    'a text whose lines are counted is set smaller until it has room on them, '
    'and at its floor it is cut',
    (tester) async {
      const style = TextStyle(
        fontFamily: NfFonts.qualifiedFamily,
        fontWeight: FontWeight.w500,
        fontSize: 12,
      );
      Future<double> shareOf(
        String text, {
        TextScaler own = const TextScaler.linear(2),
        double least = 1,
      }) async {
        await pumpKit(
          tester,
          MediaQuery(
            data: MediaQueryData(textScaler: own),
            child: Center(
              child: SizedBox(
                width: 144,
                child: NfWholeWords(
                  texts: [(text, style)],
                  least: least,
                  lines: 2,
                  builder: (scaler) => Text(
                    text,
                    style: style,
                    textScaler: scaler,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ),
          ),
        );
        return _shareOf(tester, text, own);
      }

      bool isCut(String text) => _paragraph(tester, text).didExceedMaxLines;

      expect(await shareOf('Harbour master'), 1);
      expect(isCut('Harbour master'), isFalse);

      const three = 'Superintendent of the harbour';
      expect(await shareOf(three), inExclusiveRange(.5, 1));
      expect(isCut(three), isFalse);

      final long = 'The keeper of the harbour ' * 4;
      expect(await shareOf(long), closeTo(.5, .001));
      expect(isCut(long), isTrue);
      expect(await shareOf(long, least: 1.5), closeTo(.75, .001));

      // Not measured at ordinary sizes.
      expect(await shareOf(long, own: TextScaler.noScaling), 1);

      // One long word is not two lines of its pieces.
      expect(await shareOf(_long), inExclusiveRange(.5, 1));
      final word = _paragraph(tester, _long);
      expect(
        word.size.height,
        lessThan(1.5 * word.textScaler.scale(style.fontSize!)),
      );
      // What a hyphen joins may stand on two lines, each of them whole, and so may
      // a text without spaces.
      expect(await shareOf('Superintendent-Harbourmaster'), greaterThan(.6));
      expect(await shareOf('港の長い一日と灯台'), 1);
    },
  );

  testWidgets(
    'texts of one block are set smaller by one share, so that the longest word fits, and none is under its floor',
    (tester) async {
      for (final own in [const TextScaler.linear(2), const _Bent()]) {
        for (final (spacing, width, line, isSmaller) in [
          (0.0, 230.0, 'Short', true),
          // What stands between the letters doesn't shrink with them.
          (3.0, 280.0, 'Short', true),
          (0.0, 230.0, _long, true),
          // The line's word has no room at 140 %: it doesn't count.
          (0.0, 230.0, '$_long$_long$_long', true),
          (0.0, 400.0, 'Short', false),
          (0.0, 40.0, 'Short', false),
        ]) {
          const title = '$_long play';
          final titleStyle = TextStyle(
            fontFamily: NfFonts.qualifiedFamily,
            fontWeight: FontWeight.w500,
            fontSize: 16,
            letterSpacing: spacing,
            height: 1.3,
          );
          const lineStyle = TextStyle(
            fontFamily: NfFonts.qualifiedFamily,
            fontWeight: FontWeight.w500,
            fontSize: 13,
          );
          await pumpKit(
            tester,
            MediaQuery(
              data: MediaQueryData(textScaler: own),
              child: Center(
                child: SizedBox(
                  width: width,
                  child: NfWholeWords(
                    texts: [(title, titleStyle), (line, lineStyle)],
                    least: 1.4,
                    builder: (scaler) => Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(title, style: titleStyle, textScaler: scaler),
                        Text(line, style: lineStyle, textScaler: scaler),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
          final why = '$own, $spacing, "$line" in $width';
          final share = _shareOf(tester, title, own);
          expect(
            _shareOf(tester, line, own),
            closeTo(share, 1e-9),
            reason: why,
          );
          expect(share, isSmaller ? lessThan(1) : 1, reason: why);
          for (final (text, size) in [(title, 16.0), (line, 13.0)]) {
            expect(
              share * own.scale(size),
              greaterThanOrEqualTo(1.4 * size),
              reason: '$why: $text',
            );
          }
          if (isSmaller) {
            expect(
              _paragraph(tester, title).getMinIntrinsicWidth(double.infinity),
              inInclusiveRange(width - 8, width),
              reason: why,
            );
          }
        }
      }
    },
  );

  testWidgets(
    'no text goes under its floor for the word of another, on a phone where small text grows more than large text',
    (tester) async {
      const own = _Bent();
      const title = TextStyle(
        fontFamily: NfFonts.qualifiedFamily,
        fontWeight: FontWeight.w500,
        fontSize: 16,
      );
      const line = TextStyle(
        fontFamily: NfFonts.qualifiedFamily,
        fontWeight: FontWeight.w500,
        fontSize: 13,
      );
      final shares = <double>{};
      await pumpKit(
        tester,
        MediaQuery(
          data: const MediaQueryData(textScaler: own),
          child: Builder(
            builder: (context) {
              for (final texts in [
                [('Play', title), (_long, line)],
                [(_long, title), ('Play', line)],
              ]) {
                for (var width = 100.0; width < 400; width += 5) {
                  final it = nfWordScalerOf(
                    context,
                    texts,
                    width: width,
                    least: 1.4,
                  );
                  shares.add(it.scale(16) / own.scale(16));
                  for (final size in [16.0, 13.0]) {
                    expect(
                      it.scale(size),
                      inInclusiveRange(1.4 * size, own.scale(size)),
                      reason: '$texts in $width',
                    );
                  }
                }
              }
              return const SizedBox();
            },
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      // It did set some of them smaller.
      expect(shares.length, greaterThan(3));
    },
  );

  testWidgets(
    'at 100 % nothing is measured, and it may stand in a box that asks for sizes',
    (tester) async {
      final given = <TextScaler?>[];
      await pumpKit(
        tester,
        IntrinsicHeight(
          child: NfWholeWords(
            texts: const [(_long, TextStyle(fontSize: 16))],
            builder: (scaler) {
              given.add(scaler);
              return const Text(_long, style: TextStyle(fontSize: 16));
            },
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(given, [null]);
    },
  );

  testWidgets(
    'an empty state in large text breaks no word of its title or its text, and sets both by one share',
    (tester) async {
      const own = TextScaler.linear(2);
      const title = 'Add a $_long$_long';
      const body = 'Nothing is here yet.';
      await pumpKit(
        tester,
        const Center(
          child: NfEmptyState(icon: NfIcons.film, title: title, body: body),
        ),
        textScale: 2,
      );
      expect(tester.takeException(), isNull);
      final words = _paragraph(tester, title);
      expect(
        words.getMinIntrinsicWidth(double.infinity),
        inInclusiveRange(
          words.constraints.maxWidth - 8,
          words.constraints.maxWidth,
        ),
      );
      expect(_shareOf(tester, title, own), inExclusiveRange(.5, 1));
      expect(
        _shareOf(tester, body, own),
        closeTo(_shareOf(tester, title, own), 1e-9),
      );

      // In a side sheet it goes by the sheet's room, not by the window's.
      const short = 'Add $_long';
      await pumpKit(
        tester,
        const Center(
          child: SizedBox(
            width: 230,
            child: NfEmptyState(icon: NfIcons.film, title: short, room: 230),
          ),
        ),
        textScale: 2,
      );
      expect(tester.takeException(), isNull);
      expect(
        _paragraph(tester, short).getMinIntrinsicWidth(double.infinity),
        inInclusiveRange(222, 230),
      );
    },
  );

  testWidgets(
    'a picker title, a picker pill and the field that opens Search draw a label in large text smaller before they cut it, down to its size at 100 %',
    (tester) async {
      for (final (lines, room, scale, isWhole) in [
        // On one line, and on two where one word is longer than the line.
        (1, 300.0, 2.0, true),
        (2, 210.0, 2.0, true),
        (1, 150.0, 2.0, false),
        (1, 150.0, 1.0, false),
      ]) {
        await pumpKit(
          tester,
          Center(
            child: SizedBox(
              width: room,
              child: NfPickerTitle(
                title: '$_long play',
                lines: lines,
                onPressed: _none,
              ),
            ),
          ),
          textScale: scale,
        );
        final why = 'the title on $lines in $room x$scale';
        expect(tester.takeException(), isNull, reason: why);
        final words = _paragraph(tester, '$_long play');
        expect(words.didExceedMaxLines, !isWhole, reason: why);
        if (lines > 1) {
          expect(
            words.getMinIntrinsicWidth(double.infinity),
            lessThanOrEqualTo(words.constraints.maxWidth),
            reason: why,
          );
        }
        // Whatever its size, it lies in the control.
        final box = tester.getRect(find.byType(NfPickerTitle));
        final drawn = tester.getRect(find.text('$_long play'));
        expect(box.expandToInclude(drawn), box, reason: why);
      }
      for (final (label, room, scale, isWhole) in [
        ('All providers here', 220.0, 2.0, true),
        ('All providers here', 100.0, 2.0, false),
        ('All providers here', 100.0, 1.0, false),
      ]) {
        await pumpKit(
          tester,
          Center(
            child: SizedBox(
              width: room,
              child: NfPickerPill(label: label, onPressed: _none),
            ),
          ),
          textScale: scale,
        );
        final why = 'the pill in $room x$scale';
        expect(tester.takeException(), isNull, reason: why);
        expect(
          _paragraph(tester, label).didExceedMaxLines,
          !isWhole,
          reason: why,
        );
        final box = tester.getRect(find.byType(NfPickerPill));
        final drawn = tester.getRect(find.text(label));
        expect(box.expandToInclude(drawn), box, reason: why);
      }
      // The field that opens Search, narrow in Explore's header on a phone held
      // sideways.
      for (final (room, scale, isWhole) in [
        (120.0, 2.0, true),
        (80.0, 2.0, false),
        (120.0, 1.0, true),
      ]) {
        await pumpKit(
          tester,
          Center(
            child: SizedBox(
              width: room,
              child: const NfFieldButton(hint: 'Search', onPressed: _none),
            ),
          ),
          textScale: scale,
        );
        final why = 'the field in $room x$scale';
        expect(tester.takeException(), isNull, reason: why);
        expect(
          _paragraph(tester, 'Search').didExceedMaxLines,
          !isWhole,
          reason: why,
        );
        final box = tester.getRect(find.byType(NfFieldButton));
        final drawn = tester.getRect(find.text('Search'));
        expect(box.expandToInclude(drawn), box, reason: why);
      }
    },
  );

  testWidgets(
    'a name in a bar and a row of one line are set smaller before they are cut, and a poster without a picture keeps its words whole',
    (tester) async {
      for (final scale in [1.0, 2.0]) {
        await pumpKit(
          tester,
          const Align(
            alignment: Alignment.topCenter,
            child: SizedBox(
              width: 380,
              child: Column(
                children: [
                  NfPageHeader(
                    title: 'The Lighthouse Keeper',
                    onBack: _none,
                    backLabel: 'Back',
                  ),
                  SizedBox(
                    width: 200,
                    child: NfMenuRow(
                      label: 'None',
                      caption: 'Show nothing on Home',
                      oneLine: true,
                      onPressed: _none,
                    ),
                  ),
                  NfArtwork(
                    url: null,
                    kind: ArtworkKind.poster,
                    width: 109,
                    height: 164,
                    fallbackTitle: 'Lanterns',
                  ),
                ],
              ),
            ),
          ),
          textScale: scale,
        );
        expect(tester.takeException(), isNull);
        for (final text in [
          'The Lighthouse Keeper',
          'Show nothing on Home',
          'LANTERNS',
        ]) {
          final it = _paragraph(tester, text);
          expect(it.didExceedMaxLines, isFalse, reason: '$text x$scale');
          expect(
            it.getMinIntrinsicWidth(double.infinity),
            lessThanOrEqualTo(it.size.width + .5),
            reason: '$text x$scale',
          );
          expect(it.textSize.height, lessThan(80), reason: '$text x$scale');
        }
      }
    },
  );

  testWidgets("a menu row's name is whole in large text, though it is drawn "
      'smaller than the line under it', (tester) async {
    const name = 'Cinemeta Popular Movies and Series';
    for (final scale in [1.0, 1.5, 2.0]) {
      await pumpKit(
        tester,
        const Align(
          alignment: Alignment.topCenter,
          child: SizedBox(
            width: 336,
            child: NfMenuRow(label: name, caption: 'Stremio', onPressed: _none),
          ),
        ),
        textScale: scale,
      );
      expect(
        _paragraph(tester, name).didExceedMaxLines,
        isFalse,
        reason: '$scale',
      );
    }
  });
}
