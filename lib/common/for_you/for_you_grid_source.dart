/// The page of Home's row "For you" (batch 2, part E).
library;

import 'dart:ui' show Locale;

import 'package:riverpod_annotation/riverpod_annotation.dart' show Ref;
import 'package:sky_data/sky_data.dart' show ForYouTitle;
import 'package:skystream/common/browse/grid_source.dart';
import 'package:skystream/common/for_you/for_you.dart' show forYouProvider;
import 'package:skystream/common/for_you/for_you_items.dart';
import 'package:skystream/common/l10n/app_locale.dart' show appLocaleProvider;
import 'package:skystream/common/l10n/app_texts.dart' show textsIn;

/// The grid of all that the open profile is suggested. It listens to nothing, as
/// a TMDB list's: a list that is reckoned anew never takes the page's place.
GridSource forYouGridSourceOf(Ref ref) {
  // The container: this build's ref can't be used once the source is disposed.
  final container = ref.container;
  return ForYouGridSource(
    titles: () => container.read(forYouProvider.notifier).known(),
    locale: () => container.read(appLocaleProvider),
  );
}

/// One page of what `forYouProvider` has, as Explore's posters with their year.
final class ForYouGridSource implements GridSource {
  const ForYouGridSource({
    required Future<List<ForYouTitle>> Function() titles,
    required Locale Function() locale,
  }) : _titles = titles,
       _locale = locale;

  final Future<List<ForYouTitle>> Function() _titles;
  final Locale Function() _locale;

  @override
  String get title => textsIn(_locale()).forYou;

  @override
  String? get subtitle => null;

  @override
  List<GridFilter> get filters => const [];

  @override
  String? get initialFilter => null;

  @override
  int get captionLines => 2;

  @override
  Future<GridBatch> fetch(GridRequest request) async => GridBatch(
    items: List.unmodifiable((await _titles()).map(forYouBrowseItemOf)),
    more: false,
  );
}
