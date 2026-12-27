import 'dart:math' as math;

import 'package:flutter/painting.dart';
import 'package:flutter/widgets.dart' show IconData;
import 'package:nightfall/nightfall.dart'
    show NfColors, NfIcons, NfLinedTabs, NfSizes, NfTokens;
import 'package:sky_player_mpv/osd.dart';

import '../../../../../common/widgets/quiet_row.dart'
    show QuietInks, QuietRowEnd, nameInParts, nameLinesAt;
import '../../../../../common/widgets/scaled_line_height.dart';
import '../../../../../l10n/generated/app_localizations.dart';
import '../../screen/panel/panel_row_tile.dart' show PanelRowLook;
import '../../view_models/player_metrics.dart' show DeviceClass;
import '../../view_models/player_panel_model.dart';
import '../osd_look.dart';
import '../osd_parts.dart';
import 'panel_face.dart';
import 'panel_pane.dart' show PanelField;

/// The parts of a stepper that a mouse can press beside the row.
String panelStepId(PanelStep step, String row) => 'panel.${step.name}.$row';

/// The part of a row.
String panelRowId(String row) => 'panel.row.$row';

/// The parts of the line to type into.
const panelFieldId = 'panel.field';
const panelClearId = 'panel.clear';
const panelGoId = 'panel.go';

/// A spinner in the panel. They are drawn on a layer of their own, so that they
/// turn and the panel stands still. In the screen's pixels.
final class PanelSpinner {
  const PanelSpinner(
    this.place, {
    required this.stroke,
    required this.arc,
    required this.ring,
  });

  final Rect place;
  final double stroke;
  final Color arc;
  final Color ring;
}

/// Something in the panel as high as it wants to be. It is laid out once, and
/// drawn with its upper corner at the start side, in dp.
final class PanelBlock {
  const PanelBlock(this.height, this._draw);

  /// One under the other.
  factory PanelBlock.column(List<PanelBlock> blocks) => PanelBlock(
    blocks.fold(0, (sum, block) => sum + block.height),
    (at) sync* {
      var y = at.dy;
      for (final block in blocks) {
        yield* block.draw(Offset(at.dx, y));
        y += block.height;
      }
    },
  );

  factory PanelBlock.gap(double height) => PanelBlock(height, (_) => const []);

  final double height;
  final Iterable<OsdPart> Function(Offset at) _draw;

  Iterable<OsdPart> draw(Offset at) => _draw(at);
}

/// How large the words of the panel's tabs are, and how far each lies from the ends
/// of its tab ([NfLinedTabs.setIn]).
typedef TabSet = ({double size, double reach});

/// Draws what the options panel holds with the kit's sizes, as the panel's
/// widgets do in the app's own window. The lengths come from the same place as
/// theirs, `PanelRowLook`.
///
/// All of it is as wide as [width] and begins at the start side: x is measured
/// from there, and [_box] and [_x] turn that into the screen's.
final class PanelPen {
  PanelPen(this.look, this.l10n, {required this.touch, required this.width})
    : _tokens = NfTokens.forDevice(look.metrics.device)
          .copyWith(colors: look.metrics.colors);

  final OsdLook look;
  final AppLocalizations l10n;
  final OsdTouch touch;
  final double width;
  final NfTokens _tokens;
  late final _row = PanelRowLook(_tokens, l10n);

  /// The spinners of what was drawn, and where its glyphs to press are, in dp.
  final spinners = <PanelSpinner>[];
  final icons = <String, Rect>{};

  NfColors get _colors => _tokens.colors;
  NfSizes get _sizes => _tokens.sizes;
  bool get _tv => look.metrics.device == DeviceClass.tv;

  /// The room of a round button. Off a TV the kit gives it more than it shows, also
  /// on a desktop: a target for a finger.
  double get discRoom =>
      _tv ? _sizes.buttonM : math.max(_sizes.buttonM, _sizes.touchTarget);

  /// How much of a row's neighbour shows beside it: its upper edge and half of its
  /// title's first line.
  double get edge => _row.padding.vertical / 2 + _high(_row.title) / 2;

  double _high(TextStyle style) => look.lineHeight(style);

  /// How many lines a text of [most] has with the viewer's text size.
  int _grown(int most) =>
      linesAt(look.metrics.textScaler, _tokens.typography, most: most);

  /// [from] so far from the start side of something [width] wide that begins at
  /// [at].
  double _x(Offset at, double from, {double? within}) =>
      look.mirrored ? at.dx + (within ?? width) - from : at.dx + from;

  Rect _box(Offset at, double from, double top, Size size, {double? within}) {
    final x = _x(at, from, within: within);
    return Rect.fromLTWH(
      look.mirrored ? x - size.width : x,
      at.dy + top,
      size.width,
      size.height,
    );
  }

  OsdAlign get _start => look.mirrored ? OsdAlign.right : OsdAlign.left;

  /// A text that begins [from] the start side and has [room] to there.
  OsdText _text(
    String text,
    TextStyle style,
    Offset at, {
    required double from,
    required double top,
    required double room,
    int most = 1,
  }) => look.text(
    text,
    style,
    at: Offset(_x(at, from), at.dy + top),
    align: _start,
    width: math.max(0, room),
    maxLines: most,
  );

  int _linesOf(String text, TextStyle style, double room, {int most = 1}) =>
      look.fit(text, style, room: math.max(0, room), maxLines: most).lines;

  void _spin(
    Offset center,
    double size,
    double stroke,
    Color arc,
    Color ring,
  ) => spinners.add(
    PanelSpinner(
      look.square(center, size),
      stroke: math.max(1, look.px(stroke)),
      arc: arc,
      ring: ring,
    ),
  );

  /// Whether the part [id] is white: on a TV what has the focus, or the mouse.
  bool _isWhite(String id) =>
      _tv && (touch.focused == id || touch.hovered == id);

  Color _white(String id) => touch.pressed == id
      ? _colors.whitePressed
      : touch.hovered == id
      ? _colors.whiteHover
      : _colors.text1;

  // The rows.

  /// A row of the list with all that goes with it, and the room under it.
  PanelBlock row(PaneRow row) => PanelBlock.column([
    if (row.over.isNotEmpty && !row.isFirst) PanelBlock.gap(_row.overSection),
    ...row.over.map(said),
    switch (row.face) {
      final WordsFace face => _words(row.id, face),
      LateFace(:final face) => _words(row.id, face),
      final SwitchFace face => _switch(row.id, face),
      StepperFace(row: final stepper) =>
        _tv ? _tvStepper(stepper) : _stepper(stepper),
    },
    if (row.under.isNotEmpty) PanelBlock.gap(_row.overSection),
    ...row.under.map(said),
    PanelBlock.gap(_row.gap),
  ]);

  /// As the app's own `QuietRowFace` lays it out. A switch has its [track] at the
  /// end.
  PanelBlock _words(String key, WordsFace face, {SwitchFace? track}) {
    final id = panelRowId(key);
    final padding = _row.padding;
    final sign = switch (face.end) {
      _ when track != null => _sizes.switchTrack.width,
      QuietRowEnd.nothing => 0.0,
      QuietRowEnd.chosen => _row.mark,
      QuietRowEnd.busy => _sizes.spinnerS,
      QuietRowEnd.opens => _row.pointer,
    };
    final from =
        padding.start + (face.icon == null ? 0 : _row.mark + _row.afterMark);
    final room =
        width - from - padding.end - (sign == 0 ? 0 : _row.beforeMark + sign);

    final title = look.own(nameInParts(face.title));
    final titleLines = nameLinesAt(
      look.metrics.textScaler,
      _tokens.typography,
      face.title,
      most: 2,
    );
    final titleHigh = _high(_row.title);
    final named = look.fit(
      title,
      _row.title,
      room: math.max(0, room),
      maxLines: titleLines,
    );
    final nameHigh = named.lines * titleHigh;
    final detailHigh = _high(_row.detail);
    final value = switch (face.value) {
      final value? => look.own(value),
      null => null,
    };
    final valueLines = _grown(1);
    final said = value == null
        ? null
        : look.fit(
            value,
            _row.detail,
            room: math.max(0, room),
            maxLines: valueLines,
          );
    // Beside the name, or under it where the two have no room there.
    final isBeside =
        said != null &&
        named.lines == 1 &&
        said.lines == 1 &&
        named.width + _row.beforeMark + said.width <= room;
    final valueHigh = said == null ? 0.0 : said.lines * detailHigh;
    var high = said == null
        ? nameHigh
        : isBeside
        ? math.max(nameHigh, valueHigh)
        : nameHigh + valueHigh;
    final headHigh = high;

    final line = face.line;
    final ahead = (line?.isGood ?? false) ? _row.dot + _row.afterDot : 0.0;
    final lineAt = high + _row.underTitle;
    final hasLine = line != null && !line.isEmpty;
    if (hasLine) {
      final lines = switch (_facts(line, Offset.zero, room: room - ahead)) {
        final facts? => linesOf(facts, look.measure).length,
        null => 1,
      };
      high = lineAt + lines * detailHigh;
    }
    final barAt = high + _sizes.progressGap;
    if (face.progress != null) high = barAt + _sizes.progressBar;
    final height = math.max(
      _row.least,
      math.max(high, track == null ? 0 : _sizes.switchTrack.height) +
          padding.vertical,
    );
    return PanelBlock(height, (at) {
      final isWhite = _isWhite(id);
      final inks = _row.inks(
        isOn: face.isOn,
        isSetBack: face.isSetBack,
        isLit: touch.focused == id || touch.hovered == id,
        onWhite: isWhite,
      );
      final middle = at.dy + height / 2;
      final top = (height - high) / 2;
      final end = Offset(_x(at, width - padding.end - sign / 2), middle);
      if (face.end == QuietRowEnd.busy) {
        _spin(
          end,
          _sizes.spinnerS,
          _sizes.spinnerStrokeS,
          inks.title,
          isWhite ? _colors.spinnerRingOnWhite : _colors.spinnerRing,
        );
      }
      return pressable(
        look,
        id,
        face: look.rect(at & Size(width, height)),
        radius: _tokens.radii.card * look.scale,
        touch: touch,
        ring: _tv ? OsdRing.none : OsdRing.inside,
        ink: inks.title,
        fill: isWhite ? _white(id) : inks.ground,
        content: [
          if (face.icon case final icon?)
            look.icon(
              icon,
              center: Offset(_x(at, padding.start + _row.mark / 2), middle),
              size: _row.mark,
              color: inks.quiet,
            ),
          _text(
            title,
            _row.title.copyWith(color: inks.title),
            at,
            from: from,
            top: top + (isBeside ? (headHigh - nameHigh) / 2 : 0),
            room: room,
            most: titleLines,
          ),
          if (value != null)
            _text(
              value,
              _row.detail.copyWith(color: inks.quiet),
              at,
              from: isBeside ? from + room - said.width : from,
              top: top + (isBeside ? (headHigh - valueHigh) / 2 : nameHigh),
              room: isBeside ? said.width : room,
              most: valueLines,
            ),
          if (ahead > 0)
            look.disc(
              Offset(
                _x(at, from + _row.dot / 2),
                at.dy + top + lineAt + detailHigh / 2,
              ),
              _row.dot,
              inks.good,
            ),
          if (hasLine)
            ?_facts(
              line,
              Offset(_x(at, from + ahead), at.dy + top + lineAt),
              room: room - ahead,
              inks: inks,
            ),
          if (face.progress case final progress?)
            for (final (part, color) in [
              (1.0, _colors.barTrack),
              (progress, _colors.accent),
            ])
              look.box(
                _box(
                  at,
                  from,
                  top + barAt,
                  Size(
                    math.max(room * part, _sizes.progressBar),
                    _sizes.progressBar,
                  ),
                ),
                fill: color,
                radius: _sizes.progressBar / 2,
              ),
          if (face.end case QuietRowEnd.chosen || QuietRowEnd.opens)
            look.icon(
              face.end == QuietRowEnd.chosen
                  ? NfIcons.check
                  : NfIcons.chevronForward,
              center: end,
              size: sign,
              color: face.end == QuietRowEnd.chosen ? inks.title : inks.quiet,
            ),
          if (track != null)
            ...switchAt(
              Rect.fromCenter(
                center: end,
                width: sign,
                height: _sizes.switchTrack.height,
              ),
              track,
              onWhite: isWhite,
            ),
        ],
      );
    });
  }

  /// [QuietLine.between], held to the fact before it as in the app's own row: a
  /// second line begins with a fact.
  static final String _between = '\u00A0${QuietLine.between.trimLeft()}';

  /// The facts of [line] beside each other, each in the ink of its tone. Null for a
  /// line that is the dot alone.
  OsdText? _facts(
    QuietLine line,
    Offset at, {
    required double room,
    QuietInks? inks,
  }) {
    TextStyle style(QuietTone tone) => _row.detail.copyWith(
      color: inks?.of(tone),
      fontWeight: tone == QuietTone.strong ? FontWeight.w600 : null,
    );
    if (line.parts.isEmpty) return null;
    final [first, ...rest] = line.parts;
    return look.text(
      look.own(first.text),
      style(first.tone),
      at: at,
      align: _start,
      width: math.max(0, room),
      maxLines: _row.linesOf(look.metrics.textScaler, line),
      more: [
        for (final part in rest) ...[
          (_between, style(QuietTone.quiet)),
          (look.own(part.text), style(part.tone)),
        ],
      ],
    );
  }

  // A switch.

  PanelBlock _switch(String key, SwitchFace face) => _words(
    key,
    WordsFace(title: face.title, line: face.line, isSetBack: face.isOff),
    track: face,
  );

  /// The kit's `NfSwitch` in [place].
  List<OsdPart> switchAt(Rect place, SwitchFace face, {required bool onWhite}) {
    Color ink(Color color) => face.isOff
        ? color.withValues(alpha: color.a * _tokens.states.disabledContent)
        : color;
    final end = place.height / 2;
    final isRight = face.isOn != look.mirrored;
    final thumb = Offset(
      isRight ? place.right - end : place.left + end,
      place.center.dy,
    );
    if (face.isOn) {
      return [
        look.box(
          place,
          fill: ink(onWhite ? _colors.onWhite1 : _colors.accent),
          radius: end,
        ),
        look.disc(
          thumb,
          _sizes.switchThumbOn,
          onWhite ? _colors.text1 : _colors.surface1,
        ),
      ];
    }
    final border = _sizes.switchBorder;
    return [
      OsdBox(
        look.rect(place.deflate(border / 2)),
        fill: ink(onWhite ? _colors.veilOnWhite : _colors.surface3),
        radius: BorderRadius.circular((end - border / 2) * look.scale),
        outline: ink(onWhite ? _colors.onWhite3 : _colors.outline),
        outlineWidth: look.px(border),
      ),
      look.disc(
        thumb,
        _sizes.switchThumbOff,
        ink(onWhite ? _colors.onWhite3 : _colors.text3),
      ),
    ];
  }

  // A value that goes up and down.

  static const _digits = [FontFeature.tabularFigures()];

  /// How wide the widest value of [row] is that there can be.
  double _widestOf(PanelStepper<Object> row, TextStyle style) => [
    row.value,
    ...row.widest,
  ].map((text) => look.widthOf(text, style)).reduce(math.max);

  /// Its name, then the way back, less, the value and more. The value has the
  /// room of the widest there can be, and as much as those of most rows, so that
  /// their buttons stand under each other. One that would leave the name too
  /// little, that of an encoding say, stands under it.
  PanelBlock _stepper(PanelStepper<Object> row) {
    const least = 72.0;
    final id = panelRowId(row.id);
    final disc = discRoom;
    final before = _row.padding.start;
    final valueStyle = _row.title.copyWith(
      fontWeight: FontWeight.w600,
      fontFeatures: _digits,
      color: _colors.text1,
    );
    final title = _row.title.copyWith(color: _colors.text1);
    final detail = _row.detail.copyWith(color: _colors.text2);
    final under = _row.detail.copyWith(
      color: _colors.text1,
      fontWeight: FontWeight.w600,
    );
    final line = row.line;
    final free = width - before - 3 * disc;
    final widest = _widestOf(row, valueStyle);
    final slot = math.min(
      free / 2,
      math.max(
        widest.ceilToDouble(),
        scaledWidth(look.metrics.textScaler, least, valueStyle),
      ),
    );
    final isUnder =
        widest > free / 2 ||
        !_isWhole(row.title, title, free - slot) ||
        (line != null && !_isWhole(line, detail, free - slot));
    final value = isUnder ? 0.0 : slot;
    final room = free - value;
    final most = _grown(2);
    final nameHigh =
        _linesOf(row.title, title, room, most: most) * _high(title);
    final titleHigh = nameHigh + (isUnder ? _row.underTitle + _high(under) : 0);
    final lineHigh = line == null
        ? 0.0
        : _row.underTitle +
              _linesOf(line, detail, room, most: most) * _high(detail);
    final height = math.max(disc, titleHigh + lineHigh + _row.padding.vertical);
    return PanelBlock(height, (at) {
      final top = (height - titleHigh - lineHigh) / 2;
      final more = width - disc;
      final less = more - value - disc;
      List<OsdPart> button(
        PanelStep step,
        IconData icon,
        double from, {
        required bool isOff,
      }) => iconButton(
        panelStepId(step, row.id),
        icon,
        _box(at, from, (height - disc) / 2, Size.square(disc)),
        isOff: isOff,
      );
      return pressable(
        look,
        id,
        face: look.rect(at & Size(width, height)),
        radius: _tokens.radii.card * look.scale,
        touch: touch,
        ring: OsdRing.inside,
        ink: _colors.text1,
        content: [
          _text(
            row.title,
            title,
            at,
            from: before,
            top: top,
            room: room,
            most: most,
          ),
          if (line != null)
            _text(
              line,
              detail,
              at,
              from: before,
              top: top + titleHigh + _row.underTitle,
              room: room,
              most: most,
            ),
          // A number has its sign first, also in a script that runs the other
          // way.
          if (isUnder)
            look.text(
              row.value,
              under,
              at: Offset(
                _x(at, before),
                at.dy + top + nameHigh + _row.underTitle,
              ),
              align: _start,
              width: room,
              direction: TextDirection.ltr,
            )
          else
            look.text(
              row.value,
              valueStyle,
              at: Offset(
                _x(at, more - value / 2),
                at.dy + (height - _high(valueStyle)) / 2,
              ),
              align: OsdAlign.center,
              direction: TextDirection.ltr,
            ),
        ],
      ).followedBy([
        // Over the row and not in it, so that they are what is hit.
        if (row.canReset)
          ...button(PanelStep.reset, NfIcons.reset, less - disc, isOff: false),
        ...button(PanelStep.less, NfIcons.dash, less, isOff: row.less == null),
        ...button(PanelStep.more, NfIcons.add, more, isOff: row.more == null),
      ]);
    });
  }

  /// Whether [text] fits in [room] on two lines, with no word of it broken.
  bool _isWhole(String text, TextStyle style, double room) =>
      _linesOf(text, style, room, most: 3) <= 2 &&
      text.split(' ').every((word) => look.widthOf(word, style) <= room);

  /// The kit's `NfStepperRow`: its chevrons are there with the focus.
  PanelBlock _tvStepper(PanelStepper<Object> row) {
    final id = panelRowId(row.id);
    final padding = _row.padding;
    final title = _row.title;
    final detail = _row.detail;
    final valueStyle = title.copyWith(
      fontWeight: FontWeight.w700,
      fontFeatures: _digits,
    );
    final chevron = _sizes.stepperChevron;
    final beside = chevron + _sizes.stepperGap;
    final value = math.min(
      math.max(_sizes.stepperSlot, _widestOf(row, valueStyle).ceilToDouble()),
      math.max(_sizes.stepperSlot, width / 2 - 2 * beside),
    );
    // A longer one goes on below, in the room that the longest there is takes.
    final valueHigh =
        [row.value, ...row.widest]
            .map((text) => _linesOf(text, valueStyle, value, most: 3))
            .reduce(math.max) *
        _high(valueStyle);
    final valueLines = _linesOf(row.value, valueStyle, value, most: 3);
    final end = value + 2 * beside;
    final room = width - padding.start - padding.end - _sizes.rowPartGap - end;
    const most = 9;
    final titleHigh =
        _linesOf(row.title, title, room, most: most) * _high(title);
    final line = row.line;
    final high =
        titleHigh +
        (line == null
            ? 0
            : _row.underTitle +
                  _linesOf(line, detail, room, most: most) * _high(detail));
    final height = math.max(
      _row.least,
      math.max(high, valueHigh) + padding.vertical,
    );
    return PanelBlock(height, (at) {
      final isWhite = _isWhite(id);
      final ink = isWhite ? _colors.onWhite1 : _colors.text1;
      final top = (height - high) / 2;
      final middle = at.dy + height / 2;
      final valueAt = width - padding.end - end / 2;
      OsdPart arrow(IconData icon, double from, {required bool isOff}) =>
          look.icon(
            icon,
            center: Offset(_x(at, from), middle),
            size: chevron,
            color: isOff
                ? ink.withValues(alpha: _tokens.states.disabledContent)
                : ink,
          );
      return pressable(
        look,
        id,
        face: look.rect(at & Size(width, height)),
        radius: _tokens.radii.card * look.scale,
        touch: touch,
        ring: OsdRing.none,
        ink: ink,
        fill: isWhite ? _white(id) : null,
        content: [
          _text(
            row.title,
            title.copyWith(color: ink),
            at,
            from: padding.start,
            top: top,
            room: room,
            most: most,
          ),
          if (line != null)
            _text(
              line,
              detail.copyWith(
                color: isWhite ? _colors.onWhite2 : _colors.text2,
              ),
              at,
              from: padding.start,
              top: top + titleHigh + _row.underTitle,
              room: room,
              most: most,
            ),
          look.text(
            row.value,
            valueStyle.copyWith(color: ink),
            at: Offset(
              _x(at, valueAt),
              middle - valueLines * _high(valueStyle) / 2,
            ),
            align: OsdAlign.center,
            width: value,
            maxLines: 3,
            direction: TextDirection.ltr,
          ),
          if (isWhite) ...[
            arrow(
              NfIcons.chevronBack,
              valueAt - end / 2 + chevron / 2,
              isOff: row.less == null,
            ),
            arrow(
              NfIcons.chevronForward,
              valueAt + end / 2 - chevron / 2,
              isOff: row.more == null,
            ),
          ],
        ],
      );
    });
  }

  /// The kit's `NfIconButton`, a glyph on a disc that shows with the mouse; on a
  /// TV and with [isTonal] always. One that is [isOff] is no part that can be hit,
  /// unless it has the focus.
  List<OsdPart> iconButton(
    String id,
    IconData icon,
    Rect place, {
    bool isOff = false,
    bool isTonal = false,
  }) {
    // One that gets to its end while it is held keeps the focus, and looks off.
    final isGone = isOff && touch.focused != id;
    final isWhite = !isGone && _isWhite(id);
    final ink = isWhite ? _colors.onWhite1 : _colors.text1;
    final states = _tokens.states;
    final glyph = look.icon(
      icon,
      center: place.center,
      size: _sizes.iconGlyphM,
      color: isOff ? ink.withValues(alpha: states.disabledContent) : ink,
    );
    final face = look.square(place.center, _sizes.buttonM);
    final rest = !isTonal && !_tv
        ? null
        : isOff
        ? _colors.text1.withValues(alpha: states.disabledContainer)
        : _colors.surface4;
    if (isGone) {
      return [
        if (rest != null)
          OsdBox(
            face,
            fill: rest,
            radius: BorderRadius.circular(face.width / 2),
          ),
        glyph,
      ];
    }
    icons[id] = place;
    return pressable(
      look,
      id,
      face: face,
      radius: face.width / 2,
      touch: touch,
      ring: _tv ? OsdRing.none : OsdRing.outside,
      ink: ink,
      fill: isWhite ? _white(id) : rest,
      content: [glyph],
    );
  }

  // The line to type into.

  double get fieldHeight {
    final body = _tokens.typography.body;
    return math.max(0, _sizes.field - body.fontSize! * body.height!) +
        _high(body);
  }

  /// What a field lies on: a grey box that has an outline with focus alone, or one
  /// that [isLined] and is as dark as the panel. With a TV's focus it is white.
  OsdBox fieldGround(
    String id,
    Rect place, {
    required bool isFocused,
    bool isLined = false,
  }) {
    final isWhite = _tv && isFocused;
    final (Color? outline, double wide) = isWhite
        ? (null, 0)
        : isFocused
        ? (_colors.text1, 2)
        : !isLined
        ? (null, 0)
        : touch.hovered == id
        ? (_colors.text1, 1)
        : (_colors.fieldOutline, _sizes.hairline);
    return OsdBox(
      look.rect(place),
      fill: isWhite
          ? _white(id)
          : isLined
          ? _colors.surface2
          : _tv
          ? _colors.surface3
          : _colors.surface4,
      outline: outline,
      outlineWidth: math.max(1, look.px(wide)),
      radius: BorderRadius.circular(_tokens.radii.card * look.scale),
    );
  }

  /// The kit's `NfTextField` in [place], filled, with the disc that empties it.
  List<OsdPart> field(PanelField field, Rect place, {required bool isFocused}) {
    const side = 14.0, gap = 10.0;
    final corner = place.topLeft;
    final isWhite = _tv && isFocused;
    final disc = _sizes.clearDisc;
    final slot = math.max(disc, _sizes.touchTarget);
    final slotEnd = math.max(0.0, side - (slot - disc) / 2);
    final canClear = field.text.isNotEmpty;
    // How far before the end the text stops.
    final end = canClear ? slotEnd + slot + gap : side;
    final glyph = place.width - slotEnd - slot / 2;
    final center = Offset(
      _x(corner, glyph, within: place.width),
      place.center.dy,
    );
    final veil = look.square(center, disc);
    return [
      fieldGround(panelFieldId, place, isFocused: isFocused),
      look.textField(
        _box(
          corner,
          0,
          0,
          Size(place.width - end + side, place.height),
          within: place.width,
        ),
        id: panelFieldId,
        text: field.text,
        caret: field.caret,
        focused: isFocused,
        style: _tokens.typography.body.copyWith(
          color: isWhite ? _colors.onWhite1 : _colors.text1,
        ),
        hint: field.hint,
        hintColor: isWhite ? _colors.onWhite3 : _colors.text2,
        padding: side,
      ),
      if (canClear) ...[
        ...pressable(
          look,
          panelClearId,
          face: veil,
          radius: veil.width / 2,
          target: Rect.fromCenter(
            center: center,
            width: slot,
            height: math.min(slot, place.height),
          ),
          touch: touch,
          ring: OsdRing.outside,
          ink: isWhite ? _colors.onWhite1 : _colors.text1,
          fill: isWhite ? _colors.veilOnWhite : _colors.veil,
          content: [
            look.icon(
              NfIcons.close,
              center: center,
              size: _sizes.iconGlyphS,
              color: isWhite ? _colors.onWhite1 : _colors.text1,
            ),
          ],
        ),
      ],
    ];
  }

  // What stands over the rows, or in their place.

  /// A caption, a note, or what is said where there is nothing.
  PanelBlock said(Object said) => switch (said) {
    final String text => _caption(text),
    PanelNote(:final text, :final icon) => _says(text, icon),
    PanelBlank(isReading: true) => PanelBlock(
      _sizes.spinnerM + 2 * _row.roundBlank,
      (at) {
        _spin(
          at + Offset(width / 2, _sizes.spinnerM / 2 + _row.roundBlank),
          _sizes.spinnerM,
          _sizes.spinnerStrokeM,
          _colors.accent,
          _colors.spinnerRing,
        );
        return const [];
      },
    ),
    PanelBlank(:final text, :final icon, :final failed) => _says(
      text!,
      icon,
      isBad: failed,
    ),
    PanelComing() => _coming(),
    _ => throw ArgumentError.value(said),
  };

  /// The kit's placeholders for some rows, each a title and a line under it.
  PanelBlock _coming() {
    final padding = _row.padding;
    double bar(TextStyle style) =>
        look.metrics.textScaler.scale(style.fontSize!) * 0.75;
    final title = bar(_tokens.typography.body);
    final line = bar(_tokens.typography.caption);
    return PanelBlock.column([
      for (final (titleWide, lineWide) in const [
        (.8, .35),
        (.65, .3),
        (.75, .35),
        (.55, .25),
        (.7, .3),
      ])
        PanelBlock(
          padding.vertical + title + _row.underNote + line + _row.gap,
          (at) => [
            for (final (wide, high, top) in [
              (titleWide, title, padding.top),
              (lineWide, line, padding.top + title + _row.underNote),
            ])
              look.box(
                _box(at, padding.start, top, Size(width * wide, high)),
                fill: _colors.surface2,
                radius: _tokens.radii.skeletonText,
              ),
          ],
        ),
    ]);
  }

  /// The heading of a group, in line with the names under it.
  PanelBlock _caption(String text) {
    final padding = _row.padding;
    final room = width - padding.horizontal;
    const most = 4;
    final lines = _linesOf(text, _row.caption, room, most: most);
    return PanelBlock(
      lines * _high(_row.caption) + _row.underCaption,
      (at) => [
        _text(
          text,
          _row.caption,
          at,
          from: padding.start,
          top: 0,
          room: room,
          most: most,
        ),
      ],
    );
  }

  /// The app's own `PanelWords`: what is said between the rows, in line with them.
  PanelBlock _says(String text, IconData? icon, {bool isBad = false}) {
    final padding = _row.padding;
    final style = _row.detail.copyWith(color: _colors.text2);
    final from =
        padding.start + (icon == null ? 0 : _row.mark + _row.afterMark);
    final room = width - from - padding.end;
    const most = 12;
    final words = _linesOf(text, style, room, most: most) * _high(style);
    final high = math.max(words, icon == null ? 0.0 : _row.mark);
    return PanelBlock(high + padding.vertical, (at) {
      return [
        if (icon != null)
          look.icon(
            icon,
            center: Offset(
              _x(at, padding.start + _row.mark / 2),
              at.dy + padding.top + _row.mark / 2,
            ),
            size: _row.mark,
            color: isBad ? _colors.dangerText : _colors.text2,
          ),
        _text(
          text,
          style,
          at,
          from: from,
          top: padding.top,
          room: room,
          most: most,
        ),
      ];
    });
  }

  /// What a list says that has no row: the kit's `NfEmptyState` for what isn't
  /// there or failed.
  PanelBlock alone(List<Object> said) => PanelBlock.column([
    for (final said in said)
      if (said case PanelBlank(:final text?, :final icon?, :final failed))
        _empty(text, icon, failed: failed)
      else
        this.said(said),
  ]);

  PanelBlock _empty(String text, IconData icon, {required bool failed}) {
    final style = _tokens.typography.titleM.copyWith(color: _colors.text1);
    final disc = _sizes.emptyDisc;
    final room = math.min(width, _sizes.emptyBodyMax);
    const most = 6;
    final words = _linesOf(text, style, room, most: most) * _high(style);
    return PanelBlock(disc + _sizes.emptyGapDisc + words, (at) {
      final middle = at.dx + width / 2;
      final center = Offset(middle, at.dy + disc / 2);
      return [
        look.disc(center, disc, _colors.surface3),
        look.icon(
          icon,
          center: center,
          size: _sizes.emptyIcon,
          color: failed ? _colors.dangerText : _colors.text1,
        ),
        look.text(
          text,
          style,
          at: Offset(middle, at.dy + disc + _sizes.emptyGapDisc),
          align: OsdAlign.center,
          width: room,
          maxLines: most,
        ),
      ];
    });
  }

  // The tabs, and the chips that a list is narrowed with.

  static FontWeight _weight({required bool isOn}) =>
      isOn ? FontWeight.w600 : FontWeight.w500;

  TextStyle _label({required bool isOn}) =>
      _tokens.typography.label.copyWith(fontWeight: _weight(isOn: isOn));

  late final TextStyle _tab = NfLinedTabs.styleOf(_tokens);

  double get tabHeight => math.max(
    NfLinedTabs.heightOn(_tokens.device),
    _high(_tab) + 2 * (NfLinedTabs.line + NfLinedTabs.underLine),
  );

  /// How large the words are in tabs of [labels] in a place [room] wide, and how far
  /// each lies from the ends of its tab: so that all of them stand there, or so that
  /// they are seen to scroll.
  TabSet tabsIn(List<String> labels, {required double room}) {
    final own = _tab.fontSize!;
    return NfLinedTabs.setIn(
      room,
      device: _tokens.device,
      size: own,
      least: NfLinedTabs.leastSize(own, look.metrics.textScaler),
      wordsAt: (size) => [for (final label in labels) _tabWord(label, size)],
    );
  }

  /// The room ahead of the first tab: what it gives up for a smaller [reach], so
  /// that its word keeps its place.
  double aheadOfTabs(double reach) =>
      NfLinedTabs.reachOn(_tokens.device) - reach;

  /// A tab keeps its width when it is chosen, though its letters are wider then.
  double _tabWord(String label, double size) => [
    for (final isOn in const [false, true])
      look.widthOf(
        label,
        _tab.copyWith(
          fontSize: size,
          fontWeight: _weight(isOn: isOn),
        ),
      ),
  ].reduce(math.max);

  double tabWidth(String label, TabSet set) =>
      2 * set.reach + _tabWord(label, set.size);

  /// A word, with a line under the chosen one. Under a TV's focus it is black on
  /// white, and has none.
  List<OsdPart> tab(
    String id,
    String label,
    Rect place, {
    required TabSet set,
    required bool isOn,
  }) {
    final (:size, :reach) = set;
    final isWhite = _isWhite(id);
    final ink = isWhite
        ? _colors.onWhite1
        : isOn
        ? _colors.text1
        : _colors.text2;
    final style = _tab.copyWith(
      color: ink,
      fontSize: size,
      fontWeight: _weight(isOn: isOn),
    );
    return pressable(
      look,
      id,
      face: look.rect(place),
      radius: place.height / 2 * look.scale,
      touch: touch,
      ring: _tv ? OsdRing.none : OsdRing.inside,
      ink: ink,
      fill: isWhite ? _white(id) : null,
      content: [
        look.text(
          label,
          style,
          at: Offset(place.center.dx, place.center.dy - _high(style) / 2),
          align: OsdAlign.center,
        ),
        if (isOn && !isWhite)
          look.box(
            Rect.fromLTWH(
              place.left + reach,
              place.bottom - NfLinedTabs.underLine - NfLinedTabs.line,
              place.width - 2 * reach,
              NfLinedTabs.line,
            ),
            fill: ink,
            radius: NfLinedTabs.line / 2,
          ),
      ],
    );
  }

  /// The panel's ground over the start or the end of the tabs in their [place], where
  /// [hidden] of them lies past it, clear of the one that is [chosen], so wide.
  List<OsdPart> tabsFade(
    Rect place, {
    required double hidden,
    required bool atStart,
    required double chosen,
    required double reach,
  }) {
    final (:wide, :cover) = NfLinedTabs.fadeIn(
      place.width,
      device: _tokens.device,
      hidden: hidden,
      chosen: math.max(0, chosen - 2 * reach),
      reach: reach,
    );
    if (wide == 0 || cover == 0) return const [];
    final atLeft = atStart != look.mirrored;
    final edge = _colors.sheet.withValues(alpha: cover);
    final clear = _colors.sheet.withValues(alpha: 0);
    return [
      OsdGradient(
        look.rect(
          Rect.fromLTWH(
            atLeft ? place.left : place.right - wide,
            place.top,
            wide,
            place.height,
          ),
        ),
        from: atLeft ? edge : clear,
        to: atLeft ? clear : edge,
        axis: Axis.horizontal,
      ),
    ];
  }

  double get chipHeight =>
      math.max(_sizes.chip, _high(_tokens.typography.label));
  double get chipGap => _tv ? _tokens.spacing.tvControlGap : _tokens.spacing.s8;

  double chipWidth(String label, {required bool isOn}) =>
      2 * _sizes.chipPadding +
      (isOn ? _sizes.check + _sizes.chipGap : 0) +
      look.widthOf(look.own(label), _label(isOn: isOn));

  /// The kit's `NfChip`. [isStretched]: in a column of chips of one width, its
  /// label is in the middle, and only a TV's has the check. [isFilled]: over the
  /// rows, where it lies on grey and has no outline.
  List<OsdPart> chip(
    String id,
    String label,
    Rect place, {
    required bool isOn,
    bool isStretched = false,
    bool isFilled = false,
  }) {
    final isWhite = _isWhite(id);
    final (Color? fill, Color? outline, Color ink, Color glyph) = isWhite
        ? (_white(id), null, _colors.onWhite1, _colors.onWhite1)
        : isFilled && !isOn
        ? (
            _tv ? _colors.surface3 : _colors.surface4,
            null,
            _colors.text1,
            _colors.text1,
          )
        : isFilled && _tv
        ? (_colors.surface4, null, _colors.text1, _colors.text1)
        : !isOn
        ? (null, _colors.outline, _colors.text1, _colors.text1)
        : _tv
        ? (
            _colors.surface4,
            _colors.text1.withValues(alpha: 0.32),
            _colors.text1,
            _colors.accent,
          )
        : (_colors.text1, null, _colors.onWhite1, _colors.onWhite1);
    final style = _label(isOn: isOn).copyWith(color: ink);
    final isTicked = isOn && (_tv || !isStretched);
    final check = isTicked ? _sizes.check + _sizes.chipGap : 0.0;
    final from = isStretched
        ? (place.width - check - look.widthOf(label, style)) / 2
        : _sizes.chipPadding;
    final corner = place.topLeft;
    return pressable(
      look,
      id,
      face: look.rect(place),
      radius: place.height / 2 * look.scale,
      touch: touch,
      ring: _tv ? OsdRing.none : OsdRing.outside,
      ink: ink,
      fill: fill,
      outline: outline,
      content: [
        if (isTicked)
          look.icon(
            NfIcons.check,
            center: Offset(
              _x(corner, from + _sizes.check / 2, within: place.width),
              place.center.dy,
            ),
            size: _sizes.check,
            color: glyph,
          ),
        // A season has the name its provider gave it.
        look.text(
          look.own(label),
          style,
          at: Offset(
            _x(corner, from + check, within: place.width),
            place.center.dy - _high(style) / 2,
          ),
          align: _start,
        ),
      ],
    );
  }
}
