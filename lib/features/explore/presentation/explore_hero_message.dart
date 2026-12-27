/// What Explore's hero says when it has no slide (plan 3S, decision 15).
library;

import 'dart:math' as math;

import 'package:flutter/services.dart' show KeyUpEvent, LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        FocusEntry,
        FocusGroup,
        FocusGroupKind,
        NfAction,
        NfButton,
        NfButtonSize,
        NfContext,
        NfFocusRing,
        NfHero,
        NfIcons,
        NfInteractionKind,
        NfInteractive,
        NfLettersFeet,
        NfRingPlacement,
        RevealPolicy,
        tvPx;
import 'package:skystream/common/metadata/explore_feed_state.dart'
    show ExploreNoSlides;
import 'package:skystream/common/navigation/shell_insets.dart';
import 'package:skystream/common/widgets/band_sliver.dart' show heroFootOf;
import 'package:skystream/common/widgets/scaled_line_height.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The card in the hero's place while it has no slide: why, and at most one
/// button, Retry after a failure and Clear where nothing matches the filters
/// (the board's FB-Hero-Error-Card).
///
/// It fills the hero's frame, which keeps its height, so a slide that lands
/// moves no row. Off a TV it lies between the page's gutters, under the header
/// and the chips ([topInset]) and over the hero's foot; on a TV it is the hero's
/// own card.
///
/// On a TV the whole card is the hero's one stop, [stopId], with the ring round
/// it, as a slide's card is, and OK on it does what its button says; with no
/// button it is no stop. Elsewhere the button is a stop of its own.
class ExploreHeroMessage extends StatelessWidget {
  /// The card that says [why], in the hero's focus group [group].
  const ExploreHeroMessage({
    super.key,
    required this.why,
    required this.group,
    required this.topInset,
    required this.onRetry,
    required this.onClear,
    required this.onUp,
  });

  /// Why the hero has no slide.
  final ExploreNoSlides why;

  /// The id of the hero's focus group; its stop on a TV is `<group>.art`, the
  /// one a slide's card has.
  final String group;

  /// How much of the hero's top lies under the header and the chips.
  final double topInset;

  /// Retry, after a failure.
  final VoidCallback onRetry;

  /// Clear, where nothing matches the filters.
  final VoidCallback onClear;

  /// Up from the card on a TV; says whether it took the key.
  final bool Function() onUp;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final tokens = context.nf;
    final tv = tokens.device == DeviceClass.tv;
    final (icon, text, action) = switch (why) {
      ExploreNoSlides.failed => (
        NfIcons.cloudOff,
        l10n.exploreHeroFailed,
        NfAction(label: l10n.retry, icon: NfIcons.refresh, onPressed: onRetry),
      ),
      ExploreNoSlides.nothingMatches => (
        NfIcons.filter,
        l10n.exploreNothingMatches,
        NfAction(label: l10n.exploreClear, onPressed: onClear),
      ),
      ExploreNoSlides.nothingHere => (
        NfIcons.film,
        l10n.exploreNothingHere,
        null,
      ),
    };
    final frame = NfHero.artFrameOf(context);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(
        tv ? frame.radius : tokens.radii.group,
      ),
      side: BorderSide(
        color: tokens.colors.hairline,
        width: tokens.sizes.hairline,
      ),
    );
    final Widget card = DecoratedBox(
      decoration: ShapeDecoration(color: tokens.colors.surface1, shape: shape),
      child: Padding(
        // Over and under the words [_Words] has as much again, where it can.
        padding: EdgeInsets.symmetric(
          horizontal: tokens.spacing.s16,
          vertical: tokens.spacing.s8,
        ),
        child: _Words(
          icon: icon,
          danger: why == ExploreNoSlides.failed,
          text: text,
          button: action == null
              ? null
              : NfButton(
                  label: action.label,
                  icon: action.icon,
                  size: NfButtonSize.s,
                  onPressed: action.onPressed,
                  stopId: tv
                      ? null
                      : '$group.${why == ExploreNoSlides.failed ? 'retry' : 'clear'}',
                ),
        ),
      ),
    );
    if (!tv) {
      final sides = ShellInsets.sidesOf(context);
      final gutter = tokens.spacing.gutter;
      return Padding(
        padding: EdgeInsetsDirectional.fromSTEB(
          sides.start + gutter,
          topInset + tokens.spacing.s8,
          sides.end + gutter,
          heroFootOf(context),
        ),
        child: FocusGroup(
          id: group,
          kind: FocusGroupKind.band,
          entry: FocusEntry.first,
          bandReveal: const RevealPolicy.pageStart(),
          child: card,
        ),
      );
    }
    return Padding(
      padding: EdgeInsetsDirectional.symmetric(horizontal: frame.inset),
      child: action == null
          ? card
          : FocusGroup(
              id: group,
              kind: FocusGroupKind.band,
              entry: FocusEntry.first,
              bandReveal: const RevealPolicy.pageStart(),
              child: Focus(
                // Hears Up without taking focus itself, as a slide's card does.
                canRequestFocus: false,
                skipTraversal: true,
                includeSemantics: false,
                onKeyEvent: (_, event) =>
                    event is! KeyUpEvent &&
                        event.logicalKey == LogicalKeyboardKey.arrowUp &&
                        onUp()
                    ? KeyEventResult.handled
                    : KeyEventResult.ignored,
                child: NfInteractive(
                  kind: NfInteractionKind.artwork,
                  stopId: '$group.art',
                  onTap: action.onPressed,
                  semanticLabel: '$text, ${action.label}',
                  shape: shape,
                  builder: (context, state) => NfFocusRing(
                    visible: state.artworkRing,
                    shape: shape,
                    placement: NfRingPlacement.artwork,
                    // What it draws is for the eye, its button too.
                    child: ExcludeSemantics(child: ExcludeFocus(child: card)),
                  ),
                ),
              ),
            ),
    );
  }
}

/// The card's words, centred: a disc with [icon], [text] on as many lines as fit,
/// and [button] under it. The disc gives way first where the card is too low
/// for all of it with two lines, and then 8 dp of the room over and under. Where
/// it is still too low for two lines over the button and far wider than high, as
/// on a phone held sideways, or too low even for one, the button stands beside
/// the text, which then has as many lines as fit.
class _Words extends StatelessWidget {
  const _Words({
    required this.icon,
    required this.danger,
    required this.text,
    required this.button,
  });

  final IconData icon;
  final bool danger;
  final String text;
  final Widget? button;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final colors = tokens.colors, spacing = tokens.spacing;
    final style = tokens.typography.titleM;
    final disc = switch (tokens.device) {
      DeviceClass.phone => 56.0,
      DeviceClass.tablet || DeviceClass.desktop => 64.0,
      DeviceClass.tv => tvPx(96),
    };
    final button = this.button;
    final line = scaledLineHeight(MediaQuery.textScalerOf(context), style);
    // Two lines of the text, and the button and its gap under them.
    final under = button == null ? 0 : tokens.sizes.touchTarget + spacing.s16;
    final words = 2 * line + under;
    Widget said(int lines, TextAlign align) => Flexible(
      child: NfLettersFeet(
        child: Text(
          text,
          maxLines: lines,
          overflow: TextOverflow.ellipsis,
          textAlign: align,
          style: style.copyWith(color: colors.text1),
          strutStyle: lineStrut(style),
        ),
      ),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final BoxConstraints(maxHeight: all, maxWidth: wide) = constraints;
        final airy = all - 2 * spacing.s8;
        final high = airy >= words ? airy : all;
        final isLow = high < words && (wide >= 3 * high || high < line + under);
        if (button != null && isLow) {
          return Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                said(math.max(1, high ~/ line), TextAlign.start),
                SizedBox(width: spacing.s16),
                button,
              ],
            ),
          );
        }
        final over = high >= disc + spacing.s16 + words
            ? disc + spacing.s16
            : 0;
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (over > 0) ...[
                // The disc is for the eye.
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: colors.surface3,
                    shape: BoxShape.circle,
                  ),
                  child: SizedBox.square(
                    dimension: disc,
                    child: Icon(
                      icon,
                      size: disc * 0.42,
                      color: danger ? colors.dangerText : colors.text1,
                    ),
                  ),
                ),
                SizedBox(height: spacing.s16),
              ],
              said(
                math.max(1, (high - over - under) ~/ line),
                TextAlign.center,
              ),
              if (button != null) ...[SizedBox(height: spacing.s16), button],
            ],
          ),
        );
      },
    );
  }
}
