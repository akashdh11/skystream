import 'dart:math' as math;
import 'dart:ui' show Rect, Size, TextDirection;

import 'package:nightfall/nightfall.dart' show tvPx;

import '../../../../common/widgets/scaled_line_height.dart';
import '../../domain/subtitle_style.dart'
    show LinesRoom, SubtitleRoom, SubtitlesOn;
import 'player_metrics.dart';

/// Where that stands which comes over the picture for a while, once it is known
/// how large it is: clear of the discs one touches, as long as those are up.
extension PlayerPlaces on PlayerMetrics {
  /// How the lines of the film stand in this window, those of the app or, on
  /// Android, the engine's: mpv's window has controls of its own, and on Apple's
  /// devices the app draws them all.
  SubtitleRoom? roomOf(SubtitlesOn? on) => switch (on) {
    null => null,
    (:final settings, byEngine: false) => SubtitleRoom.app(settings, window),
    (:final settings, byEngine: true) => SubtitleRoom.android(
      settings,
      window,
      textScaler,
    ),
  };

  /// The card of a torrent, or null while it gives way to a disc. It takes no
  /// touch, but nobody would see the disc.
  ///
  /// While the player says what the film waits for ([noticeUp]), it stands below
  /// that where they would meet: on an upright phone. Whether the title is up or
  /// not, so that it doesn't jump as that goes. Where a disc leaves it no room
  /// there it stays: its figures are what somebody looks at just then.
  Rect? statsPlace(
    Size card, {
    required TextDirection direction,
    required bool discsUp,
    bool noticeUp = false,
  }) {
    Rect at(double top) =>
        _at(card, top: top, left: direction != TextDirection.ltr);
    final place = at(statsTop);
    // Where the discs send it away, it is never up with the title.
    if (!clearsDiscs(place)) return discsUp ? null : place;
    // As wide as what is said there is in any of our languages.
    final beside = window.width - side - card.width;
    final notice = scaledWidth(textScaler, 240, said);
    if (!noticeUp || beside > (window.width + notice) / 2) return place;
    final lower = at(pillTop(titleUp: true) + pillHeight + 8);
    final fits = clearsDiscs(lower) && lower.bottom <= seekTarget.top - 12;
    return fits ? lower : place;
  }

  /// The chip that skips, as large as [chip]: over the seek bar while that is up
  /// ([bars]), where a line ends.
  ///
  /// It has that one place. In a low window, where it would lie on a disc there,
  /// or beside one so that a tap would miss it, it is lower ([askLowest]). While
  /// [subtitles] are on, it keeps clear of them ([_low]).
  Rect chipPlace(
    Size chip, {
    required TextDirection direction,
    required bool bars,
    required bool discsUp,
    SubtitleRoom? subtitles,
  }) {
    final left = direction != TextDirection.ltr;
    final low = _low(
      chip,
      left: left,
      bars: bars,
      discsUp: discsUp,
      over: subtitles,
    );
    return !bars || !discsUp || clearsDiscs(low)
        ? low
        : _at(chip, bottom: window.height - askLowest, left: left);
  }

  /// How far below the chip or the card that stands at [at] a press is still not
  /// the seek bar's: half of the way to its line. Whoever just misses a button
  /// there mustn't land at the end of the film.
  double missBelow(Rect at) =>
      ((seekTrack.center.dy - at.bottom) / 2).clamp(0, askGap / 2);

  /// The room for what people who watch together say over the film. It stands
  /// low where a line ends, the newest at the bottom: above the bars while they
  /// are up ([bars]), and above what is asked in that corner ([chip]), the chip
  /// that skips or the card of the next episode, or below a chip that has gone up
  /// out of the way of the discs.
  ///
  /// On the discs one touches nothing would be read, and nobody would see them.
  /// It is below those, or beside them where that leaves less than a line.
  Rect partyRoom({
    required TextDirection direction,
    required bool bars,
    required bool discsUp,
    Rect? chip,
  }) {
    final wide = math.min(
      device == DeviceClass.tv ? tvPx(760) : 360.0,
      window.width - 2 * side,
    );
    var top = titleBand.bottom + discGap;
    var bottom = window.height - askBottom(bars: bars);
    if (chip != null && chip.bottom > window.height / 2) {
      bottom = math.min(bottom, chip.top - discGap);
    } else if (chip != null) {
      top = math.max(top, chip.bottom + discGap);
    }
    Rect from(double top, {double? width}) => _at(
      Size(math.min(width ?? wide, wide), math.max(0, bottom - top)),
      top: top,
      left: direction != TextDirection.ltr,
    );
    final all = from(top);
    if (!discsUp || clearsDiscs(all)) return all;
    final under = from(playDisc.bottom + discGap);
    return under.height >= pillHeight
        ? under
        : from(top, width: window.width - side - forwardDisc.right - discGap);
  }

  /// How the lines of the film keep clear of the card of the next episode, which
  /// stands in its corner at [card]: how much of the lower edge they take for
  /// covered, given that the bars take [bars] of it, and how much of the side
  /// where the card is.
  ///
  /// They stay where they are as long as a full one has room beside it. Else they
  /// go above it. While the discs are up they can't on a phone held sideways: the
  /// room [between] those and the seek bar is all they have ([linesRoom]), and
  /// there they stand beside it. On one held upright the card is as wide as the
  /// window, so they stay above it, in what is left up to the discs.
  ///
  /// Whoever draws them hands all of it on to [SubtitleRoom.place]: a line is
  /// broken once more beside the card, and it is those rows that need the room.
  ({double bars, double left, double right, LinesRoom? between}) linesBeside(
    Rect card, {
    required SubtitleRoom lines,
    required double bars,
    required bool discsUp,
  }) {
    const gap = 8.0;
    final between = discsUp ? linesRoom : null;
    bool meets(double bars) {
      final (:bottom, :cue, size: _) = lines.place(
        bars: bars,
        between: between,
      );
      return Rect.fromLTWH(
        (window.width - cue.width) / 2,
        window.height - bottom - cue.height,
        cue.width,
        cue.height,
      ).inflate(gap).overlaps(card);
    }

    if (!meets(bars)) return (bars: bars, left: 0, right: 0, between: between);
    final over = window.height - card.top + gap;
    final above = lines.barsFor(over);
    if (above > bars && !meets(above)) {
      return (bars: above, left: 0, right: 0, between: between);
    }
    final (left, right) = card.center.dx > window.width / 2
        ? (0.0, window.width - card.left)
        : (card.right, 0.0);
    // In less than half of the window a line would be a column of single words.
    return between == null || window.width - left - right >= window.width / 2
        ? (bars: bars, left: left, right: right, between: between)
        : (
            bars: math.max(bars, above),
            left: 0,
            right: 0,
            between: (low: over, high: math.max(over, between.high)),
          );
  }

  /// Where something as large as [size] stands low, at one side: as low as
  /// [askBottom] where a full line of the subtitles leaves it room beside it or
  /// below, else [over] two of them, as far as the discs and the title allow.
  /// Where it can't keep clear of them it is where it covers less.
  ///
  /// It is not the lines that give way: somebody reads them, and they would jump
  /// as the chip comes and goes. And it is the window that decides, not the line
  /// that is there just now, so the chip stands still, too.
  Rect _low(
    Size size, {
    required bool left,
    required bool bars,
    required bool discsUp,
    required SubtitleRoom? over,
  }) {
    const gap = 8;
    final place = _at(
      size,
      bottom: window.height - askBottom(bars: bars),
      left: left,
    );
    if (over == null) return place;
    final lines = over.place(
      bars: bars ? window.height - seekTarget.top : 0,
      between: discsUp ? linesRoom : null,
    );
    final beside = (window.width - lines.cue.width) / 2 - side;
    if (beside >= size.width + gap) return place;

    final end = window.height - lines.bottom;
    final start = end - lines.cue.height;
    double covered(Rect place) =>
        math.max(0, math.min(place.bottom, end) - math.max(place.top, start));

    var raised = _at(
      size,
      top: math.max(start - gap - size.height, titleBand.bottom + 8),
      left: left,
    );
    if (discsUp && !clearsDiscs(raised)) {
      raised = _at(size, top: playDisc.bottom + discGap, left: left);
    }
    return raised.top < place.top && covered(raised) < covered(place)
        ? raised
        : place;
  }

  Rect _at(Size size, {required bool left, double? top, double? bottom}) =>
      Rect.fromLTWH(
        left ? side : window.width - side - size.width,
        top ?? bottom! - size.height,
        size.width,
        size.height,
      );
}
