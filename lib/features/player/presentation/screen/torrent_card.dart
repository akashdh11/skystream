import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:nightfall/nightfall.dart' show NfContext;

import '../../../../common/l10n/own_direction.dart';
import '../../../../l10n/generated/app_localizations.dart';
import '../../application/player_ui_controller.dart' show ChromeMode;
import '../player_keys.dart';
import '../view_models/figure.dart';
import '../view_models/player_metrics.dart';
import '../view_models/player_places.dart';
import '../view_models/torrent_stats.dart';
import 'placed_by_size.dart';
import 'player_look.dart';

/// How the torrent that plays is doing: its speed, its peers and how much of it
/// is there. The bar's button opens and closes it, and it stays while the
/// controls go. Where it would lie on one of the discs one touches, as on a small
/// phone held sideways, it is only there while those aren't. It takes no touch.
class TorrentCard extends StatelessWidget {
  const TorrentCard({
    super.key,
    required this.device,
    required this.stats,
    this.mode,
    this.noticeUp = false,
  });

  final DeviceClass device;
  final TorrentStats stats;

  /// How much of the controls is up. Null where there are none.
  final ValueListenable<ChromeMode>? mode;

  /// Whether the player says at the top what the film waits for.
  final bool noticeUp;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: RepaintBoundary(
      child: PlayerLook(
        device: device,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final metrics = PlayerMetrics(
              device: device,
              window: constraints.biggest,
              safeArea: MediaQuery.viewPaddingOf(context),
              textScaler: MediaQuery.textScalerOf(context),
              colors: context.nf.colors,
            );
            final card = [_card(context, metrics)];
            final direction = Directionality.of(context);
            Widget placed({required bool discsUp}) => PlacedBySize(
              most: BoxConstraints.tightFor(width: metrics.statsWidth),
              place: (sizes) => [
                metrics.statsPlace(
                  sizes.first,
                  direction: direction,
                  discsUp: discsUp,
                  noticeUp: noticeUp,
                ),
              ],
              children: card,
            );
            final mode = this.mode;
            if (mode == null) return placed(discsUp: false);
            return ValueListenableBuilder(
              valueListenable: mode,
              builder: (context, mode, _) =>
                  placed(discsUp: mode == ChromeMode.full),
            );
          },
        ),
      ),
    ),
  );

  Widget _card(BuildContext context, PlayerMetrics metrics) {
    final l10n = AppLocalizations.of(context)!;
    final gap = metrics.cardInset * 2 / 3;
    return Semantics(
      key: PlayerKeys.torrentStatsCard,
      container: true,
      explicitChildNodes: true,
      label: l10n.torrentStats,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: metrics.card,
          borderRadius: BorderRadius.circular(metrics.cardRadius),
          border: Border.all(color: metrics.edge),
        ),
        child: Padding(
          padding: EdgeInsets.all(metrics.cardInset),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: gap,
            children: [
              Row(
                spacing: gap,
                children: [
                  Icon(
                    Icons.downloading_outlined,
                    size: metrics.pillGlyph,
                    color: metrics.icon,
                  ),
                  Expanded(
                    child: _line(
                      inOwnDirection(context, stats.name),
                      metrics.said,
                    ),
                  ),
                ],
              ),
              Row(
                spacing: gap,
                children: [
                  _figure(
                    metrics,
                    glyph: Icons.download_outlined,
                    value: figure(stats.speed, l10n),
                    name: l10n.speed,
                  ),
                  _figure(
                    metrics,
                    glyph: Icons.people_outlined,
                    value: figure(stats.peers, l10n),
                    name: l10n.seedsPeers,
                  ),
                ],
              ),
              if (stats.share case final share?)
                CustomPaint(
                  size: Size(double.infinity, metrics.statsLine),
                  painter: _Share(
                    share,
                    played: metrics.played,
                    track: metrics.track,
                    mirrored: Directionality.of(context) == TextDirection.rtl,
                  ),
                ),
              Row(
                spacing: gap,
                children: [
                  Expanded(
                    child: _whole(figure(stats.amount, l10n), metrics.small),
                  ),
                  if (stats.percent case final percent?)
                    _line(figure(percent, l10n), metrics.small),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _figure(
    PlayerMetrics metrics, {
    required IconData glyph,
    required String value,
    required String name,
  }) => Expanded(
    child: MergeSemantics(
      child: Row(
        spacing: metrics.cardInset * 2 / 3,
        children: [
          Icon(glyph, size: metrics.pillGlyph, color: metrics.small.color),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _whole(value, metrics.said),
                _whole(name, metrics.small),
              ],
            ),
          ),
        ],
      ),
    ),
  );

  /// As large as there is room for: half a number says nothing, whatever size the
  /// viewer's text has.
  Widget _whole(String text, TextStyle style) => FittedBox(
    fit: BoxFit.scaleDown,
    alignment: AlignmentDirectional.centerStart,
    child: _line(text, style),
  );

  /// Its digits are equally wide, so nothing moves as they count.
  Widget _line(String text, TextStyle style) => Text(
    text,
    style: style.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
  );
}

/// How much is there, from where the text starts. It is no place in the film, so
/// it is mirrored with the card.
class _Share extends CustomPainter {
  const _Share(
    this.share, {
    required this.played,
    required this.track,
    required this.mirrored,
  });

  final double share;
  final Color played;
  final Color track;
  final bool mirrored;

  @override
  void paint(Canvas canvas, Size size) {
    final width = size.width * share;
    canvas
      ..clipRRect(
        RRect.fromRectAndRadius(
          Offset.zero & size,
          Radius.circular(size.height / 2),
        ),
      )
      ..drawRect(Offset.zero & size, Paint()..color = track)
      ..drawRect(
        Offset(mirrored ? size.width - width : 0, 0) & Size(width, size.height),
        Paint()..color = played,
      );
  }

  @override
  bool shouldRepaint(_Share old) =>
      old.share != share ||
      old.played != played ||
      old.track != track ||
      old.mirrored != mirrored;
}
