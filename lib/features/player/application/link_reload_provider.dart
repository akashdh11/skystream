import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_extensions/sky_extensions.dart' show CallScope;

import '../domain/stream_resolver.dart';

/// Asks for the links of what plays once more, as [reloadStreams] does: null
/// when there is nobody to ask, or nobody who can be asked [quietly].
typedef LinkReload = Future<List<StreamResult>?> Function({
  required MultimediaItem item,
  required Episode? episode,
  required String videoUrl,
  required StreamResult playing,
  required bool quietly,
  required CallScope scope,
});

/// How the player asks for a link that ran out. A provider, as
/// `sourceCheckProvider` is, so a screen test can answer for whoever is asked.
final linkReloadProvider = Provider<LinkReload>(
  (ref) =>
      ({
        required item,
        required episode,
        required videoUrl,
        required playing,
        required quietly,
        required scope,
      }) => reloadStreams(
        read: ref.read,
        item: item,
        episode: episode,
        videoUrl: videoUrl,
        playing: playing,
        quietly: quietly,
        scope: scope,
      ),
);
