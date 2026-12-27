// Names the test files with a red test, one a line, from what the test runner
// wrote with `--file-reporter json:FILE`. tool/check.sh gives them a second try.
//
//   dart tool/red_files.dart FILE
import 'dart:convert';
import 'dart:io';

void main(List<String> arguments) {
  final files = <int, String>{};
  final fileOf = <int, int>{};
  final red = <String>{};
  for (final line in File(arguments.single).readAsLinesSync()) {
    if (line.isEmpty) continue;
    switch (jsonDecode(line)) {
      case {'suite': {'id': final int id, 'path': final String path}}:
        files[id] = path;
      case {'test': {'id': final int id, 'suiteID': final int file}}:
        fileOf[id] = file;
      case {'type': 'testDone', 'testID': final int id, 'result': != 'success'}:
        if (files[fileOf[id]] case final file?) red.add(file);
    }
  }
  (red.toList()..sort()).forEach(stdout.writeln);
}
