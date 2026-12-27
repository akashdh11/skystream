import 'dart:async' show unawaited;
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        NfContext,
        NfFace,
        NfFaceLook,
        NfFocusRing,
        NfIcons,
        NfInteractionKind,
        NfInteractive,
        NfMenuAction,
        NfRingPlacement,
        NfTokens,
        showNfMenu;
import 'package:sky_core/sky_core.dart' show SettingsPage;
import 'package:sky_data/sky_data.dart' show Profile;
import 'package:skystream/common/l10n/own_direction.dart' show inOwnDirection;
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/common/profiles/profiles.dart';
import 'package:skystream/features/profiles/presentation/profile_flows.dart';
import 'package:skystream/features/profiles/presentation/profile_words.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// Whether [ProfilePicture] has anything to show: there are two profiles or
/// more. Whoever lays it out asks this first, and leaves it no room without.
bool showsProfilePicture(WidgetRef ref) => ref.watch(
  profilesProvider.select((state) => (state.value?.profiles.length ?? 0) > 1),
);

/// The picture of the profile that is open, for the end of Home's header
/// (drawings h0 and h1). Its menu opens another one, and leads to the page that
/// changes them.
///
/// Off a TV its box is as large as a finger needs, and the picture lies at the
/// box's end, so that it ends where the page's lines do. With one profile it is
/// nothing.
class ProfilePicture extends ConsumerWidget {
  const ProfilePicture({super.key, this.order});

  /// Its place among the stops of its group, or null for where it stands.
  final int? order;

  static const String stopId = 'home-profile';

  /// How wide and high its box is.
  static double sideOf(BuildContext context) {
    final sizes = context.nf.sizes;
    return math.max(sizes.buttonM, sizes.touchTarget);
  }

  /// How much of a line it takes at the line's end, with the room to what stands
  /// before it: at least [sideOf].
  static double extentOf(BuildContext context) {
    final NfTokens(:sizes, :spacing, :device) = context.nf;
    return sizes.buttonM +
        switch (device) {
          DeviceClass.phone => spacing.s8,
          DeviceClass.tablet || DeviceClass.desktop => spacing.s12,
          DeviceClass.tv => spacing.tvControlGap,
        };
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(profilesProvider).value;
    if (state is! ProfileOpened || state.profiles.length < 2) {
      return const SizedBox.shrink();
    }
    final l10n = AppLocalizations.of(context)!;
    final name = inOwnDirection(context, profileNameOf(l10n, state.profile));
    return NfInteractive(
      kind: NfInteractionKind.artwork,
      shape: const CircleBorder(),
      stopId: stopId,
      order: order,
      tooltip: l10n.profileSwitch,
      semanticLabel: '$name, ${l10n.profileSwitch}',
      onTap: () => unawaited(_choose(context, ref, state)),
      builder: (context, interaction) => SizedBox.square(
        dimension: sideOf(context),
        child: Align(
          alignment: AlignmentDirectional.centerEnd,
          child: NfFocusRing(
            visible: interaction.artworkRing,
            shape: const CircleBorder(),
            placement: NfRingPlacement.artwork,
            child: NfFace(
              NfFaceLook.named(state.profile.picture),
              size: context.nf.sizes.buttonM,
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _choose(
    BuildContext context,
    WidgetRef ref,
    ProfileOpened state,
  ) async {
    final l10n = AppLocalizations.of(context)!;
    final navigator = ref.read(appNavigatorProvider);
    final box = context.findRenderObject()! as RenderBox;
    final act = await showNfMenu<VoidCallback>(
      context,
      title: l10n.profiles,
      anchor: box.localToGlobal(Offset.zero) & box.size,
      actions: [
        for (final profile in state.profiles)
          _actionOf(
            l10n,
            profile,
            name: inOwnDirection(context, profileNameOf(l10n, profile)),
            isOpen: profile.id == state.profile.id,
            onPicked: () => unawaited(openProfile(context, ref, profile)),
          ),
        NfMenuAction(
          label: l10n.profilesEdit,
          icon: NfIcons.edit,
          value: () => navigator.openSettings(SettingsPage.profiles),
        ),
      ],
    );
    if (context.mounted) act?.call();
  }

  static NfMenuAction<VoidCallback> _actionOf(
    AppLocalizations l10n,
    Profile profile, {
    required String name,
    required bool isOpen,
    required VoidCallback onPicked,
  }) => NfMenuAction(
    label: name,
    face: NfFaceLook.named(profile.picture),
    sign: profile.hasPin ? NfIcons.lock : null,
    semanticLabel: profile.hasPin ? l10n.profileLocked(name) : null,
    current: isOpen,
    value: isOpen ? () {} : onPicked,
  );
}
