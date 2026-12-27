/// Search's panel (plan 3G, Task 3G-14; Ruling 3G-18, with Ruling 3G-66): the
/// recent searches and the suggestions under the field, and the flyout that
/// holds it over the results on a tablet and a desktop.
library;

import 'dart:async' show unawaited;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show
        NfButtonSize,
        NfContext,
        NfIconButton,
        NfIconButtonStyle,
        NfIcons,
        NfMenuRow,
        NfMotion;
import 'package:skystream/common/search/search_lines.dart';
import 'package:skystream/features/search/application/search_screen_controller.dart';
import 'package:skystream/features/search/presentation/search_bar.dart'
    show searchPillsGroup;
import 'package:skystream/l10n/generated/app_localizations.dart';

export 'package:skystream/common/search/search_lines.dart'
    show
        SearchPanelConfirmNotification,
        inSearchPanel,
        searchPanelGroup,
        searchPanelLinesGroup;

/// What the flyout is the size of as it begins to open: 96 %, the kit's
/// popover's.
const double _enterScale = 0.96;

/// Search's panel (plan 3G, Ruling 3G-18): RECENT SEARCHES with Clear, then
/// SUGGESTIONS, under the field. On a TV, in U3's results column, Clear is
/// the row that ends the recents (plan 3T, Ruling 3T-9).
///
/// ## What it holds
///
/// The view state's `panel`, through `select`, so a change elsewhere builds
/// it not again:
///
/// - **RECENT SEARCHES**, in capitals, with Clear (`search-panel.clear`) at
///   its end: ten recents with the field empty, and the four that match while
///   the person types. Each is a row (`search-panel.recent.<i>`) that picks
///   it, beside a × (`search-panel.recent.<i>.remove`) heard as "Remove <q>
///   from search history", which removes it.
/// - **On a TV** the heading has no Clear (plan 3T, Ruling 3T-9). The recents
///   end with a line of its own, "Clear recent searches"
///   (`clearRecentSearches`), its stop `search-panel.clear`: the line at
///   index `recents.length` in the lines' list, the row group
///   `search-panel.clear-line` with `order: recents.length`, the
///   suggestions' lines after it. With no recents there is none.
/// - **SUGGESTIONS**: TMDB's titles for the text from 2 characters, at most
///   10, none a shown recent's repeat, and none without a key. Each is a row
///   (`search-panel.suggestion.<i>`), a magnifier and the title, that picks
///   it, beside a fill arrow (`search-panel.suggestion.<i>.fill`), the
///   catalogue's [NfIcons.fill] pointing up and to the start in either
///   direction, heard as "Put <title> in the search field".
///
/// Each heading shows only with rows under it (Ruling 3G-66(1)). `NfMenuRow`
/// has no trailing slot, so each line pairs the row with an `NfIconButton`,
/// each its own stop (Ruling 3G-66(6)).
///
/// ## What it does
///
/// - **A pick** goes through [onPick], the screen's: it writes [field] and the
///   kept query, forgets the route's focus memory, then tells the
///   controller's `pick`, whose history add is the controller's.
/// - **A fill** writes the title into [field], the caret at its end, and
///   tells `setText`: it searches nothing and writes no history. Focus that
///   was in the panel goes to the field, to go on typing.
/// - **A ×** removes the recent (`removeRecent`). Focus on the last line's ×
///   moves to the line above's first, or to the field, so the kit's recovery
///   never picks a stop for it.
/// - **Clear** asks "Clear recent searches?" (`confirmNf`, destructive, so
///   Cancel has focus); confirmed, it empties the one store Search and
///   Explore's search share (`clearRecents`); Cancel, Esc and Back keep it.
///   It tells the screen the confirm is open
///   ([SearchPanelConfirmNotification]), which keeps the panel open under it,
///   and focus that was in the field or the panel goes back to the field as
///   it closes (Ruling 3G-66(3)). On a TV the confirm hands focus back to the
///   row: Cancel leaves it there, and a confirmed clear then sends it to the
///   pills before the recents go, never leaving it on a row that goes
///   (Ruling 3T-9).
///
/// ## Focus and taps
///
/// A panel, `FocusGroup('search-panel')`, placed freely, holds Clear and a
/// list of the lines, `FocusGroup('search-panel.lines')`: the recents' and
/// then the suggestions', each a row group entered on the stop nearest the
/// press (Ruling 3G-95). The list is first in the panel's order, so Down from
/// the field enters it on its first line, the first recent's, else the first
/// suggestion's, and never on Clear. Up and Down go from line to line in
/// their order. Up from the first line leaves the list for what lies above it
/// in the panel, Clear, and Up at the panel's top edge, from Clear or from a
/// first line with nothing above it, gives the field focus. At its other
/// edges a press goes no further than the groups around it take it. On a TV
/// the screen gives its edges the results column's rule instead ([onEdge],
/// plan 3T, Ruling 3T-8), and Clear's row is a line of the list, so Up and
/// Down go recents, Clear, then suggestions (Ruling 3T-9).
///
/// The lines go by their order and not by where they lie, so Up from a
/// line's trailing button reaches the line above's, and never jumps to Clear,
/// which lines up with the buttons at the panel's end.
///
/// It is in the field's `TextFieldTapRegion` group, so a tap on a row leaves
/// the field focused until the row hears it (Ruling 3G-66(3)).
///
/// In the screen's flyout ([SearchPanelFlyout]) its rows are a popover's,
/// their corners concentric with its own.
///
/// The lines themselves, their focus and Clear are [SearchLines], which
/// Explore's search shows too (plan 3S, Task 3S-11).
class SearchPanel extends ConsumerWidget {
  /// The panel over the screen's [field], whose picks go through [onPick],
  /// and whose edges are [onEdge]'s when given.
  const SearchPanel({
    super.key,
    required this.field,
    required this.onPick,
    this.onEdge,
  });

  /// The field's controller: the screen's, which a fill writes the title
  /// into.
  final TextEditingController field;

  /// Called with a recent or a suggestion the person picked: the screen
  /// writes the field and the kept query, forgets the route's focus memory,
  /// then picks it.
  final ValueChanged<String> onPick;

  /// What a press at an edge of the panel does, given the press's side of
  /// the screen: true when it moved focus, else the groups around are asked
  /// (`FocusGroup.onEdge`). On a TV the screen gives the results column's
  /// (plan 3T, Ruling 3T-8), so one rule decides for the panel and the
  /// results in the column's place: Up at its top edge goes to the pills,
  /// start to the grid's key at the press's height. Null keeps 3G's: Up at
  /// its top edge gives the field focus.
  final bool Function(TraversalDirection direction)? onEdge;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final panel = ref.watch(
      searchScreenControllerProvider.select((state) => state.panel),
    );
    final l10n = AppLocalizations.of(context)!;
    final popover =
        context.findAncestorWidgetOfExactType<SearchPanelFlyout>() != null;
    return SearchLines(
      recents: panel.recents,
      onPick: onPick,
      onRemove: (query) =>
          ref.read(searchScreenControllerProvider.notifier).removeRecent(query),
      onClear: () =>
          ref.read(searchScreenControllerProvider.notifier).clearRecents(),
      clearedTo: searchPillsGroup,
      onEdge: onEdge,
      popover: popover,
      suggestions: [
        for (final (i, title) in panel.suggestions.indexed)
          Row(
            children: [
              Expanded(
                child: NfMenuRow(
                  label: title,
                  icon: NfIcons.search,
                  oneLine: true,
                  popover: popover,
                  onPressed: () => onPick(title),
                  stopId: 'search-panel.suggestion.$i',
                ),
              ),
              NfIconButton(
                icon: NfIcons.fill,
                tooltip: l10n.searchFillSuggestion(title),
                onPressed: () => _fill(context, ref, title),
                style: NfIconButtonStyle.quiet,
                size: NfButtonSize.s,
                stopId: 'search-panel.suggestion.$i.fill',
              ),
            ],
          ),
      ],
    );
  }

  /// Writes [title] into the field, the caret at its end, and tells the
  /// controller, as typing would: nothing is searched or kept. Focus that was
  /// in the panel goes to the field.
  void _fill(BuildContext context, WidgetRef ref, String title) {
    field.value = TextEditingValue(
      text: title,
      selection: TextSelection.collapsed(offset: title.length),
    );
    ref.read(searchScreenControllerProvider.notifier).setText(title);
    if (inSearchPanel(FocusManager.instance.primaryFocus)) {
      focusSearchField(context);
    }
  }
}

/// The panel's flyout (Rulings 3G-18 and 3G-66): the kit's popover's surface,
/// `#101010`, rounded 16, a hairline and the popover's shadow, its content
/// inside a padding concentric with a popover row's corner, scrolling there
/// when taller than [maxHeight].
///
/// It opens over the kit's standard motion, fading in and growing from 96 %
/// about its top start corner, under the field; under Reduce Motion it is
/// there at once (Ruling 3G-66(5)). The widgets that fade and grow are there
/// either way, held at full size, so the tree keeps its shape. Its
/// controller, done, asks for no frame.
class SearchPanelFlyout extends StatefulWidget {
  /// The flyout round [child], at most [maxHeight] high.
  const SearchPanelFlyout({
    super.key,
    required this.maxHeight,
    required this.child,
  });

  /// The most it is high, its padding and hairline in.
  final double maxHeight;

  /// What it holds: the panel.
  final Widget child;

  @override
  State<SearchPanelFlyout> createState() => _SearchPanelFlyoutState();
}

class _SearchPanelFlyoutState extends State<SearchPanelFlyout>
    with SingleTickerProviderStateMixin {
  AnimationController? _entrance;
  Animation<double>? _shown;
  Animation<double>? _scale;
  var _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (NfMotion.reduced(context)) return;
    final motion = context.nf.motion;
    final entrance = _entrance = AnimationController(
      vsync: this,
      duration: motion.standard,
    );
    final shown = _shown = CurvedAnimation(
      parent: entrance,
      curve: motion.standardCurve,
    );
    _scale = Tween<double>(begin: _enterScale, end: 1).animate(shown);
    unawaited(entrance.forward());
  }

  @override
  void dispose() {
    _entrance?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final ltr = Directionality.of(context) == TextDirection.ltr;
    final radius = BorderRadius.all(Radius.circular(tokens.radii.popover));
    final inset = tokens.radii.popover - tokens.radii.popoverRow;
    final hairline = tokens.sizes.hairline;
    return FadeTransition(
      opacity: _shown ?? kAlwaysCompleteAnimation,
      child: ScaleTransition(
        scale: _scale ?? kAlwaysCompleteAnimation,
        alignment: ltr ? Alignment.topLeft : Alignment.topRight,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: widget.maxHeight),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: tokens.colors.sheet,
              borderRadius: radius,
              border: Border.all(
                color: tokens.colors.hairline,
                width: hairline,
              ),
              boxShadow: tokens.elevation.popover,
            ),
            // The padding is outside the scroll view, and the clip reaches
            // into it to the hairline: a row's focus shows whole, and nothing
            // scrolls over the hairline.
            child: Padding(
              padding: EdgeInsets.all(inset),
              child: ClipRect(
                clipper: _Reach(EdgeInsets.all(inset - hairline)),
                // The flyout lies over the page and isn't its list: how far it
                // is scrolled is nothing to the shell, whose pill and wordmark
                // follow the page (`ChromeScrollState`).
                child: NotificationListener<ScrollNotification>(
                  onNotification: (_) => true,
                  child: NotificationListener<ScrollMetricsNotification>(
                    onNotification: (_) => true,
                    child: SingleChildScrollView(
                      primary: false,
                      clipBehavior: Clip.none,
                      child: widget.child,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The box of a scroll view and [reach] more on each side.
class _Reach extends CustomClipper<Rect> {
  const _Reach(this.reach);

  final EdgeInsets reach;

  @override
  Rect getClip(Size size) => reach.inflateRect(Offset.zero & size);

  @override
  bool shouldReclip(_Reach oldClipper) => oldClipper.reach != reach;
}
