import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart' show NfContext;

import '../../../../l10n/generated/app_localizations.dart';
import '../../application/player_ui_controller.dart' show ChromeMode;
import '../film_prompts.dart';
import '../input/player_focus.dart';
import '../view_models/next_card.dart';
import '../view_models/player_metrics.dart';
import '../view_models/player_places.dart';
import '../view_models/player_prompts.dart';
import '../view_models/player_stops.dart' show PlayerStop;
import 'ended_view.dart';
import 'near_miss.dart';
import 'placed_by_size.dart';
import 'player_fade.dart';
import 'player_look.dart';
import 'skip_chip.dart';
import 'up_next_card.dart';
import 'words_measure.dart';

/// Draws what the player asks over the picture. While there is nothing, there is
/// nothing in the tree.
///
/// The chip that skips and the card of the next episode have one place, the
/// corner at the end of the seek bar: above that while the bars are up, and in
/// the corner itself without them.
class PlayerPrompts extends StatefulWidget {
  const PlayerPrompts({
    super.key,
    required this.device,
    required this.prompts,
    required this.mode,
    required this.focus,
    this.weak = false,
  });

  final DeviceClass device;
  final FilmPrompts prompts;
  final ValueListenable<ChromeMode> mode;
  final PlayerFocus focus;

  /// See `PlayerBars.weak`.
  final bool weak;

  @override
  State<PlayerPrompts> createState() => _PlayerPromptsState();
}

class _PlayerPromptsState extends State<PlayerPrompts> {
  DeviceClass get device => widget.device;
  FilmPrompts get prompts => widget.prompts;
  ValueListenable<ChromeMode> get mode => widget.mode;
  PlayerFocus get focus => widget.focus;

  /// The chip that is there, and as long as it fades the one that was.
  ChipPrompt? _chip;

  /// How much of the controls was up while it was asked.
  ChromeMode _besideChip = ChromeMode.hidden;

  void _onChipGone() {
    if (prompts.prompt == null) setState(() => _chip = null);
  }

  @override
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: prompts, builder: _draw);

  Widget _draw(BuildContext context, Widget? _) {
    final prompt = prompts.prompt;
    // The card of the next episode comes in its place, and at once.
    if (prompt != null || !_moves(context)) {
      _chip = prompt is ChipPrompt ? prompt : null;
    }
    if (prompt == null && _chip == null) return const SizedBox.shrink();
    return PlayerLook(
      device: device,
      // No LayoutBuilder: whatever is built anew under one, such as the seconds on
      // the card, has all round it drawn anew, too. The player fills its window.
      child: Builder(
        builder: (context) {
          final metrics = PlayerMetrics(
            device: device,
            window: MediaQuery.sizeOf(context),
            safeArea: MediaQuery.viewPaddingOf(context),
            textScaler: MediaQuery.textScalerOf(context),
            colors: context.nf.colors,
          );
          return switch (prompt) {
            ChipPrompt() || null => _skip(context, metrics, _chip!),
            UpNextPrompt() => _card(context, metrics, prompt),
            EndedPrompt() => EndedView(
              metrics: metrics,
              prompt: prompt,
              focus: focus,
              onAnswer: prompts.answer,
            ),
          };
        },
      ),
    );
  }

  /// Whether the chip fades as it comes and goes, as the controls do.
  bool _moves(BuildContext context) =>
      PlayerFade.on(context, device, weak: widget.weak);

  Widget _skip(BuildContext context, PlayerMetrics metrics, ChipPrompt chip) {
    final button = MouseRegion(
      opaque: false,
      onEnter: (_) => prompts.hovered = true,
      onExit: (_) => prompts.hovered = false,
      child: SkipChip(
        metrics: metrics,
        prompt: chip,
        focus: focus,
        onSkip: () => prompts.answer(PlayerStop.skip),
        isNews: prompts.isNews,
      ),
    );
    return _corner(
      context,
      metrics,
      key: const ValueKey('chip'),
      most: BoxConstraints(maxWidth: metrics.window.width - 2 * metrics.side),
      place: (size, mode) => metrics.chipPlace(
        size,
        direction: Directionality.of(context),
        bars: mode != ChromeMode.hidden,
        discsUp: mode == ChromeMode.full,
        subtitles: metrics.roomOf(prompts.subtitles),
      ),
      // It goes from where it is, however little of the controls is left.
      stood: (mode) =>
          prompts.prompt == null ? _besideChip : _besideChip = mode,
      isButton: true,
      // Round the chip alone: over all of the picture a layer that fades once
      // made black frames on a Mac.
      child: !_moves(context)
          ? button
          : PlayerFade(
              shown: prompts.prompt != null,
              moves: true,
              isNew: true,
              onGone: _onChipGone,
              child: button,
            ),
    );
  }

  Widget _card(
    BuildContext context,
    PlayerMetrics metrics,
    UpNextPrompt prompt,
  ) {
    final form = NextCardForm(
      WidgetWords(context, metrics),
      metrics,
      prompt,
      AppLocalizations.of(context)!,
    );
    return _corner(
      context,
      metrics,
      key: const ValueKey('card'),
      most: BoxConstraints(maxWidth: form.width, maxHeight: form.most),
      place: (size, mode) => NextCardForm.placeOf(
        size,
        metrics,
        bottom: metrics.askBottom(bars: mode != ChromeMode.hidden),
        direction: Directionality.of(context),
      ),
      child: UpNextCard(
        metrics: metrics,
        form: form,
        prompt: prompt,
        countdown: prompts.countdown,
        focus: focus,
        onAnswer: prompts.answer,
      ),
    );
  }

  /// [child] where [place] has it while so much of the controls is up. It slides
  /// there as they come and go, where they fade ([PlayerFade.on]). Whoever keeps
  /// clear of it is told at once where that is.
  ///
  /// A press right below it isn't the seek bar's ([PlayerPlaces.missBelow]): it is
  /// that of [child] where that [isButton], and else nobody's.
  Widget _corner(
    BuildContext context,
    PlayerMetrics metrics, {
    required Key key,
    required BoxConstraints most,
    required Rect Function(Size size, ChromeMode mode) place,
    ChromeMode Function(ChromeMode mode)? stood,
    bool isButton = false,
    required Widget child,
  }) {
    final slides = _moves(context);
    return ValueListenableBuilder(
      key: key,
      valueListenable: mode,
      child: child,
      builder: (context, now, child) {
        final mode = stood?.call(now) ?? now;
        return TweenAnimationBuilder(
          tween: Tween<double>(end: mode == ChromeMode.hidden ? 0 : 1),
          duration: slides ? const Duration(milliseconds: 200) : Duration.zero,
          curve: Curves.easeOut,
          child: child,
          builder: (context, up, child) {
            final above = mode == ChromeMode.hidden ? ChromeMode.full : mode;
            Rect? stands, drawn;
            return PlacedBySize(
              most: most,
              place: (sizes) {
                // Nobody could see the pictures they look for a place by.
                if (prompts.dragged) return [stands = null];
                stands = place(sizes.first, mode);
                return [
                  drawn = Rect.lerp(
                    place(sizes.first, ChromeMode.hidden),
                    place(sizes.first, above),
                    up,
                  ),
                ];
              },
              onPlaced: (_) => prompts.placed(stands),
              children: [
                NearMiss(
                  below: () => drawn == null ? 0 : metrics.missBelow(drawn!),
                  isButton: isButton,
                  child: child!,
                ),
              ],
            );
          },
        );
      },
    );
  }
}
