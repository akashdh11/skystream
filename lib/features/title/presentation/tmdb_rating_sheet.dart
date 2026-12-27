/// Somebody's rating of a title at TMDB (batch 2, part B): ten stars, and what is made
/// of them.
library;

import 'dart:math' as math;

import 'package:flutter/services.dart'
    show KeyEvent, KeyUpEvent, LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart'
    show
        NfAlertAction,
        NfAlertRole,
        NfContext,
        NfForm,
        NfIcons,
        NfInteractionKind,
        NfInteractive,
        OverlayIntent,
        showNfAdaptive;
import 'package:skystream/common/l10n/own_direction.dart' show inOwnDirection;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// How many stars there are.
const int _most = 10;

/// What came of [showTmdbRating].
sealed class TmdbRatingPicked {
  const TmdbRatingPicked();
}

/// The title gets [stars], from 1 to 10.
final class TmdbStarsPicked extends TmdbRatingPicked {
  const TmdbStarsPicked(this.stars);

  final int stars;
}

/// Its rating goes.
final class TmdbRatingTakenBack extends TmdbRatingPicked {
  const TmdbRatingTakenBack();
}

/// Asks for a rating of the title called [name], which has [rating], or null for none. It
/// completes with null when the person leaves it as it is.
Future<TmdbRatingPicked?> showTmdbRating(
  BuildContext context, {
  required String name,
  required double? rating,
}) => showNfAdaptive<TmdbRatingPicked>(
  context,
  intent: OverlayIntent.form,
  title: AppLocalizations.of(context)!.tmdbRate,
  subtitle: inOwnDirection(context, name),
  builder: (_) => _RatingForm(rating),
);

class _RatingForm extends StatefulWidget {
  const _RatingForm(this.rating);

  /// What the title has.
  final double? rating;

  @override
  State<_RatingForm> createState() => _RatingFormState();
}

class _RatingFormState extends State<_RatingForm> {
  /// What was picked here, or null while nothing was.
  int? _picked;

  /// How many stars are filled. TMDB's own site rates by halves, too.
  int get _stars => _picked ?? widget.rating?.floor() ?? 0;

  /// What is picked, as a large figure.
  String get _figure => switch (_picked ?? widget.rating) {
    null => '–',
    final int stars => '$stars',
    final num rating when rating == rating.roundToDouble() =>
      '${rating.round()}',
    final num rating => rating.toStringAsFixed(1),
  };

  void _save() {
    final picked = _picked;
    NfForm.close(
      context,
      picked == null || picked == widget.rating
          ? null
          : TmdbStarsPicked(picked),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final tokens = context.nf;
    return NfForm(
      fields: [
        // The stars say it to a screen reader.
        ExcludeSemantics(
          child: Text(
            _figure,
            textAlign: TextAlign.center,
            style: tokens.typography.titleL.copyWith(
              color: tokens.colors.text1,
            ),
          ),
        ),
        TmdbStars(
          stars: _stars,
          onChanged: (stars) => setState(() => _picked = stars),
          onDone: _picked == null ? null : _save,
        ),
      ],
      actions: [
        if (widget.rating == null)
          NfAlertAction(
            id: 'cancel',
            label: l10n.cancel,
            onPressed: () => NfForm.close(context),
          )
        else
          NfAlertAction(
            id: 'remove',
            label: l10n.tmdbRatingRemove,
            onPressed: () => NfForm.close(context, const TmdbRatingTakenBack()),
          ),
        NfAlertAction(
          id: 'save',
          label: l10n.save,
          role: NfAlertRole.main,
          onPressed: _stars == 0 ? null : _save,
        ),
      ],
    );
  }
}

/// Ten stars in a row, of which [stars] are filled.
///
/// A tap on a star fills it and those before it, and so does a finger or a pointer that is
/// drawn over them. With keys the row is one stop: ← and → take a star away and add one,
/// Home and End go to its ends, and OK or Enter is [onDone]. Right to left all of it is
/// mirrored. To a screen reader it is a slider.
class TmdbStars extends StatelessWidget {
  const TmdbStars({
    super.key,
    required this.stars,
    required this.onChanged,
    this.onDone,
  });

  /// From 0, for none yet, to 10.
  final int stars;

  final ValueChanged<int> onChanged;
  final VoidCallback? onDone;

  /// How large a star is at most.
  static const double _largest = 40;

  void _set(int to) {
    final held = to.clamp(1, _most);
    if (held != stars) onChanged(held);
  }

  KeyEventResult _keyed(KeyEvent event, {required bool isLtr}) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final on = isLtr ? 1 : -1;
    final to = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowRight => stars + on,
      LogicalKeyboardKey.arrowLeft => stars - on,
      LogicalKeyboardKey.home => 1,
      LogicalKeyboardKey.end => _most,
      _ => null,
    };
    if (to == null) return KeyEventResult.ignored;
    _set(to);
    // Used at the ends too: an arrow never leaves the row.
    return KeyEventResult.handled;
  }

  /// [child] with every tap and every sideways drag on it going to [at]. This lies over
  /// the row: the kit's control takes each press on itself, and one there is [onDone].
  Widget _touched(ValueChanged<Offset> at, {required Widget child}) => Stack(
    fit: StackFit.passthrough,
    children: [
      child,
      Positioned.fill(
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onTapUp: (it) => at(it.localPosition),
            onHorizontalDragStart: (it) => at(it.localPosition),
            onHorizontalDragUpdate: (it) => at(it.localPosition),
          ),
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final tokens = context.nf;
    final isLtr = Directionality.of(context) == TextDirection.ltr;
    return LayoutBuilder(
      builder: (context, box) {
        final width = math.min(_largest, box.maxWidth / _most);
        void at(Offset place) {
          final from = isLtr ? place.dx : width * _most - place.dx;
          _set((from / width).floor() + 1);
        }

        return Align(
          heightFactor: 1,
          child: SizedBox(
            width: width * _most,
            child: Focus(
              // It only hears the row's keys.
              canRequestFocus: false,
              skipTraversal: true,
              includeSemantics: false,
              onKeyEvent: (_, event) => _keyed(event, isLtr: isLtr),
              child: _touched(
                at,
                child: NfInteractive(
                  kind: NfInteractionKind.row,
                  onTap: onDone,
                  semanticLabel: l10n.tmdbRate,
                  adjustable: (
                    value: l10n.tmdbStars(stars),
                    increased: stars < _most ? l10n.tmdbStars(stars + 1) : null,
                    decreased: stars > 1 ? l10n.tmdbStars(stars - 1) : null,
                    onIncrease: stars < _most ? () => _set(stars + 1) : null,
                    onDecrease: stars > 1 ? () => _set(stars - 1) : null,
                  ),
                  autofocus: true,
                  stopId: 'form.stars',
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(tokens.radii.card),
                  ),
                  builder: (context, state) {
                    final colors = tokens.colors;
                    final full = state.tvFocus
                        ? state.tvContent(colors)
                        : colors.text1;
                    final empty = state.tvFocus
                        ? full.withValues(alpha: 0.24)
                        : colors.text1.withValues(alpha: 0.24);
                    return DecoratedBox(
                      decoration: BoxDecoration(
                        color: state.tvFocus ? state.tvFill(colors) : null,
                        borderRadius: BorderRadius.circular(tokens.radii.card),
                      ),
                      child: ExcludeSemantics(
                        child: SizedBox(
                          height: math.max(width, tokens.sizes.touchTarget),
                          child: Row(
                            children: [
                              for (var star = 1; star <= _most; star++)
                                Expanded(
                                  child: Icon(
                                    NfIcons.starFilled,
                                    size: width * 0.8,
                                    color: star <= stars ? full : empty,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
