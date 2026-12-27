// Plan 2J (Task 2J-7; Rulings 2J-5, 2J-13, 2J-46 and 2J-49): what a person is
// told of an extension's call that gave no answer. Each reason reads a line
// of its own, never the failure's English message. "Something went wrong" is
// an existing key's English exactly (catalogErrorUnexpected), so a failure of
// no better reason reuses it, and no key of its own says the same. The
// cut-short line's note tells translators a Retry is beside it only when the
// extension can be asked again.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/common/extensions/failure_reason.dart';
import 'package:skystream/common/l10n/extension_failure_text.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

void main() {
  test('each reason reads its own line; one of no better reason, or none, '
      'reads catalogErrorUnexpected', () async {
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    expect(
      extensionFailureText(l10n, FailureReason.timeout),
      l10n.extensionFailedTimeout,
    );
    expect(
      extensionFailureText(l10n, FailureReason.needsCheck),
      l10n.extensionFailedCheck,
    );
    expect(
      extensionFailureText(l10n, FailureReason.offline),
      l10n.extensionFailedOffline,
    );
    expect(
      extensionFailureText(l10n, FailureReason.other),
      l10n.catalogErrorUnexpected,
    );
    expect(extensionFailureText(l10n, null), l10n.catalogErrorUnexpected);
    expect(l10n.catalogErrorUnexpected, 'Something went wrong');
    expect(
      extensionFailureText(l10n, FailureReason.timeout, cutShort: true),
      l10n.extensionCutShort,
    );
  });

  test('no key of its own repeats "Something went wrong": extensionFailedOther '
      'is in none of en, hi and kn', () {
    for (final locale in ['en', 'hi', 'kn']) {
      final keys = (jsonDecode(
        File('lib/l10n/app_$locale.arb').readAsStringSync(),
      ) as Map<String, Object?>).keys;
      expect(keys, isNot(contains('extensionFailedOther')), reason: locale);
      expect(keys, isNot(contains('@extensionFailedOther')), reason: locale);
    }
  });

  test('each problem of one extension reads its own line, naming its site and '
      'its error number', () async {
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    final lines = <ExtensionProblem, String>{
      ExtensionProblem.tooSlow: 'It took too long to answer',
      ExtensionProblem.noNetwork: "Couldn't connect",
      const ExtensionProblem.blocked('site.invalid'):
          'site.invalid blocked this connection; try without a VPN',
      const ExtensionProblem.siteCheck('site.invalid'):
          'site.invalid needs a quick check',
      const ExtensionProblem.siteError(503, 'site.invalid'):
          'site.invalid answered with error 503',
      ExtensionProblem.notHandled: "It doesn't handle this kind of title",
      ExtensionProblem.cutShort: 'It stopped before answering',
      ExtensionProblem.passwordLost: 'Its password is missing',
      ExtensionProblem.passwordShut:
          "A password is saved, but it can't be read right now",
      ExtensionProblem.other: 'Something went wrong',
    };
    expect(lines.keys.map((problem) => problem.kind).toSet(), {
      ...ExtensionProblemKind.values,
    });
    lines.forEach((problem, line) {
      expect(extensionProblemText(l10n, problem), line, reason: '$problem');
    });
  });

  test('hi and kn name the site and the number too', () async {
    for (final code in ['hi', 'kn']) {
      final l10n = await AppLocalizations.delegate.load(Locale(code));
      final english = await AppLocalizations.delegate.load(const Locale('en'));
      for (final problem in const [
        ExtensionProblem.blocked('site.invalid'),
        ExtensionProblem.siteCheck('site.invalid'),
        ExtensionProblem.siteError(503, 'site.invalid'),
        ExtensionProblem.notHandled,
        ExtensionProblem.passwordLost,
        ExtensionProblem.passwordShut,
      ]) {
        final line = extensionProblemText(l10n, problem);
        expect(line, isNot(extensionProblemText(english, problem)));
        expect(line, contains(problem.host ?? ''));
        expect(line, contains('${problem.status ?? ''}'));
      }
    }
  });

  test("extensionCutShort's note says a Retry sits beside it only when the "
      'extension can be asked again', () {
    final arb = jsonDecode(
      File('lib/l10n/app_en.arb').readAsStringSync(),
    ) as Map<String, Object?>;
    final note =
        (arb['@extensionCutShort']! as Map<String, Object?>)['description']!
            as String;
    expect(
      note,
      contains(
        'A Retry button sits beside it only when the extension can be asked '
        'again',
      ),
    );
  });
}
