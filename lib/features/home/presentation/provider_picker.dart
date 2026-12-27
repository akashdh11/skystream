/// The provider pill's picker (plan 3E, Ruling 3E-12; plan 3I, decisions 15
/// and 16): the providers Home can show, None and Manage extensions, of which
/// a person picks one.
library;

import 'dart:async' show unawaited;
import 'dart:math' as math;
import 'dart:ui' show clampDouble;

import 'package:flutter/services.dart' show KeyUpEvent, LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show
        FocusEngine,
        FocusGroup,
        FocusGroupKind,
        FocusMemory,
        FormFactor,
        NfChip,
        NfContext,
        NfIcons,
        NfMenuRow,
        NfTextField,
        OverlayIntent,
        afterFrameFocus,
        kNoListCount,
        showNfAdaptive;
import 'package:skystream/common/extensions/provider_kinds.dart';
import 'package:skystream/common/extensions/searchable_providers.dart'
    show SearchableState;
import 'package:skystream/common/home/home_choice.dart';
import 'package:skystream/common/home/home_providers.dart';
import 'package:skystream/common/l10n/provider_caption.dart';
import 'package:skystream/common/widgets/no_provider_matches.dart';
import 'package:skystream/features/home/application/home_picker_kind.dart';
import 'package:skystream/features/home/application/home_view_state.dart'
    show PickedManage, PickedNothing, PickedProvider, ProviderPick;
import 'package:skystream/features/home/presentation/provider_picker_kinds.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The search field's stop.
const String _searchStop = 'home-picker-search';

/// The list's group: its rows' stops are `home-picker.<part>`.
const String _listGroup = 'home-picker';

/// None's row's stop.
const String _noneStop = 'home-picker.none';

/// Manage extensions' group, and its row's stop.
const String _footerGroup = 'home-picker-footer';
const String _manageStop = 'home-picker.manage';

/// The rows the list keeps in view beside the chips and Manage extensions:
/// with room for fewer, both scroll with it.
const int _leastRows = 2;

/// Opens the provider pill's picker over Home (Ruling 3E-12; R3-19 to R3-22,
/// HOME-09 to HOME-12, HOME-18, HOME-19) and completes with what the person
/// picked, or with null when they dismissed it. [choice] is Home's choice as
/// it stands: its row is the current one. Home's screen opens it, as its
/// `ProviderPickerOpener` (Ruling 3E-14).
///
/// ## Where
///
/// `showNfAdaptive` with `OverlayIntent.picker`, titled "Choose provider" and
/// subtitled "Home shows one provider at a time": a sheet on a phone, the 560
/// dialog on a tablet and a desktop, and the 360 side panel on a TV, whose
/// search field asks the system keyboard's entry for its text. It brings its
/// own lazy list (`scrollable: false`).
///
/// ## What it shows
///
/// A search field, which narrows the providers to those whose name holds what
/// is typed, case and spaces aside (HOME-09); the chips by kind; one list of
/// rows; and Manage extensions under it.
///
/// **The chips** ([ProviderKindChips]) are All and the kinds the listed
/// providers have, while there are two kinds or more. A kind's chip leaves the
/// providers that have it, whether they are ready or not, and the field
/// narrows those. The kind is remembered ([HomePickerKind]); one with no chip
/// reads as All, and is back with its providers.
///
/// **The list's rows** sit each in a slot of one fixed extent (M7):
/// - **None**, captioned "Show nothing on Home" (HOME-11), first, under All
///   alone;
/// - **the providers**, by name, case aside, each named, and captioned so
///   that two of one name stay apart (R3-21): by its system, and its plugin's
///   name where that is another, else a SkyStream one's repository's
///   ([providerCaption]); an entry that is not ready says why instead,
///   "Loading…" while it loads and "It couldn't load" once it failed;
/// - with none of these, "No provider matches" ([NoProviderMatches]).
///
/// **Manage extensions** stands fixed under the list, behind a hairline.
/// Where the chips and it would leave the list fewer than two rows, as on a
/// phone on its side, or over a keyboard at a large text scale, they scroll
/// with the rows instead, before the first and after the last. Both shapes
/// are one scroll view, and what moves between them keeps its element, so
/// focus stays as the room changes, and so do the rows.
///
/// Every row has two lines, and every slot their height, as the kit reads it
/// (`NfMenuRow.heightOf`, Ruling 3E-40): `NfSizes.listRow2`, or at a large
/// text scale what the two lines take with the row's padding, whichever
/// is more, so a row's place is its index times it and a row is never cut.
/// Manage extensions, which stands outside the list, has the lines it needs.
/// Every row's name keeps to one line, cut with an ellipsis and heard whole
/// (`NfMenuRow.oneLine`): a long name that wrapped at a large text scale
/// would be clipped by its slot (Ruling 3E-39(a)).
///
/// The surface is as high as every row the view gives, so it keeps its height
/// as a kind or a typed name leaves fewer.
///
/// It watches the Home-providers view while it is open (M7): an entry that
/// turns ready becomes a row that can be chosen, where it stands, and one that
/// goes leaves the list. A widget may watch the view; nothing here reads the
/// feed. What somebody looks at stays where it is meanwhile: rows that come or
/// go above move neither the focused row nor, where focus doesn't show, the
/// rows in view, but at the list's top, where they push the others down. When a
/// remembered kind's first provider comes in, or its last one goes, the rows
/// are others: a focused row that is still among them stays, and else the list
/// starts as it opens, focus with it if it was on a row.
///
/// Before the data layer is ready the view has no value, and the list
/// holds None until it has one. When that first value
/// comes while the picker is open, as at a cold start, the list goes to the
/// chosen provider's row, as it would have opened at it, and focus goes to
/// the row, once (Ruling 3E-39(b)); not when a search was typed meanwhile,
/// whose list stays at its top, with focus in its field.
///
/// ## Choosing
///
/// Only a ready entry's row can be chosen (Ruling 3D-42(a)): the others are
/// disabled, so a tap does nothing and the D-pad passes them by. The current
/// choice's row is selected (the accent's tint, with a check), takes first
/// focus, and the list starts with it in its middle, or as near as the
/// list's ends let it be. Where the remembered kind leaves that row out, the
/// list starts at its top, or where the first row that can be chosen shows,
/// with focus on that row; with no current choice, at its top too, and the
/// overlay's own entry gives first focus. A typed name or a pressed chip starts
/// the list at its top again.
///
/// Down goes from the field to the chosen chip, the list and Manage
/// extensions, and Up back, to the row that was left and the chosen chip. No
/// row that can be chosen is passed by, however many that can't stand before it.
///
/// ## What it answers
///
/// [PickedProvider] with the entry, [PickedNothing] for None or [PickedManage]
/// for Manage extensions, and null when it is dismissed, by Back, Esc or a tap
/// outside. It writes nothing but the kind: Home's controller acts on the
/// answer (`HomeController.pick`). One pick closes it: a second in the same frame
/// closes nothing below it. Focus goes back to what opened it, the pill, as
/// the kit's overlays give it back.
Future<ProviderPick?> showProviderPicker(
  BuildContext context, {
  required HomeChoiceState choice,
}) {
  final l10n = AppLocalizations.of(context)!;
  return showNfAdaptive<ProviderPick>(
    context,
    intent: OverlayIntent.picker,
    title: l10n.chooseProvider,
    subtitle: l10n.homeOneProviderAtATime,
    scrollable: false,
    builder: (_) => _ProviderPicker(choice: choice),
  );
}

/// One row of the picker's list.
sealed class _Row {
  const _Row();

  /// The row's key in the list, which follows the row as rows come and go
  /// above it: its entry's id for a provider.
  String get key;

  /// The row's stop: `home-picker.<part>`.
  String get stop;
}

/// None: Home shows no provider (R3-67).
final class _NoneRow extends _Row {
  const _NoneRow();

  @override
  String get key => 'none';

  @override
  String get stop => _noneStop;
}

/// A provider, [entry], the [index]th of those the list shows: its stop is
/// `home-picker.<index>`.
final class _ProviderRow extends _Row {
  const _ProviderRow(this.entry, this.index);

  final HomeProvider entry;

  final int index;

  @override
  String get key => entry.id;

  @override
  String get stop => '$_listGroup.$index';
}

/// Spaces, which a search sets aside.
final RegExp _spaces = RegExp(r'\s+');

/// [text] as a search compares it: in lower case, with no space.
String _folded(String text) => text.toLowerCase().replaceAll(_spaces, '');

/// [view]'s entries that have [kind], or any for null, and whose name holds
/// [query], case and spaces aside, by name, case aside; two names the same but
/// for case keep the view's order. None for a view with no value yet.
List<HomeProvider> _shownOf(
  HomeProviders? view,
  String query,
  ProviderKind? kind,
) {
  final wanted = _folded(query);
  final listed = [...?view?.providers.indexed];
  listed.sort((a, b) {
    final byName = a.$2.name.toLowerCase().compareTo(b.$2.name.toLowerCase());
    return byName != 0 ? byName : a.$1.compareTo(b.$1);
  });
  return [
    for (final (_, entry) in listed)
      if ((kind == null || entry.kinds.contains(kind)) &&
          _folded(entry.name).contains(wanted))
        entry,
  ];
}

/// The caption of [entry]'s row (R3-21): why it can't be chosen while it
/// can't, else where it is from ([providerCaption]).
String _captionOf(HomeProvider entry, AppLocalizations l10n) =>
    switch (entry.state) {
      SearchableState.pending => l10n.loading,
      SearchableState.failed => l10n.searchSectionLoadFailed,
      SearchableState.ready => providerCaption(
        l10n,
        entry.plugin.system,
        pluginName: entry.pluginName,
        repositoryName: entry.repositoryName,
      ),
    };

/// The index of [choice]'s row among [rows], or null when no row is its:
/// nothing chosen, or a chosen provider the list doesn't show.
int? _currentOf(HomeChoiceState choice, List<_Row> rows) {
  final index = switch (choice) {
    HomeShowsNothing() => rows.indexWhere((row) => row is _NoneRow),
    HomeChosen(:final providerId) => rows.indexWhere(
      (row) => row is _ProviderRow && row.entry.id == providerId,
    ),
    HomeUnchosen() => -1,
  };
  return index < 0 ? null : index;
}

/// Whether [row] can be chosen (Ruling 3D-42(a)).
bool _canChoose(_Row row) => switch (row) {
  _NoneRow() => true,
  _ProviderRow(:final entry) => entry.state == SearchableState.ready,
};

/// The offset that puts the row at [index] in the middle of a view [height]
/// high, or as near as the scroll's start and [end] let it be. Rows are
/// [extent] apart, after [before] of what scrolls ahead of them.
double _centred(
  int index, {
  required double before,
  required double extent,
  required double height,
  required double end,
}) => clampDouble(
  before + index * extent + (extent - height) / 2,
  0,
  math.max(0, end),
);

/// Clips at the top and the bottom alone. A focused chip in the scroll view
/// shows past its sides, up to the edge of the surface, which clips there.
class _OpenSides extends CustomClipper<Rect> {
  const _OpenSides();

  @override
  Rect getClip(Size size) =>
      Rect.fromLTRB(-size.width, 0, 2 * size.width, size.height);

  @override
  bool shouldReclip(_OpenSides oldClipper) => false;
}

/// What [showProviderPicker] holds: the search field, the chips, the list and
/// Manage extensions.
class _ProviderPicker extends ConsumerStatefulWidget {
  const _ProviderPicker({required this.choice});

  final HomeChoiceState choice;

  @override
  ConsumerState<_ProviderPicker> createState() => _ProviderPickerState();
}

class _ProviderPickerState extends ConsumerState<_ProviderPicker> {
  /// The search field's text.
  final _query = TextEditingController();

  /// The list's scroll, made as the list is first laid out, when its view's
  /// height is known, so the list starts at the current row.
  ScrollController? _scroll;

  /// What scrolls ahead of the rows, as last laid out: the chips' height where
  /// the room is short, else nothing.
  double _before = 0;

  /// The chips and Manage extensions, which keep their elements, and so their
  /// focus, as they go into the scroll view and out of it.
  final _chipsKey = GlobalKey();
  final _footerKey = GlobalKey();

  /// Round the list's rows: whether focus is on one.
  final _inList = FocusNode(
    debugLabel: 'home-picker rows',
    canRequestFocus: false,
    skipTraversal: true,
  );

  /// The rows the list was last laid out with.
  List<_Row> _rows = const [];

  /// The kind they were narrowed to.
  ProviderKind? _kind;

  /// Whether the next layout has other rows by the view's doing, and starts the
  /// list as it opens; and whether focus goes to its first row then, wherever it
  /// is.
  bool _startsAgain = false;
  bool _takesFocus = false;

  /// Whether a row has been picked: the picker then ignores every pick.
  bool _done = false;

  /// Whether the view has had a value while the picker was open.
  bool _viewSeen = false;

  /// How many keys had gone down under the focus engine as the picker
  /// opened (Ruling 3E-42, M2): a key pressed since, before the view's first
  /// value came, is the viewer acting, and the late view then moves neither
  /// the list nor focus.
  int? _keysAtOpen;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _keysAtOpen ??= FocusEngine.of(context).keyDowns;
  }

  @override
  void dispose() {
    _query.dispose();
    _scroll?.dispose();
    _inList.dispose();
    super.dispose();
  }

  /// Closes the picker with [pick], once, and only while it is the route on
  /// top: a pick pops it at once, and a second in the same frame would pop
  /// the route below.
  void _pick(ProviderPick pick) {
    if (_done || ModalRoute.isCurrentOf(context) != true) return;
    _done = true;
    Navigator.of(context).pop(pick);
  }

  /// The search changed: the list shows what it holds, from its top.
  void _search(String _) {
    setState(() {});
    _fromTop();
  }

  /// The chip of [kind] was pressed while the picker showed [shown]: the list
  /// shows the providers that have it, from its top. The chosen one's changes
  /// nothing.
  void _narrow(ProviderKind? kind, ProviderKind? shown) {
    if (kind == shown) return;
    _kind = kind;
    unawaited(ref.read(homePickerKindProvider.notifier).choose(kind));
    _fromTop();
  }

  /// Starts a list of other rows at its top, where focus enters it too: the
  /// row left last is no longer the one its stop names.
  void _fromTop() {
    FocusMemory.of(context)
        .forgetGroup(FocusMemory.routeKeyOf(context), _listGroup);
    final scroll = _scroll;
    if (scroll != null && scroll.hasClients) scroll.jumpTo(0);
  }

  /// Puts the row at [index] in the middle of the list's view, or as near as
  /// its ends let it be, with a jump. Rows are [extent] apart.
  void _centre(int index, double extent) {
    final scroll = _scroll;
    if (scroll == null || !scroll.hasClients) return;
    final position = scroll.position;
    if (!position.hasContentDimensions) return;
    scroll.jumpTo(
      _centred(
        index,
        before: _before,
        extent: extent,
        height: position.viewportDimension,
        end: position.maxScrollExtent,
      ),
    );
  }

  /// Focuses the row whose stop is [stop] once the frame has laid it out, unless
  /// a key goes down first: the viewer has acted.
  void _focusRow(String stop) {
    final engine = FocusEngine.of(context);
    final keys = engine.keyDowns;
    afterFrameFocus(() {
      if (!mounted || engine.keyDowns != keys) return;
      engine.focusStop(FocusMemory.routeKeyOf(context), stop);
    }, requestFrame: true);
  }

  /// Puts the list where it belongs as the view gives it other [rows], in the
  /// layout that shows them, so no frame shows them elsewhere.
  ///
  /// Where they are others altogether ([_startsAgain]) it goes to [start], as it
  /// opens, and focus that was on a row to the one at [first]. Else, and where
  /// the focused row is still there, it keeps what is looked at in its place: the
  /// focused row while focus shows, else the first row in view, but at the list's
  /// top, which stays. The memory of the row that was left follows that row.
  ///
  /// Rows are [extent] apart, after [_before], which was [before] when they were
  /// last laid out, and [end] is as far as the list scrolls.
  void _follow(
    List<_Row> rows, {
    required int? first,
    required double start,
    required double end,
    required double extent,
    required double before,
  }) {
    final (was, again, takes) = (_rows, _startsAgain, _takesFocus);
    _rows = rows;
    _startsAgain = _takesFocus = false;
    final scroll = _scroll;
    if (identical(was, rows) || scroll == null || !scroll.hasClients) return;
    final position = scroll.position;
    if (!position.hasPixels || !position.hasViewportDimension) return;
    final offset = position.pixels;
    final placeOf = {for (final (index, row) in rows.indexed) row.key: index};
    int? now(int? index) =>
        index == null || index >= was.length ? null : placeOf[was[index].key];
    final memory = FocusMemory.of(context);
    final route = FocusMemory.routeKeyOf(context);
    final left = memory.lastOrder(route, _listGroup);
    if (now(left) case final to? when to != left) {
      memory.replaceStop(route, was[left!].stop, rows[to].stop, order: to);
    }
    final focused =
        left != null &&
            _inList.hasFocus &&
            FocusManager.instance.highlightMode ==
                FocusHighlightMode.traditional &&
            before + (left + 1) * extent > offset &&
            before + left * extent < offset + position.viewportDimension
        ? left
        : null;
    final double to;
    if (again && (takes || now(focused) == null)) {
      memory.forgetGroup(route, _listGroup);
      to = start;
      final target = first ?? _firstOf(rows);
      if (target != null && (takes || _inList.hasFocus)) {
        _focusRow(rows[target].stop);
      }
    } else {
      // The row that keeps its place.
      var kept = focused ?? was.length;
      if (now(kept) == null) {
        if (offset <= 0) return;
        kept = math.max(0, ((offset - before) / extent).ceil());
        while (kept < was.length && now(kept) == null) {
          kept++;
        }
      }
      final place = now(kept);
      if (place == null) return;
      to = offset + (place - kept) * extent + _before - before;
    }
    position.correctBy(clampDouble(to, 0, math.max(0, end)) - offset);
  }

  /// Up and Down past rows that can't be chosen. The focus engine moves among the
  /// rows that are built, so a long run of those would lead it out of the list,
  /// or by it, though a row that can be chosen stands behind the run. That row is
  /// brought into view and focused here; every other press is the engine's.
  KeyEventResult _overUnready(KeyEvent event, List<_Row> rows, double extent) {
    final step = switch (event.logicalKey) {
      _ when event is KeyUpEvent => 0,
      LogicalKeyboardKey.arrowDown => 1,
      LogicalKeyboardKey.arrowUp => -1,
      _ => 0,
    };
    final scroll = _scroll;
    if (step == 0 || scroll == null || !scroll.hasClients) {
      return KeyEventResult.ignored;
    }
    final view = scroll.position;
    bool canEnter(int index) =>
        index >= 0 && index < rows.length && _canChoose(rows[index]);
    bool shows(int index) =>
        _before + (index + 1) * extent > view.pixels &&
        _before + index * extent < view.pixels + view.viewportDimension;
    final memory = FocusMemory.of(context);
    final route = FocusMemory.routeKeyOf(context);
    final left = memory.lastOrder(route, _listGroup);
    var to = -1;
    if (_inList.hasFocus) {
      if (left == null || canEnter(left + step)) return KeyEventResult.ignored;
      to = left;
    } else {
      final here = memory.lastFocused(route);
      final under = here == _manageStop;
      // The field's Down goes to the chips, where there are any; and the engine
      // enters a list that shows a row it can.
      if (under != (step < 0) ||
          here == _searchStop && _chipsKey.currentContext != null ||
          Iterable<int>.generate(rows.length)
              .any((index) => shows(index) && canEnter(index))) {
        return KeyEventResult.ignored;
      }
      if (left != null && canEnter(left)) {
        to = left - step;
      } else if (under) {
        to = rows.length;
      }
    }
    do {
      to += step;
    } while (to >= 0 && to < rows.length && !canEnter(to));
    if (!canEnter(to) || shows(to)) return KeyEventResult.ignored;
    _centre(to, extent);
    _focusRow(rows[to].stop);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final tokens = context.nf;
    final spacing = tokens.spacing;
    // The panel at the side of a TV has no lines.
    final onSide = FormFactor.of(context).isTv;
    // Watched while the picker is open (M7).
    final view = ref.watch(homeProvidersProvider).value;
    final providers = view?.providers ?? const <HomeProvider>[];
    final kinds = kindsToPickFrom(providers);
    // Read with the chips alone, so not before the view has a value: the
    // preferences are open by then. A kind with no chip reads as All.
    final chosen = kinds.isEmpty ? null : ref.watch(homePickerKindProvider);
    final kind = kinds.contains(chosen) ? chosen : null;
    final rows = <_Row>[
      if (kind == null) const _NoneRow(),
      for (final (index, entry) in _shownOf(view, _query.text, kind).indexed)
        _ProviderRow(entry, index),
    ];
    final current = _currentOf(widget.choice, rows);
    // The row focus starts on: the current one, or the first that can be
    // chosen where the kind leaves the current one out.
    final first = current ?? (_leftOut(kind) ? _firstOf(rows) : null);
    // The one extent of the list's rows (M7): that of their two lines at
    // the page's text scale, `NfSizes.listRow2` or more, as the kit lays the
    // row out (Ruling 3E-40).
    final extent = NfMenuRow.heightOf(context, caption: true);
    if (kind != _kind) {
      _kind = kind;
      _startsAgain = true;
    }
    if (view != null && !_viewSeen) {
      _viewSeen = true;
      // The list may have been laid out before the view had a value, as at a
      // cold start: once, it goes to the chosen provider's row and focus with
      // it (Ruling 3E-39(b)). None's row was there from the first frame, and
      // took first focus then. A search typed meanwhile keeps its list from the
      // top, and focus in its field; and once a key has gone down since the
      // picker opened, the viewer has acted, a D-pad move made while the list
      // waited among it, and both stay (Ruling 3E-42, M2).
      _startsAgain = _takesFocus =
          first != null &&
          rows[first] is _ProviderRow &&
          _query.text.isEmpty &&
          FocusEngine.of(context).keyDowns == _keysAtOpen;
    }
    final chip = NfChip.heightOf(context);
    // A tap target round the chip has 8 dp of its own above and below it.
    final gap = chip == tokens.sizes.touchTarget ? spacing.s4 : spacing.s12;
    final under = kinds.isEmpty ? spacing.s8 : spacing.s4;
    final chipsExtent = kinds.isEmpty ? 0.0 : gap - under + chip + gap;
    // Every row the view gives, the search and the kind aside, so the surface
    // keeps its height as they leave fewer.
    final every = 1 + providers.length;
    final chips = kinds.isEmpty
        ? null
        : Padding(
            key: _chipsKey,
            padding: EdgeInsets.only(top: gap - under, bottom: gap),
            child: SizedBox(
              height: chip,
              child: ProviderKindChips(
                kinds: kinds,
                chosen: kind,
                filled: onSide,
                onChosen: (picked) => _narrow(picked, kind),
                order: 1,
              ),
            ),
          );
    final manage = NfMenuRow(
      label: l10n.manageExtensions,
      icon: NfIcons.puzzle,
      chevron: true,
      stopId: _manageStop,
      onPressed: () => _pick(const PickedManage()),
    );
    final body = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        NfTextField(
          controller: _query,
          hint: l10n.searchProviders,
          leading: NfIcons.search,
          search: true,
          filled: onSide,
          stopId: _searchStop,
          order: 0,
          onChanged: _search,
        ),
        SizedBox(height: under),
        Flexible(
          child: LayoutBuilder(
            builder: (context, box) {
              // Its words are never cut: large text gives them a second line.
              final footerExtent =
                  tokens.sizes.hairline +
                  spacing.s4 +
                  manage.heightIn(context, box.maxWidth);
              final footer = _footer(manage, footerExtent);
              // No higher than the room left.
              final most = math.min(
                box.maxHeight,
                chipsExtent + every * extent + footerExtent,
              );
              final room = most - chipsExtent - footerExtent;
              // Half a dp for what the sums lose.
              final short = room + 0.5 < math.min(_leastRows, every) * extent;
              final before = _before;
              _before = short ? chipsExtent : 0;
              final height = short ? most : room;
              final end = rows.length * extent - room;
              // Where the list opens: at its top, or with the current row in
              // its middle, or the first that takes focus where that lies
              // below the view.
              final start =
                  first == null ||
                      current == null &&
                          _before + (first + 1) * extent <= height
                  ? 0.0
                  : _centred(
                      first,
                      before: _before,
                      extent: extent,
                      height: height,
                      end: end,
                    );
              _follow(
                rows,
                first: first,
                start: start,
                end: end,
                extent: extent,
                before: before,
              );
              final scroll = _scroll ??= ScrollController(
                initialScrollOffset: start,
              );
              return SizedBox(
                height: most,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (!short) ?chips,
                    Expanded(
                      key: const ValueKey<String>(_listGroup),
                      child: ClipRect(
                        clipper: const _OpenSides(),
                        clipBehavior: short ? Clip.hardEdge : Clip.none,
                        child: CustomScrollView(
                          controller: scroll,
                          clipBehavior: short ? Clip.none : Clip.hardEdge,
                          semanticChildCount: kNoListCount,
                          slivers: [
                            if (short && chips != null)
                              SliverToBoxAdapter(child: chips),
                            _list(rows, current, first, extent, l10n),
                            if (short) SliverToBoxAdapter(child: footer),
                          ],
                        ),
                      ),
                    ),
                    if (!short) footer,
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      includeSemantics: false,
      onKeyEvent: (_, event) => _overUnready(event, rows, extent),
      child: body,
    );
  }

  /// Whether a current choice with no row in the list may be one [kind] leaves
  /// out: None's, which stands under All alone, or a provider's.
  bool _leftOut(ProviderKind? kind) =>
      kind != null && widget.choice is! HomeUnchosen;

  /// The index of the first of [rows] that can be chosen, or null.
  static int? _firstOf(List<_Row> rows) {
    final index = rows.indexWhere(_canChoose);
    return index < 0 ? null : index;
  }

  /// The list: [rows], [extent] apart, or the line that says there are none.
  /// Its group is round the rows alone, so the chips and Manage extensions
  /// stay beside it where they scroll with it.
  Widget _list(
    List<_Row> rows,
    int? current,
    int? first,
    double extent,
    AppLocalizations l10n,
  ) {
    final indexOf = {for (final (index, row) in rows.indexed) row.key: index};
    return Focus(
      key: const ValueKey<String>(_listGroup),
      focusNode: _inList,
      includeSemantics: false,
      child: FocusGroup(
        id: _listGroup,
        kind: FocusGroupKind.list,
        order: 2,
        // A wheel can take the row that was left out of what is built.
        revealOrder: (index) => _centre(index, extent),
        child: SliverFixedExtentList.builder(
          itemExtent: extent,
          itemCount: math.max(1, rows.length),
          // A row that moves, as entries come or go above it, keeps
          // its element, and so its focus.
          findChildIndexCallback: (key) =>
              key is ValueKey<String> ? indexOf[key.value] : null,
          itemBuilder: (context, index) => rows.isEmpty
              ? const NoProviderMatches()
              : KeyedSubtree(
                  key: ValueKey<String>(rows[index].key),
                  child: _row(rows[index], index, l10n, current, first),
                ),
        ),
      ),
    );
  }

  /// Manage extensions, SkyStream's extension page (R3-7, HOME-12, HOME-18),
  /// behind a hairline, [extent] high with it: its row, [manage]. An action, not
  /// one of the choices: it says nothing of being selected.
  Widget _footer(NfMenuRow manage, double extent) => SizedBox(
    key: _footerKey,
    height: extent,
    child: DecoratedBox(
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(
            color: context.nf.colors.hairline,
            width: context.nf.sizes.hairline,
          ),
        ),
      ),
      child: Align(
        alignment: Alignment.bottomCenter,
        child: FocusGroup(
          id: _footerGroup,
          kind: FocusGroupKind.list,
          order: 3,
          child: manage,
        ),
      ),
    ),
  );

  /// [row]'s row at [index] of the list, whose current row is at [current],
  /// and whose first focus goes to [first]. Each keeps its name to one line
  /// (Ruling 3E-39(a)).
  Widget _row(
    _Row row,
    int index,
    AppLocalizations l10n,
    int? current,
    int? first,
  ) {
    final selected = index == current;
    return switch (row) {
      _NoneRow() => NfMenuRow(
        label: l10n.none,
        caption: l10n.homeShowNothing,
        oneLine: true,
        selected: selected,
        autofocus: index == first,
        stopId: row.stop,
        order: index,
        onPressed: () => _pick(const PickedNothing()),
      ),
      _ProviderRow(:final entry) => NfMenuRow(
        label: entry.name,
        caption: _captionOf(entry, l10n),
        oneLine: true,
        selected: selected,
        autofocus: index == first,
        stopId: row.stop,
        order: index,
        onPressed: _canChoose(row) ? () => _pick(PickedProvider(entry)) : null,
      ),
    };
  }
}
