// The best logo (plan 3A, Ruling 3A-17; MF§1.1): v2's order
// (`lib/core/services/tmdb_service.dart:718-795` at `a59437fb`), over a details
// answer's `images.logos`, read forgivingly (Ruling 3A-18). Pure: no client, no
// request.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart' show bestTmdbLogo;

/// A logo as `images.logos` lists one: its language, null for a textless one,
/// its path and its aspect ratio.
Map<String, Object?> _logo(
  String? language,
  String path, {
  Object? aspectRatio = 4.0,
}) => {
  'aspect_ratio': aspectRatio,
  'file_path': path,
  'height': 150,
  'iso_639_1': language,
  'vote_average': 5.0,
  'width': 600,
};

void main() {
  test("the language's PNG before its SVG", () {
    // Its SVG is listed first, with English's PNG and a textless one.
    final logos = [
      _logo('kn', '/kn.svg'),
      _logo('en', '/en.png'),
      _logo(null, '/textless.png'),
      _logo('kn', '/kn.png'),
    ];
    expect(bestTmdbLogo(logos, 'kn-IN'), '/kn.png');
    expect(bestTmdbLogo(logos, 'kn'), '/kn.png');

    // Without its PNG, its SVG, before English's PNG and the textless one.
    expect(bestTmdbLogo(logos.sublist(0, 3), 'kn-IN'), '/kn.svg');

    // English asks for English's own: its PNG, then its SVG.
    final english = [
      _logo(null, '/textless.png'),
      _logo('en', '/en.svg'),
      _logo('en', '/en.png'),
    ];
    expect(bestTmdbLogo(english, 'en-US'), '/en.png');
    expect(bestTmdbLogo(english.sublist(0, 2), 'en-US'), '/en.svg');

    // Of two of the language's PNGs, the first.
    expect(
      bestTmdbLogo([_logo('hi', '/hi-1.png'), _logo('hi', '/hi-2.png')], 'hi'),
      '/hi-1.png',
    );
  });

  test('English when the language has none, PNG first', () {
    final logos = [
      _logo(null, '/textless.png'),
      _logo('fr', '/fr.png'),
      _logo('en', '/en.svg'),
      _logo('en', '/en.png'),
    ];
    expect(bestTmdbLogo(logos, 'ta-IN'), '/en.png');

    // English's SVG still comes before a textless PNG.
    expect(bestTmdbLogo(logos.sublist(0, 3), 'ta-IN'), '/en.svg');
  });

  test('textless when there is no English', () {
    final logos = [
      _logo(null, '/textless.svg'),
      _logo('fr', '/fr.png'),
      _logo(null, '/textless.png'),
    ];
    expect(bestTmdbLogo(logos, 'ta-IN'), '/textless.png');
    expect(bestTmdbLogo(logos.sublist(0, 2), 'ta-IN'), '/textless.svg');

    // English with no English logo finds the textless one too.
    expect(bestTmdbLogo(logos, 'en-US'), '/textless.png');

    // A logo with no `iso_639_1` is textless, as is one whose language is no
    // text: a field of the wrong type is absent.
    expect(
      bestTmdbLogo([
        _logo('fr', '/fr.png'),
        {'file_path': '/unnamed.png'},
      ], 'ta'),
      '/unnamed.png',
    );
    expect(
      bestTmdbLogo([
        _logo('fr', '/fr.png'),
        {'iso_639_1': 7, 'file_path': '/seven.png'},
      ], 'ta'),
      '/seven.png',
    );
  });

  test('any wide one, then the first', () {
    // Neither the language, English nor textless: the first wider than tall.
    final logos = [
      _logo('fr', '/fr.png', aspectRatio: 0.8),
      _logo('de', '/de.png', aspectRatio: 1),
      _logo('es', '/es.png', aspectRatio: 2.5),
      _logo('it', '/it.png', aspectRatio: 3),
    ];
    expect(bestTmdbLogo(logos, 'ta-IN'), '/es.png');

    // A wide one need be no PNG, and its ratio may be an int.
    expect(
      bestTmdbLogo([
        _logo('fr', '/fr.png', aspectRatio: 0.5),
        _logo('de', '/de.jpg', aspectRatio: 2),
      ], 'ta'),
      '/de.jpg',
    );

    // None wide, a ratio that is no number among them: the first.
    expect(
      bestTmdbLogo([
        _logo('fr', '/fr.png', aspectRatio: 0.8),
        _logo('de', '/de.png', aspectRatio: '2.5'),
        _logo('es', '/es.png', aspectRatio: null),
      ], 'ta'),
      '/fr.png',
    );
  });

  test('none gives null, and an entry that is no map is passed over', () {
    expect(bestTmdbLogo(const [], 'en-US'), isNull);
    expect(
      bestTmdbLogo(const [
        null,
        '/en.png',
        42,
        ['/en.png'],
      ], 'en-US'),
      isNull,
    );

    // Passed over at every step, the last too: the first is the first map.
    expect(
      bestTmdbLogo([
        '/fr.png',
        null,
        _logo('fr', '/fr.jpg', aspectRatio: 0.5),
      ], 'ta'),
      '/fr.jpg',
    );
    expect(bestTmdbLogo([42, _logo('en', '/en.png')], 'en'), '/en.png');

    // So is one whose `file_path` is no text, or empty: it has no logo to
    // give, whatever its language.
    expect(
      bestTmdbLogo([
        {'iso_639_1': 'ta', 'file_path': null},
        {'iso_639_1': 'ta', 'file_path': 7},
        {'iso_639_1': 'ta', 'file_path': ''},
        {'iso_639_1': 'ta', 'aspect_ratio': 2.0},
        _logo('fr', '/fr.png', aspectRatio: 0.5),
      ], 'ta'),
      '/fr.png',
    );
    expect(
      bestTmdbLogo([
        {'iso_639_1': 'ta', 'aspect_ratio': 2.0},
      ], 'ta'),
      isNull,
    );
  });
}
