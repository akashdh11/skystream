/// What the licences' page has to show, from Flutter's registry (plan 6F, R5).
/// The page itself is licences_page_test.dart's.
library;

import 'dart:async';
import 'dart:io' show File;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_test/sky_test.dart' show kFrameBudget, lowestMaxHold;
import 'package:skystream/features/settings/application/licences.dart';

LicenseEntry _entry(List<String> names, [String text = 'A text.']) =>
    LicenseEntryWithLineBreaks(names, text);

void main() {
  setUp(LicenseRegistry.reset);
  tearDown(LicenseRegistry.reset);

  Future<List<LicencedPackage>> read() {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.listen(licencedPackagesProvider, (_, _) {});
    return container.read(licencedPackagesProvider.future);
  }

  test(
    'the app stands first, then the rest by name, whatever its letters, each '
    'with all of its licences',
    () async {
      LicenseRegistry.addLicense(
        () => Stream.fromIterable([
          _entry(['zlib'], 'One.'),
          _entry(['cs3_engine', 'skystream'], 'The GPL.'),
          _entry(['Kotlin']),
          _entry(['async']),
          _entry(['zlib'], 'Two.'),
        ]),
      );
      LicenseRegistry.addLicense(() => Stream.value(_entry(['Outfit'])));
      final packages = await read();
      expect(
        [for (final package in packages) package.name],
        ['skystream', 'async', 'cs3_engine', 'Kotlin', 'Outfit', 'zlib'],
      );
      expect(
        [
          for (final entry in packages.last.entries)
            entry.paragraphs.single.text,
        ],
        ['One.', 'Two.'],
      );
    },
  );

  test('a registry that fails says so', () async {
    LicenseRegistry.addLicense(() => Stream.error(StateError('no bundle')));
    await expectLater(read(), throwsStateError);
  });

  test('the paragraphs come licence by licence', () async {
    final licences = await licenceParagraphs([
      _entry(['a'], 'One,\nin two lines.\n\n    Set in.'),
      _entry(['a'], 'Two.'),
    ]);
    expect(
      [
        for (final licence in licences)
          [for (final part in licence) (part.text, part.indent)],
      ],
      [
        [('One, in two lines.', 0), ('Set in.', 1)],
        [('Two.', 0)],
      ],
    );
  });

  // Flutter's bundle has 1,750 entries, which arrive at once.
  test('neither gathering them nor splitting many holds the isolate for a '
      'frame', () async {
    final file = File('licenses/third_party.txt').readAsStringSync();
    final texts = [
      for (final entry in file.split('\n${'-' * 80}\n'))
        entry.substring(entry.indexOf('\n\n') + 2),
    ];
    final entries = [
      for (var i = 0; i < 1800; i++)
        _entry(['package ${i % 400}'], texts[i % texts.length]),
    ];
    LicenseRegistry.addLicense(() {
      final all = StreamController<LicenseEntry>();
      all.onListen = () {
        entries.forEach(all.add);
        unawaited(all.close());
      };
      return all.stream;
    });
    expect(await lowestMaxHold(read), lessThan(kFrameBudget));
    expect(
      await lowestMaxHold(() => licenceParagraphs(entries.sublist(0, 400))),
      lessThan(kFrameBudget),
    );
  }, timeout: const Timeout(Duration(minutes: 1)));
}
