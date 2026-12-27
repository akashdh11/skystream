// Task 1G-10: describeErrorForDisplay, the one function that turns an error into
// a short line with the credentials it knows by name removed (1G Ruling 23). The
// error panel shows it, the start-up failure screen will (1G-12), and v2's own
// error view still does, through a delegate. It was v2's, moved here, so these
// begin with v2's rules. The review of 1G-10 added two: a cut never splits a
// surrogate pair, and an error that cannot print itself is described by its
// type, because the start-up screens call it outside any guard.
import 'package:flutter/foundation.dart'
    show
        ErrorDescription,
        ErrorSummary,
        FlutterError,
        FlutterErrorDetails,
        TextTreeConfiguration;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show kRedactedPlaceholder;
import 'package:skystream/common/diagnostics/error_display.dart';

String _describe(Object exception) =>
    describeErrorForDisplay(FlutterErrorDetails(exception: exception));

/// Whether [text] holds no half of a surrogate pair. Dart has no `isWellFormed`:
/// a pair reads as one rune, and a half as a rune in the surrogate range.
bool _wellFormed(String text) =>
    text.runes.every((rune) => rune < 0xD800 || rune > 0xDFFF);

void main() {
  test('an error is described by its own text', () {
    expect(_describe(StateError('boom')), 'Bad state: boom');
  });

  test('a framework error is described by its summary, the first part of its '
      'report', () {
    final error = FlutterError.fromParts([
      ErrorSummary('A RenderFlex overflowed by 12 pixels.'),
      ErrorDescription('The overflowing RenderFlex has no clip behavior set.'),
    ]);

    expect(_describe(error), 'A RenderFlex overflowed by 12 pixels.');
  });

  test('line breaks and runs of spaces become single spaces', () {
    expect(
      _describe(Exception('  one\n   two\t\tthree  \n')),
      'Exception: one two three',
    );
  });

  test('a text over 240 characters is cut to 239 and ends in an ellipsis', () {
    final described = _describe(Exception('x' * 300));

    expect(described, hasLength(240));
    expect(described, endsWith('x…'));
    expect(
      described.substring(0, 239),
      'Exception: ${'x' * 300}'.substring(0, 239),
    );
  });

  test('a text of exactly 240 characters is left whole', () {
    // 'Exception: ' is 11 characters.
    final text = 'Exception: ${'x' * 229}';
    expect(text, hasLength(240));

    expect(_describe(Exception('x' * 229)), text);
    expect(_describe(Exception('x' * 230)), endsWith('…'));
  });

  test('a credential in the text is redacted', () {
    final described = _describe(
      Exception(
        'GET https://api.themoviedb.org/3/movie/550?api_key=supersecret123 '
        'failed with 401',
      ),
    );

    expect(described, isNot(contains('supersecret123')));
    expect(described, contains('api_key=$kRedactedPlaceholder'));
  });

  test('the cut comes before the redaction: what follows a very long value '
      'is gone with the rest of the first 2,000 characters', () {
    // Redacted first, ' tail' would be left behind the placeholder.
    expect(
      _describe(Exception('api_key=${'x' * 5000} tail')),
      'Exception: api_key=$kRedactedPlaceholder',
    );
  });

  test('the cut to 240 does not split a surrogate pair', () {
    // The clapperboard is two UTF-16 units. Its high half is the 239th unit, the
    // last one before the cut, so the cut steps back one unit and the emoji goes.
    final described = _describe(Exception('${'x' * 227}🎬yyy'));

    expect(described, 'Exception: ${'x' * 227}…');
    expect(_wellFormed(described), isTrue);
  });

  test('the cut to 240 keeps a surrogate pair that ends before it', () {
    final described = _describe(Exception('${'x' * 226}🎬yyy'));

    expect(described, 'Exception: ${'x' * 226}🎬…');
    expect(described, hasLength(240));
    expect(_wellFormed(described), isTrue);
  });

  test('the cut steps back from both ends of the high-surrogate range', () {
    // U+10000 is D800 DC00 and U+10FFFF is DBFF DFFF, the first and the last.
    for (final pair in ['\u{10000}', '\u{10FFFF}']) {
      final described = _describe(Exception('${'x' * 227}${pair}yyy'));

      expect(
        described,
        'Exception: ${'x' * 227}…',
        reason: pair.codeUnits.map((unit) => unit.toRadixString(16)).join(' '),
      );
    }
  });

  test('the cut to 2,000 does not split a surrogate pair either', () {
    // 2,000 units in, the high half of the clapperboard is the last one kept:
    // 'a', then 1,998 spaces, then the emoji. The spaces make the final text
    // short enough for the first cut to show in it.
    final text = 'a${' ' * 1998}🎬tail';
    expect(text.codeUnitAt(1999), 0xD83C, reason: 'the high half, at the cut');

    final described = _describe(_Says(text));

    expect(described, 'a');
    expect(_wellFormed(described), isTrue);
  });

  test('an error that cannot print itself is described by its type', () {
    expect(_describe(_Unprintable()), '_Unprintable');
  });

  test('a framework error whose report cannot be read is described by its '
      'type', () {
    expect(
      _describe(FlutterError.fromParts([_BrokenSummary()])),
      'FlutterError',
    );
  });

  // Backlog g30(a).
  test('an error that cannot name its type either is described by nothing, '
      'and nothing is thrown', () {
    expect(_describe(_Unprintable(nameless: true)), '');
  });

  // Backlog g30(b).
  test('a half of a surrogate pair that stands alone in the text becomes '
      'U+FFFD, and a whole pair stays', () {
    expect(
      _describe(_Says('a\uD800b')),
      'a\uFFFDb',
      reason: 'a lone high half',
    );
    expect(_describe(_Says('a\uDC00b')), 'a\uFFFDb', reason: 'a lone low half');
    expect(
      _describe(_Says('\uDC00\uD800!')),
      '\uFFFD\uFFFD!',
      reason: 'the halves of a pair in the wrong order are two lone halves',
    );
    expect(_describe(_Says('x\uD800')), 'x\uFFFD', reason: 'at the very end');
    expect(
      _describe(_Says('x\uD800\uE000')),
      'x\uFFFD\uE000',
      reason: 'a high half before a unit past the low halves is alone',
    );
    expect(_describe(_Says('🎬 take 2')), '🎬 take 2');
    expect(_wellFormed(_describe(_Says('\uD83C' * 300))), isTrue);
  });

  test('displayableText cuts like the summary and leaves no lone half', () {
    final text = '${'x' * 1999}🎬tail';
    expect(
      displayableText(text, 2000),
      'x' * 1999,
      reason: 'the pair is kept whole or left out',
    );
    expect(displayableText('ab\uDBFFcd', 10), 'ab\uFFFDcd');
    expect(displayableText('abc', 10), 'abc');
  });
}

/// An error whose text is exactly [text].
class _Says implements Exception {
  _Says(this.text);

  final String text;

  @override
  String toString() => text;
}

/// An error that cannot say what it is, and, when [nameless], cannot say what
/// type it is either.
class _Unprintable implements Exception {
  _Unprintable({this.nameless = false});

  final bool nameless;

  @override
  Type get runtimeType =>
      nameless ? throw StateError('runtimeType threw') : super.runtimeType;

  @override
  String toString() => throw StateError('toString threw');
}

/// A report whose summary cannot be put into words.
class _BrokenSummary extends ErrorSummary {
  _BrokenSummary() : super('broken');

  @override
  String toDescription({TextTreeConfiguration? parentConfiguration}) =>
      throw StateError('toDescription threw');
}
