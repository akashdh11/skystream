import 'package:flutter/widgets.dart';

import '../../../../common/l10n/own_direction.dart';
import '../../../../common/widgets/scaled_line_height.dart' show lineStrut;
import '../view_models/player_bar.dart' show PlayerHeading;
import '../view_models/player_metrics.dart';
import 'player_page_name.dart';

/// Back and what plays, in [PlayerMetrics.titleBand]: the title, and below it the
/// episode. A film has the title alone, in the middle of the band.
class PlayerTitleBand extends StatelessWidget {
  const PlayerTitleBand({
    super.key,
    required this.metrics,
    required this.heading,
    this.back,
  });

  final PlayerMetrics metrics;

  final PlayerHeading heading;

  /// The round Back button, or null in a TV's layout, which has none.
  final Widget? back;

  @override
  Widget build(BuildContext context) {
    final (:title, :rest) = heading;
    String own(String text) => inOwnDirection(context, text);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: metrics.backGap,
      children: [
        if (back case final back?)
          Padding(
            padding: EdgeInsets.only(top: metrics.backInset),
            child: Align(
              alignment: Alignment.topCenter,
              child: SizedBox.square(dimension: metrics.button, child: back),
            ),
          ),
        Expanded(
          // A press on the words is for what is behind them.
          child: IgnorePointer(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: metrics.titleGap,
              children: [
                PlayerPageName(
                  [title, ?rest].join(' · '),
                  child: _line(own(title), metrics.title),
                ),
                if (rest != null)
                  // The page's name says it.
                  ExcludeSemantics(child: _line(own(rest), metrics.episode)),
              ],
            ),
          ),
        ),
      ],
    );
  }

  static Widget _line(String text, TextStyle style) => Text(
    text,
    style: style,
    // Letters of another font would make the line higher, and the name move.
    strutStyle: lineStrut(style),
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
  );
}
