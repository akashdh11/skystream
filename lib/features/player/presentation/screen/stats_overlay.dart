import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart' show NfContext;

import '../../../../l10n/generated/app_localizations.dart';
import '../../application/playback_notifier.dart';
import '../film_figures.dart';
import '../view_models/player_metrics.dart';
import '../view_models/player_stats.dart';
import 'player_look.dart';

/// The numbers of the film that plays ([PlayerStatsModel]), in a corner of the
/// picture.
///
/// It asks the engine once a second for as long as it is in the tree and the app
/// is on the screen. It takes no touch and no focus, and it stands under the
/// title, where the controls don't cover it as they come.
class StatsOverlay extends StatefulWidget {
  const StatsOverlay({super.key, required this.device, required this.playback});

  final DeviceClass device;
  final PlaybackNotifier playback;

  @override
  State<StatsOverlay> createState() => _StatsOverlayState();
}

class _StatsOverlayState extends State<StatsOverlay> {
  late final AppLifecycleListener _app;
  late FilmFigures _figures = _asked();

  FilmFigures _asked() =>
      FilmFigures(widget.playback, l10n: () => AppLocalizations.of(context)!);

  @override
  void initState() {
    super.initState();
    _app = AppLifecycleListener(
      onHide: () => _figures.stop(),
      onShow: () => _figures.start(),
    );
    _figures.start();
  }

  @override
  void didUpdateWidget(StatsOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.playback == widget.playback) return;
    _figures.dispose();
    _figures = _asked()..start();
  }

  @override
  void dispose() {
    _figures.dispose();
    _app.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: _figures,
    builder: (context, model, _) => model.lines.isEmpty
        ? const SizedBox.shrink()
        : IgnorePointer(
            child: RepaintBoundary(
              child: PlayerLook(
                device: widget.device,
                child: LayoutBuilder(
                  builder: (context, box) => _panel(
                    context,
                    model,
                    PlayerMetrics(
                      device: widget.device,
                      window: box.biggest,
                      safeArea: MediaQuery.viewPaddingOf(context),
                      textScaler: MediaQuery.textScalerOf(context),
                      colors: context.nf.colors,
                    ),
                  ),
                ),
              ),
            ),
          ),
  );

  Widget _panel(
    BuildContext context,
    PlayerStatsModel model,
    PlayerMetrics metrics,
  ) {
    final room = metrics.statsOverlayRoom;
    return Padding(
      padding: EdgeInsets.fromLTRB(room.left, room.top, room.left, 0),
      child: Align(
        alignment: AlignmentDirectional.topStart,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: math.min(room.width, metrics.statsOverlayWidth),
            // What doesn't fit is the engine's own, which comes last.
            maxHeight: room.height,
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: metrics.sayFill,
              borderRadius: BorderRadius.circular(metrics.bubbleRadius),
            ),
            // It clips what is too much. Nobody scrolls it.
            child: SingleChildScrollView(
              physics: const NeverScrollableScrollPhysics(),
              padding: EdgeInsets.all(metrics.bubbleInset),
              child: _table(context, model, metrics),
            ),
          ),
        ),
      ),
    );
  }

  Widget _table(
    BuildContext context,
    PlayerStatsModel model,
    PlayerMetrics metrics,
  ) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return Table(
      columnWidths: const {0: IntrinsicColumnWidth(), 1: FlexColumnWidth()},
      children: [
        for (final (:label, :value) in model.lines)
          TableRow(
            children: [
              Padding(
                padding: EdgeInsetsDirectional.only(end: metrics.bubbleInset),
                child: Text(label, style: metrics.small, maxLines: 1),
              ),
              Text(
                value,
                style: metrics.stat,
                textDirection: TextDirection.ltr,
                textAlign: rtl ? TextAlign.right : TextAlign.left,
              ),
            ],
          ),
      ],
    );
  }
}
