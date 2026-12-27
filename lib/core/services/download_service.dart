import 'dart:io';

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart' show Episode, MultimediaItem;
import 'package:skystream/common/downloads/saved_copies.dart'
    show savedCopiesProvider;

part 'download_service.g.dart';

/// The player's door to the saved copies.
@Riverpod(keepAlive: true)
DownloadService downloadService(Ref ref) => DownloadService(ref);

/// What is left of v2's service: the one question the player asks, by the name
/// it asks it (plan 5A-3). Everything else about downloads is in
/// `lib/common/downloads/`.
class DownloadService {
  DownloadService(this._ref);

  final Ref _ref;

  /// The saved file of [item], or of its [episode], to play in place of a link;
  /// null when there is none that plays (`SavedCopies.copyOf`).
  Future<File?> getDownloadedFile(
    MultimediaItem item, {
    Episode? episode,
  }) async {
    final copy = await _ref.read(savedCopiesProvider).copyOf(item, episode);
    return copy == null ? null : File(copy.path);
  }
}
