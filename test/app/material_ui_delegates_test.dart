// Material's and Cupertino's own texts in the user's language (plan 2U, Ruling
// 2U-3). package:material_ui and package:cupertino_ui have localizations of
// their own, types distinct from the SDK's: flutter_localizations' delegates
// load the SDK's, which material_ui's widgets never read (assessment §3). With
// only those, material_ui's `MaterialApp` has nothing but its English defaults,
// which do not take Hindi or Kannada, so Material's own texts (OK, Cancel,
// Back, Show menu) are not found at all. The generated
// `AppLocalizations.localizationsDelegates` named the SDK's until Flutter
// 3.50.3, so the app lists `AppLocalizations.delegate` and material_ui's itself
// (lib/app/app.dart, and its start-up failure screen), and pumpNf, which the
// tests run under, adds material_ui's to what it is given (packages/sky_test).
// material_ui's list holds cupertino_ui's delegate. Both know a language only by a
// standard name, so the app hands them one (app_localizations_delegates.dart).
import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sky_core/sky_core.dart' show DeviceFacts;
import 'package:sky_test/sky_test.dart' show pumpNf;
import 'package:skystream/app/bootstrap/migration_screen.dart'
    show StartupFailureView;
import 'package:skystream/app/bootstrap/startup_failure_app.dart';
import 'package:skystream/l10n/generated/app_localizations.dart'
    show AppLocalizations;

import 'support/app_test_overrides.dart' show pumpApp;

/// A widget inside the app, whose context reads the localizations.
const _probe = Key('probe');

const _phone = DeviceFacts(
  isTv: false,
  isDesktopOs: false,
  osLowRamFlag: false,
  is32BitUserland: false,
  totalRamMb: 4096,
);

/// Pumps the probe under [pumpNf] in [locale], with the app's own delegate and
/// languages, as a screen's test does, and gives the probe's context.
Future<BuildContext> _underPumpNf(WidgetTester tester, Locale locale) async {
  await pumpNf(
    tester,
    const SizedBox(key: _probe),
    locale: locale,
    localizationsDelegates: const [AppLocalizations.delegate],
    supportedLocales: AppLocalizations.supportedLocales,
  );
  return tester.element(find.byKey(_probe));
}

/// Pumps the app itself in [locale] and gives the context of its navigator.
Future<BuildContext> _inTheApp(WidgetTester tester, Locale locale) async {
  await pumpApp(tester, locale: locale);
  return tester.element(find.byType(Navigator).first);
}

/// Pumps the start-up failure screen on a device in [locale], which it takes
/// its language from, and gives the context of its view.
Future<BuildContext> _onTheFailureScreen(
  WidgetTester tester,
  Locale locale,
) async {
  tester.platformDispatcher.localesTestValue = [locale];
  addTearDown(tester.platformDispatcher.clearLocalesTestValue);
  await tester.pumpWidget(
    StartupFailureApp(error: StateError('x'), onRetry: () {}, facts: _phone),
  );
  await tester.pump();
  return tester.element(find.byType(StartupFailureView));
}

void main() {
  // Flutter's own texts stop a debug build at a name they don't know, as they did
  // at Levantine Arabic's (`ar_apc`): so the app is opened once in each language it
  // ships.
  group('the app opens in', () {
    for (final locale in AppLocalizations.supportedLocales) {
      testWidgets(locale.toLanguageTag(), (tester) async {
        final context = await _inTheApp(tester, locale);
        expect(tester.takeException(), isNull);
        expect(Localizations.localeOf(context), locale);
        expect(
          Directionality.of(context),
          const {'ar', 'he', 'ur'}.contains(locale.languageCode)
              ? TextDirection.rtl
              : TextDirection.ltr,
        );
        expect(
          MaterialLocalizations.of(context).runtimeType,
          (await GlobalMaterialLocalizations.delegate.load(
            Locale.fromSubtags(
              languageCode: locale.languageCode,
              scriptCode: locale.scriptCode,
              // A country's code has two letters; `apc` is a language's.
              countryCode: locale.countryCode?.length == 2
                  ? locale.countryCode
                  : null,
            ),
          )).runtimeType,
        );
        expect(() => CupertinoLocalizations.of(context), returnsNormally);
      });
    }
  });

  for (final locale in const [Locale('hi'), Locale('kn')]) {
    group(locale.languageCode, () {
      for (final (where, pump) in [
        ('under pumpNf', _underPumpNf),
        ('in the app', _inTheApp),
        ('on the start-up failure screen', _onTheFailureScreen),
      ]) {
        testWidgets("$where, material_ui's OK is not English", (tester) async {
          final context = await pump(tester, locale);
          expect(MaterialLocalizations.of(context).okButtonLabel, isNot('OK'));
        });

        testWidgets("$where, cupertino_ui's localizations resolve, and are not "
            'English', (tester) async {
          final context = await pump(tester, locale);
          expect(() => CupertinoLocalizations.of(context), returnsNormally);
          expect(
            CupertinoLocalizations.of(context).cutButtonLabel,
            isNot('Cut'),
          );
        });
      }
    });
  }
}
