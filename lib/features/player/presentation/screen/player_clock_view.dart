import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart' show NfInteractionKind, NfInteractive;

import '../view_models/player_clock.dart';
import '../view_models/player_metrics.dart';
import 'player_bar_button.dart' show FaceBorder;

/// How wide [text] is in [style], written as a clock is.
double figureRoom(String text, TextStyle style, PlayerMetrics metrics) {
  final painter = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: PlayerClock.direction,
    textScaler: metrics.textScaler,
    maxLines: 1,
  )..layout();
  final width = painter.width;
  painter.dispose();
  // Text that is given exactly its own width may lose its last letter to
  // rounding.
  return width.ceilToDouble() + 1;
}

/// How wide the pill of [clock] gets at its widest: the room the bar keeps for
/// it, so that the buttons stand still while it counts. [short] is without the
/// film's length, and without how far one is behind live.
double clockRoom(
  PlayerClock clock,
  PlayerMetrics metrics, {
  bool short = false,
}) {
  final widest = short ? clock.widestShort : clock.widest;
  double width(String text, TextStyle style) =>
      figureRoom(text, style, metrics);

  switch (clock) {
    case FilmClock():
      return 2 * metrics.clockInset + width(widest, metrics.clock);
    case LiveClock(:final live):
      final badge =
          metrics.badgeInsets.horizontal +
          metrics.badgeDot +
          metrics.badgeDotGap +
          width(live, metrics.liveWord(atEdge: true));
      return metrics.badgeInset +
          badge +
          (widest.isEmpty
              ? metrics.badgeInset
              : metrics.badgeGap +
                    width(widest, metrics.clock) +
                    metrics.clockInset);
  }
}

/// How wide the pill of [clock] is with what it says now: what is offered after
/// it stands close to it.
double clockNow(
  PlayerClock clock,
  PlayerMetrics metrics, {
  bool short = false,
}) => switch (clock) {
  FilmClock(:final time, :final text) =>
    2 * metrics.clockInset +
        figureRoom(short ? time : text, metrics.clock, metrics),
  LiveClock() => clockRoom(clock, metrics, short: short),
};

/// The time beside the player's buttons, or LIVE, on a pill as wide as what it
/// says. Where it can be pressed, its target is as high as a button.
class PlayerClockView extends StatelessWidget {
  const PlayerClockView({
    super.key,
    required this.clock,
    required this.metrics,
    required this.spoken,
    this.does,
    this.short = false,
    this.focusNode,
    this.onPressed,
  });

  final PlayerClock clock;
  final PlayerMetrics metrics;

  /// What a screen reader says for it.
  final String spoken;

  /// What a press does, which a screen reader says after that.
  final String? does;

  /// Whether there is no room for the film's length, or for how far one is behind
  /// live.
  final bool short;

  final FocusNode? focusNode;

  /// Null where it only says something.
  final VoidCallback? onPressed;

  double get _high => metrics.clockPill(live: clock is LiveClock);

  @override
  Widget build(BuildContext context) {
    final press = onPressed;
    if (press == null) {
      return Semantics(container: true, label: spoken, child: _face());
    }
    final goLive = switch (clock) {
      LiveClock(:final goLive) => goLive,
      FilmClock() => null,
    };
    return NfInteractive(
      kind: metrics.device == DeviceClass.tv
          ? NfInteractionKind.row
          : NfInteractionKind.control,
      transport: true,
      shape: FaceBorder(
        EdgeInsets.symmetric(vertical: (metrics.button - _high) / 2),
      ),
      onTap: press,
      focusNode: focusNode,
      tooltip: goLive,
      semanticLabel: [spoken, ?does].join(', '),
      builder: (_, state) => _face(
        lit:
            state.tvFocus ||
            (metrics.device == DeviceClass.tv && state.keyboardFocus),
        pressed: state.pressed || state.okHeld,
      ),
    );
  }

  /// [lit] with a remote's focus on it.
  Widget _face({bool lit = false, bool pressed = false}) {
    final (start, end, said) = switch (clock) {
      final FilmClock clock => (
        metrics.clockInset,
        metrics.clockInset,
        _film(clock),
      ),
      final LiveClock clock => (
        metrics.badgeInset,
        clock.behind == null || short ? metrics.badgeInset : metrics.clockInset,
        _live(clock, lit: lit, pressed: pressed),
      ),
    };
    return ExcludeSemantics(
      child: SizedBox(
        height: metrics.button,
        child: Center(
          widthFactor: 1,
          child: DecoratedBox(
            decoration: ShapeDecoration(
              color: metrics.ground,
              shape: const StadiumBorder(),
            ),
            child: SizedBox(
              height: _high,
              child: Padding(
                padding: EdgeInsetsDirectional.only(start: start, end: end),
                child: Center(widthFactor: 1, child: said),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _film(FilmClock clock) => Text.rich(
    TextSpan(
      text: clock.time,
      children: [
        if (!short)
          TextSpan(text: ' / ${clock.total}', style: metrics.clockTotal),
      ],
    ),
    style: metrics.clock,
    textDirection: PlayerClock.direction,
    textScaler: metrics.textScaler,
    maxLines: 1,
    softWrap: false,
    overflow: TextOverflow.visible,
  );

  Widget _live(LiveClock clock, {required bool lit, required bool pressed}) {
    final plain = metrics.liveWord(atEdge: clock.atEdge);
    final word = lit ? plain.copyWith(color: metrics.focusGlyph) : plain;
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: metrics.badgeGap,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            color: lit
                ? pressed
                      ? metrics.colors.whitePressed
                      : metrics.focusFill
                : clock.atEdge
                ? metrics.live
                : metrics.liveBehind,
            borderRadius: BorderRadius.circular(metrics.badgeHeight / 2),
          ),
          child: Padding(
            padding: metrics.badgeInsets,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: metrics.badgeDotGap,
              children: [
                SizedBox.square(
                  dimension: metrics.badgeDot,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: word.color,
                    ),
                  ),
                ),
                Text(clock.live, style: word, maxLines: 1, softWrap: false),
              ],
            ),
          ),
        ),
        if (clock.behind case final behind? when !short)
          Text(
            behind,
            style: metrics.clock,
            textDirection: PlayerClock.direction,
            maxLines: 1,
            softWrap: false,
          ),
      ],
    );
  }
}
