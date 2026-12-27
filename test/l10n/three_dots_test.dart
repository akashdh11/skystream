import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Android's screen reader counts three equal signs in a row: of "Loading" with
/// three single dots it said "Loading 3 Period". It doesn't count the one sign
/// "…".
void main() {
  test('no text ends in three single dots, in any language', () {
    final files = [
      for (final it in Directory('lib/l10n').listSync())
        if (it is File && it.path.endsWith('.arb')) it,
    ];
    expect(files, hasLength(greaterThan(40)));
    final found = [
      for (final file in files)
        for (final MapEntry(:key, :value) in (jsonDecode(
          file.readAsStringSync(),
        ) as Map<String, dynamic>).entries)
          if (!key.startsWith('@') && value is String && value.contains('...'))
            '${file.uri.pathSegments.last} $key: $value',
    ];
    expect(found, isEmpty, reason: 'write "…" in place of "..."');
  });
}
