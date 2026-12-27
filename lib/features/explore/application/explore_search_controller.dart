/// Explore's search: what it holds and what a person does there (plan 3S,
/// Task 3S-11, decisions 26 to 28).
library;

import 'dart:async' show StreamSubscription, Timer, unawaited;

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart' show ExploreSearchGrid;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:skystream/common/browse/browse_item.dart';
import 'package:skystream/common/browse/title_seeds.dart'
    show TitleSeed, titleSeedsProvider;
import 'package:skystream/common/metadata/explore_suggestions.dart';
import 'package:skystream/common/metadata/explore_words.dart' show ExploreMode;
import 'package:skystream/common/metadata/search_suggestions.dart'
    show kSearchSuggestionDelay, kSearchSuggestionMinChars;
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/common/search/search_history.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/features/explore/application/explore_search_state.dart';

part 'explore_search_controller.g.dart';

/// The most titles the lines suggest.
const int kExploreSuggestions = 10;

/// How long the add-ons' search waits after the last key where the results come as
/// a person types ([ExploreSearchController.searchAsTyped]): each asks every one of
/// their catalogs. A metadata service's waits [kSearchSuggestionDelay].
const Duration kAddonSearchDelay = Duration(milliseconds: 700);

/// What one open search holds while its page is out of the tree, as a tab
/// switch takes it out. The page keeps it in its own storage, which the shell
/// keeps by the page's key and drops as the page goes. So it lives just as long
/// as the page does.
final class ExploreSearchHolder {
  /// A search in Explore's source [source], with nothing typed yet.
  ExploreSearchHolder(this.source);

  /// The name of the source that is searched: the one Explore showed as the
  /// page opened, which can't change under it.
  final String source;

  ExploreSearchState _state = const ExploreSearchState();

  /// The text whose suggestions are held, all of them, trimmed, or empty.
  String _answered = '';

  /// Whether a suggestion was opened since the text last changed: its search is
  /// remembered then, and stands in the lines from the next text on.
  bool _opened = false;

  /// Whether the results themselves come as the person types
  /// ([ExploreSearchController.searchAsTyped]).
  bool _asTyped = false;

  /// Its source alone.
  @override
  String toString() => 'ExploreSearchHolder($source)';
}

/// Explore's search on the page that keeps [holder].
///
/// - **The lines.** With the field empty, the ten newest searches of the one
///   history (`searchHistoryProvider`), which Search reads too; while the
///   person types, the four that match, then at most [kExploreSuggestions]
///   titles for the text (`exploreSuggesterProvider`), from two characters.
/// - **A key** ends the request that runs, and the text is asked for 350 ms
///   after the last one. What shows stays until the next answer. A request that
///   fails leaves no suggestion, and says nothing. While the page is covered or
///   out of the tree nothing is asked; a text not answered yet is asked for
///   once it is back.
/// - **Nothing for the text** ([ExploreSearchState.none]) is a metadata
///   service's word alone: its suggestions are the search a submit makes. The
///   add-ons' are a few catalogs' of all that a submit asks.
/// - **A submit** ([submit]) adds the words to the history and shows their
///   grid, an [ExploreSearchGrid], whose pages the grid's own controller asks.
/// - **A suggestion** ([open]) opens its title, whose name goes into the
///   history, as the search a person would make for it again. The lines it was
///   picked from stay as they are, so that who comes back finds them, and focus,
///   where they were.
/// - **In a wide window** the results themselves come as the person types, and no
///   lines ([searchAsTyped]).
///
/// Its state is written to [holder] at every change, and a page back in the
/// tree starts from it.
@riverpod
class ExploreSearchController extends _$ExploreSearchController {
  Timer? _wait;
  CallScope? _asking;
  StreamSubscription<List<BrowseItem>>? _answers;

  /// The history; null until it was read.
  List<String>? _history;

  @override
  ExploreSearchState build(ExploreSearchHolder holder) {
    var building = true;
    ref
      ..listen(searchHistoryProvider, (_, next) {
        // One that can't be read says nothing: the lines stay as they are.
        final history = next.value;
        if (history == null) return;
        _history = history;
        if (!building) _show(state.copyWith(recents: _recentsIn(state)));
      }, fireImmediately: true)
      ..onCancel(_stop)
      ..onResume(() {
        if (holder._state.lines || holder._asTyped) {
          _askSoon(holder._state.text);
        }
      })
      ..onDispose(_stop);
    building = false;
    final kept = holder._state;
    // The history may still be on its way: the recents that showed stay.
    final first = holder._state = kept.copyWith(
      recents: _history == null ? kept.recents : _recentsIn(kept),
      asking: false,
    );
    if (kept.lines || holder._asTyped) _askSoon(kept.text);
    return first;
  }

  /// The field's text is [text] now, typed, cleared or written: the lines are
  /// that text's, and show.
  void setText(String text) {
    if (holder._asTyped) return _typed(text);
    if (text == state.text && state.lines) return;
    _stop();
    holder._opened = false;
    final short = text.trim().length < kSearchSuggestionMinChars;
    if (short) holder._answered = '';
    _show(
      state.copyWith(
        text: text,
        recents: _recentsOf(text),
        suggestions: short ? const [] : null,
        asking: false,
        lines: true,
      ),
    );
    _askSoon(text);
  }

  /// [setText] where the results come as the person types: those that show stay
  /// until the next ones are asked for, and an empty field has none.
  void _typed(String text) {
    if (text == state.text) return;
    _stop();
    final query = text.trim();
    final next = state.copyWith(text: text);
    _show(query.isEmpty ? next.withoutResults() : next);
    _askSoon(text);
  }

  /// Whether the results themselves come as the person types ([on]), with no lines
  /// before them, as in a wide window: [setText] then searches for a text of two
  /// characters or more once the person pauses, and the history gets no word of it.
  /// What was typed, and what was found for it, stay as this changes with the
  /// window's width.
  void searchAsTyped(bool on) {
    if (on == holder._asTyped) return;
    _stop();
    holder
      .._asTyped = on
      .._answered = ''
      .._opened = false;
    final text = state.text.trim();
    final next = state.copyWith(
      recents: _recentsOf(state.text),
      suggestions: const [],
      asking: false,
      lines: on ? state.results == null : state.results?.query != text,
    );
    _show(on && text.isEmpty ? next.withoutResults() : next);
    if (on || state.lines) _askSoon(state.text);
  }

  /// Shows the lines over the grid again, as at a tap in the field.
  void showLines() {
    if (state.lines || holder._asTyped) return;
    _show(state.copyWith(lines: true));
    _askSoon(state.text);
  }

  /// Goes back from the lines to the grid they cover, the field's text its
  /// query again.
  void showResults() {
    final results = state.results;
    if (results == null || !state.lines) return;
    _stop();
    holder._opened = false;
    _show(
      state.copyWith(
        text: results.query,
        recents: _recentsOf(results.query),
        suggestions: _heldFor(results.query),
        asking: false,
        lines: false,
      ),
    );
  }

  /// Searches for [text], trimmed, and says whether there is anything to
  /// search for. The words go into the history, whatever comes back.
  bool submit(String text) {
    final query = text.trim();
    if (query.isEmpty) return false;
    _stop();
    holder._opened = false;
    unawaited(_write((history) => history.add(query)));
    _show(
      state.copyWith(
        text: text,
        recents: _recentsOf(text),
        suggestions: _heldFor(text),
        asking: false,
        results: ExploreSearchGrid(holder.source, query),
        lines: false,
      ),
    );
    return true;
  }

  /// Opens the title of the suggestion [item], which starts with what its line
  /// showed (plan 4A, contract 4), and remembers its name ([remember]).
  void open(BrowseItem item) {
    holder._opened = true;
    remember(item);
    openTitle(item);
  }

  /// Puts the name of [item], a title found, into the history: the search a person
  /// would make for it again.
  void remember(BrowseItem item) =>
      unawaited(_write((history) => history.add(item.title)));

  /// Opens the title of [item], which starts with what its card showed. It was no
  /// search's, so the history hears nothing of it.
  void openTitle(BrowseItem item) {
    final seed = TitleSeed(item);
    ref.read(titleSeedsProvider).put(seed);
    unawaited(ref.read(appNavigatorProvider).openTitle(seed.item.target));
  }

  /// Removes [query] from the history.
  Future<void> removeRecent(String query) =>
      _write((history) => history.remove(query));

  /// Empties the history, Search's too.
  Future<void> clearRecents() => _write((history) => history.clear());

  /// Asks for [text]'s suggestions 350 ms from now, unless they are held or it
  /// is too short.
  void _askSoon(String text) {
    final query = text.trim();
    _wait?.cancel();
    _wait = null;
    if (query.length < kSearchSuggestionMinChars || query == holder._answered) {
      return;
    }
    if (holder._asTyped) {
      if (query == holder._state.results?.query) return;
      _wait = Timer(
        holder.source == ExploreMode.stremio.name
            ? kAddonSearchDelay
            : kSearchSuggestionDelay,
        () => _search(query),
      );
      return;
    }
    _wait = Timer(kSearchSuggestionDelay, () => _ask(query));
  }

  /// Shows the results of [query], whose grid asks for them itself.
  void _search(String query) {
    _wait = null;
    _show(
      state.copyWith(
        results: ExploreSearchGrid(holder.source, query),
        lines: false,
      ),
    );
  }

  void _ask(String query) {
    _wait = null;
    final scope = _asking = CallScope();
    var came = false;
    var failed = false;
    _show(state.copyWith(asking: true));
    _answers = ref
        .read(exploreSuggesterProvider)
        .call(ExploreSearchGrid(holder.source, query), scope)
        .listen(
          (titles) {
            came = true;
            holder._answered = '';
            _show(
              state.copyWith(
                suggestions: titles.take(kExploreSuggestions).toList(),
              ),
            );
          },
          // None shows then, and nothing says why.
          onError: (Object _) => failed = true,
          onDone: () {
            _asking = null;
            _answers = null;
            // A text that failed is asked for again when the lines come back.
            holder._answered = failed ? '' : query;
            _show(
              state.copyWith(
                suggestions: came ? null : const [],
                asking: false,
              ),
            );
          },
        );
  }

  /// The suggestions held, when they are [text]'s, else none: over another
  /// text's words the last one's titles would say nothing. They are let go of
  /// then, so the text they were for is asked again if it comes back.
  List<BrowseItem> _heldFor(String text) {
    if (text.trim() == holder._answered) return state.suggestions;
    holder._answered = '';
    return const [];
  }

  /// Ends the wait and the request that runs, if any.
  void _stop() {
    _wait?.cancel();
    _wait = null;
    unawaited(_answers?.cancel());
    _answers = null;
    _asking?.cancel();
    _asking = null;
  }

  void _show(ExploreSearchState next) {
    final text = next.text.trim();
    state = holder._state = next.copyWith(
      none:
          text.isNotEmpty &&
          !next.asking &&
          next.suggestions.isEmpty &&
          text == holder._answered &&
          holder.source != ExploreMode.stremio.name,
    );
  }

  /// The newest searches for an empty [text], else those that match it. Where the
  /// results come as the person types, they show with no text alone.
  List<String> _recentsOf(String text) => matchingSearchHistory(
    _history ?? const [],
    holder._asTyped ? '' : text,
    limit: holder._asTyped || text.trim().isEmpty
        ? kSearchHistoryEmptyFieldLimit
        : kSearchHistoryTypingLimit,
  );

  /// The recents of [shown] now that the history has changed: its text's, or,
  /// once a suggestion was opened from it, those it shows that are still there.
  List<String> _recentsIn(ExploreSearchState shown) {
    if (!holder._opened) return _recentsOf(shown.text);
    final there = {
      for (final query in _history ?? const <String>[]) query.toLowerCase(),
    };
    return [
      for (final query in shown.recents)
        if (there.contains(query.toLowerCase())) query,
    ];
  }

  /// Runs [write] on the history, and logs its failure by its type alone,
  /// never the words.
  Future<void> _write(Future<void> Function(SearchHistory history) write) {
    final history = ref.read(searchHistoryProvider.notifier);
    return Future<void>.sync(() => write(history)).catchError((Object error) {
      talker.warning(
        "Explore's search: the history was not written (${error.runtimeType})",
      );
    });
  }
}
