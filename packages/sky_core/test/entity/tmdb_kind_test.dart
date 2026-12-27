// A TMDB title's kind, which the metadata clients' models and 3K's
// `TmdbTitle` share: its name is its segment in TMDB's paths (Ruling 3A-4).
import 'package:sky_core/sky_core.dart';
import 'package:test/test.dart';

void main() {
  test("the kinds are movie and tv, each named as TMDB's paths name it", () {
    expect(TmdbKind.values, [TmdbKind.movie, TmdbKind.tv]);
    expect(
      [for (final kind in TmdbKind.values) '/${kind.name}/550'],
      ['/movie/550', '/tv/550'],
    );
  });
}
