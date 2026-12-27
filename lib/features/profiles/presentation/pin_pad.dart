import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart'
    show
        FocusGroup,
        FocusGroupKind,
        NfContext,
        NfIcons,
        NfInteractionKind,
        NfInteractionState,
        NfInteractive;
import 'package:sky_data/sky_data.dart' show kPinLength;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The keys for a PIN, as a phone has them: 1 to 9, 0, and one that takes the
/// last digit back. A finger, a pointer and a remote press them.
///
/// They stand from left to right in every language, as on every telephone.
class PinPad extends StatelessWidget {
  const PinPad({
    super.key,
    required this.onDigit,
    required this.onDelete,
    required this.side,
    this.isOff = false,
    this.onEdge,
  });

  final ValueChanged<String> onDigit;
  final VoidCallback onDelete;

  /// How wide and high a key is.
  final double side;

  /// Whether nothing can be typed now. The keys keep the focus all the same, so
  /// that a remote stands where it stood when they are back.
  final bool isOff;

  /// Takes the press that leaves the keys at their left side ([FocusGroup.onEdge]).
  final bool Function(TraversalDirection direction)? onEdge;

  static const List<List<String>> _rows = [
    ['1', '2', '3'],
    ['4', '5', '6'],
    ['7', '8', '9'],
    ['', '0', _delete],
  ];
  static const String _delete = 'delete';

  /// How high it is with keys of [side].
  static double heightOf(BuildContext context, double side) =>
      _rows.length * side + (_rows.length - 1) * context.nf.spacing.s16;

  @override
  Widget build(BuildContext context) {
    final spacing = context.nf.spacing;
    return Directionality(
      textDirection: TextDirection.ltr,
      child: FocusGroup(
        id: 'pin.keys',
        kind: FocusGroupKind.grid,
        onEdge: onEdge,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: spacing.s16,
          children: [
            for (final row in _rows)
              Row(
                mainAxisSize: MainAxisSize.min,
                spacing: spacing.s24,
                children: [
                  for (final key in row)
                    if (key.isEmpty)
                      SizedBox.square(dimension: side)
                    else
                      _key(context, key),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _key(BuildContext context, String key) {
    final isDelete = key == _delete;
    return NfInteractive(
      kind: NfInteractionKind.control,
      shape: const CircleBorder(),
      stopId: 'pin.$key',
      autofocus: key == '1',
      off: isOff,
      semanticLabel: isDelete
          ? AppLocalizations.of(context)!.profilePinDelete
          : key,
      onTap: isOff ? null : () => isDelete ? onDelete() : onDigit(key),
      builder: (context, state) => _face(context, state, key),
    );
  }

  Widget _face(BuildContext context, NfInteractionState state, String key) {
    final tokens = context.nf;
    final colors = tokens.colors;
    final isDelete = key == _delete;
    final content = state.tvFocus ? state.tvContent(colors) : colors.text1;
    final ink = isOff
        ? content.withValues(alpha: tokens.states.disabledContent)
        : content;
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: side,
        child: DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: state.tvFocus
                ? state.tvFill(colors)
                : isDelete
                ? null
                : colors.surface3,
          ),
          child: Center(
            child: isDelete
                ? Icon(NfIcons.backspace, size: side / 3, color: ink)
                // A key is as large as it is: its digit doesn't grow with the
                // device's text, it is large already.
                : Text(
                    key,
                    textScaler: TextScaler.noScaling,
                    style: tokens.typography.titleL.copyWith(color: ink),
                  ),
          ),
        ),
      ),
    );
  }
}

/// How many digits of a PIN are typed: a dot for each.
class PinDots extends StatelessWidget {
  const PinDots(this.count, {super.key});

  final int count;

  @override
  Widget build(BuildContext context) {
    final nf = context.nf;
    return Semantics(
      container: true,
      liveRegion: true,
      label: AppLocalizations.of(context)!.profilePinDigits(count, kPinLength),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: nf.spacing.s16,
        children: [
          for (var i = 0; i < kPinLength; i++)
            SizedBox.square(
              dimension: nf.spacing.s16,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: i < count ? nf.colors.text1 : nf.colors.surface4,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
