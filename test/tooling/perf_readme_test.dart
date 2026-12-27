// The carried checks (1J-9): each check that an earlier plan carried to 1J has
// one row in tool/perf/README.md's "Carried checks" table, saying where it
// runs: in a suite, on an AVD, or by the owner. The owner copies the table's
// commands at 1J-8, so each one is safe to run on a device that holds the
// production app (1J Ruling F4).

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The README's "Carried checks" section: from its heading to the end.
String _carriedChecks() {
  final readme = File('tool/perf/README.md').readAsStringSync();
  return readme.substring(readme.indexOf('## Carried checks'));
}

/// Expects [command] to name the preview flavor and its channel, and, when it
/// is a `flutter test` on a device, to leave the installed app in place:
/// without `--no-uninstall` flutter test uninstalls an app id worked out before
/// the build, which on a fresh tree is the production app's.
void _expectSafe(String command) {
  expect(command, contains('--flavor preview'), reason: command);
  expect(
    command,
    contains('--dart-define=SKYSTREAM_CHANNEL=preview'),
    reason: command,
  );
  if (command.startsWith('flutter test ') && command.contains(' -d ')) {
    expect(command, contains('--no-uninstall'), reason: command);
  }
}

/// [path]'s text with each continued command joined into one line: a
/// comment's `// ` taken off, and every backslash at a line's end with the
/// line break and indent after it.
String _joined(String path) =>
    File(path)
        .readAsStringSync()
        .replaceAll(RegExp(r'^// ?', multiLine: true), '')
        .replaceAll(RegExp(r' *\\\n\s*'), ' ');

/// The README and the nine memory suites, whose headers give their commands.
const _memoryCommandFiles = [
  'tool/perf/README.md',
  'integration_test/perf/memory_calibration_test.dart',
  'integration_test/perf/memory_explore_stremio_test.dart',
  'integration_test/perf/memory_explore_test.dart',
  'integration_test/perf/memory_home_test.dart',
  'integration_test/perf/memory_library_test.dart',
  'integration_test/perf/memory_search_test.dart',
  'integration_test/perf/memory_shelf_test.dart',
  'integration_test/perf/memory_titles_test.dart',
  'integration_test/perf/memory_trim_test.dart',
];

void main() {
  // Rulings 3B-64 and 3B-65 (the 3B-11 re-review's N3, widened by the final
  // review's M6): a memory suite's out file keeps the suite's name, so that no
  // folder of a suite's holds a memory_tour.json, which compare.dart reads as
  // the tour's. And the trim's run copies what its driver writes, which the
  // suite's next run would replace.
  test('every --target command names its out file after its suite, and the '
      "trim's commands copy build/perf/trim.perf.json", () {
    final outs = <String, List<String>>{};
    for (final path in _memoryCommandFiles) {
      final text = _joined(path);
      for (final m in RegExp(
        r'--target integration_test/perf/(memory_[\w<>]+)_test\.dart'
        r' --out (\S+)',
      ).allMatches(text)) {
        (outs[path] ??= []).add(m[2]!);
        expect(
          m[2]!.split('/').last,
          '${m[1]}.memory_tour.json',
          reason: '$path: ${m[0]}',
        );
      }
    }
    expect(outs.map((path, found) => MapEntry(path, found.length)), {
      'tool/perf/README.md': 10,
      'integration_test/perf/memory_calibration_test.dart': 2,
      'integration_test/perf/memory_explore_stremio_test.dart': 1,
      'integration_test/perf/memory_explore_test.dart': 1,
      'integration_test/perf/memory_home_test.dart': 1,
      'integration_test/perf/memory_library_test.dart': 1,
      'integration_test/perf/memory_search_test.dart': 1,
      'integration_test/perf/memory_shelf_test.dart': 1,
      'integration_test/perf/memory_titles_test.dart': 1,
      'integration_test/perf/memory_trim_test.dart': 1,
    }, reason: 'each command found: $outs');
    for (final path in [
      'tool/perf/README.md',
      'integration_test/perf/memory_trim_test.dart',
    ]) {
      expect(
        _joined(path),
        contains('cp build/perf/trim.perf.json build/perf-trim-1080/'),
        reason: path,
      );
    }
  });

  // Ruling 3G-24 (Task 3G-16's review, I1 and M1): Search's memory check is
  // judged on each step's TOTAL PSS plus its decoded_mb, since the emulator's
  // PSS misses decoded images and rule 13 adds them, at Ruling 3G-24's four
  // lines, as the README and the suite's header both say, each its own way.
  test("Search's memory check is judged on each step's TOTAL PSS plus its "
      "decoded_mb, at Ruling 3G-24's four lines, in the README and the "
      "suite's header", () {
    String flat(String text) => text.replaceAll(RegExp(r'\s+'), ' ');
    final readme = File('tool/perf/README.md').readAsStringSync();
    final start = readme.indexOf("- **Search's memory check**");
    expect(start, isNot(-1), reason: "the README's Search's memory check");
    final section = flat(
      readme.substring(start, readme.indexOf('\n## ', start)),
    );
    for (final line in [
      "each step's TOTAL PSS from its `meminfo-<step>.txt` plus its "
          '`decoded_mb`',
      "- `search-rest` within `bare` + 5 MB: D7's 2 resident and 3 for "
          'Search at rest;',
      '- `search-results` within `bare` + 8 MB: 2, and 6 with results;',
      "- `search-walked` within `bare` + 24 MB: 2, 6 and TV-low's 16 MiB cap "
          '(`kTvLowImageCacheMb`);',
      "- `library` within `bare` + 5 MB, read beside 3E's 9.4 to 15.0 MB and "
          "3H's 13.77 to 18.16 MB above `bare`: a finding only if it goes past "
          'them.',
    ]) {
      expect(section, contains(line), reason: 'tool/perf/README.md');
    }
    final header = flat(
      File('integration_test/perf/memory_search_test.dart')
          .readAsStringSync()
          .replaceAll(RegExp(r'^// ?', multiLine: true), ''),
    );
    for (final line in [
      "each step's TOTAL PSS from its meminfo-<step>.txt plus its decoded_mb",
      "- `search-rest` within bare + 5 MB: D7's 2 resident and 3 for Search "
          'at rest;',
      '- `search-results` within bare + 8 MB: 2, and 6 with results;',
      "- `search-walked` within bare + 24 MB: 2, 6 and TV-low's 16 MiB cap;",
      "- `library` within bare + 5 MB, read beside 3E's 9.4 to 15.0 MB and "
          "3H's 13.77 to 18.16 MB above bare: a finding only if it goes past "
          'them.',
    ]) {
      expect(header, contains(line), reason: 'memory_search_test.dart');
    }
  });

  test(
    'every carried check has one row in the README, saying where it runs',
    () {
      final readme = File('tool/perf/README.md').readAsStringSync();
      expect(readme, contains('## Carried checks'));
      final section = readme.substring(readme.indexOf('## Carried checks'));
      final rows = RegExp(
        r'^\| (D\d+) [^|]*\| [^|]+ \| (?:suite|AVD|owner)[^|]* \| [^|]+ \|$',
        multiLine: true,
      ).allMatches(section).map((m) => m.group(1)).toList();
      expect(rows, [for (var i = 1; i <= 28; i++) 'D$i']);
    },
  );

  test('every flutter command in the table names the preview flavor and '
      'channel, and one that tests on a device keeps the installed '
      'app', () {
    final commands = [
      for (final m in RegExp('`(flutter [^`]+)`').allMatches(_carriedChecks()))
        m[1]!,
    ];
    expect(commands, hasLength(3), reason: 'D1, D4 and D26 give one each');
    commands.forEach(_expectSafe);
  });

  test("the TV density check's own header gives D26's safe command", () {
    // A continued line of the doc comment's code block joins the next.
    final header = File('integration_test/device/tv_density_test.dart')
        .readAsStringSync()
        .replaceAll(RegExp(r' \\\n///\s*'), ' ');
    final command = RegExp(
      r'flutter test integration_test/device/tv_density_test\.dart[^\n]*',
    ).firstMatch(header)?[0];
    expect(command, isNotNull, reason: 'the header gives the command');
    _expectSafe(command!);
  });
}
