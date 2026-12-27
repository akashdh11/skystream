// Whether the app names the licence of everything it ships (plan 6F, R5).
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart' show Uint8List, rootBundle;
import 'package:flutter_test/flutter_test.dart';

import '../../tool/src/third_party_licences.dart';

void main() {
  final licences = ThirdPartyLicences(Directory.current);
  final entries = [
    for (final entry in File(
      ThirdPartyLicences.path,
    ).readAsStringSync().split('\n${'-' * 80}\n'))
      (
        names: entry.substring(0, entry.indexOf('\n\n')).split('\n'),
        text: entry.substring(entry.indexOf('\n\n') + 2),
      ),
  ];
  final names = {for (final entry in entries) ...entry.names};

  test('every library of the engine and every Go module has its licence', () {
    final jars = licences.engineJars();
    final modules = licences.goModules();
    expect(jars.length, greaterThan(50));
    expect(modules.length, greaterThan(50));
    expect(
      {
        for (final jar in jars) ?ThirdPartyLicences.libraryOf(jar)?.$1,
        ...modules,
      }.difference(names),
      isEmpty,
    );
  });

  test('a library without a line is found', () {
    expect(() => ThirdPartyLicences.libraryOf('new-1.0.jar'), throwsStateError);
    expect(
      ThirdPartyLicences.libraryOf('kotlinx-io-core-jvm-0.9.1.jar')!.$1,
      'kotlinx-io',
    );
    expect(
      ThirdPartyLicences.libraryOf('kotlin-reflect-2.4.0.jar')!.$1,
      'Kotlin',
    );
    expect(ThirdPartyLicences.libraryOf('engine-core.jar'), isNull);
  });

  test('every library that the Android builds name has its licence', () {
    final libraries = licences.androidCoordinates();
    expect(libraries, contains('com.android.tools:desugar_jdk_libs'));
    expect(libraries.length, greaterThan(8));
    for (final library in libraries) {
      final known = [
        for (final MapEntry(key: start, value: name)
            in ThirdPartyLicences.androidLibraries.entries)
          if (library.startsWith(start)) name,
      ];
      expect(known, hasLength(1), reason: '$library needs a line and a text');
      expect(names, contains(known.single), reason: library);
    }
  });

  test('the file is what the tool writes', () {
    expect(
      licences.isCurrent,
      isTrue,
      reason: 'run `dart run tool/third_party_licences.dart`',
    );
  });

  test('no entry is a promise to write one, and none is empty', () {
    for (final (:names, :text) in entries) {
      expect(text.trim().length, greaterThan(100), reason: '$names');
      expect(text, isNot(contains('TODO')), reason: '$names');
    }
  });

  test('the parts that ask for more than their text have it', () {
    String textOf(String name) => [
      for (final entry in entries)
        if (entry.names.contains(name)) entry.text,
    ].join('\n');
    // The one AGPL file, by name, with where it is and where its source is.
    final agpl = textOf('ios-tools (OpenJDK Mobile)');
    expect(agpl, contains('symbol_keeper.cpp'));
    expect(agpl, contains('https://github.com/openjdk-mobile/ios-tools'));
    expect(agpl, contains('GNU AFFERO GENERAL PUBLIC LICENSE'));
    for (final name in ['TorrServer', 'CloudStream', 'NewPipeExtractor']) {
      expect(textOf(name), contains('https://github.com/'), reason: name);
    }
    expect(textOf('OpenJDK'), contains('CLASSPATH'));
    expect(textOf('desugar_jdk_libs'), contains('CLASSPATH'));
    expect(
      textOf('desugar_jdk_libs'),
      contains('https://github.com/google/desugar_jdk_libs'),
    );
    // Under the GPL and changed: that has to be said.
    for (final name in ['SkyStream Dev', 'Streamlah']) {
      expect(textOf(name), contains('by Latrixz'), reason: name);
    }
    for (final name in [
      'TorrServer',
      'CloudStream',
      'SkyStream Dev',
      'Streamlah',
    ]) {
      expect(
        textOf(name),
        contains('SkyStream ships it changed'),
        reason: name,
      );
    }
    // Under the MPL: where each one's source is, and that of the module which
    // stands in for another.
    expect(textOf('Rhino'), contains('https://github.com/mozilla/rhino'));
    final torrent = textOf('github.com/anacrolix/torrent');
    expect(torrent, contains('https://github.com/tsynik/torrent, version v'));
    for (final (:names, :text) in entries) {
      if (!text.contains('Mozilla Public License')) continue;
      for (final name in names) {
        expect(text, contains('https://'), reason: name);
        if (name.startsWith('github.com/')) {
          expect(text, contains('\n$name: https://'), reason: name);
        }
      }
    }
  });

  test('the app takes the file along', () {
    expect(
      File('pubspec.yaml').readAsStringSync(),
      contains('\n  licenses:\n    - ${ThirdPartyLicences.path}\n'),
    );
  });

  // Flutter's tool takes them by itself: the first from LICENSE, the others
  // from the file that pubspec.yaml names. The licences' page reads them there.
  test("the bundle has SkyStream's own licence, once, and those of what is no "
      'Dart package', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final packed = await rootBundle.load('NOTICES.Z');
    final entries = [
      for (final entry
          in utf8
              .decode(gzip.decode(Uint8List.sublistView(packed)))
              .split('\n${'-' * 80}\n'))
        (
          names: entry.substring(0, entry.indexOf('\n\n')).split('\n'),
          text: entry.substring(entry.indexOf('\n\n') + 2),
        ),
    ];
    final own = entries.singleWhere((e) => e.names.contains('skystream'));
    expect(own.text, contains('GNU GENERAL PUBLIC LICENSE'));
    expect(own.text, contains('Version 3, 29 June 2007'));
    expect(
      {for (final (:names, text: _) in entries) ...names},
      containsAll([
        'ASM',
        "Mozilla's root certificates",
        'OpenJDK',
        'Public Suffix List',
        'QuickJS',
      ]),
    );
  });
}
