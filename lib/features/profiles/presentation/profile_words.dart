import 'package:nightfall/nightfall.dart' show NfFaceLook;
import 'package:sky_data/sky_data.dart' show Profile;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// What [profile] is called: its name, or a word of the app's for the first one
/// until it has one.
String profileNameOf(AppLocalizations l10n, Profile profile) =>
    profile.name ?? l10n.profileFirst;

/// What a screen reader calls the picture [look].
String faceNameOf(AppLocalizations l10n, NfFaceLook look) => switch (look) {
  NfFaceLook.smile => l10n.profileFaceSmile,
  NfFaceLook.laugh => l10n.profileFaceLaugh,
  NfFaceLook.shades => l10n.profileFaceShades,
  NfFaceLook.surprise => l10n.profileFaceSurprise,
  NfFaceLook.squint => l10n.profileFaceSquint,
  NfFaceLook.wink => l10n.profileFaceWink,
  NfFaceLook.sleep => l10n.profileFaceSleep,
  NfFaceLook.tongue => l10n.profileFaceTongue,
};
