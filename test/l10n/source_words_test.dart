import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// One word for one thing on the title page, in the sources panel, in the
/// player, on the extensions' pages, in Library and where a site wants a check:
/// what a person picks to play or to save is a **source**. A **link** is only
/// its address, and nothing is called a stream.
void main() {
  const pages = [
    ...['title', 'sources', 'player', 'ext', 'catalogError'],
    ...['library', 'history', 'bookmark', 'check'],
  ];

  /// The texts of others that stand there too.
  const besides = {
    'addonSourcesSearchTooltip',
    'exploreNoAddonsHint',
    'exploreNoStreams',
    'nuvioSearchForStreams',
    'qualityNotGuaranteed',
    'settingsNuvioLine',
    'settingsStremioLine',
  };

  /// The texts that do mean the address.
  const ofTheAddress = {
    ...{'extensionOpenLink', 'sourcesNoLink', 'sourcesDebridUnlocking'},
    ...{'playerReasonNoPlayableAddress', 'playerReasonNoAnswer'},
    ...{'playerReasonLinkGone', 'playerReasonLinkNotRenewed'},
    'playerStartupElsewhereFailed',
    // What a person pastes to add an add-on.
    ...{'extAddonLink', 'extAddonHelp', 'extAddonSetUpElsewhere'},
    // A repository's, as it is given out: cloudstreamrepo://…
    'extAddHelpLink',
    // It has run out, and the same source or another one gives a new one.
    ...{'libraryReasonLink', 'libraryFindsLink'},
  };

  const otherWords = {
    'en': r'\b(?:links?|streams?)\b',
    'hi': 'लिंक|स्ट्रीम',
    'kn': 'ಲಿಂಕ್(?! ಆಗಿಲ್ಲ)|ಸ್ಟ್ರೀಮ್', // "isn't linked" is another thing
  };

  for (final MapEntry(key: language, value: words) in otherWords.entries) {
    test('$language calls a source a source', () {
      final texts = jsonDecode(
        File('lib/l10n/app_$language.arb').readAsStringSync(),
      ) as Map<String, dynamic>;
      expect([
        for (final MapEntry(:key, :value) in texts.entries)
          if ((pages.any(key.startsWith) || besides.contains(key)) &&
              !ofTheAddress.contains(key))
            if (RegExp(words, caseSensitive: false).hasMatch(_read('$value')))
              '$key: $value',
      ], isEmpty);
    });
  }

  // The Extensions page's own word. A borrowed one stood beside it once.
  test('kn calls an extension by one word', () {
    final texts = jsonDecode(
      File('lib/l10n/app_kn.arb').readAsStringSync(),
    ) as Map<String, dynamic>;
    expect('${texts['extensions']}', startsWith('ವಿಸ್ತರಣೆ'));
    expect([
      for (final MapEntry(:key, :value) in texts.entries)
        if ('$value'.contains('ಟೆನ್ಶನ್')) '$key: $value',
    ], isEmpty);
  });

  test('no text stands twice in one file', () {
    final files = Directory('lib/l10n')
        .listSync()
        .whereType<File>()
        .where((file) => file.path.endsWith('.arb'));
    expect(files, isNotEmpty);
    expect([
      for (final file in files)
        for (final key in _twice(file.readAsLinesSync())) '${file.path}: $key',
    ], isEmpty);
  });
}

/// What a person reads of [text]: a placeholder's name isn't read.
String _read(String text) =>
    text.replaceAll(RegExp(r'(?<!\w)\{\w+(?=[,}])'), '{');

/// The names that begin more than one line of a file with a name a line.
Iterable<String> _twice(List<String> lines) {
  final seen = <String>{};
  return [
    for (final line in lines)
      if (RegExp(r'^\s*"([A-Za-z]\w*)": "').firstMatch(line)?[1]
          case final name? when !RegExp(r'^\s{4}').hasMatch(line))
        if (!seen.add(name)) name,
  ];
}
