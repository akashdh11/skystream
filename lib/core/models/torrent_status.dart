/// A file in a torrent, as the server lists it.
class TorrentEntry {
  const TorrentEntry({required this.index, required this.path, this.sizeBytes});

  /// The server's number for the file, which its stream is asked for by.
  final int index;

  /// Where it lies in the torrent, its name included.
  final String path;

  /// How large it is, or null where the server didn't say.
  final int? sizeBytes;

  /// Whether its name ends as a video's does.
  bool get isVideo => _videoName.hasMatch(path);

  static final RegExp _videoName = RegExp(
    r'\.(mkv|mp4|avi|m4v|mov|ts|webm|wmv|flv|mpg|mpeg)$',
    caseSensitive: false,
  );
}

/// The files in [fileStats], a status's `file_stats`, in the server's order.
/// None until the torrent's metadata has come.
///
/// TorrServer counts from 0, and leaves out a number that is 0: the first file
/// comes without an `id`.
List<TorrentEntry> torrentEntriesOf(Object? fileStats) => [
  if (fileStats is List)
    for (final file in fileStats)
      if (file case {'path': final String path} when path.isNotEmpty)
        TorrentEntry(
          index: (file['id'] as num?)?.toInt() ?? 0,
          path: path,
          sizeBytes: (file['length'] as num?)?.toInt(),
        ),
];

class TorrentStatus {
  final String title;
  final String status; // "Downloading", "Seeding", etc.
  final double downloadSpeed; // Bytes per second
  final double uploadSpeed;
  final int seeds;
  final int peers;
  final int totalSize;
  final int bytesRead; // Downloaded

  /// Every peer the torrent knows of, connected or not (`total_peers`).
  final int totalPeers;

  /// What the server holds of the torrent, in bytes (`loaded_size`).
  final int loadedBytes;

  /// The torrent's infohash, lowercase hex; empty when the server sent none.
  final String hash;

  TorrentStatus({
    required this.title,
    required this.status,
    required this.downloadSpeed,
    required this.uploadSpeed,
    required this.seeds,
    required this.peers,
    required this.totalSize,

    required this.bytesRead,
    this.totalPeers = 0,
    this.loadedBytes = 0,
    this.hash = '',
    required this.data,
  });

  final Map<dynamic, dynamic> data;

  factory TorrentStatus.fromMap(Map<dynamic, dynamic> map) {
    return TorrentStatus(
      title: map['title']?.toString() ?? "Unknown",
      status: map['stat_string']?.toString() ?? "Unknown",
      downloadSpeed: (map['download_speed'] as num?)?.toDouble() ?? 0.0,
      uploadSpeed: (map['upload_speed'] as num?)?.toDouble() ?? 0.0,
      seeds: (map['connected_seeders'] as num?)?.toInt() ?? 0,
      peers: (map['active_peers'] as num?)?.toInt() ?? 0,
      totalSize: (map['torrent_size'] as num?)?.toInt() ?? 0,
      bytesRead: (map['bytes_read'] as num?)?.toInt() ?? 0,
      totalPeers: (map['total_peers'] as num?)?.toInt() ?? 0,
      loadedBytes: (map['loaded_size'] as num?)?.toInt() ?? 0,
      hash: map['hash']?.toString() ?? '',
      data: map,
    );
  }

  String get speedString {
    return "${(downloadSpeed / 1024 / 1024).toStringAsFixed(2)} MB/s";
  }

  /// What the server holds of the torrent, as a share of all of it.
  double get progress {
    if (totalSize == 0) return 0.0;
    return loadedBytes / totalSize;
  }
}
