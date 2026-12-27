import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show MaterialLocalizations;
import 'package:nightfall/nightfall.dart'
    show
        FocusEngine,
        FocusEntry,
        FocusGroup,
        FocusGroupKind,
        NfMotion,
        NfToastRelay,
        NfToasts,
        afterFrameFocus;

import '../../../../../common/playback/film_party.dart' show FilmParty;
import '../../../../../common/playback/running_film.dart' show RunningFilm;
import '../../../../../l10n/generated/app_localizations.dart';
import '../../player_keys.dart';
import '../../player_scope.dart';
import '../../view_models/player_panel_metrics.dart';
import '../panel/panel_frame.dart';
import '../player_fade.dart';
import '../player_look.dart';
import '../tv_look_scale.dart';
import 'party_room.dart' show ClearOfEdges;

/// Opens what the people who watch together have over the film, where the window
/// has no room for them beside it. It stands where the options panel does, and
/// ends as it closes.
///
/// With [focusOnOpen] its first stop has the focus, as a remote and a keyboard
/// need it. [onOpened] is handed a context in it, for the one place that answers
/// Back. On a [weak] TV or computer it doesn't slide.
Future<void> showPartyPanel(
  BuildContext context, {
  required FilmParty party,
  required RunningFilm film,
  required DeviceClass device,
  required bool weak,
  required bool focusOnOpen,
  required ValueChanged<BuildContext> onOpened,
}) {
  final toasts = NfToasts.maybeOf(context);
  return Navigator.of(context).push<void>(
    PanelRoute(
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      slides:
          !PlayerFade.holdsStill(device, weak: weak) &&
          !NfMotion.reduced(context),
      givesFocusBack: false,
      builder: inPlayerScopeOf(context, (context) {
        onOpened(context);
        final panel = TvLookScale(
          device: device,
          child: _PartyPanel(
            key: PlayerKeys.party,
            party: party,
            film: film,
            device: device,
            focusOnOpen: focusOnOpen,
          ),
        );
        return toasts == null
            ? panel
            : NfToastRelay(toasts: toasts, child: panel);
      }),
    ),
  );
}

class _PartyPanel extends StatefulWidget {
  const _PartyPanel({
    super.key,
    required this.party,
    required this.film,
    required this.device,
    required this.focusOnOpen,
  });

  final FilmParty party;
  final RunningFilm film;
  final DeviceClass device;
  final bool focusOnOpen;

  @override
  State<_PartyPanel> createState() => _PartyPanelState();
}

class _PartyPanelState extends State<_PartyPanel> {
  static const _group = 'overlay';

  @override
  void initState() {
    super.initState();
    if (!widget.focusOnOpen) return;
    afterFrameFocus(() {
      if (mounted) FocusEngine.of(context).requestEntry(_group);
    }, requestFrame: true);
  }

  void _close() {
    if (ModalRoute.isCurrentOf(context) ?? true) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final _PartyPanel(:party, :film, :device) = widget;
    final metrics = PanelMetrics(
      device: device,
      window: MediaQuery.sizeOf(context),
      safeArea: MediaQuery.viewPaddingOf(context),
      keyboard: MediaQuery.viewInsetsOf(context).bottom,
      rtl: Directionality.of(context) == TextDirection.rtl,
    );
    return PlayerLook(
      device: device,
      child: FocusGroup(
        id: _group,
        kind: FocusGroupKind.panel,
        entry: FocusEntry.first,
        child: PanelSurface(
          metrics: metrics,
          label: AppLocalizations.of(context)!.watchParty,
          onClose: _close,
          child: Padding(
            padding: EdgeInsets.only(bottom: metrics.under),
            child: ClearOfEdges(
              builder: (context) => party.panel(context, film, close: _close),
            ),
          ),
        ),
      ),
    );
  }
}
