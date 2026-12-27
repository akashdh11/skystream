import 'dart:io';

import 'src/code_scope.dart';

/// Prints the Dart files `tool/check.sh` formats, one repo-relative path per
/// line: those the new-code rules cover, and those of the player's engines. Run
/// it from the repository root.
void main() {
  final scope = CodeScope(Directory.current);
  scope.newCodeFiles().followedBy(scope.engineFiles()).forEach(stdout.writeln);
}
