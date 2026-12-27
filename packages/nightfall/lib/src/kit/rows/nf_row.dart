import 'dart:ui' show CheckedState, Color, FontWeight, Radius;

import 'package:flutter/foundation.dart'
    show ValueChanged, VoidCallback, immutable, internal;
import 'package:flutter/painting.dart'
    show
        BorderRadius,
        BoxDecoration,
        EdgeInsetsDirectional,
        RoundedRectangleBorder,
        TextStyle;
import 'package:flutter/widgets.dart'
    show
        BoxConstraints,
        BuildContext,
        Center,
        Column,
        ConstrainedBox,
        CrossAxisAlignment,
        DecoratedBox,
        Expanded,
        Icon,
        IconData,
        Key,
        MainAxisSize,
        Padding,
        Row,
        Semantics,
        SizedBox,
        StatelessWidget,
        Text,
        TickerMode,
        ValueKey,
        Widget,
        Wrap,
        WrapAlignment,
        WrapCrossAlignment;

import '../../adaptive/adaptive_types.dart' show DeviceClass;
import '../../tokens/nf_sizes.dart' show NfSizes;
import '../../tokens/nf_tokens.dart' show NfContext, NfTokens;
import '../controls/nf_check.dart' show NfCheck, NfCheckValue;
import '../controls/nf_swatch.dart' show NfSwatch;
import '../controls/nf_switch.dart' show NfSwitch;
import '../feedback/nf_spinner.dart' show NfSpinner, NfSpinnerSize;
import '../icons/nf_icons.dart' show NfIcons;
import '../interaction/nf_interactive.dart'
    show NfAdjustable, NfInteractionKind, NfInteractionState, NfInteractive;
import '../text/nf_whole_words.dart' show NfWholeWords;
import 'nf_row_card.dart' show NfRowCard;

/// What an [NfRow] shows at its end.
enum NfRowEnd {
  /// Nothing: a row that does something here and now.
  none,

  /// A chevron that points on: a row that opens a page, a sheet or a panel.
  chevron,

  /// The sign of a row that leaves the app, such as a link to a website.
  external,

  /// The kit's spinner, while what the row started is going on. The row keeps
  /// its focus and takes no press until it is over.
  busy,
}

/// Where an [NfRow] lies in its group: which part of the group's card it draws.
///
/// A page's list is lazy and holds rows, not cards, so each row draws its own
/// part, and rows laid one under the other look like one card (plan 6A, R8). On
/// a TV each row is a card of its own, and its place changes nothing.
enum NfRowPlace {
  /// The only row of its group: a whole card.
  only,

  /// The first of several: the card's top with its round corners, and the line
  /// to the next row.
  first,

  /// One with a row above it and a row below it: the card's sides, and the line
  /// to the next row.
  middle,

  /// The last of several: the card's bottom with its round corners.
  last;

  /// Whether the row draws the card's top.
  bool get opens => this == only || this == first;

  /// Whether the row draws the card's bottom, and no line to a next row.
  bool get closes => this == only || this == last;
}

/// A row of a settings page (KC-SETTINGS; plan 6A, §3 and §4): a glyph on its
/// tile, a title, a line under it, and what the row does at its end.
///
/// - **[NfRow.new]** does something when it is pressed: it opens a page or a
///   picker, leaves the app, or does a job. [end] says which.
/// - **[NfRow.toggle]** is on or off, and a press flips it. It shows an
///   [NfSwitch].
/// - **[NfRow.check]** is ticked or not. It is for what counts once a page is
///   taken, such as what comes back from a backup, where a toggle counts at
///   once. It shows an [NfCheck].
/// - **[NfRow.fact]** only says something, such as the app's version. It is no
///   button and no focus stop.
///
/// ## One button
///
/// A press anywhere in the row, Enter, Space or OK does what the row does, once
/// for as long as the key is held. The switch is a drawing, never a target or a
/// stop of its own (R7). A row whose callback is null does nothing when it is
/// pressed, and keeps its focus. One that is not [enabled] takes neither.
///
/// So a row that only waits is [NfRowEnd.busy], and not disabled: a disabled
/// row gives its focus to a neighbour, and doesn't get it back when it can be
/// used again.
///
/// ## Its text
///
/// The title and the line wrap and are never cut, up to 200 % text, so a row is
/// at least `NfSizes.row` high and grows with what it says. A setting's value is
/// its line, under the title: at the row's end it would have no room in a long
/// language or at a large text size (R7). The kit holds no texts, so whatever
/// the row says is a parameter.
///
/// Above 140 % text, both are set smaller by one share where one of their words
/// is wider than the row leaves it, but never under 140 % (plan 7C, R5). The row
/// measures the room it gets for that, so it can't stand in an `IntrinsicHeight`
/// or an `IntrinsicWidth`: that would work at 100 % and fail for a person with
/// large text.
///
/// ## The card
///
/// Off a TV the row draws its part of the group's card, which [place] names:
/// surface-1 in a hairline, with corners of `NfRadii.group`, and
/// `NfSizes.groupPadding` between the hairline and the rows. A line of white at
/// 6 % parts it from the next row, from where the row's text starts. Focus is
/// the kit's inset ring, and it and a pointer's layer lie in the row's own box,
/// inside the card.
///
/// On a TV the row is a card of its own, with no hairline and no line. Focus
/// fills it white, with black on it, and never grows it (IX-11).
///
/// The row draws no space round itself. The gaps between a TV's rows and between
/// groups, `NfSizes.rowsApart` and `NfSizes.groupsApart`, are the page's.
///
/// ## While it is open
///
/// A row that opens something beside itself, such as a popover under it or a
/// panel next to the page, is tinted while that is [open], as the current row
/// of a menu is: so a person sees what it belongs to. On a TV focus wins over
/// the tint. It is for the eye alone: a screen reader is in what was opened by
/// then. [textStartOf] says where the row's text starts, for a popover that is
/// to start there.
///
/// ## A screen reader
///
/// The row is one button, read as its title and then its line. A toggle is a
/// switch, on or off: a line that only says that again is given with
/// [lineIsState], and is seen and not read. A fact is read in one go, and is no
/// button.
///
/// While a row is [NfRowEnd.busy] its line is a live region (Ruling 2I-33): a
/// screen reader reads the row out as it turns busy. Android does so only when
/// its words change, so the line then says what is going on, as "Clearing"
/// does.
///
/// ## Keys
///
/// In a list whose rows come and go, each row needs a key of its own: without
/// one, the focus can move to a neighbour when a row above comes or goes.
///
/// With a [stopId] each part has a key named by the stop and the part, and a
/// test reads the row by them in any language: `'$stopId.fill'` (the part of the
/// card), `.tint` (the row's own box in it, off a TV), `.tile`, `.glyph`,
/// `.title`, `.line`, `.state` (the switch), `.swatch` and `.end` (the chevron,
/// the sign or the spinner).
class NfRow extends StatelessWidget {
  /// A row that calls [onTap] when it is pressed.
  const NfRow({
    super.key,
    required this.title,
    this.line,
    this.icon,
    required this.onTap,
    this.end = NfRowEnd.none,
    this.swatch,
    this.open = false,
    this.stillSpinner = false,
    this.place = NfRowPlace.only,
    this.danger = false,
    this.enabled = true,
    this.stopId,
    this.order,
  }) : value = null,
       onChanged = null,
       lineIsState = false,
       _adjustable = null,
       _endOf = null,
       _dress = null,
       _isCheck = false,
       _isValueAtEnd = false,
       _fact = false;

  /// A row that is on when [value] is true, and calls [onChanged] with the
  /// other value when it is pressed.
  ///
  /// It shows what its owner says: it flips once the owner gives it the new
  /// [value], and not by itself.
  const NfRow.toggle({
    super.key,
    required this.title,
    this.line,
    this.lineIsState = false,
    this.icon,
    required bool this.value,
    required this.onChanged,
    this.place = NfRowPlace.only,
    this.enabled = true,
    this.stopId,
    this.order,
  }) : onTap = null,
       end = NfRowEnd.none,
       swatch = null,
       open = false,
       stillSpinner = false,
       danger = false,
       _adjustable = null,
       _endOf = null,
       _dress = null,
       _isCheck = false,
       _isValueAtEnd = false,
       _fact = false;

  /// A row that is ticked when [value] is true, and calls [onChanged] with the
  /// other value when it is pressed. As a toggle, it shows what its owner says.
  const NfRow.check({
    super.key,
    required this.title,
    this.line,
    this.icon,
    required bool this.value,
    required this.onChanged,
    this.place = NfRowPlace.only,
    this.enabled = true,
    this.stopId,
    this.order,
  }) : onTap = null,
       lineIsState = false,
       end = NfRowEnd.none,
       swatch = null,
       open = false,
       stillSpinner = false,
       danger = false,
       _adjustable = null,
       _endOf = null,
       _dress = null,
       _isCheck = true,
       _isValueAtEnd = false,
       _fact = false;

  /// A row whose end [endOf] draws, and that a screen reader hears as
  /// [adjustable] says: the kit's own, for `NfStepperRow`.
  @internal
  const NfRow.adjustable({
    super.key,
    required this.title,
    this.line,
    this.icon,
    required this.onTap,
    this.open = false,
    required NfAdjustable this._adjustable,
    required Widget Function(NfTokens tokens, NfInteractionState state)
    this._endOf,
    this._dress,
    this.stopId,
    this.order,
  }) : value = null,
       onChanged = null,
       lineIsState = false,
       end = NfRowEnd.none,
       swatch = null,
       stillSpinner = false,
       place = NfRowPlace.only,
       danger = false,
       enabled = true,
       _isCheck = false,
       _isValueAtEnd = false,
       _fact = false;

  /// A row that says [title] and, under it, [value], and does nothing.
  ///
  /// With [valueAtEnd] the value stands at the row's end instead, for a few
  /// words that are read down a list of such rows. Where both have no room beside
  /// each other it goes under the title all the same.
  const NfRow.fact({
    super.key,
    required this.title,
    required String value,
    this.icon,
    this.place = NfRowPlace.only,
    bool valueAtEnd = false,
  }) : line = value,
       _isValueAtEnd = valueAtEnd,
       value = null,
       onTap = null,
       onChanged = null,
       lineIsState = false,
       end = NfRowEnd.none,
       swatch = null,
       open = false,
       stillSpinner = false,
       danger = false,
       enabled = true,
       stopId = null,
       order = null,
       _adjustable = null,
       _endOf = null,
       _dress = null,
       _isCheck = false,
       _fact = true;

  /// What the row is.
  final String title;

  /// The line under the title: a setting's value, what a toggle does, or a
  /// fact's value. Null for none.
  final String? line;

  /// Whether a toggle's [line] only says that it is on or off, as "Enabled"
  /// does. A screen reader is told that by the switch, so such a line is seen
  /// and not read.
  final bool lineIsState;

  /// The glyph on the row's tile, or null for a row without a tile, whose text
  /// then starts at the row's start.
  final IconData? icon;

  /// What a press does. Null does nothing, and the row keeps its focus.
  final VoidCallback? onTap;

  /// Whether a toggle is on or a check is ticked, and null for a row that is
  /// neither.
  final bool? value;

  /// Called with the other value when it is pressed. Null does nothing,
  /// and the row keeps its focus.
  final ValueChanged<bool>? onChanged;

  /// What stands at the row's end.
  final NfRowEnd end;

  /// The colour that the row's value is, shown as a disc at the row's end, in
  /// place of the chevron or the sign that [end] says. Null shows none, and so
  /// does a row that is busy, whose spinner stands there. It is for the eye: the
  /// colour's name is the row's [line].
  final Color? swatch;

  /// Whether what the row opened beside itself is open now, such as its picker.
  /// The row is tinted for as long.
  final bool open;

  /// Whether the spinner of a [NfRowEnd.busy] row holds still.
  ///
  /// It is for a weak TV, where a turning spinner takes frames that the page
  /// needs. The kit can't tell such a TV from another, so the page says so.
  final bool stillSpinner;

  /// Where the row lies in its group.
  final NfRowPlace place;

  /// Whether the row destroys something: its glyph and its title are red.
  final bool danger;

  /// Whether the row can be used. A row that can't is drawn at 38 %, and takes
  /// no press and no focus.
  final bool enabled;

  /// The id of the row's `FocusStop`, or null to register none.
  final String? stopId;

  /// The stop's place in its group, for a list that builds its rows lazily: its
  /// index.
  final int? order;

  /// What a screen reader is told of a row that is adjusted.
  final NfAdjustable? _adjustable;

  /// Draws the end of a row that is adjusted.
  final Widget Function(NfTokens tokens, NfInteractionState state)? _endOf;

  /// The look of the row's place, or null for the kit's own.
  final NfRowDress? _dress;

  /// Whether [value] is shown as a tick, and not as a switch.
  final bool _isCheck;

  /// Whether the row is a fact: no button, and no stop.
  final bool _fact;

  /// Whether a fact's value stands at the row's end where there is room for it.
  final bool _isValueAtEnd;

  /// How far the text of a row in [context] starts from the row's edge, at the
  /// start: past its tile, or not when it is not [tiled].
  ///
  /// A popover that a row opens starts there (plan 6A).
  static double textStartOf(BuildContext context, {bool tiled = true}) {
    final tokens = context.nf;
    final sizes = tokens.sizes;
    final rim = tokens.device == DeviceClass.tv ? 0.0 : NfRowCard.rimOf(sizes);
    return rim + _textStart(sizes, tiled: tiled);
  }

  /// How far the text starts from the edge of the row's own box.
  static double _textStart(NfSizes sizes, {required bool tiled}) =>
      sizes.rowPadding.start + (tiled ? sizes.rowTile + sizes.rowPartGap : 0.0);

  /// How high the lines of a title are, times its size: the boards set it
  /// closer than body text.
  static const double _titleHeight = 1.3;

  /// The least that its texts are set at in large text to keep a word whole:
  /// 140 %, where large text begins (`NfType.isLarge`).
  static const double _leastLarge = 1.4;

  /// The key of a part of the row, or null for a row with no stop to name it.
  Key? _key(String part) =>
      stopId == null ? null : ValueKey<String>('$stopId.$part');

  /// What a press does, or null when it does nothing.
  VoidCallback? get _press {
    if (end == NfRowEnd.busy) return null;
    final value = this.value;
    if (value == null) return onTap;
    final onChanged = this.onChanged;
    return onChanged == null ? null : () => onChanged(!value);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final tv = tokens.device == DeviceClass.tv;
    if (_fact) {
      // At rest for ever: it is in no state that a control can be in.
      final face = _face(tokens, const NfInteractionState());
      return Semantics(
        container: true,
        child: tv ? face : _onCard(tokens, face),
      );
    }
    final row = NfInteractive(
      kind: NfInteractionKind.row,
      onTap: _press,
      toggled: _isCheck ? null : value,
      checked: switch (value) {
        final isTicked? when _isCheck =>
          isTicked ? CheckedState.isTrue : CheckedState.isFalse,
        _ => CheckedState.none,
      },
      adjustable: _adjustable,
      enabled: enabled,
      danger: danger,
      stopId: stopId,
      order: order,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(
          Radius.circular(
            _dress?.radius ?? (tv ? tokens.radii.tvRowTile : tokens.radii.card),
          ),
        ),
      ),
      // Not given a label of its own: the title and the line are its text, and
      // are read as it.
      builder: (context, state) => _face(tokens, state),
    );
    return tv ? row : _onCard(tokens, row);
  }

  Widget _onCard(NfTokens tokens, Widget row) => NfRowCard(
    fillKey: _key('fill'),
    opens: place.opens,
    closes: place.closes,
    textStart: _textStart(tokens.sizes, tiled: icon != null),
    child: row,
  );

  Widget _face(NfTokens tokens, NfInteractionState state) {
    final sizes = tokens.sizes;
    final look = _look(tokens, state);
    final icon = this.icon;
    final line = this.line;
    final end = _end(tokens, state, look.end);
    final gap = SizedBox(width: sizes.rowPartGap);
    final dress = _dress;
    final titleStyle =
        dress?.title.copyWith(color: look.title) ??
        tokens.typography.body.copyWith(
          fontWeight: tokens.device == DeviceClass.tv
              ? FontWeight.w600
              : FontWeight.w500,
          height: _titleHeight,
          color: look.title,
        );
    final lineStyle =
        dress?.line.copyWith(color: look.line) ??
        tokens.typography.label.copyWith(
          fontWeight: FontWeight.w400,
          color: look.line,
        );
    final face = ConstrainedBox(
      constraints: BoxConstraints(minHeight: dress?.least ?? sizes.row),
      child: Padding(
        padding: dress?.padding ?? sizes.rowPadding,
        child: Row(
          children: [
            if (icon != null) ...[
              DecoratedBox(
                key: _key('tile'),
                decoration: BoxDecoration(
                  color: look.tile,
                  borderRadius: BorderRadius.all(
                    Radius.circular(sizes.rowTileRadius),
                  ),
                ),
                child: SizedBox.square(
                  dimension: sizes.rowTile,
                  child: Center(
                    child: Icon(
                      icon,
                      key: _key('glyph'),
                      size: sizes.rowTileIcon,
                      color: look.glyph,
                    ),
                  ),
                ),
              ),
              gap,
            ],
            Expanded(
              child: NfWholeWords(
                texts: [
                  (title, titleStyle),
                  if (line != null) (line, lineStyle),
                ],
                least: _leastLarge,
                builder: (scaler) => _texts(sizes, dress, [
                  Text(
                    title,
                    key: _key('title'),
                    style: titleStyle,
                    textScaler: scaler,
                  ),
                  if (line != null)
                    Semantics(
                      liveRegion: this.end == NfRowEnd.busy,
                      excludeSemantics: lineIsState,
                      child: Text(
                        line,
                        key: _key('line'),
                        style: lineStyle,
                        textScaler: scaler,
                      ),
                    ),
                ]),
              ),
            ),
            if (end != null) ...[gap, end],
          ],
        ),
      ),
    );
    final colors = tokens.colors;
    if (tokens.device != DeviceClass.tv) {
      return DecoratedBox(
        key: _key('tint'),
        decoration: BoxDecoration(
          color: open ? colors.accentTint : null,
          borderRadius: BorderRadius.all(Radius.circular(tokens.radii.card)),
        ),
        child: face,
      );
    }
    // A TV's row is its own card, and its fill is its focus.
    final Color? fill;
    if (state.tvFocus) {
      fill = state.tvFill(colors);
    } else if (open) {
      fill = Color.alphaBlend(colors.accentTint, colors.surface1);
    } else {
      fill = dress == null ? colors.surface1 : null;
    }
    return DecoratedBox(
      key: _key('fill'),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.all(
          Radius.circular(dress?.radius ?? tokens.radii.tvRowTile),
        ),
      ),
      child: face,
    );
  }

  /// The title and the line, one under the other, or at both ends of the row.
  Widget _texts(NfSizes sizes, NfRowDress? dress, List<Widget> texts) =>
      _isValueAtEnd
      ? Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: sizes.rowPartGap,
          runSpacing: sizes.rowTextGap,
          children: texts,
        )
      : Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: dress?.lineGap ?? sizes.rowTextGap,
          children: texts,
        );

  /// What stands at the row's end, its sign in [color], or null for nothing.
  Widget? _end(NfTokens tokens, NfInteractionState state, Color color) {
    final endOf = _endOf;
    if (endOf != null) return endOf(tokens, state);
    final swatch = this.swatch;
    if (swatch != null && end != NfRowEnd.busy) {
      return NfSwatch(
        swatch,
        key: _key('swatch'),
        onWhite: state.tvFocus,
        enabled: enabled,
      );
    }
    final value = this.value;
    if (value != null && _isCheck) {
      return NfCheck(
        key: _key('state'),
        value: value ? NfCheckValue.on : NfCheckValue.off,
        onWhite: state.tvFocus,
      );
    }
    if (value != null) {
      return NfSwitch(
        value,
        key: _key('state'),
        onWhite: state.tvFocus,
        enabled: enabled,
      );
    }
    Widget sign(IconData icon) => Icon(
      icon,
      key: _key('end'),
      size: tokens.sizes.rowEndIcon,
      color: color,
    );
    return switch (end) {
      NfRowEnd.none => null,
      NfRowEnd.chevron => sign(NfIcons.chevronForward),
      NfRowEnd.external => sign(NfIcons.external),
      NfRowEnd.busy => TickerMode(
        enabled: !stillSpinner,
        child: NfSpinner(
          key: _key('end'),
          size: NfSpinnerSize.s,
          onWhite: state.tvFocus,
        ),
      ),
    };
  }

  /// The colours of the row's parts in [state].
  _RowLook _look(NfTokens tokens, NfInteractionState state) {
    final colors = tokens.colors;
    final tint = danger ? colors.dangerTonal : colors.accentTint;
    if (state.disabled) {
      final strength = tokens.states.disabledContent;
      final faded = colors.text1.withValues(alpha: strength);
      return (
        tile: tint.withValues(alpha: tint.a * strength),
        glyph: faded,
        title: faded,
        line: faded,
        end: faded,
      );
    }
    if (state.tvFocus) {
      final content = state.tvContent(colors, danger: danger);
      return (
        tile: colors.tileOnWhite,
        glyph: content,
        title: content,
        line: colors.onWhite2,
        end: colors.onWhite1,
      );
    }
    return (
      tile: tint,
      glyph: danger ? colors.dangerText : colors.accent,
      title: danger ? colors.dangerText : colors.text1,
      line: colors.text2,
      end: colors.text3,
    );
  }
}

/// What a row is drawn with in a place that has a look of its own, a panel over a
/// film say: it has no ground at rest, and its texts and its sizes are the place's.
@immutable
class NfRowDress {
  const NfRowDress({
    required this.title,
    required this.line,
    required this.padding,
    required this.least,
    required this.lineGap,
    required this.radius,
  });

  /// The styles of the title and of the line, whose colours are the row's.
  final TextStyle title;
  final TextStyle line;
  final EdgeInsetsDirectional padding;

  /// How high the row is at the least.
  final double least;

  /// The room between the title and the line.
  final double lineGap;
  final double radius;
}

/// The colours of a row's tile, its glyph, its title, its line and the sign at
/// its end.
typedef _RowLook = ({
  Color tile,
  Color glyph,
  Color title,
  Color line,
  Color end,
});
