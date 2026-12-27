import 'dart:async' show unawaited;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nightfall/nightfall.dart' show NfContext, kNoListCount;
import 'package:sky_data/sky_data.dart' show Profile;
import 'package:skystream/common/navigation/shell_insets.dart' show ShellInsets;
import 'package:skystream/common/profiles/profiles.dart';
import 'package:skystream/features/profiles/presentation/profile_editor.dart';
import 'package:skystream/features/profiles/presentation/profile_faces.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// Settings, "Profiles": who uses the app on this device. A press changes a
/// profile. Another one is opened by the picture on Home, not here.
class ProfilesPage extends ConsumerWidget {
  const ProfilesPage({super.key, required this.group});

  /// The name of the page's focus group, with which its stops' ids begin.
  final String group;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final tokens = context.nf;
    final spacing = tokens.spacing;
    final sides = ShellInsets.sidesOf(context);
    // The view's padding, not the media's (1E Ruling 31).
    final bottom = MediaQuery.viewPaddingOf(context).bottom;
    final profiles = ref.watch(profilesProvider).value?.profiles;
    if (profiles == null) return const SizedBox.shrink();
    return ListView(
      key: PageStorageKey<String>(group),
      semanticChildCount: kNoListCount,
      padding: EdgeInsetsDirectional.fromSTEB(
        sides.start + spacing.gutter,
        spacing.s16,
        sides.end + spacing.gutter,
        spacing.s24 + bottom,
      ),
      children: [
        ProfileFaces(
          group: '$group.faces',
          profiles: profiles,
          isEditing: true,
          onPressed: (profile) => unawaited(editProfile(context, ref, profile)),
          onAdd: profiles.length < Profile.most
              ? () => unawaited(addProfile(context, profiles))
              : null,
        ),
        SizedBox(height: spacing.s24),
        Text(
          // Who is alone has no picture on Home.
          profiles.length > 1
              ? '${l10n.profilesNote} ${l10n.profilesSwitch}'
              : l10n.profilesNote,
          textAlign: TextAlign.center,
          style: tokens.typography.label.copyWith(color: tokens.colors.text2),
        ),
      ],
    );
  }
}
