/// General's rows: what each offers, what it says for what is stored, and that
/// a pick reaches the store as v2 wrote it. Nobody else is told: the app's
/// language, its start tab and the history follow what is stored, and are tested
/// where they do.
library;

import 'dart:ui' show Locale;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show AppDestination;
import 'package:sky_data/sky_data.dart' show Preferences;
import 'package:skystream/common/data/data_providers.dart';
import 'package:skystream/common/l10n/app_locale.dart';
import 'package:skystream/common/settings/settings.dart';
import 'package:skystream/features/settings/settings.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../app/support/test_preferences.dart';
import '../../support/settings_tree_check.dart';

final _l10n = AppLocalizationsEn();

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(binding.platformDispatcher.clearLocalesTestValue);
  setUp(() {
    binding.platformDispatcher.localesTestValue = const [Locale('de', 'AT')];
  });

  late Preferences prefs;
  late ContainerSettingsScope scope;

  /// The rows over a store that holds [values], their values followed as on a
  /// screen.
  Future<void> open([Map<String, Object> values = const {}]) async {
    prefs = await testPreferences(values);
    final container = ProviderContainer.test(
      overrides: [preferencesProvider.overrideWithValue(prefs)],
    );
    container
      ..listen(languageRow.value.current, (_, _) {})
      ..listen(defaultHomeScreenRow.value.current, (_, _) {})
      ..listen(recordWatchHistoryRow.value.current, (_, _) {})
      ..listen(fullScreenModeRow.value.current, (_, _) {})
      ..listen(forYouRow.value.current, (_, _) {});
    scope = ContainerSettingsScope(container);
  }

  /// The label that is chosen in [row], or null when none is.
  String? chosen(ChoiceRow<Object?> row) {
    final choices = row.choices(_l10n, scope);
    return choices.chosen == null
        ? null
        : choices.options[choices.chosen!].label;
  }

  /// Picks the option called [label] in [row].
  Future<void> pick(ChoiceRow<Object?> row, String label) async {
    final choices = row.choices(_l10n, scope);
    final place = choices.options.indexWhere((each) => each.label == label);
    await row.value.save(scope.container.read, choices.options[place].value);
    await pumpEventQueue();
  }

  group('Language', () {
    test("offers the device's, which it names, then each language of the app "
        'by its own name', () async {
      await open();

      final options = languageRow.choices(_l10n, scope).options;

      expect(
        (options.first.label, options.first.line),
        ('System default', 'Deutsch'),
      );
      expect(options, hasLength(1 + AppLocalizations.supportedLocales.length));
      expect(options.skip(1).map((option) => option.line), everyElement(null));
      final labels = [for (final option in options.skip(1)) option.label];
      expect(labels.take(3), ['العربية', 'العربية (الشامية)', 'অসমীয়া']);
      expect(
        labels,
        containsAllInOrder(['English', 'हिन्दी', 'ಕನ್ನಡ', '繁體中文']),
      );
      expect(labels.toSet(), hasLength(labels.length));
    });

    test("names the device's language as it changes", () async {
      await open({'language': 'kn'});
      binding.platformDispatcher.localesTestValue = const [Locale('ja', 'JP')];

      final first = languageRow.choices(_l10n, scope).options.first;
      expect((first.label, first.line), ('System default', '日本語'));
    });

    test("is the device's while none is stored", () async {
      await open();

      expect(languageRow.line(_l10n, scope), 'System default');
      expect(chosen(languageRow), 'System default');
    });

    test('is the one the app speaks for what is stored', () async {
      for (final (tag, name) in [
        ('kn', 'ಕನ್ನಡ'),
        ('zh-Hant', '繁體中文'),
        ('ar-apc', 'العربية (الشامية)'),
        // Not written like this by any version, and read as English.
        ('en-US', 'English'),
        ('', 'English'),
      ]) {
        await open({'language': tag});

        expect(languageRow.line(_l10n, scope), name, reason: tag);
        expect(chosen(languageRow), name, reason: tag);
      }
    });

    test('shows a tag the app does not know as it is, with none chosen, and '
        'keeps it until somebody picks', () async {
      await open({'language': 'tlh'});

      expect(languageRow.line(_l10n, scope), 'tlh');
      expect(chosen(languageRow), isNull);
      expect(prefs.peekRaw('language'), 'tlh');

      await pick(languageRow, 'English');
      expect(prefs.peekRaw('language'), 'en');
      expect(languageRow.line(_l10n, scope), 'English');
    });

    test('is written as the app writes it when the language it already is gets '
        'picked', () async {
      await open({'language': 'en-US'});

      await pick(languageRow, 'English');

      expect(prefs.peekRaw('language'), 'en');
      expect(languageRow.line(_l10n, scope), 'English');
    });

    test('stores the tag v2 wrote for each, and nothing for the '
        "device's", () async {
      await open();
      final options = languageRow.choices(_l10n, scope).options;

      final stored = <String, Object?>{};
      for (final option in options.skip(1)) {
        await pick(languageRow, option.label);
        expect(languageRow.line(_l10n, scope), option.label);
        stored[option.label] = prefs.peekRaw('language');
      }

      expect(stored, containsPair('English', 'en'));
      expect(stored, containsPair('Português (Brasil)', 'pt-BR'));
      expect(stored, containsPair('繁體中文', 'zh-Hant'));
      expect(stored, containsPair('العربية (الشامية)', 'ar-apc'));
      // The app speaks each one that was picked, in the order of the list.
      expect([
        for (final tag in stored.values)
          resolveAppLocale(saved: tag! as String, deviceLocales: const []),
      ], AppLocalizations.supportedLocales);

      await pick(languageRow, 'System default');
      expect(prefs.containsRaw('language'), isFalse);
    });
  });

  group('Default Home Screen', () {
    test('offers four tabs, and not Settings', () async {
      await open();

      final options = defaultHomeScreenRow.choices(_l10n, scope).options;

      expect(
        [for (final option in options) (option.label, option.line)],
        [
          ('Home', null),
          ('Explore', null),
          ('Search', null),
          ('Library', null),
        ],
      );
      expect(chosen(defaultHomeScreenRow), 'Home');
      expect(defaultHomeScreenRow.line(_l10n, scope), 'Home');
    });

    test('is the tab the app starts in for what is stored', () async {
      for (final (path, name) in [
        ('/explore', 'Explore'),
        ('/library', 'Library'),
        // No tab of the app: it starts in Home.
        ('/nowhere', 'Home'),
      ]) {
        await open({'default_home_screen': path});

        expect(defaultHomeScreenRow.line(_l10n, scope), name, reason: path);
        expect(chosen(defaultHomeScreenRow), name, reason: path);
        expect(prefs.peekRaw('default_home_screen'), path);
      }
    });

    test('says Settings when that is stored, with none chosen', () async {
      await open({'default_home_screen': '/settings'});

      expect(defaultHomeScreenRow.line(_l10n, scope), 'Settings');
      expect(chosen(defaultHomeScreenRow), isNull);
    });

    test('stores the path of the tab', () async {
      await open();

      for (final (label, tab) in [
        ('Explore', AppDestination.explore),
        ('Search', AppDestination.search),
        ('Library', AppDestination.library),
        ('Home', AppDestination.home),
      ]) {
        await pick(defaultHomeScreenRow, label);
        expect(prefs.peekRaw('default_home_screen'), tab.path);
        expect(defaultHomeScreenRow.line(_l10n, scope), label);
      }
    });
  });

  test('Record Watch History says what it does while it is on', () async {
    await open();
    expect(
      recordWatchHistoryRow.line(_l10n, scope),
      'Powers Continue watching',
    );

    await recordWatchHistoryRow.value.save(scope.container.read, false);
    await pumpEventQueue();
    expect(prefs.peekRaw('watch_history_enabled'), isFalse);
    expect(recordWatchHistoryRow.line(_l10n, scope), 'Disabled');
  });

  test('For you is on until somebody turns it off, and says what it is for '
      'either way', () async {
    await open();
    expect(scope.watch(forYouRow.value.current), isTrue);
    final line = forYouRow.line(_l10n, scope);
    expect(line, 'A row on Home, picked from what you watch and bookmark');

    await forYouRow.value.save(scope.container.read, false);
    await pumpEventQueue();
    expect(prefs.peekRaw('for_you'), isFalse);
    expect(scope.watch(forYouRow.value.current), isFalse);
    expect(forYouRow.line(_l10n, scope), line);
  });

  group('Full screen mode', () {
    test('is off until somebody turns it on', () async {
      for (final (stored, on) in [
        (<String, Object>{}, false),
        ({'full_screen_mode': false}, false),
        ({'full_screen_mode': true}, true),
      ]) {
        await open(stored);
        expect(scope.watch(fullScreenModeRow.value.current), on);
      }
    });

    test('stores what v2 stored, and says what it is for either way', () async {
      const line =
          'The app fills the screen and the player uses its TV layout, for a '
          'computer plugged into a television.';
      await open();
      expect(fullScreenModeRow.line(_l10n, scope), line);

      for (final on in [true, false]) {
        await fullScreenModeRow.value.save(scope.container.read, on);
        await pumpEventQueue();
        expect(prefs.peekRaw('full_screen_mode'), on);
        expect(scope.watch(fullScreenModeRow.value.current), on);
        expect(fullScreenModeRow.line(_l10n, scope), line);
      }
    });
  });
}
