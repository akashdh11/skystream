import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:nightfall/nightfall.dart'
    show NfIcons, NfInteractionKind, NfInteractionState, NfInteractive;

import '../view_models/player_bar.dart';
import '../view_models/player_metrics.dart';

/// Flutter's picture of [icon].
IconData barGlyph(BarIcon icon) => switch (icon) {
  BarIcon.play => NfIcons.play,
  BarIcon.pause => NfIcons.pause,
  BarIcon.previous => Icons.skip_previous_outlined,
  BarIcon.next => Icons.skip_next_outlined,
  BarIcon.people => Icons.people_outlined,
  BarIcon.options => NfIcons.filter,
  BarIcon.volume => Icons.volume_up_outlined,
  BarIcon.volumeOff => Icons.volume_off_outlined,
  BarIcon.torrentFiles => NfIcons.library,
  BarIcon.speed => Icons.speed_outlined,
  BarIcon.lock => Icons.lock_outlined,
  BarIcon.pip => Icons.picture_in_picture_alt_outlined,
  BarIcon.torrentStats => NfIcons.info,
  BarIcon.rotate => Icons.screen_rotation_outlined,
  BarIcon.resize => Icons.aspect_ratio_outlined,
  BarIcon.fullscreen => Icons.fullscreen_outlined,
  BarIcon.exitFullscreen => Icons.fullscreen_exit_outlined,
  BarIcon.more => NfIcons.more,
};

/// The numbered arrow where there is one for [seconds], and a plain one where
/// there isn't.
IconData stepGlyph(int seconds, {required bool forward}) =>
    switch ((seconds, forward)) {
      (5, false) => Icons.replay_5_outlined,
      (10, false) => Icons.replay_10_outlined,
      (30, false) => Icons.replay_30_outlined,
      (5, true) => Icons.forward_5_outlined,
      (10, true) => Icons.forward_10_outlined,
      (30, true) => Icons.forward_30_outlined,
      (_, false) => Icons.replay_outlined,
      (_, true) => Icons.fast_forward_outlined,
    };

/// A round button on the player's bars, as large as [PlayerMetrics.button]. What
/// it stands on is the bars' to draw (`BarPlaces.grounds`), but under one with a
/// [disc].
///
/// On a TV the one with the focus is white, and says its [name] beside its
/// glyph.
class PlayerBarButton extends StatelessWidget {
  const PlayerBarButton({
    super.key,
    required this.metrics,
    required this.glyph,
    required this.label,
    required this.onPressed,
    this.disc,
    this.name,
    this.focusNode,
    this.on = false,
    this.held,
  });

  final PlayerMetrics metrics;
  final IconData glyph;

  /// The colour of the disc that it stands on where it is alone, as Back is.
  final Color? disc;

  /// What a screen reader says, and its tooltip but on a TV's bar.
  final String label;

  /// What stands on it beside its glyph, in a box that is as much wider
  /// ([PlayerMetrics.named]), or null.
  final String? name;
  final VoidCallback onPressed;
  final FocusNode? focusNode;

  /// See [BarButton.on] and [BarButton.held].
  final bool on;
  final bool? held;

  double get _side => disc == null ? metrics.pillOnBar : metrics.face;

  @override
  Widget build(BuildContext context) => NfInteractive(
    // On a TV it stands box beside box, with no room to grow.
    kind: metrics.device == DeviceClass.tv
        ? NfInteractionKind.row
        : NfInteractionKind.control,
    transport: true,
    shape: FaceBorder(
      name != null
          ? EdgeInsets.symmetric(vertical: (metrics.button - _side) / 2)
          : EdgeInsets.all((metrics.button - _side) / 2),
    ),
    onTap: onPressed,
    focusNode: focusNode,
    tooltip: metrics.device == DeviceClass.tv ? null : label,
    semanticLabel: label,
    toggled: held,
    builder: _face,
  );

  Widget _face(BuildContext context, NfInteractionState state) {
    // A desktop in "Full screen mode" has a TV's bar without being one.
    final tv = metrics.device == DeviceClass.tv;
    final name = this.name;
    final lit = name != null || state.tvFocus || (tv && state.keyboardFocus);
    final color = lit
        ? metrics.focusGlyph
        : on
        ? metrics.on
        : metrics.icon;
    final fill = lit
        ? state.pressed || state.okHeld
              ? metrics.colors.whitePressed
              : metrics.focusFill
        : disc;
    final glyph = Icon(
      this.glyph,
      size: name == null ? metrics.glyph : metrics.glyphInWords,
      color: color,
    );
    // How far the dot's box is from the glyph's own end and top, on either face.
    final fromEnd = metrics.onDotInset - (_side - metrics.glyph) / 2;
    final sign = !on
        ? glyph
        : Stack(
            clipBehavior: Clip.none,
            children: [
              glyph,
              PositionedDirectional(
                top: fromEnd,
                end: fromEnd,
                child: SizedBox.square(
                  dimension: metrics.onDot,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: color,
                    ),
                  ),
                ),
              ),
            ],
          );
    return Center(
      child: DecoratedBox(
        decoration: ShapeDecoration(color: fill, shape: const StadiumBorder()),
        child: SizedBox(
          height: _side,
          width: name == null ? _side : double.infinity,
          child: name == null
              ? Center(child: sign)
              : Padding(
                  padding: metrics.namedInsets,
                  child: Row(
                    spacing: metrics.namedGap,
                    children: [
                      sign,
                      Expanded(
                        // The button says it.
                        child: ExcludeSemantics(
                          child: Text(
                            name,
                            style: metrics.name.copyWith(color: color),
                            maxLines: 1,
                            softWrap: false,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
        ),
      ),
    );
  }
}

/// A pill, or a disc in a square, [inset] inside the box one presses. The focus
/// ring asks for it in a box that has grown.
class FaceBorder extends ShapeBorder {
  const FaceBorder(this.inset);

  final EdgeInsets inset;

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.zero;

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) {
    final face = inset.deflateRect(rect);
    return Path()..addRRect(
      RRect.fromRectAndRadius(face, Radius.circular(face.shortestSide / 2)),
    );
  }

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      getOuterPath(rect, textDirection: textDirection);

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {}

  @override
  ShapeBorder scale(double t) => FaceBorder(inset * t);

  @override
  bool operator ==(Object other) => other is FaceBorder && other.inset == inset;

  @override
  int get hashCode => Object.hash(FaceBorder, inset);
}
