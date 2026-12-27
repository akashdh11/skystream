import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:nightfall/nightfall.dart'
    show NfButton, NfButtonStyle, NfContext;

import '../../../../l10n/generated/app_localizations.dart';
import '../player_keys.dart';
import '../view_models/film_elsewhere.dart';
import '../view_models/player_metrics.dart';
import 'player_look.dart';

/// Stands where the picture was while that plays in a small window beside the
/// app, with the [controls], which stay. It takes no touch but on its button, so
/// a finger does on it what it does on the picture.
class FilmElsewhereNote extends StatelessWidget {
  const FilmElsewhereNote({
    super.key = PlayerKeys.elsewhere,
    required this.device,
    required this.onBringBack,
    this.controls,
  });

  final DeviceClass device;

  /// Null where nothing here can: then there is no button. The small window has
  /// one of its own.
  final VoidCallback? onBringBack;
  final Widget? controls;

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
          textScaler: MediaQuery.textScalerOf(context),
          colors: context.nf.colors,
        );
        final (:room, :at) = metrics.notePlace(Directionality.of(context));
        final centred = at.x == 0;
        return Stack(
          fit: StackFit.expand,
          children: [
            // What the engine leaves in the picture's place differs, and the
            // subtitles are in the small window now.
            IgnorePointer(child: ColoredBox(color: metrics.colors.base)),
            // Under the note: their scrim is for a picture.
            ?controls,
            Positioned.fromRect(
              rect: room,
              child: Align(
                alignment: at,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: centred
                      ? CrossAxisAlignment.center
                      : CrossAxisAlignment.start,
                  spacing: metrics.cardInset,
                  children: [
                    Flexible(
                      child: IgnorePointer(
                        child: Text(
                          l10n.playerInPictureInPicture,
                          style: metrics.name,
                          textAlign: centred
                              ? TextAlign.center
                              : TextAlign.start,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                    if (onBringBack != null)
                      NfButton(
                        label: l10n.playerBringPictureBack,
                        icon: Icons.picture_in_picture_alt_outlined,
                        style: NfButtonStyle.tonal,
                        onPressed: onBringBack,
                      ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    ),
  );
}
