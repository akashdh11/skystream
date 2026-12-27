// Plan 3S (Task 3S-8; decision 22): the one place that makes a card of an
// add-on's catalog entry, for Search, Explore's rows and a catalog's grid.
// Every name, address and add-on is made up.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show MultimediaContentType, StremioTitle;
import 'package:sky_extensions/sky_extensions.dart' show StremioMetaPreview;
import 'package:skystream/common/browse/browse_item.dart';
import 'package:skystream/common/extensions/stremio_browse_items.dart';

const _ref = '0123456789abcdef';

/// An entry as an add-on's catalog sends it, [fields] over an id, a type and
/// a name, made a card.
BrowseItem _item(Map<String, Object?> fields) => stremioBrowseItemOf(
  StremioMetaPreview.fromJson({
    'id': 'tt1',
    'type': 'movie',
    'name': 'Made-up',
    ...fields,
  }),
  addonRef: _ref,
);

void main() {
  test('a card has its title, its art, its type and year, and opens the title '
      "of its add-on's ref", () {
    expect(
      _item({
        'poster': 'https://img.test/p.jpg',
        'background': 'https://img.test/b.jpg',
        'logo': 'https://img.test/l.png',
        'releaseInfo': '2021',
        'imdbRating': '8.1',
      }),
      const BrowseItem(
        title: 'Made-up',
        target: StremioTitle('movie', 'tt1', addonRef: _ref, name: 'Made-up'),
        posterUrl: 'https://img.test/p.jpg',
        backdropUrl: 'https://img.test/b.jpg',
        logoUrl: 'https://img.test/l.png',
        type: MultimediaContentType.movie,
        year: 2021,
      ),
    );
  });

  test('a picture that is missing or blank is none', () {
    for (final blank in [null, '', '  ']) {
      final item = _item({'poster': blank, 'background': blank, 'logo': blank});
      expect(item.posterUrl, isNull);
      expect(item.backdropUrl, isNull);
      expect(item.logoUrl, isNull);
    }
  });

  test('its picture is landscape only when its add-on says so', () {
    expect(_item({'posterShape': 'landscape'}).landscape, isTrue);
    expect(_item({'posterShape': ' Landscape '}).landscape, isTrue);
    for (final shape in [null, 'poster', 'square', 'regular', '', 7]) {
      expect(
        _item({'posterShape': shape}).landscape,
        isFalse,
        reason: '$shape',
      );
    }
  });

  test('its years are as sent while they are a range', () {
    const sent = {
      '2021–2024': '2021–2024',
      '2024–': '2024–',
      '2021-2024': '2021-2024',
      '2024-': '2024-',
      ' 2021 – 2024 ': '2021 – 2024',
      '2021': null,
      '2024-05-01': null,
      '2024-05': null,
      'In cinemas': null,
      '': null,
    };
    for (final MapEntry(key: info, value: years) in sent.entries) {
      expect(_item({'releaseInfo': info}).years, years, reason: '"$info"');
    }
    expect(_item({'releaseInfo': '2021–2024'}).year, 2021);
    expect(_item({}).years, isNull);

    // An add-on may write the range as its year.
    expect(_item({'year': '2005–2013'}).years, '2005–2013');
    expect(_item({'year': 2005}).years, isNull);
    expect(
      _item({'releaseInfo': '2005', 'year': '2005–2013'}).years,
      '2005–2013',
    );
  });

  test('its type is the one it names, in capitals too, a channel a livestream, '
      'any other none', () {
    const types = {
      'movie': MultimediaContentType.movie,
      'series': MultimediaContentType.series,
      'anime': MultimediaContentType.anime,
      'tv': MultimediaContentType.livestream,
      'channel': MultimediaContentType.livestream,
      'show': MultimediaContentType.series,
      'TV': MultimediaContentType.livestream,
      'Channel': MultimediaContentType.livestream,
      'Series': MultimediaContentType.series,
      'other': null,
      'Collection': null,
    };
    for (final MapEntry(key: name, value: type) in types.entries) {
      final item = _item({'type': name});
      expect(item.type, type, reason: name);
      expect((item.target as StremioTitle).type, name, reason: 'kept as sent');
    }
  });
}
