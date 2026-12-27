import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_extensions/src/model/answer_shape.dart';

void main() {
  test('an answer is told by its own bytes', () {
    Uint8List utf16(String text, {required bool bigEndian}) =>
        Uint8List.fromList([
          ...bigEndian ? const [0xFE, 0xFF] : const [0xFF, 0xFE],
          for (final unit in text.codeUnits)
            ...bigEndian ? [unit >> 8, unit & 0xFF] : [unit & 0xFF, unit >> 8],
        ]);
    Uint8List text(String text) => utf8.encode(text);
    for (final (body, shape) in [
      (text(''), ExtensionAnswerShape.empty),
      (text(' \r\n\t'), ExtensionAnswerShape.empty),
      (text('\ufeff'), ExtensionAnswerShape.empty),
      (text('<!DOCTYPE HTML>'), ExtensionAnswerShape.page),
      (text('\ufeff\n<html>'), ExtensionAnswerShape.page),
      (text('<!-- a note --><HTML>'), ExtensionAnswerShape.page),
      (
        text('<?xml version="1.0"?><html xmlns="x">'),
        ExtensionAnswerShape.page,
      ),
      (text('Warning: a notice\n<HTML>'), ExtensionAnswerShape.page),
      (utf16('<html>', bigEndian: false), ExtensionAnswerShape.page),
      (utf16('<html>', bigEndian: true), ExtensionAnswerShape.page),
      (text('{"page": "<html>"'), ExtensionAnswerShape.json),
      (text('\ufeff ['), ExtensionAnswerShape.json),
      (utf16('{"a": 1}', bigEndian: true), ExtensionAnswerShape.json),
      (text('<?xml version="1.0"?><rss>'), ExtensionAnswerShape.other),
      // XML without its first line, and what a page may open with.
      (text('<rss version="2.0"><channel>'), ExtensionAnswerShape.other),
      (text('<!DOCTYPE plist><plist>'), ExtensionAnswerShape.other),
      (text('<feed>'), ExtensionAnswerShape.other),
      (text('<rss><a href="<html>">'), ExtensionAnswerShape.page),
      (text('<P>hello'), ExtensionAnswerShape.page),
      (text('<script src="x">'), ExtensionAnswerShape.page),
      (text('<h1>Not here</h1>'), ExtensionAnswerShape.page),
      (text('<title'), ExtensionAnswerShape.page),
      // JSON opens with a bracket, and so does a README with a badge.
      (text('[![Build](https://a.test/b.svg)](x)'), ExtensionAnswerShape.other),
      (text('[Title](https://a.test)'), ExtensionAnswerShape.other),
      (text('[network]'), ExtensionAnswerShape.other),
      (text('{% raw %}'), ExtensionAnswerShape.other),
      (text('{a: 1}'), ExtensionAnswerShape.other),
      (text('[!<html>'), ExtensionAnswerShape.page),
      for (final opening in [
        ...['["', '[ {', '[\n[', '[-1', '[7', '[true', '[false,', '[null]'],
        ...['[]', '{"', '{\r\n\t"a"', '{}'],
        // Cut right after the bracket, or in a word.
        ...['[', '{', '[ ', '{\n', '[t', '[nul'],
      ])
        (text(opening), ExtensionAnswerShape.json),
      (utf16('[ {"a": 1}]', bigEndian: false), ExtensionAnswerShape.json),
      // Nothing but white space after the bracket, as far as is looked.
      (text('[${' ' * 5000}!'), ExtensionAnswerShape.json),
      (text('${'\n' * 5000}[!'), ExtensionAnswerShape.other),
      (text('#EXTM3U'), ExtensionAnswerShape.other),
      (text('7'), ExtensionAnswerShape.other),
      (
        Uint8List.fromList(const [0x50, 0x4B, 3, 4]),
        ExtensionAnswerShape.other,
      ),
      // Only the head is looked at.
      (text('${'x' * 5000}<html>'), ExtensionAnswerShape.other),
    ]) {
      expect(
        answerShapeOf(body),
        shape,
        reason: latin1.decode(body.take(40).toList()),
      );
    }
  });
}
