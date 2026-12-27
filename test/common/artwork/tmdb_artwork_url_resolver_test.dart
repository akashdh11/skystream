import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show ArtworkKind, ArtworkUrlResolver;
import 'package:sky_core/sky_core.dart' show TmdbConfig;
import 'package:skystream/common/artwork/tmdb_artwork_url_resolver.dart';

/// The root of every URL the resolver answers with.
const _tmdb = 'https://image.tmdb.org/t/p';

/// The sizes TMDB offers each kind, smallest first, and how wide each makes a
/// picture of that kind. They are the plan's (1F Global Constraints), written
/// out here apart from the resolver's own tables, so that a slip in either one
/// shows. `original` has no width and follows the last size of every list.
const _documented = <ArtworkKind, List<(String, int)>>{
  ArtworkKind.poster: [
    ('w92', 92),
    ('w154', 154),
    ('w185', 185),
    ('w342', 342),
    ('w500', 500),
    ('w780', 780),
  ],
  // A poster's own sizes: its light is made of the poster.
  ArtworkKind.posterLight: [
    ('w92', 92),
    ('w154', 154),
    ('w185', 185),
    ('w342', 342),
    ('w500', 500),
    ('w780', 780),
  ],
  ArtworkKind.card: [('w300', 300), ('w780', 780), ('w1280', 1280)],
  ArtworkKind.backdrop: [('w300', 300), ('w780', 780), ('w1280', 1280)],
  ArtworkKind.logo: [
    ('w45', 45),
    ('w92', 92),
    ('w154', 154),
    ('w185', 185),
    ('w300', 300),
    ('w500', 500),
  ],
  // `h632` is a height: 421 is the width of a 2:3 picture that tall.
  ArtworkKind.avatar: [('w45', 45), ('w185', 185), ('h632', 421)],
  ArtworkKind.still: [
    ('w92', 92),
    ('w185', 185),
    ('w300', 300),
    ('w780', 780),
    ('w1280', 1280),
  ],
};

void main() {
  const r = TmdbArtworkUrlResolver();
  String res(String url, ArtworkKind k, int w) =>
      r.resolve(url, kind: k, physicalWidth: w);
  String size(String url) => url.split('/')[5];

  test('rewrites the URLs TmdbConfig builds, in both size sets', () {
    // TmdbConfig is global state: leave the standard sizes behind.
    addTearDown(() => TmdbConfig.configure(highRes: false));
    for (final highRes in [false, true]) {
      TmdbConfig.configure(highRes: highRes);
      expect(
        res('${TmdbConfig.posterSizeUrl}/p.jpg', ArtworkKind.poster, 336),
        'https://image.tmdb.org/t/p/w342/p.jpg',
      );
      expect(
        res('${TmdbConfig.backdropSizeUrl}/b.jpg', ArtworkKind.backdrop, 1920),
        'https://image.tmdb.org/t/p/original/b.jpg',
      );
      expect(
        res('${TmdbConfig.profileSizeUrl}/c.jpg', ArtworkKind.avatar, 216),
        'https://image.tmdb.org/t/p/h632/c.jpg',
      );
      expect(
        res('${TmdbConfig.imageBaseUrl}/s.jpg', ArtworkKind.still, 208),
        'https://image.tmdb.org/t/p/w300/s.jpg',
      );
    }
  });

  test('the smallest documented size at least as wide as the drawn width, per kind', () {
    const u = 'https://image.tmdb.org/t/p/w500/x.jpg';
    expect(
      [
        for (final w in [1, 92, 93, 176, 224, 336, 343, 780, 781])
          size(res(u, ArtworkKind.poster, w)),
      ],
      [
        'w92',
        'w92',
        'w154',
        'w185',
        'w342',
        'w342',
        'w500',
        'w780',
        'original',
      ],
    );
    expect(
      [
        for (final w in [300, 384, 603, 1280, 1920])
          size(res(u, ArtworkKind.card, w)),
      ],
      ['w300', 'w780', 'w780', 'w1280', 'original'],
    );
    expect(
      [
        for (final w in [45, 185, 216, 421, 422])
          size(res(u, ArtworkKind.avatar, w)),
      ],
      ['w45', 'w185', 'h632', 'h632', 'original'],
    );
    expect(
      [
        for (final w in [208, 300, 384, 1280, 1281])
          size(res(u, ArtworkKind.still, w)),
      ],
      ['w300', 'w300', 'w780', 'w1280', 'original'],
    );
    expect(
      [
        for (final w in [45, 480, 500, 501]) size(res(u, ArtworkKind.logo, w)),
      ],
      ['w45', 'w500', 'w500', 'original'],
    );
  });

  test("SVG logos switch to TMDB's PNG rendition, served at every size", () {
    expect(
      res(
        'https://image.tmdb.org/t/p/original/wwemzKWzjKYJFfCeiB57q3r4Bcm.svg',
        ArtworkKind.logo,
        480,
      ),
      'https://image.tmdb.org/t/p/w500/wwemzKWzjKYJFfCeiB57q3r4Bcm.png',
    );
  });

  test('everything else is used as given; http becomes https; a zero width changes nothing', () {
    for (final u in [
      'https://posters.example/poster/medium/tt0111161/img',
      'https://cdn.example/t/p/w500/x.jpg',
      '',
      'not a url',
    ]) {
      expect(res(u, ArtworkKind.poster, 336), u);
    }
    expect(
      res('http://image.tmdb.org/t/p/w780/p.jpg', ArtworkKind.poster, 336),
      'https://image.tmdb.org/t/p/w342/p.jpg',
    );
    expect(
      res('https://image.tmdb.org/t/p/w500/p.jpg', ArtworkKind.poster, 0),
      'https://image.tmdb.org/t/p/w500/p.jpg',
    );
  });

  test('each size is chosen from the first width that needs it up to its own width', () {
    // A kind added to the kit has to be written out in _documented first.
    expect(_documented.keys, unorderedEquals(ArtworkKind.values));
    const u = '$_tmdb/w500/x.jpg';
    for (final MapEntry(key: kind, value: sizes) in _documented.entries) {
      expect(size(res(u, kind, 1)), sizes.first.$1, reason: '$kind at 1');
      for (var i = 0; i < sizes.length; i++) {
        final (segment, width) = sizes[i];
        final after = i + 1 < sizes.length ? sizes[i + 1].$1 : 'original';
        expect(size(res(u, kind, width)), segment, reason: '$kind at $width');
        expect(
          size(res(u, kind, width + 1)),
          after,
          reason: '$kind at ${width + 1}',
        );
      }
    }
  });

  test('the size a URL was built with is replaced, whichever it was', () {
    for (final built in [
      'w45',
      'w92',
      'w342',
      'w500',
      'w780',
      'w1280',
      'h632',
      'original',
      'w9999',
    ]) {
      expect(
        res('$_tmdb/$built/p.jpg', ArtworkKind.poster, 336),
        '$_tmdb/w342/p.jpg',
        reason: built,
      );
    }
  });

  test(
    'a query and a fragment stay as given, a line break in them included',
    () {
      for (final tail in [
        '?language=en',
        '#top',
        '?language=en&v=2#top',
        // Nothing after the break is dropped, and the URL is rewritten all the
        // same: the tail is whatever follows the file, in any characters.
        '?language=en\nextra',
        '#top\r\n#again',
      ]) {
        expect(
          res('$_tmdb/w780/p.jpg$tail', ArtworkKind.poster, 336),
          '$_tmdb/w342/p.jpg$tail',
          reason: tail,
        );
      }
    },
  );

  test('only a logo swaps its SVG: every other kind keeps its extension', () {
    const widthIs480 = {
      ArtworkKind.poster: 'w500',
      ArtworkKind.posterLight: 'w500',
      ArtworkKind.card: 'w780',
      ArtworkKind.backdrop: 'w780',
      ArtworkKind.avatar: 'original',
      ArtworkKind.still: 'w780',
    };
    for (final MapEntry(key: kind, value: segment) in widthIs480.entries) {
      expect(
        res('$_tmdb/original/l.svg', kind, 480),
        '$_tmdb/$segment/l.svg',
        reason: '$kind',
      );
    }
    expect(
      widthIs480.keys.toSet(),
      {...ArtworkKind.values}..remove(ArtworkKind.logo),
    );
  });

  test('a logo SVG becomes the PNG of the same name, at any size, query and '
      'fragment kept', () {
    expect(
      res('$_tmdb/original/l.svg', ArtworkKind.logo, 45),
      '$_tmdb/w45/l.png',
    );
    expect(
      res('$_tmdb/w500/l.svg', ArtworkKind.logo, 501),
      '$_tmdb/original/l.png',
    );
    expect(
      res('$_tmdb/original/l.svg?language=en', ArtworkKind.logo, 480),
      '$_tmdb/w500/l.png?language=en',
    );
    expect(
      res('$_tmdb/original/l.svg#top', ArtworkKind.logo, 480),
      '$_tmdb/w500/l.png#top',
    );
  });

  test('a logo that is no SVG keeps its extension, and only a closing .svg '
      'counts', () {
    for (final file in ['l.png', 'l.jpg', 'l.svg.jpg', 'l.svgz', 'svg/l.png']) {
      expect(
        res('$_tmdb/original/$file', ArtworkKind.logo, 480),
        '$_tmdb/w500/$file',
        reason: file,
      );
    }
  });

  test(
    'a URL that is not one of TMDB\'s image URLs is used exactly as given',
    () {
      const root = 'https://image.tmdb.org/t/p/';
      for (final u in [
        'http://cdn.example/t/p/w500/x.jpg',
        // TMDB's URL inside another host's, and behind a space.
        'https://proxy.example/get?u=$_tmdb/w500/x.jpg',
        ' $_tmdb/w500/x.jpg',
        // Each character of the scheme, host and path before the size matters.
        for (var i = 0; i < root.length; i++)
          '${root.replaceRange(i, i + 1, 'X')}w500/x.jpg',
      ]) {
        expect(res(u, ArtworkKind.poster, 336), u);
      }
    },
  );

  test('a size or a file the URL shape does not hold is left alone', () {
    for (final u in [
      // A crop that TMDB's own site asks for: not one of the three shapes.
      '$_tmdb/w227_and_h127_face/x.jpg',
      '$_tmdb/w/x.jpg',
      '$_tmdb/h/x.jpg',
      '$_tmdb/w500x/x.jpg',
      '$_tmdb/originals/x.jpg',
      // No slash between the size and the file: a path built without its own.
      '$_tmdb/w500x.jpg',
      // No file at all.
      '$_tmdb/w500',
      '$_tmdb/w500/',
      '$_tmdb/w500/?language=en',
      '$_tmdb/w500/#top',
    ]) {
      expect(res(u, ArtworkKind.poster, 336), u);
    }
  });

  test('a width below 1 changes nothing, whatever the URL or the kind', () {
    for (final w in [0, -1, -500]) {
      for (final u in [
        'http://image.tmdb.org/t/p/w500/p.jpg',
        '$_tmdb/original/l.svg',
        '$_tmdb/w780/p.jpg?language=en',
      ]) {
        for (final kind in ArtworkKind.values) {
          expect(res(u, kind, w), u, reason: '$kind at $w');
        }
      }
    }
  });

  test('is a kit ArtworkUrlResolver, which the kit calls as one', () {
    const ArtworkUrlResolver asKit = TmdbArtworkUrlResolver();
    expect(
      asKit.resolve(
        '$_tmdb/w780/p.jpg',
        kind: ArtworkKind.poster,
        physicalWidth: 336,
      ),
      '$_tmdb/w342/p.jpg',
    );
  });
}
