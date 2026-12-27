import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/src/engine/memory_share.dart';
import 'package:sky_player_mpv/src/ffi/host_memory.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

const mib = 1 << 20;
const second = Duration.microsecondsPerSecond;

const film = BufferBudget(
  maxBytes: 512 * mib,
  minBuffer: Duration(seconds: 15),
  maxBuffer: Duration(seconds: 180),
  startBuffer: Duration(seconds: 1),
  afterRebuffer: Duration(seconds: 3),
  backBuffer: Duration(seconds: 30),
  diskCacheBytes: 0,
);

HostMemory memory(int free, {int total = 8192}) =>
    (total: total * mib, free: free * mib);

void main() {
  test('a sixteenth of the memory, or 300 MB, has to stay free', () {
    expect(MemoryShare.isShort(memory(513)), isFalse);
    expect(MemoryShare.isShort(memory(511)), isTrue);
    expect(MemoryShare.isShort(memory(299, total: 2048)), isTrue);
    expect(MemoryShare.isShort(memory(301, total: 2048)), isFalse);
    expect(MemoryShare.isShort(memory(1025, total: 65536)), isFalse);
    expect(MemoryShare.isShort(memory(1023, total: 65536)), isTrue);
  });

  group('a film', () {
    late MemoryShare share;
    int? limit() => switch (share.of(film).maxBytes ~/ mib) {
      512 => null,
      final limit => limit,
    };

    void look(int second_, {required int free, required int held}) {
      final now = second_ * second;
      if (!share.isDue(now)) return;
      share.look(memory(free), now, held: held * mib);
    }

    setUp(() => share = MemoryShare()..begin(memory(4096), 0, held: 0));

    test('is looked at every ten seconds', () {
      look(5, free: 100, held: 400);
      expect(limit(), isNull);
      look(10, free: 4096, held: 400);
      expect(limit(), isNull);
      look(15, free: 100, held: 400);
      expect(limit(), isNull);
    });

    test('holds half of what it has when the memory is short, and again only '
        'once it is down to that', () {
      look(40, free: 100, held: 400);
      expect(limit(), 200);
      // What lies ahead goes as it plays, a megabyte in a second here.
      for (var at = 50; at < 230; at += 10) {
        look(at, free: 100, held: 440 - at);
        expect(limit(), 200, reason: '$at');
      }
      look(230, free: 100, held: 210);
      expect(limit(), 105);
    });

    test('that has little keeps 64 MB', () {
      look(40, free: 100, held: 90);
      expect(limit(), 64);
      look(5000, free: 100, held: 64);
      expect(limit(), 64);
    });

    test('may hold more again once there was room for three minutes', () {
      look(40, free: 100, held: 300);
      expect(limit(), 150);
      look(100, free: 700, held: 150);
      look(400, free: 700, held: 150);
      expect(limit(), 150, reason: 'that is no room for twice as much');
      look(410, free: 900, held: 150);
      look(500, free: 700, held: 150);
      look(510, free: 900, held: 150);
      look(680, free: 900, held: 150);
      expect(limit(), 150, reason: 'not for so long yet');
      look(690, free: 900, held: 150);
      expect(limit(), 300);
      look(800, free: 4096, held: 300);
      expect(limit(), 300);
      look(870, free: 4096, held: 300);
      expect(limit(), isNull);
    });

    test('begins with the room there is, and what the one before it gives '
        'back', () {
      share.begin(memory(700), 0, held: 0);
      expect(limit(), 188);
      share.begin(memory(700), 0, held: 400 * mib);
      expect(limit(), isNull);
      share.begin(memory(100), 0, held: 300 * mib);
      expect(limit(), 64);
      share.begin(memory(20), 0, held: 0);
      expect(limit(), 64);
      share.begin(null, 0, held: 0);
      expect(limit(), isNull);
    });
  });

  test('a film that is only opened again gets no more than it had', () {
    int limitOf(MemoryShare share) => share.of(film).maxBytes ~/ mib;
    final share = MemoryShare()..begin(memory(4096), 0, held: 0);
    share.look(memory(100), 10 * second, held: 300 * mib);
    expect(limitOf(share), 150);
    share.begin(memory(3000), 20 * second, held: 150 * mib, isAgain: true);
    expect(limitOf(share), 150);
    share.begin(memory(600), 20 * second, held: 0, isAgain: true);
    expect(limitOf(share), 88);
    share.begin(memory(3000), 20 * second, held: 0);
    expect(limitOf(share), 512);
  });

  test('a small budget stays', () {
    final share = MemoryShare()..begin(memory(10), 0, held: 0);
    final small = film.copyWith(maxBytes: 40 * mib);
    expect(share.of(small), small);
  });

  test('Linux tells it in kB', () {
    expect(
      memoryIn(
        'MemTotal:        8124812 kB\n'
        'MemFree:          317292 kB\n'
        'MemAvailable:    5180244 kB\n'
        'Buffers:          128012 kB\n',
      ),
      (total: 8124812 * 1024, free: 5180244 * 1024),
    );
    expect(memoryIn('MemTotal:        8124812 kB\n'), isNull);
    expect(memoryIn(''), isNull);
  });

  test('this computer has some, where it tells', () {
    final memory = hostMemory();
    if (memory == null) return;
    expect(memory.total, greaterThan(512 * mib));
    expect(memory.free, inExclusiveRange(mib, memory.total));
  });
}
