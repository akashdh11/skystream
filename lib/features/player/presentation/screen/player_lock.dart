import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:nightfall/nightfall.dart'
    show NfContext, NfInteractionKind, NfInteractive;

import '../../../../l10n/generated/app_localizations.dart';
import '../../application/chrome_visibility_controller.dart';
import '../input/player_focus.dart';
import '../player_keys.dart';
import '../view_models/player_metrics.dart';
import '../view_models/player_stops.dart' show PlayerStop;
import 'player_fade.dart';
import 'player_look.dart';

/// Over the whole player while the screen is locked: nothing below it gets a
/// touch. Any touch shows the chip that unlocks, for as long as the controls
/// would stay, and only the chip itself does so.
class PlayerLock extends StatelessWidget {
  const PlayerLock({
    super.key,
    required this.device,
    required this.chrome,
    required this.focus,
    required this.onUnlock,
    this.weak = false,
  });

  final DeviceClass device;

  /// The clock of the controls, which is the chip's here.
  final ChromeVisibilityController chrome;
  final PlayerFocus focus;
  final VoidCallback onUnlock;

  /// See `PlayerBars.weak`.
  final bool weak;

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.opaque,
    onPointerDown: (_) => chrome.poke(),
    child: PlayerLook(
      device: device,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final l10n = AppLocalizations.of(context)!;
          final metrics = PlayerMetrics(
            device: device,
            window: constraints.biggest,
            safeArea: MediaQuery.viewPaddingOf(context),
            textScaler: MediaQuery.textScalerOf(context),
            colors: context.nf.colors,
          );
          return _Present(
            focus: focus,
            child: ValueListenableBuilder(
              valueListenable: chrome,
              builder: (context, up, _) {
                focus.present(unlock: up);
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    // Without the chip there would be nothing at all for a
                    // screen reader.
                    if (!up)
                      Semantics(
                        button: true,
                        label: l10n.playerShowControls,
                        onTap: chrome.poke,
                      ),
                    Positioned(
                      left: metrics.side,
                      right: metrics.side,
                      bottom: metrics.unlockBottom,
                      child: Center(
                        heightFactor: 1,
                        child: PlayerFade(
                          shown: up,
                          moves: PlayerFade.on(context, device, weak: weak),
                          child: _chip(metrics, l10n),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          );
        },
      ),
    ),
  );

  Widget _chip(PlayerMetrics metrics, AppLocalizations l10n) => NfInteractive(
    key: PlayerKeys.unlockChip,
    kind: NfInteractionKind.control,
    transport: true,
    focusNode: focus.node(PlayerStop.unlock),
    onTap: onUnlock,
    builder: (context, state) => DecoratedBox(
      decoration: ShapeDecoration(
        color: metrics.plate,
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
              Icon(
                Icons.lock_outlined,
                size: metrics.chipGlyph,
                color: metrics.icon,
              ),
              Flexible(
                child: Text(
                  l10n.unlock,
                  style: metrics.said,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Tells [focus] that the chip has gone, as the lock comes off.
class _Present extends StatefulWidget {
  const _Present({required this.focus, required this.child});

  final PlayerFocus focus;
  final Widget child;

  @override
  State<_Present> createState() => _PresentState();
}

class _PresentState extends State<_Present> {
  @override
  void dispose() {
    widget.focus.present(unlock: false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
