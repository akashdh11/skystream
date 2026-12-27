import 'dart:math' as math;

import 'package:flutter/painting.dart';
import 'package:nightfall/nightfall.dart' show NfOverArt, NfType, tvPx;
import 'package:sky_player_mpv/osd.dart';

import '../../../../../common/playback/window_party.dart';
import '../../view_models/player_metrics.dart' show DeviceClass;
import '../../view_models/player_places.dart' show PlayerPlaces;
import '../osd_look.dart';
import 'party_faces.dart';

/// Where the messages have room over the film, as in the app's own window. There are
/// no discs here.
Rect partyMessagesRoom(OsdLook look, {required bool bars, Rect? chip}) =>
    look.metrics.partyRoom(
      direction: look.direction,
      bars: bars,
      discsUp: false,
      chip: chip,
    );

/// What people who watch together have over the film: the last messages, and at the
/// top whom the film waits for, say. They are read, and no part of them can be hit.
///
/// [isTaken]: the player says something at the top itself, under which the sign
/// goes.
OsdScene partyOverScene(
  OsdLook look,
  PartyGlimpse glimpse, {
  required bool bars,
  required bool titleUp,
  required bool isTaken,
  Rect? chip,
}) {
  final metrics = look.metrics;
  final parts = <OsdPart>[];
  if (glimpse.sign case final sign?) {
    final window = metrics.window;
    final pill = _Pill(
      look,
      sign,
      face: glimpse.signFace,
      room: window.width - 2 * metrics.side,
    );
    final top =
        metrics.pillTop(titleUp: titleUp) +
        (isTaken ? metrics.pillHeight + metrics.discGap : 0);
    parts.addAll(pill.draw(Offset((window.width - pill.width) / 2, top)));
  }

  final room = partyMessagesRoom(look, bars: bars, chip: chip);
  final most = metrics.device == DeviceClass.tv ? tvPx(640) : 320.0;
  var y = room.bottom;
  for (final (i, said) in glimpse.chats.reversed.indexed) {
    final pill = _Pill(
      look,
      said.name == null ? said.text : look.own(said.text),
      name: said.name,
      face: said.face,
      room: math.min(room.width, most),
    );
    y -= pill.height;
    // Without room for them all, the newest stay.
    if (i > 0 && y < room.top) break;
    parts.addAll(
      pill.draw(Offset(look.mirrored ? room.left : room.right - pill.width, y)),
    );
    y -= 8;
  }
  return OsdScene(parts);
}

/// A face and a few words on a dark ground.
final class _Pill {
  factory _Pill(
    OsdLook look,
    String text, {
    String? name,
    PartyLook? face,
    required double room,
  }) {
    final metrics = look.metrics;
    final style = NfType.forDevice(metrics.device).label
        .copyWith(color: metrics.colors.text1);
    final size = metrics.device == DeviceClass.tv ? tvPx(40) : 24.0;
    final before = _inset.dx + (face == null ? 0 : size + _gap);
    final free = math.max(0.0, room - before - _inset.dx);
    final ahead = name == null ? '' : '${look.own(name)}  ';
    final (:width, :lines) = look.fit(
      '$ahead$text',
      style,
      room: free,
      maxLines: _lines,
    );
    return _Pill._(
      look,
      (ahead, text),
      style,
      face,
      size,
      before,
      // A text of more than one line takes all the room there is.
      lines > 1 ? free : width,
      lines * look.lineHeight(style),
      free,
    );
  }

  const _Pill._(
    this._look,
    this._words,
    this._style,
    this._face,
    this._faceSize,
    this._before,
    this._wide,
    this._high,
    this._free,
  );

  static const _inset = Offset(12, 8);
  static const _gap = 8.0;
  static const _lines = 3;

  final OsdLook _look;

  /// Whose it is, quiet, and what it says.
  final (String, String) _words;
  final TextStyle _style;
  final PartyLook? _face;
  final double _faceSize;

  /// Where its text begins, how wide and how high that is, and how wide it may be.
  final double _before, _wide, _high, _free;

  double get width => _before + _wide + _inset.dx;
  double get height =>
      math.max(_high, _face == null ? 0 : _faceSize) + 2 * _inset.dy;

  List<OsdPart> draw(Offset corner) {
    final look = _look;
    final place = corner & Size(width, height);
    double x(double from) =>
        look.mirrored ? place.right - from : place.left + from;
    final (ahead, text) = _words;
    final isAlone = ahead.isEmpty;
    return [
      look.box(place, fill: NfOverArt.ground, radius: 16),
      if (_face case final face?)
        ...partyFace(
          look,
          face,
          center: Offset(x(_inset.dx + _faceSize / 2), place.center.dy),
          size: _faceSize,
        ),
      look.text(
        isAlone ? text : ahead,
        isAlone ? _style : _style.copyWith(color: NfOverArt.quiet),
        at: Offset(x(_before), place.center.dy - _high / 2),
        align: look.mirrored ? OsdAlign.right : OsdAlign.left,
        width: _free,
        maxLines: _lines,
        more: [if (!isAlone) (text, _style)],
        direction: look.direction,
      ),
    ];
  }
}
