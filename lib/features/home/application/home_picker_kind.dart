/// The kind Home's provider picker was last narrowed to (plan 3I, decision
/// 15), kept in the preferences.
library;

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_data/sky_data.dart' show PrefKeys;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/extensions/provider_kinds.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;

part 'home_picker_kind.g.dart';

/// Each kind by the word it is stored as: v2's, so a person who comes from it
/// keeps their kind.
const Map<ProviderKind, String> _words = {
  ProviderKind.movies: 'movie',
  ProviderKind.series: 'series',
  ProviderKind.anime: 'anime',
  ProviderKind.live: 'livestream',
};

/// The kind Home's provider picker was last narrowed to
/// (`PrefKeys.homeCategoryFilter`), or null for All: nothing stored, or a word
/// that names no kind.
///
/// It is what the person chose, not what the picker shows: a kind with no
/// provider behind it reads as All there, and stays here until they choose
/// another, so it is back when its providers are.
///
/// It is read as the picker shows its chips, by when the preferences are open,
/// and kept for the launch.
@Riverpod(keepAlive: true)
class HomePickerKind extends _$HomePickerKind {
  @override
  ProviderKind? build() {
    final word = ref
        .read(preferencesProvider)
        .peek(PrefKeys.homeCategoryFilter);
    for (final MapEntry(:key, :value) in _words.entries) {
      if (value == word) return key;
    }
    return null;
  }

  /// Chooses [kind], or All for null: held at once, then written, All as
  /// nothing stored. A write the platform refuses is logged, by its type
  /// alone, and the kind holds for this launch.
  Future<void> choose(ProviderKind? kind) async {
    state = kind;
    try {
      await ref
          .read(preferencesProvider)
          .set(PrefKeys.homeCategoryFilter, _words[kind]);
    } on Object catch (error) {
      talker.warning(
        "Home: the picker's kind could not be written (${error.runtimeType})",
      );
    }
  }
}
