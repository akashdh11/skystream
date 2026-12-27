import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart'
    show
        FocusGroup,
        FocusGroupKind,
        NfContext,
        NfFace,
        NfFaceLook,
        NfFocusRing,
        NfIcons,
        NfInteractionKind,
        NfInteractionState,
        NfInteractive,
        NfRingPlacement;
import 'package:skystream/features/profiles/presentation/profile_words.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The pictures that a profile can have, to choose one of: all of them in one
/// line where there is room, else in two.
///
/// The [chosen] one has a tick, and the ring that the drawing p4 gives it. While
/// keys steer, the ring is where the focus is, as everywhere.
class FaceChoice extends StatelessWidget {
  const FaceChoice({super.key, required this.chosen, required this.onChosen});

  final NfFaceLook chosen;
  final ValueChanged<NfFaceLook> onChosen;

  /// From how much room on all eight stand in one line.
  static const double _roomForAll = 440;
  static const double _largest = 64;

  @override
  Widget build(BuildContext context) => FocusGroup(
    id: 'profile.faces',
    kind: FocusGroupKind.grid,
    child: LayoutBuilder(
      builder: (context, box) {
        const all = NfFaceLook.values;
        final gap = context.nf.spacing.s16;
        final inLine = box.maxWidth >= _roomForAll
            ? all.length
            : all.length ~/ 2;
        final side = ((box.maxWidth - (inLine - 1) * gap) / inLine).clamp(
          0.0,
          _largest,
        );
        return Column(
          spacing: gap,
          children: [
            for (var from = 0; from < all.length; from += inLine)
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  for (final look in all.skip(from).take(inLine))
                    _face(context, look, side),
                ],
              ),
          ],
        );
      },
    ),
  );

  Widget _face(BuildContext context, NfFaceLook look, double side) =>
      NfInteractive(
        kind: NfInteractionKind.artwork,
        shape: const CircleBorder(),
        stopId: 'profile.face-${look.name}',
        order: look.index,
        autofocus: look == chosen,
        selected: look == chosen,
        semanticLabel: faceNameOf(AppLocalizations.of(context)!, look),
        onTap: () => onChosen(look),
        builder: (context, state) => ExcludeSemantics(
          child: NfFocusRing(
            visible: _hasRing(state, look),
            shape: const CircleBorder(),
            placement: NfRingPlacement.artwork,
            child: Stack(
              children: [
                NfFace(look, size: side),
                if (look == chosen)
                  PositionedDirectional(
                    end: 0,
                    bottom: 0,
                    child: _tick(context, side / 3),
                  ),
              ],
            ),
          ),
        ),
      );

  bool _hasRing(NfInteractionState state, NfFaceLook look) =>
      state.focusVisible || state.television
      ? state.artworkRing
      : look == chosen;

  Widget _tick(BuildContext context, double side) {
    final colors = context.nf.colors;
    return SizedBox.square(
      dimension: side,
      child: DecoratedBox(
        decoration: BoxDecoration(shape: BoxShape.circle, color: colors.text1),
        child: Icon(NfIcons.check, size: side * 0.75, color: colors.onWhite1),
      ),
    );
  }
}
