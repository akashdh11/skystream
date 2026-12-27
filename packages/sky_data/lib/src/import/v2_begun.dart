import 'package:meta/meta.dart';

import '../models/download_file.dart';
import 'v2_download_files.dart';

/// One of v2's downloads that isn't done, as whoever goes on with it needs it:
/// what the import has kept of the task that v2's downloader had.
///
/// **It can hold cookies and tokens,** in its address and its headers. No text
/// of this class shows any.
@immutable
final class V2Begun {
  const V2Begun._({
    required this.taskId,
    required this.address,
    required this.headers,
    required this.path,
    required this.startedAtMs,
    required this.isInParts,
    this.part,
    this.size,
  });

  /// What [link], the one of the row [taskId], holds of it, or null when it
  /// isn't a task that v2 can have made.
  static V2Begun? of(
    String taskId,
    DownloadLink link,
    V2DownloadFolders folders,
  ) {
    final v2 = link.data['v2'];
    if (v2 is! Map<String, Object?>) return null;
    final task = V2Task.of(v2['task'], folders);
    if (task == null || task.id != taskId) return null;
    final part = v2['part'];
    final size = v2['size'];
    return V2Begun._(
      taskId: taskId,
      address: '${task.json['url'] ?? ''}',
      headers: Map.unmodifiable({
        if (task.json['headers'] case final Map<String, Object?> headers)
          for (final MapEntry(:key, :value) in headers.entries)
            if (value is String) key: value,
      }),
      path: task.path,
      startedAtMs: task.startedAtMs,
      isInParts: task.isInParts,
      part: part is String ? part : null,
      size: size is int && size > 0 ? size : null,
    );
  }

  final String taskId;

  /// The link it loads from.
  final String address;

  /// What it asks the site with.
  final Map<String, String> headers;

  /// The full path it saves to. v2 gave one path to all it couldn't tell apart.
  final String path;

  /// When its task was made, in milliseconds since the epoch.
  final int startedAtMs;

  /// Whether it was fetched in several parts, which are no part of ours.
  final bool isInParts;

  /// Where what has arrived of it lay when v2 was last asked, when v2 knew.
  final String? part;

  /// How long the film is, when the site has said it.
  final int? size;

  @override
  String toString() => 'V2Begun($taskId)';
}
