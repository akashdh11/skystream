import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart'
    show NfContext, NfSpinner, NfSpinnerSize;

import '../view_models/player_metrics.dart';
import '../view_models/startup_model.dart';

/// What goes on between two videos, over the last picture of the one before:
/// the [StartupModel.line] beside a spinner. It takes neither the focus nor a
/// press.
class BetweenLine extends StatelessWidget {
  const BetweenLine({super.key, required this.metrics, required this.model});

  final PlayerMetrics metrics;
  final StartupModel model;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: Padding(
      padding:
          metrics.safeArea + EdgeInsets.symmetric(horizontal: metrics.side),
      child: Center(
        child: DecoratedBox(
          decoration: ShapeDecoration(
            color: metrics.sayFill,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(metrics.pill / 2),
            ),
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: metrics.pill),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: metrics.pillInset,
                vertical: metrics.pillInset / 2,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: metrics.pillInset * 0.75,
                children: [
                  NfSpinner(size: NfSpinnerSize.s, color: metrics.icon),
                  Flexible(
                    child: Semantics(
                      liveRegion: !model.counts,
                      child: Text(
                        model.line,
                        style: context.nf.typography.label.copyWith(
                          color: metrics.icon,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
