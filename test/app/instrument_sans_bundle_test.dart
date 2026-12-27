import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('the app bundle carries Instrument Sans 400-700 and its OFL', () async {
    final manifest = (jsonDecode(
      await rootBundle.loadString('FontManifest.json'),
    ) as List).cast<Map<String, Object?>>();
    final fonts =
        (manifest.singleWhere(
                  (f) => f['family'] == 'packages/nightfall/Instrument Sans',
                )['fonts']!
                as List)
            .cast<Map<String, Object?>>();
    expect(fonts.map((f) => f['weight']).toSet(), {400, 500, 600, 700});
    for (final f in fonts) {
      expect(
        (await rootBundle.load(f['asset']! as String)).getUint32(0),
        anyOf(0x00010000, 0x74727565),
      ); // TrueType
    }
    expect(
      await rootBundle.loadString('packages/nightfall/fonts/OFL.txt'),
      contains('Instrument Sans'),
    );
  });
}
