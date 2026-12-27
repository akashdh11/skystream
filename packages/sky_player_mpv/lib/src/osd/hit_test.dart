import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'place.dart';
import 'scene.dart';
import 'text_editing.dart';
import 'text_measurer.dart';

/// A part of a scene, where it is.
@immutable
final class OsdHit {
  const OsdHit(this.part, this.offset);

  final OsdPart part;

  /// How far the groups around [part] move it.
  final Offset offset;

  /// The part of the film at [x] when this is a seek bar, from 0 to 1. What is
  /// beside the bar is at its end.
  double? fractionAt(double x) => switch (part) {
    OsdSeekBar(:final rect) when rect.width > 0 => seekPart(
      rect.shift(offset),
      x,
    ),
    _ => null,
  };

  /// The text of a text field with its caret where a click at [x] puts it. Null
  /// for any other part. The text is [typed] when the viewer has typed on since
  /// the scene was built.
  OsdTextEditing? caretAt(
    double x,
    OsdTextMeasurer measure, [
    OsdTextEditing? typed,
  ]) {
    final field = part;
    if (field is! OsdTextField) return null;
    final text = typed ?? OsdTextEditing.of(field);
    final start = textIn(field, text, measure).start + offset.dx;
    return text.nearest(x - start, caretsIn(field, text, measure));
  }
}

/// The topmost part of [scene] at [at] that has an id.
///
/// The pointer hits a rectangle also where its corners are round, and a group
/// with an id wherever one of its parts is. The lines of a text are hit as wide
/// as they are, and a seek bar in its rectangle and on its thumb.
OsdHit? hitTest(OsdScene scene, Offset at, OsdTextMeasurer measure) =>
    _Pointer(at, measure).topmost(scene.children, const OsdPlace());

/// The topmost part of [scene] that [test] is true of, also where it doesn't
/// show.
OsdHit? findPart(OsdScene scene, bool Function(OsdPart part) test) {
  OsdHit? find(List<OsdPart> parts, Offset offset) {
    for (final part in parts.reversed) {
      if (part is OsdGroup) {
        final found = find(part.children, offset + part.offset);
        if (found != null) return found;
      }
      if (test(part)) return OsdHit(part, offset);
    }
    return null;
  }

  return find(scene.children, Offset.zero);
}

/// The topmost text field of [scene] that has the focus and an id, and of which
/// something shows on [screen].
OsdTextField? fieldInUse(OsdScene scene, Rect screen) {
  OsdTextField? find(List<OsdPart> parts, OsdPlace place) {
    for (final part in parts.reversed) {
      if (part is OsdGroup) {
        final inside = place.inside(part);
        final found = inside == null ? null : find(part.children, inside);
        if (found != null) return found;
      }
      if (part case OsdTextField(focused: true, id: _?, :final rect)
          when place.shows(rect.shift(place.offset))) {
        return part;
      }
    }
    return null;
  }

  return find(scene.children, OsdPlace(Offset.zero, 1, screen));
}

class _Pointer {
  const _Pointer(this.at, this.measure);

  final Offset at;
  final OsdTextMeasurer measure;

  OsdHit? topmost(List<OsdPart> parts, OsdPlace place) {
    for (final part in parts.reversed) {
      if (part is OsdGroup) {
        final inside = _inside(part, place);
        if (inside == null) continue;
        final hit = topmost(part.children, inside);
        if (hit != null) return hit;
      }
      if (part.id != null && _isOn(part, place)) {
        return OsdHit(part, place.offset);
      }
    }
    return null;
  }

  /// The place of what [group] holds. Null when the pointer reaches none of it.
  OsdPlace? _inside(OsdGroup group, OsdPlace place) {
    final inside = place.inside(group);
    final clip = inside?.clip;
    return clip == null || clip.contains(at) ? inside : null;
  }

  bool _isOn(OsdPart part, OsdPlace place) {
    bool isIn(Rect rect) => rect.shift(place.offset).contains(at);
    switch (part) {
      case OsdGroup():
        final inside = _inside(part, place);
        return inside != null &&
            part.children.any((child) => _isOn(child, inside));
      case OsdBox(:final rect) ||
          OsdGradient(:final rect) ||
          OsdTextField(:final rect):
        return isIn(rect);
      case OsdText():
        return _isOnText(part, at - place.offset);
      case OsdIcon():
        return isIn(iconSquare(part));
      case OsdArc():
        return isIn(arcSquare(part));
      case OsdLines():
        return isIn(linesBox(part));
      case OsdSeekBar(:final rect, :final thumb):
        return isIn(rect) ||
            thumb != null && _isOn(thumb, place.on(part, part.played));
    }
  }

  /// Whether [at] is on a line of [text]. Only what is as high as the pointer
  /// gets measured.
  bool _isOnText(OsdText text, Offset at) {
    final line = (at.dy - text.at.dy) / lineHeightOf(text);
    if (!(line >= 0 && line < text.maxLines)) return false;
    final lines = linesOf(text, measure);
    if (line >= lines.length) return false;
    final width = math.min(
      lineWidth(text, lines[line.floor()], measure),
      text.width ?? double.infinity,
    );
    final x = at.dx - leftEnd(text.align, text.at.dx, width);
    return x >= 0 && x < width;
  }
}
