import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

void main() {
  test('a budget keeps what it is given', () {
    const b = BufferBudget(
      maxBytes: 64 << 20,
      minBuffer: Duration(seconds: 15),
      maxBuffer: Duration(seconds: 180),
      startBuffer: Duration(seconds: 1),
      afterRebuffer: Duration(seconds: 3),
      backBuffer: Duration(seconds: 30),
      diskCacheBytes: 0,
    );
    expect(b.maxBytes, 64 << 20);
    expect(b, b.copyWith());
    expect(b.copyWith(diskCacheBytes: 256 << 20), isNot(b));
  });

  test('the test budget is small and valid', () {
    expect(BufferBudget.test.maxBytes, 1 << 20);
    expect(BufferBudget.test.startBuffer, const Duration(seconds: 1));
  });

  test('a budget without memory is refused in debug builds', () {
    expect(
      () => BufferBudget(
        maxBytes: 0,
        minBuffer: const Duration(seconds: 5),
        maxBuffer: const Duration(seconds: 10),
        startBuffer: const Duration(seconds: 1),
        afterRebuffer: const Duration(seconds: 3),
        backBuffer: Duration.zero,
        diskCacheBytes: 0,
      ),
      throwsAssertionError,
    );
  });
}
