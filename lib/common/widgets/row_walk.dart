import 'dart:math' as math;

import 'package:flutter/rendering.dart' show RenderSliverFixedExtentBoxAdaptor;
import 'package:flutter/services.dart'
    show HardwareKeyboard, KeyEvent, KeyUpEvent, LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        FocusEngine,
        FocusEntry,
        FocusGroupKind,
        NfContext,
        RevealPolicy,
        afterFrameFocus,
        tvPx;
import 'package:skystream/common/widgets/focus_follow.dart' show stopIdOf;
import 'package:skystream/common/widgets/row_list.dart';

/// Where a row after row 1 puts its slot's top on a TV: the browse keyline,
/// the board's 96 px (AA §4.2).
final double _keyline = tvPx(96);

/// How far row 1 stays from a TV's top and foot: the safe area's 54 px.
final double _safeArea = tvPx(54);

/// Where a row of Home's or Explore's puts itself as focus enters its band on
/// a TV (plan 3E, Ruling 3E-14, M21; plan 3F, Ruling 3F-19; plan 3S, decision
/// 13; AA §4.2): the page's row 1 scrolls the page by the least that shows the
/// row whole inside the safe area, so the hero stays in view and rotating, and a
/// later row puts its slot, the row gap at its top included, on the browse
/// keyline. Off a TV the kit reads both as centring what is clipped. A row that
/// isn't built is brought to the same place ([RowWalk.enterRow]).
RevealPolicy rowRevealOf({required bool rowOne}) => rowOne
    ? RevealPolicy.nearPageStart(_safeArea)
    : RevealPolicy.browseKeyline(_keyline);

/// How the arrows go through a row of Home's or Explore's on the layout of
/// [context], its heading and its cards: the kind and the entry of its band.
///
/// Off a TV they go as the row looks. The heading, which opens the row's page,
/// stands over the cards: Down goes from it to them and from them to the next
/// row's heading, and Up back the same way, as in Search. A press enters the row
/// at what lies nearest, which from below is its cards.
///
/// The band goes by order, so its rail says that the heading is first
/// ([kRowHeadingOrder]).
///
/// A TV's heading is no stop, and Up and Down leave the row ([RowWalk]).
({FocusGroupKind kind, FocusEntry entry}) rowGroupOf(BuildContext context) =>
    context.nf.device == DeviceClass.tv
    ? (kind: FocusGroupKind.band, entry: FocusEntry.first)
    : (kind: FocusGroupKind.list, entry: FocusEntry.nearest);

/// The place of a row's heading in its band (`NfRail.headingOrder`): before the cards,
/// however late it becomes a stop. As a row lands on its skeletons, or as its cards no
/// longer fit a window that got narrower, the cards' group is there first.
const int kRowHeadingOrder = 0;

/// A row of a page that builds its rows as they come near the view: the [id]
/// its band, `<id>.band`, and its stops, `<id>.<k>`, are named by; its place,
/// [index] in the list keyed [list], one of fixed extents or a [SliverRowList];
/// and whether it is the page's row 1 ([rowRevealOf]).
typedef WalkedRow = ({String id, GlobalKey list, int index, bool rowOne});

/// Up and Down on a TV through the bands of a page whose rows are built as
/// they come near the view: Home's and Explore's one rule (plan 3S, Task
/// 3S-1b; plan 3E, Rulings 3E-24, 3E-69 and 3E-70; plan 3F, Rulings 3F-19,
/// 3F-41, 3F-45 and 3F-47, R1; plan 3H, Ruling 3H-21).
///
/// The focus engine moves among the stops that are built. TV-low builds no
/// row past its view (plan 3E's lever 1), and a 4 GB TV a little past it, so
/// the row a press goes to may have no stop yet: below a skeleton or past
/// rows that hold none, near the end of a glide up, and wherever a held key
/// outruns the frames that build the rows. The engine would then leave focus
/// where it was, or take an Up on to a band above that is built.
///
/// So the page hears the keys round each of its bands ([walk]), numbered top
/// down as it likes, and says of them what the rule asks: which comes next
/// with a stop, from its state ([bandAfter]); which are rows, and where they
/// lie ([rowAt]); and the focus group of any other ([groupAt]). A press whose
/// next band is a row the page hasn't built brings that row to where its
/// reveal puts it, which builds it, and the engine enters it once a frame has
/// ([enterRow]). Every other press is the engine's, and glides.
///
/// **A held key counts every press.** The rule keeps the row it is entering
/// until focus lands there. A key that goes down meanwhile drops the engine's
/// entry and would reach the stop it left, so an Up or a Down is taken from
/// the row being entered instead: the band it goes to is then entered here,
/// built or not, and with none that way the entry is asked again. A Left, a
/// Right or an OK goes to the stop still focused, which is accepted (Ruling
/// 3F-80, M1).
mixin RowWalk<T extends StatefulWidget> on State<T> {
  /// The row that an entry asked for by the rule waits to enter, its band and
  /// its id, with what had focus when it was asked and how many keys had gone
  /// down (`FocusEngineController.keyDowns`); null when none was asked since the
  /// last press ([_stillEntering]).
  ({int band, String id, FocusNode? from, int keys})? _entering;

  /// The first band after the band [from] that holds a stop, [step] down the
  /// page (1) or up it (-1), or null when none does. Read from the page's
  /// state, never from what the page has built.
  int? bandAfter(int from, int step);

  /// The row that the band [band] is, or null for a band the page always
  /// builds.
  WalkedRow? rowAt(int band);

  /// The focus group of the band [band], which [rowAt] gives no row for.
  String groupAt(int band);

  /// Up or Down on a TV from the band [from], as [RowWalk] says.
  ///
  /// Up from a band that is no row is the engine's, or the band's own; and so
  /// is an arrow with a modifier, which steers nothing.
  KeyEventResult walk(KeyEvent event, {required int from}) {
    final keyboard = HardwareKeyboard.instance;
    if (event is KeyUpEvent ||
        keyboard.isControlPressed ||
        keyboard.isAltPressed ||
        keyboard.isMetaPressed ||
        keyboard.isShiftPressed ||
        !mounted) {
      return KeyEventResult.ignored;
    }
    final step = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowDown => 1,
      LogicalKeyboardKey.arrowUp => -1,
      _ => null,
    };
    if (step == null) return KeyEventResult.ignored;
    final entering = _stillEntering();
    final at = entering ?? from;
    if (step < 0 && rowAt(at) == null) return KeyEventResult.ignored;
    final target = bandAfter(at, step);
    if (target == null) {
      // No band that way holds a stop: focus stays, and an entry still
      // waiting goes on waiting.
      if (entering == null) return KeyEventResult.ignored;
      _requestEntry(entering);
      return KeyEventResult.handled;
    }
    if (enterRow(target)) return KeyEventResult.handled;
    if (entering == null) return KeyEventResult.ignored;
    _requestEntry(target);
    return KeyEventResult.handled;
  }

  /// Enters the band [band] when it is a row the page hasn't built, and says
  /// whether it did.
  ///
  /// The row is built when its index lies between its list's first and last
  /// built child; then it is the engine's to enter. Else the page jumps to
  /// where [rowRevealOf] would put it, which builds it: row 1 by the least that
  /// shows it whole, a later row with its slot on the keyline, as the engine
  /// reveals the outermost box between the page's view and the stop that is no
  /// longer than the view, the list's child. The engine enters the row's band
  /// once a frame has built it, on its remembered card, else its first, and
  /// reveals it with a jump, which moves nothing more (`requestEntry`). So a TV
  /// whose cache holds the row lands on the same card, with the page in the same
  /// place (Ruling 3E-71).
  ///
  /// The page's end can be an older one: a list that only grew past the view, as
  /// from its skeleton's rows to the ones that landed, isn't laid out again until
  /// the page scrolls, and a row that the page's state has may not have reached
  /// the list yet. The jump then goes as far as the page does, has the list laid
  /// out, and is made again after that frame, once, if the page still has the
  /// row there.
  bool enterRow(int band) => _bring(band, again: true);

  /// [enterRow]; with [again] false, the jump it makes again.
  bool _bring(int band, {required bool again}) {
    final row = rowAt(band);
    final listContext = row?.list.currentContext;
    final list = listContext?.findRenderObject();
    final position = listContext
        ?.findAncestorStateOfType<ScrollableState>()
        ?.position;
    if (row == null ||
        list is! RenderSliverFixedExtentBoxAdaptor ||
        position == null ||
        !position.hasPixels ||
        !position.hasContentDimensions) {
      return false;
    }
    final first = list.firstChild;
    final last = list.lastChild;
    if (first != null &&
        last != null &&
        list.indexOf(first) <= row.index &&
        row.index <= list.indexOf(last)) {
      return false;
    }
    final rows =
        (listContext!.widget as SliverMultiBoxAdaptorWidget)
            .delegate
            .estimatedChildCount ??
        0;
    final view = position.viewportDimension;
    final top = _topIn(list, row.index);
    final place = row.rowOne
        ? math.min(
            top - _safeArea,
            _topIn(list, row.index + 1) + _safeArea - view,
          )
        : top - _keyline;
    final end = position.maxScrollExtent;
    position.jumpTo(math.min(math.max(place, position.minScrollExtent), end));
    _requestEntry(band);
    final short =
        row.index >= rows || (place > end && _topIn(list, rows) - view > end);
    if (short && again) {
      list.markNeedsLayout();
      final entering = _entering;
      afterFrameFocus(() {
        if (mounted &&
            _entering == entering &&
            FocusEngine.of(context).keyDowns == entering?.keys &&
            bandAfter(band - 1, 1) == band) {
          _bring(band, again: false);
        }
      }, requestFrame: true);
    }
    return true;
  }

  /// Enters the band [band], whether the page has built it or not, on its
  /// remembered stop, else its first: with the page where its reveal puts it, in
  /// one jump, or with nothing moved when it is there already.
  void enterBand(int band) {
    if (!enterRow(band)) _requestEntry(band);
  }

  /// The band of the row that waits to be entered, asked for by the rule or by
  /// [enterBand], or null when none waits, or no longer does: where the page is
  /// on its way to, so what it keeps in its place as its rows change.
  int? get enteringBand {
    final entering = _entering;
    return entering != null &&
            mounted &&
            rowAt(entering.band)?.id == entering.id &&
            FocusManager.instance.primaryFocus == entering.from &&
            FocusEngine.of(context).keyDowns == entering.keys
        ? entering.band
        : null;
  }

  /// Asks the engine to enter the band [band]
  /// (`FocusEngineController.requestEntry`), now when a stop under it can take
  /// focus, else once a frame has built one, and notes a row as the one being
  /// entered.
  void _requestEntry(int band) {
    final engine = FocusEngine.of(context);
    final row = rowAt(band);
    final from = FocusManager.instance.primaryFocus;
    engine.requestEntry(row == null ? groupAt(band) : '${row.id}.band');
    _entering = row == null
        ? null
        : (band: band, id: row.id, from: from, keys: engine.keyDowns);
  }

  /// The band of the row that the entry asked last still waits to enter, or
  /// null; read once, by the press after the one that asked.
  ///
  /// It waits while the page still has that row there with a stop in it, focus
  /// is still where it was when the entry was asked, and no key but this one has
  /// gone down since. Focus elsewhere means that it has landed, or that the page
  /// or the recovery has moved it, as when rows went; and a key repeat never
  /// drops an entry, but any other key that went down, OK or Back among them,
  /// dropped it. In each of these the press counts from the stop with focus.
  int? _stillEntering() {
    final entering = _entering;
    _entering = null;
    if (entering == null ||
        rowAt(entering.band)?.id != entering.id ||
        bandAfter(entering.band - 1, 1) != entering.band ||
        FocusManager.instance.primaryFocus != entering.from ||
        FocusEngine.of(context).keyDowns > entering.keys + 1) {
      return null;
    }
    // Asked from a stop of the row itself, as there and back in one frame.
    final focused = stopIdOf(entering.from);
    return focused != null && focused.startsWith('${entering.id}.')
        ? null
        : entering.band;
  }
}

/// Where the row [index] of [list] starts on its page: the list's end for the
/// number of its rows. A [SliverRowList] knows the place of each of its rows,
/// and those of any other list are all as high as each other.
double _topIn(RenderSliverFixedExtentBoxAdaptor list, int index) =>
    list.constraints.precedingScrollExtent +
    switch (list) {
      RenderSliverRowList() => list.topOf(index),
      _ => index * list.itemExtent!,
    };
