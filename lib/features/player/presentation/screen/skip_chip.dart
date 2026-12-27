import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart'
    show NfInteractionKind, NfInteractionState, NfInteractive;

import '../input/player_focus.dart';
import '../player_keys.dart';
import '../view_models/player_metrics.dart';
import '../view_models/player_prompts.dart';
import '../view_models/player_stops.dart';

/// Skips the part that plays just now, or does what else its [prompt] says. It
/// looks as "Play now" on the card of the next episode does.
class SkipChip extends StatelessWidget {
  const SkipChip({
    super.key = PlayerKeys.skipChip,
    required this.metrics,
    required this.prompt,
    required this.focus,
    required this.onSkip,
    this.isNews = true,
  });

  final PlayerMetrics metrics;
  final ChipPrompt prompt;
  final PlayerFocus focus;
  final VoidCallback onSkip;

  /// Whether a screen reader is to say that it is there.
  final bool isNews;

  @override
  Widget build(BuildContext context) => NfInteractive(
    kind: NfInteractionKind.control,
    transport: true,
    focusNode: focus.node(PlayerStop.skip),
    // On its white the layer of the mouse and of a press shows as black alone.
    layerColor: metrics.chipInk(lit: false),
    onTap: onSkip,
    builder: _face,
  );

  Widget _face(BuildContext context, NfInteractionState state) {
    final lit =
        state.tvFocus ||
        (metrics.device == DeviceClass.tv && state.keyboardFocus);
    final color = metrics.chipInk(lit: lit);
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: metrics.chipFill(
          lit: lit,
          pressed: state.pressed || state.okHeld,
        ),
        shape: const StadiumBorder(),
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: metrics.chip),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: metrics.chipInset),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: metrics.chipInset / 2,
            children: [
              Icon(prompt.glyph, size: metrics.chipGlyph, color: color),
              Flexible(
                // Read out as it comes.
                child: Semantics(
                  liveRegion: isNews,
                  child: Text(
                    prompt.said,
                    style: metrics.said.copyWith(color: color),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
