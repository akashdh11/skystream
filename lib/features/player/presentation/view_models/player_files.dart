import 'package:flutter/foundation.dart' show immutable;
import 'package:nightfall/nightfall.dart' show NfIcons;

import '../../../../core/utils/file_size_formatter.dart' show formatFileSize;
import '../../../../l10n/generated/app_localizations.dart';
import '../../domain/torrent_files.dart' show TorrentFile;
import 'figure.dart' show figure;
import 'player_panel_model.dart';

/// What a row of the Files tab asks for: that [file] plays.
@immutable
final class PickFile {
  const PickFile(this.file, {required this.playing});

  final TorrentFile file;

  /// Whether it plays already, so that there is nothing to do for it.
  final bool playing;

  // The server's number of a file is what it is known by.
  @override
  bool operator ==(Object other) =>
      other is PickFile &&
      other.file.index == file.index &&
      other.playing == playing;

  @override
  int get hashCode => Object.hash(file.index, playing);
}

/// The videos in a torrent, in its own order: for a season that is the order of
/// the episodes. [playing] is the server's number of the one that is on.
PanelContent<PickFile> filesContent(
  List<TorrentFile> files, {
  required int? playing,
  required AppLocalizations l10n,
}) => PanelContent([
  PanelSection(
    blank: files.isEmpty
        ? PanelBlank.empty(l10n.noResultsFound, icon: NfIcons.film)
        : null,
    rows: [
      for (final file in files)
        PanelOption(
          id: '${file.index}',
          does: PickFile(file, playing: file.index == playing),
          title: file.name,
          chosen: file.index == playing,
          tags: [
            if (file.index == playing)
              PanelTag(l10n.playing, tone: PanelTagTone.now),
            if (file.sizeBytes case final size? when size > 0)
              PanelTag(figure(formatFileSize(size, fractionDigits: 1), l10n)),
          ],
        ),
    ],
  ),
]);
