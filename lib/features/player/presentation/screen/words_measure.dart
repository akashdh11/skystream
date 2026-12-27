import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../view_models/next_card.dart' show WordsMeasure;
import '../view_models/player_metrics.dart';

/// Words as the app's own window writes them where this [context] is.
final class WidgetWords implements WordsMeasure {
  const WidgetWords(this.context, this.metrics);

  final BuildContext context;
  final PlayerMetrics metrics;

  @override
  Size text(
    String text,
    TextStyle style, {
    required double width,
    int lines = 1,
  }) {
    final all = DefaultTextStyle.of(context).style.merge(style);
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: MediaQuery.boldTextOf(context)
            ? all.copyWith(fontWeight: FontWeight.bold)
            : all,
      ),
      textDirection: Directionality.of(context),
      textScaler: metrics.textScaler,
      locale: Localizations.maybeLocaleOf(context),
      maxLines: lines,
      ellipsis: '…',
    )..layout(maxWidth: math.max(0, width));
    final size = Size(
      painter.width.ceilToDouble(),
      painter.height.ceilToDouble(),
    );
    painter.dispose();
    return size;
  }

  /// The room that [text] takes on one line, with a dp to spare for rounding.
  double room(String text, TextStyle style) =>
      this.text(text, style, width: double.infinity).width + 1;
}
