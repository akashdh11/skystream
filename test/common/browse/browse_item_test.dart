// Plan 3B (Task 3B-4; Ruling 3B-8): BrowseItem, what a rail, a grid cell or a
// hero slide shows. It is a value, equal by every field and its art headers by
// their entries, and its toString names the title and the target alone, so a
// log never holds an art address or a header. Every address is synthetic.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:skystream/common/browse/browse_item.dart';

const _plugin = ExtensionId(ExtensionSystem.skystream, 'com.example.plugin');

/// The item's title, at an address whose path and query no log may hold.
const _target = ProviderTitle(
  _plugin,
  'https://site.test/title/dune?key=abc123',
  name: 'Dune',
);

/// The art's headers, one of which holds a token.
const _headers = {
  'Referer': 'https://site.test/',
  'Authorization': 'Bearer art-t0ken',
};

/// An item with every field given. Each argument replaces one, null included.
BrowseItem _item({
  String title = 'Dune',
  TitleTarget target = _target,
  String? posterUrl = 'https://img.test/poster/dune.jpg?sig=p0ster',
  String? backdropUrl = 'https://img.test/backdrop/dune.jpg?sig=backdr0p',
  String? logoUrl = 'https://img.test/logo/dune.png?sig=l0go',
  Map<String, String>? artHeaders = _headers,
  MultimediaContentType? type = MultimediaContentType.movie,
  int? year = 2021,
  String? years = '2021–2024',
  double? score = 8.1,
  bool landscape = false,
}) => BrowseItem(
  title: title,
  target: target,
  posterUrl: posterUrl,
  backdropUrl: backdropUrl,
  logoUrl: logoUrl,
  artHeaders: artHeaders,
  type: type,
  year: year,
  years: years,
  score: score,
  landscape: landscape,
);

void main() {
  test('equality covers every field, the headers by their entries', () {
    final item = _item();
    // Built at run time, its headers a new map in the other order.
    final same = _item(
      artHeaders: {
        'Authorization': 'Bearer art-t0ken',
        'Referer': 'https://site.test/',
      },
    );
    expect(identical(same, item), isFalse);
    expect(same, item);
    expect(same.hashCode, item.hashCode);
    expect({item, same}, hasLength(1));

    final others = <String, BrowseItem>{
      'title': _item(title: 'Dune: Part Two'),
      'target': _item(
        target: const ProviderTitle(
          _plugin,
          'https://site.test/title/dune-2',
          name: 'Dune',
        ),
      ),
      'posterUrl': _item(posterUrl: 'https://img.test/poster/other.jpg'),
      'no posterUrl': _item(posterUrl: null),
      'backdropUrl': _item(backdropUrl: 'https://img.test/backdrop/other.jpg'),
      'no backdropUrl': _item(backdropUrl: null),
      'logoUrl': _item(logoUrl: 'https://img.test/logo/other.png'),
      'no logoUrl': _item(logoUrl: null),
      "a header's value": _item(
        artHeaders: {
          'Referer': 'https://site.test/',
          'Authorization': 'Bearer other',
        },
      ),
      "a header's name": _item(
        artHeaders: {
          'Referer': 'https://site.test/',
          'Cookie': 'Bearer art-t0ken',
        },
      ),
      'a header more': _item(artHeaders: {..._headers, 'X-Extra': '1'}),
      'a header fewer': _item(artHeaders: {'Referer': 'https://site.test/'}),
      'no headers': _item(artHeaders: null),
      'type': _item(type: MultimediaContentType.series),
      'no type': _item(type: null),
      'year': _item(year: 2024),
      'no year': _item(year: null),
      'years': _item(years: '2021–'),
      'no years': _item(years: null),
      'score': _item(score: 7.9),
      'no score': _item(score: null),
      'landscape': _item(landscape: true),
    };
    for (final MapEntry(key: what, value: other) in others.entries) {
      expect(other, isNot(item), reason: what);
      expect(item, isNot(other), reason: '$what, the other way round');
      expect(other.hashCode, isNot(item.hashCode), reason: '$what: hashCode');
    }
  });

  test("a picture is a poster's shape, and a title has no years, unless its "
      'source says so', () {
    const item = BrowseItem(title: 'Dune', target: _target);
    expect(item.landscape, isFalse);
    expect(item.years, isNull);
  });

  // Plan 3S, decision 22: a landscape card's picture, for a row or a grid of
  // them.
  test("a wide card shows the poster where that is wide, else the backdrop, "
      'and what there is where the other is missing', () {
    const poster = 'https://img.test/poster.jpg';
    const backdrop = 'https://img.test/backdrop.jpg';
    for (final (landscape, posterUrl, backdropUrl, wide) in [
      (true, poster, backdrop, poster),
      (true, null, backdrop, backdrop),
      (false, poster, backdrop, backdrop),
      (false, poster, null, poster),
      (false, null, null, null),
    ]) {
      expect(
        _item(
          landscape: landscape,
          posterUrl: posterUrl,
          backdropUrl: backdropUrl,
        ).wideUrl,
        wide,
        reason: 'landscape $landscape, $posterUrl, $backdropUrl',
      );
    }
  });

  test('toString gives the title and the target, and no art address', () {
    final item = _item();
    expect(item.toString(), 'BrowseItem(Dune, $_target)');
    expect(
      '$_target',
      contains('https://site.test/…'),
      reason: "the target's own toString cuts its address to the host",
    );
    final text = item.toString();
    for (final kept in [
      'img.test',
      'sig=',
      'p0ster',
      'backdr0p',
      'l0go',
      'Referer',
      'Authorization',
      'Bearer',
      'art-t0ken',
      '/title/dune',
      'key=abc123',
      'movie',
      '2021',
      '8.1',
    ]) {
      expect(text, isNot(contains(kept)), reason: kept);
    }

    // A title that quotes an address has it cut to its host too.
    final quoted = _item(
      title: 'Dune, at https://leak.test/watch/dune?token=s3cret',
    ).toString();
    expect(quoted, startsWith('BrowseItem(Dune, at https://leak.test/…'));
    expect(quoted, isNot(contains('s3cret')));
    expect(quoted, isNot(contains('/watch')));
    expect(quoted, contains('$_target'));
  });
}
