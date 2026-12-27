/// What one look brings to a list of links ([SourceDrawing]), and the first of
/// the looks, that of the sources panel ([SourceCardDrawing]; phase 4, 4A-R2): the
/// rows of the panel over a film, with a button that saves the link, and the best
/// one on a ground of its own.
///
/// @docImport 'package:skystream/common/sources/source_list.dart';
library;

import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Tooltip;
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        NfButton,
        NfButtonSize,
        NfButtonStyle,
        NfContext,
        NfIconButton,
        NfIcons,
        NfInteractionKind,
        NfInteractionState,
        NfInteractive,
        NfMotion,
        NfOwnWay,
        NfRing,
        NfTokens,
        nfCaps,
        tvPx;
import 'package:skystream/common/downloads/download_look.dart';
import 'package:skystream/common/sources/source_labels.dart';
import 'package:skystream/common/sources/source_places.dart';
import 'package:skystream/common/sources/source_row.dart';
import 'package:skystream/common/sources/source_row_face.dart';
import 'package:skystream/common/widgets/quiet_row.dart';
import 'package:skystream/common/widgets/scaled_line_height.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// What one look brings to the list: how high everything in it is, which the
/// list has to know before it builds anything, and the widget of each entry.
///
/// The places, the scroll, the focus and the presses are the list's own, the
/// same for every look.
abstract class SourceDrawing {
  const SourceDrawing();

  /// The room between one entry and the next.
  double get gap;

  /// How much of its neighbour shows beside the row that has the focus.
  double get edge;

  double heightOf(SourceEntry entry);

  /// The widget of [entry], which gets the height [heightOf] says. [handles] is
  /// null for an entry that takes no focus.
  Widget draw(SourceEntry entry, SourceHandles? handles);
}

/// What the list gives an entry's widget: its place in the focus, and what a
/// press on it does.
@immutable
final class SourceHandles {
  const SourceHandles({
    required this.stopId,
    required this.node,
    required this.downloadNode,
    required this.autofocus,
    required this.onPress,
    required this.onDownload,
  });

  final String stopId;
  final FocusNode node;

  /// The node of the button at the row's end, whose stop is
  /// `<stopId>.download`.
  final FocusNode downloadNode;
  final bool autofocus;

  final VoidCallback onPress;

  /// Null in a list that saves nothing, which draws no button for it.
  final VoidCallback? onDownload;
}

/// The sources panel's rows: a name of up to two lines and one quiet line, as in the
/// panel over a film ([QuietRowFace]).
///
/// A name that is short leaves its second line out, so each row is measured before it
/// is built, once for as long as it says the same.
final class SourceCardDrawing extends SourceDrawing {
  SourceCardDrawing._(
    this._context, {
    required this.tokens,
    required this.l10n,
    required TextScaler scaler,
    required this.width,
    required this.picksSave,
    required this.saves,
    required this.turns,
  }) : labels = SourceLabels(l10n),
       look = QuietRowLook(tokens),
       _scaler = scaler;

  /// For rows [width] wide in the list at [context], which has to live as long, and
  /// makes another one when its text, its size or its language changes.
  factory SourceCardDrawing.of(
    BuildContext context, {
    required double width,
    bool picksSave = false,
    bool saves = false,
  }) {
    final tokens = context.nf;
    return SourceCardDrawing._(
      context,
      tokens: tokens,
      l10n: AppLocalizations.of(context)!,
      scaler: MediaQuery.textScalerOf(context),
      width: width,
      picksSave: picksSave,
      saves: saves,
      turns: tokens.device != DeviceClass.tv && !NfMotion.reduced(context),
    );
  }

  final BuildContext _context;
  final NfTokens tokens;
  final AppLocalizations l10n;
  final SourceLabels labels;
  final QuietRowLook look;
  final TextScaler _scaler;

  /// How wide a row is.
  final double width;

  /// Whether a press on a row saves its link, where it plays it else.
  final bool picksSave;

  /// Whether a row has a button that saves its link, where that is offered.
  final bool saves;

  /// Whether a ring turns while nobody knows how long something takes. On a TV it
  /// stands still: every turn is a frame that a weak one has to draw.
  final bool turns;

  bool get _tv => tokens.device == DeviceClass.tv;
  bool get _phone => tokens.device == DeviceClass.phone;

  /// Whether a finger is what presses here.
  bool get _touch => _phone || tokens.device == DeviceClass.tablet;

  @override
  double get gap => look.gap;

  /// The next row's upper edge and half of its name.
  @override
  double get edge => padding.top + _titleLine / 2;

  /// The room inside a row.
  EdgeInsetsDirectional get padding => look.padding;

  double get _betweenButtons => _phone ? 4 : 8;

  late final TextStyle _caption = tokens.typography.caption.copyWith(
    fontWeight: FontWeight.w600,
    letterSpacing: tokens.typography.caption.fontSize! * 0.08,
  );
  late final TextStyle _heading = tokens.typography.label.copyWith(
    fontWeight: FontWeight.w600,
  );

  late final double _titleLine = scaledLineHeight(_scaler, look.title);
  late final double _detailLine = scaledLineHeight(_scaler, look.detail);

  /// The room at a row's end for the round button, or none.
  double _discOf(SourceRow row, SourceSectionTone tone) =>
      saves && row.download.isShown && !_hasButtons(tone)
      ? tokens.sizes.buttonS
      : 0;

  /// How high the words of the rows are that were asked for, by a row's number.
  final Map<int, ({SourceRow row, double atEnd, double height})> _faces = {};

  double _faceOf(SourceRow row, SourceSectionTone tone) {
    final atEnd = _discOf(row, tone);
    if (_faces[row.id] case (row: final was, atEnd: final had, :final height)
        when had == atEnd && was == row) {
      return height;
    }
    final height = QuietRowFace.heightOf(
      _context,
      look,
      width: width,
      title: row.title,
      line: labels.lineOf(row),
      atEnd: atEnd,
    );
    _faces[row.id] = (row: row, atEnd: atEnd, height: height);
    return height;
  }

  /// How high a still row is: as one with a short name.
  late final double _ghost = math.max(
    look.least,
    padding.vertical + _titleLine + look.underTitle + _detailLine,
  );

  /// Whether a card of [tone] has its buttons under its texts: the best link's,
  /// but on a TV, where a card is one thing to press.
  bool _hasButtons(SourceSectionTone tone) =>
      tone == SourceSectionTone.topPick && !_tv;

  /// The room over a heading: the best link's is the first in the list.
  double _overHeading(SourceSection section) => switch (section.tone) {
    SourceSectionTone.topPick => 0,
    _ => _tv ? tvPx(20) : 12,
  };

  /// The room between a heading's glyph and its words.
  double get _afterGlyph => _tv
      ? tvPx(12)
      : _phone
      ? 6
      : 8;

  @override
  double heightOf(SourceEntry entry) => switch (entry) {
    // Over its buttons there is the room that a row has under its words.
    SourceCardEntry(:final row, :final tone) =>
      _faceOf(row, tone) +
          (_hasButtons(tone) ? tokens.sizes.buttonS + padding.bottom : 0),
    SourceGhostEntry() => _ghost,
    SourceHeadingEntry(:final section) =>
      _overHeading(section) +
          scaledLineHeight(
            _scaler,
            section.tone == SourceSectionTone.topPick ? _caption : _heading,
          ),
    SourceFoldEntry(:final section) =>
      _touch
          ? tokens.sizes.touchTarget
          : (_tv ? _overHeading(section) : 0) + tokens.sizes.buttonS,
  };

  @override
  Widget draw(SourceEntry entry, SourceHandles? handles) => switch (entry) {
    SourceCardEntry(:final row, :final tone) => SourceCard(
      row: row,
      tone: tone,
      drawing: this,
      handles: handles!,
    ),
    SourceHeadingEntry(:final section) => SourceHeadingText(
      section: section,
      drawing: this,
    ),
    SourceFoldEntry(:final section) => SourceFoldLine(
      section: section,
      drawing: this,
      handles: handles!,
    ),
    SourceGhostEntry(:final index) => SourceGhostCard(
      first: index == 0,
      drawing: this,
      handles: handles,
    ),
  };
}

/// A link as a row (4A-R2). All of it is one thing to press, and a button to
/// save it stands at its end where that is offered.
///
/// The best link lies on a lighter ground, and shows its buttons under its texts,
/// off a TV. Its Play says what a press on the row does. It is drawn, no more: the
/// press goes through it to the row, and neither a key nor a screen reader finds it.
class SourceCard extends StatelessWidget {
  const SourceCard({
    super.key,
    required this.row,
    required this.tone,
    required this.drawing,
    required this.handles,
  });

  final SourceRow row;
  final SourceSectionTone tone;
  final SourceCardDrawing drawing;
  final SourceHandles handles;

  @override
  Widget build(BuildContext context) {
    final download = handles.onDownload == null
        ? SourceDownload.hidden
        : row.download;
    final buttons = drawing._hasButtons(tone);
    final sizes = drawing.tokens.sizes;
    return Stack(
      fit: StackFit.expand,
      children: [
        NfInteractive(
          kind: NfInteractionKind.row,
          shape: drawing.look.shape,
          stopId: handles.stopId,
          order: 0,
          focusNode: handles.node,
          autofocus: handles.autofocus,
          onTap: handles.onPress,
          semanticLabel: drawing.labels.semanticsOf(row),
          builder: (context, state) => ExcludeSemantics(child: _face(state)),
        ),
        if (buttons)
          _buttons(download)
        else if (download.isShown)
          PositionedDirectional(
            top: 0,
            bottom: 0,
            // The disc stands on the row's edge of its texts, and the box a
            // finger presses reaches past it.
            end: drawing.padding.end - _outside(sizes.buttonS),
            child: Center(child: _told(download, _disc(download))),
          ),
      ],
    );
  }

  /// The round button that saves the link.
  Widget _disc(SourceDownload download) => NfIconButton(
    icon: _iconOf(download),
    ring: _ringOf(download),
    tooltip: switch (download) {
      // What is off shows why.
      SourceDownload(:final reason?) => reason,
      SourceDownload(:final begun?) => begun.nameOn(drawing.l10n),
      SourceDownload(isChecking: true) => drawing.l10n.titleDownloadChecking,
      _ => drawing.l10n.download,
    },
    name: download.begun?.spokenOn(drawing.l10n),
    onPressed: download.isOffered ? handles.onDownload : null,
    size: NfButtonSize.s,
    focusNode: handles.downloadNode,
    stopId: '${handles.stopId}.download',
    order: 1,
  );

  static IconData _iconOf(SourceDownload download) =>
      download.begun?.icon ?? NfIcons.download;

  /// What is round the arrow. While nobody knows how long it takes it turns, but
  /// where nothing else of the list does either: on a TV, under a video.
  NfRing? _ringOf(SourceDownload download) {
    final ring = download.isChecking
        ? const NfRing(progress: null)
        : download.begun?.ringOn(drawing.l10n);
    return ring?.progress == null && ring != null && !drawing.turns
        ? const NfRing(progress: .25)
        : ring;
  }

  /// What a screen reader hears of the [button] that saves the link. One that is
  /// off is heard alike on every card: what it is, that it is off, and as its
  /// hint the reason. Android's reader keeps the state for the end.
  Widget _told(SourceDownload download, Widget button) =>
      download.reason == null
      ? button
      : Semantics(
          container: true,
          excludeSemantics: true,
          button: true,
          enabled: false,
          label: drawing.l10n.downloadNow,
          hint: download.reason,
          child: button,
        );

  /// How far the box that a finger presses reaches past a control [size] high.
  double _outside(double size) =>
      math.max(0, (drawing.tokens.sizes.touchTarget - size) / 2);

  Widget _face(NfInteractionState state) {
    final atEnd = drawing._discOf(row, tone);
    final face = QuietRowFace(
      look: drawing.look,
      state: state,
      title: row.title,
      line: drawing.labels.lineOf(row),
      isSetBack:
          tone == SourceSectionTone.faded || SourceRowFace.isSetBack(row),
      // The texts end where the button's disc begins.
      endWidget: atEnd == 0 ? null : SizedBox(width: atEnd),
    );
    if (tone != SourceSectionTone.topPick || state.tvFocus) return face;
    return DecoratedBox(
      decoration: ShapeDecoration(
        // A shade under that of a button, which stands on it.
        color: drawing.tokens.colors.surface3,
        shape: drawing.look.shape,
      ),
      child: Align(alignment: Alignment.topCenter, child: face),
    );
  }

  /// Play, and beside it what saves the link: with its words, or as the round button
  /// of the other cards where large text leaves "Download now" no room. That goes by
  /// these words alone, whatever it says later, so that no state takes the button from
  /// under a focus.
  Widget _buttons(SourceDownload download) {
    final l10n = drawing.l10n;
    final sizes = drawing.tokens.sizes;
    final padding = drawing.padding;
    final outside = _outside(sizes.buttonS);
    final play = drawing.picksSave
        ? l10n.download
        : row.opensApp
        ? l10n.sourcesOpen
        : l10n.play;
    final playIcon = drawing.picksSave
        ? NfIcons.download
        : row.opensApp
        ? null
        : NfIcons.play;
    return PositionedDirectional(
      start: 0,
      end: 0,
      bottom: padding.bottom - (drawing._touch ? outside : 0),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final style = drawing._phone
              ? NfButtonStyle.text
              : NfButtonStyle.tonal;
          final fits =
              NfButton.widthOf(
                    context,
                    play,
                    style: NfButtonStyle.filled,
                    size: NfButtonSize.s,
                    icon: playIcon != null,
                  ) +
                  drawing._betweenButtons +
                  NfButton.widthOf(
                    context,
                    l10n.downloadNow,
                    style: style,
                    size: NfButtonSize.s,
                    icon: true,
                  ) <=
              constraints.maxWidth - padding.horizontal;
          final drawn = IgnorePointer(
            child: ExcludeSemantics(
              child: ExcludeFocus(
                child: NfButton(
                  label: play,
                  icon: playIcon,
                  style: NfButtonStyle.filled,
                  size: NfButtonSize.s,
                  onPressed: _nothing,
                ),
              ),
            ),
          );
          return Padding(
            padding: EdgeInsetsDirectional.only(
              start: padding.start,
              end: padding.end - (download.isShown && !fits ? outside : 0),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                // Two that give way would each get half the room.
                if (fits) drawn else Flexible(child: drawn),
                if (download.isShown) ...[
                  SizedBox(width: drawing._betweenButtons),
                  if (fits)
                    Flexible(child: _told(download, _save(download, style)))
                  else
                    _told(download, _disc(download)),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  /// The button with its words that saves the link.
  Widget _save(SourceDownload download, NfButtonStyle style) {
    final l10n = drawing.l10n;
    final begun = download.begun;
    final save = NfButton(
      label: download.isChecking
          ? l10n.titleDownloadChecking
          : begun?.wordOn(l10n) ?? l10n.downloadNow,
      semanticLabel: begun?.spokenOn(l10n),
      icon: _iconOf(download),
      ring: _ringOf(download),
      style: style,
      size: NfButtonSize.s,
      onPressed: download.isOffered ? handles.onDownload : null,
      focusNode: handles.downloadNode,
      stopId: '${handles.stopId}.download',
      order: 1,
    );
    return switch (download.reason) {
      null => save,
      final reason => Tooltip(message: reason, child: save),
    };
  }

  /// What the drawn Play does, which no press reaches: a button with nothing to
  /// do would look disabled.
  static void _nothing() {}
}

/// The heading over a section's rows.
class SourceHeadingText extends StatelessWidget {
  const SourceHeadingText({
    super.key,
    required this.section,
    required this.drawing,
  });

  final SourceSection section;
  final SourceCardDrawing drawing;

  @override
  Widget build(BuildContext context) {
    final colors = drawing.tokens.colors;
    final heading = section.heading!;
    final top = section.tone == SourceSectionTone.topPick;
    final style = top
        ? drawing._caption.copyWith(color: colors.text3)
        : drawing._heading.copyWith(color: colors.text2);
    final way = NfOwnWay.ofName(context, heading);
    final text = Text(
      top
          ? nfCaps(heading, locale: Localizations.maybeLocaleOf(context))
          : heading,
      semanticsLabel: heading,
      textDirection: way.textDirection,
      textAlign: way.textAlign,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      strutStyle: lineStrut(style),
      style: style,
    );
    return Semantics(
      container: true,
      header: true,
      headingLevel: 2,
      child: Padding(
        // In line with the words of the rows.
        padding: EdgeInsetsDirectional.symmetric(
          horizontal: drawing.padding.start,
        ),
        child: Align(
          alignment: AlignmentDirectional.bottomStart,
          child: section.tone == SourceSectionTone.plain
              ? Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      drawing.picksSave ? NfIcons.download : NfIcons.play,
                      size: drawing.tokens.sizes.buttonIconS,
                      color: colors.text2,
                    ),
                    SizedBox(width: drawing._afterGlyph),
                    Flexible(child: text),
                  ],
                )
              : text,
        ),
      ),
    );
  }
}

/// The line of a section that opens and closes: its words, which say how many
/// rows it has, and an arrow that turns.
class SourceFoldLine extends StatelessWidget {
  const SourceFoldLine({
    super.key,
    required this.section,
    required this.drawing,
    required this.handles,
  });

  final SourceSection section;
  final SourceCardDrawing drawing;
  final SourceHandles handles;

  @override
  Widget build(BuildContext context) => Align(
    alignment: AlignmentDirectional.bottomStart,
    child: SizedBox(
      height: drawing._touch
          ? drawing.tokens.sizes.touchTarget
          : drawing.tokens.sizes.buttonS,
      child: NfInteractive(
        kind: NfInteractionKind.control,
        stopId: handles.stopId,
        focusNode: handles.node,
        autofocus: handles.autofocus,
        onTap: handles.onPress,
        builder: _face,
      ),
    ),
  );

  Widget _face(BuildContext context, NfInteractionState state) {
    final tokens = drawing.tokens;
    final tv = state.television;
    final (fill, ink) = state.tvFocus
        ? (state.tvFill(tokens.colors), state.tvContent(tokens.colors))
        // On a TV a bare word is nothing to find from the sofa, so it rests on
        // a fill, as the kit's buttons do.
        : (tv ? tokens.colors.surface4 : null, tokens.colors.text2);
    final open = section.open!;
    return Semantics(
      expanded: open,
      child: DecoratedBox(
        decoration: ShapeDecoration(color: fill, shape: const StadiumBorder()),
        child: Padding(
          padding: tv
              ? EdgeInsetsDirectional.only(start: tvPx(22), end: tvPx(16))
              : EdgeInsetsDirectional.only(
                  start: drawing.padding.start,
                  end: 8,
                ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  section.heading!,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: tokens.typography.buttonS.copyWith(color: ink),
                ),
              ),
              SizedBox(width: tv ? tvPx(12) : tokens.spacing.s4),
              RotatedBox(
                quarterTurns: open ? 2 : 0,
                child: Icon(
                  NfIcons.chevronDown,
                  size: tokens.sizes.buttonIconS,
                  color: ink,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A still row that stands where a link will.
///
/// The [first] one says that links are on their way: as a stop where there are
/// [handles], which a TV's focus rests on until the first link takes its place
/// (Ruling 3F-34), else to a screen reader alone.
class SourceGhostCard extends StatelessWidget {
  const SourceGhostCard({
    super.key,
    required this.first,
    required this.drawing,
    required this.handles,
  });

  final bool first;
  final SourceCardDrawing drawing;
  final SourceHandles? handles;

  @override
  Widget build(BuildContext context) {
    final handles = this.handles;
    final loading = drawing.l10n.loading;
    if (handles != null) {
      return NfInteractive(
        kind: NfInteractionKind.row,
        shape: drawing.look.shape,
        stopId: handles.stopId,
        focusNode: handles.node,
        autofocus: handles.autofocus,
        semanticLabel: loading,
        builder: (context, state) => _face(state),
      );
    }
    final face = _face(const NfInteractionState());
    return first
        ? Semantics(liveRegion: true, label: loading, child: face)
        : face;
  }

  Widget _face(NfInteractionState state) {
    final look = drawing.look;
    final colors = look.colors;
    final fill = state.tvFocus ? colors.veilOnWhite : colors.surface4;
    Widget bar(double line, {required double share}) => SizedBox(
      height: line,
      child: FractionallySizedBox(
        alignment: AlignmentDirectional.centerStart,
        widthFactor: share,
        heightFactor: 0.55,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.all(
              Radius.circular(drawing.tokens.radii.skeletonText),
            ),
          ),
        ),
      ),
    );
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: state.tvFocus ? state.tvFill(colors) : null,
        shape: look.shape,
      ),
      child: Padding(
        padding: look.padding,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            bar(drawing._titleLine, share: 0.6),
            SizedBox(height: look.underTitle),
            bar(drawing._detailLine, share: 0.4),
          ],
        ),
      ),
    );
  }
}
