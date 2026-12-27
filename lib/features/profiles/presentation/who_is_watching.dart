import 'dart:async' show unawaited;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' show Material;
import 'package:nightfall/nightfall.dart' show NfButton, NfContext, NfIcons;
import 'package:sky_data/sky_data.dart' show Profile;
import 'package:skystream/common/widgets/window_page.dart' show WindowPage;
import 'package:skystream/features/profiles/presentation/profile_editor.dart';
import 'package:skystream/features/profiles/presentation/profile_faces.dart';
import 'package:skystream/features/profiles/presentation/profile_flows.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// "Who's watching?" (drawings p1 and p2): what stands in the app's place at the
/// start until somebody has said who they are (`ProfileAsked`).
///
/// "Edit profiles" turns the same faces into the way to change them; Back or
/// "Done" turns them back.
class WhoIsWatching extends ConsumerStatefulWidget {
  const WhoIsWatching({super.key, required this.profiles, required this.last});

  final List<Profile> profiles;

  /// The one that was open last, on which a remote begins.
  final Profile last;

  @override
  ConsumerState<WhoIsWatching> createState() => _WhoIsWatchingState();
}

class _WhoIsWatchingState extends ConsumerState<WhoIsWatching> {
  bool _isEditing = false;

  void _turn() => setState(() => _isEditing = !_isEditing);

  void _press(Profile profile) => unawaited(
    _isEditing
        ? editProfile(context, ref, profile)
        : openProfile(context, ref, profile),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final tokens = context.nf;
    final spacing = tokens.spacing;
    final profiles = widget.profiles;
    final insets =
        WindowPage.insetsOf(context) +
        EdgeInsets.only(top: MediaQuery.viewPaddingOf(context).top);
    return PopScope(
      canPop: !_isEditing,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _turn();
      },
      // At the start nothing of the app's pages is around it, which else sets how
      // a text begins.
      child: Material(
        color: tokens.colors.base,
        child: LayoutBuilder(
          builder: (context, box) => SingleChildScrollView(
            padding: insets,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: (box.maxHeight - insets.vertical).clamp(
                  0,
                  double.infinity,
                ),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                spacing: spacing.s32,
                children: [
                  Semantics(
                    container: true,
                    header: true,
                    headingLevel: 1,
                    child: Text(
                      _isEditing ? l10n.profilesEdit : l10n.profileWho,
                      textAlign: TextAlign.center,
                      style: tokens.typography.titleL.copyWith(
                        color: tokens.colors.text1,
                      ),
                    ),
                  ),
                  ProfileFaces(
                    group: 'who',
                    profiles: profiles,
                    focusedId: widget.last.id,
                    isEditing: _isEditing,
                    onPressed: _press,
                    onAdd: profiles.length < Profile.most
                        ? () => unawaited(addProfile(context, profiles))
                        : null,
                  ),
                  NfButton(
                    label: _isEditing ? l10n.exploreDone : l10n.profilesEdit,
                    icon: _isEditing ? NfIcons.check : NfIcons.edit,
                    stopId: 'who.edit',
                    onPressed: _turn,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
