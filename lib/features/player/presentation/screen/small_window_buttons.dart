import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show MaterialLocalizations;
import 'package:nightfall/nightfall.dart'
    show NfContext, NfIcons, NfInteractionKind, NfInteractive;

import '../../../../l10n/generated/app_localizations.dart';
import '../../application/player_ui_controller.dart' show ChromeMode;
import '../input/player_focus.dart';
import '../player_keys.dart';
import '../view_models/player_metrics.dart';
import '../view_models/player_stops.dart' show PlayerStop;
import '../view_models/small_window.dart';
import 'new_name_heard.dart';
import 'player_fade.dart';
import 'player_look.dart';

/// All the controls of a window too small for the bars ([SmallWindow]): Back and
/// Play/Pause. They come and go as the bars do, and between them the touches are
/// the picture's.
class SmallWindowButtons extends StatelessWidget {
  const SmallWindowButtons({
    super.key = PlayerKeys.smallWindow,
    required this.device,
    required this.mode,
    required this.focus,
    required this.playing,
    required this.paused,
    required this.onPressed,
    this.weak = false,
  });

  final DeviceClass device;
  final ValueListenable<ChromeMode> mode;
  final PlayerFocus focus;
  final bool playing;
  final bool paused;
  final ValueChanged<PlayerStop> onPressed;

  /// See `PlayerBars.weak`.
  final bool weak;

  @override
  Widget build(BuildContext context) => PlayerLook(
    device: device,
    child: Builder(
      builder: (context) {
        final l10n = AppLocalizations.of(context)!;
        final metrics = PlayerMetrics(
          device: device,
          window: MediaQuery.sizeOf(context),
          safeArea: MediaQuery.viewPaddingOf(context),
          colors: context.nf.colors,
        );
        final (:back, :play) = metrics.smallPlaces(Directionality.of(context));
        return ValueListenableBuilder(
          valueListenable: mode,
          builder: (context, mode, _) {
            // The seek bar alone, as a remote's seek brings it, has no room.
            final up = mode == ChromeMode.full;
            focus.present(
              device: device,
              controls: up,
              rows: const [
                [PlayerStop.playPause],
              ],
              seekable: false,
            );
            return PlayerFade(
              shown: up,
              moves: PlayerFade.on(context, device, weak: weak),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (back != null)
                    Positioned.fromRect(
                      rect: back,
                      child: _button(
                        metrics,
                        PlayerStop.back,
                        glyph: NfIcons.back,
                        label: MaterialLocalizations.of(context)
                            .backButtonTooltip,
                      ),
                    ),
                  Positioned.fromRect(
                    rect: play,
                    child: NewNameHeard(
                      when: paused,
                      child: _button(
                        metrics,
                        PlayerStop.playPause,
                        glyph: playing ? NfIcons.pause : NfIcons.play,
                        label: playing ? l10n.pause : l10n.play,
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    ),
  );

  /// On a disc of its own, as those in the middle of a larger window: there is no
  /// scrim here.
  Widget _button(
    PlayerMetrics metrics,
    PlayerStop stop, {
    required IconData glyph,
    required String label,
  }) => NfInteractive(
    key: stop == PlayerStop.back
        ? PlayerKeys.backButton
        : PlayerKeys.button(stop),
    kind: NfInteractionKind.control,
    transport: true,
    shape: const CircleBorder(),
    focusNode: focus.node(stop),
    onTap: () => onPressed(stop),
    semanticLabel: label,
    builder: (_, _) => DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: metrics.middleFill,
      ),
      child: Center(
        child: Icon(glyph, size: metrics.glyph, color: metrics.icon),
      ),
    ),
  );
}
