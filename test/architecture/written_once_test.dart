// Plan 2J's final review, M4: what the plain screens and the joins share is
// written once. Two copies of one rule drift apart, as a fix to one misses
// the other; the refocus rule, Ruling 2J-49's lesson, would be the worst to.
// Each case names the one place its rule lives, and fails when a copy of the
// rule is written anywhere else under lib/:
// - a system's name (lib/common/l10n/extension_system_name.dart);
// - a line's height at the text scale (lib/common/widgets/
//   scaled_line_height.dart);
// - a plain screen's message (lib/common/widgets/plain_message.dart);
// - where a list follows focus after the kit's recovery (lib/common/widgets/
//   focus_follow.dart);
// - a join's own `load` rows (lib/app/extensions/runtime_join.dart);
// - TV-low's rule (`DeviceFacts.isTvLow`, in packages/sky_core/lib/src/
//   device/device_facts.dart), which Home, Search, Explore's page and lever
//   2's scale read (Task 3G-15b; plan 3F, Ruling 3F-16 and Task 3F-13a);
// - lever 2's TV-low backdrop scale (lib/common/widgets/
//   hero_backdrop_scale.dart), which Home's hero and Explore's read (plan
//   3F, Ruling 3F-16);
// - a scroll that comes back at a kept offset (lib/common/widgets/
//   kept_offset_scroll.dart), which the grid page and Search use (plan 3G's
//   final fix wave, Ruling 3G-102);
// - a sliver that fills what is left of its view (lib/common/widgets/
//   fill_remaining_sliver.dart), Home's body, Search's state and Explore's
//   (Ruling 3G-92; Task 3F-13a);
// - a poster card's menu and the holder of a screen's adds (lib/common/
//   browse/poster_card_menu.dart and bookmark_add.dart), which Search's
//   sections, Home's rails, the grid page and Explore's rows and screen
//   use (Ruling 3G-85; Task 3F-13a);
// - the letter grid's labels (lib/common/l10n/letter_grid_labels.dart),
//   which Search's page uses (plan 3T, Ruling 3T-4; Task 3T-6);
// - a page's sides, the larger of the shell's chrome and the view's padding
//   at each side (`ShellInsets.sidesOf`, in lib/common/navigation/
//   shell_insets.dart), which Home's, Explore's and Search's pages read
//   (plan 3F, Task 3F-13c, Ruling 3F-79), and no other reader of the chrome
//   reads the view's padding at a side (Ruling 3F-81);
// - the opening of the player (lib/common/playback/player_gate.dart), which
//   refuses while a player is up or opening, whatever feature asks (plan 4A,
//   Task 4A-4, R6 and 4A-R9).
// - Up and Down through rows a TV builds as they come near the view, and
//   where such a row's band is revealed (lib/common/widgets/row_walk.dart),
//   which Home and Explore walk by (plan 3S, Task 3S-1b).
// And the sources' snapshot keeps no reading that only tests used.
//
// The rules read code: comment lines are left out, since a doc names what
// the code calls. Generated files are left out too. The files are the ones
// CodeScope gives under lib/ (tool/src/code_scope.dart), by their
// repo-relative, /-separated paths on every platform (plan 2K, Ruling 2K-22).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../../tool/src/code_scope.dart';

/// Every hand-written Dart file under lib/, with its code: its lines but its
/// comments. A file is keyed by its repo-relative path with `/` separators on
/// every platform, as `CodeScope(Directory.current).dartFiles()` gives it, so
/// the paths the cases name match on Windows too; it is read relative to the
/// root.
Map<String, String> _code() {
  final root = Directory.current;
  return {
    for (final path in CodeScope(root).dartFiles())
      if (path.startsWith('lib/'))
        path: [
          for (final line in File(p.join(root.path, path)).readAsLinesSync())
            if (!line.trimLeft().startsWith('//')) line,
        ].join('\n'),
  };
}

/// The files of [code] whose code matches every one of [patterns], in order.
List<String> _writing(Map<String, String> code, List<Pattern> patterns) => [
  for (final MapEntry(key: path, value: text) in code.entries)
    if (patterns.every((pattern) => text.contains(pattern))) path,
]..sort();

void main() {
  final code = _code();

  test('the guard reads every hand-written file under lib/ by its '
      'repo-relative, /-separated path, as CodeScope gives it', () {
    expect(code.keys.toSet(), {
      for (final path in CodeScope(Directory.current).dartFiles())
        if (path.startsWith('lib/')) path,
    });
    expect(code.keys, everyElement(isNot(contains(r'\'))));
  });

  test("a system's name is read in one place", () {
    expect(_writing(code, [RegExp(r'\.searchTagSkyStream\b')]), [
      'lib/common/l10n/extension_system_name.dart',
    ]);
  });

  test("a line's height at the text scale is read in one place", () {
    expect(
      _writing(code, [RegExp(r'precisionErrorTolerance\)\s*\.ceilToDouble\(')]),
      ['lib/common/widgets/scaled_line_height.dart'],
    );
  });

  test("a plain screen's message is written once, and Search uses it", () {
    const screen = 'lib/features/search/presentation/search_screen.dart';
    expect(code[screen], isNot(contains(RegExp(r'class\s+_Message\b'))));
    expect(code[screen], contains('PlainMessage('));
  });

  test('where a list follows focus after the recovery is read in one place, '
      'and no screen walks to its stop itself', () {
    expect(
      _writing(code, [
        'FocusHighlightMode.traditional',
        'findAncestorStateOfType',
      ]),
      ['lib/common/widgets/focus_follow.dart'],
    );
    expect(
      _writing(code, [
        'FocusStop.idOf(',
      ]).where((path) => path.startsWith('lib/features/')),
      isEmpty,
    );
    // Search's results follow focus from their own file, and ask the screen
    // whether focus is in it (plan 3G, Task 3G-12a).
    for (final user in [
      [
        'lib/features/search/presentation/search_screen.dart',
        'lib/features/search/presentation/search_results_view.dart',
      ],
      ['lib/features/title/presentation/sources_panel.dart'],
    ]) {
      final text = user.map((path) => code[path]).join('\n');
      expect(text, contains('focusShowsIn<'), reason: user.first);
      expect(text, contains('stopIdOf('), reason: user.first);
    }
  });

  test("a join's own load rows are kept by one rule, in one set of words", () {
    expect(_writing(code, ["'its details could not be read'"]), [
      'lib/app/extensions/runtime_join.dart',
    ]);
    expect(
      _writing(code, [RegExp(r'ExtensionFailureKinds\.load,\s*_stored\b')]),
      ['lib/app/extensions/runtime_join.dart'],
    );
    for (final join in [
      'lib/app/extensions/skystream_join.dart',
      'lib/app/extensions/cloudstream_join.dart',
    ]) {
      expect(code[join], contains('JoinLoadRows('), reason: join);
    }
  });

  test('the player is opened in one place, whatever feature asks', () {
    // A play that opened the player itself would pass the gate by: a second
    // player is a second engine, which a TV stick may not survive (plan 4A,
    // Task 4A-4, R6 and 4A-R9). No file but the gate names the navigator's
    // openPlayer, called or handed on; the player's own code doesn't either.
    // The names left out are the port's (sky_core), the router's own (lib/app)
    // and the device suites' old route (lib/core/router).
    expect(
      _writing(code, [RegExp(r'\bopenPlayer\b')]).where(
        (path) =>
            path.startsWith('lib/common/') || path.startsWith('lib/features/'),
      ),
      ['lib/common/playback/player_gate.dart'],
    );
  });

  test("TV-low's rule is read from DeviceFacts.isTvLow and written nowhere "
      'under lib/', () {
    // No file under lib/ writes the rule out again: a TV of the low RAM class
    // is DeviceFacts.isTvLow, in sky_core, and nowhere else (plan 3G,
    // Task 3G-10b's review, Minor 1; Task 3G-15b). The player's facts ask for
    // each of the two alone, for a row of its own: a phone with little memory is
    // offered no large buffer either (plan 6B, Task 6B-8).
    expect(
      _writing(code, [
        RegExp(r'\bRamClass\.low\b'),
        RegExp(r'\bisTv\b|\bDeviceClass\.tv\b'),
      ]),
      ['lib/common/player/player_row_facts.dart'],
    );
    // Home's hero reads it no more: lever 2's scale does, for Home's hero
    // and Explore's (plan 3F, Ruling 3F-16). Explore's page reads it for
    // lever 1, as Home's does (Task 3F-13a).
    for (final reader in [
      'lib/common/widgets/hero_backdrop_scale.dart',
      'lib/features/explore/presentation/explore_screen.dart',
      'lib/features/home/presentation/home_screen.dart',
      'lib/features/search/presentation/search_results_view.dart',
    ]) {
      expect(code[reader], contains('.isTvLow'), reason: reader);
    }
  });

  test("lever 2's scale is read in one place, and Home's hero and Explore's "
      'use it', () {
    // TV-low's backdrop scale (plan 3E's lever 2, Ruling 3E-24) is written
    // under lib/ in heroBackdropScaleOf's file alone, and each hero reads
    // its scale through it, by the device's facts (plan 3F, Ruling 3F-16), its
    // class, the art's box and the pixel ratio (plan 3S, decision 8).
    expect(_writing(code, [RegExp(r'\bkTvLowBackdropDecodeScale\b')]), [
      'lib/common/widgets/hero_backdrop_scale.dart',
    ]);
    final read = RegExp(
      r'deviceFactsProvider\s*\.select\(\s*'
      r'\(facts\)\s*=>\s*heroBackdropScaleOf\(\s*facts\b',
    );
    for (final hero in [
      'lib/features/explore/presentation/explore_hero.dart',
      'lib/features/home/presentation/home_hero.dart',
    ]) {
      expect(code[hero], contains(read), reason: hero);
    }
    // And no other file hands the kit a backdrop scale of its own, a
    // literal ¾ among them: the files that write backdropDecodeScale: are
    // the ones that read the rule (Ruling 3F-72, M3).
    expect(
      _writing(code, [RegExp(r'\bbackdropDecodeScale\s*:')]),
      _writing(code, [read]),
    );
  });

  test('a scroll that comes back at a kept offset is written once, and the '
      'grid page and Search use it', () {
    // The position that starts at the offset kept, and at the end when that
    // offset lies past it (plan 3G's final fix wave, Ruling 3G-102).
    expect(
      _writing(code, [RegExp(r'extends\s+ScrollPositionWithSingleContext\b')]),
      ['lib/common/widgets/kept_offset_scroll.dart'],
    );
    for (final user in [
      'lib/common/browse/grid_page_body.dart',
      'lib/features/search/presentation/search_results_view.dart',
    ]) {
      expect(code[user], contains('KeptOffsetController('), reason: user);
    }
  });

  test('a sliver that fills what is left of its view is written once, and '
      "Home's body and Search's state use it", () {
    // Its child laid out at least as high as the room left under the slivers
    // before it (Ruling 3G-92); Explore's states use it too (Task 3F-13a).
    expect(_writing(code, [RegExp(r'asBoxConstraints\(\s*minExtent:')]), [
      'lib/common/widgets/fill_remaining_sliver.dart',
    ]);
    for (final user in [
      'lib/features/explore/presentation/explore_screen.dart',
      'lib/features/home/presentation/home_screen.dart',
      'lib/features/search/presentation/search_results_view.dart',
    ]) {
      expect(code[user], contains('FillRemainingSliver('), reason: user);
    }
  });

  test("a poster card's menu is written once, with one holder of a screen's "
      "adds, and Search's sections, Home's rails and the grid page use "
      'them', () {
    // What a poster's menu offers and does (Ruling 3G-85), and what a
    // screen's adds run under (Ruling 3G-64(4)): each screen makes its own
    // holder, of one class. Explore's rows and screen use them too (Task
    // 3F-13a).
    expect(_writing(code, [RegExp(r'cardActionsOf\(\s*CardKind\.poster\b')]), [
      'lib/common/browse/poster_card_menu.dart',
    ]);
    for (final user in [
      'lib/common/browse/grid_page_body.dart',
      'lib/features/explore/presentation/explore_rows.dart',
      'lib/features/home/presentation/home_rails.dart',
      'lib/features/search/presentation/search_section_view.dart',
    ]) {
      expect(code[user], contains('showPosterCardMenu('), reason: user);
    }
    expect(
      _writing(code, [
        RegExp(r'extends\s+InheritedWidget\b'),
        RegExp(r'\bfinal\s+CallScope\s+scope\b'),
      ]),
      ['lib/common/browse/bookmark_add.dart'],
    );
    for (final screen in [
      'lib/features/explore/presentation/explore_screen.dart',
      'lib/features/home/presentation/home_screen.dart',
      'lib/features/search/presentation/search_screen.dart',
    ]) {
      expect(code[screen], contains('BookmarkAdds('), reason: screen);
    }
  });

  test("the letter grid's labels are built in one place", () {
    // The kit takes no app string, so the grid's five labels are the app's
    // to build: once, by letterGridLabels, which Search's page reads (plan
    // 3T, Ruling 3T-4; Task 3T-6).
    final built = RegExp(r'\bNfLetterGridLabels\(');
    expect(_writing(code, [built]), [
      'lib/common/l10n/letter_grid_labels.dart',
    ]);
    expect(
      built.allMatches(code['lib/common/l10n/letter_grid_labels.dart']!),
      hasLength(1),
      reason: 'written once in its file too',
    );
    expect(
      code['lib/features/search/presentation/search_screen.dart'],
      contains('letterGridLabels('),
    );
  });

  test("a page's sides are worked out once, in ShellInsets.sidesOf", () {
    // A page's room at each side is the larger of the shell's chrome and the
    // view's padding there (1E Ruling 31): the view's left or right, picked
    // by the text's direction. Home's header, skeleton and states, Explore's
    // header and Search's page each worked it out for themselves, five
    // copies in all; they and the rails' callers read it now (Task 3F-13c,
    // Ruling 3F-79).
    // The formula: the larger of the chrome's side and the view's padding
    // at that side, its left or its right as the text's direction picks it,
    // in either order. A pick of a left or a right alone is no copy: the
    // TV rail and Search's bar pick a traversal direction so.
    const side = r'[\w.()]+\.(?:start|end)';
    const pick =
        r'[^,;]*?\?\s*[\w.()]+\.(?:left|right)\s*:\s*[\w.()]+\.(?:left|right)';
    expect(
      _writing(code, [
        RegExp('max\\(\\s*(?:$side\\s*,\\s*$pick|$pick\\s*,\\s*$side)'),
      ]),
      ['lib/common/navigation/shell_insets.dart'],
    );
    // Nor in another spelling, such as the side picked first and the larger
    // taken after (Ruling 3F-81; Task 3F-13c's review, M3): a file that reads
    // the chrome reads no left or right of the view's padding, by a name
    // bound to it or straight off it. Only ShellInsets itself does; the
    // chrome's other readers take the view's padding at the top and the
    // bottom alone.
    final chrome = RegExp(r'\bShellInsets\.of\(|<ShellInsets>');
    final bound = RegExp(r'(\w+)\s*=\s*MediaQuery\.viewPaddingOf\(');
    final direct = RegExp(r'viewPaddingOf\([^)]*\)\s*\.\s*(?:left|right)\b');
    bool readsASide(String text) =>
        direct.hasMatch(text) ||
        bound
            .allMatches(text)
            .map((binding) => RegExp.escape(binding[1]!))
            .any(
              (name) =>
                  RegExp('\\b$name\\s*\\.\\s*(?:left|right)\\b').hasMatch(text),
            );
    expect(
      [
        for (final MapEntry(key: path, value: text) in code.entries)
          if (chrome.hasMatch(text) && readsASide(text)) path,
      ]..sort(),
      ['lib/common/navigation/shell_insets.dart'],
    );
    for (final reader in [
      'lib/features/explore/presentation/explore_header_layout.dart',
      'lib/features/explore/presentation/explore_rows.dart',
      'lib/features/home/presentation/home_continue.dart',
      'lib/features/home/presentation/home_header_layout.dart',
      'lib/features/home/presentation/home_rails.dart',
      'lib/features/home/presentation/home_skeleton.dart',
      'lib/features/home/presentation/home_states.dart',
      'lib/features/home/presentation/home_synced.dart',
      'lib/features/search/presentation/search_screen.dart',
    ]) {
      expect(code[reader], contains('ShellInsets.sidesOf('), reason: reader);
    }
  });

  test('Up and Down through rows a TV builds as they come near the view is '
      'one rule, and Home and Explore walk by it', () {
    // The row a press is still entering is kept until focus lands there, so a
    // held key loses no press on either page; and a row not built is brought
    // to where its band's reveal puts it. Search's sections have a rule of
    // their own (plan 3G).
    const screens = [
      'lib/features/explore/presentation/explore_screen.dart',
      'lib/features/home/presentation/home_screen.dart',
    ];
    expect(_writing(code, [RegExp(r'\bwith\s+RowWalk\b')]), screens);
    for (final screen in screens) {
      expect(code[screen], contains('rowRevealOf('), reason: screen);
      for (final own in [
        'RevealPolicy.',
        'RenderSliverFixedExtentList',
        'LogicalKeyboardKey.arrow',
      ]) {
        expect(code[screen], isNot(contains(own)), reason: '$screen: $own');
      }
    }
  });

  test("the sources' snapshot keeps no reading of its groups that only tests "
      'used', () {
    expect(
      code['lib/common/extensions/sources_request.dart'],
      isNot(contains(RegExp(r'\bget\s+isLoading\b'))),
    );
  });
}
