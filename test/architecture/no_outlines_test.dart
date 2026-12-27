// Nothing that is written or drawn on a picture has a shadow or a rim (the owner,
// 26 December 2026: "i am not a fan of seek bar and other texts getting that black
// border around it"). What makes it read is the ground under it, a shade or a
// see-through black of its own (`NfOverArt`, `NfArtGround`).
//
// So no text and no icon is given `shadows:`. The rule reads the Dart files of the
// app's lib/ and of each workspace member's lib/, but not the player's engines: the
// person chooses the edge of a film's subtitles.

import 'dart:io';

import 'package:analyzer/dart/ast/ast.dart' hide Directive;
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../tool/src/code_scope.dart';
import '../../tool/src/workspace.dart';
import 'support/dart_sources.dart';
import 'support/layering_rules.dart' show Violation;

/// What the rule skips, and why.
const _exempt = {
  // The title of the episode in focus is drawn twice, a little apart, in its own
  // colour: heavier letters that take no more room. Its card is no picture.
  'lib/features/title/presentation/episode_card.dart': 'heavier letters',
};

/// Collects the offset of each `shadows:` that is given.
class _Shadows extends RecursiveAstVisitor<void> {
  final offsets = <int>[];

  @override
  void visitNamedArgument(NamedArgument node) {
    if (node.name.lexeme == 'shadows') offsets.add(node.offset);
    super.visitNamedArgument(node);
  }
}

List<Violation> _scan(String path, String source) {
  final file = parseSource(path, source);
  final shadows = _Shadows();
  file.unit.accept(shadows);
  return [
    for (final offset in shadows.offsets)
      Violation(
        rule: 'outline',
        path: file.path,
        line: file.lineOf(offset),
        detail:
            'gives words or a sign a shadow: lay a shade or an NfArtGround under '
            'them',
      ),
  ];
}

void main() {
  test('no text and no icon has a shadow or a rim', () {
    final folders = [
      'lib/',
      for (final member in kWorkspacePackages) 'packages/$member/lib/',
    ];
    final read = [
      for (final path in CodeScope(Directory.current).dartFiles())
        if (folders.any(path.startsWith) &&
            !path.startsWith('packages/sky_player_') &&
            !path.startsWith('packages/sky_test/') &&
            !_exempt.keys.any(path.startsWith))
          path,
    ];
    expect(read, contains('packages/nightfall/lib/src/kit/hero/nf_hero.dart'));
    expect([
      for (final path in read) ..._scan(path, File(path).readAsStringSync()),
    ], isEmpty);
  });

  test(
    'it sees one on a text, on an icon and in a style, and none in a comment '
    'or on a box',
    () {
      int found(String code) => _scan('lib/a.dart', code).length;
      expect(found('final w = Text(a, style: TextStyle(shadows: x));'), 1);
      expect(found('final w = Icon(a, shadows: const [Shadow()]);'), 1);
      expect(found('final s = style.copyWith(color: c, shadows: x);'), 1);
      expect(found('final t = IconThemeData(shadows: x);'), 1);
      expect(found("// shadows: x\nconst s = 'shadows: x';"), 0);
      expect(found('final d = BoxDecoration(boxShadow: x);'), 0);
    },
  );
}
