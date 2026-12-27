import 'package:skystream/l10n/generated/app_localizations.dart';

/// [names] one after the other, with the comma that the app's language writes
/// between them: "Alpha, Beta", in Japanese and Chinese "Alpha、Beta".
///
/// For what stands on a page. What only a screen reader says keeps the plain
/// comma, at which every voice pauses.
String namesInARow(AppLocalizations l10n, Iterable<String> names) =>
    names.join(switch (_languageOf(l10n)) {
      'ja' || 'zh' => '、',
      'ar' || 'ur' => '، ',
      _ => ', ',
    });

/// The same for the [parts] of a sentence, "58 installed, 2 failed", which
/// Chinese parts with another comma than names.
String partsInARow(AppLocalizations l10n, Iterable<String> parts) =>
    _languageOf(l10n) == 'zh' ? parts.join('，') : namesInARow(l10n, parts);

/// "zh" for "zh_Hant" too: all kinds of a language write the same comma.
String _languageOf(AppLocalizations l10n) => l10n.localeName.split('_').first;
