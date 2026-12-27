import 'dart:math' as math;

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/painting.dart';
import 'package:flutter/widgets.dart' show IconData;
import 'package:nightfall/nightfall.dart'
    show NfColors, NfIcons, NfSizes, NfSpacing, NfTokens, NfType, tvPx;
import 'package:sky_player_mpv/osd.dart';

import '../../../../../common/playback/window_party.dart';
import '../../../../../l10n/generated/app_localizations.dart';
import '../../view_models/player_panel_metrics.dart';
import '../osd_look.dart';
import '../osd_parts.dart';
import '../panel/panel_face.dart' show SwitchFace;
import '../panel/panel_pen.dart' show PanelBlock, PanelPen, PanelSpinner;
import 'party_faces.dart';
import 'party_stop.dart';

/// Draws what the party's panel holds with the kit's sizes, as its widgets do in
/// the app's own window (`features/party/presentation`).
///
/// All of it is as wide as [width] and begins at the start side: a length "from"
/// is measured from there.
final class PartyPen {
  PartyPen(
    this.look,
    this.l10n, {
    required this.touch,
    required PanelMetrics metrics,
    required this.width,
  }) : side = metrics.side,
       buttonSide = metrics.buttonSide,
       _pen = PanelPen(look, l10n, touch: touch, width: width),
       _tokens = NfTokens.forDevice(look.metrics.device)
           .copyWith(colors: look.metrics.colors);

  final OsdLook look;
  final AppLocalizations l10n;
  final OsdTouch touch;
  final double width;

  /// How far the words and the head's buttons are from the panel's sides, as in the
  /// options panel.
  final double side, buttonSide;
  final PanelPen _pen;
  final NfTokens _tokens;

  /// What turns, and where its glyphs to press are, in dp.
  List<PanelSpinner> get spinners => _pen.spinners;
  Map<String, Rect> get icons => _pen.icons;

  NfColors get _colors => _tokens.colors;
  NfSizes get _sizes => _tokens.sizes;
  NfSpacing get _spacing => _tokens.spacing;
  NfType get _type => _tokens.typography;
  bool get _tv => look.metrics.device == DeviceClass.tv;

  TextStyle get _body => _type.body.copyWith(color: _colors.text1);
  TextStyle get _quiet => _type.label.copyWith(color: _colors.text2);

  /// Whether the part [id] is white: on a TV what has the focus, or the mouse.
  bool _isWhite(String id) =>
      _tv && (touch.focused == id || touch.hovered == id);

  Color _white(String id) => touch.pressed == id
      ? _colors.whitePressed
      : touch.hovered == id
      ? _colors.whiteHover
      : _colors.text1;

  OsdRing get _rowRing => _tv ? OsdRing.none : OsdRing.inside;

  double _x(Offset at, double from) =>
      look.mirrored ? at.dx + width - from : at.dx + from;

  Rect _box(Offset at, double from, double top, double wide, double high) =>
      Rect.fromLTWH(
        look.mirrored ? _x(at, from) - wide : _x(at, from),
        at.dy + top,
        wide,
        high,
      );

  /// A text that begins [from] the start side and has [room] from there.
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
    align: look.mirrored ? OsdAlign.right : OsdAlign.left,
    width: math.max(0, room),
    maxLines: most,
    direction: look.direction,
  );

  /// A text that is never cut: a message has 300 letters.
  static const _all = 99;

  double _highOf(String text, TextStyle style, double room) =>
      look.fit(text, style, room: math.max(0, room), maxLines: _all).lines *
      look.lineHeight(style);

  // The head.

  double get disc => _pen.discRoom;

  /// The title, with a way back before it and a × behind it. [code] is there to be
  /// read out, and is copied where the others are listed: no press gets to it. In
  /// large text the title needs the room.
  PanelBlock head(String title, {required bool hasBack, String? code}) {
    final style = _type.titleM.copyWith(color: _colors.text1);
    final edge = _spacing.s4;
    final line = look.lineHeight(style);
    // A TV's panel has its room above already.
    final above = _tv ? 0.0 : _spacing.s8;
    final within = math.max(disc, line);
    final from = hasBack ? buttonSide + disc + (_tv ? _spacing.s12 : 0) : side;
    final shown = _type.isLarge(look.metrics.textScaler) ? null : code;
    final letters = shown == null
        ? 0.0
        : look.widthOf(shown, _quiet, direction: TextDirection.ltr);
    final pill = Size(
      shown == null ? 0 : letters + 2 * _spacing.s12,
      look.lineHeight(_quiet) + 2 * edge,
    );
    final end = width - buttonSide - disc;
    List<OsdPart> button(PartyStop stop, IconData icon, Rect place) =>
        _pen.iconButton(stop.id, icon, place);
    return PanelBlock(above + within + edge, (at) {
      final top = above + (within - disc) / 2;
      final box = _box(
        at,
        end - pill.width,
        above + (within - pill.height) / 2,
        pill.width,
        pill.height,
      );
      return [
        if (hasBack)
          ...button(
            PartyStop.back,
            NfIcons.back,
            _box(at, buttonSide, top, disc, disc),
          ),
        _text(
          title,
          style,
          at,
          from: from,
          top: above + (within - line) / 2,
          room: end - pill.width - from,
        ),
        if (shown != null) ...[
          look.box(
            box,
            fill: _colors.surface4,
            radius: math.min(_spacing.s16, box.height / 2),
          ),
          look.text(
            shown,
            _quiet,
            at: box.topLeft + Offset(_spacing.s12, edge),
            direction: TextDirection.ltr,
          ),
        ],
        // Also in "Full screen mode": that looks like a TV, but a desktop has a
        // mouse.
        ...button(
          PartyStop.close,
          NfIcons.close,
          _box(at, end, top, disc, disc),
        ),
      ];
    });
  }

  // Words, and the way to begin.

  /// Why the last one is over.
  PanelBlock word(String text) => _words(text, _body);

  /// What a party is.
  PanelBlock about() =>
      _words(l10n.partyAbout, _type.body.copyWith(color: _colors.text2));

  PanelBlock _words(String text, TextStyle style) => PanelBlock(
    _highOf(text, style, width),
    (at) => [_text(text, style, at, from: 0, top: 0, room: width, most: _all)],
  );

  PanelBlock startButton() {
    final button = PillButton(
      look,
      id: PartyStop.start.id,
      label: l10n.partyStart,
      filled: !_tv,
      size: PillSize.l,
    );
    return PanelBlock(
      button.height,
      (at) => button.draw(at & Size(width, button.height), touch),
    );
  }

  /// The line for the viewer's name, with what it is for over it.
  PanelBlock nameField(OsdTextEditing typed, {required bool isFocused}) {
    const gap = 6.0;
    final line = look.lineHeight(_quiet);
    final high = _pen.fieldHeight;
    return PanelBlock(line + gap + high, (at) {
      return [
        _text(l10n.partyName, _quiet, at, from: 0, top: 0, room: width),
        ..._field(
          PartyStop.ownName,
          typed,
          _box(at, 0, line + gap, width, high),
          hint: l10n.partyGuest,
          isFocused: isFocused,
          isLined: true,
        ),
      ];
    });
  }

  /// The kit's `NfTextField` without a disc that empties it.
  List<OsdPart> _field(
    PartyStop stop,
    OsdTextEditing typed,
    Rect place, {
    required String hint,
    required bool isFocused,
    bool isLined = false,
  }) {
    const side = 14.0;
    final isWhite = _tv && isFocused;
    return [
      _pen.fieldGround(stop.id, place, isFocused: isFocused, isLined: isLined),
      look.textField(
        place,
        id: stop.id,
        text: typed.text,
        caret: typed.caret,
        focused: isFocused,
        style: _type.body.copyWith(
          color: isWhite ? _colors.onWhite1 : _colors.text1,
        ),
        hint: hint,
        hintColor: isWhite
            ? _colors.onWhite3
            : isLined
            ? _colors.text3
            : _colors.text2,
        padding: side,
      ),
    ];
  }

  // The code.

  PanelBlock caption(String text) {
    final padding = _sizes.rowCaptionPadding;
    final style = _type.label.copyWith(
      color: _colors.accent,
      height: _tv ? tvPx(28) / tvPx(22) : null,
    );
    final room = width - padding.start - padding.end;
    return PanelBlock(
      _highOf(text, style, room) + padding.vertical,
      (at) => [
        _text(
          text,
          style,
          at,
          from: padding.start,
          top: padding.top,
          room: room,
          most: _all,
        ),
      ],
    );
  }

  /// The code to copy, on one line and as large as there is room for it; or, until
  /// the room is there, what turns in its place.
  PanelBlock code(String? code) {
    final id = PartyStop.code.id;
    final gap = _sizes.codeGap, glyph = _sizes.codeIcon;
    final room = width - 2 * _sizes.codePadding - gap - glyph;
    TextStyle style(double size) => TextStyle(
      fontSize: size,
      height: 1.2,
      fontWeight: FontWeight.w700,
      letterSpacing: size / _sizes.codeText,
    );
    double wide(TextStyle style) => code == null
        ? 0
        : widthOf(
                look.text(code, style, at: Offset.zero, family: _codeFamily),
                look.measure,
              ) /
              look.scale;
    var its = style(_sizes.codeText);
    if (wide(its) case final whole when whole > room) {
      its = style(_sizes.codeText * math.max(0, room) / whole);
    }
    final line = code == null ? 0.0 : look.lineHeight(its);
    final high = math.max(_sizes.codeBox, line);
    return PanelBlock(high, (at) {
      final isWhite = _isWhite(id);
      final ink = isWhite ? _colors.onWhite1 : _colors.text1;
      final place = _box(at, 0, 0, width, high);
      final letters = wide(its);
      final from = (width - letters - gap - glyph) / 2;
      if (code == null) {
        spinners.add(
          PanelSpinner(
            look.square(place.center, _sizes.spinnerM),
            stroke: math.max(1, look.px(_sizes.spinnerStrokeM)),
            arc: isWhite ? _colors.onWhite1 : _colors.accent,
            ring: isWhite ? _colors.spinnerRingOnWhite : _colors.spinnerRing,
          ),
        );
      }
      return pressable(
        look,
        id,
        face: look.rect(place),
        radius: _tokens.radii.card * look.scale,
        touch: touch,
        ring: _tv ? OsdRing.none : OsdRing.outside,
        ink: ink,
        fill: isWhite ? _white(id) : _colors.surface4,
        content: [
          if (code != null) ...[
            look.text(
              code,
              its.copyWith(color: ink),
              // The letters go from left to right in every language.
              at: Offset(
                look.mirrored ? _x(at, from) - letters : _x(at, from),
                at.dy + (high - line) / 2,
              ),
              direction: TextDirection.ltr,
              family: _codeFamily,
            ),
            look.icon(
              NfIcons.copy,
              center: Offset(_x(at, width - from - glyph / 2), place.center.dy),
              size: glyph,
              color: ink,
            ),
          ],
        ],
      );
    });
  }

  /// Letters that are all as wide, of the system's: libass has to find the font by
  /// its own name.
  static String get _codeFamily => switch (defaultTargetPlatform) {
    TargetPlatform.windows => 'Consolas',
    TargetPlatform.macOS || TargetPlatform.iOS => 'Menlo',
    _ => 'monospace',
  };

  // Who is there.

  PanelBlock people(List<PartyOne> people) {
    final above = _spacing.s8, side = _spacing.s16, gap = _spacing.s12;
    final face = _tv ? tvPx(64) : 40.0;
    final from = side + face + gap;
    final room = width - from - side;
    final name = look.lineHeight(_body);
    final all = [
      for (final one in people)
        (one, math.max(face, name + _highOf(one.state, _quiet, room))),
    ];
    final high =
        2 * above + all.fold(0.0, (sum, it) => sum + it.$2 + 2 * above);
    return PanelBlock(high, (at) {
      var top = above;
      return [
        look.box(
          _box(at, 0, 0, width, high),
          fill: _colors.surface1,
          radius: _tokens.radii.group,
          outline: _colors.hairline,
        ),
        for (final (one, tall) in all)
          ...() {
            top += above;
            final words = name + _highOf(one.state, _quiet, room);
            final textTop = top + (tall - words) / 2;
            final middle = at.dy + top + tall / 2;
            top += tall + above;
            return [
              ...partyFace(
                look,
                one.face,
                center: Offset(_x(at, side + face / 2), middle),
                size: face,
                isHost: one.isHost,
              ),
              _text(one.name, _body, at, from: from, top: textTop, room: room),
              _text(
                one.state,
                _quiet,
                at,
                from: from,
                top: textTop + name,
                room: room,
                most: _all,
              ),
            ];
          }(),
      ];
    });
  }

  // What one may do.

  /// One card with whether everybody may pause, for the host, and the way out.
  List<(PartyStop?, PanelBlock)> rights({required bool? everyone}) {
    final rows = [
      if (everyone != null)
        _row(
          PartyStop.everyone,
          l10n.partyEveryone,
          NfIcons.pause,
          isOn: everyone,
        ),
      _row(PartyStop.leave, l10n.partyLeave, NfIcons.close, isDanger: true),
    ];
    final stops = [if (everyone != null) PartyStop.everyone, PartyStop.leave];
    if (_tv) return [for (final (i, row) in rows.indexed) (stops[i], row)];
    final line = _sizes.hairline;
    final rim = _rim;
    final high =
        rows.fold(0.0, (sum, row) => sum + row.height) +
        2 * rim +
        (rows.length - 1) * line;
    final divider = _sizes.rowDividerInset;
    final text = _textStart + divider;
    return [
      (
        null,
        PanelBlock(
          rim,
          (at) => [
            look.box(
              _box(at, 0, 0, width, high),
              fill: _colors.surface1,
              radius: _tokens.radii.group,
              outline: _colors.hairline,
            ),
          ],
        ),
      ),
      for (final (i, row) in rows.indexed) ...[
        if (i > 0)
          (
            null,
            PanelBlock(
              line,
              (at) => [
                look.box(
                  _box(
                    at,
                    rim + text,
                    0,
                    width - 2 * rim - text - divider,
                    line,
                  ),
                  fill: _colors.rowDivider,
                ),
              ],
            ),
          ),
        (stops[i], row),
      ],
      (null, PanelBlock.gap(rim)),
    ];
  }

  /// How far the rows lie inside the edge of their card.
  double get _rim => _tv ? 0 : _sizes.hairline + _sizes.groupPadding;
  double get _textStart =>
      _sizes.rowPadding.start + _sizes.rowTile + _sizes.rowPartGap;

  PanelBlock _row(
    PartyStop stop,
    String title,
    IconData icon, {
    bool? isOn,
    bool isDanger = false,
  }) {
    final id = stop.id;
    final padding = _sizes.rowPadding;
    final rim = _rim;
    final from = rim + _textStart;
    final track = _sizes.switchTrack;
    final end = isOn == null ? 0.0 : _sizes.rowPartGap + track.width;
    final room = width - from - rim - padding.end - end;
    final style = _type.body.copyWith(
      fontWeight: _tv ? FontWeight.w600 : FontWeight.w500,
      height: 1.3,
    );
    final text = _highOf(title, style, room);
    final high = math.max(
      _sizes.row,
      math.max(text, _sizes.rowTile) + padding.vertical,
    );
    return PanelBlock(high, (at) {
      final isWhite = _isWhite(id);
      final (ink, glyph, tile) = isWhite
          ? (
              isDanger ? _colors.dangerOnWhite : _colors.onWhite1,
              isDanger ? _colors.dangerOnWhite : _colors.onWhite1,
              _colors.tileOnWhite,
            )
          : isDanger
          ? (_colors.dangerText, _colors.dangerText, _colors.dangerTonal)
          : (_colors.text1, _colors.accent, _colors.accentTint);
      final middle = at.dy + high / 2;
      final tileAt = Offset(
        _x(at, rim + padding.start + _sizes.rowTile / 2),
        middle,
      );
      return pressable(
        look,
        id,
        face: look.rect(_box(at, rim, 0, width - 2 * rim, high)),
        radius:
            (_tv ? _tokens.radii.tvRowTile : _tokens.radii.card) * look.scale,
        touch: touch,
        ring: _rowRing,
        ink: ink,
        fill: isWhite
            ? _white(id)
            : _tv
            ? _colors.surface1
            : null,
        content: [
          OsdBox(
            look.square(tileAt, _sizes.rowTile),
            fill: tile,
            radius: BorderRadius.circular(_sizes.rowTileRadius * look.scale),
          ),
          look.icon(
            icon,
            center: tileAt,
            size: _sizes.rowTileIcon,
            color: glyph,
          ),
          _text(
            title,
            style.copyWith(color: ink),
            at,
            from: from,
            top: (high - text) / 2,
            room: room,
            most: _all,
          ),
          if (isOn != null)
            ..._pen.switchAt(
              _box(
                at,
                width - rim - padding.end - track.width,
                (high - track.height) / 2,
                track.width,
                track.height,
              ),
              SwitchFace(title, isOn: isOn),
              onWhite: isWhite,
            ),
        ],
      );
    });
  }

  // What was written.

  /// As many as a narrow panel has room for.
  static const _mostFaces = 6;

  double get _smallFace => _tv ? tvPx(48) : 28;

  /// The faces of who is here, which open the list of them.
  PanelBlock faces(List<PartyOne> people) {
    final id = PartyStop.faces.id;
    final size = _smallFace, gap = _spacing.s4, own = _spacing.s8;
    // It has room of its own round the faces, which are in line with the words.
    final inset = side - own;
    final more = people.length - _mostFaces;
    final label = _type.label.copyWith(color: _colors.text1);
    final said = '+$more';
    final shown = people.take(_mostFaces).toList();
    final numbers = more > 0 ? look.widthOf(said, label) + gap : 0.0;
    final wide = 2 * own + (shown.length + 1) * (size + gap) - gap + numbers;
    final line = look.lineHeight(label);
    final high = [_sizes.buttonM, size, if (more > 0) line].reduce(math.max);
    return PanelBlock(high, (at) {
      final place = _box(at, inset, 0, wide, high);
      final first = inset + own;
      final add = first + shown.length * (size + gap) + numbers + size / 2;
      final center = Offset(_x(at, add), place.center.dy);
      icons[id] = place;
      return pressable(
        look,
        id,
        face: look.rect(place),
        radius: look.px(high) / 2,
        touch: touch,
        ink: _colors.text1,
        content: [
          for (final (i, one) in shown.indexed)
            ...partyFace(
              look,
              one.face,
              center: Offset(
                _x(at, first + i * (size + gap) + size / 2),
                place.center.dy,
              ),
              size: size,
              isHost: one.isHost,
            ),
          if (more > 0)
            look.text(
              said,
              label,
              at: Offset(
                _x(at, first + shown.length * (size + gap)),
                place.center.dy - line / 2,
              ),
              align: look.mirrored ? OsdAlign.right : OsdAlign.left,
              direction: look.direction,
            ),
          look.disc(center, size, _colors.surface4),
          look.icon(
            NfIcons.add,
            center: center,
            size: size * .6,
            color: _colors.text1,
          ),
        ],
      );
    });
  }

  /// One message: another's at the start with their face beside it and their name
  /// over it, the viewer's own at the end; and who paused, in the middle.
  /// [before] is the one over it.
  PanelBlock message(PartySaid said, {PartySaid? before}) {
    final name = said.name;
    if (name == null) return _between(said.text);
    final goesOn =
        before != null &&
        before.name == name &&
        before.face == said.face &&
        before.isMine == said.isMine;
    final above = goesOn ? _spacing.s4 : _spacing.s12;
    final face = said.isMine ? 0.0 : _smallFace + _spacing.s8;
    // What the other side keeps free.
    final aside = said.isMine ? _spacing.s48 : _spacing.s24;
    final room = width - face - aside;
    final hasName = !said.isMine && !goesOn;
    final owner = look.own(name);
    final nameHigh = hasName ? _highOf(owner, _quiet, room) + _spacing.s4 : 0.0;
    final (across, down) = (_spacing.s12, _spacing.s8);
    final text = look.own(said.text);
    final style = _type.body.copyWith(
      color: said.isMine ? _colors.onWhite1 : _colors.text1,
    );
    final free = math.max(0.0, room - 2 * across);
    final (width: textWide, :lines) = look.fit(
      text,
      style,
      room: free,
      maxLines: _all,
    );
    // A text of more than one line takes all the room there is.
    final wide = (lines > 1 ? free : textWide) + 2 * across;
    final tall = lines * look.lineHeight(style) + 2 * down;
    final under = above + nameHigh;
    final high = under + (hasName ? math.max(_smallFace, tall) : tall);
    return PanelBlock(high, (at) {
      final from = said.isMine ? width - wide : face;
      return [
        if (hasName) ...[
          ...partyFace(
            look,
            said.face,
            center: Offset(
              _x(at, _smallFace / 2),
              at.dy + under + _smallFace / 2,
            ),
            size: _smallFace,
          ),
          _text(
            owner,
            _quiet,
            at,
            from: face,
            top: above,
            room: room,
            most: _all,
          ),
        ],
        look.box(
          _box(at, from, under, wide, tall),
          fill: said.isMine ? _colors.text1 : _colors.surface4,
          radius: _spacing.s16,
        ),
        _text(
          text,
          style,
          at,
          from: from + across,
          top: under + down,
          room: free,
          most: _all,
        ),
      ];
    });
  }

  /// A line that nobody wrote.
  PanelBlock _between(String text) => PanelBlock(
    _spacing.s12 + _highOf(text, _quiet, width),
    (at) => [_middle(text, _quiet, at + Offset(0, _spacing.s12))],
  );

  OsdText _middle(String text, TextStyle style, Offset at) => look.text(
    text,
    style,
    at: at + Offset(width / 2, 0),
    align: OsdAlign.center,
    width: width,
    maxLines: _all,
    direction: look.direction,
  );

  /// What stands in the place of messages.
  PanelBlock noMessages() {
    final style = _type.body.copyWith(color: _colors.text2);
    return PanelBlock(
      _highOf(l10n.partyNoMessages, style, width),
      (at) => [_middle(l10n.partyNoMessages, style, at)],
    );
  }

  /// That the connection is looked for.
  PanelBlock again() => _words(l10n.partyAgain, _quiet);

  /// The line to write in, and what sends it.
  PanelBlock writing(OsdTextEditing typed, {required bool isFocused}) {
    final field = _pen.fieldHeight;
    final high = math.max(field, disc);
    final wide = width - _spacing.s8 - disc;
    return PanelBlock(high, (at) {
      return [
        ..._field(
          PartyStop.message,
          typed,
          _box(at, 0, (high - field) / 2, wide, field),
          hint: l10n.partyMessage,
          isFocused: isFocused,
        ),
        ..._send(_box(at, wide + _spacing.s8, (high - disc) / 2, disc, disc)),
      ];
    });
  }

  /// White at rest too, as what is meant to be pressed.
  List<OsdPart> _send(Rect place) {
    final id = PartyStop.send.id;
    if (_tv) return _pen.iconButton(id, NfIcons.send, place);
    icons[id] = place;
    final face = look.square(place.center, _sizes.buttonM);
    return pressable(
      look,
      id,
      face: face,
      radius: face.width / 2,
      touch: touch,
      ink: _colors.onWhite1,
      fill: _colors.text1,
      content: [
        look.icon(
          NfIcons.send,
          center: place.center,
          size: _sizes.iconGlyphM,
          color: _colors.onWhite1,
        ),
      ],
    );
  }
}
