import 'package:flutter/widgets.dart';

import '../../../../../common/playback/film_party.dart' show FilmParty;
import '../../../../../common/playback/running_film.dart' show RunningFilm;
import '../../../application/player_ui_controller.dart';
import '../../film_controls.dart';
import '../../player_keys.dart';
import '../../view_models/player_metrics.dart';
import '../../view_models/player_places.dart';
import '../player_look.dart';

/// What people who watch together have over the picture: what they say, at the
/// bottom where a line ends, and whom the film waits for, at the top. Neither
/// takes a touch.
///
/// While their panel is up it says all that. Behind the options panel nobody
/// would see it. Without a party there is nothing in the tree.
class PartyOverFilm extends StatelessWidget {
  const PartyOverFilm({
    super.key,
    required this.party,
    required this.film,
    required this.device,
    required this.controls,
    required this.ui,
    required this.hasNotice,
  });

  final FilmParty party;
  final RunningFilm film;
  final DeviceClass device;
  final FilmControls controls;
  final PlayerUiController ui;

  /// Whether the player itself says something at the top, which stays there.
  final bool hasNotice;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: party,
    builder: (context, _) => party.isOn && party.isFor(film.now.value)
        ? PlayerLook(device: device, child: _parts())
        : const SizedBox.shrink(),
  );

  Widget _parts() => ListenableBuilder(
    listenable: Listenable.merge([
      controls.mode,
      controls.prompts.cornerAt,
      controls.readout,
      ui.panelUp,
      ui.partyBeside,
    ]),
    builder: (context, _) {
      final messages = ui.panelUp.value || ui.partyBeside.value
          ? null
          : party.messages(context, film);
      final sign = party.sign(context, film);
      if (messages == null && sign == null) return const SizedBox.shrink();
      final metrics = PlayerMetrics(
        device: device,
        window: MediaQuery.sizeOf(context),
        safeArea: MediaQuery.viewPaddingOf(context),
        textScaler: MediaQuery.textScalerOf(context),
      );
      final mode = controls.mode.value;
      final isFull = mode == ChromeMode.full;
      final isTaken = hasNotice || controls.readout.value != null;
      return IgnorePointer(
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (messages != null)
              Positioned.fromRect(
                key: PlayerKeys.partyMessages,
                rect: metrics.partyRoom(
                  direction: Directionality.of(context),
                  bars: mode != ChromeMode.hidden,
                  discsUp: isFull,
                  chip: controls.prompts.cornerAt.value,
                ),
                child: Align(
                  alignment: AlignmentDirectional.bottomEnd,
                  child: messages,
                ),
              ),
            if (sign != null)
              Positioned(
                key: PlayerKeys.partySign,
                top:
                    metrics.pillTop(titleUp: isFull) +
                    (isTaken ? metrics.pillHeight + metrics.discGap : 0),
                left: metrics.side,
                right: metrics.side,
                child: Center(heightFactor: 1, child: sign),
              ),
          ],
        ),
      );
    },
  );
}
