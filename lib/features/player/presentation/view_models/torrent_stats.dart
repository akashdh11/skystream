import 'package:flutter/foundation.dart' show immutable, listEquals;

import '../../../../core/models/torrent_status.dart';
import '../../../../core/utils/file_size_formatter.dart';

/// What the card of a torrent says, as text.
@immutable
final class TorrentStats {
  const TorrentStats({
    required this.name,
    required this.speed,
    required this.peers,
    required this.amount,
    this.share,
  });

  factory TorrentStats.of(TorrentStatus status) {
    final TorrentStatus(:loadedBytes, :totalSize) = status;
    String size(num bytes) => formatFileSize(bytes, fractionDigits: 1);
    final known = totalSize > 0;
    return TorrentStats(
      name: status.title,
      speed: '${size(status.downloadSpeed)}/s',
      peers: '${status.seeds} / ${status.peers}',
      amount: known
          ? '${size(loadedBytes)} / ${size(totalSize)}'
          : size(loadedBytes),
      share: known ? (loadedBytes / totalSize).clamp(0.0, 1.0) : null,
    );
  }

  final String name;

  /// "6.4 MB/s".
  final String speed;

  /// Those it is loaded from, and all it is connected to: "142 / 38".
  final String peers;

  /// How much of it is there: "412.0 MB / 1.2 GB". The first alone while its
  /// size isn't known.
  final String amount;

  /// The same as a share, 0 to 1. Null while its size isn't known.
  final double? share;

  /// [share] in words: "34%".
  String? get percent => switch (share) {
    final share? => '${(share * 100).floor()}%',
    null => null,
  };

  List<Object?> get _fields => [name, speed, peers, amount, share];

  @override
  bool operator ==(Object other) =>
      other is TorrentStats && listEquals(other._fields, _fields);

  @override
  int get hashCode => Object.hashAll(_fields);
}
