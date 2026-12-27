/// What an HLS playlist says of itself. Our own FFmpeg hands it on
/// (`ffmpeg-hls-list.patch`), at the open and each time it has fetched the
/// playlist again. A system's libmpv has nothing of the kind.
final class PlaylistFacts {
  const PlaylistFacts({
    required this.first,
    this.index = 0,
    this.hasDropped = false,
    this.left,
    required this.length,
    required this.target,
    required this.isWhole,
    required this.fetches,
  });

  /// mpv's property for it.
  static const property = 'metadata/by-key/hls_list';

  /// Reads the [value] of [property]. Null if that is nothing of the kind.
  static PlaylistFacts? of(Object? value) {
    if (value is! String) return null;
    final facts = {
      for (final word in value.split(' '))
        if (word.split('=') case [final name, final number]) name: number,
    };
    double seconds(String name) => switch (double.tryParse(facts[name] ?? '')) {
      final number? when number.isFinite && number > 0 => number,
      _ => 0,
    };
    final first = int.tryParse(facts['first'] ?? '');
    final fetches = int.tryParse(facts['fetches'] ?? '');
    if (first == null || fetches == null) return null;
    return PlaylistFacts(
      index: int.tryParse(facts['index'] ?? '') ?? 0,
      first: first,
      hasDropped: facts['dropped'] == '1',
      left: int.tryParse(facts['left'] ?? ''),
      length: seconds('length'),
      target: seconds('target'),
      isWhole: facts['ends'] == '1',
      fetches: fetches,
    );
  }

  /// Which of the film's playlists it is: each quality has its own.
  final int index;

  /// The number of its first part. Those of a film may count from anywhere.
  final int first;

  /// Whether it has dropped its first parts since it was opened, as only a
  /// channel's does.
  final bool hasDropped;

  /// How many of its parts aren't read to their end yet. Behind the last one its
  /// reader waits for more, and nothing is heard of the playlist until that comes:
  /// it says 1 then.
  final int? left;

  /// How long all its parts are together, and one of them at most, in seconds.
  final double length;
  final double target;

  /// Whether its last line is there, so that nothing more will come.
  final bool isWhole;

  /// How often it was fetched.
  final int fetches;
}
