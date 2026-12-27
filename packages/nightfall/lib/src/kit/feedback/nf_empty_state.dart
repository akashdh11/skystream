import 'dart:math' as math;

import 'package:flutter/painting.dart'
    show BoxDecoration, BoxShape, TextAlign, TextDecoration, TextDirection;
import 'package:flutter/rendering.dart'
    show
        BoxConstraints,
        BoxHitTestResult,
        ChildLayoutHelper,
        ContainerBoxParentData,
        ContainerRenderObjectMixin,
        Offset,
        PaintingContext,
        RenderBox,
        RenderBoxContainerDefaultsMixin,
        RenderObject,
        Size;
import 'package:flutter/widgets.dart'
    show
        BuildContext,
        Center,
        ConstrainedBox,
        Column,
        CrossAxisAlignment,
        DecoratedBox,
        Directionality,
        Icon,
        IconData,
        MainAxisSize,
        MediaQuery,
        MultiChildRenderObjectWidget,
        Semantics,
        SizedBox,
        StatelessWidget,
        Text,
        ValueKey,
        Widget;

import '../../adaptive/adaptive_types.dart' show DeviceClass;
import '../../focus/initial_focus.dart' show InitialFocus, yieldingInitialFocus;
import '../../tokens/nf_tokens.dart' show NfContext, NfTokens;
import '../cards/nf_section_header.dart' show NfAction;
import '../controls/nf_button.dart' show NfButton, NfButtonSize, NfButtonStyle;
import '../text/nf_label_width.dart' show nfWordScalerOf;

/// How many characters two labels may have together before the board stacks
/// the buttons on a phone (FB-EMPTY-STATE, Buttons): 26.
const int _stackAbove = 26;

/// The key of the disc behind the icon: the part that the kit's test probes
/// read (`surfaceColor`, and its size).
const ValueKey<String> _discKey = ValueKey<String>('nf.disc');

/// The stop of the button that takes first focus when its action names none: the empty state's own (1C Ruling 151).
const String _firstStop = 'nf.empty.first';

/// The empty state of Nightfall (FB-EMPTY-STATE; IX-13, IX-16, IX-17): what a
/// page or a tab shows when it has nothing to show, and what the person can do
/// about it.
///
/// ## Anatomy
///
/// From the top, centred:
///
/// 1. a disc of `#1A1A1A` (surface-3, never tinted) with a line [icon] in it:
///    64 dp across on a phone, 72 on a tablet, 80 on a desktop and 60 on a TV,
///    with a glyph of 28, 32, 36 and 26;
/// 2. the [title], the type ramp's `titleM`, 600, in text-1, a heading to a
///    screen reader;
/// 3. the [body], if there is one: the `body` style in text-2;
/// 4. the buttons, if there are any: [primary], [secondary] and then
///    [tertiary], each an `NfButton` L, the first filled and the others tonal.
///
/// The gaps between them are those of `NfSizes`: the disc to the title 16, 20,
/// 20 and 16; the title to the body 8, 8, 8 and 6; the body to the buttons 24,
/// 28, 28 and 20; and 12 dp between two buttons on every device. The title and
/// the body are as wide as their text, up to [textWidthOf], which is
/// `NfSizes.emptyBodyMax` (300, 420, 440 and 400 dp) and more in large text, and
/// wrap above that, in the middle. Only the icon and the
/// title are required: a state with a title alone is the board's text-only
/// form.
///
/// The widget is the block and nothing round it. The page centres it in the
/// area it has (the board puts the block's middle 45 % down that area), gives it
/// the gutters it wants, and scrolls it where that area may be shorter than the
/// block, as a phone held sideways is at large text.
///
/// ## Error tone
///
/// [error] turns the icon `#FF8A8A` (the danger text). The disc, the layout and
/// everything else stay as they are.
///
/// ## Buttons
///
/// Each action's `stopId` becomes its button's `FocusStop`, because every D-pad
/// target is a stop (1D Ruling 21): the caller names them. A button draws the
/// action's icon, if it has one.
///
/// - **On a TV** the buttons sit side by side `NfSizes.emptyGapButtons` apart,
///   12 dp from the edge of one to the edge of the other, so the focused one,
///   which grows ×1.1, clears its neighbour (IX-13). Focus starts on the
///   primary, or on the only button when there is just one (IX-16, IX-17),
///   through `InitialFocus` and never `autofocus` (1C Ruling 151): it takes
///   focus as the empty state mounts unless a stop on another current route
///   has it, as the shell's rail does while the content loads, and a key that
///   goes down meanwhile keeps the focus where the key put it. The button is
///   the stop its action names, or the empty state's own, `nf.empty.first`,
///   when it names none. A screen that wants focus to start elsewhere, as
///   Library's does on its tab bar (FB-EMPTY-STATE, Focus), asks for it with
///   an `InitialFocus` of its own, and the empty state's gives way to it,
///   whichever mounted first; the route keeps the screen's initial stop while
///   the empty state is up and after it goes (1C Ruling 160). It gives way only
///   while the stop the screen names is there: one that is not, the first row
///   of a list that came back empty, leaves the empty state first focus, and
///   takes focus once it mounts unless a key has gone down meanwhile (1C
///   Ruling 164). A screen whose own `InitialFocus` names the primary itself,
///   as Home's does for its states, passes [claimFocus] false, and the empty
///   state claims no focus at all (plan 3E, Ruling 3E-38).
///
///   Elsewhere the same button is where the focus starts on a page that a key
///   opened (`KeyEntryFocus`).
/// - **On a phone** two buttons lie side by side, unless their two labels are
///   longer than 26 characters together, as the board has it, or they do not fit
///   in the width the page gives. Then they are stacked, each
///   `NfSizes.emptyStackWidth` (280 dp) wide.
/// - **On the other devices**, and three buttons on any, they lie side by side
///   where all of them fit, and are stacked where they don't, as in large text.
///   The board has two at most; the third is for a state that offers other
///   places to go and the way to mend what is missing (plan 6E, 6E-R11).
/// - **A stack is wider** where its longest label needs it, up to the width the
///   page gives, and a label too long for that takes a second line, and a third
///   on a small phone, so that large text cuts none (plan 7C, Task 3).
///
/// ## Text
///
/// The title and the body are styled in full, with explicit colours and no
/// decoration, because text outside an `NfInteractive` takes the app's fallback
/// style where no `Material` sits above it, as in an overlay (1C Ruling 62),
/// and the tokens' styles inherit what they do not set, the fallback's
/// underline among it (1C's c20). An overlay gives its content the theme's
/// text style (1C-17).
class NfEmptyState extends StatelessWidget {
  /// An empty state with [icon], [title] and, as the page gives them, a [body]
  /// and up to three actions.
  const NfEmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.body,
    this.primary,
    this.secondary,
    this.tertiary,
    this.error = false,
    this.live = false,
    this.claimFocus = true,
    this.room,
  });

  /// Whether a screen reader says it by itself as it comes, and as its words
  /// change: the title and the body, which are one node then. The mark has to be
  /// on the node that holds the words: on one round the empty state nobody hears
  /// it, as the title is a node of its own there.
  final bool live;

  /// Whether the first button takes first focus as the empty state mounts, on a TV
  /// and on a page that a key opened, through an `InitialFocus` of its own that gives way to the
  /// screen's ("Buttons" above). True by default.
  ///
  /// False for a screen whose own `InitialFocus` names the primary already,
  /// as Home's states do once they land after its skeleton (plan 3E, Ruling
  /// 3E-38): the empty state then claims nothing, so it never brings back
  /// over the screen's choice a stop that was focused while the content
  /// loaded. Its buttons are stops all the same.
  final bool claimFocus;

  /// How much width its place has for it, where that is less than the window's
  /// between its gutters: a side sheet's or a panel's. Large text needs it to
  /// keep its words whole there. Null for a whole page. The empty state doesn't
  /// measure it, as a page may lay it into a list that asks for its height.
  final double? room;

  /// The line icon in the disc.
  final IconData icon;

  /// What the empty state says first. It is a parameter because the kit holds
  /// no strings.
  final String title;

  /// A line or two under the title, or null for none.
  final String? body;

  /// The main action: the one filled button. Null for none.
  final NfAction? primary;

  /// The other action: a tonal button after the primary. Null for none.
  final NfAction? secondary;

  /// One action more, a tonal button after the secondary, for a state that
  /// can't do with two. Null for none.
  final NfAction? tertiary;

  /// Whether the empty state says something went wrong: the icon turns the
  /// danger text colour.
  final bool error;

  /// The widest the title and the body are in [context], for what a page sets
  /// under them in the same column.
  ///
  /// In large text a line holds as many letters as at 100 %, as far as the
  /// window has room between its gutters (plan 7C, R5).
  static double textWidthOf(BuildContext context) {
    final tokens = context.nf;
    final most = tokens.sizes.emptyBodyMax;
    final size = tokens.typography.body.fontSize!;
    final scale = MediaQuery.textScalerOf(context).scale(size) / size;
    final room = MediaQuery.sizeOf(context).width - 2 * tokens.spacing.gutter;
    return math.max(most, math.min(most * scale, room));
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final colors = tokens.colors, sizes = tokens.sizes;
    final type = tokens.typography;
    final body = this.body;
    final cap = BoxConstraints(
      maxWidth: math.min(textWidthOf(context), room ?? double.infinity),
    );
    final titleStyle = type.titleM.copyWith(
      color: colors.text1,
      decoration: TextDecoration.none,
    );
    final bodyStyle = type.body.copyWith(
      color: colors.text2,
      decoration: TextDecoration.none,
    );
    // A word that is longer than such a line makes both texts smaller, down to
    // 100 % (plan 7C, R5).
    final scaler = nfWordScalerOf(
      context,
      [(title, titleStyle), if (body != null) (body, bodyStyle)],
      width: cap.maxWidth,
      least: 1,
    );
    final actions = _buttons();
    final Widget titled = ConstrainedBox(
      constraints: cap,
      child: Text(
        title,
        textAlign: TextAlign.center,
        style: titleStyle,
        textScaler: scaler,
      ),
    );
    final Widget? said = body == null
        ? null
        : ConstrainedBox(
            constraints: cap,
            child: Text(
              body,
              textAlign: TextAlign.center,
              style: bodyStyle,
              textScaler: scaler,
            ),
          );
    final Widget block = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        // The disc and its icon are for the eye.
        DecoratedBox(
          key: _discKey,
          decoration: BoxDecoration(
            color: colors.surface3,
            shape: BoxShape.circle,
          ),
          child: SizedBox.square(
            dimension: sizes.emptyDisc,
            child: Center(
              child: Icon(
                icon,
                size: sizes.emptyIcon,
                color: error ? colors.dangerText : colors.text1,
              ),
            ),
          ),
        ),
        SizedBox(height: sizes.emptyGapDisc),
        if (live && said != null)
          _heading(
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                titled,
                SizedBox(height: sizes.emptyGapTitle),
                said,
              ],
            ),
          )
        else ...[
          _heading(titled),
          if (said != null) ...[SizedBox(height: sizes.emptyGapTitle), said],
        ],
        if (actions.isNotEmpty) ...[
          SizedBox(height: sizes.emptyGapBody),
          actionsOf(context, actions),
        ],
      ],
    );
    // The first button takes first focus, as a screen's does: on a TV, and
    // elsewhere on a page that a key opened (KeyEntryFocus). So a key pressed
    // meanwhile keeps its focus (1C Ruling 151), and it gives way to the
    // screen's own InitialFocus when that names another stop that is there (1C
    // Rulings 160 and 164). One that claims no focus leaves it to the screen's
    // (plan 3E, Ruling 3E-38).
    final first = actions.isEmpty || !claimFocus ? null : actions.first.stopId;
    return first == null
        ? block
        : yieldingInitialFocus(stopId: first, child: block);
  }

  /// The heading that [words] are, a node of its own.
  Widget _heading(Widget words) => Semantics(
    container: true,
    liveRegion: live,
    header: true,
    headingLevel: 2,
    child: words,
  );

  /// The buttons of the actions there are, the primary first.
  ///
  /// The first of them, the primary or the only button there is, is a stop, its
  /// action's or [_firstStop], which [InitialFocus] names.
  List<NfButton> _buttons() {
    return [
      for (final (at, action) in [?primary, ?secondary, ?tertiary].indexed)
        NfButton(
          label: action.label,
          onPressed: action.onPressed,
          style: at == 0 && primary != null
              ? NfButtonStyle.filled
              : NfButtonStyle.tonal,
          size: NfButtonSize.l,
          labelLines: buttonLines,
          icon: action.icon,
          stopId: action.stopId ?? (at == 0 ? _firstStop : null),
        ),
    ];
  }

  /// How many lines the label of an empty state's button may take. The longest
  /// that the app has in any language needs three at 200 % on a small phone.
  static const int buttonLines = 3;

  /// [buttons] laid out as an empty state's are ("Buttons" above), for a page
  /// that has more between its words and them, as Home's first run has. They are
  /// of size L and have [buttonLines] for their labels.
  static Widget actionsOf(BuildContext context, List<NfButton> buttons) {
    final NfTokens(:device, :sizes) = context.nf;
    if (buttons.length == 1) return buttons.single;
    return _Actions(
      gap: sizes.emptyGapButtons,
      stackWidth: sizes.emptyStackWidth,
      alwaysStack:
          device == DeviceClass.phone &&
          buttons.length == 2 &&
          _longLabels(buttons),
      children: buttons,
    );
  }

  /// Whether the labels of two [buttons] are longer than the board allows side
  /// by side on a phone.
  static bool _longLabels(List<NfButton> buttons) =>
      buttons.fold(0, (length, button) => length + button.label.length) >
      _stackAbove;
}

/// The buttons of an empty state, two or three, side by side or stacked
/// (FB-EMPTY-STATE).
///
/// They lie side by side, each at its natural width and [gap] apart, when all
/// fit in the width the parent gives and [alwaysStack] is false. Otherwise they
/// are stacked, one above the other [gap] apart, each [stackWidth] wide, or as
/// wide as the widest needs if that is more, and never wider than the parent.
///
/// "Fit" is measured, from the buttons' natural widths. The board states it as
/// two labels of more than 26 characters together, which is [alwaysStack]; that
/// rule is not enough alone, because the width a label needs follows the text
/// size, so at 200 % text two short labels may not fit either. For three the
/// board has no such rule, and what fits decides alone.
///
/// Side by side the primary lies at the start; stacked it lies above.
class _Actions extends MultiChildRenderObjectWidget {
  const _Actions({
    required this.gap,
    required this.stackWidth,
    required this.alwaysStack,
    required super.children,
  }) : assert(children.length > 1);

  /// The space between the buttons, across or down.
  final double gap;

  /// The width of each button when they are stacked, at the least.
  final double stackWidth;

  /// Whether the buttons are stacked even where both fit side by side.
  final bool alwaysStack;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderActions(
    gap: gap,
    stackWidth: stackWidth,
    alwaysStack: alwaysStack,
    textDirection: Directionality.of(context),
  );

  @override
  void updateRenderObject(BuildContext context, _RenderActions renderObject) {
    renderObject
      ..gap = gap
      ..stackWidth = stackWidth
      ..alwaysStack = alwaysStack
      ..textDirection = Directionality.of(context);
  }
}

class _ActionsParentData extends ContainerBoxParentData<RenderBox> {}

class _RenderActions extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _ActionsParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _ActionsParentData> {
  _RenderActions({
    required this._gap,
    required this._stackWidth,
    required this._alwaysStack,
    required this._textDirection,
  });

  double _gap;
  set gap(double value) {
    if (_gap == value) return;
    _gap = value;
    markNeedsLayout();
  }

  double _stackWidth;
  set stackWidth(double value) {
    if (_stackWidth == value) return;
    _stackWidth = value;
    markNeedsLayout();
  }

  bool _alwaysStack;
  set alwaysStack(bool value) {
    if (_alwaysStack == value) return;
    _alwaysStack = value;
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
    if (child.parentData is! _ActionsParentData) {
      child.parentData = _ActionsParentData();
    }
  }

  /// The width all take side by side, each at its natural width.
  double get _naturalWidth => getChildrenAsList().fold(
    _gap * (childCount - 1),
    (width, button) => width + button.getMaxIntrinsicWidth(double.infinity),
  );

  /// Whether the buttons lie side by side in [width].
  bool _sideBySide(double width) => !_alwaysStack && _naturalWidth <= width;

  /// The width each button takes in a stack that has all the room it wants.
  double get _widestStack => getChildrenAsList().fold(
    _stackWidth,
    (width, button) =>
        math.max(width, button.getMaxIntrinsicWidth(double.infinity)),
  );

  /// The width each button has when they are stacked in [width].
  double _stackedWidth(double width) => math.min(_widestStack, width);

  @override
  double computeMinIntrinsicWidth(double height) => math.min(
    computeMaxIntrinsicWidth(height),
    getChildrenAsList().fold(
      0,
      (width, button) => math.max(width, button.getMinIntrinsicWidth(height)),
    ),
  );

  @override
  double computeMaxIntrinsicWidth(double height) =>
      _alwaysStack ? _widestStack : _naturalWidth;

  double _intrinsicHeight(
    double width,
    double Function(RenderBox child, double width) heightOf,
  ) {
    final buttons = getChildrenAsList();
    if (_sideBySide(width)) {
      return buttons.fold(
        0,
        (height, button) => math.max(height, heightOf(button, double.infinity)),
      );
    }
    final across = _stackedWidth(width);
    return buttons.fold(
      _gap * (childCount - 1),
      (height, button) => height + heightOf(button, across),
    );
  }

  @override
  double computeMinIntrinsicHeight(double width) => _intrinsicHeight(
    width,
    (child, width) => child.getMinIntrinsicHeight(width),
  );

  @override
  double computeMaxIntrinsicHeight(double width) => _intrinsicHeight(
    width,
    (child, width) => child.getMaxIntrinsicHeight(width),
  );

  @override
  Size computeDryLayout(BoxConstraints constraints) =>
      _solve(constraints, ChildLayoutHelper.dryLayoutChild).size;

  @override
  void performLayout() {
    final solved = _solve(constraints, ChildLayoutHelper.layoutChild);
    size = solved.size;
    for (final (at, button) in getChildrenAsList().indexed) {
      (button.parentData! as _ActionsParentData).offset = solved.offsets[at];
    }
  }

  /// Sizes the buttons' room and places them for [constraints], laying them out
  /// with [layoutChild] (or asking for the size they would have).
  ({Size size, List<Offset> offsets}) _solve(
    BoxConstraints constraints,
    Size Function(RenderBox child, BoxConstraints constraints) layoutChild,
  ) {
    final beside = _sideBySide(constraints.maxWidth);
    final width = _stackedWidth(constraints.maxWidth);
    final room = beside
        ? constraints.loosen()
        : BoxConstraints(
            minWidth: width,
            maxWidth: width,
            maxHeight: constraints.maxHeight,
          );
    final sizes = [
      for (final button in getChildrenAsList()) layoutChild(button, room),
    ];
    if (!beside) {
      final offsets = <Offset>[];
      var top = 0.0;
      for (final button in sizes) {
        offsets.add(Offset(0, top));
        top += button.height + _gap;
      }
      return (
        size: constraints.constrain(Size(width, top - _gap)),
        offsets: offsets,
      );
    }
    final size = constraints.constrain(
      Size(
        sizes.fold(
          _gap * (sizes.length - 1),
          (width, button) => width + button.width,
        ),
        sizes.fold(0, (height, button) => math.max(height, button.height)),
      ),
    );
    // The first lies at the start, each other after the one before it, in the
    // middle of the height.
    final rtl = _textDirection == TextDirection.rtl;
    final offsets = <Offset>[];
    var start = 0.0;
    for (final button in sizes) {
      offsets.add(
        Offset(
          rtl ? size.width - start - button.width : start,
          (size.height - button.height) / 2,
        ),
      );
      start += button.width + _gap;
    }
    return (size: size, offsets: offsets);
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);
}
