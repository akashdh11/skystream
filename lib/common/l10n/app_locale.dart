import 'dart:async' show unawaited;
import 'dart:ui' show Locale;

import 'package:flutter/widgets.dart'
    show WidgetsBinding, WidgetsBindingObserver;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_data/sky_data.dart' show PrefKeys;
import 'package:skystream/common/data/data_providers.dart';
import 'package:skystream/common/l10n/app_texts.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

part 'app_locale.g.dart';

/// What the app speaks when nothing matches: English.
///
/// That is a saved tag the app does not ship (or that has no language), which
/// is answered without asking the device, and, with nothing saved, a device
/// list that holds no language the app ships.
///
/// This has to be explicit: Flutter's own last-resort fallback is
/// `supportedLocales.first`, which for this app is Arabic.
const Locale kFallbackLocale = Locale('en');

/// The locale the whole app is rendered in, one of
/// [AppLocalizations.supportedLocales].
///
/// [saved] is the tag the user picked in Settings, and null when none was: the
/// app follows the device. [deviceLocales] is the device's own language
/// preference list in priority order (`PlatformDispatcher.locales`).
///
/// Precedence, highest first:
///
///   1. the saved tag, which is sticky once picked. It is matched exactly,
///      script and country included, then by its language alone ('en-US' is
///      'en'). A tag the app does not ship, or a corrupt one with no language
///      ('', '-US'), is English: the device's list is not asked;
///   2. the device's list: each entry is tried in turn, and the first language
///      of the user's that the app ships wins;
///   3. English.
///
/// An entry of the device's list is matched by its full locale, then by
/// language and script (zh-Hant-TW is zh-Hant), then by language and country
/// (pt-BR is a translation of its own here, while pt-PT falls through to pt),
/// then, for Chinese in Taiwan, Hong Kong or Macao, as zh-Hant, then by
/// language alone (de-AT is de).
///
/// The rule lives here alone.
Locale resolveAppLocale({
  required String? saved,
  required List<Locale> deviceLocales,
}) {
  if (saved != null) return _resolveSaved(saved);
  for (final device in deviceLocales) {
    final match = _bestMatch(device);
    if (match != null) return match;
  }
  return kFallbackLocale;
}

/// Turns a saved tag back into a supported locale.
///
/// A tag we no longer ship (an old build's, a hand-edited box) is English.
/// Handing an unsupported locale to MaterialApp resolves it to
/// supportedLocales.first, which is Arabic; English is the honest answer.
Locale _resolveSaved(String tag) => localeOfSavedTag(tag) ?? kFallbackLocale;

/// The language of the app that a saved [tag] names, or null when it names
/// none: a tag the app does not ship, or a corrupt one with no language. The app
/// then speaks [kFallbackLocale], and Settings shows that nothing is chosen.
Locale? localeOfSavedTag(String tag) {
  // A corrupt tag with no language: `Locale` asserts on an empty language, so
  // parsing it would throw in every debug launch. A release build skips the
  // assert, and already gave English.
  if (tag.isEmpty || tag.startsWith('-')) return null;
  final parsed = _parseTag(tag);
  // Exact match first, script and country included.
  if (AppLocalizations.supportedLocales.contains(parsed)) return parsed;
  // Fall back to language-code-only match (e.g. 'en-US' → 'en')
  final languageOnly = Locale(parsed.languageCode);
  if (AppLocalizations.supportedLocales.contains(languageOnly)) {
    return languageOnly;
  }
  return null;
}

/// Parses `language`, `language-COUNTRY` or `language-Script`.
///
/// The script case matters for the one locale that needs it: zh-Hant is a
/// separate translation from zh, and reading its stored tag back as a country
/// subtag used to drop a Traditional-Chinese choice to Simplified on the next
/// launch.
Locale _parseTag(String tag) {
  final parts = tag.split('-');
  if (parts.length < 2 || parts[1].isEmpty) return Locale(parts.first);
  final subtag = parts[1];
  final isScript =
      subtag.length == 4 &&
      subtag ==
          '${subtag[0].toUpperCase()}${subtag.substring(1).toLowerCase()}';
  return isScript
      ? Locale.fromSubtags(languageCode: parts.first, scriptCode: subtag)
      : Locale(parts.first, subtag);
}

/// The supported locale that matches [device] best, or null when none does.
Locale? _bestMatch(Locale device) {
  const supported = AppLocalizations.supportedLocales;
  // Everything the device asked for: language, script and country.
  if (supported.contains(device)) return device;
  // Language + script: zh-Hant-TW → zh-Hant.
  if (device.scriptCode != null) {
    final languageAndScript = Locale.fromSubtags(
      languageCode: device.languageCode,
      scriptCode: device.scriptCode,
    );
    if (supported.contains(languageAndScript)) return languageAndScript;
  }
  // Language + country: pt-BR → pt-BR (which is a separate translation
  // here), while pt-PT falls through to plain pt below.
  if (device.countryCode != null) {
    final languageAndCountry = Locale(device.languageCode, device.countryCode);
    if (supported.contains(languageAndCountry)) return languageAndCountry;
  }
  // Traditional-Chinese regions do not always carry the script subtag, and
  // plain 'zh' here is Simplified - which a Taipei or Hong Kong user cannot
  // comfortably read.
  if (device.languageCode == 'zh' &&
      const {'TW', 'HK', 'MO'}.contains(device.countryCode)) {
    const traditional = Locale.fromSubtags(
      languageCode: 'zh',
      scriptCode: 'Hant',
    );
    if (supported.contains(traditional)) return traditional;
  }
  // Language only: de-AT → de.
  final languageOnly = Locale(device.languageCode);
  if (supported.contains(languageOnly)) return languageOnly;
  return null;
}

/// The locale the app is rendered in: [resolveAppLocale] over the language saved
/// in [PrefKeys.language] and the device's language list.
///
/// It reads the preferences' cache when it is built, and then follows
/// `Preferences.watch`, so a language written after the first frame applies at
/// once. The v2 import writes its settings that way, behind the migration
/// screen after the app is up. `MaterialApp` takes the locale from here.
///
/// The device's list is read through the binding,
/// `WidgetsBinding.instance.platformDispatcher`, and never through the
/// `PlatformDispatcher.instance` singleton. In the app they are one object, and
/// in a test the binding's is the one that `localesTestValue` sets.
///
/// With nothing saved, a change of the device's language while the app runs
/// (`didChangeLocales`) switches the app too, which v2 did not do. A saved
/// language is the user's choice, and the device does not move it.
///
/// It only reads. Settings writes the language (`languageRow`), and so does the
/// v2 import.
///
/// **What it says is in memory.** The app has the texts of one language
/// (`textsIn`), so a language that changes is read first and spoken then, and the
/// one before it is let go. The last one wins that was wanted. One whose texts
/// can't be read is English. Start-up has read the first one before the app is
/// built; until a slower one is there, the app speaks English.
@Riverpod(keepAlive: true)
class AppLocale extends _$AppLocale with WidgetsBindingObserver {
  /// The language that was wanted last.
  Locale? _wanted;

  @override
  Locale build() {
    final prefs = ref.watch(preferencesProvider);
    // The binding first: with none, the build fails here, before anything is
    // subscribed, and not again later in a listener that nobody awaits.
    final binding = WidgetsBinding.instance;
    // `watch` hands over the current value first, then each change. The first
    // is what `build` returns, and an equal locale notifies nobody.
    final changes = prefs
        .watch(PrefKeys.language)
        .listen((saved) => _speak(_resolve(saved)));
    ref.onDispose(changes.cancel);
    // A rebuild disposes before it builds, so each build adds the observer once.
    binding.addObserver(this);
    ref.onDispose(() => binding.removeObserver(this));
    final first = _resolve(prefs.peek(PrefKeys.language));
    return _whenRead(first) ?? kFallbackLocale;
  }

  /// The device's language list changed. The saved language is read again, so
  /// that it still wins over the new list.
  @override
  void didChangeLocales(List<Locale>? locales) {
    final saved = ref.read(preferencesProvider).peek(PrefKeys.language);
    _speak(_resolve(saved, locales));
  }

  void _speak(Locale wanted) {
    if (_whenRead(wanted) case final now?) state = now;
  }

  /// The language to speak for [wanted], at once if its texts are in memory or
  /// can't be read. Null while they are being read: the app speaks it as soon as
  /// they are there, unless another one is wanted by then.
  Locale? _whenRead(Locale wanted) {
    _wanted = wanted;
    switch (loadTexts(wanted)) {
      case final Future<bool> coming:
        unawaited(
          coming.then((isThere) {
            if (!ref.mounted) return;
            if (wanted == _wanted) state = _spoken(wanted, isThere: isThere);
            // Nobody speaks the one that came too late.
            keepTexts(state);
          }),
        );
        return null;
      case final bool isThere:
        return _spoken(wanted, isThere: isThere);
    }
  }

  static Locale _spoken(Locale wanted, {required bool isThere}) {
    final spoken = isThere ? wanted : kFallbackLocale;
    keepTexts(spoken);
    return spoken;
  }

  static Locale _resolve(String? saved, [List<Locale>? device]) =>
      resolveAppLocale(
        saved: saved,
        deviceLocales:
            device ?? WidgetsBinding.instance.platformDispatcher.locales,
      );
}
