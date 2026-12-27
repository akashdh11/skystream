/// What shows under a search's field while a person types (plan 3G, Task
/// 3G-14): the recent searches and the suggestions, for the Search tab's panel
/// and for Explore's search (plan 3S, Task 3S-11).
library;

import 'dart:async' show Completer, unawaited;

import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        FocusEngine,
        FocusEntry,
        FocusGroup,
        FocusGroupKind,
        FocusMemory,
        NfButton,
        NfButtonSize,
        NfButtonStyle,
        NfContext,
        NfIconButton,
        NfIconButtonStyle,
        NfIcons,
        NfMenuRow,
        afterFrameFocus,
        confirmNf,
        nfCaps;
import 'package:skystream/common/widgets/focus_follow.dart' show stopIdOf;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The panel's group: a panel, placed freely, of Clear and the list of the
/// lines, the list first in its order (Ruling 3G-95).
const String searchPanelGroup = 'search-panel';

/// The group of the panel's lines: a list of them, the recents' and then the
/// suggestions', in that order; on a TV the Clear row's line between them
/// (plan 3T, Ruling 3T-9). On a TV the screen enters it on the line nearest a
/// press from the grid or the pills (Ruling 3T-8).
const String searchPanelLinesGroup = 'search-panel.lines';

/// The stop of Clear: the button beside RECENT SEARCHES, and on a TV the row
/// that ends the recents (plan 3T, Ruling 3T-9).
const String _clearStop = 'search-panel.clear';

/// The stop of the field above the lines, where focus goes back to.
const String searchFieldStop = 'search-field';

/// Whether [node] is in the lines ([SearchLines]): one of its rows, its ×s,
/// its fill arrows or its Clear.
bool inSearchPanel(FocusNode? node) {
  final context = node?.context;
  return context != null &&
      context.mounted &&
      context.findAncestorWidgetOfExactType<SearchLines>() != null;
}

/// Told by the lines ([SearchLines]) as their Clear opens the confirm:
/// [closed] completes once the confirm has closed and focus has gone where it
/// goes. The screen keeps the panel open meanwhile, whatever has focus and
/// whatever is tapped (Ruling 3G-66(3)).
final class SearchPanelConfirmNotification extends Notification {
  const SearchPanelConfirmNotification(this.closed);

  /// Completes once the confirm has closed.
  final Future<void> closed;
}

/// Moves focus to the search's field ([searchFieldStop]) on [context]'s route,
/// and says whether it did.
bool focusSearchField(BuildContext context) =>
    FocusEngine.of(context)
        .focusStop(FocusMemory.routeKeyOf(context), searchFieldStop);

/// Asks whether to clear the recent searches, and says what the person chose.
Future<bool> confirmClearRecents(BuildContext context) {
  final l10n = AppLocalizations.of(context)!;
  return confirmNf(
    context,
    title: l10n.searchClearRecentsTitle,
    body: l10n.searchClearRecentsBody,
    confirmLabel: l10n.searchClearRecents,
    danger: true,
  );
}

/// The lines under a search's field: RECENT SEARCHES with Clear and a row for
/// each of [recents], its × beside it, then SUGGESTIONS and a row for each of
/// [suggestions]. Each heading shows only with rows under it. What a pick, a ×
/// and Clear do is its page's to say, and so is what a suggestion looks like.
///
/// It has the same ids on every page that shows it, one page on a route:
/// - the panel, `search-panel`, whose Clear is `search-panel.clear`, and the
///   list of the lines in it, `search-panel.lines`;
/// - a recent `search-panel.recent.<i>`, and its × that with `.remove`;
/// - a suggestion's row is the page's to name, `search-panel.suggestion.<i>`.
///
/// Up at the top gives the field focus, unless [onEdge] says otherwise, Clear
/// asks first, and on a TV Clear is the row that ends the recents: the rules
/// are written at `SearchPanel`, the Search tab's, which these lines were
/// taken from.
class SearchLines extends StatelessWidget {
  const SearchLines({
    super.key,
    required this.recents,
    required this.suggestions,
    required this.onPick,
    required this.onRemove,
    required this.onClear,
    this.clearedTo,
    this.onEdge,
    this.popover = false,
  });

  /// The recent searches, newest first.
  final List<String> recents;

  /// A row for each suggestion, in order.
  final List<Widget> suggestions;

  /// Called with a recent the person picked.
  final ValueChanged<String> onPick;

  /// Removes a recent, at its ×.
  final Future<void> Function(String query) onRemove;

  /// Clears the recents, once the person has confirmed it.
  final Future<void> Function() onClear;

  /// The focus group that takes focus on a TV as the recents are cleared, or
  /// null for the field.
  final String? clearedTo;

  /// What a press at an edge of the lines does: true when it moved focus, else
  /// the groups around are asked (`FocusGroup.onEdge`). Null for the rule
  /// above.
  final bool Function(TraversalDirection direction)? onEdge;

  /// Whether the rows lie in a popover, whose corners theirs then follow.
  final bool popover;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final tokens = context.nf;
    // A heading's text starts where its rows' glyphs do.
    final inset = tokens.device == DeviceClass.phone
        ? tokens.spacing.s16
        : tokens.spacing.s12;
    // On a TV Clear is the row that ends the recents, the line after theirs
    // in the list's order, and the heading has none (Ruling 3T-9).
    final tv = tokens.device == DeviceClass.tv;
    final clearRow = tv && recents.isNotEmpty;
    void clear() => unawaited(_clear(context));
    return TextFieldTapRegion(
      child: FocusGroup(
        id: searchPanelGroup,
        kind: FocusGroupKind.panel,
        entry: FocusEntry.first,
        onEdge:
            onEdge ??
            (direction) =>
                direction == TraversalDirection.up && focusSearchField(context),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (recents.isNotEmpty)
              _Heading(
                label: l10n.recentSearches,
                inset: inset,
                trailing: tv
                    ? null
                    : NfButton(
                        label: l10n.searchClearRecents,
                        onPressed: clear,
                        style: NfButtonStyle.text,
                        size: NfButtonSize.s,
                        stopId: _clearStop,
                      ),
              ),
            // First in the panel's order: Clear has none, so comes after it.
            FocusGroup(
              id: searchPanelLinesGroup,
              kind: FocusGroupKind.list,
              entry: FocusEntry.first,
              order: 0,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (i, query) in recents.indexed)
                    FocusGroup(
                      id: 'search-panel.recent-line.$i',
                      kind: FocusGroupKind.row,
                      entry: FocusEntry.nearest,
                      order: i,
                      child: Row(
                        children: [
                          Expanded(
                            child: NfMenuRow(
                              label: query,
                              icon: NfIcons.history,
                              oneLine: true,
                              popover: popover,
                              onPressed: () => onPick(query),
                              stopId: 'search-panel.recent.$i',
                            ),
                          ),
                          NfIconButton(
                            icon: NfIcons.close,
                            tooltip: l10n.removeFromSearchHistory(query),
                            onPressed: () =>
                                _remove(context, i, recents.length, query),
                            style: NfIconButtonStyle.quiet,
                            size: NfButtonSize.s,
                            stopId: 'search-panel.recent.$i.remove',
                          ),
                        ],
                      ),
                    ),
                  // On a TV, Clear's row ends the recents: the line at index
                  // `recents.length`, in that order (Ruling 3T-9).
                  if (clearRow)
                    FocusGroup(
                      id: 'search-panel.clear-line',
                      kind: FocusGroupKind.row,
                      entry: FocusEntry.nearest,
                      order: recents.length,
                      child: NfMenuRow(
                        label: l10n.clearRecentSearches,
                        icon: NfIcons.trash,
                        oneLine: true,
                        popover: popover,
                        onPressed: clear,
                        stopId: _clearStop,
                      ),
                    ),
                  if (suggestions.isNotEmpty) ...[
                    _Heading(label: l10n.searchSuggestions, inset: inset),
                    for (final (i, row) in suggestions.indexed)
                      FocusGroup(
                        id: 'search-panel.suggestion-line.$i',
                        kind: FocusGroupKind.row,
                        entry: FocusEntry.nearest,
                        // After Clear's row on a TV (Ruling 3T-9).
                        order: recents.length + (tv ? 1 : 0) + i,
                        child: row,
                      ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Removes the recent [query], on the line [index] of [count]. Focus on the
  /// last line's × goes first to the × above it, or to the field when it is
  /// the only line: the line it is on goes, and every other × keeps its
  /// place, the next recent moving up into it.
  void _remove(BuildContext context, int index, int count, String query) {
    final focused = stopIdOf(FocusManager.instance.primaryFocus);
    if (index == count - 1 && focused == 'search-panel.recent.$index.remove') {
      if (index > 0) {
        FocusEngine.of(context).focusStop(
          FocusMemory.routeKeyOf(context),
          'search-panel.recent.${index - 1}.remove',
        );
      } else {
        focusSearchField(context);
      }
    }
    unawaited(onRemove(query));
  }

  /// Asks whether to clear the recents, and clears them if the person
  /// confirms. The screen is told the confirm is open until it has closed,
  /// and focus has gone where it goes.
  ///
  /// Focus in the panel, on Clear, goes to the field before the confirm
  /// opens: the confirm gives focus back to what had it as it opened, and a
  /// TV's route, entered again, to what had it last, so either way to the
  /// field as it closes (Ruling 3G-66(3)), and never to a Clear that a
  /// confirmed clear takes away.
  ///
  /// On a TV focus stays on Clear's row, so the confirm gives it back there,
  /// and Cancel, Esc and Back leave it there (plan 3T, Ruling 3T-9). A
  /// confirmed clear waits until that hand-back is wholly done
  /// ([_handedBack]), then sends focus to [clearedTo], entered by its own
  /// rule, or to the field, and only then clears: the row goes with the
  /// recents, however late the history answers, and focus is never left on
  /// it.
  Future<void> _clear(BuildContext context) async {
    final tv = context.nf.device == DeviceClass.tv;
    final closed = Completer<void>();
    SearchPanelConfirmNotification(closed.future).dispatch(context);
    final manager = FocusManager.instance;
    if (!tv && inSearchPanel(manager.primaryFocus)) {
      focusSearchField(context);
      manager.applyFocusChangesIfNeeded();
    }
    try {
      if (!await confirmClearRecents(context)) return;
      if (tv) {
        await _handedBack();
        if (context.mounted) {
          final group = clearedTo;
          if (group == null) {
            focusSearchField(context);
          } else {
            FocusEngine.of(context).requestEntry(group);
          }
          manager.applyFocusChangesIfNeeded();
        }
      }
      unawaited(onClear());
    } finally {
      closed.complete();
    }
  }

  /// Completes once a closed confirm has wholly handed focus back on a TV,
  /// with a frame to spare. The overlay hands focus to its opener once the
  /// frame it closed in is done, and the route, current again, lands its
  /// first focus on the stop focused last on it once the next frame is done
  /// (`InitialFocus`). Each frame is asked for.
  ///
  /// It counts frames, as there is nothing to wait on and nothing to steer:
  /// - Both hand-backs land on Clear's row, where Flutter's own hand-off to
  ///   the page below put focus as the confirm popped. Neither moves focus,
  ///   and the kit tells of neither.
  /// - The route reads the stop focused last on it as it is entered, in a
  ///   microtask once the frame the confirm closed in is done. To steer that
  ///   entry to the pills, as a return's is steered (`_landOn` in the
  ///   screen), a move would have to come after the overlay's hand-back and
  ///   before that read, both microtasks of the same frame: only their order
  ///   would keep it there.
  ///
  /// The route's first focus lands among the callbacks of the second frame,
  /// where a wait of two frames would end too, and comes first by a
  /// microtask alone. So it waits for a third frame, to spare.
  static Future<void> _handedBack() {
    final done = Completer<void>();
    void after(int frames) => afterFrameFocus(
      frames == 1 ? done.complete : () => after(frames - 1),
      requestFrame: true,
    );
    after(3);
    return done.future;
  }
}

/// A heading of the panel: [label] in capitals, caption at 600 in text-2, one
/// line, heard as a heading in its own case, with [trailing] at its end.
class _Heading extends StatelessWidget {
  const _Heading({required this.label, required this.inset, this.trailing});

  final String label;

  /// Where the text starts: where the rows' glyphs do.
  final double inset;

  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final trailing = this.trailing;
    return Padding(
      padding: EdgeInsetsDirectional.only(
        start: inset,
        top: tokens.spacing.s8,
        bottom: tokens.spacing.s4,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: tokens.sizes.buttonS),
        child: Row(
          children: [
            Expanded(
              child: Semantics(
                container: true,
                header: true,
                headingLevel: 2,
                child: Text(
                  nfCaps(label, locale: Localizations.maybeLocaleOf(context)),
                  semanticsLabel: label,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: tokens.typography.caption.copyWith(
                    fontWeight: FontWeight.w600,
                    color: tokens.colors.text2,
                  ),
                ),
              ),
            ),
            ?trailing,
          ],
        ),
      ),
    );
  }
}
