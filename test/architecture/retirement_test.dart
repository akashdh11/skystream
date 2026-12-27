/// Plan 1K's guard on the v2 UI it retired, read from `retired_v2.txt`: one
/// line per retired path, `A <path>` or `B <path>` for the files 1K-2 and 1K-3
/// deleted, and `R <path>` for a retired path that a later phase reuses for new
/// code, such as a new screen at the name v2 gave its own. An `R` path is new
/// code: it may exist, and other files may import it, but `legacy_paths.txt`
/// may never list it. Its line stays and counts like any other, so the totals
/// do not move. When a reused file goes again, its line gets its old letter
/// back, so that v2's can't return at its name unnoticed: plan 2J's test of
/// the extension list was the first, and went with plan 6A.
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/src/code_scope.dart';
import 'support/dart_sources.dart';

List<(String, String)> _retired() => [
  for (final l in File('test/architecture/retired_v2.txt').readAsLinesSync())
    if (l.isNotEmpty && !l.startsWith('#'))
      (l.split(' ').first, l.split(' ').last),
];

/// The paths in [retired] that nothing may import: all but the `R` ones.
Set<String> _gone(Iterable<(String, String)> retired) => {
  for (final (stage, p) in retired)
    if (stage != 'R') p,
};

/// The paths in [retired] that are still v2: listed in [legacy], or still on
/// disk ([exists]) unless the line is `R`.
List<String> _left(
  Iterable<(String, String)> retired,
  Set<String> legacy,
  bool Function(String path) exists,
) => [
  for (final (stage, p) in retired)
    if (legacy.contains(p) || (stage != 'R' && exists(p))) p,
];

void main() {
  final scope = CodeScope(Directory.current);
  test('nothing that stays imports a retired file', () {
    final gone = _gone(_retired());
    final stays = scope.dartFiles().where((f) => !gone.contains(f));
    final v = [
      for (final f in loadSources(stays))
        for (final d in directivesOf(f))
          if (gone.contains(d.target)) '${f.path}:${d.line} -> ${d.target}',
    ];
    expect(v, isEmpty, reason: v.join('\n'));
  });
  test('the list names only v2 files that were to go', () {
    const keep = {
      // Ruling 8 keeps these, retargeted at search_words.dart in 1K-2.
      'test/features/search/search_words_test.dart',
      'test/features/search/search_languages_test.dart',
      'test/features/search/search_result_filter_test.dart',
    };
    final retired = _retired();
    for (final (stage, p) in retired) {
      expect(stage, anyOf('A', 'B', 'R'), reason: p);
      expect(p, matches(RegExp(r'^(lib|test|integration_test)/')), reason: p);
      expect(keep, isNot(contains(p)), reason: p);
    }
    expect(retired.where((r) => r.$2.startsWith('lib/')), hasLength(121));
    expect(retired, hasLength(235));
  });
  test('no retired v2 file is left', () {
    final left = _left(
      _retired(),
      scope.legacyPaths,
      (p) => File(p).existsSync(),
    );
    expect(
      left,
      isEmpty,
      reason:
          'still v2: ${left.join(', ')}. A retired path that new code reuses '
          'is marked R in retired_v2.txt, and leaves legacy_paths.txt.',
    );
  });
  test('a path marked R may exist and be imported as new code, but is never '
      'listed as legacy', () {
    const reused = 'lib/features/home/presentation/home_screen.dart';
    const deleted = 'lib/features/home/presentation/home_provider.dart';
    bool onDisk(String _) => true;
    expect(_gone([('R', reused), ('B', deleted)]), {deleted});
    expect(_left([('R', reused)], const <String>{}, onDisk), isEmpty);
    expect(_left([('R', reused)], const {reused}, onDisk), [reused]);
    expect(_left([('A', reused)], const <String>{}, onDisk), [reused]);
  });
}
