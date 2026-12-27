/// That a C++ exception can be caught in the Linux app.
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test("libgcc's unwinder is linked before Flutter's library", () {
    // The program's list of libraries has the order of the linker's command
    // line, and link options stand there before all libraries. The reason is
    // told in the file. What the program does with it is tried in
    // integration_test/settings/plain_copies_trial.dart, on a Linux without a
    // key ring.
    final lines = [
      for (final line in File('linux/runner/CMakeLists.txt').readAsLinesSync())
        if (line.trim() case final text
            when text.isNotEmpty && !text.startsWith('#'))
          text,
    ];
    final option = lines.indexOf(r'target_link_options(${BINARY_NAME} PRIVATE');
    expect(option, isNonNegative);
    expect(
      lines[option + 1],
      '"LINKER:--push-state,--no-as-needed" "-lgcc_s" "LINKER:--pop-state")',
    );
  });
}
