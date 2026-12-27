/// Integrations & Metadata: whose TMDB key is used, the form that tries one
/// before it keeps it, Nuvio's key which can be taken back, and the skip
/// services. How a key is tried is test/common/metadata/tmdb_key_test.dart's.
library;

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show NfButton, NfIconButton, NfTextField, NfToastHost;
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';
import 'package:sky_core/sky_core.dart' show TmdbConfig;
import 'package:sky_data/sky_data.dart' show PrefKeys, Preferences;
import 'package:sky_test/sky_test.dart' as keys show press;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, focusedStopId;
import 'package:skystream/common/accounts/service_check.dart';
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/metadata/tmdb_key.dart';
import 'package:skystream/common/settings/settings.dart';
import 'package:skystream/features/settings/settings.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';
import 'package:talker/talker.dart' show LogLevel;

import '../../app/support/test_preferences.dart';
import '../../support/app_golden.dart';
import '../../support/browser_probe.dart';
import '../../support/settings_tree_check.dart' show ContainerSettingsScope;
import '../../support/test_logging.dart';

final _l10n = AppLocalizationsEn();

const _own = 'fixture-own';
const _nuvio = 'fixture-nuvio';

final _animeSkip = animeSkipRow(available: true);

const _nuvioStop = 'settings-integrations.nuvio-tmdb';

/// Whether [button] has the focus.
bool _hasFocus(WidgetTester tester, Finder button) => Focus.of(
  tester.element(
    find.descendant(of: button, matching: find.byType(Text)).first,
  ),
).hasFocus;

/// A store that takes no text any more.
final class _Full extends InMemorySharedPreferencesAsync {
  _Full() : super.empty();

  @override
  Future<bool> setString(
    String key,
    String value,
    SharedPreferencesOptions options,
  ) async => throw StateError(value);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Preferences prefs;
  late List<String> asked;
  late Completer<ServiceCheck> answer;

  List<Override> given() {
    asked = [];
    TmdbConfig.setUserApiKey(prefs.peek(PrefKeys.tmdbApiKey));
    TmdbConfig.setNuvioApiKey(prefs.peek(PrefKeys.nuvioTmdbApiKey));
    addTearDown(() {
      TmdbConfig.setUserApiKey(null);
      TmdbConfig.setNuvioApiKey(null);
    });
    return [
      preferencesProvider.overrideWithValue(prefs),
      tmdbKeyCheckProvider.overrideWithValue((key, {stopped}) {
        asked.add(key);
        return (answer = Completer<ServiceCheck>()).future;
      }),
    ];
  }

  group('The rows', () {
    Future<ContainerSettingsScope> scope([
      Map<String, Object> stored = const {},
    ]) async {
      prefs = await testPreferences(stored);
      return ContainerSettingsScope(ProviderContainer.test(overrides: given()));
    }

    test('say whose key TMDB is asked with', () async {
      // The tests' build has no key of its own.
      expect(TmdbConfig.buildTimeApiKey, isEmpty);
      for (final (stored, line) in <(Map<String, Object>, String)>[
        ({}, 'Not set. Explore and posters need one.'),
        ({PrefKeys.nuvioTmdbApiKey.name: _nuvio}, "Using Nuvio's key"),
        (
          {
            PrefKeys.nuvioTmdbApiKey.name: _nuvio,
            PrefKeys.tmdbApiKey.name: _own,
          },
          'Your own API key',
        ),
      ]) {
        expect(tmdbKeyRow.line(_l10n, await scope(stored)), line);
      }
    });

    test("Nuvio's key has a row only while there is one", () async {
      for (final (stored, shown) in [
        (<String, Object>{}, false),
        ({PrefKeys.nuvioTmdbApiKey.name: '  '}, false),
        ({PrefKeys.nuvioTmdbApiKey.name: _nuvio}, true),
      ]) {
        expect(nuvioTmdbKeyRow.isShown(await scope(stored)), shown);
      }
    });

    test('AnimeSkip has a row only in a build that can ask it', () async {
      final here = await scope();
      expect(animeSkipRow(available: false).isShown(here), isFalse);
      expect(_animeSkip.isShown(here), isTrue);
      expect(introDbRow.isShown(here), isTrue);
    });
  });

  group('On the page', () {
    Future<void> open(
      WidgetTester tester, {
      Map<String, Object> stored = const {},
      bool full = false,
      Locale? locale,
      FormFactorPreset preset = FormFactorPreset.desktop,
    }) async {
      prefs = await testPreferences(stored);
      if (full) {
        SharedPreferencesAsyncPlatform.instance = _Full();
        prefs = await Preferences.open();
      }
      await pumpAppScreen(
        tester,
        SettingsPlacePage(
          tree: SettingsTree([
            [
              SettingsSection(
                id: 'integrations',
                title: (_) => 'Integrations',
                line: (_, _) => '',
                icon: tmdbKeyRow.icon,
                page: SettingsPageSpec(
                  id: 'integrations',
                  title: (_) => 'Integrations',
                  groups: [
                    SettingsGroup(
                      id: 'default',
                      rows: [
                        tmdbKeyRow,
                        nuvioTmdbKeyRow,
                        _animeSkip,
                        introDbRow,
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ]),
          place: SettingsPlace.tryParse('integrations')!,
          onGo: (_) {},
        ),
        preset: preset,
        locale: locale,
        around: (navigator) => NfToastHost(
          suppressed: const AlwaysStoppedAnimation<bool>(false),
          child: navigator,
        ),
        overrides: given(),
      );
      await tester.pumpAndSettle();
    }

    final field = find.byType(NfTextField);

    Future<void> openForm(WidgetTester tester) async {
      await tester.tap(find.text('TMDB API key'));
      await tester.pumpAndSettle();
      expect(field, findsOneWidget);
    }

    Future<void> type(WidgetTester tester, String text) => tester.enterText(
      find.descendant(of: field, matching: find.byType(EditableText)),
      text,
    );

    String? error(WidgetTester tester) =>
        tester.widget<NfTextField>(field).error;

    Future<void> press(WidgetTester tester, String label) async {
      await tester.tap(find.widgetWithText(NfButton, label));
      await tester.pump();
    }

    testWidgets('a key that TMDB takes is kept and in force at once', (
      tester,
    ) async {
      await open(tester);
      await openForm(tester);
      await type(tester, ' $_own ');
      await press(tester, 'Save');
      expect(asked, [_own]);
      expect(TmdbConfig.apiKey, isEmpty, reason: 'nobody has said yes yet');
      answer.complete(const ServiceAccepted());
      await tester.pumpAndSettle();
      expect(field, findsNothing);
      expect(TmdbConfig.apiKey, _own);
      expect(prefs.peek(PrefKeys.tmdbApiKey), _own);
      expect(find.text('Your own API key'), findsOneWidget);
      expect(find.text('TMDB is set up.'), findsOneWidget);
    });

    testWidgets('a key that TMDB refuses is not kept', (tester) async {
      await open(tester);
      await openForm(tester);
      await type(tester, _own);
      await press(tester, 'Save');
      answer.complete(const ServiceRefused(ServiceRefusal.key));
      await tester.pumpAndSettle();
      expect(
        error(tester),
        "TMDB doesn't know this key. Copy it again from your account.",
      );
      expect(prefs.peek(PrefKeys.tmdbApiKey), isNull);
      expect(TmdbConfig.apiKey, isEmpty);
    });

    testWidgets('a saved key is covered when its form opens again', (
      tester,
    ) async {
      await open(tester, stored: {PrefKeys.tmdbApiKey.name: _own});
      await openForm(tester);
      final text = find.descendant(
        of: field,
        matching: find.byType(EditableText),
      );
      EditableText now() => tester.widget<EditableText>(text);
      expect(now().controller.text == _own, isTrue, reason: 'it is there');
      expect(now().obscureText, isTrue);
      await tester.tap(
        find.byWidgetPredicate(
          (widget) => widget is NfIconButton && widget.tooltip == 'Show code',
        ),
      );
      await tester.pump();
      expect(now().obscureText, isFalse);
    });

    testWidgets("TMDB's long token is told apart before anybody is asked", (
      tester,
    ) async {
      await open(tester);
      await openForm(tester);
      await type(tester, 'fixture.long.one');
      await press(tester, 'Save');
      await tester.pumpAndSettle();
      expect(
        error(tester),
        "This is TMDB's long access token. Copy the shorter API key instead.",
      );
      expect(asked, isEmpty);
      await type(tester, _own);
      await tester.pumpAndSettle();
      expect(error(tester), isNull);
    });

    testWidgets("nothing at all goes back to Nuvio's key, and asks nobody", (
      tester,
    ) async {
      await open(
        tester,
        stored: {
          PrefKeys.tmdbApiKey.name: _own,
          PrefKeys.nuvioTmdbApiKey.name: _nuvio,
        },
      );
      expect(TmdbConfig.apiKey, _own);
      await openForm(tester);
      await type(tester, '');
      await press(tester, 'Save');
      await tester.pumpAndSettle();
      expect(asked, isEmpty);
      expect(field, findsNothing);
      expect(TmdbConfig.apiKey, _nuvio);
      expect(prefs.peekRaw(PrefKeys.tmdbApiKey.name), isNull);
      expect(find.text("Using Nuvio's key"), findsOneWidget);
    });

    testWidgets("the way to a key leads to TMDB's page", (tester) async {
      final browser = BrowserProbe(tester);
      await open(tester);
      await openForm(tester);
      await press(tester, 'Get your key');
      await tester.pumpAndSettle();
      expect(browser.opened, [
        Uri.parse('https://www.themoviedb.org/settings/api'),
      ]);
      expect(field, findsOneWidget, reason: 'the key still has to come here');
    });

    testLogging('a key that cannot be stored is in force until the app '
        'closes, says so, and is not in the log', (tester) async {
      await open(tester, full: true);
      await openForm(tester);
      await type(tester, _own);
      await press(tester, 'Save');
      answer.complete(const ServiceAccepted());
      await tester.pumpAndSettle();
      expect(TmdbConfig.apiKey, _own);
      expect(find.text(_l10n.settingsNotSaved), findsOneWidget);
      expect(loggedMessages(LogLevel.warning), [
        'Settings: integrations.tmdb is not saved (StateError)',
      ]);
      expectLogHoldsNone([_own]);
    });

    testWidgets("Nuvio's key goes after a question, and its row with it", (
      tester,
    ) async {
      await open(tester, stored: {PrefKeys.nuvioTmdbApiKey.name: _nuvio});
      final row = find.text(_l10n.accountNuvioTmdbKey);
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(find.text("Remove Nuvio's TMDB key?"), findsOneWidget);
      await press(tester, 'Cancel');
      await tester.pumpAndSettle();
      expect(TmdbConfig.apiKey, _nuvio);
      await tester.tap(row);
      await tester.pumpAndSettle();
      await press(tester, 'Remove');
      await tester.pumpAndSettle();
      expect(row, findsNothing);
      expect(TmdbConfig.apiKey, isEmpty);
      expect(prefs.peek(PrefKeys.nuvioTmdbApiKey), isNull);
      expect(
        find.text('Not set. Explore and posters need one.'),
        findsOneWidget,
      );
    });

    // The row that had the focus goes away with the key.
    testWidgets('on a TV the focus goes on to a row beside it', (tester) async {
      await open(
        tester,
        stored: {PrefKeys.nuvioTmdbApiKey.name: _nuvio},
        preset: FormFactorPreset.tv,
      );
      for (var i = 0; i < 4 && focusedStopId() != _nuvioStop; i++) {
        await keys.press(tester, 'D');
      }
      expectFocus(_nuvioStop);
      await keys.press(tester, 'O');
      await tester.pumpAndSettle();
      final question = find.widgetWithText(NfButton, 'Remove');
      expect(question, findsOneWidget);
      for (var i = 0; i < 2 && !_hasFocus(tester, question); i++) {
        await keys.press(tester, 'R');
      }
      await keys.press(tester, 'O');
      await tester.pumpAndSettle();
      expect(TmdbConfig.apiKey, isEmpty);
      expect(focusedStopId(), startsWith('settings-integrations.'));
      expect(focusedStopId(), isNot(_nuvioStop));
      await keys.press(tester, 'D');
      expect(focusedStopId(), startsWith('settings-integrations.'));
    });

    testWidgets('the skip services are off until they are switched on', (
      tester,
    ) async {
      await open(tester);
      for (final (title, key) in [
        ('AnimeSkip', PrefKeys.animeSkipIntegrationEnabled),
        ('IntroDB', PrefKeys.introDbIntegrationEnabled),
      ]) {
        expect(prefs.get(key), isFalse);
        await tester.tap(find.text(title));
        await tester.pumpAndSettle();
        expect(prefs.get(key), isTrue, reason: title);
      }
    });
  });
}
