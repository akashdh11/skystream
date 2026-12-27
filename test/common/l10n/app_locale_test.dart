/// Which language the app comes up in.
///
/// [resolveAppLocale] is the rule: the language the user saved, else the first
/// of the device's languages that the app ships, else English. v2's
/// `LocaleNotifier` tests held these cases, driven through a real Hive box. The
/// rule takes the saved tag and the device's list as arguments, so the cases
/// here need neither.
///
/// [AppLocale] is the provider over `Preferences`: it reads the saved language
/// when it is built, and follows every change made to it afterwards. It reads
/// the device's list from the binding's dispatcher, so these tests set it with
/// `localesTestValue`, as v2's `LocaleNotifier` tests did.
library;

import 'dart:ui' show Locale;

import 'package:flutter/foundation.dart' show FlutterError, FlutterErrorDetails;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart' show PrefKeys, Preferences;
import 'package:skystream/common/data/data_providers.dart';
import 'package:skystream/common/l10n/app_locale.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../app/support/test_preferences.dart';

const Locale _traditionalChinese = Locale.fromSubtags(
  languageCode: 'zh',
  scriptCode: 'Hant',
);

/// How a widget test fixes the app's locale, with `overrideWith`: the subclass
/// decides the locale, so the provider needs no preferences.
class _FixedLocale extends AppLocale {
  _FixedLocale(this._locale);

  final Locale _locale;

  @override
  Locale build() => _locale;
}

/// The real [AppLocale], noting in [_told] each time the binding tells it that
/// the device's languages changed. It notes before it does anything else, so a
/// count holds whatever the notifier does next, a read of a disposed ref
/// included (backlog g25).
class _CountingLocale extends AppLocale {
  _CountingLocale(this._told);

  final List<_CountingLocale> _told;

  @override
  void didChangeLocales(List<Locale>? locales) {
    _told.add(this);
    super.didChangeLocales(locales);
  }
}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(binding.platformDispatcher.clearLocalesTestValue);

  Locale device(List<Locale> list) =>
      resolveAppLocale(saved: null, deviceLocales: list);

  group('with nothing saved, the device decides', () {
    test('a German device comes up in German', () {
      expect(device(const [Locale('de', 'DE')]), const Locale('de'));
    });

    test('a Japanese device comes up in Japanese', () {
      expect(device(const [Locale('ja', 'JP')]), const Locale('ja'));
    });

    test('an Indian device set to Hindi comes up in Hindi', () {
      expect(device(const [Locale('hi', 'IN')]), const Locale('hi'));
      expect(
        device(const [Locale('hi', 'IN'), Locale('en', 'IN')]),
        const Locale('hi'),
      );
    });

    test('a language we do not ship falls back to English', () {
      // Not to `supportedLocales.first`, which is what Flutter's own
      // last-resort resolution would pick here.
      expect(AppLocalizations.supportedLocales.first, const Locale('ar'));

      expect(device(const [Locale('th', 'TH')]), const Locale('en'));
      expect(device(const [Locale('xx')]), const Locale('en'));
    });

    test('a device that reports no language comes up in English', () {
      expect(device(const []), const Locale('en'));
    });

    test('the first device language we do ship wins', () {
      expect(
        device(const [
          Locale('is', 'IS'), // not shipped
          Locale('ja', 'JP'), // shipped
          Locale('en', 'US'),
        ]),
        const Locale('ja'),
      );
      expect(device(const [Locale('xx'), Locale('ja')]), const Locale('ja'));
    });

    test('pt-BR gets the Brazilian translation and pt-PT gets pt', () {
      expect(device(const [Locale('pt', 'BR')]), const Locale('pt', 'BR'));
      expect(device(const [Locale('pt', 'PT')]), const Locale('pt'));
    });

    test('a script we do not ship does not hide the country that we do', () {
      // Only the language-and-country match can decide this one: the full
      // locale and the language with its script are not shipped, and the
      // language alone would give the Portuguese of Portugal.
      expect(
        device(const [
          Locale.fromSubtags(
            languageCode: 'pt',
            scriptCode: 'Latn',
            countryCode: 'BR',
          ),
        ]),
        const Locale('pt', 'BR'),
      );
    });

    test('Traditional Chinese regions get zh-Hant, not Simplified', () {
      // Android reports the script subtag, and some hosts only the region.
      expect(
        device(const [
          Locale.fromSubtags(
            languageCode: 'zh',
            scriptCode: 'Hant',
            countryCode: 'TW',
          ),
        ]),
        _traditionalChinese,
      );
      expect(device(const [Locale('zh', 'TW')]), _traditionalChinese);
      expect(device(const [Locale('zh', 'HK')]), _traditionalChinese);
      expect(device(const [Locale('zh', 'MO')]), _traditionalChinese);
      expect(device(const [Locale('zh', 'CN')]), const Locale('zh'));
    });

    test('the script decides Chinese wherever it is used', () {
      // Traditional Chinese outside Taiwan, Hong Kong and Macao (a phone in
      // the United States) is still Traditional, and Simplified is plain zh.
      expect(
        device(const [
          Locale.fromSubtags(
            languageCode: 'zh',
            scriptCode: 'Hant',
            countryCode: 'US',
          ),
        ]),
        _traditionalChinese,
      );
      expect(
        device(const [
          Locale.fromSubtags(
            languageCode: 'zh',
            scriptCode: 'Hans',
            countryCode: 'CN',
          ),
        ]),
        const Locale('zh'),
      );
    });

    test('a regional variant we do not ship falls to its language', () {
      expect(device(const [Locale('de', 'AT')]), const Locale('de'));
    });
  });

  group('a saved choice', () {
    test('English on a German device is honoured, not treated as unset', () {
      expect(
        resolveAppLocale(
          saved: 'en',
          deviceLocales: const [Locale('de', 'DE')],
        ),
        const Locale('en'),
      );
    });

    test('outranks the device', () {
      expect(
        resolveAppLocale(
          saved: 'fr',
          deviceLocales: const [Locale('de', 'DE')],
        ),
        const Locale('fr'),
      );
      expect(
        resolveAppLocale(saved: 'kn', deviceLocales: const [Locale('de')]),
        const Locale('kn'),
      );
    });

    test('survives with its script', () {
      // 'zh' alone reads back as Simplified.
      expect(
        resolveAppLocale(saved: 'zh-Hant', deviceLocales: const []),
        _traditionalChinese,
      );
      expect(
        resolveAppLocale(
          saved: 'zh-Hant',
          deviceLocales: const [Locale('en', 'US')],
        ),
        _traditionalChinese,
      );
    });

    test('keeps its country when the app ships that variant', () {
      expect(
        resolveAppLocale(saved: 'pt-BR', deviceLocales: const []),
        const Locale('pt', 'BR'),
      );
    });

    test('a regional tag resolves to its language', () {
      expect(
        resolveAppLocale(saved: 'de-AT', deviceLocales: const []),
        const Locale('de'),
      );
      expect(
        resolveAppLocale(saved: 'en-US', deviceLocales: const []),
        const Locale('en'),
      );
    });

    test('a tag we no longer ship falls back to English, not the device', () {
      expect(
        resolveAppLocale(saved: 'xx', deviceLocales: const []),
        const Locale('en'),
      );
      expect(
        resolveAppLocale(saved: 'xx-YY', deviceLocales: const [Locale('ja')]),
        const Locale('en'),
      );
    });

    test('a corrupt tag with no language falls back to English', () {
      // `Locale` asserts on an empty language, so each of these used to throw
      // in every debug launch. The device does not decide here either.
      for (final tag in ['', '-US', '-', '-Hant']) {
        expect(
          resolveAppLocale(saved: tag, deviceLocales: const [Locale('ja')]),
          const Locale('en'),
          reason: '"$tag" has no language',
        );
      }
    });
  });

  group('the language a saved tag names', () {
    test('is the one the app speaks for it', () {
      expect(localeOfSavedTag('kn'), const Locale('kn'));
      expect(localeOfSavedTag('pt-BR'), const Locale('pt', 'BR'));
      expect(localeOfSavedTag('zh-Hant'), _traditionalChinese);
      expect(localeOfSavedTag('en-US'), const Locale('en'));
      expect(localeOfSavedTag('de-AT'), const Locale('de'));
    });

    test('is none for a tag that the app answers with English', () {
      for (final tag in ['xx', 'xx-YY', '', '-US', '-', '-Hant']) {
        expect(localeOfSavedTag(tag), isNull, reason: '"$tag"');
      }
    });
  });

  group('every locale the app ships', () {
    test('resolves to itself from the device list', () {
      for (final locale in AppLocalizations.supportedLocales) {
        expect(
          device([locale]),
          locale,
          reason: '$locale must resolve to itself',
        );
      }
    });

    test('resolves to itself from a saved tag', () {
      for (final locale in AppLocalizations.supportedLocales) {
        expect(
          resolveAppLocale(
            saved: locale.toLanguageTag(),
            deviceLocales: const [],
          ),
          locale,
          reason: '${locale.toLanguageTag()} must read back as $locale',
        );
      }
    });
  });

  group('appLocaleProvider', () {
    /// A container over [prefs], with the locale built, and each change to it
    /// added to [changes].
    ProviderContainer containerOver(Preferences prefs, List<Locale> changes) {
      final container = ProviderContainer(
        overrides: [preferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(container.dispose);
      container.listen(appLocaleProvider, (_, next) => changes.add(next));
      return container;
    }

    // The device speaks English unless a test says otherwise; the `tearDown`
    // above takes the value away again.
    setUp(() {
      binding.platformDispatcher.localesTestValue = const [Locale('en', 'US')];
    });

    test('starts in the language that was saved', () async {
      final prefs = await testPreferences({'language': 'kn'});
      final container = containerOver(prefs, []);

      expect(container.read(appLocaleProvider), const Locale('kn'));
    });

    test('with nothing saved, starts in the language of the device', () async {
      binding.platformDispatcher.localesTestValue = const [Locale('de', 'DE')];
      final prefs = await testPreferences();
      final container = containerOver(prefs, []);

      expect(container.read(appLocaleProvider), const Locale('de'));
    });

    test('a saved language outranks the language of the device', () async {
      binding.platformDispatcher.localesTestValue = const [Locale('de', 'DE')];
      final prefs = await testPreferences({'language': 'kn'});
      final container = containerOver(prefs, []);

      expect(container.read(appLocaleProvider), const Locale('kn'));
    });

    test('a language saved after start-up switches the app', () async {
      final prefs = await testPreferences();
      final changes = <Locale>[];
      final container = containerOver(prefs, changes);

      await prefs.set(PrefKeys.language, 'hi');
      await Future<void>.delayed(Duration.zero);

      expect(container.read(appLocaleProvider), const Locale('hi'));
      expect(changes, [const Locale('hi')], reason: 'one change, to Hindi');
    });

    test('a language written by name applies at once', () async {
      final prefs = await testPreferences();
      final container = containerOver(prefs, []);

      // The v2 import writes each setting by its name, as `setRaw` does.
      await prefs.setRaw('language', 'hi');
      await Future<void>.delayed(Duration.zero);

      expect(container.read(appLocaleProvider), const Locale('hi'));
    });

    test('follows each change, not only the first', () async {
      final prefs = await testPreferences();
      final changes = <Locale>[];
      containerOver(prefs, changes);

      for (final tag in ['hi', 'kn', 'hi']) {
        await prefs.set(PrefKeys.language, tag);
        await Future<void>.delayed(Duration.zero);
      }

      expect(changes, const [Locale('hi'), Locale('kn'), Locale('hi')]);
    });

    test('a saved language the app does not ship reads as English', () async {
      final prefs = await testPreferences({'language': 'kn'});
      final changes = <Locale>[];
      final container = containerOver(prefs, changes);

      await prefs.set(PrefKeys.language, 'xx');
      await Future<void>.delayed(Duration.zero);

      expect(container.read(appLocaleProvider), const Locale('en'));
      expect(changes, [const Locale('en')]);
    });

    test(
      'taking the language back to unset follows the device again',
      () async {
        binding.platformDispatcher.localesTestValue = const [
          Locale('de', 'DE'),
        ];
        final prefs = await testPreferences({'language': 'kn'});
        final container = containerOver(prefs, []);
        expect(container.read(appLocaleProvider), const Locale('kn'));

        await prefs.set(PrefKeys.language, null);
        await Future<void>.delayed(Duration.zero);

        expect(container.read(appLocaleProvider), const Locale('de'));
      },
    );

    test(
      'a stored tag with no language reads as English, not the device',
      () async {
        binding.platformDispatcher.localesTestValue = const [
          Locale('ja', 'JP'),
        ];
        final prefs = await testPreferences({'language': ''});
        final changes = <Locale>[];
        final container = containerOver(prefs, changes);
        expect(container.read(appLocaleProvider), const Locale('en'));

        // The listener resolves each later write as well, and an assert in it
        // would be an uncaught error that fails the test.
        await prefs.set(PrefKeys.language, 'kn');
        await Future<void>.delayed(Duration.zero);
        await prefs.set(PrefKeys.language, '-US');
        await Future<void>.delayed(Duration.zero);

        expect(container.read(appLocaleProvider), const Locale('en'));
        expect(changes, [const Locale('kn'), const Locale('en')]);
      },
    );

    test('a container that is gone no longer follows the language', () async {
      final prefs = await testPreferences();
      final container = containerOver(prefs, []);
      container.read(appLocaleProvider);

      container.dispose();

      // A change that reached a disposed notifier would throw from the stream's
      // listener, and fail the test as an uncaught error.
      await prefs.set(PrefKeys.language, 'hi');
      await Future<void>.delayed(Duration.zero);

      expect(prefs.peek(PrefKeys.language), 'hi', reason: 'the write was made');
    });

    group('and a change of the device language while it runs', () {
      test('with nothing saved, switches the app', () async {
        final prefs = await testPreferences();
        final changes = <Locale>[];
        final container = containerOver(prefs, changes);
        expect(container.read(appLocaleProvider), const Locale('en'));

        binding.platformDispatcher.localesTestValue = const [
          Locale('hi', 'IN'),
        ];

        expect(container.read(appLocaleProvider), const Locale('hi'));
        expect(changes, [const Locale('hi')]);
      });

      test('with a language saved, leaves the app as it is', () async {
        final prefs = await testPreferences({'language': 'kn'});
        final changes = <Locale>[];
        final container = containerOver(prefs, changes);

        binding.platformDispatcher.localesTestValue = const [
          Locale('hi', 'IN'),
        ];

        expect(container.read(appLocaleProvider), const Locale('kn'));
        expect(changes, isEmpty);
      });

      test('is followed again once the saved language is taken away', () async {
        final prefs = await testPreferences();
        final container = containerOver(prefs, []);
        binding.platformDispatcher.localesTestValue = const [
          Locale('hi', 'IN'),
        ];
        expect(container.read(appLocaleProvider), const Locale('hi'));

        await prefs.set(PrefKeys.language, 'kn');
        await Future<void>.delayed(Duration.zero);
        binding.platformDispatcher.localesTestValue = const [
          Locale('de', 'DE'),
        ];
        expect(container.read(appLocaleProvider), const Locale('kn'));

        await prefs.set(PrefKeys.language, null);
        await Future<void>.delayed(Duration.zero);
        expect(container.read(appLocaleProvider), const Locale('de'));
      });

      test('is no longer followed by a container that is gone', () async {
        final prefs = await testPreferences();
        final container = containerOver(prefs, []);
        container.read(appLocaleProvider);

        container.dispose();

        // An observer left on the binding would read a disposed ref when the
        // change reaches it. The binding catches what an observer throws and
        // reports it, so a plain `test` would only print it: take the reports.
        final reported = <FlutterErrorDetails>[];
        final original = FlutterError.onError;
        FlutterError.onError = reported.add;
        addTearDown(() => FlutterError.onError = original);

        binding.platformDispatcher.localesTestValue = const [
          Locale('hi', 'IN'),
        ];

        expect(
          reported,
          isEmpty,
          reason: 'an observer was left on the binding',
        );
      });
    });

    test('is on the binding once, across a rebuild, and off it once its '
        'container is gone', () async {
      final prefs = await testPreferences();
      final made = <_CountingLocale>[];
      final told = <_CountingLocale>[];
      final container = ProviderContainer(
        overrides: [
          preferencesProvider.overrideWithValue(prefs),
          appLocaleProvider.overrideWith(() {
            final notifier = _CountingLocale(told);
            made.add(notifier);
            return notifier;
          }),
        ],
      );
      addTearDown(container.dispose);
      container.read(appLocaleProvider);
      container.invalidate(appLocaleProvider);
      container.read(appLocaleProvider);

      binding.platformDispatcher.localesTestValue = const [Locale('hi', 'IN')];
      expect(told, [same(made.last)], reason: 'one observer, rebuilt or not');

      container.dispose();
      binding.platformDispatcher.localesTestValue = const [Locale('kn', 'IN')];
      expect(told, hasLength(1), reason: 'none once the container is gone');
    });

    test('a subclass stands in for it, with no preferences', () {
      final container = ProviderContainer(
        overrides: [
          appLocaleProvider.overrideWith(
            () => _FixedLocale(const Locale('hi')),
          ),
        ],
      );
      addTearDown(container.dispose);

      expect(container.read(appLocaleProvider), const Locale('hi'));
    });
  });
}
