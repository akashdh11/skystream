/// How a link's size is read out of what its finder wrote (plan 4A, Task
/// 4A-1a; contract 1's `bytesOfText`).
library;

import 'package:sky_core/sky_core.dart';
import 'package:test/test.dart';

// By path: sky_core cannot depend on sky_test, which needs Flutter.
// ignore: avoid_relative_lib_imports
import '../../../sky_test/lib/thread_time.dart';

const _mb = 1024 * 1024;
const _gb = 1024 * _mb;

void main() {
  group('bytesOfText', () {
    test('reads the first size a text names', () {
      final sizes = <String, int?>{
        '2.1 GB': (2.1 * _gb).round(),
        '2,1GiB': (2.1 * _gb).round(),
        '66.39GB': (66.39 * _gb).round(),
        '700 mb': 700 * _mb,
        '1.5 TB': (1.5 * 1024 * _gb).round(),
        '1080p · 2 GB · Hindi · 12 seeds': 2 * _gb,
        '[1.5GB] of [40 GB]': (1.5 * _gb).round(),
        // Thousands, before MB alone: nobody has a film of 1.2 MB.
        '1,234 MB': 1234 * _mb,
        '1,234 GB': (1.234 * _gb).round(),
        '1,23 MB': (1.23 * _mb).round(),
        '0,750 MB': (0.75 * _mb).round(),
        '1.234 MB': (1.234 * _mb).round(),
        // As the French write them.
        '1.4 Go': (1.4 * _gb).round(),
        '1,4Go': (1.4 * _gb).round(),
        '700 Mo': 700 * _mb,
        '1,234 Mo': 1234 * _mb,
        // No size, or none that says anything.
        '2.1': null,
        'GB': null,
        '1080p': null,
        '40 GBps': null,
        // A bit rate, as the Internet Archive names its files by it.
        'HisGirlFriday-trailer_512kb.mp4': null,
        'movie 512kb, 12 MB': 12 * _mb,
        '850 KB': null,
        '8 Mb/s': null,
        '320 kbps': null,
        '8 MB/sec': null,
        '8 Mb / s': null,
        'Film 1080p · 8 Mb/s · 2.1 GB': (2.1 * _gb).round(),
        // A size, and then what begins with an s.
        '2.1 GB/Seeds 12': (2.1 * _gb).round(),
        '700MB/Season 1': 700 * _mb,
        '1080p/2.1GB/SDR': (2.1 * _gb).round(),
        '1.4GB/S:12/L:3': (1.4 * _gb).round(),
        '2 good': null,
        '3 months': null,
        '1 to 5': null,
        '0 GB': null,
        'lots': null,
        '': null,
      };
      for (final MapEntry(key: text, value: bytes) in sizes.entries) {
        expect(bytesOfText(text), bytes, reason: '"$text"');
      }
    });

    test('says where the size stands', () {
      const text = 'Film_512kb · 8 Mb/s · 2,1 GB · Hindi';
      final (:bytes, :start, :end) = sizeIn(text)!;
      expect(bytes, (2.1 * _gb).round());
      expect(text.substring(start, end), '2,1 GB');
      expect(sizeIn('Film_512kb'), isNull);
    });

    test('stays fast on 100,000 characters of its worst input', () {
      for (final text in ['9' * 100000, '1 ' * 50000, '1${' ' * 100000}x']) {
        final used = threadTime(() => expect(bytesOfText(text), isNull));
        expect(used.inMilliseconds, lessThan(200));
      }
    });
  });
}
