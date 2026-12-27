import 'dart:math' as math;
import 'dart:ui' show Rect, TextDirection;

import 'package:flutter/foundation.dart' show immutable, listEquals, mapEquals;

import 'player_bar.dart';
import 'player_metrics.dart';
import 'player_stops.dart';

/// A button that is wider than the others, with its name beside its glyph: the
/// one with the focus on a TV. [words] is the room its name takes in letters.
typedef NamedButton = ({PlayerStop id, double words});

/// Where the buttons, the clock and the offer of another place stand in the
/// window, and what the buttons stand on, in its own dp. Flutter lays the bar out
/// by it, and mpv's window draws and hits by it.
@immutable
final class BarPlaces {
  /// The places of [bar] in [metrics]' rows, with a clock [clockWidth] dp wide:
  /// the same as `fitBar` was asked with.
  ///
  /// [offer] is how wide the pill is that offers another place
  /// ([PlayerMetrics.offer]), while there is one. It stands in the row after the
  /// clock, whose pill is [clockNow] wide with what it says now, and moves no
  /// button. Where the row has no room for it, it stands right above the seek bar
  /// where that begins, as far over its line as what is asked at the other end
  /// ([PlayerMetrics.askGap]). Where it would meet that [chip] it goes over it, and
  /// where it would lie on a disc there it isn't there at all.
  ///
  /// [named] is the button with the focus on a TV. The others of its pill move
  /// along.
  ///
  /// In a right-to-left [direction] the bar is mirrored, but for the buttons
  /// that follow the film: Previous stays to the left of Next.
  factory BarPlaces(
    FittedBar bar, {
    required PlayerMetrics metrics,
    required double clockWidth,
    double? clockNow,
    double? offer,
    Rect? chip,
    NamedButton? named,
    TextDirection direction = TextDirection.ltr,
  }) {
    final rows = metrics.rows;
    final box = metrics.button;
    final mirrored = direction == TextDirection.rtl;
    final buttons = <PlayerStop, Rect>{};

    // [from] is counted from where the line starts, on the right when mirrored.
    Rect place(Rect row, double from, double width) => Rect.fromLTWH(
      mirrored ? row.right - from - width : row.left + from,
      row.top,
      width,
      row.height,
    );

    // The pill or the disc under a group of buttons.
    final high = metrics.pillOnBar;
    final grounds = <Rect>[];
    void ground(Rect row, double from, double width) {
      final whole = place(row, from, width);
      grounds.add(
        Rect.fromCenter(center: whole.center, width: width, height: high),
      );
    }

    // How much wider than its box the button with the focus is.
    double wider(List<BarButton> group) => switch (named) {
      (:final id, :final words) when group.any((button) => button.id == id) =>
        math.min(bar.nameRoom, metrics.named(words) - box),
      _ => 0,
    };
    // Puts [group] in [row] from [from] on, [apart] from each other.
    void stand(
      List<BarButton> group,
      Rect row,
      double from, {
      double apart = 0,
      bool swapped = false,
    }) {
      // As a group it may be mirrored while inside it it isn't.
      var at = from;
      for (final button in swapped ? group.reversed : group) {
        final width = box + (button.id == named?.id ? wider(group) : 0);
        buttons[button.id] = place(row, at, width);
        at += width + apart;
      }
    }

    final first = rows.first;
    var before = 0.0;
    if (bar.start.isNotEmpty) {
      final count = bar.start.length;
      final over = metrics.groundOver(count);
      stand(bar.start, first, over, swapped: mirrored);
      final width = count * box + 2 * over + wider(bar.start);
      ground(first, 0, width);
      before = width + metrics.groupGap;
    }
    final clock = place(first, before, clockWidth);

    // How much of the first row what stands at its end takes.
    var taken = 0.0;
    if (bar.end.isNotEmpty) {
      final last = rows.last;
      final count = bar.end.length;
      final boxes = count * box + wider(bar.end);
      // On a row of their own they stand from one side to the other.
      final alone = bar.twoRows && count > 1;
      final least = metrics.groundOver(1), most = metrics.groundOver(count);
      final over = alone
          ? math.max(least, math.min(most, (last.width - boxes) / 2))
          : most;
      final spread = alone
          ? math.max(0.0, last.width - boxes - 2 * over) / (count - 1)
          : 0.0;
      final width = boxes + 2 * over + spread * (count - 1);
      final start = bar.twoRows ? 0.0 : last.width - width;
      stand(bar.end, last, start + over, apart: spread);
      ground(last, start, width);
      if (!bar.twoRows) taken = width + metrics.groupGap;
    }

    // The offer. Whether the row has room for it doesn't change with the focus.
    Rect? offered;
    var inRow = false;
    if (offer != null) {
      final from = before + (clockNow ?? clockWidth) + metrics.groupGap;
      final spare = bar.nameRoom - wider(bar.start) - wider(bar.end);
      inRow = from + offer + taken + spare <= first.width;
      offered = inRow
          ? place(first, from, offer)
          : _aboveSeekBar(offer, metrics, chip: chip, mirrored: mirrored);
    }
    return BarPlaces._(
      buttons,
      clock,
      grounds,
      offered,
      offersInRow: inRow && offered != null,
    );
  }

  const BarPlaces._(
    this.buttons,
    this.clock,
    this.grounds,
    this.offer, {
    required this.offersInRow,
  });

  static Rect? _aboveSeekBar(
    double width,
    PlayerMetrics metrics, {
    required Rect? chip,
    required bool mirrored,
  }) {
    final PlayerMetrics(:side, :window, :button) = metrics;
    Rect over(double bottom) {
      final wide = math.min(width, window.width - 2 * side);
      return Rect.fromLTWH(
        mirrored ? window.width - side - wide : side,
        bottom - button,
        wide,
        button,
      );
    }

    bool fits(Rect at) =>
        at.top >= metrics.titleBand.bottom && metrics.clearsDiscs(at);
    // What is drawn of it is lower than its box, and stands in the middle of that.
    final below = (button - metrics.clockPill(live: false)) / 2;
    final low = [
      over(window.height - metrics.askBottom(bars: true) + below),
      over(window.height - metrics.askLowest),
    ].where(fits).firstOrNull;
    if (low == null || chip == null) return low;
    if (!chip.inflate(metrics.discGap).overlaps(low)) return low;
    final high = over(chip.top - metrics.discGap);
    return fits(high) ? high : null;
  }

  /// The box of each button, where a press is its own.
  final Map<PlayerStop, Rect> buttons;

  /// The room of the clock's pill at its widest, as high as a button.
  final Rect clock;

  /// What the buttons stand on, with round ends: a disc under one alone, and a
  /// pill under several together.
  final List<Rect> grounds;

  /// The box of the offer of another place, as high as a button's. Null while
  /// there is none, or no room for it.
  final Rect? offer;

  /// Whether the [offer] stands in the row, after the clock, and not above the
  /// seek bar.
  final bool offersInRow;

  @override
  bool operator ==(Object other) =>
      other is BarPlaces &&
      mapEquals(other.buttons, buttons) &&
      other.clock == clock &&
      listEquals(other.grounds, grounds) &&
      other.offer == offer &&
      other.offersInRow == offersInRow;

  @override
  int get hashCode => Object.hash(
    Object.hashAllUnordered([
      for (final MapEntry(:key, :value) in buttons.entries) (key, value),
    ]),
    clock,
    Object.hashAll(grounds),
    offer,
    offersInRow,
  );
}
