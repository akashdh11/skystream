// Only the focus engine reveals (plan 1D, task 1D-10; 1D Ruling 38).
//
// The engine scrolls the focused stop into view once per move: a glide on a
// single press, a jump while a key repeats or under Reduce Motion, placed by
// each group's reveal policy. A widget that also asked Flutter to scroll
// something into view would scroll a second time, by Flutter's own rule, and
// fight the engine. So new code never calls `ensureVisible` or `showOnScreen`:
// the engine's files under packages/nightfall/lib/src/focus/ are the only
// place either call may be written, but for the one below. An override of
// `showOnScreen` is no call, and stays allowed, so a kit widget can take
// Flutter's own reveal over.
//
// The files are the shipping new code CodeScope.newAppCodeFiles() gives, as
// the other guards read it: the Dart files under lib/ and under the lib/ of
// the runtime packages, minus the v2 files of legacy_paths.txt, minus generated
// files. The rule reads the text of a file, so a comment that spells such a call
// out is a finding too.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/src/code_scope.dart';

/// The start-up view keeps the link that is being tried in sight while nobody
/// has the focus in its list, so the engine has nothing to reveal there.
const _triedLink = 'lib/features/player/presentation/screen/startup_rows.dart';

void main() {
  test('only the focus engine reveals', () {
    final reveal = RegExp(
      r'(\bensureVisible|\.showOnScreen)\(',
    ); // calls; a showOnScreen override is allowed
    final offenders = [
      for (final path in CodeScope(Directory.current).newAppCodeFiles())
        if (path != _triedLink &&
            !path.startsWith('packages/nightfall/lib/src/focus/') &&
            reveal.hasMatch(File(path).readAsStringSync()))
          path,
    ];
    expect(offenders, isEmpty);
    expect(
      reveal.allMatches(File(_triedLink).readAsStringSync()),
      hasLength(1),
    );
  });
}
