import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart';
import 'package:skystream/common/widgets/scaled_line_height.dart';
import 'package:skystream/common/widgets/text_size.dart' show textLinesOf;
import 'package:skystream/features/extensions/application/hub_controller.dart';
import 'package:skystream/features/extensions/domain/hub_status.dart';
import 'package:skystream/features/extensions/domain/hub_system.dart';
import 'package:skystream/features/extensions/presentation/hub_texts.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The line over an extension hub (EXT-STATUS; plan 6C, §4): how its
/// extensions stand, "Check for updates", and under both a bar that fills
/// while a check runs.
///
/// It is as high whatever it says, with the bar's place also when nothing runs,
/// so no row moves as a check begins or ends. It alone watches the status, so a
/// step of a check draws this line and nothing beside it. With nothing added
/// there is nothing it could say, and it leaves no empty strip.
///
/// The button is a stop from the first frame on. While a person's check runs it
/// is dim and takes no press, and keeps the focus. At a safe start there is
/// nothing to check, and no button; nor is there one without a repository, nor
/// on a TV, where it stands in the band under the line ([onCheck] is null).
///
/// A screen reader hears that a check began and what came of it: not each list
/// in between, nor how the time goes on.
class HubStatusLine extends ConsumerStatefulWidget {
  const HubStatusLine({
    super.key,
    required this.hub,
    required this.stopId,
    this.order,
    required this.width,
    this.onCheck,
  });

  final HubSystem hub;

  /// The button's stop, and its place in the page's group.
  final String stopId;
  final int? order;

  /// How wide the line is.
  final double width;

  /// Called when "Check for updates" is pressed; null for a line without the
  /// button.
  final VoidCallback? onCheck;

  @override
  ConsumerState<HubStatusLine> createState() => _HubStatusLineState();
}

class _HubStatusLineState extends ConsumerState<HubStatusLine> {
  bool _ran = false;

  /// What was said as the last check ended: read out once, by itself.
  String? _ended;

  @override
  Widget build(BuildContext context) {
    final provider = hubControllerProvider(widget.hub);
    final status = ref.watch(provider.select((hub) => hub.status));
    final isChecking = ref.watch(provider.select((hub) => hub.isChecking));
    final canCheck = ref.watch(provider.select((hub) => hub.canCheck));
    final isReading = ref.watch(provider.select((hub) => hub.hub.isReading));
    final l10n = AppLocalizations.of(context)!;
    final texts = HubTexts.of(l10n, widget.hub);
    // The words alone, so a minute that changes none of them draws nothing.
    final said = status == null
        ? null
        : ref.watch(
            hubMinuteProvider.select((now) => texts.status(status, now)),
          );
    if (status is HubSafeStart) {
      return Padding(
        padding: EdgeInsets.only(bottom: context.nf.spacing.s16),
        child: NfInfoNote(said!.text),
      );
    }
    if (status == null && !canCheck && !isReading) {
      _ran = false;
      _ended = null;
      return SizedBox(height: context.nf.spacing.s12);
    }
    final runs = status is HubChecking || status is HubUpdating;
    final whole = [?said?.text, ?said?.when].join(' · ');
    if (_ran && !runs) _ended = whole;
    if (runs) _ended = null;
    _ran = runs;

    final tokens = context.nf;
    final scaler = MediaQuery.textScalerOf(context);
    final caption = tokens.typography.caption;
    final large = tokens.typography.isLarge(scaler);
    final size = large ? NfButtonSize.m : NfButtonSize.s;
    // One under the other where the button would leave the text less than half
    // the line: at large text, and in a language of long words.
    final buttonWidth = NfButton.widthOf(
      context,
      l10n.checkForUpdates,
      style: NfButtonStyle.text,
      size: size,
    );
    final isStacked = buttonWidth > widget.width / 2;
    final hasButton = canCheck && widget.onCheck != null;
    final line = scaledLineHeight(scaler, caption);
    final lines = large && isStacked ? 3 : 2;
    final room = hasButton && !isStacked
        ? widget.width - tokens.spacing.s8 - buttonWidth
        : widget.width;
    final head = caption.merge(_headStyle(tokens, status));
    int linesOf(String text) => textLinesOf(context, text, head, room);
    // How long ago it was goes to a line of its own where the two don't fit on
    // one, and the dot between them goes.
    final isApart = switch (said) {
      (:final text, when: final age?) =>
        linesOf(whole) > 1 && linesOf(text) + linesOf(age) <= lines,
      _ => false,
    };
    final text = SizedBox(
      height: isStacked
          ? lines * line
          : math.max(lines * line, tokens.sizes.touchTarget),
      child: Align(
        alignment: isStacked
            ? AlignmentDirectional.topStart
            : AlignmentDirectional.centerStart,
        child: Semantics(
          container: true,
          liveRegion: runs || (_ended != null && whole == _ended),
          label: runs ? l10n.extHubChecking : whole,
          excludeSemantics: true,
          child: NfLettersFeet(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: said?.text, style: _headStyle(tokens, status)),
                  // In what is longer still, no line begins with the dot.
                  if (said?.when case final age?)
                    TextSpan(text: isApart ? '\n$age' : '\u{A0}· $age'),
                ],
              ),
              key: ValueKey<String>('${widget.stopId}.status'),
              style: caption.copyWith(color: tokens.colors.text2),
              strutStyle: lineStrut(caption),
              maxLines: lines,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
      ),
    );
    final button = NfButton(
      label: l10n.checkForUpdates,
      onPressed: widget.onCheck,
      style: NfButtonStyle.text,
      size: size,
      busy: isChecking,
      // The bar moves already.
      spins: false,
      stopId: widget.stopId,
      order: widget.order,
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!hasButton)
          text
        else if (isStacked) ...[
          text,
          Align(alignment: AlignmentDirectional.centerStart, child: button),
        ] else
          Row(
            children: [
              Expanded(child: text),
              SizedBox(width: tokens.spacing.s8),
              button,
            ],
          ),
        Visibility(
          key: ValueKey<String>('${widget.stopId}.bar'),
          visible: runs,
          maintainSize: true,
          maintainAnimation: true,
          maintainState: true,
          // The text says it.
          child: NfProgressBar(
            value: switch (status) {
              HubChecking(:final checked, :final total) when total > 0 =>
                checked / total,
              _ => null,
            },
          ),
        ),
        SizedBox(height: tokens.spacing.s12),
      ],
    );
  }

  static TextStyle? _headStyle(NfTokens tokens, HubStatus? status) =>
      switch (status) {
        HubNeedsPerson() || HubNotChecked() || HubWantsSignIn() => TextStyle(
          color: tokens.colors.dangerText,
          fontWeight: FontWeight.w600,
        ),
        _ => null,
      };
}
