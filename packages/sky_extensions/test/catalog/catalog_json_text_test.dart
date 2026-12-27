// JSON gone through as text (plan 6C-1), against `jsonDecode`: what it reads
// and refuses, and what each part of it is.
import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_extensions/src/catalog/catalog_json_text.dart';
import 'package:sky_test/thread_time.dart';

/// Expects [text] read here as `jsonDecode` reads it: refused alike, or the
/// same value, members and elements. Values are compared as Dart prints them:
/// `1e400`, an infinity, has no JSON to compare. Answers whether it is JSON.
bool _readsAlike(String text) {
  final shown = jsonEncode(text.length > 200 ? text.substring(0, 200) : text);
  final Object? decoded;
  try {
    decoded = jsonDecode(text);
  } on FormatException {
    expect(() => jsonValueIn(text), throwsFormatException, reason: shown);
    return false;
  }
  final root = jsonValueIn(text);
  expect('${jsonDecodeAt(text, root)}', '$decoded', reason: shown);
  expect(isJsonObject(text, root), decoded is Map, reason: shown);
  expect(isJsonList(text, root), decoded is List, reason: shown);
  expect(
    '${{for (final MapEntry(:key, :value) in jsonMembersIn(text, root).entries) key: jsonDecodeAt(text, value)}}',
    '${decoded is Map ? decoded : const <String, Object?>{}}',
    reason: shown,
  );
  expect(
    '${[for (final span in jsonElementsIn(text, root)) jsonDecodeAt(text, span)]}',
    '${decoded is List ? decoded : const <Object?>[]}',
    reason: shown,
  );
  return true;
}

void main() {
  test('reads what jsonDecode reads, and refuses what it refuses', () {
    const json = [
      'null', 'true', 'false', '0', '-0', '-0.0', '1.0', '1e20', '1E+2', //
      '12.5e-3', '1e400', '9223372036854775808', '""', '[]', '{}', '[ ]',
      '{ }', ' \t\r\n[1 , 2]\n', '{"a" : 1 , "a" : [2]}', r'{"\u0061":1}',
      r'"\"\\\/\b\f\n\r\t\u00e9\uD83D\ude00"', r'"\ud800"', '"\ud800"',
      '"\u007f\u2028é😀"', '[[[]],{"a":{"b":[{}]}}]', '[{"a":"]}"}]',
    ];
    const not = [
      '', ' ', '[', ']', '{', '[1', '[1,]', '[,1]', '[1 2]', '[1}', '{"a"}', //
      '{"a":}', '{"a":1,}', '{a:1}', '{1:1}', '{"a" 1}', '{"a":1]', '[]]',
      '1 2', '[] x', '01', '-01', '1.', '.5', '-', '+1', '1e', '1e+', '0x1',
      'NaN', 'tru', 'nul', 'True', 'truee', "'a'", '"', '"a', r'"\"',
      r'"\x"', r'"\u12"', r'"\u12g4"', '"\n"', '"\u0000"', '\ufeff[]',
      '[\u00a01]', '[1,\u000b2]', '//c\n1', '[1/**/]',
    ];
    for (final text in json) {
      expect(_readsAlike(text), isTrue, reason: text);
    }
    for (final text in not) {
      expect(_readsAlike(text), isFalse, reason: jsonEncode(text));
    }
  });

  test('reads random texts as jsonDecode does, spoiled ones too', () {
    const bits = [
      '{', '}', '[', ']', ',', ':', '"', '"a"', '1', '0', '-', '.', 'e', '+', //
      '1e20', '01', 'true', 'nul', ' ', '\n', r'\', r'"\u00e9"', r'\u12',
      '\ufeff', '\u00a0', '"a":1',
    ];
    final random = Random(61);
    String value(int depth) => switch (random.nextInt(depth > 4 ? 5 : 8)) {
      0 => '${random.nextInt(99) - 9}',
      1 => '"s${random.nextInt(9)}\\n"',
      2 => 'null',
      3 => '-1.5E+3',
      4 => 'true',
      5 || 6 =>
        '[${[for (var i = random.nextInt(4); i > 0; i--) value(depth + 1)].join(' , ')}]',
      _ =>
        '{${[for (var i = random.nextInt(4); i > 0; i--) '"k${random.nextInt(3)}": ${value(depth + 1)}'].join(',')}}',
    };
    var read = 0;
    const runs = 6000;
    for (var run = 0; run < runs; run++) {
      var text = value(0);
      if (run.isOdd) {
        final at = random.nextInt(text.length + 1);
        final end = random.nextBool() ? at : min(at + 1, text.length);
        text = text.replaceRange(at, end, bits[random.nextInt(bits.length)]);
      }
      if (_readsAlike(text)) read++;
    }
    expect(read, inInclusiveRange(runs ~/ 2, runs * 3 ~/ 4));
  });

  test('finds the elements one at a time, as they are asked for', () {
    // A mistake after the second: a text not read to its end first.
    const text = '[1,[2],}';
    final elements = jsonElementsIn(text, (start: 0, end: text.length));
    expect(elements.take(2), [(start: 1, end: 2), (start: 3, end: 6)]);
    expect(elements.toList, throwsFormatException);
  });

  test('says of a text whether it nests deeper than it may, once it is known '
      'to be JSON', () {
    for (final (text, depth) in [
      ('1', 0),
      ('[]', 0),
      ('[1]', 1),
      ('[[],{}]', 1),
      ('[{"a":[1]},[2]]', 3),
    ]) {
      expect(jsonValueIn(text, maxDepth: depth).end, text.length, reason: text);
      if (depth == 0) continue;
      expect(
        () => jsonValueIn(text, maxDepth: depth - 1),
        throwsA(isA<JsonTooDeep>()),
        reason: text,
      );
    }
    expect(() => jsonValueIn('[[[1]]', maxDepth: 1), throwsFormatException);
  });

  test('a text nested a million deep neither overflows nor takes longer than '
      'its length', () {
    const depth = 1000000;
    final lists = '${'[' * depth}${']' * depth}';
    final objects = '${'{"a":' * depth}1${'}' * depth}';
    late JsonSpan span;
    final used = threadTime(() {
      span = jsonValueIn(lists);
      jsonValueIn(objects);
    });
    expect(span, (start: 0, end: lists.length));
    expect(() => jsonValueIn('[' * depth), throwsFormatException);
    expect(used.inMilliseconds, lessThan(2000));
  });
}
