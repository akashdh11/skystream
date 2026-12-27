/// The languages that a video's subtitle starts in, as the viewer has set them.
library;

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:skystream/common/l10n/app_locale.dart' show appLocaleProvider;

import '../domain/track_language.dart' show languageCodeOf;
import '../settings/player_rows.dart'
    show preferredSubtitleLanguage, subtitleLanguagesFor;

part 'subtitle_languages_provider.g.dart';

/// The languages that Auto looks for a subtitle in, the best one first, each as
/// [languageCodeOf] writes it.
@riverpod
List<String> subtitleLanguages(Ref ref) => [
  for (final code in subtitleLanguagesFor(
    picked: ref.watch(preferredSubtitleLanguage.current),
    app: ref.watch(appLocaleProvider).languageCode,
  ))
    ?languageCodeOf(code),
];
