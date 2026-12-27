import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart'
    show
        ArtworkKind,
        NfArtwork,
        NfIcons,
        NfInteractionKind,
        NfInteractionState,
        NfInteractive;

import '../../../../common/l10n/own_direction.dart';
import '../../../../l10n/generated/app_localizations.dart';
import '../input/player_focus.dart';
import '../player_keys.dart';
import '../view_models/next_card.dart';
import '../view_models/player_metrics.dart';
import '../view_models/player_prompts.dart';
import '../view_models/player_stops.dart' show PlayerStop;
import 'player_bar_button.dart' show FaceBorder;
import 'timed_ground.dart';

/// The next episode, in the corner where the chip that skips stands too. While it
/// is about to start by itself, "Play now" fills from the start of its line, and
/// is full when it does.
class UpNextCard extends StatelessWidget {
  const UpNextCard({
    super.key,
    required this.metrics,
    required this.form,
    required this.prompt,
    required this.countdown,
    required this.focus,
    required this.onAnswer,
  });

  final PlayerMetrics metrics;

  /// How much of it is drawn in the room there is.
  final NextCardForm form;
  final UpNextPrompt prompt;

  /// The seconds that are left, or null where it starts only when asked to.
  final ValueListenable<int>? countdown;
  final PlayerFocus focus;
  final void Function(PlayerStop answer) onAnswer;

  bool get _tv => metrics.device == DeviceClass.tv;

  double get _reach => metrics.nextReach;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final inset = metrics.nextInset;
    final still = prompt.still;
    return Semantics(
      container: true,
      explicitChildNodes: true,
      liveRegion: true,
      label: prompt.spoken(l10n),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minWidth: form.width,
          maxWidth: form.width,
          maxHeight: form.most,
        ),
        child: DecoratedBox(
          key: PlayerKeys.upNextCard,
          decoration: BoxDecoration(
            color: metrics.nextCard,
            borderRadius: BorderRadius.circular(metrics.nextRadius),
          ),
          child: Padding(
            padding: EdgeInsets.fromLTRB(inset, inset, inset, inset - _reach),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Flexible(
                  child: SingleChildScrollView(
                    // Where the words have no room, this gives its own up too.
                    padding: EdgeInsets.only(bottom: inset - _reach),
                    child: Row(
                      spacing: inset,
                      children: [
                        if (still != null && !form.picture.isEmpty)
                          SizedBox.fromSize(
                            size: form.picture,
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: NfArtwork.expand(
                                url: still,
                                kind: ArtworkKind.still,
                              ),
                            ),
                          ),
                        Expanded(child: _words(context, l10n)),
                      ],
                    ),
                  ),
                ),
                _answers(l10n),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _words(BuildContext context, AppLocalizations l10n) {
    final (picture: _, :count, :facts, :titleLines, answersBeside: _) =
        form.says;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: metrics.nextLine,
      children: [
        // The card's name says it already, and the seconds would be read out one
        // by one.
        if (count)
          ExcludeSemantics(
            // Of one size, or each second would lay the card out anew.
            child: SizedBox(
              width: double.infinity,
              height: form.countHeight,
              child: _timed((left) => _count(l10n, left)),
            ),
          ),
        ExcludeSemantics(
          child: Text(
            inOwnDirection(context, prompt.title),
            style: metrics.nextTitle,
            maxLines: titleLines,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (prompt.facts case final said? when facts)
          Semantics(
            label: prompt.passes == null ? prompt.length : null,
            excludeSemantics: true,
            child: Text(
              said,
              style: metrics.small,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
    );
  }

  Widget _count(AppLocalizations l10n, int? left) => Text(
    prompt.countText(l10n, left),
    // The digits are equally wide, so the words stand still.
    style: metrics.nextCount,
    maxLines: NextCardForm.countLines,
  );

  /// What [draw] draws with the seconds that are left: it alone is drawn anew with
  /// each of them.
  Widget _timed(Widget Function(int? left) draw) => switch (countdown) {
    null => draw(null),
    final countdown => RepaintBoundary(
      child: ValueListenableBuilder(
        valueListenable: countdown,
        builder: (context, left, _) => draw(left),
      ),
    ),
  };

  Widget _answers(AppLocalizations l10n) {
    final answers = prompt.answers;
    if (form.says.answersBeside) {
      return Row(
        spacing: metrics.nextBetween,
        children: [
          for (final (index, answer) in answers.indexed)
            Expanded(
              flex: (form.answers[index] * 100).round(),
              child: _answer(answer, l10n),
            ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: metrics.nextPiled - 2 * _reach,
      children: [for (final answer in answers) _answer(answer, l10n)],
    );
  }

  Widget _answer(PlayerStop answer, AppLocalizations l10n) {
    final reach = EdgeInsets.symmetric(vertical: _reach);
    return NfInteractive(
      // On a TV it has no room to grow on the card.
      kind: _tv ? NfInteractionKind.row : NfInteractionKind.control,
      transport: true,
      shape: FaceBorder(reach),
      focusNode: focus.node(answer),
      // On its white the layer of the mouse and of a press shows as black alone.
      layerColor: answer == PlayerStop.playNext && !_tv
          ? metrics.focusGlyph
          : null,
      onTap: () => onAnswer(answer),
      semanticLabel: prompt.label(answer, l10n),
      builder: (context, state) => Padding(
        padding: reach,
        child: SizedBox(
          height: metrics.nextAnswer,
          child: answer == PlayerStop.playNext
              ? _timed(
                  (left) => _face(context, state, answer, l10n, left: left),
                )
              : _face(context, state, answer, l10n),
        ),
      ),
    );
  }

  /// On a TV only the one with the focus is white, and the other is dark.
  Widget _face(
    BuildContext context,
    NfInteractionState state,
    PlayerStop answer,
    AppLocalizations l10n, {
    int? left,
  }) {
    final plays = answer == PlayerStop.playNext;
    final lit = state.tvFocus || (_tv && state.keyboardFocus);
    final isLight = lit || (plays && !_tv);
    final full = !isLight
        ? plays
              ? metrics.nextGoneQuiet
              : metrics.nextQuiet
        : lit && (state.pressed || state.okHeld)
        ? metrics.colors.whitePressed
        : metrics.nextGone;
    final ink = isLight ? metrics.focusGlyph : metrics.icon;
    return CustomPaint(
      painter: TimedGround(
        share: left == null ? 1 : 1 - left / UpNextPrompt.seconds,
        light: full,
        dark: isLight ? metrics.nextToCome : metrics.nextQuiet,
        direction: Directionality.of(context),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: metrics.nextAnswerInset),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          spacing: metrics.nextAnswerGap,
          children: [
            if (plays)
              Icon(NfIcons.play, size: metrics.nextAnswerGlyph, color: ink),
            Flexible(
              // The button says it.
              child: ExcludeSemantics(
                child: Text(
                  prompt.label(answer, l10n),
                  style: metrics.nextLabel.copyWith(color: ink),
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
