// What the app tells of a CloudStream plugin's failure (plan 6D-4a): however
// much the engine sends, only its beginning is read.
library;

import 'dart:convert' show jsonEncode;

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show kRedactedPlaceholder;
import 'package:sky_extensions/src/cloudstream/cloudstream_words.dart';
import 'package:sky_extensions/src/cloudstream/ui/cloudstream_typed_texts.dart';

void main() {
  test('a short text stays as it is, a long one is cut to what is told', () {
    expect(cloudStreamWords('it broke'), 'it broke');
    expect(cloudStreamWords('ab ' * 400), hasLength(500));
    expect(cloudStreamWords('ab ' * 400, max: 200), hasLength(200));
  });

  test('of a text of any length, the scrub reads the first 4 KiB, and never '
      'half a character', () {
    final read = <String>[];
    String scrub(String text) {
      read.add(text);
      return text;
    }

    cloudStreamWords('ab ' * 1000000, scrub: scrub);
    // The film's sign stands across the window's end.
    cloudStreamWords('${'a' * 4095}\u{1F3AC} and more', scrub: scrub);
    expect([for (final text in read) text.length], [4096, 4095]);
  });

  test("a typed text that the window's end cuts is not told in part", () {
    const typed = 'open-sesame-77-and-a-long-way-to-go';
    final texts = CloudStreamTypedTexts()..note(1, 4, typed, password: false);
    // Each one before it goes, so that the cut one moves into what is told.
    final told = cloudStreamWords('$typed ' * 200, scrub: texts.without);
    expect(told.contains('open-'), isFalse);
    expect(cloudStreamWords('x$typed' * 200, scrub: texts.without), isNotEmpty);
    expect(
      cloudStreamWords('x$typed' * 200, scrub: texts.without).contains('open'),
      isFalse,
    );
  });

  group('a long typed text', () {
    // Pasted: a file of cookies on one line, and one of many lines.
    final line = List.generate(900, (i) => 'k$i=v${i * 7}').join(';');
    final lines = List.generate(900, (i) => 'line $i has ${i * 7}').join('\n');

    /// Whether [told] has any twelve characters of [typed] that stand together.
    bool tells(String told, String typed) => [
      for (var i = 0; i + 12 <= typed.length; i++) typed.substring(i, i + 12),
    ].any(told.contains);

    for (final (name, page) in [('one line', line), ('many lines', lines)]) {
      test('is not told, of $name, however the extension quotes it, and '
          "wherever the window's end cuts it", () {
        final typed = page.substring(0, 4090);
        final before = 'other words ' * 25;
        // Each length of text by how it is quoted.
        final quotes = {
          'whole': (typed, 'Bad value: $typed'),
          'whole, and longer than is kept': (page, 'Bad value: $page, it said'),
          'after others': (
            page.substring(0, 3900),
            '$before${page.substring(0, 3900)}',
          ),
          'its start': (typed, 'Bad value: ${typed.substring(0, 100)}...'),
          'its start, at the end': (
            typed,
            'Bad value: ${typed.substring(0, 30)}',
          ),
          'twice': (
            page.substring(0, 2050),
            'Bad ${page.substring(0, 2050)} and ${page.substring(0, 2050)}',
          ),
          'its start in the window': (
            page.substring(0, 4030),
            'Bad ${page.substring(0, 4030)} and ${page.substring(0, 4030)}',
          ),
        };
        for (final MapEntry(key: how, value: (text, said)) in quotes.entries) {
          final texts = CloudStreamTypedTexts()
            ..note(1, 4, text, password: false);
          final told = cloudStreamWords(said, scrub: texts.without);
          expect(tells(told, text), isFalse, reason: how);
          expect(told.startsWith(said.substring(0, 3)), isTrue, reason: how);
        }
      });
    }

    test('is not told by its start alone, of any length over 64, nor as JSON '
        'writes it, nor when many were typed', () {
      final page = List.generate(200, (i) => 'k$i="v${i * 7}"').join('\n');
      for (final length in [70, 200, 512, 2000]) {
        final typed = page.substring(0, length);
        final asJson = jsonEncode(typed);
        final texts = CloudStreamTypedTexts()
          ..note(1, 4, typed, password: length == 200);
        for (final said in [
          'Bad value: ${typed.substring(0, length - 3)}...',
          'Bad value: $asJson',
          'Bad value: ${asJson.substring(1, 66)}...',
        ]) {
          final told = cloudStreamWords(said, scrub: texts.without);
          expect(tells(told, typed), isFalse, reason: '$length');
          expect(told.startsWith('Bad value: '), isTrue, reason: '$length');
        }
      }

      final many = CloudStreamTypedTexts();
      final typed = [
        for (var i = 0; i < 9; i++)
          '$i${line.substring(i * 500, i * 500 + 490 + i)}',
      ];
      for (final (i, text) in typed.indexed) {
        many.note(1, i, text, password: false);
      }
      for (final text in typed) {
        final told = cloudStreamWords('Bad $text!', scrub: many.without);
        expect(tells(told, text), isFalse);
      }
    });

    test('that is an address leaves its site in what is said', () {
      final address = 'https://films.test/list?of=${'a1' * 40}';
      final texts = CloudStreamTypedTexts()
        ..note(1, 4, address, password: false);
      const said = 'Unable to reach https://films.test';
      expect(texts.without(said), said);
      expect(texts.without('Unable to reach $address').contains('a1'), isFalse);
    });

    test('goes as far as the longer one of two that begin alike', () {
      final longer = '${line.substring(0, 600)}${'z9' * 200}';
      final texts = CloudStreamTypedTexts()
        ..note(1, 4, line.substring(0, 700), password: false)
        ..note(1, 4, longer, password: false);
      final told = cloudStreamWords('Bad $longer!', scrub: texts.without);
      expect(told, 'Bad $kRedactedPlaceholder!');
    });
  });

  test("a secret by its name or its shape that runs over the window's end is "
      'not told in part; nothing else before it is just the placeholder', () {
    final run = 'a1B2c3' * 800;
    for (final said in [
      'it sent password="$run"',
      'it sent eyJ$run.eyJ$run.$run',
    ]) {
      expect(
        cloudStreamWords(said) == 'it sent',
        isTrue,
        reason: said.substring(0, 12),
      );
    }
    for (final said in [run, ' $run']) {
      expect(cloudStreamWords(said) == kRedactedPlaceholder, isTrue);
    }
  });
}
