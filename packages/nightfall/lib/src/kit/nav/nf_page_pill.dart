import 'dart:math' as math;

import 'package:flutter/foundation.dart' show VoidCallback, immutable;
import 'package:flutter/painting.dart'
    show
        AlignmentDirectional,
        Color,
        EdgeInsetsDirectional,
        StadiumBorder,
        TextOverflow;
import 'package:flutter/rendering.dart' show BoxConstraints;
import 'package:flutter/widgets.dart'
    show
        BuildContext,
        Builder,
        Center,
        ConstrainedBox,
        Directionality,
        ExcludeSemantics,
        Flexible,
        Icon,
        IconData,
        IconTheme,
        MainAxisAlignment,
        MainAxisSize,
        MediaQuery,
        OverflowBox,
        Padding,
        Row,
        SizedBox,
        StatelessWidget,
        Text,
        TextDirection,
        ValueKey,
        Widget;

import '../../adaptive/adaptive_types.dart' show DeviceClass;
import '../../tokens/nf_tokens.dart' show NfContext, NfTokens;
import '../../tokens/nf_type.dart' show lineStrut;
import '../controls/nf_inset_border.dart' show NfInsetBorder;
import '../controls/nf_rim_count.dart' show NfRimCount;
import '../feedback/nf_spinner.dart' show NfSpinner, NfSpinnerSize;
import '../icons/nf_icons.dart' show NfIcons;
import '../interaction/nf_interactive.dart'
    show NfInteractionKind, NfInteractive;
import '../text/nf_fit_line.dart' show NfFitLine;
import '../text/nf_label_width.dart' show nfLabelWidthOf, nfLeastLabelWidthOf;
import '../text/nf_own_way.dart' show NfOwnWay;
import 'nf_nav_pill.dart' show NfPillLook, NfPillSurface;
import 'nf_top_pill.dart' show NfTopPill, NfTopPillStyle;

/// How far apart the signs, the name and the chevron stand in a pill that says a name,
/// from what is drawn of one to what is drawn of the next, so that it looks even (the
/// owner, 28 December 2026). A finger may need more ([_Spread]).
const double _even = 16;

/// How far from the pill's edges the first and the last of them stand. For a finger it
/// is more, which leaves less that the signs have to stand apart for their targets.
const double _ends = 20;
const double _endsForFinger = 24;

/// The air that a drawing has in its square at each side, as a part of the square: a
/// sign's (a magnifier, sliders, Refresh, each to half a dp), that of the sign of what
/// is picked, and the chevron's; and what a letter has beside it, in dp.
const double _signAir = 1 / 7;
const double _pickedAir = 1 / 12;
const double _chevronAir = 1 / 4;
const double _letterAir = .6;

/// How large the round face of a sign is there, its layer and its ring, and how far
/// the picker's face reaches back over what it says. So no two of them overlap.
const double _signFace = 30;
const double _pickerReach = 8;

/// The padding at each end of the picker's face that shows its signs alone, and
/// the room between them: 10 dp and 2, so its glyph stands as far from the edge as
/// an action's.
const double _signsPadding = 10;
const double _signsGap = 2;

/// How large the circle is that an action's count has its middle on, and how much the
/// count grows with the text.
const double _countRim = 34;
const double _countGrows = 1.2;

/// The least of a long name that is worth its room, in em of its text: about six
/// letters and the ellipsis.
const double _nameLeast = 4;

/// One of the actions of a page's pill ([NfPagePill]), or the one action of a
/// picker's pill (NfPickerPill): a glyph that does something for the page.
@immutable
class NfPillAction {
  /// An action drawn as [icon] and named [label].
  const NfPillAction({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.stopId,
    this.count,
    this.semanticLabel,
    this.busy = false,
  }) : assert(count == null || count >= 0, 'a count is never negative');

  /// Its glyph.
  final IconData icon;

  /// Its name: the tooltip, and what a screen reader says.
  final String label;

  /// Called when it is pressed.
  final VoidCallback onPressed;

  /// The id of its focus stop, or null to register none.
  final String? stopId;

  /// What it counts, on its rim, or null for no count: the filters that are set.
  final int? count;

  /// What a screen reader says in place of [label] and [count], or null for those.
  final String? semanticLabel;

  /// Whether what it does goes on: a spinner turns in the glyph's place, a press does
  /// nothing, and focus stays, as on a busy `NfIconButton`.
  final bool busy;

  /// What stands on its face: the glyph, [size] big in [color], or the spinner.
  Widget faceOf({required double size, required Color color}) => busy
      ? NfSpinner(size: NfSpinnerSize.xs, color: color)
      : Icon(icon, size: size, color: color);
}

/// The last part of a page's pill ([NfPagePill]): what the page shows, whose press
/// opens the choice of another.
@immutable
class NfPillPicker {
  /// A picker that says [label], or shows [icon] where that finds no room.
  const NfPillPicker({
    required this.label,
    required this.icon,
    required this.onPressed,
    this.leads = false,
    this.stopId,
    this.semanticLabel,
  });

  /// What is picked: a provider's name, or "Choose provider". A name that goes the
  /// other way than the page is cut at its own end (`NfOwnWay`).
  final String label;

  /// The sign of what is picked, or of the kind of thing it is.
  final IconData icon;

  /// Whether [icon] stands before the [label] too, while there is room for both:
  /// it tells one pick from another.
  final bool leads;

  /// Called when it is pressed, with the context of the picker itself, which a menu
  /// opens under: its box reaches to the pill's end and foot.
  final void Function(BuildContext context) onPressed;

  /// The id of its focus stop, or null to register none.
  final String? stopId;

  /// What a screen reader says in place of [label], or null for that.
  final String? semanticLabel;
}

/// Where things stand in a pill that says a name. Its signs, the name and the chevron lie
/// evenly: [gap] from one drawing to the next, and [end] from the pill's edges to the
/// first and the last.
///
/// The slots of the signs lie edge to edge. The last one's reaches as far as the name,
/// where the picker's begins, whose face alone reaches back into it. For a pointer the
/// others end in the middle between two signs. For a finger each is a target wide, the
/// first from the pill's edge on, and [gap] is the least with which every sign stands
/// in its own.
@immutable
class _Spread {
  factory _Spread.of(NfTokens tokens, NfPillLook look, int signs) {
    final drawn = look.glyph * (1 - 2 * _signAir);
    final finger = switch (tokens.device) {
      DeviceClass.phone || DeviceClass.tablet => tokens.sizes.touchTarget,
      _ => null,
    };
    if (finger == null) {
      return _Spread._(signs, drawn: drawn, end: _ends, gap: _even);
    }
    return _Spread._(
      signs,
      drawn: drawn,
      end: _endsForFinger,
      gap: signs == 0
          ? _even
          : math.max(
              _even,
              (signs * finger + _letterAir - _endsForFinger) / signs - drawn,
            ),
      finger: finger,
    );
  }

  const _Spread._(
    this.signs, {
    required this.drawn,
    required this.end,
    required this.gap,
    this.finger,
  });

  final int signs;

  /// How wide a sign's drawing is.
  final double drawn;
  final double end;
  final double gap;

  /// How wide a finger's target is, or null for a pointer.
  final double? finger;

  /// Where what is drawn after [index] signs starts.
  double at(int index) => end + index * (drawn + gap);

  /// Where the slot of the sign [index] ends, and that of the next starts.
  double slotEnd(int index) => index == signs - 1
      ? at(signs) - _letterAir
      : switch (finger) {
          final finger? => (index + 1) * finger,
          null => at(index + 1) - gap / 2,
        };

  double slotStart(int index) => index == 0 ? 0 : slotEnd(index - 1);

  /// How far the face of the sign [index] lies in from its slot's start.
  double faceIn(int index) =>
      at(index) + (drawn - _signFace) / 2 - slotStart(index);
}

/// How the picker is drawn in the room it has.
enum _Face {
  /// Its sign where it leads, its whole name and the chevron.
  whole,

  /// Its whole name and the chevron.
  name,

  /// As much of its name as there is room for, and the chevron.
  cut,

  /// Its sign and the chevron.
  signs,
}

/// The pill of a page's own controls, at the end of the line on which the
/// navigation pill lies (the owner, 27 December 2026): Home's refresh and its
/// provider, Explore's search, filter and source.
///
/// ## Look
///
/// It matches the navigation pill of the same [style] (`NfTopPill`): the same
/// surface and hairline, height, padding and gaps. Its [actions] are glyphs in
/// squares, and the [picker] after them the name of what the page shows and a
/// chevron. All of it is in text-1, as there is no current item. Nothing in it has
/// a ground of its own: hover, press and keyboard focus show as on an item of the
/// navigation pill, over the item's whole slot, so no point inside the pill misses.
///
/// In a pill that says a name everything stands evenly, by what is drawn of it: 16 dp
/// from one to the next, and the same at both its ends. Where a finger needs more for
/// two signs, all of it stands as far apart. Signs alone stand as the navigation
/// pill's items do.
///
/// ## Little room
///
/// It is at most [most] wide. Where the picker doesn't fit, its sign goes first;
/// then its name is cut with an ellipsis, in large text after it has been drawn
/// smaller, down to 100 %; and where less than a few letters would be left, the
/// picker shows its sign and the chevron alone ([leastWidthOf]). What isn't there
/// to read whole is in the tooltip, and a screen reader hears it always.
///
/// ## Focus
///
/// Its parts are stops of the page's own focus group, in the order they lie in,
/// from [order] on.
class NfPagePill extends StatelessWidget {
  /// A pill of [actions] and the [picker] after them, at most [most] wide.
  const NfPagePill({
    super.key,
    this.actions = const [],
    this.picker,
    this.style = NfTopPillStyle.icon,
    required this.most,
    this.order = 0,
    this.pickerFirst = false,
  });

  /// The page's actions, from the start.
  final List<NfPillAction> actions;

  /// What the page shows, after them, or null for the actions alone.
  final NfPillPicker? picker;

  /// The style of the navigation pill beside it, which gives it its sizes.
  final NfTopPillStyle style;

  /// How wide it may be.
  final double most;

  /// The place of its first stop in its focus group.
  final int order;

  /// Whether the picker's stop is there before the actions': the first stop of a
  /// page is where an arrow goes that finds nothing focused.
  final bool pickerFirst;

  /// The least it needs in [context], with [actions] actions and a picker that
  /// shows its signs alone. A page has it beside the navigation pill where that
  /// fits.
  static double leastWidthOf(
    BuildContext context, {
    required int actions,
    NfTopPillStyle style = NfTopPillStyle.icon,
  }) {
    final look = NfTopPill.lookOf(context.nf, style, squares: true);
    return _before(look, actions) + _signsWidth(context, look) + look.inset;
  }

  /// What it needs in [context] with [actions] actions and a picker that says [name]
  /// whole, without its sign. As [leastWidthOf], it makes [context] depend on what a
  /// label's width does.
  ///
  /// With [least] it is how narrow the pill may be for the name to keep all its
  /// letters: in large text that is drawn smaller first.
  static double namedWidthOf(
    BuildContext context, {
    required int actions,
    required String name,
    NfTopPillStyle style = NfTopPillStyle.icon,
    bool least = false,
  }) => _namedWidth(
    context,
    NfTopPill.lookOf(context.nf, style, squares: true),
    actions,
    name,
    least: least,
  );

  static double _namedWidth(
    BuildContext context,
    NfPillLook look,
    int actions,
    String name, {
    bool least = false,
  }) {
    final spread = _Spread.of(context.nf, look, actions);
    final chevron = _glyphOf(context, context.nf.sizes.buttonIconM);
    return spread.at(actions) -
        2 * _letterAir +
        (least ? nfLeastLabelWidthOf : nfLabelWidthOf)(
          context,
          name,
          context.nf.typography.label,
          isName: true,
        ) +
        spread.gap +
        chevron * (1 - 2 * _chevronAir) +
        spread.end;
  }

  /// What the sign of [NfPillPicker.leads] adds to that.
  static double _leadWidth(
    BuildContext context,
    NfPillLook look,
    _Spread spread,
  ) => _glyphOf(context, look.glyph) * (1 - 2 * _pickedAir) + spread.gap;

  /// How far in from the pill's start the picker's face starts.
  static double _before(NfPillLook look, int actions) =>
      look.inset + actions * (look.itemWidth! + look.gap);

  static double _signsWidth(BuildContext context, NfPillLook look) =>
      2 * _signsPadding +
      _glyphOf(context, look.glyph) +
      _signsGap +
      _glyphOf(context, context.nf.sizes.buttonIconM);

  /// How large an `Icon` of [size] is: it grows with the text scale where the icon
  /// theme says so.
  static double _glyphOf(BuildContext context, double size) =>
      IconTheme.of(context).applyTextScaling ?? false
      ? MediaQuery.textScalerOf(context).scale(size)
      : size;

  /// The most of the picker that fits.
  _Face _faceOf(BuildContext context, NfPillLook look) {
    final picker = this.picker!;
    double needs({bool least = false}) =>
        _namedWidth(context, look, actions.length, picker.label, least: least);
    final name = needs();
    if (picker.leads) {
      final spread = _Spread.of(context.nf, look, actions.length);
      if (name + _leadWidth(context, look, spread) <= most) return _Face.whole;
    }
    if (name <= most || needs(least: true) <= most) return _Face.name;
    final style = context.nf.typography.label;
    final em = MediaQuery.textScalerOf(context).scale(style.fontSize!);
    final least =
        name -
        math.max(
          0,
          nfLabelWidthOf(context, picker.label, style, isName: true) -
              _nameLeast * em,
        );
    return least <= most ? _Face.cut : _Face.signs;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final look = NfTopPill.lookOf(tokens, style, squares: true);
    final picker = this.picker;
    assert(actions.isNotEmpty || picker != null, 'a pill has something in it');
    final face = picker == null ? null : _faceOf(context, look);
    final parts = face == null || face == _Face.signs
        ? _signsAlone(context, look)
        : _withName(context, look, picker!, face);
    final direction = Directionality.of(context);
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: most),
      child: NfPillSurface(
        height: NfTopPill.heightOf(tokens, style),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          // Laid from its end, its last part is the first to be built.
          textDirection: !pickerFirst
              ? direction
              : switch (direction) {
                  TextDirection.ltr => TextDirection.rtl,
                  TextDirection.rtl => TextDirection.ltr,
                },
          children: pickerFirst ? parts.reversed.toList() : parts,
        ),
      ),
    );
  }

  /// The parts of a pill of signs: slots as wide as the navigation pill's.
  List<Widget> _signsAlone(BuildContext context, NfPillLook look) {
    final count = actions.length + (picker == null ? 0 : 1);
    EdgeInsetsDirectional insetOf(int index) => EdgeInsetsDirectional.fromSTEB(
      index == 0 ? look.inset : look.gap / 2,
      look.inset,
      index == count - 1 ? look.inset : look.gap / 2,
      look.inset,
    );
    return [
      for (final (index, action) in actions.indexed)
        _actionOf(
          context,
          action,
          look,
          order + index,
          inset: insetOf(index),
          width: look.itemWidth!,
        ),
      if (picker case final picker?)
        Flexible(
          child: _pickerOf(
            context,
            picker,
            look,
            order + count - 1,
            inset: insetOf(count - 1),
            padding: const EdgeInsetsDirectional.symmetric(
              horizontal: _signsPadding,
            ),
            says: [
              _signOf(context, picker, look),
              const SizedBox(width: _signsGap),
            ],
            tooltip: picker.label,
          ),
        ),
    ];
  }

  /// The parts of a pill that says the name of its [picker], drawn as [face], evenly
  /// ([_Spread]).
  List<Widget> _withName(
    BuildContext context,
    NfPillLook look,
    NfPillPicker picker,
    _Face face,
  ) {
    final tokens = context.nf;
    final style = tokens.typography.label;
    final way = NfOwnWay.ofName(context, picker.label);
    final last = actions.length - 1;
    final spread = _Spread.of(tokens, look, actions.length);
    final height = NfTopPill.heightOf(tokens, this.style);
    final signs = [
      for (final (index, action) in actions.indexed)
        _actionOf(
          context,
          action,
          look,
          order + index,
          inset: EdgeInsetsDirectional.fromSTEB(
            spread.faceIn(index),
            (height - _signFace) / 2,
            spread.slotEnd(index) -
                spread.slotStart(index) -
                spread.faceIn(index) -
                _signFace,
            (height - _signFace) / 2,
          ),
          width: _signFace,
        ),
    ];
    // Where the picker's slot starts, and its face: at the pill's own padding with no
    // sign before it.
    final slot = last < 0 ? 0.0 : spread.slotEnd(last);
    final from = last < 0 ? look.inset : spread.at(last + 1) - _pickerReach;
    final leads = face == _Face.whole && picker.leads;
    final glyph = _glyphOf(context, look.glyph);
    final chevron = _glyphOf(context, tokens.sizes.buttonIconM);
    // How far in from the slot's or the face's start what it says begins. A sign that
    // leads begins with the air of its square, some of which lies before that.
    final start =
        spread.at(last + 1) -
        math.max(from, slot) -
        (leads ? glyph * _pickedAir : _letterAir);
    final control = _pickerOf(
      context,
      picker,
      look,
      order + actions.length,
      inset: EdgeInsetsDirectional.fromSTEB(
        from - slot,
        look.inset,
        look.inset,
        look.inset,
      ),
      padding: EdgeInsetsDirectional.only(
        start: math.max(0, start),
        end: spread.end - chevron * _chevronAir - look.inset,
      ),
      says: [
        if (leads) ...[
          SizedBox(
            width: glyph + math.min(0, start),
            height: glyph,
            child: OverflowBox(
              alignment: AlignmentDirectional.centerEnd,
              maxWidth: glyph,
              child: _signOf(context, picker, look),
            ),
          ),
          SizedBox(width: spread.gap - glyph * _pickedAir - _letterAir),
        ],
        Flexible(
          // The pill is read by the control's own name.
          child: ExcludeSemantics(
            // In large text it is drawn smaller first, down to 100 %.
            child: NfFitLine.label(
              context,
              style,
              Text(
                picker.label,
                textDirection: way.textDirection,
                textAlign: way.textAlign,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.ellipsis,
                style: style.copyWith(color: tokens.colors.text1),
                strutStyle: lineStrut(style),
              ),
            ),
          ),
        ),
        SizedBox(width: spread.gap - _letterAir - chevron * _chevronAir),
      ],
      // A name that shows whole needs none.
      tooltip: face == _Face.cut ? picker.label : null,
    );
    return [...signs, Flexible(child: control)];
  }

  /// The slot of [action], a face [width] wide and [inset] in it.
  Widget _actionOf(
    BuildContext context,
    NfPillAction action,
    NfPillLook look,
    int order, {
    required EdgeInsetsDirectional inset,
    required double width,
  }) {
    final c = context.nf.colors;
    Widget face = Center(
      child: action.faceOf(size: look.glyph, color: c.text1),
    );
    if (action.count case final count?) {
      // A disc's count hangs over its edge. The pill's has to stay in the pill, clear
      // of its line, so it stands nearer to the glyph and grows less.
      face = OverflowBox(
        minWidth: _countRim,
        maxWidth: _countRim,
        minHeight: _countRim,
        maxHeight: _countRim,
        child: NfRimCount(
          count: count,
          cutOut: c.surface2,
          said: action.semanticLabel == null,
          grows: _countGrows,
          disc: face,
        ),
      );
    }
    return NfInteractive(
      kind: NfInteractionKind.row,
      // The ink, the layer and the ring follow the face inside its slot.
      shape: NfInsetBorder.directional(const StadiumBorder(), inset),
      onTap: action.busy ? null : action.onPressed,
      stopId: action.stopId,
      order: order,
      tooltip: action.label,
      semanticLabel: action.semanticLabel ?? action.label,
      builder: (_, _) => Padding(
        padding: inset,
        child: SizedBox(
          key: ValueKey<String>('nf.face.${action.stopId}'),
          width: width,
          height: math.min(width, look.itemHeight),
          child: face,
        ),
      ),
    );
  }

  Widget _signOf(BuildContext context, NfPillPicker picker, NfPillLook look) =>
      Icon(picker.icon, size: look.glyph, color: context.nf.colors.text1);

  /// The [picker]'s control: what it [says], and the chevron, [padding] in from the ends of
  /// its face, which lies [inset] in its box. With a start below 0 the face reaches out
  /// of the box there, by what is drawn alone: a press there is the sign's before it, and
  /// [padding] counts from the box.
  Widget _pickerOf(
    BuildContext context,
    NfPillPicker picker,
    NfPillLook look,
    int order, {
    required EdgeInsetsDirectional inset,
    required EdgeInsetsDirectional padding,
    required List<Widget> says,
    required String? tooltip,
  }) {
    final out = math.max(0.0, -inset.start);
    final inside = inset.copyWith(start: math.max(0, inset.start));
    return Builder(
      builder: (context) => NfInteractive(
        kind: NfInteractionKind.row,
        shape: NfInsetBorder.directional(const StadiumBorder(), inset),
        inkShape: NfInsetBorder.directional(const StadiumBorder(), inside),
        inkOutset: EdgeInsetsDirectional.only(start: out),
        onTap: () => picker.onPressed(context),
        stopId: picker.stopId,
        order: order,
        tooltip: tooltip,
        semanticLabel: picker.semanticLabel ?? picker.label,
        builder: (_, _) => Padding(
          padding: inside,
          child: SizedBox(
            key: ValueKey<String>('nf.face.${picker.stopId}'),
            height: look.itemHeight,
            child: Padding(
              padding: padding,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  ...says,
                  Icon(
                    NfIcons.chevronDown,
                    size: context.nf.sizes.buttonIconM,
                    color: context.nf.colors.text1,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
