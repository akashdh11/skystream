import 'dart:math' as math;
import 'dart:ui' show Clip, Color, FontWeight, Offset, Radius;

import 'package:flutter/foundation.dart'
    show ValueChanged, ValueListenable, VoidCallback, immutable;
import 'package:flutter/gestures.dart' show PointerDownEvent;
import 'package:flutter/painting.dart'
    show
        AlignmentDirectional,
        BorderRadius,
        BoxDecoration,
        EdgeInsets,
        EdgeInsetsDirectional,
        RoundedRectangleBorder,
        ShapeDecoration,
        StadiumBorder,
        TextScaler,
        TextSpan;
import 'package:flutter/rendering.dart'
    show
        HitTestBehavior,
        PaintingContext,
        PipelineOwner,
        RenderBox,
        RenderProxyBox;
import 'package:flutter/services.dart' show SystemMouseCursors;
import 'package:flutter/widgets.dart'
    show
        Align,
        AlwaysStoppedAnimation,
        BuildContext,
        Center,
        Column,
        CrossAxisAlignment,
        DecoratedBox,
        Expanded,
        FadeTransition,
        Flexible,
        Focus,
        FocusNode,
        Icon,
        IconData,
        Key,
        LayoutBuilder,
        Listener,
        MainAxisSize,
        Matrix4,
        MediaQuery,
        MouseRegion,
        Padding,
        PositionedDirectional,
        Row,
        Semantics,
        SingleChildRenderObjectWidget,
        SizedBox,
        Stack,
        State,
        StatefulWidget,
        ValueKey,
        Widget;

import '../../adaptive/adaptive_types.dart' show DeviceClass, WindowClass;
import '../../adaptive/form_factor.dart' show FormFactor;
import '../../focus/focus_group.dart'
    show FocusEntry, FocusGroup, FocusGroupKind;
import '../../input/input_modality.dart' show InputModality;
import '../../tokens/nf_colors.dart' show NfColors;
import '../../tokens/nf_sizes.dart' show NfSizes;
import '../../tokens/nf_tokens.dart' show NfContext, NfTokens;
import '../../tokens/nf_type.dart' show scaledLineHeight;
import '../../tokens/nf_units.dart' show tvPx;
import '../controls/nf_badge.dart' show NfBadge, NfBadgeTone;
import '../controls/nf_button.dart' show NfButton, NfButtonSize, NfButtonStyle;
import '../controls/nf_button_line.dart' show NfButtonLine;
import '../controls/nf_count_badge.dart' show NfCountBadge;
import '../controls/nf_icon_button.dart' show NfIconButton, NfIconButtonStyle;
import '../controls/nf_switch.dart' show NfSwitch;
import '../icons/nf_icons.dart' show NfIcons;
import '../interaction/nf_interactive.dart'
    show NfInteractionKind, NfInteractive;
import '../interaction/nf_touch_target.dart' show NfTouchTarget;
import '../text/nf_cut_text.dart' show nfCutText;
import '../text/nf_fact_gaps.dart' show nfFactGapOf;
import '../text/nf_label_width.dart' show nfLinesScalerOf;
import 'nf_extension_tile.dart' show NfExtensionTile;
import 'nf_row.dart' show NfRowPlace;
import 'nf_row_card.dart' show NfRowCard;
import 'nf_row_frame.dart' show NfRowFrame;

/// How much of the tile shows in a row that is [NfExtensionRow.dimmed].
const double _dimmed = 0.6;

/// How many badges stand in a line of their own.
const int _badgesInLine = 2;

/// What a line of an [NfExtensionRow] says by its colour.
enum NfExtensionTone {
  /// What it is, and what needs nothing: a description, "Off", "Installed".
  quiet,

  /// Work that is under way, in the accent: "Updating to v12".
  work,

  /// It waits for the person: "nimbus.example needs a quick check".
  waiting,

  /// It went wrong: "Update to v12 failed".
  failed,
}

/// The second or the third line of an [NfExtensionRow].
@immutable
class NfExtensionLine {
  /// A line that says [text].
  const NfExtensionLine(
    this.text, {
    this.icon,
    this.tone = NfExtensionTone.quiet,
    this.lines = 1,
    this.live = false,
  }) : assert(lines == 1 || lines == 2, 'a line takes one line or two');

  /// What it says.
  final String text;

  /// The glyph before the text, in its colour, or null for none.
  final IconData? icon;

  /// The colour of both.
  final NfExtensionTone tone;

  /// How many lines it may take, and has room for: 1, or 2 for a sentence that
  /// must be read whole. It is the room and not the text's length, so give the
  /// texts that follow each other in one piece of work the same: with another
  /// the row changes its height, and its button moves from under the finger.
  final int lines;

  /// Whether a screen reader says the row by itself when this text comes or
  /// changes: for the start of some work and for its end. Not for what was so
  /// before, or a list would speak as it is scrolled.
  final bool live;
}

/// A badge beside the name in an [NfExtensionRow].
@immutable
class NfExtensionBadge {
  /// A badge that says [label], in the look of [tone].
  const NfExtensionBadge(this.label, {this.tone = NfBadgeTone.filled});

  /// What it says, as it is written: it is drawn in capitals.
  final String label;

  /// Its look: [NfBadgeTone.danger] for what is wrong with the extension.
  final NfBadgeTone tone;
}

/// A control of an [NfExtensionRow]: a button, while its work is under way a
/// spinner in that button's place, or a switch.
@immutable
class NfExtensionControl {
  /// A button that says [label] beside [icon]. It is white where the row [asks]
  /// for a press.
  const NfExtensionControl({
    required String this.label,
    required this.name,
    required IconData this.icon,
    required this.onPressed,
    this.asks = false,
  }) : spins = true,
       value = null,
       onChanged = null;

  /// A spinner. It takes no press, and it is a stop as the button is, so that
  /// focus stays where the work began.
  const NfExtensionControl.busy({required this.name, this.spins = true})
    : asks = false,
      label = null,
      icon = null,
      onPressed = null,
      value = null,
      onChanged = null;

  /// A switch that is on when [value] is true. A press calls [onChanged] with
  /// what it would be then; the switch moves once it is given that [value].
  const NfExtensionControl.toggle({
    required this.name,
    required bool this.value,
    required this.onChanged,
  }) : label = null,
       icon = null,
       onPressed = null,
       asks = false,
       spins = true;

  /// What the button says: "Install". Where a long word would leave the row's
  /// text no room, the button is a disc with [icon] and says this in its
  /// tooltip. Null for a spinner and a switch.
  final String? label;

  /// What a screen reader calls it, which names the extension: "Install
  /// Nimbus", "Installing Nimbus". A switch is called what the extension is, and
  /// it is read as on or off.
  final String name;

  /// The button's glyph. Null for a spinner and a switch.
  final IconData? icon;

  /// Called when the button is pressed. Null for a spinner, and for a button
  /// that can't be used now: it is dimmed, keeps its place, and is no stop.
  final VoidCallback? onPressed;

  /// Whether the button is the one thing that there is to do in a list where most
  /// rows need nothing: "Update". It is white then (`NfButtonStyle.filled`), and
  /// every other is quiet.
  final bool asks;

  /// Whether the switch is on. Null for a button and a spinner.
  final bool? value;

  /// Called when the switch is pressed. Null for one that can't be used now,
  /// which is dimmed, keeps its place, and is no stop.
  final ValueChanged<bool>? onChanged;

  /// Whether a spinner turns. False holds it still, for a weak TV, where a
  /// turning spinner takes frames that the page needs.
  final bool spins;
}

/// The grip at the start of an [NfExtensionRow], by which a finger or a mouse takes
/// the row to another place of its list. The page moves it: the row says where it
/// was taken, and draws itself as the page tells it.
///
/// It is for these two alone: no stop, and nothing that a screen reader hears. A
/// remote, the keys and a screen reader move the row from its options.
@immutable
class NfExtensionHandle {
  /// The grip of a row that is where it belongs, or in the hand.
  const NfExtensionHandle({
    required this.onTake,
    this.isTaken = false,
    this.slide,
  });

  /// Called with each pointer that comes down on the grip. Null for a row that has
  /// no other place: it has no grip, and its room for one stays, so that the tiles
  /// of a list stand under each other.
  final void Function(PointerDownEvent event)? onTake;

  /// Whether the row is in the person's hand, where the page draws it: its place in
  /// the card is empty meanwhile. It keeps its focus and is read as any other.
  final bool isTaken;

  /// How far under its place the row is drawn, within its card, while it goes to
  /// that place from another one: less than 0 is over it. Null for none.
  final ValueListenable<double>? slide;
}

/// An extension in a list of them (EXT-ROW; plan 6C, §4 and §5): its tile, its
/// name, two lines about it, and at its end a control, a switch or both. A repository
/// is the same row without a tile (EXT-REPO-ROW), with a [count] and a
/// [chevron].
///
/// ## Two buttons
///
/// A press on the row calls [onTap], and one on its [control] is the control's
/// alone. A long press, a right click, Shift+F10, the Menu key and OK held down
/// ask for the row's options on either of them.
///
/// They are two focus stops, [stopId] and `<stopId>.control`, in a `FocusGroup`
/// of the row's own, `<stopId>.row`. The end direction goes from the row to its
/// control and the start direction back; with [leavesAtEnd] it goes on from there
/// to what stands beside the list. In a list that is one group round its
/// rows, Up and Down stay in their column where the next row has a control, and
/// else go to that row itself.
///
/// One that is there and can be switched off has a [toggle] after its control: a
/// third stop, `<stopId>.toggle`. It stands there whatever the control is, so what
/// a press began or ended before it never comes under the finger as a switch.
///
/// ## Work keeps the focus
///
/// A control that becomes a spinner, and a spinner that becomes a button, are
/// one stop, so focus on it stays. When the control goes, focus that was on it
/// goes to the row, also when a dialog or a panel lies over the page just then
/// and gives the focus back later. The row moves focus at no other time.
///
/// ## Height
///
/// A row is as high as [extentOf] says for what it holds, whatever its texts
/// say, so a list of a thousand knows where each lies before it builds any. A
/// line or a note without a text keeps its room, and the words that are there
/// stand in the middle of the height. A text that is too long is cut with an
/// ellipsis: first the version and then the name, which share a line, and each
/// of the two lines by itself. A badge and a button are never squeezed for
/// them.
///
/// From 150 % text a [note] takes one line more, in a compact window the [line]
/// does too, and in a compact or a medium one the name does, with the badges on
/// lines of their own under it, two to a line. There the version is cut before
/// the name is set smaller, for which only the dots need room; and the name is
/// cut once it is as small as the lines under it, or smaller where one of its
/// words has no room at that. In a compact window the badges stand there at any
/// text size, unless one stands alone in a row with no control; and the control
/// stands under the text from 150 % on, and wherever the [note] may take two
/// lines, which would find no room beside it. A switch is narrow and stays
/// beside those.
///
/// ## The card
///
/// Off a TV the row draws its part of the group's card, which [place] names, as
/// `NfRow` does, and the two may lie in one card. On a TV it is a card of its
/// own: focus fills it white, and while its control has the focus it is a step
/// lighter. The gaps between a TV's rows, `NfSizes.rowsApart`, are the page's.
///
/// Where the page draws one card round all of its rows, [frame] leaves a row its
/// line, or nothing.
///
/// ## In a list to choose from
///
/// Where a row opens something beside the list, [chosen] says whether what is
/// there is its own: the row is filled then, and a screen reader hears that it is
/// selected.
///
/// ## A screen reader
///
/// The row is one button, read as its name, its badges, its two lines and its
/// count. The control is another, called by `NfExtensionControl.name`.
///
/// ## Keys
///
/// In a list whose rows come and go, each row needs a key of its own. Its parts
/// have keys named by the stop, by which a test reads the row in any language:
/// `'$stopId.fill'` (the card), `.handle`, `.tile`, `.name`, `.line`, `.note`,
/// `.count`, `.chevron` and `.switch`.
class NfExtensionRow extends StatefulWidget {
  /// The row of an extension, or of a repository.
  const NfExtensionRow({
    super.key,
    required this.name,
    this.version,
    this.badges = const [],
    this.handle,
    this.picture,
    this.monogram,
    this.line,
    this.note,
    this.count,
    this.countLabel,
    this.chevron = false,
    this.control,
    this.toggle,
    this.dimmed = false,
    this.open = false,
    this.chosen,
    this.place = NfRowPlace.only,
    this.frame = NfRowFrame.group,
    required this.onTap,
    this.onOptions,
    required this.stopId,
    this.order,
    this.leavesAtEnd = false,
    this.autofocus = false,
  });

  /// What the extension is called.
  final String name;

  /// Its version, quieter after the name. Null for none.
  final String? version;

  /// The badges after the name, or under it.
  final List<NfExtensionBadge> badges;

  /// The grip at the row's start that it is moved by. Null for none, and a TV draws
  /// none. The row is as high with it as without.
  final NfExtensionHandle? handle;

  /// The logo on its tile (`NfExtensionTile.picture`). Null for none.
  final Widget? picture;

  /// The letter on its tile where there is no [picture]. Null for neither tile
  /// nor picture, as in a repository's row.
  final String? monogram;

  /// The second line: where it comes from and what it is. Null for none.
  final NfExtensionLine? line;

  /// The third line: how things stand with it, else what it is for. Null for
  /// none.
  final NfExtensionLine? note;

  /// What is new behind the row, at its end: "2 new". Null for nothing.
  final String? count;

  /// What a screen reader says for [count], where that is a number alone. Null
  /// for [count] as it stands.
  final String? countLabel;

  /// Whether a chevron at the row's end says that it opens a page.
  final bool chevron;

  /// The button or the spinner at the row's end, or a switch that is all there is
  /// to a row. Null for none.
  final NfExtensionControl? control;

  /// The switch after the [control], or alone: [NfExtensionControl.toggle]. Null
  /// for none.
  final NfExtensionControl? toggle;

  /// Whether the row steps back: an extension that is off or was just removed.
  /// Its tile fades to 60 %, and its words are a shade quieter, each still at
  /// 4.5:1 and more. It is pressed, focused and read as any other.
  final bool dimmed;

  /// Whether what the row opened beside itself is open, its menu say. The row is
  /// tinted for as long.
  final bool open;

  /// Whether what stands beside the list is this row's. Null in a list that has
  /// nothing beside it.
  final bool? chosen;

  /// Where the row lies in its group.
  final NfRowPlace place;

  /// What the row draws of the card it lies in, off a TV.
  final NfRowFrame frame;

  /// Called when the row is pressed.
  final VoidCallback onTap;

  /// Called when the row's options are asked for, on the row or on its control:
  /// with where the pointer was, or null, for a key or a screen reader, when a
  /// menu opens under what has focus. Null for a row with none. Whether it is
  /// null stays the same for the row's life.
  final void Function(Offset? at)? onOptions;

  /// The id of the row's `FocusStop`, which the control's begins with.
  final String stopId;

  /// The row's place in its list, its index, for a list that builds lazily or
  /// whose rows come and go.
  final int? order;

  /// Whether the end direction leaves the row from its last button for what
  /// stands beside its list (`FocusGroup.leavesAtEnd`), else the focus stays.
  final bool leavesAtEnd;

  /// Whether the row takes focus when it first builds.
  final bool autofocus;

  /// How high a row is that holds what is said here, with its part of the card
  /// and without the gap that a TV's page leaves under it.
  ///
  /// Each part is said as the row is given it: whether it has a [tile] and a
  /// [control], how many [badges], and how many lines its line and its note may
  /// take (`NfExtensionLine.lines`), 0 for none. A control counts as long as it
  /// is there, busy or not, and so does a switch; [toggle] says that a switch is
  /// all there is.
  ///
  /// It adds up tokens and line heights, and measures no text.
  static double extentOf({
    required NfTokens tokens,
    required TextScaler scaler,
    required WindowClass window,
    required NfRowPlace place,
    NfRowFrame frame = NfRowFrame.group,
    bool tile = true,
    int badges = 0,
    int lineLines = 1,
    int noteLines = 0,
    bool control = false,
    bool toggle = false,
  }) =>
      _Heights(
        tokens: tokens,
        scaler: scaler,
        window: window,
        tile: tile,
        badges: badges,
        lineLines: lineLines,
        noteLines: noteLines,
        control: control,
        toggle: toggle,
      ).row +
      (tokens.device == DeviceClass.tv
          ? 0
          : NfRowCard.heightOf(
              tokens.sizes,
              opens: place.opens,
              closes: place.closes,
              frame: frame,
            ));

  /// How much of the height of a row at [place] is the card's: over the row, where
  /// it has the card's top, and in all, with what is under it. The rest is the
  /// row's own, wherever in the card it stands. Nothing on a TV.
  static ({double top, double all}) frameOf(NfTokens tokens, NfRowPlace place) {
    if (tokens.device == DeviceClass.tv) return (top: 0, all: 0);
    final NfRowPlace(:opens, :closes) = place;
    return (
      top: opens ? NfRowCard.rimOf(tokens.sizes) : 0,
      all: NfRowCard.heightOf(tokens.sizes, opens: opens, closes: closes),
    );
  }

  @override
  State<NfExtensionRow> createState() => _NfExtensionRowState();
}

/// The lengths across a row that no text changes.
class _Widths {
  _Widths(NfTokens tokens, {required bool tile, required bool handle})
    : padding = _paddingOf(tokens),
      handle = handle ? grip + 10 : 0,
      tileGap = tokens.device == DeviceClass.tv ? tvPx(21) : 14,
      tile = tile ? NfExtensionTile.sideOf(tokens.device) : 0,
      gap = tokens.sizes.mediaRowActionsGap,
      chevron = tokens.sizes.rowEndIcon;

  /// The grip's own width.
  static const double grip = 20;

  static double _paddingOf(NfTokens tokens) =>
      tokens.device == DeviceClass.tv ? tvPx(24) : 10;

  /// Between the row's edge and what is in it, on every side.
  final double padding;

  /// The grip with the gap after it, 0 for none.
  final double handle;

  /// The tile, 0 for none, and the gap after it.
  final double tile, tileGap;

  /// Before each thing at the row's end.
  final double gap;

  /// The chevron.
  final double chevron;

  /// Where what isn't the grip starts.
  double get start => padding + handle;

  /// Where the text starts.
  double get textStart => start + (tile == 0 ? 0 : tile + tileGap);
}

/// The heights of a row's parts: what [NfExtensionRow.extentOf] adds up, and
/// what the row lays itself out by.
class _Heights {
  factory _Heights({
    required NfTokens tokens,
    required TextScaler scaler,
    required WindowClass window,
    required bool tile,
    required int badges,
    required int lineLines,
    required int noteLines,
    required bool control,
    required bool toggle,
  }) {
    final sizes = tokens.sizes, type = tokens.typography;
    final tv = tokens.device == DeviceClass.tv;
    final small = window == WindowClass.compact;
    final large = tokens.typography.isLarge(scaler);
    final more = small && large ? 1 : 0;
    // On a small tablet too, large badges and a button leave a name no room.
    final namesMore = small || window == WindowClass.medium;
    final nameLines = namesMore && large ? 2 : 1;
    final gap = sizes.rowTextGap;
    final nameLine = scaledLineHeight(scaler, type.body);
    final textLine = scaledLineHeight(scaler, type.caption);
    final badge = NfBadge.heightIn(tokens, scaler);
    final badgeLines =
        badges > 0 && (namesMore && large || small && (control || badges > 1))
        ? (badges / _badgesInLine).ceil()
        : 0;
    final lines = lineLines == 0 ? 0 : lineLines + more;
    final notes = noteLines == 0 ? 0 : noteLines + (large ? 1 : 0);
    final text =
        nameLines * nameLine +
        badgeLines * (gap + badge) +
        (lines == 0 ? 0 : gap + lines * textLine) +
        (notes == 0 ? 0 : gap + notes * textLine);
    // A small button is too low for the letters of Hindi and Kannada at a large
    // text size.
    final size = tv || large ? NfButtonSize.m : NfButtonSize.s;
    final button = size == NfButtonSize.m ? sizes.buttonM : sizes.buttonS;
    // Beside a button, a sentence that must be read whole finds no room for it
    // on a small phone. Beside a switch it does.
    final under = control && small && (large || (noteLines > 1 && !toggle));
    final foot = under ? sizes.mediaRowLineGap + button : 0.0;
    final least = switch (tokens.device) {
      DeviceClass.phone || DeviceClass.tablet => notes == 0 ? 72.0 : 92.0,
      DeviceClass.desktop => notes == 0 ? 64.0 : 84.0,
      DeviceClass.tv => 0.0,
    };
    final padding = 2 * _Widths._paddingOf(tokens);
    final content = math.max(
      least - padding,
      [
            if (tile) NfExtensionTile.sideOf(tokens.device),
            if (control && !under) button,
          ].fold(text, math.max) +
          foot,
    );
    return _Heights._(
      gap: gap,
      nameLine: nameLine,
      nameLines: nameLines,
      badge: badge,
      badgeLines: badgeLines,
      textLine: textLine,
      lineLines: lines,
      noteLines: notes,
      size: size,
      button: button,
      under: under,
      foot: foot,
      content: content,
      row: padding + content,
    );
  }

  const _Heights._({
    required this.gap,
    required this.nameLine,
    required this.nameLines,
    required this.badge,
    required this.badgeLines,
    required this.textLine,
    required this.lineLines,
    required this.noteLines,
    required this.size,
    required this.button,
    required this.under,
    required this.foot,
    required this.content,
    required this.row,
  });

  /// Between two lines of text.
  final double gap;

  /// A line of the name, a badge, and a line of the rest.
  final double nameLine, badge, textLine;

  /// How many lines the name, the badges of their own, the line and the note
  /// have: 0 for badges that stand beside the name.
  final int nameLines, badgeLines, lineLines, noteLines;

  /// The control's size, and how high it is drawn.
  final NfButtonSize size;
  final double button;

  /// Whether the control stands under the text, and how much of the inside it
  /// then takes with the gap over it.
  final bool under;
  final double foot;

  /// The inside of the row's padding.
  final double content;

  /// The whole row, without its part of the card.
  final double row;

  /// The middle of the control, from the top of the inside.
  double get controlAt => under ? content - button / 2 : content / 2;
}

class _NfExtensionRowState extends State<NfExtensionRow> {
  late final FocusNode _rowNode = FocusNode()..addListener(_handleFocus);

  /// The control's node, once the row has had one: the row's own, so that
  /// whatever draws the control, a pill, a disc or a spinner, is one stop.
  FocusNode? _controlNode;

  /// The switch's node, once the row has had one after its control.
  FocusNode? _toggleNode;

  /// The part that went or was dimmed while something lay over the page that will
  /// give it the focus back. Its node then stays, for the row to take that.
  FocusNode? _owed;

  /// The part that went while it had the focus. Its node stays until the row has
  /// that: the engine would hand it to the part beside, and a second press of
  /// "Install" would switch off what has just come.
  FocusNode? _going;

  /// Whether the row was last built on a TV, which draws both with the focus.
  bool _tv = false;

  @override
  void didUpdateWidget(NfExtensionRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    final control = widget.control;
    _follow(
      _controlNode,
      isThere: control != null,
      isDim: control != null && _isDim(control),
    );
    _follow(_toggleNode, isThere: widget.toggle != null);
  }

  /// Sees to the focus of the part with [node]: one that went, or that can't be
  /// pressed any more, gives it to the row, now or once it gets it back.
  void _follow(FocusNode? node, {required bool isThere, bool isDim = false}) {
    if (node == null) return;
    if (isThere) {
      // The node keeps what it was told while nothing was drawn for it.
      node.skipTraversal = false;
      if (identical(node, _owed)) _owed = null;
      if (!isDim) return;
    }
    if (node.hasFocus) {
      _handOver(node);
    } else if (node.enclosingScope?.focusedChild == node) {
      // The part its page goes back to, though something else has focus.
      _owed = node;
    }
  }

  /// Whether [control] is a button that can't be pressed now. One that is dimmed
  /// while it has the focus gives it to the row, as one that goes does: the engine
  /// would take it for lost, and go to the switch beside it.
  static bool _isDim(NfExtensionControl control) =>
      control.value == null &&
      control.label != null &&
      control.onPressed == null;

  /// What the control's button does. It stays a stop, which does nothing, until
  /// the row has the focus it owes.
  VoidCallback? _pressOf(NfExtensionControl control) =>
      control.onPressed ?? (_stays(_controlNode) ? _nothing : null);

  /// Whether [node] stays, though its part went, until the row has its focus.
  bool _stays(FocusNode? node) =>
      node != null && (identical(node, _going) || identical(node, _owed));

  void _handOver(FocusNode going) {
    _going = going;
    _rowNode.requestFocus();
  }

  @override
  void dispose() {
    _rowNode.dispose();
    _controlNode?.dispose();
    _toggleNode?.dispose();
    super.dispose();
  }

  void _handleFocus() {
    if (!mounted) return;
    final paid = _owed?.hasFocus ?? false;
    if (paid) _rowNode.requestFocus();
    final gone = _going != null && !_going!.hasFocus;
    if (!paid && !gone && !_tv) return;
    setState(() {
      if (paid) _owed = null;
      if (gone) _going = null;
    });
  }

  static void _nothing() {}

  Key _key(String part) => ValueKey<String>('${widget.stopId}.$part');

  @override
  Widget build(BuildContext context) {
    final row = widget;
    final tokens = context.nf;
    _tv = tokens.device == DeviceClass.tv;
    final tiled = row.picture != null || row.monogram != null;
    final handle = _tv ? null : row.handle;
    final widths = _Widths(tokens, tile: tiled, handle: handle != null);
    final heights = _Heights(
      tokens: tokens,
      scaler: MediaQuery.textScalerOf(context),
      window: FormFactor.of(context).window,
      tile: tiled,
      badges: row.badges.length,
      lineLines: row.line?.lines ?? 0,
      noteLines: row.note?.lines ?? 0,
      control: row.control != null || row.toggle != null,
      toggle: (row.control ?? row.toggle)?.value != null,
    );
    final box = SizedBox(
      height: heights.row,
      // Whether the control's word fits beside the text is known here alone.
      child: LayoutBuilder(
        builder: (context, constraints) =>
            _layers(context, widths, heights, constraints.maxWidth),
      ),
    );
    return FocusGroup(
      id: '${row.stopId}.row',
      kind: FocusGroupKind.row,
      entry: FocusEntry.sameOrder,
      order: row.order,
      leavesAtEnd: row.leavesAtEnd,
      child: _tv
          ? box
          : NfRowCard(
              fillKey: _key('fill'),
              frame: row.frame,
              opens: row.place.opens,
              closes: row.place.closes,
              textStart: widths.textStart,
              child: _InCard(
                isTaken: handle?.isTaken ?? false,
                slide: handle?.slide,
                child: box,
              ),
            ),
    );
  }

  /// The row's own button, [width] wide, and over it, since it takes every
  /// pointer in its box, the control.
  Widget _layers(
    BuildContext context,
    _Widths widths,
    _Heights heights,
    double width,
  ) {
    final row = widget;
    final tokens = context.nf;
    final sizes = tokens.sizes;
    // On a TV focus is drawn by the row for both, once it shows at all.
    final shows = _tv && InputModality.of(context).focusVisible;
    final control = row.control;
    final under = heights.under;
    final padding = widths.padding;
    final chevron = row.chevron && !under ? widths.chevron + widths.gap : 0.0;
    // The switch is drawn wide enough for a finger, or in a box that is.
    final box = _switchBox(sizes, heights);
    final boxReach = math.max(0.0, sizes.touchTarget - box.width) / 2;
    final onWhite = shows && _rowNode.hasFocus;
    final toggle = row.toggle;
    final toggleRoom = toggle == null ? 0.0 : widths.gap + box.width;
    var controlWidth = 0.0, reach = 0.0;
    Widget? button;
    if (control?.value != null) {
      controlWidth = box.width;
      reach = boxReach;
      button = _toggle(
        control!,
        box,
        onWhite: onWhite,
        node: _controlNode ??= FocusNode()..addListener(_handleFocus),
        part: 'control',
        order: 1,
      );
    } else if (control != null) {
      final label = control.label;
      final pill = label == null
          ? double.infinity
          : NfButton.widthOf(context, label, size: heights.size, icon: true);
      final labelled = NfButtonLine.labelsFit(
        pill + toggleRoom,
        line:
            width -
            padding -
            (under ? widths.start : widths.textStart) -
            chevron,
        gap: widths.gap,
        alone: under,
      );
      if (labelled) {
        controlWidth = pill;
      } else {
        controlWidth = heights.button;
        // A disc is drawn inside a box for a finger; a TV has none.
        reach = math.max(0, sizes.touchTarget - heights.button) / 2;
      }
      button = _control(
        control,
        heights.size,
        labelled: labelled,
        onWhite: onWhite,
      );
    }
    if (toggle != null) {
      final drawn = _toggle(
        toggle,
        box,
        onWhite: onWhite,
        node: _toggleNode ??= FocusNode()..addListener(_handleFocus),
        part: 'toggle',
        order: 2,
      );
      button = button == null
          ? drawn
          : Row(
              mainAxisSize: MainAxisSize.min,
              spacing: math.max(0, widths.gap - reach - boxReach),
              children: [button, drawn],
            );
      reach = boxReach;
    }
    final target = math.max(sizes.touchTarget, heights.button);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        NfInteractive(
          kind: NfInteractionKind.row,
          onTap: row.onTap,
          onOptions: row.onOptions,
          focusNode: _rowNode,
          autofocus: row.autofocus,
          stopId: row.stopId,
          order: 0,
          selected: row.chosen,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.all(
              Radius.circular(_tv ? tokens.radii.tvRowTile : tokens.radii.card),
            ),
          ),
          builder: (context, state) => _body(
            tokens,
            widths,
            heights,
            white: state.tvFocus ? state.tvFill(tokens.colors) : null,
            faint: state.quietInk(tokens.colors),
            controlLit:
                shows &&
                (control != null && _controlNode!.hasFocus ||
                    toggle != null && _toggleNode!.hasFocus),
            controlRoom: under
                ? 0
                : (control == null ? 0 : widths.gap + controlWidth) +
                      toggleRoom,
          ),
        ),
        if (button != null)
          PositionedDirectional(
            start: under ? widths.start : widths.textStart,
            end: padding + chevron - reach,
            top: padding + heights.controlAt - target / 2,
            height: target,
            child: Align(
              alignment: AlignmentDirectional.centerEnd,
              child: button,
            ),
          ),
        for (final (part, node) in [
          if (control == null) ('control', _controlNode),
          if (toggle == null) ('toggle', _toggleNode),
        ])
          if (node != null && _stays(node))
            Focus(
              key: _key('$part.going'),
              focusNode: node,
              skipTraversal: true,
              includeSemantics: false,
              child: const SizedBox.shrink(),
            ),
        // The last, or the control would be another one as this comes and goes.
        if (_tv ? null : row.handle?.onTake case final onTake?)
          PositionedDirectional(
            key: _key('handle'),
            start: 0,
            top: 0,
            bottom: 0,
            // For a finger it reaches over the tile's edge.
            width: math.max(widths.start, sizes.touchTarget),
            child: MouseRegion(
              cursor: SystemMouseCursors.grab,
              child: Listener(
                // It takes the pointer from the row under it: a hold that has yet to
                // move asks for no options.
                behavior: HitTestBehavior.opaque,
                onPointerDown: onTake,
              ),
            ),
          ),
      ],
    );
  }

  /// The box a switch is drawn in, and that a TV's focus fills white: as high as
  /// a button would be, with the switch in its middle.
  static ({double width, double height}) _switchBox(
    NfSizes sizes,
    _Heights heights,
  ) {
    final track = sizes.switchTrack;
    final height = math.max(heights.button, track.height);
    return (width: track.width + height - track.height, height: height);
  }

  /// The switch that is the row's [part], in its [box].
  Widget _toggle(
    NfExtensionControl control,
    ({double width, double height}) box, {
    required bool onWhite,
    required FocusNode node,
    required String part,
    required int order,
  }) {
    final tokens = context.nf;
    final value = control.value!;
    final (:width, :height) = box;
    final onChanged = control.onChanged;
    return NfInteractive(
      kind: NfInteractionKind.control,
      onTap: onChanged == null ? null : () => onChanged(!value),
      onOptions: widget.onOptions,
      enabled: onChanged != null,
      focusNode: node,
      stopId: '${widget.stopId}.$part',
      order: order,
      semanticLabel: control.name,
      toggled: value,
      shape: NfTouchTarget.shape(
        tokens,
        const StadiumBorder(),
        height,
        width: width,
        onDesktop: true,
      ),
      builder: (context, state) => NfTouchTarget.wrap(
        tokens,
        height: height,
        width: width,
        onDesktop: true,
        surface: DecoratedBox(
          key: _key('switch'),
          decoration: ShapeDecoration(
            color: state.tvFocus ? state.tvFill(tokens.colors) : null,
            shape: const StadiumBorder(),
          ),
          child: Center(
            child: NfSwitch(
              value,
              onWhite: onWhite || state.tvFocus,
              enabled: onChanged != null,
            ),
          ),
        ),
      ),
    );
  }

  Widget _control(
    NfExtensionControl control,
    NfButtonSize size, {
    required bool labelled,
    required bool onWhite,
  }) {
    final node = _controlNode ??= FocusNode()..addListener(_handleFocus);
    final stopId = '${widget.stopId}.control';
    if (labelled) {
      return NfButton(
        label: control.label!,
        semanticLabel: control.name,
        icon: control.icon,
        style: control.asks ? NfButtonStyle.filled : NfButtonStyle.tonal,
        size: size,
        onPressed: _pressOf(control),
        onOptions: widget.onOptions,
        onWhite: onWhite,
        focusNode: node,
        stopId: stopId,
        order: 1,
      );
    }
    final busy = control.label == null;
    return NfIconButton(
      icon: control.icon ?? NfIcons.more,
      tooltip: control.label ?? control.name,
      name: control.name,
      style: busy
          ? NfIconButtonStyle.ghost
          : control.asks
          ? NfIconButtonStyle.filled
          : NfIconButtonStyle.tonal,
      size: size,
      busy: busy,
      spins: control.spins,
      // A spinner without one would be disabled, and lose its focus.
      onPressed: busy ? _nothing : _pressOf(control),
      onOptions: widget.onOptions,
      onWhite: onWhite,
      focusNode: node,
      stopId: stopId,
      order: 1,
    );
  }

  /// All that the row draws under its control, which it keeps [controlRoom]
  /// clear: on [white] where a TV's focus fills it, and a step lighter while
  /// that focus shows on the control ([controlLit]).
  Widget _body(
    NfTokens tokens,
    _Widths widths,
    _Heights heights, {
    required Color? white,
    required Color faint,
    required bool controlLit,
    required double controlRoom,
  }) {
    final row = widget;
    final colors = tokens.colors;
    final onWhite = white != null;
    final count = row.count;
    final face = Padding(
      padding: EdgeInsets.all(widths.padding),
      child: Padding(
        padding: EdgeInsetsDirectional.only(bottom: heights.foot),
        child: Row(
          children: [
            if (widths.handle > 0)
              SizedBox(
                width: widths.handle,
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: row.handle?.onTake == null
                      ? null
                      : Icon(
                          NfIcons.dragHandle,
                          size: _Widths.grip,
                          color: colors.text3,
                        ),
                ),
              ),
            if (widths.tile > 0) ...[
              _dim(
                NfExtensionTile(
                  key: _key('tile'),
                  picture: row.picture,
                  monogram: row.monogram ?? '',
                  onWhite: onWhite,
                ),
              ),
              SizedBox(width: widths.tileGap),
            ],
            Expanded(
              child: _text(tokens, heights, onWhite: onWhite, faint: faint),
            ),
            if (count != null) ...[
              SizedBox(width: widths.gap),
              NfCountBadge.said(
                key: _key('count'),
                label: count,
                semanticsLabel: row.countLabel,
                onWhite: onWhite,
              ),
            ],
            SizedBox(width: controlRoom),
            if (row.chevron) ...[
              SizedBox(width: widths.gap),
              Icon(
                NfIcons.chevronForward,
                key: _key('chevron'),
                size: widths.chevron,
                color: onWhite ? colors.onWhite1 : colors.text3,
              ),
            ],
          ],
        ),
      ),
    );
    final tint = row.open || (row.chosen ?? false) ? colors.accentTint : null;
    final Color? fill;
    if (!_tv) {
      fill = tint;
    } else if (white != null) {
      fill = white;
    } else {
      final rest = controlLit ? colors.surface3 : colors.surface1;
      fill = tint == null ? rest : Color.alphaBlend(tint, rest);
    }
    return DecoratedBox(
      key: _key(_tv ? 'fill' : 'tint'),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.all(
          Radius.circular(_tv ? tokens.radii.tvRowTile : tokens.radii.card),
        ),
      ),
      child: SizedBox(height: heights.row, child: face),
    );
  }

  /// The tile, as strong as the row is drawn. It stands in the same place of the
  /// tree either way, so a picture in it isn't loaded again as the row dims; at
  /// full strength it costs no layer.
  Widget _dim(Widget child) => FadeTransition(
    opacity: widget.dimmed
        ? const AlwaysStoppedAnimation(_dimmed)
        : const AlwaysStoppedAnimation(1),
    child: child,
  );

  /// The name with its version and its badges, the line and the note. [faint] is
  /// the ink of the quietest of them, off a TV.
  Widget _text(
    NfTokens tokens,
    _Heights heights, {
    required bool onWhite,
    required Color faint,
  }) {
    final row = widget;
    final colors = tokens.colors;
    final caption = tokens.typography.caption;
    final version = row.version, line = row.line, note = row.note;
    final own = heights.badgeLines > 0;
    final quiet = onWhite
        ? colors.onWhite3
        : _tv
        ? _tvCaption(colors)
        : faint;
    final Color ink;
    if (onWhite) {
      ink = row.dimmed ? colors.onWhite2 : colors.onWhite1;
    } else {
      ink = row.dimmed ? colors.text2 : colors.text1;
    }
    final nameStyle = tokens.typography.body.copyWith(
      fontWeight: FontWeight.w600,
      color: ink,
    );
    Widget nameAt(TextScaler? scaler) => nfCutText(
      context,
      key: _key('name'),
      TextSpan(
        text: row.name,
        children: [
          if (version != null)
            TextSpan(
              text: '  $version',
              style: caption.copyWith(color: quiet),
            ),
        ],
      ),
      nameStyle,
      line: heights.nameLine,
      lines: heights.nameLines,
      scaler: scaler,
      name: row.name,
    );
    final name = heights.nameLines > 1
        ? LayoutBuilder(
            builder: (context, constraints) => nameAt(
              // Only the dots need room behind the name: they take the place of
              // a version that has none.
              nfLinesScalerOf(
                context,
                version == null ? row.name : '${row.name}\u2026',
                nameStyle,
                width: constraints.maxWidth,
                lines: heights.nameLines,
                least: MediaQuery.textScalerOf(context)
                    .scale(caption.fontSize!),
                isName: true,
              ),
            ),
          )
        : nameAt(null);
    Widget badge(NfExtensionBadge badge) =>
        NfBadge(label: badge.label, tone: badge.tone, onWhite: onWhite);
    final gap = nfFactGapOf(tokens.device);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (own || row.badges.isEmpty)
          name
        else
          Row(
            children: [
              Flexible(child: name),
              for (final one in row.badges) ...[
                SizedBox(width: gap),
                badge(one),
              ],
            ],
          ),
        if (own)
          for (var i = 0; i < row.badges.length; i += _badgesInLine)
            Padding(
              padding: EdgeInsetsDirectional.only(top: heights.gap),
              child: Row(
                spacing: gap,
                children: [
                  for (final one in row.badges.skip(i).take(_badgesInLine))
                    Flexible(child: badge(one)),
                ],
              ),
            ),
        if (line != null)
          _line(
            tokens,
            line,
            key: _key('line'),
            gap: heights.gap,
            height: heights.textLine,
            lines: heights.lineLines,
            onWhite: onWhite,
            faint: faint,
          ),
        if (note != null)
          _line(
            tokens,
            note,
            key: _key('note'),
            gap: heights.gap,
            height: heights.textLine,
            lines: heights.noteLines,
            onWhite: onWhite,
            faint: faint,
          ),
      ],
    );
  }

  /// [line], with the [gap] over it. One that says nothing takes no room: what
  /// the row does say then stands in the middle of its height, which stays.
  Widget _line(
    NfTokens tokens,
    NfExtensionLine line, {
    required Key key,
    required double gap,
    required double height,
    required int lines,
    required bool onWhite,
    required Color faint,
  }) {
    if (line.text.trim().isEmpty) {
      return Semantics(key: key, child: const SizedBox.shrink());
    }
    final sizes = tokens.sizes;
    final color = _toneColor(
      tokens.colors,
      line.tone,
      onWhite: onWhite,
      faint: faint,
    );
    final style = tokens.typography.caption.copyWith(color: color);
    final icon = line.icon;
    final text = nfCutText(
      context,
      TextSpan(text: line.text),
      line.tone == NfExtensionTone.quiet
          ? style
          : style.copyWith(fontWeight: FontWeight.w600),
      line: height,
      lines: lines,
    );
    return Semantics(
      key: key,
      liveRegion: line.live,
      child: Padding(
        padding: EdgeInsetsDirectional.only(top: gap),
        child: icon == null
            ? text
            : Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: sizes.statusGap,
                children: [
                  SizedBox(
                    height: height,
                    child: Center(
                      child: Icon(icon, size: sizes.statusGlyph, color: color),
                    ),
                  ),
                  Expanded(child: text),
                ],
              ),
      ),
    );
  }

  /// What is quiet on a TV, never louder than the name of a dimmed row.
  Color _tvCaption(NfColors colors) =>
      widget.dimmed ? colors.text2 : colors.tvCaption;

  Color _toneColor(
    NfColors colors,
    NfExtensionTone tone, {
    required bool onWhite,
    required Color faint,
  }) => switch (tone) {
    NfExtensionTone.quiet when onWhite => colors.onWhite2,
    NfExtensionTone.quiet when _tv => _tvCaption(colors),
    NfExtensionTone.quiet => widget.dimmed ? faint : colors.text2,
    NfExtensionTone.work when onWhite => colors.onWhite1,
    NfExtensionTone.work => colors.accent,
    NfExtensionTone.waiting when onWhite => colors.onWhite1,
    NfExtensionTone.waiting => colors.text1,
    NfExtensionTone.failed when onWhite => colors.dangerOnWhite,
    NfExtensionTone.failed => colors.dangerText,
  };
}

/// What is in a row's part of the card: [child], drawn [slide] under its place, or not
/// at all while it [isTaken]. The card round it is drawn all the same.
class _InCard extends SingleChildRenderObjectWidget {
  const _InCard({
    required this.isTaken,
    required this.slide,
    required Widget super.child,
  });

  final bool isTaken;
  final ValueListenable<double>? slide;

  @override
  _RenderInCard createRenderObject(BuildContext context) =>
      _RenderInCard(isTaken: isTaken, slide: slide);

  @override
  void updateRenderObject(BuildContext context, _RenderInCard renderObject) =>
      renderObject
        ..isTaken = isTaken
        ..slide = slide;
}

class _RenderInCard extends RenderProxyBox {
  _RenderInCard({required this._isTaken, required this._slide});

  bool _isTaken;
  set isTaken(bool value) {
    if (value == _isTaken) return;
    _isTaken = value;
    markNeedsPaint();
  }

  ValueListenable<double>? _slide;
  set slide(ValueListenable<double>? value) {
    if (identical(value, _slide)) return;
    if (attached) {
      _slide?.removeListener(markNeedsPaint);
      value?.addListener(markNeedsPaint);
    }
    _slide = value;
    markNeedsPaint();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _slide?.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    _slide?.removeListener(markNeedsPaint);
    super.detach();
  }

  Offset get _at => Offset(0, _slide?.value ?? 0);

  @override
  void paint(PaintingContext context, Offset offset) {
    if (!_isTaken) super.paint(context, offset + _at);
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) =>
      transform.translateByDouble(0, _at.dy, 0, 1);
}
