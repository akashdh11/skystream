import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart' show FormFactorPreset;

import '../../support/kit_harness.dart';

// Plan 7C, R5: a text that ends in dots is clipped to its own box, and the marks
// under Kannada's letters reach out of a line.

/// Plain letters, and one with a comma under it.
const _long = 'The Long Way Round the Lighthouse at Glass Harbor';
const _low = 'The Long Way Round the Ķeizarmežs Lighthouse';

void main() {
  RenderParagraph drawn(WidgetTester tester) =>
      tester.renderObject<RenderParagraph>(find.byType(RichText));

  Future<double> pump(
    WidgetTester tester,
    String text, {
    String? heard,
    double? most,
    int lines = 1,
    double? height,
  }) async {
    await pumpKit(
      tester,
      SizedBox(
        width: 120,
        child: Align(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: most ?? double.infinity),
            child: NfLettersFeet(
              child: Text(
                text,
                semanticsLabel: heard,
                maxLines: lines,
                softWrap: lines > 1,
                overflow: TextOverflow.ellipsis,
                style: height == null ? null : TextStyle(height: height),
              ),
            ),
          ),
        ),
      ),
      preset: FormFactorPreset.phonePortrait,
    );
    expect(tester.takeException(), isNull);
    return tester.getSize(find.byType(NfLettersFeet)).height;
  }

  testWidgets('a text that fits has its own box', (tester) async {
    final height = await pump(tester, 'Ice');
    expect(drawn(tester).didExceedMaxLines, isFalse);
    expect(drawn(tester).size.height, height);
  });

  testWidgets('a text that is cut is as high as one that fits, and has room '
      'under its letters', (tester) async {
    final line = await pump(tester, 'Ice');
    for (final heard in [null, 'Harbor']) {
      for (final most in [null, line]) {
        final reason = 'heard $heard, at most $most';
        expect(
          await pump(tester, _low, heard: heard, most: most),
          line,
          reason: reason,
        );
        expect(drawn(tester).didExceedMaxLines, isTrue, reason: reason);
        expect(drawn(tester).size.height, 1.5 * line, reason: reason);
        expect(
          tester.getTopLeft(find.byType(RichText)),
          tester.getTopLeft(find.byType(NfLettersFeet)),
          reason: reason,
        );
      }
    }
    expect(await pump(tester, _low, lines: 2), 2 * line);
    expect(drawn(tester).size.height, 3 * line);
  });

  testWidgets(
    'plain letters have no other box, but where the line is too low for '
    'them',
    (tester) async {
      final line = await pump(tester, 'Ice');
      for (final text in [_long, 'It’s a Long Way – Round the Lighthouse']) {
        expect(await pump(tester, text), line);
        expect(drawn(tester).didExceedMaxLines, isTrue);
        expect(drawn(tester).size.height, line, reason: text);
      }
      final low = await pump(tester, 'Ice', height: 1.1);
      expect(await pump(tester, _long, height: 1.1), low);
      expect(drawn(tester).size.height, 1.5 * low);
    },
  );

  testWidgets('a text that changes in its place takes its new height with it', (
    tester,
  ) async {
    final text = ValueNotifier('Ice');
    addTearDown(text.dispose);
    // A row whose width is known and that has room for two lines and no more, as
    // a list has it.
    Future<void> pumpIn(double room) => pumpKit(
      tester,
      Align(
        alignment: Alignment.topCenter,
        child: SizedBox(
          width: 120,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ConstrainedBox(
                constraints: BoxConstraints(maxHeight: room),
                child: ValueListenableBuilder(
                  valueListenable: text,
                  builder: (context, words, _) => NfLettersFeet(
                    child: Text(
                      words,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 14),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      preset: FormFactorPreset.phonePortrait,
    );
    double height() => tester.getSize(find.byType(NfLettersFeet)).height;
    await pumpIn(200);
    final line = height();
    await pumpIn(2 * line);
    expect(height(), line);
    text.value = _low;
    await tester.pump();
    expect(height(), 2 * line);
    expect(drawn(tester).size.height, 3 * line);
    text.value = 'Ice';
    await tester.pump();
    expect(height(), line);
    expect(drawn(tester).size.height, line);
  });
}
