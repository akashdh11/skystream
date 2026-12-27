/// The box that shows a search's bot checks (plan 3I, decisions 13 and 14;
/// TVN-15): [SiteChecksBox], its stops line by line ([siteCheckStops]), and
/// whether its page still shows as "Verify all" goes on
/// ([siteChecksStillShow]). Its words are `site_check_text.dart`'s.
///
/// Search draws it between its chips and its results (`SearchChecksView`),
/// and the title page under its "Available Sources" (plan 4D). The page gives
/// it the rows of its `SearchChecks` and does what a press asks; the box
/// watches no provider.
library;

import 'dart:async' show unawaited;
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show precisionErrorTolerance;
import 'package:flutter/services.dart'
    show HardwareKeyboard, KeyEvent, KeyUpEvent, LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        FocusEngine,
        FocusEntry,
        FocusGroup,
        FocusGroupKind,
        NfButton,
        NfButtonSize,
        NfButtonStyle,
        NfContext,
        NfIcons,
        NfInteractionKind,
        NfInteractionState,
        NfInteractive,
        NfTokens,
        RevealPolicy,
        ScrollReveal,
        kNoListCount,
        reduceMotionOf;
import 'package:skystream/common/extensions/host_checks.dart'
    show HostCheckState, updateBrowser;
import 'package:skystream/common/l10n/names_in_a_row.dart';
import 'package:skystream/common/l10n/own_direction.dart';
import 'package:skystream/common/l10n/site_check_text.dart';
import 'package:skystream/common/search/search_checks.dart' show SearchCheck;
import 'package:skystream/common/widgets/focus_follow.dart' show stopIdOf;
import 'package:skystream/common/widgets/scaled_line_height.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// How high the box is at least, closed: the board's, one line and a button
/// with its touch target.
const double _closedHeight = 58;

/// How much of the window's height the rows take at most.
const double _mostOfWindow = 0.4;

/// How many ems of its line the header keeps beside its buttons, and a row of
/// its texts beside its own. With less, the buttons stand under the text.
const double _lineEms = 5;
const double _textEms = 7;

/// The room above and under a row's texts, the board's.
const double _rowRoom = 10;

/// The bot checks of one search, in one box: a line that says how they stand, whose
/// press shows the sites, and Verify while a site needs the person.
///
/// **Closed,** as a search starts it: the shield, [rows] in one line of at
/// most two lines of text, Verify and a chevron. The line is "Opening
/// {site}'s check…" while a person's Verify gets its page, "Checking 2 sites
/// automatically…" while each is being tried by itself, and else the counts
/// that aren't zero: "2 sites need you · 1 cleared · 1 checking · 1 couldn't
/// be checked".
///
/// **The whole line opens and closes it** (the owner, 28 December 2026): the shield, the
/// words, the empty room and the chevron are one row, one button to a screen reader,
/// that says whether the box is open. Verify lies over it, a press of its own.
///
/// **Verify** stands while a site needs the person, or its page opens. With
/// one site it asks for that one ([onVerify]), and with more it says "Verify
/// all" and asks for them in turn ([onVerifyAll]). It is busy while a page
/// opens. Nothing opens by itself.
///
/// **Open,** a row a site under the line, in the order of [rows]: the host in
/// bold, with the site it moved from; whom the check names, by [names], and
/// "A CloudStream extension" for one with no name; its state in words; and
/// Verify where a person can clear it, or where the site blocks, which they may
/// have mended by leaving a VPN; or Update where the device's browser is too old
/// for the check and can be updated. A site the person silenced says that it
/// won't open by itself, whatever its state, with "Ask again"
/// ([onUnsilence]). A host is shown as a host, whatever it is given as
/// ([siteCheckHostOf]). Past two fifths of the window's height the rows scroll
/// inside the box.
///
/// ## Its height
///
/// [heightOf] gives it before the box is laid out, by the same count the box
/// draws itself by, so a page can count it with all else above its results.
/// Closed, it depends on [width], the text scale and the language alone, never
/// on what the rows say. Open, a row keeps its height, and its texts their
/// lines, all the way from its first check to its clear, its Verify's room
/// kept while it has none, so nothing under the box moves as a site clears.
///
/// ## It holds still
///
/// It draws no frame at rest: no spinner turns, no seconds count, and it opens
/// and closes at once. Its rows are built as they come near the view.
///
/// ## Its stops
///
/// [groupId] is a list: first the header's line, `.verify` and the row round
/// it, `.sites`, in `.head`, then a line for each row that has a stop,
/// `.ask-<i>` and `.<i>` in `.row-<i>` ([siteCheckStops]). A row with neither is
/// no stop. So that it can be read all the same, an arrow down with hidden rows
/// before the next stop, or after the last one, first brings them into view, and
/// the next press goes on; an arrow up does the same on its way to a row far
/// above. Up from the first row's stop is the header. On a TV the rows start at
/// their top again as focus comes to the header, and as rows come to show under
/// focus, the page brings the box into view, where a row with no stop would stay
/// below.
///
/// A stop that goes under focus leaves focus to the kit's recovery: with
/// Verify gone the header's row takes it, which the box always has.
class SiteChecksBox extends StatefulWidget {
  const SiteChecksBox({
    super.key,
    required this.groupId,
    required this.rows,
    required this.open,
    required this.names,
    required this.width,
    required this.onOpen,
    required this.onVerify,
    required this.onVerifyAll,
    required this.onUnsilence,
    this.onUpdateBrowser = _updateBrowser,
  });

  static void _updateBrowser() => unawaited(updateBrowser());

  /// The focus group's id, one of its page's own: `search-checks`.
  final String groupId;

  /// The sites, a row each, in the order they are shown. With none the box
  /// draws nothing.
  final List<SearchCheck> rows;

  /// Whether the rows are shown.
  final bool open;

  /// The providers' names by their sections' ids ([SearchCheck.sectionIds]),
  /// in the order a row lists them. Only an open box reads them.
  final Map<String, String> names;

  /// How wide the box is.
  final double width;

  /// Asks to show the rows, or to hide them.
  final ValueChanged<bool> onOpen;

  /// Shows a host's check to the person.
  final ValueChanged<String> onVerify;

  /// Shows each check that needs the person, one after the other.
  final VoidCallback onVerifyAll;

  /// Takes back the person's "Don't open this automatically" for a host.
  final ValueChanged<String> onUnsilence;

  /// Opens the update of the device's browser.
  final VoidCallback onUpdateBrowser;

  /// How high a box [width] wide is on the page of [context]: closed, or, with
  /// [openRows], open with those rows, their sections named by [names].
  static double heightOf(
    BuildContext context, {
    required double width,
    List<SearchCheck>? openRows,
    Map<String, String> names = const {},
  }) => _Extents(
    context,
    width: width,
    rows: openRows ?? const [],
    names: names,
  ).height;

  @override
  State<SiteChecksBox> createState() => _SiteChecksBoxState();
}

/// Whether the page of [context] still shows, once the next frame is drawn:
/// what a page answers `SearchChecks.verifyAll` with, asked before each site
/// but the first. It doesn't while another page lies over it, nor once it has
/// left the tree, as at a switch of tabs: a check opens over whatever page the
/// person is on.
///
/// The frame comes first, as the page the last check was shown on has only
/// just gone, and the routes around are known as the last frame left them
/// (`FocusEngineController.isShown`).
Future<bool> siteChecksStillShow(BuildContext context) async {
  await WidgetsBinding.instance.endOfFrame;
  return context.mounted &&
      FocusEngine.of(context).isShown(ModalRoute.of(context));
}

/// The stops of a box in the group [groupId] with [rows], line by line, top to
/// bottom, each in the order an arrow goes: the header's, Verify while it stands and
/// the row that opens the box; then, while it is [open], those of each row that has one, Ask
/// again and Verify or Update. The box builds its stops by it, and a page's own order
/// of focus reads it.
List<List<String>> siteCheckStops(
  String groupId,
  List<SearchCheck> rows, {
  required bool open,
}) => [for (final line in _linesOf(groupId, rows, open: open)) line.stops];

/// A line of stops: the header's, with no [row], or a row's, by its index.
typedef _Stops = ({int? row, List<String> stops});

List<_Stops> _linesOf(
  String groupId,
  List<SearchCheck> rows, {
  required bool open,
}) => [
  if (rows.isNotEmpty)
    (
      row: null,
      stops: [if (rows.any(_verifies)) '$groupId.verify', '$groupId.sites'],
    ),
  if (open)
    for (final (index, row) in rows.indexed)
      if (row.silenced || _tries(row) || row.canUpdate)
        (
          row: index,
          stops: [
            if (row.silenced) '$groupId.ask-$index',
            if (_tries(row) || row.canUpdate) '$groupId.$index',
          ],
        ),
];

/// Whether the header has its Verify for [row]: while a person can clear it,
/// and, busy, while its page opens.
bool _verifies(SearchCheck row) =>
    row.wantsPerson || row.state == HostCheckState.opening;

/// Whether [row] itself has a Verify: also where its site blocks
/// ([HostCheckState.mayBeTried]), which the header asks nobody for.
bool _tries(SearchCheck row) => _verifies(row) || row.state.mayBeTried;

/// Whether [row]'s check may still clear, or has: such a row keeps its height
/// and its Verify's room, whichever of these states it is in.
bool _mayClear(SearchCheck row) =>
    row.pending || row.state.mayBeTried || row.state == HostCheckState.cleared;

class _SiteChecksBoxState extends State<SiteChecksBox> {
  /// The rows' own scroll, at their top each time the box opens.
  final _scroll = ScrollController(keepScrollOffset: false);

  /// What the box was last built by: the arrows read its rows' places.
  _Extents? _extents;

  @override
  void didUpdateWidget(SiteChecksBox oldWidget) {
    super.didUpdateWidget(oldWidget);
    final grew =
        widget.open &&
        (!oldWidget.open || widget.rows.length > oldWidget.rows.length);
    if (grew && context.nf.device == DeviceClass.tv && _holdsFocus()) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _bringIntoView());
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Whether focus is on one of the box's stops, `<groupId>.<part>`.
  bool _holdsFocus() =>
      stopIdOf(FocusManager.instance.primaryFocus)
          ?.startsWith('${widget.groupId}.') ??
      false;

  /// Has the page bring all of the box into view, as the focus engine does
  /// with each move to one of its stops: here focus stays where it is.
  void _bringIntoView() {
    if (!mounted) return;
    ScrollReveal.reveal(
      context,
      const RevealPolicy.centreIfClipped(),
      animate: !reduceMotionOf(context),
    );
  }

  /// On a TV the rows are at their top whenever focus comes to the header.
  void _headFocused(bool focused) {
    if (!focused || context.nf.device != DeviceClass.tv) return;
    if (_scroll.hasClients && _scroll.position.pixels > 0) _scroll.jumpTo(0);
  }

  /// An arrow up or down in the box, before the focus engine's: handled when
  /// it brought hidden rows into view, which no stop would (the class's "Its
  /// stops"); else the engine's.
  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    final keyboard = HardwareKeyboard.instance;
    final down = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowDown => true,
      LogicalKeyboardKey.arrowUp => false,
      _ => null,
    };
    final extents = _extents;
    if (down == null ||
        event is KeyUpEvent ||
        keyboard.isControlPressed ||
        keyboard.isAltPressed ||
        keyboard.isMetaPressed ||
        keyboard.isShiftPressed ||
        extents == null ||
        !widget.open ||
        !_scroll.hasClients ||
        !_scroll.position.hasContentDimensions) {
      return KeyEventResult.ignored;
    }
    final stop = stopIdOf(FocusManager.instance.primaryFocus);
    final lines = _linesOf(widget.groupId, widget.rows, open: true);
    final at = lines.indexWhere((line) => line.stops.contains(stop));
    if (at < 0) return KeyEventResult.ignored;
    final next = at + (down ? 1 : -1);
    final row = next < 0 || next >= lines.length ? null : lines[next].row;
    // Up to the header is one press, from wherever the rows are.
    if (!down && row == null) return KeyEventResult.ignored;
    final position = _scroll.position;
    final top = position.pixels;
    final view = position.viewportDimension;
    final bottom = top + view;
    // The engine brings a stop's row into view, in the middle where it wasn't
    // whole, so a row within half a view hides none between.
    final double to;
    if (down) {
      if (position.extentAfter <= precisionErrorTolerance ||
          row != null && extents.topOf(row) < bottom + view / 2) {
        return KeyEventResult.ignored;
      }
      // The first row not whole in view comes to the top; one longer than the
      // view goes on by a view, a line of it read twice.
      final cut = extents.topOf(extents.rowAt(bottom + _hair));
      to = cut > top + _hair ? cut : bottom - extents.lineOfText;
    } else {
      if (extents.topOf(row! + 1) > top - view / 2) {
        return KeyEventResult.ignored;
      }
      final cut = extents.topOf(extents.rowAt(top - _hair) + 1);
      to = (cut < bottom - _hair ? cut : top + extents.lineOfText) - view;
    }
    _glide(to.clamp(position.minScrollExtent, position.maxScrollExtent));
    return KeyEventResult.handled;
  }

  /// Less than any row: what a place may be off by and still be the same.
  static const double _hair = 0.5;

  void _glide(double to) {
    if (reduceMotionOf(context)) return _scroll.jumpTo(to);
    final motion = context.nf.motion;
    unawaited(
      _scroll.animateTo(
        to,
        duration: motion.standard,
        curve: motion.standardCurve,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final rows = widget.rows;
    if (rows.isEmpty) {
      _extents = null;
      return const SizedBox.shrink();
    }
    final tokens = context.nf;
    final colors = tokens.colors;
    final extents = _extents = _Extents(
      context,
      width: widget.width,
      rows: widget.open ? rows : const [],
      names: widget.names,
    );
    return FocusGroup(
      id: widget.groupId,
      kind: FocusGroupKind.list,
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        includeSemantics: false,
        onKeyEvent: _onKey,
        child: SizedBox(
          width: extents.width,
          height: extents.height,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: colors.surface3,
              borderRadius: BorderRadius.circular(tokens.radii.group),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(height: extents.head, child: _head(extents)),
                if (widget.open)
                  SizedBox(height: extents.view, child: _list(extents)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// The header: one row that a press opens and closes the box by, wherever it
  /// lands, with the shield, the line and the chevron; and over the row, which
  /// takes every pointer in its box, Verify, a press of its own.
  Widget _head(_Extents extents) {
    final rows = widget.rows;
    final l10n = extents.l10n;
    final tokens = extents.tokens;
    final spacing = tokens.spacing;
    final wanting = [
      for (final row in rows)
        if (row.wantsPerson) row.host,
    ];
    final asked = rows.where(_verifies).length;
    final opening = asked > wanting.length;
    final verify = asked == 0
        ? null
        : asked > 1
        ? l10n.checksVerifyAll
        : l10n.clearanceVerify;
    final corner = Radius.circular(tokens.radii.group);
    final shape = RoundedRectangleBorder(
      borderRadius: widget.open
          ? BorderRadius.vertical(top: corner)
          : BorderRadius.all(corner),
    );
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      includeSemantics: false,
      onFocusChange: _headFocused,
      child: FocusGroup(
        id: '${widget.groupId}.head',
        kind: FocusGroupKind.row,
        entry: FocusEntry.first,
        order: 0,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // One node: its page's heading still, by which a screen reader comes to
            // it, and the button.
            MergeSemantics(
              child: Semantics(
                container: true,
                header: true,
                headingLevel: 2,
                expanded: widget.open,
                // Android before 16 doesn't say whether it is open.
                onTapHint: widget.open ? l10n.checksHide : l10n.checksShow,
                child: NfInteractive(
                  kind: NfInteractionKind.row,
                  shape: shape,
                  onTap: () => widget.onOpen(!widget.open),
                  stopId: '${widget.groupId}.sites',
                  order: 1,
                  builder: (context, state) =>
                      _headRow(extents, state, shape, verify: verify),
                ),
              ),
            ),
            if (verify != null)
              PositionedDirectional(
                start: spacing.s16,
                end: extents.headEnd + extents.chevron + extents.headGap,
                top: extents.headStacks ? null : 0,
                bottom: extents.headStacks ? spacing.s4 : 0,
                height: extents.headStacks ? extents.controls : null,
                // Cut where even a line of its own is too short for it.
                child: Align(
                  alignment: AlignmentDirectional.centerEnd,
                  // Tab comes to it before the row, as the arrows do.
                  child: FocusTraversalOrder(
                    order: const NumericFocusOrder(0),
                    child: NfButton(
                      label: verify,
                      onPressed: () => wanting.length == 1
                          ? widget.onVerify(wanting.single)
                          : widget.onVerifyAll(),
                      style: NfButtonStyle.tonal,
                      size: NfButtonSize.s,
                      busy: opening,
                      spins: false,
                      stopId: '${widget.groupId}.verify',
                      order: 0,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// What the header's row draws in [state]: a TV's white in [shape] under focus,
  /// the shield, the line, kept clear of the button that says [verify], and the
  /// chevron. With the button under the line the chevron stands beside it there.
  Widget _headRow(
    _Extents extents,
    NfInteractionState state,
    ShapeBorder shape, {
    required String? verify,
  }) {
    final l10n = extents.l10n;
    final tokens = extents.tokens;
    final colors = tokens.colors;
    final spacing = tokens.spacing;
    final ink = state.tvFocus ? state.tvContent(colors) : colors.text1;
    final line = Row(
      children: [
        ExcludeSemantics(
          child: Icon(
            NfIcons.shieldCheck,
            size: tokens.sizes.fieldIcon,
            color: ink,
          ),
        ),
        SizedBox(width: spacing.s12),
        Expanded(
          child: Text(
            inOwnDirection(context, siteChecksLineOf(l10n, widget.rows)),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: tokens.typography.label.copyWith(color: ink),
          ),
        ),
      ],
    );
    // It ends where the row's text starts from the other side.
    final chevron = SizedBox(
      width: extents.chevron,
      child: Padding(
        padding: EdgeInsetsDirectional.only(end: spacing.s16 - extents.headEnd),
        child: Align(
          alignment: AlignmentDirectional.centerEnd,
          child: Icon(
            widget.open ? NfIcons.chevronUp : NfIcons.chevronDown,
            size: tokens.sizes.buttonIconM,
            color: state.tvFocus ? ink : colors.text2,
          ),
        ),
      ),
    );
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: state.tvFocus ? state.tvFill(colors) : null,
        shape: shape,
      ),
      child: Padding(
        padding: EdgeInsetsDirectional.fromSTEB(
          spacing.s16,
          spacing.s4,
          extents.headEnd,
          spacing.s4,
        ),
        child: extents.headStacks
            ? Column(
                children: [
                  Expanded(child: line),
                  SizedBox(
                    height: extents.controls,
                    child: Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: chevron,
                    ),
                  ),
                ],
              )
            : Row(
                children: [
                  Expanded(child: line),
                  SizedBox(
                    width: verify == null
                        ? spacing.s12
                        : spacing.s12 +
                              extents.verifyOf(verify) +
                              extents.headGap,
                  ),
                  chevron,
                ],
              ),
      ),
    );
  }

  /// The rows, built as they come near the view. They scroll, clipped to the
  /// box's corners and fading at the end that hides more, only where they are
  /// longer than their view; else a drag on them is the page's.
  Widget _list(_Extents extents) {
    final rows = widget.rows;
    final tokens = extents.tokens;
    final corner = Radius.circular(tokens.radii.group);
    return ClipRRect(
      borderRadius: BorderRadius.vertical(bottom: corner),
      clipBehavior: extents.scrolls ? Clip.antiAlias : Clip.none,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ListView.builder(
            controller: _scroll,
            primary: false,
            padding: EdgeInsets.zero,
            physics: extents.scrolls
                ? null
                : const NeverScrollableScrollPhysics(),
            scrollCacheExtent: ScrollCacheExtent.pixels(extents.view),
            itemCount: rows.length,
            semanticChildCount: kNoListCount,
            findChildIndexCallback: (key) {
              final host = (key as ValueKey<String>).value;
              final index = rows.indexWhere((row) => row.host == host);
              return index < 0 ? null : index;
            },
            itemBuilder: (context, index) => _SiteRow(
              // A row is its host's, wherever it stands.
              key: ValueKey<String>(rows[index].host),
              groupId: widget.groupId,
              index: index,
              row: rows[index],
              extents: extents,
              onVerify: widget.onVerify,
              onUnsilence: widget.onUnsilence,
              onUpdateBrowser: widget.onUpdateBrowser,
            ),
          ),
          if (extents.scrolls)
            PositionedDirectional(
              start: 0,
              end: 0,
              bottom: 0,
              height: extents.fade,
              child: _Fade(scroll: _scroll, color: tokens.colors.surface3),
            ),
        ],
      ),
    );
  }
}

/// The box's one line for [rows] (the class's "Closed").
String siteChecksLineOf(AppLocalizations l10n, List<SearchCheck> rows) {
  var needYou = 0;
  var cleared = 0;
  var checking = 0;
  var failed = 0;
  for (final row in rows) {
    if (row.state == HostCheckState.opening) {
      return l10n.checksOpening(siteCheckHostOf(row.host));
    }
    if (row.wantsPerson) {
      needYou++;
    } else if (row.state == HostCheckState.cleared) {
      cleared++;
    } else if (row.pending) {
      checking++;
    } else {
      failed++;
    }
  }
  if (checking == rows.length) return l10n.checksCheckingAll(checking);
  return [
    if (needYou > 0) l10n.checksNeedYou(needYou),
    if (cleared > 0) l10n.checksCleared(cleared),
    if (checking > 0) l10n.checksChecking(checking),
    if (failed > 0) l10n.checksFailed(failed),
  ].join(' · ');
}

/// The words a site's row may go through until it cleared, whatever they are
/// at a time ([_mayClear]).
List<String> _wayWords(AppLocalizations l10n) => [
  l10n.searchCheckStateChecking,
  l10n.checkStateNeedsYou,
  l10n.searchCheckStateOpening,
  l10n.checkStateSearchingAgain,
  l10n.checkStateCleared,
];

/// One site's row, as high as its box counts it ([_Extents.heightOfRow]): its
/// texts, heard as one, and its buttons, at its end or under its texts.
class _SiteRow extends StatefulWidget {
  const _SiteRow({
    super.key,
    required this.groupId,
    required this.index,
    required this.row,
    required this.extents,
    required this.onVerify,
    required this.onUnsilence,
    required this.onUpdateBrowser,
  });

  final String groupId;
  final int index;
  final SearchCheck row;
  final _Extents extents;
  final ValueChanged<String> onVerify;
  final ValueChanged<String> onUnsilence;
  final VoidCallback onUpdateBrowser;

  @override
  State<_SiteRow> createState() => _SiteRowState();
}

/// The row that holds focus stays built however far the rows scroll, so the
/// rest of them can be read from its stop.
class _SiteRowState extends State<_SiteRow>
    with AutomaticKeepAliveClientMixin<_SiteRow> {
  bool _focused = false;

  @override
  bool get wantKeepAlive => _focused;

  void _focusChanged(bool focused) {
    _focused = focused;
    updateKeepAlive();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final row = widget.row;
    final extents = widget.extents;
    final tokens = extents.tokens;
    final spacing = tokens.spacing;
    final texts = SizedBox(
      width: extents.textRoomOf(row),
      child: Semantics(
        container: true,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [for (final text in extents.textsOf(row)) text.widget],
        ),
      ),
    );
    final buttons = _buttons();
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      includeSemantics: false,
      onFocusChange: _focusChanged,
      child: SizedBox(
        height: extents.heightOfRow(row),
        child: Padding(
          padding: EdgeInsetsDirectional.fromSTEB(
            spacing.s16,
            _rowRoom,
            extents.rowEnd,
            _rowRoom,
          ),
          child: extents.rowStacks(row)
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Align(
                      alignment: AlignmentDirectional.topStart,
                      heightFactor: 1,
                      child: texts,
                    ),
                    ?buttons,
                  ],
                )
              : Row(
                  children: [
                    texts,
                    if (buttons != null) Expanded(child: buttons),
                  ],
                ),
        ),
      ),
    );
  }

  /// Ask again, then Verify or Update, whichever the row has, or null for none.
  Widget? _buttons() {
    final row = widget.row;
    final verifies = _tries(row);
    if (!row.silenced && !verifies && !row.canUpdate) return null;
    final extents = widget.extents;
    final l10n = extents.l10n;
    final host = siteCheckHostOf(row.host);
    return FocusGroup(
      id: '${widget.groupId}.row-${widget.index}',
      kind: FocusGroupKind.row,
      entry: FocusEntry.first,
      order: 1 + widget.index,
      child: Wrap(
        alignment: WrapAlignment.end,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: extents.buttonGap,
        children: [
          if (row.silenced)
            NfButton(
              label: l10n.checkAskAgain,
              semanticLabel: '${l10n.checkAskAgain}, $host',
              onPressed: () => widget.onUnsilence(row.host),
              style: NfButtonStyle.tonal,
              size: NfButtonSize.s,
              stopId: '${widget.groupId}.ask-${widget.index}',
              order: 0,
            ),
          if (verifies)
            NfButton(
              label: l10n.clearanceVerify,
              semanticLabel: '${l10n.clearanceVerify}, $host',
              onPressed: () => widget.onVerify(row.host),
              style: NfButtonStyle.text,
              size: NfButtonSize.s,
              busy: row.state == HostCheckState.opening,
              spins: false,
              stopId: '${widget.groupId}.${widget.index}',
              order: 1,
            )
          else if (row.canUpdate)
            NfButton(
              label: l10n.checkUpdateWebView,
              onPressed: widget.onUpdateBrowser,
              style: NfButtonStyle.text,
              size: NfButtonSize.s,
              stopId: '${widget.groupId}.${widget.index}',
              order: 1,
            ),
        ],
      ),
    );
  }
}

/// The fade over the last of the rows in view, while more follow.
class _Fade extends StatelessWidget {
  const _Fade({required this.scroll, required this.color});

  final ScrollController scroll;
  final Color color;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: ListenableBuilder(
      listenable: scroll,
      builder: (context, fade) {
        // Not laid out yet, the rows are at their top, with more to follow.
        final position = scroll.hasClients ? scroll.position : null;
        final ends =
            position != null &&
            position.hasContentDimensions &&
            position.pixels > 0 &&
            position.extentAfter <= precisionErrorTolerance;
        return ends ? const SizedBox.shrink() : fade!;
      },
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [color.withValues(alpha: 0), color],
          ),
        ),
      ),
    ),
  );
}

/// What the parts of a box [width] wide take on the page of a context, with
/// [rows] shown, or none for a closed one: worked out from the tokens, the
/// text scale and the texts, before anything is laid out. The box draws each
/// part at what it says here, and [SiteChecksBox.heightOf] gives their sum.
final class _Extents {
  _Extents(
    BuildContext context, {
    required this.width,
    required this.rows,
    required this.names,
  }) : tokens = context.nf,
       l10n = AppLocalizations.of(context)!,
       _texts = _Texts(context),
       _window = MediaQuery.sizeOf(context).height {
    double widthOf(String label, NfButtonStyle style) =>
        NfButton.widthOf(context, label, style: style, size: NfButtonSize.s);
    _headVerify = widthOf(l10n.clearanceVerify, NfButtonStyle.tonal);
    _headAll = widthOf(l10n.checksVerifyAll, NfButtonStyle.tonal);
    headStacks =
        width -
            tokens.spacing.s16 -
            tokens.sizes.fieldIcon -
            2 * tokens.spacing.s12 -
            math.max(_headVerify, _headAll) -
            headGap -
            chevron -
            headEnd <
        _lineEms * _texts.emOf(tokens.typography.label);
    if (rows.isEmpty) return;
    _verify = widthOf(l10n.clearanceVerify, NfButtonStyle.text);
    _ask = widthOf(l10n.checkAskAgain, NfButtonStyle.tonal);
    _update = widthOf(l10n.checkUpdateWebView, NfButtonStyle.text);
  }

  final double width;
  final List<SearchCheck> rows;
  final Map<String, String> names;
  final NfTokens tokens;
  final AppLocalizations l10n;
  final _Texts _texts;
  final double _window;

  /// How wide the header's Verify is, given the room, as Verify and as Verify all.
  late final double _headVerify;
  late final double _headAll;

  /// How wide the header's button is that says [label], one of the two.
  double verifyOf(String label) =>
      label == l10n.checksVerifyAll ? _headAll : _headVerify;

  /// How wide a row's Verify, its Ask again and its Update are, given the room.
  double _verify = 0;
  double _ask = 0;
  double _update = 0;

  bool get _tv => tokens.device == DeviceClass.tv;

  /// How high the box is.
  late final double height = head + (rows.isEmpty ? 0 : view);

  /// Whether the header's Verify and its chevron stand under its line.
  late final bool headStacks;

  /// The room between the header's Verify and its chevron's box, and after that,
  /// which off a TV is as large as a touch target.
  double get headGap => _tv ? tokens.spacing.tvControlGap : 0;
  double get headEnd => _tv ? tokens.spacing.s12 : 6;

  /// How high the header is: two lines of its text
  /// whatever it says, and what stands beside them or under them.
  late final double head = () {
    final text = 2 * _texts.lineOf(tokens.typography.label);
    return math.max(
      _closedHeight,
      (headStacks ? text + controls : math.max(text, controls)) +
          2 * tokens.spacing.s4,
    );
  }();

  /// How high the line of the header's Verify and its chevron is.
  double get controls => math.max(_button, chevron);

  /// How high a small button's box is: on touch, its target.
  double get _button => switch (tokens.device) {
    DeviceClass.phone || DeviceClass.tablet => math.max(
      tokens.sizes.buttonS,
      tokens.sizes.touchTarget,
    ),
    DeviceClass.desktop || DeviceClass.tv => tokens.sizes.buttonS,
  };

  /// How wide the chevron's box is: as wide as a target, but on a TV.
  double get chevron => _tv
      ? tokens.sizes.buttonS
      : math.max(tokens.sizes.buttonS, tokens.sizes.touchTarget);

  /// The most the rows take of the page, past which they scroll.
  double get _most => _window * _mostOfWindow;

  /// How high the rows' view is, and whether they are longer than it.
  late final double view = _view.height;
  late final bool scrolls = _view.scrolls;

  /// Read as far as the view goes: the rows after it are measured as they
  /// are built.
  late final ({double height, bool scrolls}) _view = () {
    var sum = 0.0;
    for (final row in rows) {
      sum += heightOfRow(row);
      if (sum > _most) return (height: _most, scrolls: true);
    }
    return (height: sum, scrolls: false);
  }();

  /// How high the fade over the rows' end is: the board's 40 dp, its 40 px on
  /// a TV, and never most of the view.
  double get fade => math.min(_tv ? 20 : 40, view / 3);

  /// The room between a row's two buttons, and after them.
  double get buttonGap => _tv ? tokens.spacing.tvControlGap : tokens.spacing.s4;
  double get rowEnd => _tv ? tokens.spacing.s12 : tokens.spacing.s8;

  /// The room a row has between its paddings.
  double get _rowRoomAcross => math.max(0, width - tokens.spacing.s16 - rowEnd);

  /// How wide [row]'s buttons are in one line: its Ask again, and its Verify
  /// for as long as it may have one, or its Update.
  double _buttonsOf(SearchCheck row) {
    final last = switch (row) {
      _ when _mayClear(row) => _verify,
      SearchCheck(canUpdate: true) => _update,
      _ => 0.0,
    };
    return (row.silenced ? _ask : 0) +
        (row.silenced && last > 0 ? buttonGap : 0) +
        last;
  }

  /// Whether [row]'s buttons stand under its texts.
  bool rowStacks(SearchCheck row) {
    final buttons = _buttonsOf(row);
    return buttons > 0 &&
        _rowRoomAcross - buttons - tokens.spacing.s12 <
            _textEms * _texts.emOf(tokens.typography.caption);
  }

  /// How wide [row]'s texts may be.
  double textRoomOf(SearchCheck row) {
    final buttons = _buttonsOf(row);
    return buttons == 0 || rowStacks(row)
        ? _rowRoomAcross
        : _rowRoomAcross - buttons - tokens.spacing.s12;
  }

  /// Where the check of [row]'s site stands, in words.
  String _wordsOf(SearchCheck row) => siteCheckText(
    l10n,
    row.state,
    elsewhere: row.elsewhere,
    searchingAgain: row.searchingAgain,
    canUpdate: row.canUpdate,
  );

  /// [row]'s texts, top to bottom: its host, whom its check names, its state,
  /// and the note of a silenced one.
  List<_Text> textsOf(SearchCheck row) {
    final colors = tokens.colors;
    final caption = tokens.typography.caption.copyWith(color: colors.text2);
    final named = [
      for (final MapEntry(key: id, value: name) in names.entries)
        if (row.sectionIds.contains(id)) name,
      if (row.nameless) l10n.checkCloudStreamExtension,
    ];
    return [
      _Text(
        siteCheckHostOf(row.host),
        tokens.typography.label.copyWith(
          color: colors.text1,
          fontWeight: FontWeight.w600,
        ),
        maxLines: 2,
        after: switch (row.movedFrom) {
          null => null,
          final from => TextSpan(
            text: ' · ${l10n.checkMovedFrom(siteCheckHostOf(from))}',
            style: TextStyle(
              color: colors.text2,
              fontWeight: caption.fontWeight,
            ),
          ),
        },
      ),
      if (named.isNotEmpty)
        _Text(namesInARow(l10n, named), caption, maxLines: 2),
      _Text(_wordsOf(row), caption),
      if (row.silenced)
        _Text(l10n.checkQuietNote, caption.copyWith(color: colors.text3)),
    ];
  }

  /// How high [row] is.
  double heightOfRow(SearchCheck row) => _heights[row] ??= () {
    final room = textRoomOf(row);
    var texts = 0.0;
    for (final text in textsOf(row)) {
      texts += _texts.heightOf(text, room);
    }
    if (_mayClear(row)) {
      // The words on the way to a clear, at the most lines any of them takes.
      final caption = tokens.typography.caption;
      final now = _texts.heightOf(_Text(_wordsOf(row), caption), room);
      var most = now;
      for (final words in _wayWords(l10n)) {
        most = math.max(most, _texts.heightOf(_Text(words, caption), room));
      }
      texts += most - now;
    }
    final buttons = _buttonsOf(row);
    final beside = buttons == 0
        ? 0.0
        : row.silenced &&
              (_mayClear(row) || row.canUpdate) &&
              buttons > _rowRoomAcross
        // Too wide for one line together: one under the other.
        ? 2 * _button
        : _button;
    return 2 * _rowRoom +
        (rowStacks(row) ? texts + beside : math.max(texts, beside));
  }();
  final _heights = <SearchCheck, double>{};

  /// How high one line of a row's texts is.
  double get lineOfText => _texts.lineOf(tokens.typography.label);

  /// Where the row at [index] starts in the rows' scroll; past the last, where
  /// they end.
  double topOf(int index) {
    var top = 0.0;
    for (final row in rows.take(index)) {
      top += heightOfRow(row);
    }
    return top;
  }

  /// The row that lies at [offset] in the rows' scroll: the first at least,
  /// and the last at most.
  int rowAt(double offset) {
    var bottom = 0.0;
    for (final (index, row) in rows.indexed) {
      bottom += heightOfRow(row);
      if (offset < bottom) return index;
    }
    return rows.length - 1;
  }
}

/// One text of a row: [text] in [style], cut after [maxLines], with [after] on
/// its line in a style of its own.
@immutable
final class _Text {
  const _Text(this.text, this.style, {this.maxLines, this.after});

  final String text;
  final TextStyle style;
  final int? maxLines;
  final TextSpan? after;

  Widget get widget => after == null
      ? Text(text, maxLines: maxLines, overflow: _overflow, style: style)
      : Text.rich(
          TextSpan(text: text, children: [after!]),
          maxLines: maxLines,
          overflow: _overflow,
          style: style,
        );

  TextOverflow? get _overflow =>
      maxLines == null ? null : TextOverflow.ellipsis;
}

/// How high the texts of a page are, as a `Text` of each sets it on the page
/// of a context: on the default text style, bold where the platform asks for
/// bold text, with the platform's spacing overrides, at the page's text scale,
/// in its direction and locale (the kit's `nfLabelWidthOf`, for a text of more
/// than one line).
final class _Texts {
  _Texts(BuildContext context)
    : _defaults = DefaultTextStyle.of(context),
      _behavior = DefaultTextHeightBehavior.maybeOf(context),
      _scaler = MediaQuery.textScalerOf(context),
      _direction = Directionality.of(context),
      _locale = Localizations.maybeLocaleOf(context),
      _bold = MediaQuery.boldTextOf(context),
      _spacing = TextStyle(
        height: MediaQuery.maybeLineHeightScaleFactorOverrideOf(context),
        letterSpacing: MediaQuery.maybeLetterSpacingOverrideOf(context),
        wordSpacing: MediaQuery.maybeWordSpacingOverrideOf(context),
      );

  final DefaultTextStyle _defaults;
  final TextHeightBehavior? _behavior;
  final TextScaler _scaler;
  final TextDirection _direction;
  final Locale? _locale;
  final bool _bold;
  final TextStyle _spacing;

  final _heights =
      <(String, String?, double?, FontWeight?, int?, double), double>{};

  /// One em of [style].
  double emOf(TextStyle style) => _scaler.scale(style.fontSize!);

  /// One line of [style].
  double lineOf(TextStyle style) => scaledLineHeight(_scaler, style);

  /// How high [text] is, [width] wide at most.
  double heightOf(_Text text, double width) =>
      _heights[(
        text.text,
        text.after?.text,
        text.style.fontSize,
        text.style.fontWeight,
        text.maxLines,
        width,
      )] ??= () {
        var style = _defaults.style.merge(text.style);
        if (_bold) {
          style = style.merge(const TextStyle(fontWeight: FontWeight.bold));
        }
        final painter = TextPainter(
          text: TextSpan(
            text: text.text,
            style: style.merge(_spacing),
            children: [
              if (text.after case final after?)
                TextSpan(text: after.text, style: after.style?.merge(_spacing)),
            ],
          ),
          textDirection: _direction,
          textScaler: _scaler,
          maxLines: text.maxLines,
          ellipsis: text.maxLines == null ? null : '\u2026',
          locale: _locale,
          textWidthBasis: _defaults.textWidthBasis,
          textHeightBehavior: _defaults.textHeightBehavior ?? _behavior,
        )..layout(maxWidth: width);
        final height = painter.height;
        painter.dispose();
        return height;
      }();
}
