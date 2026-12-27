import 'dart:async' show Timer, unawaited;
import 'dart:math' as math;
import 'dart:ui'
    show Canvas, Color, Offset, Paint, Rect, Size, TextBaseline, TextDirection;

import 'package:flutter/foundation.dart'
    show
        ValueChanged,
        ValueListenable,
        VoidCallback,
        clampDouble,
        immutable,
        precisionErrorTolerance;
import 'package:flutter/gestures.dart'
    show
        GestureBinding,
        PointerDeviceKind,
        PointerScrollEvent,
        PointerSignalEvent;
import 'package:flutter/painting.dart'
    show
        Border,
        BorderRadius,
        BoxDecoration,
        BoxShape,
        EdgeInsetsDirectional,
        FontWeight,
        LinearGradient,
        StadiumBorder,
        TextOverflow,
        TextScaler,
        TextStyle;
import 'package:flutter/rendering.dart'
    show
        BoxConstraints,
        BoxHitTestResult,
        ChildLayoutHelper,
        ChildLayouter,
        ContainerBoxParentData,
        ContainerRenderObjectMixin,
        PaintingContext,
        RenderAbstractViewport,
        RenderBox,
        RenderBoxContainerDefaultsMixin,
        RenderProxyBox;
import 'package:flutter/services.dart'
    show
        HardwareKeyboard,
        KeyDownEvent,
        KeyEvent,
        KeyRepeatEvent,
        LogicalKeyboardKey;
import 'package:flutter/widgets.dart'
    show
        Alignment,
        AlignmentDirectional,
        AppLifecycleState,
        Axis,
        AxisDirection,
        BuildContext,
        Center,
        Curves,
        CustomPaint,
        CustomPainter,
        DecoratedBox,
        Directionality,
        Flexible,
        Focus,
        GlobalKey,
        Icon,
        KeyEventResult,
        KeyedSubtree,
        LayoutBuilder,
        Listener,
        MainAxisAlignment,
        MainAxisSize,
        MediaQuery,
        MultiChildRenderObjectWidget,
        NotificationListener,
        Padding,
        Positioned,
        PositionedDirectional,
        Row,
        ScrollController,
        ScrollMetricsNotification,
        Semantics,
        SingleChildRenderObjectWidget,
        SingleChildScrollView,
        SizedBox,
        Stack,
        State,
        StatefulWidget,
        StatelessWidget,
        Text,
        TickerMode,
        TickerModeData,
        ValueKey,
        Widget,
        WidgetsBinding,
        WidgetsBindingObserver;

import '../../adaptive/adaptive_types.dart' show DeviceClass;
import '../../focus/focus_group.dart' show FocusGroup, FocusGroupKind;
import '../../input/input_modality.dart' show InputModality;
import '../../input/shortcut_modifiers.dart' show shortcutModifierHeld;
import '../../tokens/nf_colors.dart' show NfColors;
import '../../tokens/nf_motion.dart' show NfMotion;
import '../../tokens/nf_sizes.dart' show NfSizes;
import '../../tokens/nf_tokens.dart' show NfContext, NfTokens;
import '../../tokens/nf_type.dart' show lineStrut, scaledLineHeight;
import '../../tokens/nf_units.dart' show tvPx;
import '../icons/nf_icons.dart' show NfIcons;
import '../interaction/nf_interactive.dart'
    show NfInteractionKind, NfInteractionState, NfInteractive;
import '../interaction/nf_touch_target.dart' show NfTouchTarget;
import '../text/nf_label_line.dart'
    show NfLabelLine, nfLabelLineOf, nfLabelLineWidth;
import '../text/nf_label_width.dart' show nfLabelWidthOf;
import '../text/nf_letters_feet.dart' show NfLettersFeet;
import 'nf_count_badge.dart' show NfCountBadge;

/// The key of the box that paints a tab's or a segment's fill: the part the
/// kit's test probes read (`surfaceColor`).
const ValueKey<String> _surfaceKey = ValueKey<String>('nf.surface');

/// The key of the outline round the segments, which tests read.
const ValueKey<String> _pillKey = ValueKey<String>('nf.pill');

/// The key of the line under the selected one of [NfTabsStyle.lined], which tests
/// read.
const ValueKey<String> _lineKey = ValueKey<String>('nf.tab.line');

/// How far a tab's label lies from its start and its end (Ruling 3C-20): 16
/// dp, and on a TV `tvPx(24)`, as the picker pill is padded for the same
/// words (Ruling 3C-48).
const double _tabReach = 16;

/// The least that it lies there in tabs that [NfTabs.tightens].
const double _leastReach = 8;

/// How big a tab's dot is (M2): 6 dp across, on a TV too, the board's 12 px.
const double _dot = 6;

/// How far the dot lies from the label (M2): 6 dp, and on a TV `tvPx(10)`.
const double _dotGap = 6;

/// How much room a label may lack and still be drawn whole: under a dp, which
/// nobody sees it take from the tab's padding.
const double _labelSlack = 1;

/// What the check of the selected segment takes, with its gap to the label.
double _checkRoom(NfSizes sizes) => sizes.check + sizes.chipGap;

/// How long focus rests on a TV's tab before the tab is selected (IX-15;
/// Ruling 3C-20).
const Duration _restDelay = Duration(milliseconds: 150);

/// How an [NfTabs] draws its choices, and how a TV selects one (Ruling 3C-20).
enum NfTabsStyle {
  /// A row of tabs: the selected one on a capsule of the accent at 16 %, a
  /// count after a label that has one. On a TV focus that rests on a tab for
  /// 150 ms selects it, and OK or Down chooses it and enters its content
  /// (IX-15): the tabs of Explore's filters (R3-45) and of Library.
  tabs,

  /// One outlined pill of segments, the selected one filled, with a check. On
  /// a TV only OK selects one, never focus that rests on it, since a switch
  /// reloads the page (R3-44): Explore's mode control.
  segmented,

  /// Words side by side, the selected one bright and with a line under it, and no
  /// capsule: the tabs of a panel over a film, which has to be quiet. A TV selects
  /// one as it does in [tabs], and its focus is the same white capsule.
  /// [NfLinedTabs] has their measures.
  lined,
}

/// The measures of the tabs in [NfTabsStyle.lined], for whoever stands something in
/// line with their words, or draws them where there are no widgets.
abstract final class NfLinedTabs {
  /// How high a tab is at the normal text size: 44 dp, and 34 on a TV.
  static double heightOn(DeviceClass device) =>
      device == DeviceClass.tv ? tvPx(68) : 44;

  /// How far a word lies from its tab's start and end, which is half of the room
  /// between two words: 10 dp, and 9 on a TV.
  static double reachOn(DeviceClass device) =>
      device == DeviceClass.tv ? tvPx(18) : 10;

  /// The least that it lies there in tabs that [NfTabs.tightens].
  static const double leastReach = 5;

  /// How the words are set in a [room] that they are to stand in: how large, and how
  /// far they lie from the ends of their tabs.
  ///
  /// That is [reachOn], or as much less as it takes, down to [leastReach]. Where that
  /// isn't enough they scroll, and it is [reachOn] too, unless the room would end
  /// between two words then, or just within one: closer ones bring that word in, so
  /// that it is seen to go on. So they do round a word that takes most of the room,
  /// and where it would still leave nothing to be seen of the ones beside it they are
  /// all smaller than their own [size], down to [least].
  ///
  /// [wordsAt] is how wide they are in a size, and [leastWide] how wide a tab is at
  /// the least. The first word stays where it was, in line with what stands under it:
  /// what its tab gives up lies ahead of the row.
  static ({double size, double reach}) setIn(
    double room, {
    required DeviceClass device,
    required double size,
    required double least,
    required List<double> Function(double size) wordsAt,
    double leastWide = 0,
  }) {
    final widestThatShowsMore = room - 2 * (2 * leastReach + _leastShown);
    var set = size;
    while (true) {
      final words = wordsAt(set);
      final reach = _reachOfAll(room, device, words, leastWide);
      if (reach != null) return (size: set, reach: reach);
      final widest = words.fold(0.0, math.max);
      if (widest <= widestThatShowsMore || set <= least) {
        return (size: set, reach: _reachOfSome(room, device, words, leastWide));
      }
      // Half a point at a time, from about where it will do.
      final about =
          (2 * set * widestThatShowsMore / widest).floorToDouble() / 2;
      set = math.max(least, math.min(set - .5, about));
    }
  }

  /// The reach with which all of [words] stand in the [room], or null.
  static double? _reachOfAll(
    double room,
    DeviceClass device,
    List<double> words,
    double leastWide,
  ) {
    final most = reachOn(device);
    for (var reach = most; reach >= leastReach; reach -= .5) {
      final all = words
          .map((word) => math.max(leastWide, word + 2 * reach))
          .fold(most - reach, (sum, width) => sum + width);
      if (all <= room) return reach;
    }
    return null;
  }

  /// The reach of [words] that scroll in the [room].
  static double _reachOfSome(
    double room,
    DeviceClass device,
    List<double> words,
    double leastWide,
  ) {
    final most = reachOn(device);
    // With the widest one in the middle, as much of the next as says that it goes on.
    final beside = (room - words.fold(0.0, math.max)) / 2 - _leastShown;
    final usual = clampDouble(beside.floorToDouble() / 2, leastReach, most);
    for (var reach = usual; reach >= leastReach; reach -= .5) {
      var tab = most - reach;
      for (final word in words) {
        final wide = math.max(leastWide, word + 2 * reach);
        final shown = room - tab - (wide - word) / 2;
        if (shown < word) {
          if (shown >= _leastShown) return reach;
          break;
        }
        tab += wide;
      }
    }
    return usual;
  }

  /// How much of a word at the edge says that it goes on: a letter or two that
  /// [fadeIn] leaves to be read.
  static const double _leastShown = 24;

  /// How a row that scrolls fades out at an edge of its place, which is [room] wide,
  /// where [hidden] of it lies past that edge: over how much of the place, and how
  /// much of the last letter's edge the ground covers, 0 to 1.
  ///
  /// All that a tab has at its end is [reach] of nothing, so the ground covers the
  /// edge whole as soon as a letter is cut there, and nothing is dimmed at the end of
  /// the row. The [chosen] tab's word, so wide, stands in the middle of the place or
  /// nearer to an end of the row: no fade reaches it.
  static ({double wide, double cover}) fadeIn(
    double room, {
    required DeviceClass device,
    required double hidden,
    required double chosen,
    required double reach,
  }) => (
    wide: clampDouble(
      (room - chosen) / 2,
      0,
      device == DeviceClass.tv ? tvPx(72) : 40,
    ),
    cover: clampDouble(hidden / reach, 0, 1),
  );

  /// How high the line is, and how far above its tab's lower edge.
  static const double line = 2;
  static const double underLine = 4;

  /// The words' style, without a weight and a colour of their own: 600 and text-1
  /// for the selected tab, 500 and text-2 for the others.
  static TextStyle styleOf(NfTokens tokens) => tokens.typography.label.copyWith(
    fontSize: tokens.device == DeviceClass.tv ? tvPx(28) : 15,
  );

  /// The least size of words whose own is [size], for [setIn]: with large text as it
  /// is at 100 %, as every label of the kit that has to stand whole.
  static double leastSize(double size, TextScaler scaler) =>
      size * math.min(1, size / scaler.scale(size));
}

/// One choice of an [NfTabs]: what it says and, for a tab, a count and a dot.
@immutable
class NfTab {
  /// A tab that says [label], with a dot after it when [dotLabel] is not null,
  /// and [count] when that is not.
  const NfTab({
    required this.id,
    required this.label,
    this.count,
    this.dotLabel,
  }) : assert(dotLabel != '', "a tab's dot says something: null is for none");

  /// The tab's id: what [NfTabs.selected] names and [NfTabs.onSelected] is
  /// called with, and the end of its stop's id, `'<tabs id>.<id>'`. Unique
  /// among the tabs of one [NfTabs].
  final String id;

  /// What the tab says. It is a parameter because the kit holds no strings.
  final String label;

  /// What the tab counts, 0 or more, shown after its label as an
  /// `NfCountBadge`, or null for no count: Library's downloads (AA §6.5). The
  /// segmented style draws no count.
  final int? count;

  /// What a dot after the label says, or null, the default, for no dot: the tab
  /// holds something a person set, "filter set" on Genre in Explore's filters
  /// (M2). The dot is for the eye and these words for a screen reader, which
  /// hears them after the label, so there is no dot without them. They are a
  /// parameter because the kit holds no strings. The segmented style draws no
  /// dot and says none.
  final String? dotLabel;
}

/// Tabs, or segments, of Nightfall (Ruling 3C-20; IX-15, R3-44, R3-45): a
/// choice of one among a few, such as Library's Downloads and Bookmarks,
/// Explore's filters or Explore's modes.
///
/// The caller keeps the selection: [selected] names the selected tab, and
/// [onSelected] asks for another, which the caller selects by building the
/// tabs again with it.
///
/// ## Focus
///
/// The tabs are one `FocusGroup` of [FocusGroupKind.tabs], [id], whose stops
/// are `'<id>.<tab id>'`, one a tab, in their order. For Tab and Shift+Tab the
/// group is one stop, entered on the selected tab, and focus that comes in
/// from outside by an arrow lands there too. Inside it the arrows walk the
/// tabs in start and end terms, from the right in right-to-left text. At the
/// last tab the end direction keeps focus, unless [leavesAtEnd]: then it
/// leaves the tabs for the group around them, as a header goes on from its
/// last segment to the button beside them (`FocusGroup.leavesAtEnd`).
///
/// Each tab is an `NfInteractive` of the row kind: off a TV a keyboard rings it
/// with the inset ring and the 10 % layer, and a pointer lays the hover and
/// press layers on it; on a TV it fills white with black content while it has
/// focus, with no ring and no scale (AA §2; IX-11).
///
/// ## Selecting
///
/// - **On a TV, in the [NfTabsStyle.tabs] style and the [NfTabsStyle.lined]
///   one,** focus that rests on a tab
///   for 150 ms selects it (IX-15). One one-shot timer is armed as focus
///   reaches a tab that is not the selected one, and cancelled as focus moves
///   on, so focus that moves on within 150 ms selects nothing and leaves no
///   timer behind. OK chooses the tab: it selects it at once and then calls
///   [onEnter]. Down, when [onEnter] is given, chooses the tab as OK does,
///   within the 150 ms too, so the content entered is always that of the tab
///   focus is on; with no [onEnter], Down is the focus engine's, the content
///   below, and selects nothing.
/// - **On a TV, in the [NfTabsStyle.segmented] style,** only OK selects a
///   segment (R3-44). Focus that rests on one selects nothing, and Down is the
///   engine's.
/// - **Off a TV,** a tap, a click or an activation key selects a tab, and focus
///   alone never does.
///
/// A tab that is selected already is not selected again: [onSelected] is
/// called only for another tab, and a press on the selected one is
/// [onReselected]'s. The rest's wait is a timer, not a motion, so
/// Reduce Motion keeps it. It waits while the tabs are off show: while their
/// `TickerMode` is off, as on a page kept under another, and while the app is
/// in the background, in any state but `resumed` (OV3 §4.4, rule 6). When they
/// show again, a tab that focus is still on gets a fresh 150 ms, so it is
/// selected after a page comes back or the app resumes.
///
/// ## Look
///
/// **Tabs** lie side by side, each `NfSizes.buttonM` high (40 dp, and 30 on a
/// TV) and padded 16 dp at its start and its end (`tvPx(24)`, 12 dp, on a TV).
/// The label is one line of the type ramp's `label`. The selected tab lies on
/// a capsule of `NfColors.accentSoft`, the accent at 16 %, with its label at
/// 600 in text-1; the others are bare, at 500 in text-2 (AA §1.1). A tab's
/// [NfTab.count] is an `NfCountBadge`, `NfSizes.chipGap` after the label; on
/// the white of a TV's focus it is drawn on white, black with text-1 digits,
/// since the accent would vanish there (1C Ruling 100). A tab with an
/// [NfTab.dotLabel] has a dot of the accent 6 dp after its label (`tvPx(10)`,
/// 5 dp, on a TV), before a count, black on that white too.
///
/// **Segments** lie side by side in one pill, outlined in `NfColors.outline`
/// at `NfSizes.hairline` and fully round, each `NfSizes.chip` high (32 dp, and
/// 28 on a TV) and padded `NfSizes.chipPadding`, as a chip is. A segment at
/// rest is bare, its label at 400 in text-1 (IX-24). The selected one is a
/// capsule of text-1 with its label at 600 in black, after the 18 dp check
/// (`NfSizes.check`, 12.5 dp on a TV) and `NfSizes.chipGap`; on a TV, where
/// white means focus, it rests `surface4` with its label in text-1 and the
/// check in the accent (AA §2).
///
/// **Lined** tabs are words alone, larger than the others' ([NfLinedTabs]): the
/// selected one at 600 in text-1 over a line of text-1 as wide as itself, the
/// others at 500 in text-2. They show a dot and a count as the capsules do, and
/// choosing one moves none of them.
///
/// Large text makes a tab or a segment taller, never clipped, as it does a
/// chip: it is as high as its label's line once that is more than the board's
/// height. The capsule and the check change with the selection, at once.
///
/// On a phone and a tablet each tab and each segment lies in a 48 dp tap
/// target, as a button of M and a chip do (`NfTouchTarget`; 1C Rulings 73 and
/// 76): the row is 48 dp high, each surface in the middle of its box, the ink
/// and the ring on the surface, and the pill on the segments' line. A desktop
/// and a TV have no target.
///
/// A screen reader hears each tab as a button that says whether it is
/// selected, named by its label, what its dot says and its count.
///
/// ## A row that does not fit
///
/// While an equal share of its box holds each tab, selected or not, each is as
/// wide as it draws. Once one needs more, the tabs share the box by need (Task
/// 3S-2):
///
/// - Where there is room for all, no label is cut.
/// - Where there is not, the longest gives way first, down to the next longest,
///   then these two together, and so on. A label that gives way is cut with an
///   ellipsis, though never for less than a dp; a dot, a count and a check
///   never are.
/// - Once all have to give way, each has an equal share. Until then none gets
///   narrower than its tap target.
///
/// What a tab needs counts it as selected, with the heavier label and, for a
/// segment, the check. So the widths don't hang on the selection, and choosing
/// a tab moves nothing in such a row.
///
/// In a box with no end, such as a sideways scroller, each is as wide as it
/// draws. So are tabs that [scrolls]: they go past the box's edge, whole, and
/// the selected one is brought to the middle, as far as the row goes. Those that
/// miss the box by a little can lie closer instead ([tightens]). Where more of them
/// follows they can fade into the ground they lie on ([fadesInto]).
class NfTabs extends StatefulWidget {
  /// Tabs [id] of [tabs], drawn in [style], with the tab [selected] selected.
  const NfTabs({
    super.key,
    required this.id,
    required this.tabs,
    required this.selected,
    required this.onSelected,
    this.style = NfTabsStyle.tabs,
    this.onEnter,
    this.leavesAtEnd = false,
    this.onReselected,
    this.scrolls = false,
    this.tightens = false,
    this.fadesInto,
  }) : assert(
         !scrolls || style != NfTabsStyle.segmented,
         'the segments lie in one pill, which does not scroll',
       ),
       assert(!tightens || scrolls, 'other tabs share their box already'),
       assert(
         fadesInto == null || scrolls && style == NfTabsStyle.lined,
         'only words without a capsule fade, and only where they scroll',
       );

  /// The name of the tabs' focus group, and the start of their stops' ids:
  /// unique among the groups of one route.
  final String id;

  /// The choices, from start to end, whose ids are distinct.
  final List<NfTab> tabs;

  /// The id of the selected tab. When no tab has it, none is drawn selected,
  /// and focus enters the tabs on the one it last left, else the first.
  final String selected;

  /// Called with the id of a tab that is chosen, when it is not [selected]:
  /// the caller selects it by building the tabs again with it.
  final ValueChanged<String> onSelected;

  /// How the tabs are drawn, and how a TV selects one.
  final NfTabsStyle style;

  /// Called on a TV, in every style but [NfTabsStyle.segmented], when OK or Down chooses
  /// the tab that focus is on, after [onSelected] has selected it: the screen
  /// moves focus into the selected tab's content, which is then that tab's
  /// (IX-15). Null leaves Down to the focus engine, and Down then selects
  /// nothing. Off a TV, and for segments, it is never called.
  final VoidCallback? onEnter;

  /// Whether the end direction at the last tab leaves the tabs for the group
  /// around them, which moves on by its own kind; the tabs' group's
  /// `FocusGroup.leavesAtEnd` (plan 3F, Ruling 3F-62). False, the default,
  /// keeps focus on the last tab.
  final bool leavesAtEnd;

  /// Called when a tap, a click or an activation key chooses the tab that is
  /// [selected] already: for a caller that selected it itself, and wants to
  /// know once a person has chosen it too. Down, which only goes on into the
  /// content, is no such choice.
  final VoidCallback? onReselected;

  /// Whether tabs that are wider than their box scroll sideways in it, for a
  /// narrow place whose tabs must all be readable. False, the default, cuts
  /// their labels. Not for [NfTabsStyle.segmented].
  final bool scrolls;

  /// Whether tabs that [scrolls] lie closer where that lets them all stand in
  /// the box: each label then lies as much less than 16 dp from the ends of its
  /// tab as it takes, down to 8. Where 8 is not enough they keep the 16, and
  /// scroll. [NfTabsStyle.lined] has measures of its own for it, on a TV too, and in
  /// large text smaller words for a long one ([NfLinedTabs.setIn]); the capsules of a
  /// TV never lie closer. A tab that lies closer counts nothing
  /// ([NfTab.count]). Such tabs can't tell how high or wide they want to be, as
  /// a box that sizes itself by its content would ask.
  final bool tightens;

  /// The colour of the ground that tabs lie on which [scrolls]: at an edge of their
  /// box where more of them follows they fade into it, so that nobody takes a word
  /// that is cut there for the last one ([NfLinedTabs.fadeIn]). The ground is painted
  /// over them, with no layer of its own. A tab that focus comes to is brought to the
  /// middle too, clear of it. Null, the default, for none. For
  /// [NfTabsStyle.lined] alone.
  final Color? fadesInto;

  @override
  State<NfTabs> createState() => _NfTabsState();
}

class _NfTabsState extends State<NfTabs> with WidgetsBindingObserver {
  /// The one timer of the rest (IX-15): armed as focus reaches a tab that is
  /// not the selected one, on a TV in the tabs style, while the tabs are on
  /// show, and cancelled as focus moves on. Null when none is armed.
  Timer? _rest;

  /// The id of the tab that has focus, or null when none has.
  String? _focused;

  /// The tab a rest has asked the screen for, until the screen shows another
  /// than it did.
  String? _asked;

  /// Whether the device is a TV, as the last build read it.
  bool _television = false;

  /// The ticker mode of the tabs' place in the tree, followed with no
  /// dependency, as `NfArtwork` follows it: a change of it rebuilds nothing.
  ValueListenable<TickerModeData>? _tickerMode;

  /// Whether the app is in the foreground: in no state but `resumed`, as the
  /// hero's pause reads the background (Ruling 3C-5), or in none reported yet.
  bool _foreground = true;

  /// Whether the tabs were on show when last told: their ticker mode on and
  /// the app in the foreground. While they are not, the rest waits.
  bool _shown = true;

  /// What the tabs scroll by, when they do ([NfTabs.scrolls]).
  final ScrollController _scroll = ScrollController(keepScrollOffset: false);

  /// Where each tab is in the row that scrolls.
  final Map<String, GlobalKey> _places = {};

  /// How wide the box and the row past it were when the selected tab was last
  /// brought into view.
  (double, double)? _room;

  /// Whether this is a TV's tabs, whose rest selects a tab and whose OK and
  /// Down choose one and enter its content.
  bool get _tvTabs => _television && widget.style != NfTabsStyle.segmented;

  @override
  void initState() {
    super.initState();
    _foreground = _inFront(WidgetsBinding.instance.lifecycleState);
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _followTickerMode();
  }

  // Reading the notifier makes no dependency. A move to another place in the
  // tree still reaches didChangeDependencies here, through the tabs' other
  // dependencies (the TV signal, the theme and the text scale): an element
  // that had any is told as it is activated (Element.activate, Flutter
  // 3.50). The mode is read here too, as the framework's own tickers read
  // it, so it follows a move whatever the tabs depend on.
  @override
  void activate() {
    super.activate();
    _followTickerMode();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = _inFront(state);
    _updateShown();
  }

  /// Whether the app is in front in [state]: `resumed`, or no state yet, which
  /// a launched app is in until the platform reports one.
  static bool _inFront(AppLifecycleState? state) =>
      state == null || state == AppLifecycleState.resumed;

  /// Takes up the notifier of the tabs' ticker mode when it is not the one
  /// they follow.
  void _followTickerMode() {
    final notifier = TickerMode.getValuesNotifier(context);
    if (identical(notifier, _tickerMode)) return;
    _tickerMode?.removeListener(_updateShown);
    _tickerMode = notifier..addListener(_updateShown);
    _updateShown();
  }

  /// Pauses the rest while the tabs are off show, and gives the focused tab a
  /// fresh 150 ms when they show again, so a tab that focus rests on is still
  /// selected after a page comes back or the app resumes.
  void _updateShown() {
    final shown = (_tickerMode?.value.enabled ?? true) && _foreground;
    if (shown == _shown) return;
    _shown = shown;
    if (!shown) {
      _cancelRest();
    } else if (_focused case final focused?) {
      _armRest(focused);
    }
  }

  @override
  void didUpdateWidget(NfTabs oldWidget) {
    super.didUpdateWidget(oldWidget);
    final selects = widget.selected != oldWidget.selected;
    final answered = selects && widget.selected == _asked;
    if (selects) _asked = null;
    if (selects && widget.scrolls) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _show(widget.selected),
      );
    }
    final focused = _focused;
    if (focused == null) return;
    if (!widget.tabs.any((tab) => tab.id == focused)) {
      // The tab that has focus is gone. Its control leaves in this build and
      // never says it lost focus; the focus engine moves focus on.
      _focused = null;
      _cancelRest();
    } else if (focused == widget.selected) {
      // The screen has selected it.
      _cancelRest();
    } else if (answered && focused == oldWidget.selected) {
      // Focus was back on this one before the screen showed the tab it had
      // rested on. It was still the selected one then, so no rest began.
      _armRest(focused);
    }
  }

  @override
  void dispose() {
    _cancelRest();
    _tickerMode?.removeListener(_updateShown);
    _tickerMode = null;
    WidgetsBinding.instance.removeObserver(this);
    _scroll.dispose();
    super.dispose();
  }

  void _focusChanged(String tab, bool focused) {
    if (focused) {
      // Focus that moves from one tab to the next may reach the next before
      // the first hears it has gone, so the tab that focus reached last wins.
      _focused = tab;
      _armRest(tab);
      if (widget.fadesInto != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_focused == tab) _show(tab);
        });
      }
    } else if (_focused == tab) {
      _focused = null;
      _cancelRest();
    }
  }

  /// Arms the rest for [tab] in place of any other: on a TV's tabs, while they
  /// are on show, when [tab] is not the selected one.
  void _armRest(String tab) {
    _cancelRest();
    if (_tvTabs && _shown && tab != widget.selected) {
      _rest = Timer(_restDelay, () => _rested(tab));
    }
  }

  /// Focus has rested on [tab] for 150 ms.
  void _rested(String tab) {
    _rest = null;
    if (!mounted || !_tvTabs || _focused != tab || tab == widget.selected) {
      return;
    }
    _asked = tab;
    widget.onSelected(tab);
  }

  void _cancelRest() {
    _rest?.cancel();
    _rest = null;
  }

  /// A tap, a click or an activation key on [tab], OK on a TV, or Down on a
  /// TV's tab that has [NfTabs.onEnter]: [tab] is chosen. It is selected
  /// first, so the screen that [NfTabs.onEnter] then asks enters the content
  /// of the tab that focus is on.
  void _activate(String tab, {bool down = false}) {
    // The choice is made: a screen that keeps its selection, or selects later,
    // is not asked again when the rest ends.
    _cancelRest();
    if (tab != widget.selected) {
      widget.onSelected(tab);
    } else if (!down) {
      widget.onReselected?.call();
    }
    if (_tvTabs) widget.onEnter?.call();
  }

  /// Down on [tab], a TV's tab, when there is an [NfTabs.onEnter]: it chooses
  /// [tab] as OK does, within the rest's 150 ms too, and the engine never sees
  /// it. Every other key is left to the tab and the engine.
  KeyEventResult _handleKey(String tab, KeyEvent event) {
    if (!_tvTabs ||
        widget.onEnter == null ||
        event.logicalKey != LogicalKeyboardKey.arrowDown ||
        // With a modifier Down steers nothing, as the engine reads it, and
        // enters nothing either.
        shortcutModifierHeld() ||
        HardwareKeyboard.instance.isShiftPressed) {
      return KeyEventResult.ignored;
    }
    if (event is KeyDownEvent) {
      _activate(tab, down: true);
      return KeyEventResult.handled;
    }
    // Its repeats are taken too, so a held Down never becomes the engine's
    // while focus stays on the tab.
    return event is KeyRepeatEvent
        ? KeyEventResult.handled
        : KeyEventResult.ignored;
  }

  /// Brings the tab [id] to the middle of the box, as far as the row goes: at once
  /// with [jump], and where nothing moves.
  void _show(String id, {bool jump = false}) {
    if (!mounted || !_scroll.hasClients) return;
    final tab = _places[id]?.currentContext?.findRenderObject();
    if (tab == null) return;
    final position = _scroll.position;
    final to = clampDouble(
      RenderAbstractViewport.of(tab).getOffsetToReveal(tab, .5).offset,
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if (to == position.pixels) return;
    if (jump || _television || NfMotion.reduced(context)) {
      position.jumpTo(to);
    } else {
      unawaited(
        position.animateTo(
          to,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        ),
      );
    }
  }

  /// How wide the tab [id] is in the row that scrolls, or 0 where there is none.
  double _widthOf(String id) =>
      switch (_places[id]?.currentContext?.findRenderObject()) {
        final RenderBox tab => tab.size.width,
        _ => 0,
      };

  /// The box or the row in it is as wide as it wasn't before, at first too.
  bool _measured(ScrollMetricsNotification told) {
    final room = (told.metrics.viewportDimension, told.metrics.maxScrollExtent);
    if (room != _room) {
      _room = room;
      _show(widget.selected, jump: true);
    }
    return false;
  }

  /// A wheel turns up and down and the row goes sideways, so without this a
  /// mouse could not reach the tabs past its end. A trackpad, and the wheel
  /// with Shift, go sideways by themselves. At the row's end the wheel is left
  /// to what is round it.
  void _turned(PointerSignalEvent event) {
    if (event is! PointerScrollEvent ||
        event.kind != PointerDeviceKind.mouse ||
        HardwareKeyboard.instance.isShiftPressed) {
      return;
    }
    final position = _scroll.position;
    final by = event.scrollDelta.dy;
    final to = clampDouble(
      position.pixels + by,
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if (to == position.pixels) return;
    GestureBinding.instance.pointerSignalResolver.register(
      event,
      (_) => position.pointerScroll(by),
    );
  }

  @override
  Widget build(BuildContext context) {
    _television = InputModality.televisionOf(context);
    assert(
      {for (final tab in widget.tabs) tab.id}.length == widget.tabs.length,
      'two tabs share an id: each names a stop of its own',
    );
    final tokens = context.nf;
    final segmented = widget.style == NfTabsStyle.segmented;
    final lined = widget.style == NfTabsStyle.lined;
    // The board's height, or the label's line where large text needs more,
    // as a chip grows.
    final height = math.max(
      switch (widget.style) {
        NfTabsStyle.tabs => tokens.sizes.buttonM,
        NfTabsStyle.segmented => tokens.sizes.chip,
        NfTabsStyle.lined => NfLinedTabs.heightOn(tokens.device),
      },
      scaledLineHeight(MediaQuery.textScalerOf(context), _styleIn(tokens)) +
          // The line stands clear of the word, however large that is.
          (lined ? 2 * (NfLinedTabs.line + NfLinedTabs.underLine) : 0),
    );
    Widget rowOf(BuildContext context, double reach, [TextStyle? smaller]) {
      final style = smaller ?? _styleIn(tokens);
      Widget row = _TabsRow(
        check: segmented ? _checkRoom(tokens.sizes) : 0,
        isSteady: lined,
        children: [
          for (final (i, NfTab(:id)) in widget.tabs.indexed)
            if (widget.scrolls)
              KeyedSubtree(
                key: _places[id] ??= GlobalKey(debugLabel: 'nf.tab.$id'),
                child: _tab(context, i, height, reach, style),
              )
            else
              _tab(context, i, height, reach, style),
        ],
      );
      if (segmented) row = _SegmentsPill(height: height, child: row);
      if (lined) {
        // Closer tabs have their first word where it was.
        row = Padding(
          padding: EdgeInsetsDirectional.only(
            start: NfLinedTabs.reachOn(tokens.device) - reach,
          ),
          child: row,
        );
      }
      if (!widget.scrolls) return row;
      row = SingleChildScrollView(
        controller: _scroll,
        scrollDirection: Axis.horizontal,
        child: row,
      );
      if (widget.fadesInto case final ground?) {
        row = CustomPaint(
          foregroundPainter: _Fades(
            _scroll,
            ground: ground,
            device: tokens.device,
            reach: reach,
            chosen: widget.selected,
            widthOf: _widthOf,
          ),
          child: row,
        );
      }
      return NotificationListener<ScrollMetricsNotification>(
        onNotification: _measured,
        child: Listener(onPointerSignal: _turned, child: row),
      );
    }

    return FocusGroup(
      id: widget.id,
      kind: FocusGroupKind.tabs,
      selectedStopId: '${widget.id}.${widget.selected}',
      leavesAtEnd: widget.leavesAtEnd,
      child: widget.tightens && (lined || !_television)
          ? LayoutBuilder(
              builder: (context, box) {
                final (reach, style) = _setIn(
                  context,
                  box.maxWidth,
                  height: height,
                );
                return rowOf(context, reach, style);
              },
            )
          : rowOf(
              context,
              lined
                  ? NfLinedTabs.reachOn(tokens.device)
                  : _television
                  ? tvPx(24)
                  : _tabReach,
            ),
    );
  }

  TextStyle _styleIn(NfTokens tokens) => widget.style == NfTabsStyle.lined
      ? NfLinedTabs.styleOf(tokens)
      : tokens.typography.label;

  /// How far the labels lie from the ends of tabs that [NfTabs.tightens] in a
  /// box [room] wide, and their style there.
  (double, TextStyle) _setIn(
    BuildContext context,
    double room, {
    required double height,
  }) {
    final tokens = context.nf;
    final style = _styleIn(tokens);
    final least = NfTouchTarget.applies(tokens, height)
        ? tokens.sizes.touchTarget
        : 0.0;
    // As wide as each is when it is selected, and when it isn't.
    List<double> needsIn(TextStyle style) => [
      for (final NfTab(:label, :count, :dotLabel) in widget.tabs)
        () {
          assert(count == null, 'the room of a count is not reckoned with');
          return [FontWeight.w500, FontWeight.w600]
                  .map((weight) => style.copyWith(fontWeight: weight))
                  .map((style) => nfLabelWidthOf(context, label, style))
                  .reduce(math.max) +
              (dotLabel == null ? 0 : _dotGap + _dot);
        }(),
    ];
    if (widget.style == NfTabsStyle.lined) {
      final own = style.fontSize!;
      final (:size, :reach) = NfLinedTabs.setIn(
        room,
        device: tokens.device,
        size: own,
        least: NfLinedTabs.leastSize(own, MediaQuery.textScalerOf(context)),
        wordsAt: (size) => needsIn(style.copyWith(fontSize: size)),
        leastWide: least,
      );
      return (reach, style.copyWith(fontSize: size));
    }
    final needs = needsIn(style);
    for (var reach = _tabReach; reach >= _leastReach; reach--) {
      final all = needs
          .map((need) => math.max(least, need + 2 * reach))
          .fold(0.0, (sum, width) => sum + width);
      if (all <= room) return (reach, style);
    }
    return (_tabReach, style);
  }

  Widget _tab(
    BuildContext context,
    int index,
    double height,
    double reach,
    TextStyle style,
  ) {
    final segmented = widget.style == NfTabsStyle.segmented;
    final tokens = context.nf;
    final tab = widget.tabs[index];
    final selected = tab.id == widget.selected;
    // Hears the tab's focus, for the rest, and its Down, for onEnter, without
    // taking focus itself or adding to the tab's semantics.
    return Focus(
      key: ValueKey<String>('nf.tab.${tab.id}'),
      canRequestFocus: false,
      skipTraversal: true,
      includeSemantics: false,
      onFocusChange: (focused) => _focusChanged(tab.id, focused),
      onKeyEvent: (node, event) => _handleKey(tab.id, event),
      child: NfInteractive(
        kind: NfInteractionKind.row,
        // The ink and the ring follow the surface inside the tap target.
        shape: NfTouchTarget.shape(tokens, const StadiumBorder(), height),
        onTap: () => _activate(tab.id),
        stopId: '${widget.id}.${tab.id}',
        order: index,
        selected: selected,
        // A selected segment is white, so its layer is black (1C Ruling 58).
        // A TV paints no layer.
        layerColor: segmented && selected ? tokens.colors.onWhite1 : null,
        builder: (context, state) => segmented
            ? _SegmentFace(
                label: tab.label,
                selected: selected,
                height: height,
                state: state,
              )
            : _TabFace(
                tab: tab,
                selected: selected,
                height: height,
                reach: reach,
                style: style,
                lined: widget.style == NfTabsStyle.lined,
                state: state,
              ),
      ),
    );
  }
}

/// The ground over the edges of a row that goes on past them ([NfTabs.fadesInto]).
/// It is painted again as the row scrolls, and builds nothing.
class _Fades extends CustomPainter {
  _Fades(
    this._scroll, {
    required this.ground,
    required this.device,
    required this.reach,
    required this.chosen,
    required this.widthOf,
  }) : super(repaint: _scroll);

  final ScrollController _scroll;
  final Color ground;
  final DeviceClass device;

  /// How far a word lies from its tab's ends.
  final double reach;

  /// The id of the selected tab, and how wide a tab is.
  final String chosen;
  final double Function(String id) widthOf;

  @override
  void paint(Canvas canvas, Size size) {
    if (!_scroll.hasClients) return;
    final position = _scroll.position;
    if (!position.hasContentDimensions) return;
    final isMirrored = position.axisDirection == AxisDirection.left;
    final word = math.max(0.0, widthOf(chosen) - 2 * reach);
    void fade(double hidden, {required bool atLeft}) {
      final (:wide, :cover) = NfLinedTabs.fadeIn(
        size.width,
        device: device,
        hidden: hidden,
        chosen: word,
        reach: reach,
      );
      if (wide == 0 || cover == 0) return;
      final at = Rect.fromLTWH(
        atLeft ? 0 : size.width - wide,
        0,
        wide,
        size.height,
      );
      final edge = ground.withValues(alpha: ground.a * cover);
      final clear = ground.withValues(alpha: 0);
      canvas.drawRect(
        at,
        Paint()
          ..shader = LinearGradient(
            colors: atLeft ? [edge, clear] : [clear, edge],
          ).createShader(at),
      );
    }

    fade(position.extentBefore, atLeft: !isMirrored);
    fade(position.extentAfter, atLeft: isMirrored);
  }

  @override
  bool shouldRepaint(_Fades old) =>
      old.ground != ground ||
      old.device != device ||
      old.reach != reach ||
      old.chosen != chosen;
}

/// A tab in [state]: its label, its dot and its count, on the capsule or over the
/// line when it is selected, white while it shows a TV's focus.
class _TabFace extends StatelessWidget {
  const _TabFace({
    required this.tab,
    required this.selected,
    required this.height,
    required this.reach,
    required this.style,
    required this.lined,
    required this.state,
  });

  final NfTab tab;
  final bool selected;
  final double height;

  /// How far the label lies from the tab's ends.
  final double reach;

  /// The label's, without a weight and a colour.
  final TextStyle style;

  /// Whether the selected one has a line under it, and no capsule.
  final bool lined;
  final NfInteractionState state;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final c = tokens.colors;
    final (Color? fill, Color content) = state.tvFocus
        ? (state.tvFill(c), state.tvContent(c))
        : selected
        ? (lined ? null : c.accentSoft, c.text1)
        : (null, c.text2);
    final count = tab.count;
    // One sign of a TV for the whole tab, the one its look reads: the
    // state's, as a button's (1C Ruling 158).
    final tv = state.television;
    Widget words = Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Flexible(
          child: _TabLabel(
            label: tab.label,
            style: style,
            color: content,
            weight: selected ? FontWeight.w600 : FontWeight.w500,
            otherWeight: selected ? FontWeight.w500 : FontWeight.w600,
          ),
        ),
        if (tab.dotLabel case final dotLabel?) ...[
          SizedBox(width: tv ? tvPx(10) : _dotGap),
          // Its words join the tab's own, after the label.
          Semantics(
            label: dotLabel,
            child: SizedBox.square(
              dimension: _dot,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: state.tvFocus ? content : c.accent,
                  shape: BoxShape.circle,
                ),
              ),
            ),
          ),
        ],
        if (count != null) ...[
          SizedBox(width: tokens.sizes.chipGap),
          // On a TV's white the accent would vanish: the count is the
          // face's content, black (1C Ruling 100).
          NfCountBadge(count: count, onWhite: state.tvFocus),
        ],
      ],
    );
    if (lined) {
      // The same widgets whether it is selected or not, so that choosing a tab
      // changes a colour and lays nothing out again.
      words = Stack(
        alignment: Alignment.center,
        children: [
          words,
          PositionedDirectional(
            start: 0,
            end: 0,
            bottom: NfLinedTabs.underLine,
            height: NfLinedTabs.line,
            child: DecoratedBox(
              key: _lineKey,
              decoration: BoxDecoration(
                color: selected && !state.tvFocus ? c.text1 : null,
                borderRadius: BorderRadius.circular(NfLinedTabs.line / 2),
              ),
            ),
          ),
        ],
      );
    }
    final surface = DecoratedBox(
      key: _surfaceKey,
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(height / 2),
      ),
      child: Padding(
        padding: EdgeInsetsDirectional.symmetric(horizontal: reach),
        child: words,
      ),
    );
    // On a phone and a tablet the tab lies in a 48 dp tap target.
    return NfTouchTarget.wrap(tokens, height: height, surface: surface);
  }
}

/// A segment in [state]: its label, after the check when it is selected.
class _SegmentFace extends StatelessWidget {
  const _SegmentFace({
    required this.label,
    required this.selected,
    required this.height,
    required this.state,
  });

  final String label;
  final bool selected;
  final double height;
  final NfInteractionState state;

  /// The fill, and the colours of the label and the check, in [state].
  ({Color? fill, Color content, Color glyph}) _look(NfColors c) {
    if (state.tvFocus) {
      final content = state.tvContent(c);
      return (fill: state.tvFill(c), content: content, glyph: content);
    }
    if (!selected) return (fill: null, content: c.text1, glyph: c.text1);
    // On a TV white means focus, so the selected segment rests dark.
    if (state.television) {
      return (fill: c.surface4, content: c.text1, glyph: c.accent);
    }
    return (fill: c.text1, content: c.onWhite1, glyph: c.onWhite1);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final sizes = tokens.sizes;
    final look = _look(tokens.colors);
    final check = _checkRoom(sizes);
    final surface = DecoratedBox(
      key: _surfaceKey,
      decoration: BoxDecoration(
        color: look.fill,
        borderRadius: BorderRadius.circular(height / 2),
      ),
      child: Padding(
        padding: EdgeInsetsDirectional.symmetric(horizontal: sizes.chipPadding),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (selected) ...[
              Icon(NfIcons.check, size: sizes.check, color: look.glyph),
              SizedBox(width: sizes.chipGap),
            ],
            Flexible(
              // An unselected segment's label is 400 (IX-24).
              child: _TabLabel(
                label: label,
                style: tokens.typography.label,
                color: look.content,
                weight: selected ? FontWeight.w600 : FontWeight.w400,
                otherWeight: selected ? FontWeight.w400 : FontWeight.w600,
                otherBeside: selected ? -check : check,
              ),
            ),
          ],
        ),
      ),
    );
    // On a phone and a tablet the segment lies in a 48 dp tap target.
    return NfTouchTarget.wrap(tokens, height: height, surface: surface);
  }
}

/// The pill round the segments: an outline of `NfColors.outline`, a hairline
/// wide and fully round, [height] high on the segments' line, behind them, so
/// a filled segment lies over it.
class _SegmentsPill extends StatelessWidget {
  const _SegmentsPill({required this.height, required this.child});

  final double height;

  /// The segments.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    return Stack(
      alignment: AlignmentDirectional.center,
      children: [
        // As wide as the segments, and in the middle of their row, which is
        // the 48 dp of the tap target on a phone and a tablet.
        Positioned.fill(
          child: Center(
            child: SizedBox(
              width: double.infinity,
              height: height,
              child: DecoratedBox(
                key: _pillKey,
                decoration: BoxDecoration(
                  border: Border.all(
                    color: tokens.colors.outline,
                    width: tokens.sizes.hairline,
                  ),
                  borderRadius: BorderRadius.circular(height / 2),
                ),
              ),
            ),
          ),
        ),
        child,
      ],
    );
  }
}

/// The label of a tab or a segment: one line of [style] at [weight] in [color], cut
/// with an ellipsis where the tab gives way.
///
/// Asked how wide it wants to be, it answers for the tab selected and not,
/// whichever is wider: at [otherWeight] too, with [otherBeside] more beside it.
class _TabLabel extends StatelessWidget {
  const _TabLabel({
    required this.label,
    required this.style,
    required this.color,
    required this.weight,
    required this.otherWeight,
    this.otherBeside = 0,
  });

  final String label;
  final TextStyle style;
  final Color color;

  /// The label's weight as the tab is now, selected or not.
  final FontWeight weight;

  /// Its weight as the tab would be otherwise.
  final FontWeight otherWeight;

  /// How much more the tab would draw beside the label then: a segment's check,
  /// or, for the selected one, less by it.
  final double otherBeside;

  @override
  Widget build(BuildContext context) {
    return _LabelBox(
      other: nfLabelLineOf(
        context,
        label,
        // With no colour of the state's: a pointer or focus changes no width.
        style.copyWith(fontWeight: otherWeight),
      ),
      otherBeside: otherBeside,
      child: NfLettersFeet(
        child: Text(
          label,
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.ellipsis,
          style: style.copyWith(fontWeight: weight, color: color),
          strutStyle: lineStrut(style),
        ),
      ),
    );
  }
}

/// Lays out a tab's label, [child], at its own width, and a second time only
/// where it has less, which cuts it. Its intrinsic width is the wider of its own
/// and [other]'s with [otherBeside], measured only when it is asked for: in a
/// row that does not fit.
class _LabelBox extends SingleChildRenderObjectWidget {
  const _LabelBox({
    required this.other,
    required this.otherBeside,
    required Widget super.child,
  });

  final NfLabelLine other;
  final double otherBeside;

  @override
  _RenderLabelBox createRenderObject(BuildContext context) =>
      _RenderLabelBox(other: other, otherBeside: otherBeside);

  @override
  void updateRenderObject(BuildContext context, _RenderLabelBox renderObject) {
    renderObject
      ..other = other
      ..otherBeside = otherBeside;
  }
}

class _RenderLabelBox extends RenderProxyBox {
  _RenderLabelBox({required this._other, required this._otherBeside});

  NfLabelLine _other;
  set other(NfLabelLine value) {
    if (_other == value) return;
    _other = value;
    markNeedsLayout();
  }

  double _otherBeside;
  set otherBeside(double value) {
    if (_otherBeside == value) return;
    _otherBeside = value;
    markNeedsLayout();
  }

  @override
  double computeMaxIntrinsicWidth(double height) => math.max(
    super.computeMaxIntrinsicWidth(height),
    nfLabelLineWidth(_other) + _otherBeside,
  );

  @override
  Size computeDryLayout(BoxConstraints constraints) =>
      _solve(constraints, ChildLayoutHelper.dryLayoutChild);

  @override
  void performLayout() =>
      size = _solve(constraints, ChildLayoutHelper.layoutChild);

  Size _solve(BoxConstraints constraints, ChildLayouter layoutChild) {
    final line = BoxConstraints(maxHeight: constraints.maxHeight);
    var label = layoutChild(child!, line);
    if (label.width > constraints.maxWidth + _labelSlack) {
      label = layoutChild(
        child!,
        line.copyWith(maxWidth: constraints.maxWidth),
      );
    }
    return constraints.constrain(label);
  }
}

/// The tabs, or the segments, side by side from the start, each in the middle
/// of the row's height, and each as wide as it draws, or by need where the row
/// does not fit (see [NfTabs]).
///
/// A `Row` could not do it: it gives each child an equal share of the room, or
/// all it asks for.
class _TabsRow extends MultiChildRenderObjectWidget {
  const _TabsRow({
    required this.check,
    required this.isSteady,
    required super.children,
  });

  /// What a tab gets beside its label when it is selected: a segment's check.
  final double check;

  /// Whether each tab has the room it needs selected also while it isn't, in a row
  /// with room for all too. Words without a capsule are seen to move.
  final bool isSteady;

  @override
  _RenderTabsRow createRenderObject(BuildContext context) => _RenderTabsRow(
    check: check,
    isSteady: isSteady,
    textDirection: Directionality.of(context),
  );

  @override
  void updateRenderObject(BuildContext context, _RenderTabsRow renderObject) {
    renderObject
      ..check = check
      ..isSteady = isSteady
      ..textDirection = Directionality.of(context);
  }
}

class _TabsRowParentData extends ContainerBoxParentData<RenderBox> {}

class _RenderTabsRow extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _TabsRowParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _TabsRowParentData> {
  _RenderTabsRow({
    required this._check,
    required this._isSteady,
    required this._textDirection,
  });

  double _check;
  set check(double value) {
    if (_check == value) return;
    _check = value;
    markNeedsLayout();
  }

  bool _isSteady;
  set isSteady(bool value) {
    if (_isSteady == value) return;
    _isSteady = value;
    markNeedsLayout();
  }

  TextDirection _textDirection;
  set textDirection(TextDirection value) {
    if (_textDirection == value) return;
    _textDirection = value;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _TabsRowParentData) {
      child.parentData = _TabsRowParentData();
    }
  }

  /// The most that [of] says of a tab.
  double _most(double Function(RenderBox tab) of) =>
      getChildrenAsList().map(of).fold(0, math.max);

  // An equal share for each: what the narrowest row gives them.
  @override
  double computeMinIntrinsicWidth(double height) =>
      childCount * _most((tab) => tab.getMinIntrinsicWidth(height));

  @override
  double computeMaxIntrinsicWidth(double height) => getChildrenAsList()
      .map((tab) => tab.getMaxIntrinsicWidth(height))
      .fold(0, (sum, width) => sum + width);

  @override
  double computeMinIntrinsicHeight(double width) =>
      _most((tab) => tab.getMinIntrinsicHeight(double.infinity));

  @override
  double computeMaxIntrinsicHeight(double width) =>
      _most((tab) => tab.getMaxIntrinsicHeight(double.infinity));

  @override
  Size computeDryLayout(BoxConstraints constraints) =>
      _solve(constraints, ChildLayoutHelper.dryLayoutChild).size;

  @override
  double? computeDryBaseline(
    BoxConstraints constraints,
    TextBaseline baseline,
  ) {
    final solved = _solve(constraints, ChildLayoutHelper.dryLayoutChild);
    double? highest;
    for (final (i, tab) in getChildrenAsList().indexed) {
      final line = tab.getDryBaseline(solved.given[i], baseline);
      if (line == null) continue;
      final from = line + (solved.size.height - solved.tabs[i].height) / 2;
      highest = math.min(highest ?? from, from);
    }
    return highest;
  }

  @override
  double? computeDistanceToActualBaseline(TextBaseline baseline) =>
      defaultComputeDistanceToHighestActualBaseline(baseline);

  @override
  void performLayout() {
    final solved = _solve(constraints, ChildLayoutHelper.layoutChild);
    size = solved.size;
    final rtl = _textDirection == TextDirection.rtl;
    var start = 0.0;
    for (final (i, tab) in getChildrenAsList().indexed) {
      final Size(:width, :height) = solved.tabs[i];
      (tab.parentData! as _TabsRowParentData).offset = Offset(
        rtl ? size.width - start - width : start,
        (size.height - height) / 2,
      );
      start += width;
    }
  }

  /// What [tab] needs of the row whether it is selected or not.
  static double _needOf(RenderBox tab) =>
      tab.getMaxIntrinsicWidth(double.infinity);

  /// Whether [share] holds [tab], [width] wide as it is now, selected and not.
  ///
  /// The heavier label is less than a tenth wider. Where there is that much to
  /// spare, and room for the check, the tab is not measured again to know.
  bool _fits(RenderBox tab, double width, double share) =>
      width * 1.1 + _check <= share ||
      _needOf(tab) <= share + precisionErrorTolerance;

  /// Sizes the row and its [tabs] for [constraints], laying the tabs out with
  /// [layoutChild] (or asking for the size they would have), each with its
  /// constraints in [given].
  ({Size size, List<Size> tabs, List<BoxConstraints> given}) _solve(
    BoxConstraints constraints,
    ChildLayouter layoutChild,
  ) {
    final children = getChildrenAsList();
    final own = BoxConstraints(maxHeight: constraints.maxHeight);
    final given = List.filled(children.length, own);
    final tabs = [for (final tab in children) layoutChild(tab, own)];
    final share = constraints.maxWidth / children.length;
    var fits = !_isSteady;
    for (var i = 0; fits && i < children.length; i++) {
      fits = _fits(children[i], tabs[i].width, share);
    }
    if (!fits) {
      final needs = [for (final tab in children) _needOf(tab)];
      for (final (i, width) in _byNeed(needs, constraints.maxWidth).indexed) {
        if (width == tabs[i].width) continue;
        given[i] = own.tighten(width: width);
        tabs[i] = layoutChild(children[i], given[i]);
      }
    }
    var width = 0.0;
    var height = 0.0;
    for (final tab in tabs) {
      width += tab.width;
      height = math.max(height, tab.height);
    }
    return (
      size: constraints.constrain(Size(width, height)),
      tabs: tabs,
      given: given,
    );
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);
}

/// How wide each tab is in [room], by what each [needs]: that, up to a most
/// that is the same for all, lowered until they fit. So the longest gives way
/// first, and when all have to, each has an equal share.
List<double> _byNeed(List<double> needs, double room) {
  var left = room;
  var most = double.infinity;
  final shortest = [...needs]..sort();
  for (final (i, need) in shortest.indexed) {
    // An equal share of what the shorter ones leave.
    final share = left / (shortest.length - i);
    if (need > share) {
      most = share;
      break;
    }
    left -= need;
  }
  return [for (final need in needs) math.min(need, most)];
}
