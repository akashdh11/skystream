import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart'
    show NfInteractionKind, NfInteractionState, NfInteractive;

import '../../../../l10n/generated/app_localizations.dart';
import '../view_models/player_metrics.dart';
import '../view_models/player_prompts.dart';
import 'player_bar_button.dart' show FaceBorder;

/// Offers another place in the film: to begin again, in one that goes on where it
/// was left, or to go on from where another device has left it. It stands among
/// the player's buttons (`BarPlaces.offer`), as high as the clock's pill, and
/// what one presses is as high as a button.
class OfferPill extends StatelessWidget {
  const OfferPill({
    super.key,
    required this.metrics,
    required this.hint,
    required this.focusNode,
    required this.onPressed,
    this.inRow = true,
    this.settles = false,
  });

  final PlayerMetrics metrics;
  final PlaceHint hint;
  final FocusNode focusNode;
  final VoidCallback onPressed;

  /// Whether it stands in the row after the clock, on the shade that is there,
  /// and not above the seek bar.
  final bool inRow;

  /// Whether it has only just come, and no press that begins now counts
  /// (`FilmPrompts.hintSettles`).
  final bool settles;

  double get _high => metrics.clockPill(live: false);

  @override
  Widget build(BuildContext context) => AbsorbPointer(
    absorbing: settles,
    child: NfInteractive(
      kind: metrics.device == DeviceClass.tv
          ? NfInteractionKind.row
          : NfInteractionKind.control,
      transport: true,
      shape: FaceBorder(
        EdgeInsets.symmetric(vertical: (metrics.button - _high) / 2),
      ),
      focusNode: focusNode,
      onTap: onPressed,
      builder: _face,
    ),
  );

  Widget _face(BuildContext context, NfInteractionState state) {
    final l10n = AppLocalizations.of(context)!;
    final (:glyph, :title, named: _, below: _) = hint.face(l10n);
    final lit =
        state.tvFocus ||
        (metrics.device == DeviceClass.tv && state.keyboardFocus);
    final color = lit ? metrics.focusGlyph : metrics.icon;
    return Center(
      child: SizedBox(
        height: _high,
        width: double.infinity,
        child: DecoratedBox(
          decoration: ShapeDecoration(
            color: lit
                ? state.pressed || state.okHeld
                      ? metrics.colors.whitePressed
                      : metrics.focusFill
                : inRow
                ? metrics.ground
                : metrics.plate,
            shape: const StadiumBorder(),
          ),
          child: Padding(
            padding: metrics.offerInsets,
            child: Row(
              spacing: metrics.offerGap,
              children: [
                Icon(glyph, size: metrics.glyphInWords, color: color),
                Expanded(
                  // Read out as it comes, with why it is offered.
                  child: Semantics(
                    liveRegion: true,
                    label: hint.spoken(l10n),
                    child: ExcludeSemantics(
                      child: Text(
                        title,
                        style: metrics.name.copyWith(color: color),
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.ellipsis,
                      ),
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
