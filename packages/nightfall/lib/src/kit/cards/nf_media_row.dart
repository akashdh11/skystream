import 'dart:math' as math;
import 'dart:ui'
    show CheckedState, Clip, Color, FontFeature, FontWeight, Offset, Radius;

import 'package:flutter/foundation.dart' show VoidCallback, immutable;
import 'package:flutter/painting.dart'
    show
        BorderRadius,
        BoxDecoration,
        EdgeInsets,
        EdgeInsetsDirectional,
        RoundedRectangleBorder,
        TextOverflow,
        TextPainter,
        TextScaler,
        TextSpan,
        TextStyle;
import 'package:flutter/rendering.dart' show BoxConstraints;
import 'package:flutter/services.dart' show KeyEvent;
import 'package:flutter/widgets.dart'
    show
        Align,
        AlignmentDirectional,
        AnimatedScale,
        BuildContext,
        Center,
        ClipRRect,
        ColoredBox,
        Column,
        ConstrainedBox,
        CrossAxisAlignment,
        DecoratedBox,
        DefaultTextStyle,
        ExcludeSemantics,
        Expanded,
        Focus,
        FocusManager,
        FocusNode,
        GestureDetector,
        Icon,
        IconData,
        IgnorePointer,
        InheritedWidget,
        Key,
        KeyEventResult,
        LayoutBuilder,
        Localizations,
        MainAxisSize,
        MediaQuery,
        MouseRegion,
        Padding,
        PositionedDirectional,
        RepaintBoundary,
        Row,
        Semantics,
        SizedBox,
        Stack,
        State,
        StatefulWidget,
        StatelessWidget,
        Text,
        Tween,
        TweenAnimationBuilder,
        ValueKey,
        Widget,
        WidgetState;

import '../../adaptive/adaptive_types.dart' show WindowClass;
import '../../adaptive/form_factor.dart' show FormFactor;
import '../../focus/focus_group.dart'
    show FocusEntry, FocusGroup, FocusGroupKind;
import '../../input/activation_keys.dart' show isActivationKey;
import '../../input/input_modality.dart' show InputModality;
import '../../input/options_key_handler.dart' show OptionsKeyHandler;
import '../../tokens/nf_colors.dart' show NfColors;
import '../../tokens/nf_motion.dart' show NfMotion;
import '../../tokens/nf_tokens.dart' show NfContext, NfTokens;
import '../../tokens/nf_type.dart' show lineStrut, scaledLineHeight;
import '../controls/nf_button_line.dart' show NfButtonLine, NfLineButton;
import '../controls/nf_check.dart' show NfCheck, NfCheckValue;
import '../controls/nf_icon_button.dart' show NfIconButtonStyle;
import '../feedback/nf_progress_bar.dart' show NfProgressBar;
import '../icons/nf_icons.dart' show NfIcons;
import '../interaction/nf_focus_ring.dart' show NfFocusRing, NfRingPlacement;
import '../interaction/nf_interactive.dart'
    show NfInteractionKind, NfInteractionState, NfInteractive;
import '../interaction/nf_state_layer.dart' show NfStateLayer;
import '../text/nf_cut_text.dart' show nfCutText;
import '../text/nf_letters_feet.dart' show NfLettersFeet;
import '../text/nf_own_way.dart' show NfOwnWay;

/// The keys of the row's parts, which the kit's tests read: the box it fills,
/// the box that paints its fill, its art, its lines of text, the slot of its
/// progress, and the line beside an episode.
const ValueKey<String> _rowKey = ValueKey<String>('nf.row');
const ValueKey<String> _surfaceKey = ValueKey<String>('nf.surface');
const ValueKey<String> _artKey = ValueKey<String>('nf.art');
const ValueKey<String> _linesKey = ValueKey<String>('nf.lines');
const ValueKey<String> _progressKey = ValueKey<String>('nf.progress');
const ValueKey<String> _lineKey = ValueKey<String>('nf.line');

/// The key of the art's growth, which the kit's test probes read
/// (`visualScale`).
const ValueKey<String> _scaleKey = ValueKey<String>('nf.scale');

/// How far a pointer over the row grows its art, as a poster card's.
const double _hoverScale = 1.05;

/// The end of the chevron's stop id, and its place among the row's stops:
/// after every action.
const String _chevronId = 'expand';
const int _chevronOrder = 1 << 30;

/// The colour a row's status is drawn in.
enum NfMediaRowTone {
  /// Text-2: on its way, waiting, paused.
  neutral,

  /// Green: done.
  success,

  /// Red: failed.
  danger,
}

/// The line of an [NfMediaRow] that says how things stand: "Completed · 1.9
/// GB".
@immutable
class NfMediaRowStatus {
  /// A status that says [text].
  const NfMediaRowStatus({
    this.icon,
    required this.text,
    this.tone = NfMediaRowTone.neutral,
    this.detail,
    this.lines = 1,
  }) : assert(
         lines >= 1 && lines <= mostLines,
         'a status takes from one line to $mostLines',
       );

  /// The most lines a status may take: more than any reason needs on the
  /// narrowest phone in large text, and an end for a text that is none.
  static const int mostLines = 12;

  /// The glyph before the text, in its colour, or null for none.
  final IconData? icon;

  /// What it says.
  final String text;

  /// The colour of the glyph and the text.
  final NfMediaRowTone tone;

  /// What follows the text, quieter, after a " · ": a size. Null for nothing.
  final String? detail;

  /// How many lines it may take, and has room for: 1, or more for a sentence that
  /// says what is wrong. [NfMediaRow.statusLinesOf] says how many it needs.
  final int lines;
}

/// A button at the end of an [NfMediaRow].
@immutable
class NfMediaRowAction {
  /// An action drawn as [icon] and called [label].
  const NfMediaRowAction({
    required this.id,
    required this.order,
    required this.icon,
    required this.label,
    required VoidCallback this.onPressed,
    this.danger = false,
    this.showLabel = false,
    this.quiet = false,
    this.busy = false,
  }) : assert(order > 0, 'the row itself has order 0');

  /// The ⋯, called [label]: the way to the row's options that can be seen. A
  /// press gives it focus and calls `NfMediaRow.onOptions`, which the row has
  /// to have, with null, as for a key: the menu opens under it. Its [id] is
  /// `more`, and it is [quiet].
  const NfMediaRowAction.more({
    required this.order,
    required this.label,
    this.busy = false,
  }) : id = 'more',
       icon = NfIcons.more,
       onPressed = null,
       danger = false,
       showLabel = false,
       quiet = true,
       assert(order > 0, 'the row itself has order 0');

  /// Its name in its row: its `FocusStop` is the row's `stopId`, a point and
  /// this.
  final String id;

  /// What the action is, among the actions of every row of the list, as a
  /// number over 0. Up and Down look for the same number in the next row, so
  /// Delete has one number wherever it stands (`FocusEntry.sameOrder`). A
  /// row's actions are in the order of theirs.
  final int order;

  /// Its glyph.
  final IconData icon;

  /// Its name: its tooltip, and what a screen reader calls it.
  final String label;

  /// Called when it is pressed. Null for the ⋯, which asks for the row's
  /// options.
  final VoidCallback? onPressed;

  /// Whether it destroys something.
  final bool danger;

  /// Whether [label] is drawn beside the glyph, where the row's text keeps
  /// enough of the line. In a compact window it never does, so there it is drawn
  /// only with large text, whose actions stand under it.
  final bool showLabel;

  /// Whether it has no fill though it comes first: for a bin that stands
  /// alone, which is no main action, and for every ⋯. A TV fills every action.
  final bool quiet;

  /// Whether what a press began is still going on: a spinner stands in the
  /// glyph's place, and the button takes no press and keeps focus.
  final bool busy;
}

/// The bar of an [NfMediaRow] with its caption and its percent: what the row's
/// `progress` normally builds, as high as the row's slot for it. A screen
/// reader hears the words and the figure, and nothing of the bar.
class NfMediaRowProgress extends StatelessWidget {
  /// A bar filled to [value] over [caption] and [percent].
  const NfMediaRowProgress({
    super.key,
    this.value,
    required this.caption,
    this.percent,
  });

  /// How far, as `NfProgressBar.value`: 0 is an empty bar and 1 a full one.
  /// Null is under way with no end in sight, a download whose size nobody
  /// knows, and draws dashes.
  final double? value;

  /// The words under the bar, at its start, cut where they are too long.
  final String caption;

  /// The figure under the bar, at its end, which is never cut. Null for none.
  final String? percent;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final sizes = tokens.sizes, colors = tokens.colors;
    final style = tokens.typography.caption.copyWith(
      color: _QuietInk.of(context) ?? colors.text3,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final percent = this.percent;
    final way = NfOwnWay.of(context, caption);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: sizes.progressGap,
      children: [
        NfProgressBar(value: value),
        SizedBox(
          height: scaledLineHeight(MediaQuery.textScalerOf(context), style),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: sizes.mediaRowProgressGap,
            children: [
              Expanded(
                child: NfLettersFeet(
                  child: Text(
                    caption,
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
                    textDirection: way.textDirection,
                    textAlign: way.textAlign,
                    style: style,
                    strutStyle: lineStrut(style),
                  ),
                ),
              ),
              if (percent != null)
                Text(
                  percent,
                  maxLines: 1,
                  softWrap: false,
                  strutStyle: lineStrut(style),
                  style: style.copyWith(
                    color: colors.text2,
                    fontWeight: FontWeight.w600,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// A row with art, two lines, how things stand, a bar and its actions
/// (CARD-13): a download, a show whose episodes open under it. With
/// [NfMediaRow.compact] it is one of those episodes, with no art.
///
/// It is as wide as its parent, and its padding, `NfSizes.mediaRowPadding`, is
/// inside its box: a list lays it out by as much past the page's gutters, so
/// that its content lies on them.
///
/// ## Height
///
/// A row is as high as [extentOf] says for what it holds, with the gap to the
/// next row below it, whatever its texts say: a list of hundreds knows where
/// each lies before it builds any. Texts that are too long are cut.
///
/// ## Actions
///
/// They stand at the row's end, beside its text, and above the row's own
/// control, so a tap in an action's 48 dp box is the action's alone. In a
/// compact window they stand under the text from 150 % text. Off a TV the
/// first is tonal and the others have no fill. On a TV all are tonal and lie
/// in the same places in every row.
///
/// ## Focus and keys
///
/// The row is a `FocusGroup` of its own, `<stopId>.row`, whose first stop is
/// the row itself, [stopId], then its actions, `<stopId>.<action id>`, and off
/// a TV a show's chevron, `<stopId>.expand`. Up and Down go to the same action
/// in the next row where the list is one group around its rows. The Menu key,
/// Shift+F10 and a right click on an action ask for the row's options, and so
/// does a press of its ⋯ ([NfMediaRowAction.more]).
///
/// ## Selecting
///
/// While [check] isn't null, a round check stands in front, a screen reader
/// hears a check box, and the actions are gone, though the row keeps its
/// height: [onTap] then ticks. A show's chevron stays, and opens it.
class NfMediaRow extends StatefulWidget {
  /// A row with [art].
  const NfMediaRow({
    super.key,
    required Widget this.art,
    required this.title,
    this.subtitle,
    this.status,
    this.note,
    this.progress,
    this.actions = const [],
    this.expanded,
    this.onExpand,
    this.expandLabel,
    this.check,
    this.checkLabel,
    required this.onTap,
    this.onOptions,
    required this.stopId,
    this.order,
    this.autofocus = false,
  }) : assert(
         (expanded == null) == (onExpand == null) &&
             (expanded == null) == (expandLabel == null),
         'a show says whether it is open, what opens it and what its chevron '
         'is called',
       );

  /// An episode of an open show: a smaller title, no art, and at its start its
  /// part of the line that runs down beside the show's episodes.
  const NfMediaRow.compact({
    super.key,
    required this.title,
    this.subtitle,
    this.status,
    this.note,
    this.progress,
    this.actions = const [],
    this.check,
    required this.onTap,
    this.onOptions,
    required this.stopId,
    this.order,
    this.autofocus = false,
  }) : art = null,
       expanded = null,
       onExpand = null,
       expandLabel = null,
       checkLabel = null;

  /// The art, which the row gives its size and its corners. Null for an
  /// episode. A screen reader doesn't hear it.
  final Widget? art;

  /// The first line. It may take two in a compact window when the row has art
  /// and no [subtitle], or three films of one series would look alike.
  final String title;

  /// The second line: which episode it is. Null for none.
  final String? subtitle;

  /// How things stand. Null for nothing.
  final NfMediaRowStatus? status;

  /// A quiet line under the status: a show's size. Null for none.
  final String? note;

  /// The bar and its caption under the text and the actions, normally a
  /// builder of the app's that makes an [NfMediaRowProgress] and hears of
  /// each tick by itself: neither the art nor the lines are built or painted
  /// again for one. Null for none. What it builds gets a slot of a fixed
  /// height.
  final Widget? progress;

  /// The buttons at the row's end, in the order of their `order`.
  final List<NfMediaRowAction> actions;

  /// For a show, whether its episodes show under it, which turns its chevron.
  /// Null for a row that doesn't open.
  final bool? expanded;

  /// Opens or closes the show: what its chevron does. On a TV the chevron is a
  /// picture and no button, so there [onTap] has to do it.
  final VoidCallback? onExpand;

  /// The chevron's name, for what it does now: its tooltip, and what a screen
  /// reader calls it. On a TV a screen reader says it of a press on the row.
  final String? expandLabel;

  /// Whether the row is ticked, or null while nobody is selecting.
  final NfCheckValue? check;

  /// What a screen reader hears of [check] beside ticked and not ticked: how
  /// many of a show's episodes are. iOS, Linux and Android before 16 have no
  /// word for [NfCheckValue.mixed] and say it is not ticked. Null for nothing.
  final String? checkLabel;

  /// Called when the row is pressed.
  final VoidCallback onTap;

  /// Called when the row's options are asked for, as `NfInteractive.onOptions`
  /// is: with where the pointer was, or null, for a key and for the ⋯
  /// ([NfMediaRowAction.more]), when a menu opens under what has focus.
  /// Whether it is null stays the same for the row's life.
  final void Function(Offset? at)? onOptions;

  /// The id of the row's `FocusStop`, which the ids of its actions begin with.
  final String stopId;

  /// The row's place in its list, its index, which Up and Down go by. A list
  /// that builds lazily gives it, and one whose rows come and go: without it a
  /// row that comes later is the last, wherever it stands.
  final int? order;

  /// Whether the row takes focus when it first builds.
  final bool autofocus;

  /// How high a row is that holds what is said here, the gap to the next row
  /// included: with [compact] an episode's row, else one with art.
  ///
  /// Each part is said as the row is given it: whether it has a [subtitle], a
  /// [note], a [progress] and any [actions], and how many lines its status may
  /// take, 0 for none. Actions count while they are hidden, as somebody is
  /// selecting, so the list stands still then.
  ///
  /// It adds up tokens and three line heights, and measures no text.
  static double extentOf({
    required NfTokens tokens,
    required TextScaler scaler,
    required WindowClass window,
    bool compact = false,
    bool subtitle = false,
    int statusLines = 0,
    bool note = false,
    bool progress = false,
    bool actions = false,
  }) => _Heights(
    tokens: tokens,
    scaler: scaler,
    window: window,
    compact: compact,
    subtitle: subtitle,
    statusLines: statusLines,
    note: note,
    progress: progress,
    actions: actions,
  ).extent;

  /// How many lines [status] needs in a row that [context] lays out [width]
  /// wide, [NfMediaRowStatus.mostLines] at most: what a list that knows its
  /// heights before it builds gives the row as [NfMediaRowStatus.lines], and
  /// [extentOf]. With [compact] it is an episode's row, else one with art; it has
  /// these [actions], and with [expands] a chevron. It is the same while
  /// somebody is picking and the row has a check in their place, so the list
  /// stands still then.
  ///
  /// It lays out the text, so a list asks once for each thing its rows say, and
  /// not for each row.
  static int statusLinesOf(
    BuildContext context,
    NfMediaRowStatus status, {
    required double width,
    bool compact = false,
    List<NfMediaRowAction> actions = const [],
    bool expands = false,
  }) {
    final tokens = context.nf;
    final sizes = tokens.sizes;
    final scaler = MediaQuery.textScalerOf(context);
    final small = FormFactor.of(context).window == WindowClass.compact;
    final stacked =
        small && actions.isNotEmpty && tokens.typography.isLarge(scaler);
    final line =
        width -
        (compact ? _NfMediaRowState._insetOf(context) : 0) -
        2 * sizes.mediaRowPadding -
        (compact ? 0 : sizes.mediaRowArt.width + sizes.mediaRowSpace);
    final chevron = expands
        ? NfLineButton(
            const SizedBox.shrink(),
            width: _NfMediaRowState._chevronWidthOf(context),
          )
        : null;
    // What shares the line with the text.
    final sharing = stacked ? const <NfMediaRowAction>[] : actions;
    List<NfLineButton> buttons({required bool labels}) =>
        _NfMediaRowState._lineOf(
          context,
          sharing,
          labels: labels,
          chevron: chevron,
        );
    final beside = _NfMediaRowState._fitting(
      context,
      buttons(labels: false),
      _NfMediaRowState._saysLabels(sharing, small: small, stacked: stacked)
          ? buttons(labels: true)
          : null,
      line: line,
      stacked: stacked,
    );
    final caption = tokens.typography.caption;
    final own = _NfMediaRowState._statusStyle(caption, null);
    final style = DefaultTextStyle.of(context).style.merge(own);
    final said = _NfMediaRowState._statusSpan(status, caption);
    final painter = TextPainter(
      text: TextSpan(
        style: MediaQuery.boldTextOf(context)
            ? style.merge(const TextStyle(fontWeight: FontWeight.bold))
            : style,
        children: [said],
      ),
      textDirection: NfOwnWay.directionOf(context, said.toPlainText()),
      textScaler: scaler,
      locale: Localizations.maybeLocaleOf(context),
      strutStyle: lineStrut(own),
      maxLines: NfMediaRowStatus.mostLines,
    );
    try {
      final sign = status.icon == null
          ? 0
          : sizes.statusGlyph + sizes.statusGap;
      var most = 1;
      for (final taken in {
        _NfMediaRowState._clearOf(context, beside),
        // While somebody is picking, the actions go and the check comes, and the
        // chevron stays.
        sizes.roundCheck +
            sizes.mediaRowSpace +
            _NfMediaRowState._clearOf(context, [?chevron]),
      }) {
        // The wider room can take more lines: a word that is longer than a line
        // is broken, and where depends on what is left of the line before it.
        painter.layout(maxWidth: math.max(0, line - taken - sign));
        most = math.max(most, painter.computeLineMetrics().length);
      }
      return most;
    } finally {
      painter.dispose();
    }
  }

  @override
  State<NfMediaRow> createState() => _NfMediaRowState();
}

/// The heights of a row's parts: what [NfMediaRow.extentOf] adds up, and what
/// the row lays itself out by.
class _Heights {
  factory _Heights({
    required NfTokens tokens,
    required TextScaler scaler,
    required WindowClass window,
    required bool compact,
    required bool subtitle,
    required int statusLines,
    required bool note,
    required bool progress,
    required bool actions,
  }) {
    final sizes = tokens.sizes, type = tokens.typography;
    final small = window == WindowClass.compact;
    final large = small && type.isLarge(scaler);
    final title = scaledLineHeight(scaler, compact ? type.label : type.body);
    final second = scaledLineHeight(scaler, type.label);
    final caption = scaledLineHeight(scaler, type.caption);
    final titleLines = large || (small && !compact && !subtitle) ? 2 : 1;
    final secondLines = large ? 2 : 1;
    final gaps =
        (subtitle ? 1 : 0) + (statusLines > 0 ? 1 : 0) + (note ? 1 : 0);
    final text =
        titleLines * title +
        (subtitle ? secondLines * second : 0) +
        (statusLines + (note ? 1 : 0)) * caption +
        gaps * sizes.mediaRowLineGap;
    final disc = sizes.buttonM;
    final target = math.max(sizes.touchTarget, disc);
    final slot = sizes.progressBar + sizes.progressGap + caption;
    final tail = progress ? sizes.mediaRowProgressGap + slot : 0.0;
    // The least that is left to press, where a finger may.
    final least = math.max(
      compact ? 0.0 : sizes.mediaRowArt.height,
      sizes.touchTarget - 2 * sizes.mediaRowPadding,
    );
    final stacked = large && actions;
    final double top, content, actionsAt;
    if (stacked) {
      top = math.max(least, text);
      actionsAt = top + sizes.mediaRowLineGap + target / 2;
      content = actionsAt + target / 2 + tail;
    } else {
      content = math.max(least, math.max(text, actions ? disc : 0.0) + tail);
      top = content;
      actionsAt = (content - tail) / 2;
    }
    return _Heights._(
      title: title,
      titleLines: titleLines,
      second: second,
      secondLines: secondLines,
      caption: caption,
      target: target,
      slot: slot,
      stacked: stacked,
      top: top,
      textAt: stacked ? top / 2 : actionsAt,
      actionsAt: actionsAt,
      content: content,
      extent:
          2 * sizes.mediaRowPadding +
          content +
          (compact ? sizes.compactRowGap : sizes.mediaRowGap),
    );
  }

  const _Heights._({
    required this.title,
    required this.titleLines,
    required this.second,
    required this.secondLines,
    required this.caption,
    required this.target,
    required this.slot,
    required this.stacked,
    required this.top,
    required this.textAt,
    required this.actionsAt,
    required this.content,
    required this.extent,
  });

  /// A line of the title and of the second line, and how many each may take,
  /// and a line of the rest.
  final double title, second, caption;
  final int titleLines, secondLines;

  /// The box of a disc.
  final double target;

  /// The bar, its caption and the gap between them.
  final double slot;

  /// Whether the actions stand under the text.
  final bool stacked;

  /// The part of the inside in whose middle the art lies: all of it, or what
  /// is above the actions.
  final double top;

  /// The middle of the text and of the actions, from the top of the inside.
  final double textAt, actionsAt;

  /// The inside of the row's padding.
  final double content;

  /// The whole row, with the gap to the next.
  final double extent;
}

class _NfMediaRowState extends State<NfMediaRow> {
  /// Whether a pointer is over the row, its actions included, which take the
  /// pointer from the row's own control. Off a TV alone.
  bool _over = false;

  /// Reads the Menu key and Shift+F10 on an action or the chevron. On the row
  /// itself its control has answered before.
  late final OptionsKeyHandler _optionsKeys = OptionsKeyHandler(
    onOptions: (_) => widget.onOptions?.call(null),
  );

  /// The ⋯'s node, once the row has had one.
  FocusNode? _moreNode;

  @override
  void dispose() {
    _moreNode?.dispose();
    super.dispose();
  }

  /// A press of the ⋯. It takes focus first, settled before the call, since a
  /// pointer's press gives none, and a menu that is told no place opens under
  /// the control that has it.
  void _handleMore() {
    _moreNode?.requestFocus();
    FocusManager.instance.applyFocusChangesIfNeeded();
    widget.onOptions?.call(null);
  }

  KeyEventResult _handleKey(FocusNode node, KeyEvent event) {
    // OK is the button's, which acts as it goes down.
    if (widget.onOptions == null || isActivationKey(event.logicalKey)) {
      return KeyEventResult.ignored;
    }
    return _optionsKeys.handle(node, event);
  }

  void _setOver(bool over) {
    if (_over != over) setState(() => _over = over);
  }

  @override
  Widget build(BuildContext context) {
    final row = widget;
    assert(
      !row.actions.any((action) => action.id == _chevronId),
      'the id $_chevronId is taken by the chevron',
    );
    assert(
      row.onOptions != null ||
          row.actions.every((action) => action.onPressed != null),
      'a ⋯ opens the options of a row that has some',
    );
    final sizes = context.nf.sizes;
    final heights = _Heights(
      tokens: context.nf,
      scaler: MediaQuery.textScalerOf(context),
      window: FormFactor.of(context).window,
      compact: row.art == null,
      subtitle: row.subtitle != null,
      statusLines: row.status?.lines ?? 0,
      note: row.note != null,
      progress: row.progress != null,
      actions: row.actions.isNotEmpty,
    );
    Widget box = Focus(
      canRequestFocus: false,
      skipTraversal: true,
      includeSemantics: false,
      onKeyEvent: _handleKey,
      child: _layers(context, heights),
    );
    if (!InputModality.televisionOf(context)) {
      box = MouseRegion(
        onEnter: (_) => _setOver(true),
        onExit: (_) => _setOver(false),
        child: box,
      );
    }
    box = FocusGroup(
      id: '${row.stopId}.row',
      kind: FocusGroupKind.row,
      entry: FocusEntry.sameOrder,
      order: row.order,
      child: box,
    );
    if (row.art != null) {
      return SizedBox(
        height: heights.extent,
        child: Padding(
          padding: EdgeInsetsDirectional.only(bottom: sizes.mediaRowGap),
          child: box,
        ),
      );
    }
    final line = sizes.mediaRowPadding + sizes.compactRowInset;
    return SizedBox(
      height: heights.extent,
      child: Stack(
        children: [
          // Through the gap too, so the rows' parts make one line.
          PositionedDirectional(
            start: line,
            top: 0,
            bottom: 0,
            width: sizes.hairline,
            child: ColoredBox(key: _lineKey, color: context.nf.colors.hairline),
          ),
          Padding(
            padding: EdgeInsetsDirectional.only(
              start: _insetOf(context),
              bottom: sizes.compactRowGap,
            ),
            child: box,
          ),
        ],
      ),
    );
  }

  /// How far an episode's box stands in from the row's start, past the line.
  static double _insetOf(BuildContext context) {
    final sizes = context.nf.sizes;
    return sizes.compactRowInset + sizes.hairline + sizes.mediaRowSpace;
  }

  /// [actions] in their line, with [labels] those that show theirs as pills, and
  /// [chevron] after them.
  static List<NfLineButton> _lineOf(
    BuildContext context,
    List<NfMediaRowAction> actions, {
    required bool labels,
    NfLineButton? chevron,
    String stopId = '',
    VoidCallback? onMore,
    FocusNode? moreNode,
  }) => [
    for (final (i, action) in actions.indexed)
      NfLineButton.action(
        context,
        icon: action.icon,
        label: action.label,
        onPressed: action.onPressed ?? onMore,
        focusNode: action.onPressed == null ? moreNode : null,
        stopId: '$stopId.${action.id}',
        order: action.order,
        style: i == 0 && !action.quiet
            ? NfIconButtonStyle.tonal
            : NfIconButtonStyle.ghost,
        danger: action.danger,
        showLabel: labels && action.showLabel,
        busy: action.busy,
      ),
    ?chevron,
  ];

  /// Whether any of [actions] may show its label. In a compact window it would
  /// take the text's room, so there only actions that stand under it do.
  static bool _saysLabels(
    List<NfMediaRowAction> actions, {
    required bool small,
    required bool stacked,
  }) => (stacked || !small) && actions.any((action) => action.showLabel);

  /// [labelled] where they fit a line [line] wide that they share with the text,
  /// which keeps its part, and else [discs].
  static List<NfLineButton> _fitting(
    BuildContext context,
    List<NfLineButton> discs,
    List<NfLineButton>? labelled, {
    required double line,
    required bool stacked,
  }) =>
      labelled != null &&
          NfButtonLine.labelsFit(
            NfButtonLine.widthOf(context, labelled),
            line: line,
            gap: context.nf.sizes.mediaRowActionsGap,
            alone: stacked,
          )
      ? labelled
      : discs;

  /// What [buttons] take of the line from the text beside them.
  static double _clearOf(BuildContext context, List<NfLineButton> buttons) =>
      buttons.isEmpty
      ? 0
      : NfButtonLine.widthOf(context, buttons) +
            context.nf.sizes.mediaRowActionsGap;

  /// The row's own control, and over it, since it takes every pointer in its
  /// box, the actions and the chevron.
  Widget _layers(BuildContext context, _Heights heights) {
    final row = widget;
    final tokens = context.nf;
    final sizes = tokens.sizes;
    final stacked = heights.stacked;
    final actions = row.check == null
        ? row.actions
        : const <NfMediaRowAction>[];
    final chevron = _chevron(context);
    if (actions.any((action) => action.onPressed == null)) {
      _moreNode ??= FocusNode();
    }
    List<NfLineButton> line({required bool labels}) => _lineOf(
      context,
      actions,
      labels: labels,
      chevron: stacked ? null : chevron,
      stopId: row.stopId,
      onMore: _handleMore,
      moreNode: _moreNode,
    );
    final discs = line(labels: false);
    final labelled =
        _saysLabels(
          actions,
          small: FormFactor.of(context).window == WindowClass.compact,
          stacked: stacked,
        )
        ? line(labels: true)
        : null;

    // What [build] makes of the actions as they fit the line they share with
    // the text, which is [inset] narrower than what is built: with their
    // labels only where the text keeps its part.
    //
    // Only a row that has a label asks for the width, and never above its bar:
    // each time something under a `LayoutBuilder` is built, all under it is
    // painted again, and a bar ticks.
    Widget fit(
      Widget Function(List<NfLineButton> buttons) build, {
      double inset = 0,
    }) {
      if (labelled == null) return build(discs);
      return LayoutBuilder(
        builder: (context, constraints) => build(
          _fitting(
            context,
            discs,
            labelled,
            line: constraints.maxWidth - inset,
            stacked: stacked,
          ),
        ),
      );
    }

    Widget keepClear(List<NfLineButton> buttons, Widget text) => Padding(
      padding: EdgeInsetsDirectional.only(end: _clearOf(context, buttons)),
      child: text,
    );
    // From the text's start to the row's end, [middle] below the inside's top.
    Widget layer(double middle, Widget child) => PositionedDirectional(
      start:
          sizes.mediaRowPadding +
          (row.check == null ? 0 : sizes.roundCheck + sizes.mediaRowSpace) +
          (row.art == null ? 0 : sizes.mediaRowArt.width + sizes.mediaRowSpace),
      end: 0,
      top: sizes.mediaRowPadding + middle - heights.target / 2,
      height: heights.target,
      child: child,
    );

    final corners = BorderRadius.all(Radius.circular(tokens.radii.group));
    return Stack(
      key: _rowKey,
      // An episode's ring lies outside its box.
      clipBehavior: Clip.none,
      children: [
        NfInteractive(
          // A card's kind: the row rings its art itself, a TV fills nothing,
          // and the ink draws the press alone.
          kind: NfInteractionKind.artwork,
          onTap: row.onTap,
          onOptions: row.onOptions,
          stopId: row.stopId,
          order: 0,
          autofocus: row.autofocus,
          checked: switch (row.check) {
            null => CheckedState.none,
            NfCheckValue.off => CheckedState.isFalse,
            NfCheckValue.on => CheckedState.isTrue,
            NfCheckValue.mixed => CheckedState.mixed,
          },
          shape: RoundedRectangleBorder(borderRadius: corners),
          builder: (context, state) => _body(
            context,
            state,
            heights,
            corners,
            beside: (text) => stacked
                ? keepClear([?chevron], text)
                : fit((buttons) => keepClear(buttons, text)),
          ),
        ),
        if (stacked && chevron != null)
          layer(heights.textAt, _atEnd(context, [chevron])),
        if (discs.isNotEmpty)
          layer(
            heights.actionsAt,
            fit(
              (buttons) => _atEnd(context, buttons),
              inset: sizes.mediaRowPadding,
            ),
          ),
      ],
    );
  }

  /// [buttons] at the row's end, where the last disc's edge is the content's.
  Widget _atEnd(BuildContext context, List<NfLineButton> buttons) {
    final onOptions = widget.onOptions;
    final line = NfButtonLine(buttons);
    return Align(
      alignment: AlignmentDirectional.centerEnd,
      child: Padding(
        padding: EdgeInsetsDirectional.only(
          end: context.nf.sizes.mediaRowPadding - buttons.last.reach,
        ),
        child: onOptions == null
            ? line
            : GestureDetector(
                excludeFromSemantics: true,
                onSecondaryTapUp: (details) =>
                    onOptions(details.globalPosition),
                child: line,
              ),
      ),
    );
  }

  /// How wide a chevron is drawn.
  static double _chevronWidthOf(BuildContext context) =>
      InputModality.televisionOf(context)
      ? context.nf.sizes.tvChevronBox
      : context.nf.sizes.buttonM;

  /// A show's chevron: a button off a TV, and on a TV a picture that leaves
  /// its pointer to the row.
  NfLineButton? _chevron(BuildContext context) {
    final row = widget;
    final expanded = row.expanded;
    if (expanded == null) return null;
    final icon = expanded ? NfIcons.chevronUp : NfIcons.chevronDown;
    if (!InputModality.televisionOf(context)) {
      return NfLineButton.action(
        context,
        icon: icon,
        label: row.expandLabel!,
        onPressed: row.onExpand,
        stopId: '${row.stopId}.$_chevronId',
        order: _chevronOrder,
        style: NfIconButtonStyle.quiet,
      );
    }
    final tokens = context.nf;
    final sizes = tokens.sizes;
    return NfLineButton(
      IgnorePointer(
        child: SizedBox(
          width: sizes.tvChevronBox,
          child: Icon(icon, size: sizes.tvChevron, color: tokens.colors.text2),
        ),
      ),
      width: _chevronWidthOf(context),
    );
  }

  /// All that the row draws under its actions, with its text kept clear of them
  /// by [beside].
  Widget _body(
    BuildContext context,
    NfInteractionState state,
    _Heights heights,
    BorderRadius corners, {
    required Widget Function(Widget text) beside,
  }) {
    final row = widget;
    final tokens = context.nf;
    final sizes = tokens.sizes, colors = tokens.colors;
    final art = row.art, check = row.check, progress = row.progress;
    final tick = check == NfCheckValue.on ? colors.accentTint : null;
    final hover = _over
        ? NfStateLayer.colorFor(
            const {WidgetState.hovered},
            content: colors.text1,
            alphas: tokens.states,
          )
        : null;
    final space = SizedBox(width: sizes.mediaRowSpace);
    // What stands before the text lies in the middle of the part it shares with
    // it.
    Widget lead(Widget child, {Key? key}) => Padding(
      key: key,
      padding: EdgeInsetsDirectional.only(
        bottom: heights.content - heights.top,
      ),
      child: child,
    );
    final body = DecoratedBox(
      key: _surfaceKey,
      decoration: BoxDecoration(
        color: hover != null && tick != null
            ? Color.alphaBlend(hover, tick)
            : hover ?? tick,
        borderRadius: corners,
      ),
      child: Padding(
        padding: EdgeInsets.all(sizes.mediaRowPadding),
        child: SizedBox(
          height: heights.content,
          child: Row(
            children: [
              if (check != null) ...[
                lead(
                  Semantics(
                    label: row.checkLabel,
                    child: NfCheck(value: check),
                  ),
                ),
                space,
              ],
              if (art != null) ...[
                // The key keeps the art's state when the check comes or goes.
                lead(
                  _art(context, art, state),
                  key: const ValueKey<String>('art'),
                ),
                space,
              ],
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    beside(
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          minHeight: heights.stacked
                              ? heights.top
                              : row.actions.isEmpty
                              ? 0
                              : sizes.buttonM,
                        ),
                        child: Align(
                          alignment: AlignmentDirectional.centerStart,
                          heightFactor: 1,
                          child: _lines(tokens, heights, state),
                        ),
                      ),
                    ),
                    if (heights.stacked)
                      SizedBox(height: sizes.mediaRowLineGap + heights.target),
                    if (progress != null)
                      Padding(
                        padding: EdgeInsetsDirectional.only(
                          top: sizes.mediaRowProgressGap,
                        ),
                        child: SizedBox(
                          key: _progressKey,
                          height: heights.slot,
                          child: RepaintBoundary(
                            child: _QuietInk(
                              color: _quietInk(colors, state),
                              child: progress,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return Semantics(
      expanded: row.expanded,
      // There the chevron is a picture, and Android before 16 doesn't say
      // whether a row is open.
      onTapHint: check == null && InputModality.televisionOf(context)
          ? row.expandLabel
          : null,
      child: art != null
          ? body
          : NfFocusRing(
              visible: state.artworkRing,
              placement: NfRingPlacement.artwork,
              shape: RoundedRectangleBorder(borderRadius: corners),
              child: body,
            ),
    );
  }

  /// The art in its box, with its corners and the row's ring, grown under a
  /// pointer off a TV.
  Widget _art(BuildContext context, Widget art, NfInteractionState state) {
    final tokens = context.nf;
    final motion = tokens.motion;
    final corners = BorderRadius.all(
      Radius.circular(tokens.radii.downloadPoster),
    );
    final drawn = NfFocusRing(
      visible: state.artworkRing,
      placement: NfRingPlacement.artwork,
      shape: RoundedRectangleBorder(borderRadius: corners),
      child: ClipRRect(
        borderRadius: corners,
        child: SizedBox.fromSize(
          key: _artKey,
          size: tokens.sizes.mediaRowArt,
          child: ExcludeSemantics(child: art),
        ),
      ),
    );
    if (state.television) return drawn;
    final reduced = NfMotion.reduced(context);
    return AnimatedScale(
      key: _scaleKey,
      scale: _over && !reduced ? _hoverScale : 1,
      duration: reduced ? Duration.zero : motion.artHover,
      curve: motion.artHoverCurve,
      child: drawn,
    );
  }

  /// The colour of the row's captions. The hover layer is there for a pointer
  /// anywhere on the row, over an action's disc too.
  Color _quietInk(NfColors colors, NfInteractionState state) =>
      _over && !state.television ? colors.text2 : state.quietInk(colors);

  /// The title, the second line, the status and the note.
  Widget _lines(NfTokens tokens, _Heights heights, NfInteractionState state) {
    final row = widget;
    final type = tokens.typography, colors = tokens.colors;
    final caption = type.caption.copyWith(color: _quietInk(colors, state));
    final subtitle = row.subtitle, status = row.status, note = row.note;
    final gap = tokens.sizes.mediaRowLineGap;
    Widget names(Color title, Color second) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: gap,
      children: [
        nfCutText(
          context,
          TextSpan(text: row.title),
          (row.art == null ? type.label : type.body).copyWith(
            color: title,
            fontWeight: FontWeight.w600,
          ),
          line: heights.title,
          lines: heights.titleLines,
          isName: true,
        ),
        if (subtitle != null)
          nfCutText(
            context,
            TextSpan(text: subtitle),
            type.label.copyWith(color: second, fontWeight: FontWeight.w400),
            line: heights.second,
            lines: heights.secondLines,
          ),
      ],
    );
    return Column(
      key: _linesKey,
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: gap,
      children: [
        if (!state.television)
          names(colors.text1, colors.text2)
        else
          // As a card's captions: they start where they are, and brighten and
          // dim with the row's focus.
          TweenAnimationBuilder<double>(
            tween: Tween<double>(end: state.tvFocus ? 1 : 0),
            duration: tokens.motion.tvScale,
            curve: tokens.motion.standardCurve,
            builder: (_, lit, _) => names(
              Color.lerp(colors.tvCaption, colors.text1, lit)!,
              Color.lerp(colors.text3, colors.text2, lit)!,
            ),
          ),
        if (status != null) _status(tokens, heights, status, caption),
        if (note != null)
          nfCutText(
            context,
            TextSpan(text: note),
            caption,
            line: heights.caption,
          ),
      ],
    );
  }

  Widget _status(
    NfTokens tokens,
    _Heights heights,
    NfMediaRowStatus status,
    TextStyle caption,
  ) {
    final sizes = tokens.sizes;
    final color = _toneColor(tokens.colors, status.tone);
    final icon = status.icon;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (icon != null) ...[
          SizedBox(
            height: heights.caption,
            child: Center(
              child: Icon(icon, size: sizes.statusGlyph, color: color),
            ),
          ),
          SizedBox(width: sizes.statusGap),
        ],
        Expanded(
          child: nfCutText(
            context,
            _statusSpan(status, caption),
            _statusStyle(caption, color),
            line: heights.caption,
            lines: status.lines,
          ),
        ),
      ],
    );
  }

  /// What [status] says, its detail in [caption].
  static TextSpan _statusSpan(NfMediaRowStatus status, TextStyle caption) =>
      TextSpan(
        text: status.text,
        children: [
          if (status.detail case final detail?)
            TextSpan(
              text: ' · $detail',
              style: caption.copyWith(fontFeatures: _figures),
            ),
        ],
      );

  static TextStyle _statusStyle(TextStyle caption, Color? color) =>
      caption.copyWith(
        color: color,
        fontWeight: FontWeight.w600,
        fontFeatures: _figures,
      );

  /// Every figure as wide as the next, so that a count or a size takes the same
  /// room whatever it is.
  static const List<FontFeature> _figures = [FontFeature.tabularFigures()];

  static Color _toneColor(NfColors colors, NfMediaRowTone tone) =>
      switch (tone) {
        NfMediaRowTone.neutral => colors.text2,
        NfMediaRowTone.success => colors.success,
        NfMediaRowTone.danger => colors.dangerText,
      };
}

/// Tells what a row was given, its progress, the [color] of the row's captions.
class _QuietInk extends InheritedWidget {
  const _QuietInk({required this.color, required super.child});

  final Color color;

  /// The colour that the row round [context] says, or null outside one.
  static Color? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_QuietInk>()?.color;

  @override
  bool updateShouldNotify(_QuietInk oldWidget) => color != oldWidget.color;
}
