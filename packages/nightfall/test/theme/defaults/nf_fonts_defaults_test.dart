import 'dart:convert' show jsonDecode;

import 'package:flutter/foundation.dart' show LicenseRegistry;
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/src/theme/nf_fonts.dart';

import 'asset_channel.dart';

/// `loadNfFonts` as an app calls it, with its defaults, in an isolate where it
/// has not run (this folder's `flutter_test_config.dart` loads nothing): the
/// faces and the licence come from `packages/nightfall/`, and the files are
/// those the bundle's font manifest lists (1C-2 review). The test loads for
/// itself, so it passes run alone too (1C Ruling 163).
void main() {
  final channel = AssetChannel();
  setUpAll(channel.install);

  test('with its defaults it loads an app\'s keys, packages/nightfall/: the four faces the font manifest lists, and the licence', () async {
    await loadNfFonts();
    expect(advanceOfH(), closeTo(736, 0.5));
    final faces = [
      for (final key in channel.asked)
        if (key.endsWith('.ttf')) key,
    ];
    expect(faces, [
      '${nightfallPrefix}fonts/InstrumentSans-Regular.ttf',
      '${nightfallPrefix}fonts/InstrumentSans-Medium.ttf',
      '${nightfallPrefix}fonts/InstrumentSans-SemiBold.ttf',
      '${nightfallPrefix}fonts/InstrumentSans-Bold.ttf',
    ]);
    // The manifest of the bundle lists exactly those files, for the family.
    final manifest = jsonDecode(
      await rootBundle.loadString('FontManifest.json'),
    ) as List<Object?>;
    final family = manifest.cast<Map<String, Object?>>().singleWhere(
      (f) => f['family'] == NfFonts.family,
    );
    expect([
      for (final font
          in (family['fonts']! as List<Object?>).cast<Map<String, Object?>>())
        '$nightfallPrefix${font['asset']}',
    ], faces);
    // The licence page reads the OFL from its own key, with the prefix.
    final entries = await LicenseRegistry.licenses.toList();
    final ours = entries.where((e) => e.packages.contains(NfFonts.family));
    expect(ours, hasLength(1));
    expect(channel.asked, contains('${nightfallPrefix}fonts/OFL.txt'));
    expect(
      ours.single.paragraphs.map((p) => p.text).join('\n'),
      contains('SIL OPEN FONT LICENSE Version 1.1'),
    );
  });
}
