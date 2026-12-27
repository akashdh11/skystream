import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/player/domain/read_watch.dart';

void main() {
  late ReadWatch watch;
  setUp(() => watch = ReadWatch());

  bool sees(int? bytes, {int? film = 8000000}) =>
      watch.comesIn(bytesPerSecond: bytes, filmBitsPerSecond: film);

  test('a film that comes as fast as it plays, or faster, comes in', () {
    expect(sees(1000000), isFalse, reason: 'one look says nothing yet');
    expect(sees(1000001), isTrue);
    expect(sees(5000000), isTrue);
  });

  test('so does one on a line that is slower than the film', () {
    sees(0);
    expect(sees(250000), isTrue);
    expect(sees(249999), isFalse);
  });

  test('a few bytes now and then are nothing', () {
    sees(0);
    expect(sees(900), isFalse);
    expect(sees(20000), isFalse);
  });

  test('a figure that stays the same was not measured anew', () {
    sees(0);
    expect(sees(3000000), isTrue);
    expect(sees(3000000), isFalse);
    expect(sees(3000000), isFalse);
    expect(sees(2999999), isTrue);
  });

  test('an engine that can say nothing says nothing', () {
    expect(sees(null), isFalse);
    expect(sees(3000000), isFalse);
    expect(sees(null), isFalse);
    expect(sees(3000001), isFalse);
  });

  test('a film that does not say what it needs is taken for a small one', () {
    sees(0, film: null);
    expect(sees(31250, film: null), isTrue);
    expect(sees(31249, film: null), isFalse);
    expect(sees(31250, film: 0), isTrue);
  });

  test('another open begins anew', () {
    sees(0);
    watch.startOver();
    expect(sees(3000000), isFalse);
  });
}
