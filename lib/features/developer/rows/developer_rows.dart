import 'package:flutter/services.dart' show TextInputAction, TextInputType;
import 'package:flutter/widgets.dart' show BuildContext;
import 'package:flutter_riverpod/flutter_riverpod.dart' show WidgetRef;
import 'package:nightfall/nightfall.dart' show NfIcons, TvTextEntry;
import 'package:sky_data/sky_data.dart' show PrefKeys;
import 'package:skystream/common/settings/settings.dart'
    show ActionRow, PrefValue, SwitchRow;
import 'package:skystream/features/developer/application/dev_play_controller.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// Plays a video file of the device's, without an extension, as v2's Developer
/// Options did.
final ActionRow playFileRow = ActionRow(
  id: 'app.play-file',
  icon: NfIcons.film,
  title: (l10n) => l10n.playLocalVideo,
  line: (l10n, _) => l10n.playLocalVideoSubtitle,
  opens: true,
  onPressed: (context, ref) {
    final title = AppLocalizations.of(context)!.playLocalVideo;
    return _playing(ref, (play) => play.playLocalVideo(title: title));
  },
);

/// Plays a link that the person types: a web address, a magnet link or a path.
final ActionRow playAddressRow = ActionRow(
  id: 'app.play-address',
  icon: NfIcons.globe,
  title: (l10n) => l10n.streamUrl,
  line: (l10n, _) => l10n.streamUrlSubtitle,
  opens: true,
  onPressed: _playAddress,
);

/// Plays a torrent file of the device's.
final ActionRow playTorrentRow = ActionRow(
  id: 'app.play-torrent',
  icon: NfIcons.nodes,
  title: (l10n) => l10n.streamTorrent,
  line: (l10n, _) => l10n.streamTorrentSubtitle,
  opens: true,
  onPressed: (context, ref) {
    final title = AppLocalizations.of(context)!.streamTorrent;
    return _playing(ref, (play) => play.playTorrentFile(title: title));
  },
);

/// Whether what the player measures goes to the app's log too. The app's root
/// follows it, so it counts from the next event on.
final SwitchRow qoeLogRow = SwitchRow(
  id: 'app.qoe-log',
  icon: NfIcons.speed,
  title: (l10n) => l10n.devQoeLog,
  line: (l10n, _) => l10n.devQoeLogSubtitle,
  value: const PrefValue(PrefKeys.devQoeLog),
);

/// Does [play] with the controller, which lives for as long as that takes and
/// the row is there: a page that went meanwhile opens no player.
Future<void> _playing(
  WidgetRef ref,
  Future<void> Function(DevPlayController play) play,
) async {
  final kept = ref.listenManual(devPlayControllerProvider, (_, _) {});
  try {
    await play(ref.read(devPlayControllerProvider.notifier));
  } finally {
    kept.close();
  }
}

Future<void> _playAddress(BuildContext context, WidgetRef ref) async {
  final l10n = AppLocalizations.of(context)!;
  final address = await TvTextEntry.of(context).edit(
    context,
    initial: '',
    hint: l10n.enterVideoUrlHint,
    title: l10n.streamUrl,
    submitLabel: l10n.play,
    // A link is taken as typed: no corrections, no suggestions.
    keyboardType: TextInputType.url,
    textInputAction: TextInputAction.go,
  );
  if (address == null || !context.mounted) return;
  await _playing(
    ref,
    (play) => play.playUrl(address, fallbackTitle: l10n.networkStream),
  );
}
