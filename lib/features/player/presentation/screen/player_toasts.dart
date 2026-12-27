import 'dart:async' show unawaited;
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/semantics.dart' show SemanticsService;
import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        NfContext,
        NfToast,
        NfToastClearance,
        NfToastController,
        NfToastHost,
        NfToastPlacement;

import '../../application/player_ui_controller.dart' show ChromeMode;
import '../view_models/player_metrics.dart' show PlayerMetrics;
import '../view_models/player_panel_metrics.dart' show PanelMetrics;
import '../view_models/small_window.dart';
import '../view_models/startup_places.dart';
import 'party/party_room.dart';
import 'player_look.dart';
import 'tv_look_scale.dart';

/// Where the player says what passes by itself: the app's own toasts, which are
/// held back while the player is on top, so that none of a job in the background
/// lands on the film. These are the film's: flat, and above the bars while those
/// are up, in a low window above the discs too. Beside the options panel, or over it
/// where it comes from below, they have the room that it leaves. In the start-up view
/// they stand beside the list of the links in the same way, and on its foot where the
/// room beside it is the buttons'. A [SmallWindow] has no room for them.
///
/// The panel keeps a screen reader to itself, so what comes beside it is
/// announced.
class PlayerToasts extends StatefulWidget {
  const PlayerToasts({
    super.key,
    required this.device,
    required this.toasts,
    required this.starting,
    required this.mode,
    required this.unlockUp,
    required this.panelUp,
    required this.cornerAt,
  });

  final DeviceClass device;
  final NfToastController toasts;

  /// Whether the start-up view is up, and no picture yet.
  final bool starting;

  /// How much of the controls is drawn, and whether the chip that unlocks is.
  final ValueListenable<ChromeMode> mode;
  final ValueListenable<bool> unlockUp;

  /// Whether the options panel is up.
  final ValueListenable<bool> panelUp;

  /// Where the chip that skips or the card of the next episode stands, while one
  /// is up.
  final ValueListenable<Rect?> cornerAt;

  @override
  State<PlayerToasts> createState() => _PlayerToastsState();
}

class _PlayerToastsState extends State<PlayerToasts> {
  /// The toast that is up, as last heard.
  NfToast? _up;

  /// The one that was up last, which may still fade.
  NfToast? _last;

  @override
  void initState() {
    super.initState();
    _last = _up = widget.toasts.current;
    widget.toasts.addListener(_heard);
  }

  @override
  void didUpdateWidget(PlayerToasts old) {
    super.didUpdateWidget(old);
    if (identical(old.toasts, widget.toasts)) return;
    old.toasts.removeListener(_heard);
    _last = _up = widget.toasts.current;
    widget.toasts.addListener(_heard);
  }

  @override
  void dispose() {
    widget.toasts.removeListener(_heard);
    super.dispose();
  }

  void _heard() {
    final toast = widget.toasts.current;
    if (identical(toast, _up)) return;
    _up = toast;
    if (toast == null) return;
    _last = toast;
    if (!widget.panelUp.value) return;
    unawaited(
      SemanticsService.sendAnnouncement(
        View.of(context),
        [?toast.title, toast.message].join(', '),
        Directionality.of(context),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (SmallWindow.holds(MediaQuery.sizeOf(context))) {
      return const SizedBox.shrink();
    }
    return TvLookScale(
      device: widget.device,
      child: PlayerLook(
        device: widget.device,
        child: ListenableBuilder(
          listenable: Listenable.merge([
            widget.mode,
            widget.unlockUp,
            widget.panelUp,
            widget.cornerAt,
            widget.toasts,
          ]),
          builder: (context, _) {
            final metrics = PlayerMetrics(
              device: widget.device,
              window: MediaQuery.sizeOf(context),
              safeArea: MediaQuery.viewPaddingOf(context),
              textScaler: MediaQuery.textScalerOf(context),
            );
            final panel = widget.panelUp.value ? _panel(context) : null;
            // Before the first picture the list of the links has the panel's place.
            final list = panel == null && widget.starting
                ? StartupPlaces.of(
                    metrics,
                    rtl: Directionality.of(context) == TextDirection.rtl,
                    listed: true,
                  )
                : null;
            final besideList = list == null || list.fromBelow
                ? 0.0
                : list.list!.width;
            // In a low window it stands on the foot of the list, which scrolls: beside
            // it are the buttons.
            final onList = besideList > 0 && metrics.window.height < _low;
            final taken = panel != null
                ? panel.fromBelow
                      ? 0.0
                      : math.max(
                          0.0,
                          panel.size.width - PartyRoom.takenOf(context),
                        )
                : onList
                ? metrics.window.width - besideList
                : besideList;
            return Padding(
              padding: EdgeInsetsDirectional.only(
                start: onList ? taken : 0,
                end: onList ? 0 : taken,
              ),
              child: NfToastHost(
                controller: widget.toasts,
                suppressed: const AlwaysStoppedAnimation(false),
                child: NfToastClearance(
                  bottom: math.max(
                    _room(context, metrics, metrics.window.width - taken),
                    panel != null && panel.fromBelow ? panel.size.height : 0,
                  ),
                  child: const SizedBox.expand(),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  /// A window lower than this has no room under the buttons of the start-up view.
  static const double _low = 480;

  /// It has the whole window, also what the film leaves to others beside it.
  PanelMetrics _panel(BuildContext context) => PanelMetrics(
    device: widget.device,
    window: MediaQuery.sizeOf(context) + Offset(PartyRoom.takenOf(context), 0),
    safeArea: MediaQuery.viewPaddingOf(context),
    rtl: Directionality.of(context) == TextDirection.rtl,
  );

  /// How much of the lower edge a toast keeps clear of, with [width] for it. The
  /// chip that unlocks comes over the start-up view as well.
  double _room(BuildContext context, PlayerMetrics metrics, double width) =>
      math.max(
        widget.unlockUp.value ? metrics.unlockRoom : 0,
        widget.starting ? 0 : _overBars(context, metrics, width),
      );

  double _overBars(BuildContext context, PlayerMetrics metrics, double width) {
    final mode = widget.mode.value;
    final discsUp = mode == ChromeMode.full;
    final corner = widget.cornerAt.value;
    if (mode == ChromeMode.hidden && corner == null) return 0;
    final toast = Size(
      math.min(context.nf.sizes.toastMaxWidth, width),
      _height(context, width),
    );
    final bars = mode == ChromeMode.hidden
        ? 0.0
        : metrics.toastBottom(discsUp: discsUp, toast: toast.height);
    if (corner == null) return bars;
    return metrics.toastOver(
      corner,
      bars: bars,
      toast: toast,
      discsUp: discsUp,
    );
  }

  /// How high the toast is. The last one keeps its place while it fades.
  double _height(BuildContext context, double width) {
    final toast = _last;
    if (toast == null || widget.device == DeviceClass.tv) return 0;
    return NfToastPlacement.heightOf(context, toast, width: width);
  }
}
