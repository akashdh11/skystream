/// The add-ons' titles to suggest as a person types (plan 3S, decision 27).
library;

import 'dart:async' show StreamController, Timer, unawaited;

import 'package:sky_extensions/sky_extensions.dart'
    show
        CallScope,
        ExtensionFailure,
        StremioAddon,
        StremioCatalog,
        StremioRuntime;
import 'package:skystream/common/browse/browse_item.dart';
import 'package:skystream/common/extensions/stremio_addon_ref.dart';
import 'package:skystream/common/extensions/stremio_browse_items.dart'
    show stremioBrowseItemOf;
import 'package:skystream/common/search/search_order.dart';

/// How many of the add-ons' catalogs a text is asked of.
const int kStremioSuggestionCatalogs = 4;

/// How long the first answer waits for the others before it shows: less than a
/// submitted search gives them ([kOtherListsWait]), since the person still types.
const Duration kOtherSuggestionsWait = Duration(milliseconds: 400);

/// What [runtime]'s add-ons have for [text], under [scope]: the list so far,
/// once for each time that something is added to it.
///
/// It asks the first [kStremioSuggestionCatalogs] of
/// `StremioRuntime.searchCatalogs`, which take turns between the add-ons,
/// each by itself and at the address a submit asks, so a submit has those
/// answers already. The answers stand in one order, the nearest to [text]
/// first ([nearestFirst]), whichever came first: the first one waits
/// [kOtherSuggestionsWait] for the others, and a later one goes below, so that
/// nothing that shows moves. A title is listed once, by its type and its id. A
/// catalog that fails gives none. It closes once all have answered.
Stream<List<BrowseItem>> stremioSuggestionsOf(
  StremioRuntime runtime,
  String text, {
  required CallScope scope,
}) {
  final searched = SearchedTitle(text);
  final titles = <BrowseItem>[];
  final given = <(String, String)>{};
  // The answers that don't show yet, and the end of their wait.
  final waiting = <AnsweredList<_Suggestion>>[];
  Timer? wait;
  late final StreamController<List<BrowseItem>> answers;

  void show() {
    wait?.cancel();
    wait = null;
    final more = [
      for (final (:id, :item) in nearestFirst(waiting))
        if (given.add(id)) item,
    ];
    waiting.clear();
    if (more.isEmpty || scope.isCancelled) return;
    titles.addAll(more);
    answers.add(List.unmodifiable(titles));
  }

  Future<void> ask(
    int place,
    StremioAddon addon,
    StremioCatalog catalog,
  ) async {
    try {
      final page = await runtime.catalogPage(
        addon,
        catalog,
        extra: {'search': text.trim()},
        scope: scope,
      );
      if (scope.isCancelled || page.items.isEmpty) return;
      final addonRef = stremioAddonRef(addon.id);
      waiting.add(
        AnsweredList(
          searched,
          place: place,
          titles: [
            for (final preview in page.items)
              (
                id: (preview.type, preview.id),
                item: stremioBrowseItemOf(preview, addonRef: addonRef),
              ),
          ],
          nameOf: (title) => title.item.title,
          yearOf: (title) => title.item.year,
        ),
      );
      if (titles.isNotEmpty) return show();
      wait ??= Timer(kOtherSuggestionsWait, show);
    } on ExtensionFailure {
      // None from this one.
    }
  }

  answers = StreamController(
    onListen: () => unawaited(
      Future.wait([
        for (final (place, (addon, catalog))
            in runtime.searchCatalogs.take(kStremioSuggestionCatalogs).indexed)
          ask(place, addon, catalog),
      ]).whenComplete(() {
        show();
        return answers.close();
      }),
    ),
    onCancel: () => wait?.cancel(),
  );
  return answers.stream;
}

/// A title, and what it is told apart by.
typedef _Suggestion = ({(String type, String id) id, BrowseItem item});
