import 'package:meta/meta.dart';

import 'value_type.dart';

/// How much an engine may buffer for one open. The app works it out from the
/// device's memory, the stream's bitrate and the viewer's settings; the engine
/// maps it to its own settings.
@immutable
final class BufferBudget with ValueType {
  const BufferBudget({
    required this.maxBytes,
    required this.minBuffer,
    required this.maxBuffer,
    required this.startBuffer,
    required this.afterRebuffer,
    required this.backBuffer,
    required this.diskCacheBytes,
  }) : assert(maxBytes > 0),
       assert(diskCacheBytes >= 0);

  /// For tests: 1 MiB and one second of everything.
  static const test = BufferBudget(
    maxBytes: 1 << 20,
    minBuffer: Duration(seconds: 1),
    maxBuffer: Duration(seconds: 1),
    startBuffer: Duration(seconds: 1),
    afterRebuffer: Duration(seconds: 1),
    backBuffer: Duration(seconds: 1),
    diskCacheBytes: 0,
  );

  /// The most memory the buffer may hold. It wins over [maxBuffer] and
  /// [backBuffer], but for what the engine keeps on disk.
  final int maxBytes;

  /// The engine keeps loading until it has this much ahead. Never more than
  /// [maxBuffer].
  final Duration minBuffer;

  /// The engine stops loading when it has this much ahead.
  final Duration maxBuffer;

  /// How much must be buffered before playback starts.
  final Duration startBuffer;

  /// How much must be buffered before playback resumes after a stall. Where one
  /// stall follows another, an engine may wait for more.
  final Duration afterRebuffer;

  /// How much already-played media to keep for seeking back.
  final Duration backBuffer;

  /// The most an engine may keep on disk: film ahead that memory has no room
  /// for, up to [maxBuffer], and what has played, for seeking back without a new
  /// request. It may take less where storage is short. Zero means nothing goes to
  /// disk.
  final int diskCacheBytes;

  BufferBudget copyWith({
    int? maxBytes,
    Duration? minBuffer,
    Duration? maxBuffer,
    Duration? startBuffer,
    Duration? afterRebuffer,
    Duration? backBuffer,
    int? diskCacheBytes,
  }) => BufferBudget(
    maxBytes: maxBytes ?? this.maxBytes,
    minBuffer: minBuffer ?? this.minBuffer,
    maxBuffer: maxBuffer ?? this.maxBuffer,
    startBuffer: startBuffer ?? this.startBuffer,
    afterRebuffer: afterRebuffer ?? this.afterRebuffer,
    backBuffer: backBuffer ?? this.backBuffer,
    diskCacheBytes: diskCacheBytes ?? this.diskCacheBytes,
  );

  @override
  List<Object?> get fields => [
    maxBytes,
    minBuffer,
    maxBuffer,
    startBuffer,
    afterRebuffer,
    backBuffer,
    diskCacheBytes,
  ];
}
