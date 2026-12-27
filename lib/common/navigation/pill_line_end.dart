/// The end of the line on which the shell's pill lies, where a page has a pill of its
/// own: a sign or two, and after them what the page shows. Home's Refresh, Search and
/// provider and Explore's Search, Filters and source stand in it, so nothing jumps as
/// a person goes from one page to the other. And the measures of the same controls
/// where a page has them on a line of their own: under an upright phone's status bar,
/// and on a TV.
library;

import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        FormFactor,
        NavChrome,
        NfContext,
        NfPagePill,
        NfPickerPill,
        NfSizes,
        NfTokens,
        NfTopPill,
        NfTopPillStyle;
import 'package:skystream/common/navigation/landscape_pill.dart';
import 'package:skystream/common/navigation/shell_insets.dart';
import 'package:skystream/common/widgets/scaled_line_height.dart';

/// How much of a provider's name its pill shows beside a wordmark at the least, in em
/// of its text: a dozen letters.
const double _nameLeast = 7;

/// Where a page's own pill stands in a window with the shell's pill at its top (the
/// owner, 27 December 2026): at the end of that pill's line, as high as it and clear of
/// it ([beside]); or, where not even its signs have room there, at the end of the line
/// under it.
///
/// Nothing in it depends on what the pill shows, so it keeps its place as that changes.
@immutable
class PillLineEnd {
  const PillLineEnd._({
    required this.beside,
    required this.style,
    required this.end,
    required this.lineTop,
    required this.top,
    required this.height,
    required this.most,
    required this.foot,
    required this.under,
  });

  /// The place on the page of [context] of a pill with [actions] signs before what
  /// the page shows, and [after] left free between it and where the page's lines
  /// end, for something that comes after it.
  factory PillLineEnd.of(
    BuildContext context, {
    required int actions,
    double after = 0,
  }) {
    final tokens = context.nf;
    final spacing = tokens.spacing;
    final style = switch (FormFactor.of(context).navChrome) {
      NavChrome.labelledTopPill => NfTopPillStyle.labelled,
      NavChrome.landscapeTopPill => NfTopPillStyle.landscape,
      _ => NfTopPillStyle.icon,
    };
    final height = NfTopPill.heightOf(tokens, style);
    final chrome = ShellInsets.of(context).top;
    final sides = ShellInsets.sidesOf(context);
    final start = sides.start + spacing.gutter;
    final end = sides.end + spacing.gutter + after;
    final room = afterTopPill(context) - end - pillLineAirOf(context);
    final beside =
        room >=
        NfPagePill.leastWidthOf(context, actions: actions, style: style);
    // The shell's pill ends where its footprint does. The view's padding, not the
    // media's (1E Ruling 31).
    final lineTop = math.max(
      MediaQuery.viewPaddingOf(context).top,
      chrome - height,
    );
    final top = beside ? lineTop : chrome + spacing.s8;
    final foot = math.max(chrome, top + height);
    return PillLineEnd._(
      beside: beside,
      style: style,
      end: end,
      lineTop: lineTop,
      top: top,
      height: height,
      most: math.max(
        0,
        beside ? room : MediaQuery.sizeOf(context).width - start - end,
      ),
      foot: foot,
      under: foot + spacing.s8,
    );
  }

  /// Whether the pill stands beside the shell's.
  final bool beside;

  /// The style of the shell's pill, whose sizes the page's has.
  final NfTopPillStyle style;

  /// How far in from the window's end the pill ends: where the page's own lines do,
  /// or before what comes after it there.
  final double end;

  /// How far down the page the line of the shell's pill starts.
  final double lineTop;

  /// How far down the page the pill starts, how high it is, and how wide it may be.
  final double top;
  final double height;
  final double most;

  /// How far down the page both pills reach, and where the page's next line starts.
  final double foot;
  final double under;
}

/// How high a line of a page's controls is that stand in no pill of the page's: the
/// picker's box, an S button's and a line of body text, whichever is most, fixed by the
/// layout and never by what it holds. A phone and a tablet put each control in a 48 dp
/// tap target; a desktop and a TV draw them at their heights.
double controlsLineOf(BuildContext context) {
  final tokens = context.nf;
  final sizes = tokens.sizes;
  return [
    if (_targeted(tokens)) sizes.touchTarget,
    sizes.buttonM,
    sizes.buttonS,
    scaledLineHeight(MediaQuery.textScalerOf(context), tokens.typography.body),
  ].reduce(math.max);
}

/// The room between a disc and the pill after it as they are laid out: 8 dp on a phone
/// and 12 on a desktop from the disc's own edge, whose box reaches out of it, and on a
/// TV, where it doesn't, the TV's own.
double controlsGapOf(BuildContext context) {
  final tokens = context.nf;
  final spacing = tokens.spacing;
  return switch (tokens.device) {
    DeviceClass.phone => spacing.s8 - _reachOf(tokens.sizes),
    DeviceClass.tablet ||
    DeviceClass.desktop => spacing.s12 - _reachOf(tokens.sizes),
    DeviceClass.tv => spacing.tvControlGap,
  };
}

/// How wide so many [discs] are before the pill, with the room to it: Refresh, and on a
/// TV Search after it, as far apart as from the pill. The first counts on a desktop from
/// its own edge and not from its box's.
double controlsDiscsOf(BuildContext context, {int discs = 1}) {
  if (discs == 0) return 0;
  final tokens = context.nf;
  final sizes = tokens.sizes;
  final box = tokens.device == DeviceClass.tv
      ? sizes.buttonM
      : math.max(sizes.touchTarget, sizes.buttonM);
  return discs * (box + controlsGapOf(context)) -
      (tokens.device == DeviceClass.desktop ? _reachOf(sizes) : 0);
}

/// The least that so many [discs] and the provider's pill of Home need for the pill to
/// tell what it names.
double controlsLeastOf(BuildContext context, {int discs = 1}) =>
    controlsDiscsOf(context, discs: discs) +
    NfPickerPill.widthOf(context, '') +
    _nameLeast *
        MediaQuery.textScalerOf(context)
            .scale(context.nf.typography.buttonM.fontSize!);

/// How far a disc's tap target reaches out of it.
double _reachOf(NfSizes sizes) => (sizes.touchTarget - sizes.buttonM) / 2;

/// Whether the kit puts the device's controls in a tap target of 48 dp.
bool _targeted(NfTokens tokens) =>
    tokens.device == DeviceClass.phone || tokens.device == DeviceClass.tablet;
