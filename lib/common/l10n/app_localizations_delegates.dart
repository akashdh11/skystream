import 'package:flutter/foundation.dart'
    show SynchronousFuture, visibleForTesting;
import 'package:flutter/widgets.dart' show Locale, LocalizationsDelegate;
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:skystream/common/l10n/app_texts.dart';
import 'package:skystream/l10n/generated/app_localizations.dart'
    show AppLocalizations;

/// The localizations every `MaterialApp` of the app lists: its own strings
/// (`app_texts.dart`), then package:material_ui's, which hold
/// package:cupertino_ui's and the widgets layer's (plan 2U, Ruling 2U-3), each
/// asked for a language by its standard name ([frameworkLocaleOf]).
///
/// Until Flutter 3.50.3 the generated `AppLocalizations.localizationsDelegates`
/// named the SDK's Material and Cupertino localizations instead, which
/// material_ui's and cupertino_ui's widgets never read, so shipping code never
/// names it. gen-l10n writes material_ui's now, but hands them a language as the
/// app calls it, and its own delegate holds every language in memory
/// (test/architecture/no_generated_delegates_test.dart).
final List<LocalizationsDelegate<dynamic>> appLocalizationsDelegates =
    List.unmodifiable([
      const _AppTexts(),
      for (final delegate in GlobalMaterialLocalizations.delegates)
        _ByStandardName(delegate),
    ]);

/// The app's own texts, at once where they are in memory: the language of
/// `appLocaleProvider` always is. A page that goes by the device's language
/// before the app is there may have to wait, and then Flutter holds the first
/// frame back.
class _AppTexts extends LocalizationsDelegate<AppLocalizations> {
  const _AppTexts();

  @override
  bool isSupported(Locale locale) => AppLocalizations.supportedLocales.any(
    (supported) => supported.languageCode == locale.languageCode,
  );

  @override
  Future<AppLocalizations> load(Locale locale) => switch (loadTexts(locale)) {
    final Future<bool> coming => coming.then(
      (isThere) => _of(locale, isThere: isThere),
    ),
    final bool isThere => SynchronousFuture(_of(locale, isThere: isThere)),
  };

  static AppLocalizations _of(Locale locale, {required bool isThere}) =>
      isThere ? textsIn(locale) : englishTexts;

  @override
  bool shouldReload(_AppTexts old) => false;
}

/// The name by which Flutter's own localizations know the app's [locale].
///
/// Levantine Arabic is `ar_apc` in the app, as in version 2, whose people have
/// `ar-apc` saved. `apc` is a language's code where a country's belongs: a debug
/// build stops there by an assertion ("non-standard locale form"), and a release
/// build takes Arabic's texts and dates. So it is Arabic here.
@visibleForTesting
Locale frameworkLocaleOf(Locale locale) =>
    locale == const Locale('ar', 'apc') ? const Locale('ar') : locale;

/// One of Flutter's own delegates, which gets [frameworkLocaleOf] the app's locale.
class _ByStandardName extends LocalizationsDelegate<dynamic> {
  const _ByStandardName(this._delegate);

  final LocalizationsDelegate<dynamic> _delegate;

  /// The type that `Localizations.of` finds the texts by.
  @override
  Type get type => _delegate.type;

  @override
  bool isSupported(Locale locale) =>
      _delegate.isSupported(frameworkLocaleOf(locale));

  @override
  Future<dynamic> load(Locale locale) =>
      _delegate.load(frameworkLocaleOf(locale));

  /// Flutter's own never do, and the list above is made once.
  @override
  bool shouldReload(_ByStandardName old) => false;
}
