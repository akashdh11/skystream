import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:nightfall/nightfall.dart'
    show NfButton, NfButtonSize, NfButtonStyle, NfIcons, nfCaps;

import '../../../../common/l10n/own_direction.dart';
import '../../../../l10n/generated/app_localizations.dart';
import '../input/player_focus.dart';
import '../player_keys.dart';
import '../view_models/player_metrics.dart';
import '../view_models/player_prompts.dart';
import '../view_models/player_stops.dart' show PlayerStop;

/// What is over the last picture once the film has ended and nothing follows by
/// itself.
class EndedView extends StatelessWidget {
  const EndedView({
    super.key,
    required this.metrics,
    required this.prompt,
    required this.focus,
    required this.onAnswer,
  });

  final PlayerMetrics metrics;
  final EndedPrompt prompt;
  final PlayerFocus focus;
  final void Function(PlayerStop answer) onAnswer;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final EndedPrompt(:above, :said, :answers) = prompt;
    return ColoredBox(
      key: PlayerKeys.endedCard,
      color: metrics.page,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: metrics.side),
        child: Center(
          // Large type on a small screen: then it scrolls.
          child: SingleChildScrollView(
            padding: EdgeInsets.only(
              top: metrics.safeArea.top + metrics.cardInset,
              bottom: metrics.safeArea.bottom + metrics.cardInset,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (above != null)
                  Text(
                    inOwnDirection(context, nfCaps(above)),
                    semanticsLabel: above,
                    style: metrics.smallOverPicture.copyWith(
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8,
                    ),
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                Padding(
                  padding: EdgeInsets.only(top: metrics.cardInset / 2),
                  child: Semantics(
                    container: true,
                    header: true,
                    headingLevel: 1,
                    liveRegion: true,
                    child: Text(
                      said,
                      style: metrics.endedTitle,
                      textAlign: TextAlign.center,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                SizedBox(height: metrics.cardInset * 2),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: metrics.cardInset,
                  runSpacing: metrics.cardInset,
                  children: [
                    for (final answer in answers)
                      NfButton(
                        label: prompt.label(answer, l10n),
                        icon: switch (answer) {
                          PlayerStop.playNext => Icons.skip_next_outlined,
                          PlayerStop.startAgain => Icons.replay_outlined,
                          _ => NfIcons.close,
                        },
                        style: answer == answers.first
                            ? NfButtonStyle.filled
                            : NfButtonStyle.tonal,
                        size: NfButtonSize.l,
                        focusNode: focus.node(answer),
                        onPressed: () => onAnswer(answer),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
