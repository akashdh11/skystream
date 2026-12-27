import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'support/extension_link_rules.dart' show trackedOrNewFiles;
import 'support/extension_name_rules.dart';

/// Two made-up names, for the rule's own tests.
final Set<int> _made = {fingerprintOf('glasshub'), fingerprintOf('4khdpod')};

int _hits(String text) => extensionNameViolations(
  'lib/x.dart',
  text,
  names: _made,
  longest: 8,
).length;

/// Text that could hold a name: no picture, no program, nothing above 3 MB.
bool _isText(List<int> bytes) =>
    bytes.length < 3 * 1024 * 1024 && !bytes.take(8 * 1024).contains(0);

void main() {
  for (final (text, form) in const [
    ("const name = 'GlassHub';", 'as it is written'),
    ('// glasshub.test answers', 'in lower case, a host'),
    ("'GLASS-HUB'", 'in capitals, with a hyphen'),
    ('final glass_hub = 1;', 'with an underscore'),
    ('class _GlassHubPage {}', 'a part of an identifier'),
    ('parseGlassHub()', 'the end of an identifier'),
    ("'4KHDPod | Dual'", 'one that starts with a digit'),
    ("'x4KHDPod'", 'after a letter, from its digit on'),
  ]) {
    test('a name is found $form', () => expect(_hits(text), 1));
  }

  for (final (text, form) in const [
    ('a glass hub', 'two words of a sentence'),
    ('glasshubs', 'a longer word'),
    ('eyeglasshub', 'the end of a longer word'),
    ('glass\nhub', 'two lines'),
    ('glas hub', 'another word'),
  ]) {
    test('no name is found in $form', () => expect(_hits(text), 0));
  }

  test('a violation says where, and never what', () {
    final found = extensionNameViolations(
      'lib/x.dart',
      "\nconst a = 'GlassHub';\n",
      names: _made,
      longest: 8,
    ).single;
    expect((found.path, found.line), ('lib/x.dart', 2));
    expect(found.detail, contains('column 19'));
    expect('$found'.toLowerCase(), isNot(contains('glasshub')));
  });

  test('the repository names no real extension', () {
    final found = [
      for (final path in trackedOrNewFiles())
        if (File(path).readAsBytesSync() case final bytes
            when _isText(bytes)) ...[
          ...extensionNameViolations(path, path),
          ...extensionNameViolations(
            path,
            utf8.decode(bytes, allowMalformed: true),
          ),
        ],
    ];
    expect(found, isEmpty, reason: found.join('\n'));
  });
}
