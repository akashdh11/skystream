/// The player's torrent service (plan 2I, Task 2I-3; Ruling 2I-9), moved as
/// it was out of v2's `lib/core/extensions/providers.dart`, which went with
/// v2's engine: only the player reads it.
library;

import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../common/l10n/app_locale.dart';
import '../../../common/l10n/app_texts.dart' show textsIn;
import '../../../core/services/torrent_service.dart';

part 'torrent_service_provider.g.dart';

/// The torrent service: it downloads and seeds a `magnet:` link or a
/// `.torrent`, and serves it to the engine over loopback HTTP.
///
/// The words of its notification on Android are read as an external player's
/// hold begins, so they are in the language the app has then.
@Riverpod(keepAlive: true)
TorrentService torrentService(Ref ref) => TorrentService()
  ..externalWords = () {
    final l10n = textsIn(ref.read(appLocaleProvider));
    return (
      channel: l10n.playerKeepRunningChannel,
      title: l10n.playerKeepRunningTitle,
      text: l10n.playerKeepRunningText,
      stop: l10n.playerKeepRunningStop,
    );
  };
