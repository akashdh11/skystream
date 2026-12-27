/// How a TV's keys come into Search's results from the bar and the letter grid
/// (Rulings 3G-83, 3G-108, 3T-8 and 3T-28), whichever results show: every
/// provider's sections, or one provider's grid (plan 3I, Task 3I-7c).
library;

import 'package:flutter/services.dart' show KeyEvent;
import 'package:flutter/widgets.dart' show FocusNode, KeyEventResult;

/// What the results do with a TV's key that comes to them from the bar or the
/// letter grid.
abstract interface class SearchResultsEntry {
  /// The results' entry for [event], a press of Down on a pill of the bar:
  /// handled when it moved focus, else ignored, and the press is the engine's.
  KeyEventResult enterFromBar(KeyEvent event);

  /// The results' entry with no key, as End from the letter grid's end-most key
  /// makes it (plan 3T, Rulings 3T-8 and 3T-28).
  ///
  /// True whenever it has requested an entry, whether that entry focused now
  /// or waits for a remembered card that is brought back: the engine's
  /// `requestEntry` says false while it waits, and the caller's next step,
  /// `requestEntryNear`, would drop the waiting entry. False only with
  /// nothing to enter: no Retry, no check section and no titles.
  bool enterFirstBand();
}

/// Hands a press of Down on Search's bar to the results' entry rule on a TV
/// (Rulings 3G-83 and 3G-108), which goes by a TV's order: to a Retry, else the
/// check section, else the first titles. The bar is no stop of the results',
/// and the engine, which looks below it, misses what they hold above their
/// view, and all past what they have built. The screen makes one, gives it to
/// each results view it builds, and hands it Down from a pill of its bar
/// ([fromBar]) and End from the letter grid ([enterFirstBand], plan 3T, Ruling
/// 3T-8); the view in the tree answers.
final class SearchSectionEntry {
  SearchResultsEntry? _view;

  /// What the results' entry rule does with [event], pressed on the bar:
  /// handled when it moved focus, else ignored, as while no results view is
  /// in the tree.
  KeyEventResult fromBar(FocusNode node, KeyEvent event) =>
      _view?.enterFromBar(event) ?? KeyEventResult.ignored;

  /// [SearchResultsEntry.enterFirstBand] of the results in the tree, false
  /// with none.
  bool enterFirstBand() => _view?.enterFirstBand() ?? false;

  /// [view] answers from now on.
  void take(SearchResultsEntry view) => _view = view;

  /// Lets go of [view], should it be the one that answers.
  void letGo(SearchResultsEntry view) {
    if (identical(_view, view)) _view = null;
  }
}
