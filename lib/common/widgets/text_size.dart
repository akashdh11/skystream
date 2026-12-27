/// How much room a text and a button take, for a part of the page that keeps its
/// place before it is known what comes there.
library;

import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart'
    show DeviceClass, NfButtonSize, NfContext;
import 'package:skystream/common/widgets/scaled_line_height.dart';

/// How high a button of [size] lies in the page: on a touch screen its target.
double buttonHeightOf(
  BuildContext context, [
  NfButtonSize size = NfButtonSize.s,
]) {
  final tokens = context.nf;
  final (height, label) = switch (size) {
    NfButtonSize.s => (tokens.sizes.buttonS, tokens.typography.buttonS),
    NfButtonSize.m => (tokens.sizes.buttonM, tokens.typography.buttonM),
    NfButtonSize.l => (tokens.sizes.buttonL, tokens.typography.buttonL),
  };
  final button = math.max(
    height,
    scaledLineHeight(MediaQuery.textScalerOf(context), label),
  );
  return switch (tokens.device) {
    DeviceClass.phone ||
    DeviceClass.tablet => math.max(button, tokens.sizes.touchTarget),
    DeviceClass.desktop || DeviceClass.tv => button,
  };
}

TextPainter _painterOf(
  BuildContext context,
  String text,
  TextStyle style,
  double width, {
  TextScaler? scaler,
  int? lines,
}) => TextPainter(
  text: TextSpan(
    text: text,
    style: DefaultTextStyle.of(context).style.merge(
      MediaQuery.boldTextOf(context)
          ? style.copyWith(fontWeight: FontWeight.bold)
          : style,
    ),
  ),
  textDirection: Directionality.of(context),
  textScaler: scaler ?? MediaQuery.textScalerOf(context),
  maxLines: lines,
  locale: Localizations.maybeLocaleOf(context),
)..layout(maxWidth: width);

/// How large [text] is, set in [style] and at most [width] wide.
Size textSizeOf(
  BuildContext context,
  String text,
  TextStyle style, [
  double width = double.infinity,
]) {
  final painter = _painterOf(context, text, style, width);
  final size = Size(painter.width.ceilToDouble(), painter.height);
  painter.dispose();
  return size;
}

/// How many lines [text] has, set in [style] and at most [width] wide. It grows
/// by [scaler], else with the person's text size.
int textLinesOf(
  BuildContext context,
  String text,
  TextStyle style,
  double width, {
  TextScaler? scaler,
}) {
  final painter = _painterOf(context, text, style, width, scaler: scaler);
  final lines = painter.computeLineMetrics().length;
  painter.dispose();
  return lines;
}

/// How high [text] is, set in [style], at most [width] wide and at most [lines]
/// lines long. It grows by [scaler], else with the person's text size.
double textHeightOf(
  BuildContext context,
  String text,
  TextStyle style,
  double width, {
  required int lines,
  TextScaler? scaler,
}) {
  final painter = _painterOf(
    context,
    text,
    style,
    width,
    scaler: scaler,
    lines: lines,
  );
  final height = painter.height;
  painter.dispose();
  return height;
}
