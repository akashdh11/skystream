import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Guards the ARB migration against backsliding.
///
/// Every user-visible string in the app is supposed to come from
/// `AppLocalizations`; 41 locales are worthless if new screens keep hardcoding
/// English. This walks `lib/`, and the kit's `packages/nightfall/lib/`, whose
/// widgets reach a user as surely as the app's do (the whole-phase review's
/// Minor 10), for the literal shapes that reach a user - a
/// `Text('...')`, a `tooltip:`, a `label:`/`labelText:`, a `hintText:`, the
/// `content: Text('...')` of a SnackBar - and holds the count against a
/// per-file budget recorded from the tree as it stood when the gate landed.
///
/// The budget is a ratchet, not an allowlist of forgiveness. A file may come
/// in under its number (that is the direction we want and the test says so out
/// loud), it may never go over, and a file with no entry must be at zero. That
/// is deliberately per-file rather than per-directory: excluding
/// `lib/features/settings/**` wholesale would hide the next screen somebody
/// writes in there, which is exactly the failure this exists to catch.
///
/// Debug output is not user-visible, so `debugPrint`, `assert`, `talker`,
/// `kDebugMode` and `dart:developer` lines are skipped by pattern rather than
/// by exempting whole files - a file is allowed to log in English and still be
/// held to the standard for what it renders.
///
/// Not covered here, on purpose: `subtitle_search_provider.dart` carries ~40
/// English language NAMES ("Portuguese (Brazilian)", "Simplified Chinese").
/// Those are display names for a locale list, which is an Intl/CLDR job -
/// `LocaleNames`, keyed off the user's locale - and not 40 more ARB keys.
/// They live in a `const` map rather than a widget argument, so they do not
/// trip the patterns below; leave them for that separate piece of work.
/// The code that is walked: the app's, and the kit's. The kit takes its own
/// few strings from `MaterialLocalizations`.
const List<String> _roots = <String>['lib', 'packages/nightfall/lib'];

void main() {
  test('no new hardcoded user-visible strings in lib/ and the kit', () {
    final Map<String, int> found = <String, int>{};
    final Map<String, List<String>> samples = <String, List<String>>{};

    for (final String root in _roots) {
      expect(
        Directory(root).existsSync(),
        isTrue,
        reason: 'run this from the repository root so $root/ resolves',
      );
    }
    for (final FileSystemEntity entity in <FileSystemEntity>[
      for (final String root in _roots)
        ...Directory(root).listSync(recursive: true),
    ]) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      // gen-l10n output is generated English; it is the source, not a leak.
      if (entity.path.contains(
        '${Platform.pathSeparator}generated${Platform.pathSeparator}',
      )) {
        continue;
      }

      final String relative = entity.path.replaceAll(
        Platform.pathSeparator,
        '/',
      );
      final List<String> lines = entity.readAsLinesSync();
      for (int i = 0; i < lines.length; i++) {
        final String line = lines[i];
        if (line.trimLeft().startsWith('//')) continue;
        if (_debugOnly.hasMatch(line)) continue;

        for (final RegExp pattern in _widgetStringPatterns) {
          for (final RegExpMatch match in pattern.allMatches(line)) {
            final String literal = match.group(2)!;
            if (!_isProse(literal)) continue;
            found[relative] = (found[relative] ?? 0) + 1;
            (samples[relative] ??= <String>[]).add('${i + 1}: $literal');
          }
        }
      }
    }

    final List<String> failures = <String>[];
    final List<String> improved = <String>[];

    for (final MapEntry<String, int> entry in found.entries) {
      final int budget = _budget[entry.key] ?? 0;
      if (entry.value > budget) {
        failures.add(
          '${entry.key}: ${entry.value} hardcoded strings, budget $budget\n'
          '    ${samples[entry.key]!.join('\n    ')}',
        );
      }
    }
    for (final MapEntry<String, int> entry in _budget.entries) {
      final int actual = found[entry.key] ?? 0;
      if (actual < entry.value) {
        improved.add('${entry.key}: ${entry.value} -> $actual');
      }
    }

    // A whole-repo ceiling as well as per-file ones: moving a hardcoded string
    // from a budgeted file into a budgeted neighbour is not progress.
    final int total = found.values.fold(0, (int a, int b) => a + b);
    if (total > _totalBudget) {
      failures.add(
        '$total hardcoded strings in lib/ and the kit, ceiling $_totalBudget',
      );
    }

    if (improved.isNotEmpty) {
      // ignore: avoid_print
      print(
        'Hardcoded strings removed - lower these budgets in '
        'test/l10n/hardcoded_strings_test.dart:\n  ${improved.join('\n  ')}',
      );
    }

    expect(
      failures,
      isEmpty,
      reason:
          'New user-visible strings must go through AppLocalizations. Add a key '
          'to lib/l10n/app_en.arb and read it via AppLocalizations.of(context). '
          'If a match is genuinely not prose (a URL, an id, a number) widen '
          '_isProse rather than raising a budget.\n\n${failures.join('\n')}',
    );
  });
}

/// Argument positions whose string ends up on screen. Group 1 is the quote so
/// group 2 can backreference it and stop at the matching close quote.
final List<RegExp> _widgetStringPatterns = <RegExp>[
  RegExp(r"""\bText\(\s*(['"])((?:\\.|(?!\1).)*)\1"""),
  RegExp(r"""\btooltip:\s*(['"])((?:\\.|(?!\1).)*)\1"""),
  RegExp(r"""\blabel(?:Text)?:\s*(['"])((?:\\.|(?!\1).)*)\1"""),
  RegExp(r"""\bhint(?:Text)?:\s*(['"])((?:\\.|(?!\1).)*)\1"""),
  RegExp(r"""\b(?:helperText|errorText):\s*(['"])((?:\\.|(?!\1).)*)\1"""),
  RegExp(r"""\bsemanticLabel:\s*(['"])((?:\\.|(?!\1).)*)\1"""),
  // The line under an empty state's title, and an alert's (plan 3E, Ruling
  // 3E-38, M2). `title:` is not read: it names data as well as screens.
  RegExp(r"""\bbody:\s*(['"])((?:\\.|(?!\1).)*)\1"""),
];

/// Lines that only ever reach a console. Matched on the line, not the file, so
/// a screen that logs in English is still policed for what it renders.
final RegExp _debugOnly = RegExp(
  r'debugPrint|assert\(|talker|kDebugMode|developer\.log|\bprint\(',
);

final RegExp _interpolation = RegExp(r'\$\{[^}]*\}|\$[A-Za-z_][A-Za-z0-9_]*');
final RegExp _word = RegExp(r'[A-Za-z]{2,}');

/// True when a literal is English prose a translator would need.
///
/// `'$rangeStart-$rangeEnd'`, `'${volume}%'` and `'🍿'` carry no words once the
/// interpolations are removed. `'1.1.1.1'`, `'dns.adguard.com'` and
/// `'https://example.strem.io/manifest.json'` are addresses: an unbroken token
/// containing a dot or a slash is an identifier, not a sentence.
bool _isProse(String literal) {
  final String core = literal.replaceAll(_interpolation, '').trim();
  if (!_word.hasMatch(core)) return false;
  if (!core.contains(' ') && (core.contains('.') || core.contains('/'))) {
    return false;
  }
  return true;
}

/// Ceiling for the whole of `lib/` and the kit: zero, now that no file has a
/// budget left.
const int _totalBudget = 0;

/// Per-file budgets. None is left, so every file must stay at zero; never add
/// one.
const Map<String, int> _budget = <String, int>{};
