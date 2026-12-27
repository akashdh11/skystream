import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:nightfall/src/kit/text/nf_eyebrow.dart';

import '../support/kit_harness.dart';

void main() {
  test('nfCaps puts a title in capitals: the one helper that does', () {
    expect(nfCaps('Hollow Peak'), 'HOLLOW PEAK');
  });

  test('it changes the letters that have a case and leaves everything else as it is', () {
    expect(
      [
        nfCaps("Ocean's 8: Glass Harbor, 2024!"),
        nfCaps('ALREADY CAPS'),
        // Scripts that have no case come back as they were.
        nfCaps('नमस्ते'),
        nfCaps('ಕನ್ನಡ'),
        nfCaps(''),
      ],
      ["OCEAN'S 8: GLASS HARBOR, 2024!", 'ALREADY CAPS', 'नमस्ते', 'ಕನ್ನಡ', ''],
    );
  });

  group("a language's own capitals", () {
    test(
      'Turkish and Azerbaijani keep the dot of an i, and have none on an ı',
      () {
        for (final language in ['tr', 'az']) {
          expect(
            nfCaps('Sıradaki dizi', locale: Locale(language)),
            'SIRADAKİ DİZİ',
            reason: language,
          );
        }
        expect(nfCaps('Trending', locale: const Locale('de')), 'TRENDING');
        expect(nfCaps('Trending'), 'TRENDING');
      },
    );

    test('Greek ones have no accent, but for the word ή, and keep two vowels apart', () {
      const greek = Locale('el');
      expect(nfCaps('Δημοφιλή σήμερα', locale: greek), 'ΔΗΜΟΦΙΛΗ ΣΗΜΕΡΑ');
      expect(nfCaps('Ταινία ή σειρά', locale: greek), 'ΤΑΙΝΙΑ Ή ΣΕΙΡΑ');
      expect(nfCaps('Μάιος, προϊόν', locale: greek), 'ΜΑΪΟΣ, ΠΡΟΪΟΝ');
      expect(nfCaps('Σήμερα: Αΐντα', locale: greek), 'ΣΗΜΕΡΑ: ΑΪΝΤΑ');
    });
  });

  testWidgets("an eyebrow and a badge are in the app's language", (
    tester,
  ) async {
    await pumpKit(
      tester,
      Builder(
        builder: (context) => Localizations.override(
          context: context,
          locale: const Locale('tr'),
          child: const Column(
            children: [
              NfEyebrow('Dizi'),
              NfBadge(label: 'Yeni'),
            ],
          ),
        ),
      ),
    );
    expect(find.text('DİZİ'), findsOneWidget);
    expect(find.text('YENİ'), findsOneWidget);
  });
}
