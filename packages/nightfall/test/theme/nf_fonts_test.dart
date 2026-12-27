import 'package:flutter/foundation.dart' show LicenseRegistry;
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter/widgets.dart'
    show FontWeight, TextDirection, TextPainter, TextSpan, TextStyle;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/src/theme/nf_fonts.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('one family name, four weights', () {
    expect(
      [NfFonts.family, NfFonts.package, NfFonts.qualifiedFamily],
      ['Instrument Sans', 'nightfall', 'packages/nightfall/Instrument Sans'],
    );
    expect(NfFonts.weights, {400, 500, 600, 700});
  });

  // No test can draw with a device's fonts. Their names were chosen by looking:
  // each draws a text of 500 in medium or regular on iPhone and Mac, where it
  // stood in bold.
  test("the letters it lacks come from the device's fonts, by their names", () {
    expect(NfFonts.fallback, [
      // Android and Linux. It stays the first: Apple has no font called so.
      'sans-serif',
      // Apple: Cyrillic, Greek, single letters of Vietnamese and Azerbaijani.
      '.AppleSystemUIFont',
      // Apple: Kannada; Hindi and Marathi; Bengali and Assamese; Gujarati;
      // Punjabi; Tamil; Malayalam; Hebrew.
      'Noto Sans Kannada',
      'Kohinoor Devanagari',
      'Kohinoor Bangla',
      'Kohinoor Gujarati',
      'Mukta Mahee',
      'Tamil Sangam MN',
      'Malayalam Sangam MN',
      'Arial Hebrew',
    ]);
  });

  // Loaded is not the same as usable: the faces must answer to the family name
  // the theme will ask for, at each of the four weights. It comes first, before
  // any test that awaits a load of its own, so a load that the package's test
  // config did not await would fail it (1C-2 review).
  test('the family typesets in Instrument Sans, one design per weight', () async {
    await loadNfFonts(assetPrefix: '');
    // At 1000 px an em is 1000 font units, so a glyph is as wide as its advance
    // in the font file: these are the advances of "H" in the four cuts. Ahem,
    // the test environment's stand-in for a font that is not loaded, would
    // answer 1000 for every glyph.
    const advance = {400: 736, 500: 731, 600: 725, 700: 720};
    expect(advance.keys.toSet(), NfFonts.weights);
    for (final MapEntry(key: weight, value: units) in advance.entries) {
      final painter = TextPainter(
        text: TextSpan(
          text: 'H',
          style: TextStyle(
            fontFamily: NfFonts.qualifiedFamily,
            fontSize: 1000,
            fontWeight: FontWeight.values[weight ~/ 100 - 1],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      expect(painter.width, closeTo(units, 0.5), reason: 'weight $weight');
      painter.dispose();
    }
  });

  // Stays above the next test, which registers the licence by hand and would
  // hide a loadNfFonts that forgot to.
  test('loadNfFonts alone lists the OFL text under the family name', () async {
    await loadNfFonts(assetPrefix: '');
    final entries = await LicenseRegistry.licenses.toList();
    final ours = entries.where((e) => e.packages.contains(NfFonts.family));
    expect(ours, hasLength(1));
    expect(
      ours.single.paragraphs.map((p) => p.text).join('\n'),
      allOf(
        contains('Copyright 2022 The Instrument Sans Project Authors'),
        contains('SIL OPEN FONT LICENSE Version 1.1'),
      ),
    );
  });

  test('loadNfFonts loads the family and registers the OFL exactly once, however often it is called', () async {
    expect(
      await rootBundle.loadString('fonts/OFL.txt'),
      allOf(
        contains('SIL OPEN FONT LICENSE Version 1.1'),
        contains('Copyright 2022 The Instrument Sans Project Authors'),
      ),
    );
    final first = loadNfFonts(assetPrefix: '');
    expect(identical(first, loadNfFonts(assetPrefix: '')), isTrue);
    await first;
    NfFonts.registerLicence(asset: 'fonts/OFL.txt');
    final entries = await LicenseRegistry.licenses.toList();
    expect(
      entries.where((e) => e.packages.contains(NfFonts.family)),
      hasLength(1),
    );
  });
}
