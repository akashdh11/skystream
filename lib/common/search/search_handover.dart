/// A search that another page starts: Library's, for a title that nothing
/// opens (plan 5A, 5A-R17), and Home's, among the titles of its provider.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart' show Ref, WidgetRef;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart' show AppDestination;
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/common/search/search_choice.dart'
    show ChosenProvider, SearchChoice;
import 'package:skystream/common/search/search_field_call.dart';
import 'package:skystream/common/search/search_results.dart';

part 'search_handover.g.dart';

/// The text that Search's field has to show when Search is built next, or null.
///
/// Search keeps the text of its field itself, for its own return. One that
/// comes from another page stands here until Search has taken it, also the empty one
/// of a new search ([searchOnly]).
@Riverpod(keepAlive: true)
final class SearchHandover extends _$SearchHandover {
  @override
  String? build() => null;

  /// Has Search show [text] in its field.
  void give(String text) => state = text;

  /// Search has it.
  void taken() => state = null;
}

/// Goes to Search and shows there what every installed provider has under
/// [query], whatever was searched last and wherever: among the live channels
/// for one that is [live], else among films and shows. Search's own choice is
/// that one from then on.
void searchElsewhere(WidgetRef ref, String query, {bool live = false}) {
  final text = query.trim();
  if (text.isNotEmpty) {
    ref.read(searchHandoverProvider.notifier).give(text);
    ref
        .read(searchResultsProvider.notifier)
        .submit(text, choice: SearchChoice(live: live));
  }
  ref.read(appNavigatorProvider).goTab(AppDestination.search);
}

/// Goes to Search for a new search of [provider] alone (the owner, 28 December 2026):
/// what was searched there before goes, the field is empty, and the cursor stands in it.
///
/// [provider] is Search's own choice from then on, as if it had been chosen there: its
/// pill names it, it stays until somebody chooses another there, and Movies & Shows or
/// Live TV holds again once it goes.
///
/// Search shows its first page, also where a whole list was left open over it.
void searchOnly(Ref ref, ChosenProvider provider) {
  final last = ref.read(searchLastChoiceProvider);
  ref.read(searchHandoverProvider.notifier).give('');
  ref.read(searchResultsProvider.notifier)
    ..clear()
    ..choose(SearchChoice(live: last.live, only: provider));
  ref.read(searchFieldCallProvider.notifier).ask();
  ref.read(appNavigatorProvider).openTab(AppDestination.search);
}
