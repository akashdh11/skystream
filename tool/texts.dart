import 'dart:io';

import 'src/texts.dart';

/// Writes the texts that the app loads, one file for each language, from the arb
/// files. Run it from the repository root, right after `flutter gen-l10n`:
///
///     dart tool/texts.dart
///
/// What it writes is committed (test/l10n/loaded_texts_test.dart compares it). It
/// ends with an error, and writes nothing, at a text that it can't read.
void main() {
  final Map<String, String> files;
  try {
    files = makeTexts(readArbs());
  } on TextRefused catch (refused) {
    stderr.writeln('tool/texts.dart: $refused');
    exit(1);
  }
  final folder = Directory('$kTextsFolder/texts')..createSync(recursive: true);
  for (final file in folder.listSync()) {
    // A language that has gone.
    if (!files.containsKey(file.path.replaceAll(r'\', '/'))) file.deleteSync();
  }
  for (final MapEntry(key: path, value: text) in files.entries) {
    File(path).writeAsStringSync(text);
  }
}
