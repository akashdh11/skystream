import 'dart:math' as math;
import 'dart:ui' show FontWeight;

import 'package:flutter/foundation.dart'
    show VoidCallback, immutable, precisionErrorTolerance;
import 'package:flutter/painting.dart' show EdgeInsetsDirectional, TextOverflow;
import 'package:flutter/widgets.dart'
    show
        BoxConstraints,
        BuildContext,
        Column,
        ConstrainedBox,
        CrossAxisAlignment,
        Expanded,
        Icon,
        IconData,
        LayoutBuilder,
        MainAxisSize,
        MediaQuery,
        Padding,
        Row,
        Semantics,
        SizedBox,
        StatelessWidget,
        Text,
        Widget;

import '../../focus/focus_group.dart'
    show FocusEntry, FocusGroup, FocusGroupKind;
import '../../input/input_modality.dart' show InputModality;
import '../../tokens/nf_tokens.dart' show NfContext;
import '../../tokens/nf_type.dart' show lineStrut;
import '../../tokens/nf_units.dart' show tvPx;
import '../controls/nf_button_line.dart' show NfButtonLine, NfLineButton;
import '../controls/nf_icon_button.dart' show NfIconButtonStyle;
import '../icons/nf_icons.dart' show NfIcons;
import '../text/nf_label_width.dart' show nfLabelWidthOf;
import '../text/nf_letters_feet.dart' show NfLettersFeet;

/// The end of the ×'s stop id.
const String _closeId = 'close';

/// A button of an [NfToolbar].
@immutable
class NfToolbarAction {
  /// An action drawn as [icon] with [label] beside it where there is room.
  const NfToolbarAction({
    required this.id,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.danger = false,
    this.glyphIsEnough = false,
    this.keepsLabel = false,
    this.focusableWhenOff = false,
    this.busy = false,
  }) : assert(!glyphIsEnough || !keepsLabel, 'its label goes first or never'),
       assert(keepsLabel || !focusableWhenOff, 'only one with its label can');

  /// Its name in its toolbar: its `FocusStop` is the toolbar's `id`, a point
  /// and this.
  final String id;

  /// Its glyph.
  final IconData icon;

  /// What it does, in words. Where they don't show they are the button's
  /// tooltip, and a screen reader hears them either way.
  final String label;

  /// Called when it is pressed. Null turns it off.
  final VoidCallback? onPressed;

  /// Whether it destroys something, which makes it red.
  final bool danger;

  /// Whether everybody knows the glyph, as a trash or a pause: its label is
  /// among the first to go.
  final bool glyphIsEnough;

  /// Whether its label never goes, for a button that says what no glyph can,
  /// "All 2,400": the title is cut for it.
  final bool keepsLabel;

  /// Whether it keeps the focus as it is turned off, for one that a press turns
  /// off (`NfButton.focusableWhenOff`). It is one that [keepsLabel].
  final bool focusableWhenOff;

  /// Whether what a press began is still going on: a spinner stands in the
  /// glyph's place, and the button takes no press and keeps focus.
  final bool busy;
}

/// The bar over a list: what the list is, and what can be done with all of it.
/// While rows of the list are being picked it is [NfToolbar.selecting]: how
/// many are, what can be done with those, and an × that ends it.
///
/// It is one line, as high as a tap target, 48 dp, and 30 on a TV, or higher
/// where a large text needs it. What it draws lies `NfSizes.mediaRowPadding` in from its ends, as in a media row,
/// so one list lays both out.
///
/// ## Labels
///
/// The buttons say what they do while all of it fits on the line beside the
/// whole [title]. Where it doesn't, those whose glyph is enough
/// ([NfToolbarAction.glyphIsEnough]) lose their labels first, and then all
/// do, but for one that keeps its ([NfToolbarAction.keepsLabel]). The room
/// decides, never the device, so a large text or a long language takes the
/// labels and never overflows. The title is cut only when no other label is
/// left.
///
/// ## Stacked
///
/// Docked at the bottom of a phone the bar while selecting may take several
/// lines ([stacked]): on the first line the ×, the title and the actions that
/// keep their labels, and under it the others side by side, in as few lines as
/// their labels need. They share each line evenly, or by what each needs where
/// one label is much the longest. The buttons whose glyph is enough lose their
/// labels only where that saves a line, and never with a large text.
///
/// ## Focus
///
/// The buttons are one `FocusGroup` of the row kind, [id], entered on [entry],
/// or without one on the button that had focus last, else on the first. Their
/// stops are `<id>.<action id>`, and `<id>.close` for the ×. [stacked] it is of
/// the grid kind: Up and Down go from line to line.
class NfToolbar extends StatelessWidget {
  /// The bar over the list [title], with [icon] before it.
  const NfToolbar({
    super.key,
    required this.id,
    required IconData this.icon,
    required this.title,
    this.actions = const [],
  }) : closeLabel = null,
       onClose = null,
       stacked = false,
       entry = null;

  /// The bar while rows are being picked: [count] says how many, and an ×
  /// named [closeLabel] calls [onClose].
  const NfToolbar.selecting({
    super.key,
    required this.id,
    required String count,
    required String this.closeLabel,
    required VoidCallback this.onClose,
    this.actions = const [],
    this.stacked = false,
    this.entry,
  }) : title = count,
       icon = null;

  /// The id of its `FocusGroup`, which its stops' ids begin with.
  final String id;

  /// The glyph before the title. Null while selecting.
  final IconData? icon;

  /// What the list is, or how many of its rows are picked. A screen reader
  /// hears it as a heading, and hears a number again when it changes.
  final String title;

  /// The buttons at its end.
  final List<NfToolbarAction> actions;

  /// The name of the ×, or null for none.
  final String? closeLabel;

  /// Ends the selecting, or null for no ×.
  final VoidCallback? onClose;

  /// Whether it may take more than one line, which keeps the labels.
  final bool stacked;

  /// The id of the action that the bar is entered on, for what is picked now.
  /// Null for the one that had focus last, else the first.
  final String? entry;

  @override
  Widget build(BuildContext context) {
    assert(
      !actions.any((action) => action.id == _closeId),
      'the id $_closeId is taken by the ×',
    );
    final tokens = context.nf;
    final sizes = tokens.sizes, colors = tokens.colors;
    final padding = sizes.mediaRowPadding;
    final lead = InputModality.televisionOf(context)
        ? tvPx(12)
        : tokens.spacing.s8;
    final gap = NfButtonLine.gapOf(context);
    final style = tokens.typography.body.copyWith(
      color: colors.text1,
      fontWeight: FontWeight.w600,
    );
    final onClose = this.onClose;
    final close = onClose == null
        ? null
        : NfLineButton.action(
            context,
            icon: NfIcons.close,
            label: closeLabel!,
            onPressed: onClose,
            stopId: '$id.$_closeId',
            order: 0,
            style: NfIconButtonStyle.ghost,
          );
    // The whole title, and what the line holds around it but the buttons.
    final taken =
        2 * padding +
        (close?.width ?? sizes.iconGlyphM) +
        lead +
        nfLabelWidthOf(context, title, style) +
        gap;

    List<NfLineButton> buttons(bool Function(NfToolbarAction) labelled) => [
      for (final (i, action) in actions.indexed)
        NfLineButton.action(
          context,
          icon: action.icon,
          label: action.label,
          onPressed: action.onPressed,
          stopId: '$id.${action.id}',
          // Its place on the line, which an action that comes later may take.
          order: i + 1,
          danger: action.danger,
          dangerFill: action.danger,
          showLabel: labelled(action),
          focusableWhenOff: action.focusableWhenOff,
          busy: action.busy,
        ),
    ];
    final height = math.max(sizes.touchTarget, sizes.buttonM);
    // Who has large text reads the whole of a title that has no room in a line.
    final isLarge = tokens.typography.isLarge(MediaQuery.textScalerOf(context));

    /// The first line: the ×, or the glyph of what the list is, the title, and
    /// the buttons that lie beside it.
    Widget lineOf(List<NfLineButton> line) => ConstrainedBox(
      constraints: BoxConstraints(minHeight: height),
      child: Padding(
        padding: EdgeInsetsDirectional.only(
          start: padding - (close?.reach ?? 0),
          end: padding - (line.isEmpty ? 0 : line.last.reach),
        ),
        child: Row(
          children: [
            close?.child ??
                Icon(icon, size: sizes.iconGlyphM, color: colors.text2),
            SizedBox(width: lead - (close?.reach ?? 0)),
            Expanded(
              child: Semantics(
                container: true,
                header: true,
                headingLevel: 2,
                liveRegion: close != null,
                child: NfLettersFeet(
                  child: Text(
                    title,
                    maxLines: isLarge ? 2 : 1,
                    softWrap: isLarge,
                    overflow: TextOverflow.ellipsis,
                    style: style,
                    strutStyle: lineStrut(style),
                  ),
                ),
              ),
            ),
            if (line.isNotEmpty) ...[
              SizedBox(width: gap - line.first.reach),
              NfButtonLine(line),
            ],
          ],
        ),
      ),
    );

    return FocusGroup(
      id: id,
      kind: stacked ? FocusGroupKind.grid : FocusGroupKind.row,
      entry: entry == null ? FocusEntry.remembered : FocusEntry.first,
      entryStopId: entry == null ? null : '$id.$entry',
      child: LayoutBuilder(
        builder: (context, constraints) {
          final room = constraints.maxWidth + precisionErrorTolerance;
          bool fits(List<NfLineButton> line) =>
              taken + NfButtonLine.widthOf(context, line) <= room;
          if (!stacked) {
            var line = buttons((_) => true);
            if (!fits(line)) line = buttons((action) => !action.glyphIsEnough);
            if (!fits(line)) line = buttons((action) => action.keepsLabel);
            return lineOf(line);
          }
          final all = buttons((_) => true);
          final beside = [
            for (final (i, action) in actions.indexed)
              if (action.keepsLabel) all[i],
          ];
          final isBeside = fits(beside);
          final under = [
            for (final (i, action) in actions.indexed)
              if (!isBeside || !action.keepsLabel) i,
          ];

          // With all the words, or without those a glyph is enough for where that
          // saves a line. Who has large text keeps the words.
          final fewer = buttons((action) => !action.glyphIsEnough);
          final space = room - 2 * padding;
          var line = all;
          var rows = _packed(under, all, space: space, gap: gap);
          var isFewer = false;
          if (_packed(under, fewer, space: space, gap: gap) case final packed
              when packed.length < rows.length &&
                  !context.nf.typography.isLarge(
                    MediaQuery.textScalerOf(context),
                  )) {
            (line, rows, isFewer) = (fewer, packed, true);
          }
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              lineOf(isBeside ? beside : const []),
              for (final row in rows)
                _LineUnder(
                  [for (final i in row) line[i]],
                  isWord: [
                    for (final i in row) !isFewer || !actions[i].glyphIsEnough,
                  ],
                  space: space,
                  padding: padding,
                  gap: gap,
                ),
            ],
          );
        },
      ),
    );
  }
}

/// Which of the buttons [under] the first line of a stacked bar share a line: as
/// many as have room on it, [space] wide, in their order.
List<List<int>> _packed(
  List<int> under,
  List<NfLineButton> line, {
  required double space,
  required double gap,
}) {
  final rows = <List<int>>[];
  var left = 0.0;
  for (final i in under) {
    final width = line[i].width;
    if (rows.isEmpty || left < gap + width) {
      rows.add([i]);
      left = space - width;
    } else {
      rows.last.add(i);
      left -= gap + width;
    }
  }
  return rows;
}

/// A line of a stacked bar under its first, [space] wide: the buttons with their
/// words share what the discs leave. Each is as wide as the next, or where one
/// needs more than that, as wide as it needs and an even part of the rest.
class _LineUnder extends StatelessWidget {
  const _LineUnder(
    this.buttons, {
    required this.isWord,
    required this.space,
    required this.padding,
    required this.gap,
  });

  final List<NfLineButton> buttons;

  /// Which of [buttons] have their words.
  final List<bool> isWord;
  final double space;
  final double padding;
  final double gap;

  @override
  Widget build(BuildContext context) {
    final words = [
      for (final (i, button) in buttons.indexed)
        if (isWord[i]) button,
    ];
    final rest =
        (space -
            gap * (buttons.length - 1) -
            buttons.fold(0.0, (sum, button) => sum + button.width)) /
        math.max(1, words.length);
    final share =
        rest +
        words.fold(0.0, (sum, button) => sum + button.width) /
            math.max(1, words.length);
    final isEven = words.every((button) => button.width <= share);
    return Padding(
      padding: EdgeInsetsDirectional.only(
        start: padding - buttons.first.reach,
        end: padding - buttons.last.reach,
      ),
      child: Row(
        children: [
          for (final (i, button) in buttons.indexed) ...[
            if (i > 0)
              SizedBox(width: gap - buttons[i - 1].reach - button.reach),
            if (!isWord[i])
              button.child
            else if (isEven || button == words.last)
              Expanded(child: button.child)
            else
              SizedBox(width: button.width + rest, child: button.child),
          ],
        ],
      ),
    );
  }
}
