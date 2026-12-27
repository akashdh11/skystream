import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        FocusGroup,
        FocusGroupKind,
        NfContext,
        NfFace,
        NfFaceLook,
        NfIcons,
        NfInteractionKind,
        NfInteractionState,
        NfInteractive,
        NfMotion,
        NfOverArt,
        NfOwnWay,
        NfWholeWords;
import 'package:sky_data/sky_data.dart' show Profile;
import 'package:skystream/features/profiles/presentation/profile_words.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// The profiles as their pictures with their names under them, and one more
/// tile that makes another (drawings p1 and p2): as many in a line as there is
/// room for, in the middle of it.
///
/// On a TV the one with the focus is larger, and its name stands in a white pill.
class ProfileFaces extends StatelessWidget {
  const ProfileFaces({
    super.key,
    required this.group,
    required this.profiles,
    required this.onPressed,
    this.onAdd,
    this.focusedId,
    this.isEditing = false,
  });

  /// The id of its focus group, with which its stops' ids begin.
  final String group;

  final List<Profile> profiles;
  final ValueChanged<Profile> onPressed;

  /// Makes another, or null where there is no room for one.
  final VoidCallback? onAdd;

  /// The profile that has the focus at first, or null to leave it alone.
  final String? focusedId;

  /// Whether a press changes a profile, and doesn't open it: a pencil lies on
  /// each picture then.
  final bool isEditing;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final tokens = context.nf;
    final spacing = tokens.spacing;
    return FocusGroup(
      id: group,
      kind: FocusGroupKind.grid,
      child: Wrap(
        alignment: WrapAlignment.center,
        spacing: spacing.s16,
        runSpacing: spacing.s24,
        children: [
          for (final (i, profile) in profiles.indexed)
            _Tile(
              key: ValueKey('$group.${profile.id}'),
              stopId: '$group.${profile.id}',
              order: i,
              autofocus: profile.id == focusedId,
              name: profileNameOf(l10n, profile),
              says: profile.hasPin
                  ? l10n.profileLocked(profileNameOf(l10n, profile))
                  : null,
              hasLock: profile.hasPin,
              isEditing: isEditing,
              onPressed: () => onPressed(profile),
              look: NfFaceLook.named(profile.picture),
            ),
          if (onAdd case final onAdd?)
            _Tile(
              key: ValueKey('$group.add'),
              stopId: '$group.add',
              order: profiles.length,
              name: l10n.profileAdd,
              onPressed: onAdd,
            ),
        ],
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    super.key,
    required this.stopId,
    required this.order,
    this.autofocus = false,
    required this.name,
    this.says,
    this.hasLock = false,
    this.isEditing = false,
    required this.onPressed,
    this.look,
  });

  final String stopId;
  final int order;
  final bool autofocus;
  final String name;

  /// What a screen reader says in place of [name], or null for that.
  final String? says;

  final bool hasLock;
  final bool isEditing;
  final VoidCallback onPressed;

  /// The picture, or null for the tile that makes another profile.
  final NfFaceLook? look;

  /// How much larger the picture gets on a TV, beside what the whole tile grows
  /// by there.
  static const double _tvGrowth = 1.15;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final spacing = tokens.spacing;
    final size = switch (tokens.device) {
      DeviceClass.phone || DeviceClass.tv => 104.0,
      DeviceClass.tablet || DeviceClass.desktop => 120.0,
    };
    return NfInteractive(
      kind: NfInteractionKind.control,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(tokens.radii.card),
      ),
      stopId: stopId,
      order: order,
      autofocus: autofocus,
      semanticLabel: says ?? name,
      onTap: onPressed,
      builder: (context, state) => ExcludeSemantics(
        child: SizedBox(
          width: size + spacing.s32,
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: spacing.s12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: spacing.s12,
              children: [
                AnimatedScale(
                  scale: state.tvFocus ? _tvGrowth : 1,
                  duration: NfMotion.reduced(context)
                      ? Duration.zero
                      : tokens.motion.tvScale,
                  curve: tokens.motion.standardCurve,
                  child: _picture(context, size),
                ),
                _name(context, state),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _picture(BuildContext context, double size) {
    final colors = context.nf.colors;
    Widget sign(IconData icon, double of) => Center(
      child: Icon(icon, size: size * of, color: colors.text1),
    );
    final look = this.look;
    return SizedBox.square(
      dimension: size,
      child: look == null
          ? DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: colors.surface3,
              ),
              child: sign(NfIcons.add, 0.3),
            )
          : Stack(
              fit: StackFit.expand,
              children: [
                NfFace(look, size: size),
                if (isEditing)
                  DecoratedBox(
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      color: NfOverArt.ground,
                    ),
                    child: sign(NfIcons.edit, 0.3),
                  ),
              ],
            ),
    );
  }

  Widget _name(BuildContext context, NfInteractionState state) {
    final tokens = context.nf;
    final colors = tokens.colors;
    final spacing = tokens.spacing;
    final style = tokens.typography.label;
    final isWhite = state.tvFocus;
    final ink = isWhite ? state.tvContent(colors) : colors.text1;
    return DecoratedBox(
      decoration: ShapeDecoration(
        shape: const StadiumBorder(),
        color: isWhite ? state.tvFill(colors) : null,
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: spacing.s12,
          vertical: spacing.s4,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: spacing.s4,
          children: [
            Flexible(
              child: NfWholeWords(
                texts: [(name, style)],
                lines: 2,
                isName: true,
                builder: (scaler) => Text(
                  name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  textDirection: NfOwnWay.ofName(context, name).textDirection,
                  textScaler: scaler,
                  style: style.copyWith(color: ink),
                ),
              ),
            ),
            if (hasLock)
              Icon(
                NfIcons.lock,
                size: spacing.s16,
                color: isWhite ? colors.onWhite2 : colors.text2,
              ),
          ],
        ),
      ),
    );
  }
}
