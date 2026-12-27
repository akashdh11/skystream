import 'package:sky_downloads/testing.dart';
import 'package:test/test.dart';

void main() {
  test('each byte is a function of its place', () {
    final film = SeedFilm(1, 5000);
    final whole = film.bytes(0);
    expect(whole, hasLength(5000));
    for (final (from, to) in [(0, 1), (3, 30), (7, 8), (4000, 4999)]) {
      expect(film.bytes(from, to), whole.sublist(from, to));
    }
    expect(film.byteAt(4321), whole[4321]);
    expect(film.bytes(4990, 9999), whole.sublist(4990));
    expect(film.bytes(5000), isEmpty);
    expect(SeedFilm(1, 5000).bytes(0), whole);
    // It begins as a film does, and goes on as one: no two bytes in 256 say
    // anything about the next.
    expect(String.fromCharCodes(whole.sublist(4, 8)), 'ftyp');
    expect(whole.toSet().length, greaterThan(250));
  });

  test('another seed is another film, everywhere', () {
    final one = SeedFilm(1, 100000).bytes(0);
    final two = SeedFilm(2, 100000).bytes(0);
    var same = 0;
    for (var at = 24; at < one.length; at++) {
      if (one[at] == two[at]) same++;
    }
    expect(same, lessThan(600));
  });

  test('5 GB cost nothing', () {
    final film = SeedFilm(3, 5 * 1024 * 1024 * 1024);
    expect(film.bytes(film.size - 10), hasLength(10));
    expect(
      film.firstWrong(4999999999, film.bytes(4999999999, 5000001000)),
      null,
    );
  });

  test('a film can differ from a place on, or in the middle only', () {
    final film = SeedFilm(1, 5000);
    final other = film.differing(100, 200);
    expect(film.firstWrong(0, other.bytes(0)), 100);
    expect(film.firstWrong(200, other.bytes(200)), isNull);
    expect(film.firstWrong(150, other.bytes(150, 160)), 150);
    expect(film.firstWrong(0, film.differing(4999).bytes(0)), 4999);
    expect(other.size, film.size);
    // Too many bytes are wrong as well.
    expect(film.firstWrong(4999, [film.byteAt(4999), 0]), 5000);
  });
}
