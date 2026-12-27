/// Search's bar (plan 3I, decisions 2 to 5; plan 3G, Rulings 3G-9, 3G-14 and
/// 3G-61): the field and its ×, the pill of what is searched for, and the
/// provider pill. On a TV it is U3's band (plan 3T, Ruling 3T-7).
library;

import 'dart:async' show unawaited;
import 'dart:math' as math;

import 'package:flutter/services.dart' show TextInputAction;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        FocusEngine,
        FocusGroup,
        FocusGroupKind,
        FocusMemory,
        FormFactor,
        NfContext,
        NfIcons,
        NfMenuAction,
        NfPickerPill,
        NfTextField,
        showNfMenu;
import 'package:skystream/common/search/search_choice.dart';
import 'package:skystream/common/search/search_u3.dart';
import 'package:skystream/features/search/application/search_screen_controller.dart';
import 'package:skystream/features/search/application/search_view_state.dart';
import 'package:skystream/features/search/presentation/search_bar_layout.dart';
import 'package:skystream/features/search/presentation/search_picker.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The bar's group, `search-bar`: one row of stops (Ruling 3G-14). A TV's
/// order enters it from the results (plan 3G, Task 3G-15b; Ruling 3G-68(4)).
const String searchBarGroup = 'search-bar';

/// The pills' group on a TV, `search-pills`: a row of its own in the bar's
/// (plan 3T, Ruling 3T-7), which the results column's Up enters.
const String searchPillsGroup = 'search-pills';

/// The field's stop. Its × is the kit's `search-field.clear`.
const String _fieldStop = 'search-field';

/// The field's ×: the kit's stop `<stopId>.clear` (`NfTextField.clearLabel`).
const String _clearStop = '$_fieldStop.clear';

/// The stop of the pill that says what is searched for.
const String _kindStop = 'search-scope';

/// The provider pill's stop.
const String _providerStop = 'search-provider';

/// What the bar draws of the view state (Ruling 3G-61): the choice; the chosen
/// provider's name ([searchOnlyNameOf]); whether the first pill is there
/// ([hasSearchKinds]); and whether the provider pill is ([hasSearchProviders]).
///
/// A record, equal by its fields, so the bar is built again only when one of
/// them changes, and never by a keystroke, which makes a new state.
typedef _Drawn = ({
  SearchChoice choice,
  String? only,
  bool kinds,
  bool providers,
});

_Drawn _drawnOf(SearchViewState state) => (
  choice: state.choice,
  only: searchOnlyNameOf(state),
  kinds: hasSearchKinds(state),
  providers: hasSearchProviders(state),
);

/// The name of the one provider chosen, or null for all: as it is listed now,
/// and while it isn't, as when its plugin loads, the name it was chosen by. The
/// screen reads it too, as it does [hasSearchKinds].
String? searchOnlyNameOf(SearchViewState state) {
  final only = state.choice.only;
  if (only == null) return null;
  for (final entry in state.providers) {
    if (entry.id == only.id) return entry.name;
  }
  return only.name;
}

/// Whether the bar has the pill of what is searched for: while films and live
/// channels both have providers. The screen reads it too, as a pill that comes
/// in changes the field's width, which the flyout is measured from.
bool hasSearchKinds(SearchViewState state) => state.offersLive;

/// Whether the bar has the provider pill: unless there is nothing to search.
/// It has its place before the providers are known, so nothing moves as they
/// come.
bool hasSearchProviders(SearchViewState state) => switch (state.phase) {
  SearchPhase.noExtensions ||
  SearchPhase.allOff ||
  SearchPhase.safeStart => false,
  _ => true,
};

/// Search's bar: a row, `FocusGroup('search-bar')`, of the field
/// (`search-field`) with its ×, the pill of what is searched for
/// (`search-scope`) and the provider pill (`search-provider`).
///
/// ## The field is the screen's
///
/// The screen keeps the field's controller, [field], and its node, [focus]
/// (Ruling 3G-9, M6), and the bar types into them. Each change the person
/// makes, a keystroke or the × emptying the field, is told to the
/// controller through `setText`, from the field's `onChanged` alone: never
/// from a listener on [field], since a fill, a pick and a restore write the
/// field and then tell the controller themselves, and a listener would tell
/// it a second time. Nothing the controller does is written back into the
/// field.
///
/// It is the kit's search pill, the magnifier in it at its start. The
/// keyboard's search key, Enter, and OK on a TV's entry call [onSubmit] with
/// its text: the screen's, which keeps the query and runs it.
///
/// ## The panel's hold on the field (Task 3G-14)
///
/// The field, its × in it, is in a `TextFieldTapRegion`, the group the
/// screen's panel is in too (Ruling 3G-66(3)): a tap on a row of the panel is
/// no tap outside the field, which keeps its focus until the row hears it. A
/// tap outside the group is told to [onTapOutside], and one inside it to
/// [onTapInside]. The field's box is the target of [anchor], by which the
/// screen finds the box it measures to place the panel's flyout (its
/// `_fieldBox`, read by `_flyoutOf`; Ruling 3G-100). While the flyout shows
/// ([flyoutOpen]), the pills take no focus: on two lines it lies over theirs
/// (Ruling 3G-79).
///
/// ## The ×
///
/// The kit's (`NfTextField.clearLabel`, "Clear search"), the stop
/// `search-field.clear`: it shows while the field holds text, empties it, tells
/// `setText('')`, and puts the person into the field, which opens the panel over
/// the results off a TV. `setText` touches the panel's text alone, never the
/// query, so the results stay as they were.
///
/// ## What is searched for
///
/// The first pill reads Movies & Shows or Live TV, each with its glyph, and its
/// menu (`showNfMenu`) offers the two, the current one checked, anchored on the
/// pill's box, so a popover sits under the pill whatever has focus. It is there
/// only while there are providers of both sorts ([hasSearchKinds]). While one
/// provider is chosen it is off, dimmed and no stop: that provider is asked
/// whatever it says. It keeps what it says, which holds again once the provider
/// goes.
///
/// ## Which provider
///
/// The second pill reads All providers, or "Only Nimbus", and opens the list of
/// providers at once (`showSearchProviderPicker`), read as it opens. A pick of
/// a provider asks it alone; All providers, the list's first row, asks all
/// again.
///
/// Either pick goes to the controller (`chooseLive`, `chooseProvider`): before
/// a query it is the next query's; after one, it narrows or widens the running
/// query. Esc, Back and a tap outside change nothing. A pick takes no pill away
/// and brings none, so focus is where the menu or the list gave it back, on the
/// pill it was opened from.
///
/// Each pill is heard as "Search in:" and what it reads, whole where the pill
/// cuts it. It has a glyph before its words, but on an upright phone, where the
/// two pills need the room to stay whole.
///
/// ## Layout
///
/// `SearchBarLayout`'s: one line, or two on an upright phone and wherever the
/// field would be too narrow. On a TV the bar is the band of U3 (Ruling 3T-7),
/// a plain row in `search-bar`: the field at the keyboard column's width,
/// `kU3ColumnWidth`; the columns' gap, `kU3ColumnGap`; and the pills, tall
/// (`NfPickerPill.tall`), `NfSpacing.tvControlGap` apart, in
/// `FocusGroup(id: searchPillsGroup, kind: row)`, which the results column's Up
/// enters. The pills' own row would hand its start edge to the edge rule, which
/// takes the press past the bar to the rail, so that edge goes back along the
/// bar: to the × while it shows, else to the field.
///
/// ## What it watches
///
/// One value of the view state, through `select` ([_drawnOf]). A keystroke
/// builds the bar not again.
class SearchQueryBar extends ConsumerStatefulWidget {
  /// The bar over the screen's [field] and [focus], which hands a submit to
  /// [onSubmit], the field marked for the panel's flyout by [anchor], its
  /// pills out of focus while [flyoutOpen], and its taps told to
  /// [onTapOutside] and [onTapInside].
  const SearchQueryBar({
    super.key,
    required this.field,
    required this.focus,
    required this.onSubmit,
    this.anchor,
    this.flyoutOpen = false,
    this.onTapOutside,
    this.onTapInside,
  });

  /// The field's controller: the screen's, which writes a fill, a pick and
  /// a restore into it.
  final TextEditingController field;

  /// The field's node: the screen's, which the panel under the field follows.
  final FocusNode focus;

  /// Called with the field's text at a submit: the screen keeps the query and
  /// runs it.
  final ValueChanged<String> onSubmit;

  /// The link whose target is the field's box: the screen's, by which it
  /// finds the box it measures to place the panel's flyout (its `_fieldBox`;
  /// Ruling 3G-100), or null for none.
  final LayerLink? anchor;

  /// Whether the panel's flyout shows, placed under the field's box: the
  /// pills then take no focus, since on two lines it lies over them (Ruling
  /// 3G-79).
  final bool flyoutOpen;

  /// Called as a tap lands outside the field and outside the panel, which
  /// share the field's `TextFieldTapRegion` group (Ruling 3G-66(3)): the
  /// screen closes the panel. Null for nothing.
  final VoidCallback? onTapOutside;

  /// Called as a tap lands on the field or on the panel: the screen opens the
  /// panel again while the field has focus. Null for nothing.
  final VoidCallback? onTapInside;

  @override
  ConsumerState<SearchQueryBar> createState() => _SearchQueryBarState();
}

class _SearchQueryBarState extends ConsumerState<SearchQueryBar> {
  SearchScreenController get _controller =>
      ref.read(searchScreenControllerProvider.notifier);

  /// Opens the menu of what is searched for under [pill], the pill's own
  /// context, Live TV current while [live].
  Future<void> _chooseKind(BuildContext pill, {required bool live}) async {
    final l10n = AppLocalizations.of(context)!;
    final picked = await showNfMenu<bool>(
      pill,
      anchor: _boxOf(pill),
      actions: [
        for (final value in const [false, true])
          NfMenuAction(
            label: _kindLabel(l10n, live: value),
            icon: _kindIcon(live: value),
            value: value,
            current: value == live,
          ),
      ],
    );
    if (picked != null && mounted) _controller.chooseLive(live: picked);
  }

  /// Opens the list of providers over the entries the controller has now.
  Future<void> _chooseProvider() async {
    final state = ref.read(searchScreenControllerProvider);
    final picked = await showSearchProviderPicker(
      context,
      providers: state.providers,
      current: state.choice.only?.id,
    );
    if (picked != null && mounted) _controller.chooseProvider(picked.provider);
  }

  /// The pills' start edge on a TV, [direction] the press's side of the
  /// screen in a bar of [text]'s direction: back along the bar, to the
  /// field's × while it shows, else to the field, as the bar's row orders its
  /// stops (Ruling 3T-8). Any other edge is the groups' around.
  bool _pillsEdge(TraversalDirection direction, TextDirection text) {
    final start = text == TextDirection.ltr
        ? TraversalDirection.left
        : TraversalDirection.right;
    if (direction != start) return false;
    final engine = FocusEngine.of(context);
    final route = FocusMemory.routeKeyOf(context);
    return engine.focusStop(route, _clearStop) ||
        engine.focusStop(route, _fieldStop);
  }

  /// The field: the kit's search pill, in the panel's tap region, and the
  /// target of the screen's anchor.
  Widget _fieldOf(AppLocalizations l10n) {
    // The field, its × in it, is in the group of the panel's own region, so
    // a tap on a row of the panel is no tap outside the field (Ruling
    // 3G-66(3)). The screen measures its box, the target's, to place the
    // flyout (Ruling 3G-100).
    final onTapOutside = widget.onTapOutside;
    final onTapInside = widget.onTapInside;
    final field = TextFieldTapRegion(
      onTapOutside: onTapOutside == null ? null : (_) => onTapOutside(),
      onTapInside: onTapInside == null ? null : (_) => onTapInside(),
      child: NfTextField(
        controller: widget.field,
        focusNode: widget.focus,
        search: true,
        leading: NfIcons.search,
        hint: l10n.searchHint,
        clearLabel: l10n.searchClearQuery,
        textInputAction: TextInputAction.search,
        onChanged: _controller.setText,
        onSubmitted: widget.onSubmit,
        stopId: _fieldStop,
        order: 0,
      ),
    );
    final anchor = widget.anchor;
    return anchor == null
        ? field
        : CompositedTransformTarget(link: anchor, child: field);
  }

  /// A pill that reads [label] behind [icon], heard as what is searched in, and
  /// does [onPressed] with its own context; off where that is null. While the
  /// panel's flyout shows it takes no focus, the same widgets either way. Its
  /// [order] is the bar's: the first pill can come in after the second.
  Widget _pill(
    AppLocalizations l10n, {
    required String stopId,
    required int order,
    required String label,
    required IconData? icon,
    required bool tv,
    required void Function(BuildContext pill)? onPressed,
  }) => ExcludeFocus(
    // By its stop, so a pill that comes in before it takes not its place.
    key: ValueKey<String>(stopId),
    excluding: widget.flyoutOpen,
    child: Builder(
      builder: (pill) => NfPickerPill(
        label: label,
        semanticLabel: l10n.searchIn(label),
        icon: icon,
        onPressed: onPressed == null ? null : () => onPressed(pill),
        stopId: stopId,
        order: order,
        tall: tv,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final drawn = ref.watch(searchScreenControllerProvider.select(_drawnOf));
    final l10n = AppLocalizations.of(context)!;
    final formFactor = FormFactor.of(context);
    final tv = formFactor.isTv;
    final live = drawn.choice.live;
    final only = drawn.only;
    // Two lines whatever the width, and no glyph before a pill's words, which
    // need the room on the usual phone.
    final upright =
        formFactor.device == DeviceClass.phone &&
        formFactor.orientation == Orientation.portrait;

    final field = _fieldOf(l10n);
    final kind = drawn.kinds
        ? _pill(
            l10n,
            stopId: _kindStop,
            order: 1,
            label: _kindLabel(l10n, live: live),
            icon: upright ? null : _kindIcon(live: live),
            tv: tv,
            onPressed: only == null
                ? (pill) => unawaited(_chooseKind(pill, live: live))
                : null,
          )
        : null;
    final provider = drawn.providers
        ? _pill(
            l10n,
            stopId: _providerStop,
            order: 2,
            label: only == null
                ? l10n.searchScopeAll
                : l10n.searchOnlyProvider(only),
            icon: upright
                ? null
                : only == null
                ? NfIcons.globe
                : NfIcons.puzzle,
            tv: tv,
            onPressed: (_) => unawaited(_chooseProvider()),
          )
        : null;

    final Widget parts;
    if (tv) {
      final text = Directionality.of(context);
      parts = Row(
        children: [
          SizedBox(width: kU3ColumnWidth, child: field),
          SizedBox(width: kU3ColumnGap),
          Flexible(
            child: FocusGroup(
              id: searchPillsGroup,
              kind: FocusGroupKind.row,
              order: 1,
              onEdge: (direction) => _pillsEdge(direction, text),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: context.nf.spacing.tvControlGap,
                children: [
                  for (final pill in [?kind, ?provider])
                    Flexible(key: pill.key, child: pill),
                ],
              ),
            ),
          ),
        ],
      );
    } else {
      parts = SearchBarLayout(
        ownLine: upright,
        gap: context.nf.spacing.s8,
        // As the kit measures a pill before it is laid out (Ruling 3G-123).
        kindAtWidest: math.max(
          _kindWidth(context, l10n, live: false),
          _kindWidth(context, l10n, live: true),
        ),
        providerAtAll: NfPickerPill.widthOf(
          context,
          l10n.searchScopeAll,
          icon: NfIcons.globe,
        ),
        field: field,
        kind: kind,
        provider: provider,
      );
    }
    return FocusGroup(
      id: searchBarGroup,
      kind: FocusGroupKind.row,
      child: parts,
    );
  }
}

String _kindLabel(AppLocalizations l10n, {required bool live}) =>
    live ? l10n.liveStreams : l10n.searchMoviesAndShows;

IconData _kindIcon({required bool live}) => live ? NfIcons.live : NfIcons.film;

/// How wide the first pill is in [context] while it reads Live TV ([live]) or
/// Movies & Shows.
double _kindWidth(
  BuildContext context,
  AppLocalizations l10n, {
  required bool live,
}) => NfPickerPill.widthOf(
  context,
  _kindLabel(l10n, live: live),
  icon: _kindIcon(live: live),
);

/// The box [context] is drawn in, in the window's coordinates, or null while
/// it has none: a popover's anchor.
Rect? _boxOf(BuildContext context) {
  final box = context.findRenderObject();
  if (box is! RenderBox || !box.attached || !box.hasSize) return null;
  return box.localToGlobal(Offset.zero) & box.size;
}
