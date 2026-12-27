// Who reads a setting that the sync carries (`SettingTravel.everywhere`).
//
// The sync, and a backup that is restored, change settings while the app is open.
// A provider that reads one as it is built and keeps the value goes on with the old
// one until the next start: a phone showed its old subtitle colour in Settings and
// in the player that way, with the new one in the store. So every file that reads
// such a setting stands in support/setting_readers.dart, and the test fails in both
// directions:
//  - a file that does and isn't listed: go by `storedPrefProvider`, `PrefValue` or
//    `MappedPref`, which follow by themselves, or add it to the list that is true of
//    it;
//  - a listed file that no longer does, or is gone: its line goes.
//
// The scan reads the syntax tree, so a comment is no finding. A value that is only
// written is none either, and nor is a setting's default.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/src/code_scope.dart';
import 'support/dart_sources.dart';
import 'support/setting_readers.dart';

void main() {
  test('the scan finds a read, and neither a write nor what follows', () {
    for (final (source, isRead) in [
      ('final a = prefs.peek(PrefKeys.exploreLanguage);', true),
      ('final a = prefs.watch(PrefKeys.exploreLanguage);', true),
      ('final a = _stored(PrefKeys.exploreLanguage);', true),
      ('const a = [PrefKeys.exploreLanguage];', true),
      ('final a = prefs.set(PrefKeys.exploreLanguage, b);', false),
      ('final a = ref.watch(storedPrefProvider(PrefKeys.partyName));', false),
      ('const a = PrefValue(PrefKeys.forYou);', false),
      ('final a = PrefValue(PrefKeys.forYou);', false),
      ('final a = const MappedPref(PrefKeys.language, decode: b);', false),
      ('final a = prefs.peek(PrefKeys.alwaysOnTop);', false),
      ('final a = PrefKeys.forYou.defaultValue;', false),
      ('/// Reads [PrefKeys.exploreLanguage].\nfinal a = 0;', false),
    ]) {
      expect(
        settingsReadIn(parseSource('lib/a.dart', source)),
        isRead ? isNotEmpty : isEmpty,
        reason: source,
      );
    }
  });

  test('whoever reads a setting that travels has the value as it is now', () {
    final found = {
      for (final file in loadSources(
        CodeScope(Directory.current)
            .dartFiles()
            .where((path) => path.startsWith('lib/')),
      ))
        if (settingsReadIn(file) case final keys when keys.isNotEmpty)
          file.path: keys,
    };
    final listed = {...kSettingHolders, ...kSettingReaders.keys};
    expect(listed, hasLength(kSettingHolders.length + kSettingReaders.length));
    expect([
      for (final MapEntry(key: path, value: keys) in found.entries)
        if (!listed.contains(path))
          for (final MapEntry(key: name, value: line) in keys.entries)
            '$path:$line reads $name, which the sync changes while the app is '
                'open: go by storedPrefProvider, or say in '
                'support/setting_readers.dart how it follows',
      for (final path in listed)
        if (!found.containsKey(path))
          '$path reads no such setting any more: take it out of '
              'support/setting_readers.dart',
    ], isEmpty);
  });
}
