import 'package:skystream/features/remote/data/remote_opening.dart';
import 'package:skystream/features/remote/domain/remote_pairings.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// Why [name], a TV or a computer, can't be steered, or connected.
String refusalText(AppLocalizations l10n, RemoteRefusal why, String name) =>
    switch (why) {
      RemoteRefusal.digits => l10n.remoteWrongCode,
      RemoteRefusal.closed => l10n.remoteShowsNone(
        name,
        l10n.settings,
        l10n.phoneRemote,
      ),
      RemoteRefusal.busy => l10n.remoteBusy(name),
      RemoteRefusal.unknown => l10n.remoteForgotten(name),
      RemoteRefusal.version => l10n.remoteVersions(name),
      RemoteRefusal.unreachable => l10n.playOnNotReached(name),
    };

/// What a phone is called on the device that it steers.
String phoneName(AppLocalizations l10n, PairedPhone phone) =>
    phone.name ?? l10n.remotePhoneUnnamed;

/// Six digits in two groups, as they are read out: "482 916".
String spacedDigits(String digits) =>
    '${digits.substring(0, 3)} ${digits.substring(3)}';

/// A place in a film as a clock: "5:12", and "1:05:12" from an hour on.
String clockText(Duration place) {
  final seconds = place.isNegative ? 0 : place.inSeconds;
  String two(int number) => '$number'.padLeft(2, '0');
  final hours = seconds ~/ 3600;
  final minutes = seconds ~/ 60 % 60;
  return hours == 0
      ? '$minutes:${two(seconds % 60)}'
      : '$hours:${two(minutes)}:${two(seconds % 60)}';
}
