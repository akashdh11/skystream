import 'package:flutter_test/flutter_test.dart';

import 'package:skystream/features/player/domain/network_buffer.dart';

/// The torrent cache's ahead/behind split.
///
/// TorrServer holds one cache and `readerReadAHead` is the share of it kept in
/// front of the read point. The remainder answers for "a ten second step back
/// should not re-download".
void main() {
  group('torrentReadAheadPercent', () {
    /// How much of a cache is left behind the playhead at this split.
    double behindMb(int cacheMb) =>
        cacheMb * (100 - torrentReadAheadPercent(cacheMb)) / 100;

    test('a quarter of the cache is held behind the playhead', () {
      for (final cacheMb in kNetworkBufferChoicesMb) {
        final behind = behindMb(cacheMb);
        expect(
          behind,
          greaterThan(0),
          reason: '$cacheMb MB kept nothing behind the read point',
        );
        expect(
          behind,
          lessThanOrEqualTo(kMaxTorrentBehindMb.toDouble()),
          reason: 'the behind window is capped; the rest is what plays',
        );
      }
    });

    test('and it is enough for the step the seek buttons take', () {
      // A ten second step at 1080p is roughly 10 MB - 8 Mbit/s is 1 MB/s. The
      // 95 % this replaced left about 3 MB behind a 64 MB cache, so every
      // back-step of any size re-fetched pieces the reader had just released.
      for (final cacheMb in kNetworkBufferChoicesMb) {
        expect(
          behindMb(cacheMb),
          greaterThanOrEqualTo(8),
          reason: '$cacheMb MB leaves too little behind for a 10 s step back',
        );
      }
    });

    test('the cap stops a large cache spending all of it on history', () {
      // 512 MB at a flat quarter would be 128 MB of data already watched.
      expect(behindMb(512), lessThanOrEqualTo(kMaxTorrentBehindMb.toDouble()));
      expect(
        torrentReadAheadPercent(512),
        greaterThan(torrentReadAheadPercent(128)),
        reason: 'a bigger cache spends proportionally more of it ahead',
      );
    });

    test('read-ahead never drops low enough to starve playback', () {
      for (final cacheMb in <int>[1, 8, 32, 64, 128, 256, 512, 2048]) {
        expect(torrentReadAheadPercent(cacheMb), inInclusiveRange(60, 99));
      }
    });

    test('a nonsense cache falls back rather than dividing by zero', () {
      expect(torrentReadAheadPercent(0), 95);
      expect(torrentReadAheadPercent(-1), 95);
    });
  });
}
