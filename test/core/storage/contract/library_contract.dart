/// The library group of the storage contract: adding, finding, listing and
/// removing a bookmark, the content type each row keeps, the order of the list,
/// and URLs of 250, 251 and 300 characters.
library;

import 'dart:collection';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';

import '../../../support/v2/v2_storage_service.dart';
import 'support.dart';

/// v2's key for a library row: the URL itself, or the md5 of a URL over 250
/// characters. `getLibraryItems()` lists the library in the order of these
/// keys, compared as strings, which is Hive's key order.
///
/// The key shape is spelled out in this neutral file on purpose. The order is
/// what the user sees in the library, so any backend must reproduce it, and only
/// the key can say what it is: a long URL sorts by the md5 of its text, which
/// the letters of the URL do not tell, and ahead of every `https` URL.
String _v2Key(String url) =>
    url.length <= 250 ? url : md5.convert(utf8.encode(url)).toString();

void libraryContract(ContractBackend backend) {
  V2StorageService storage() => backend.storage;

  group('library', () {
    test('a bookmark is added, found, listed and removed', () async {
      final s = storage();
      final film = sampleItem(
        filmUrl('200'),
        title: 'Film 200',
        posterUrl: imageUrl('poster'),
        bannerUrl: imageUrl('banner'),
        description: 'A description.',
        provider: 'Sample Source A',
      );
      expect(s.isInLibrary(film.url), isFalse);
      expect(s.getLibraryItems(), isEmpty);

      await s.addToLibrary(film);

      expect(s.isInLibrary(film.url), isTrue);
      expect(s.isInLibrary(filmUrl('999')), isFalse);
      final listed = s.getLibraryItems().single;
      expect(listed.title, 'Film 200');
      expect(listed.url, film.url);
      expect(listed.posterUrl, imageUrl('poster'));
      expect(listed.bannerUrl, imageUrl('banner'));
      expect(listed.description, 'A description.');
      expect(listed.contentType, MultimediaContentType.movie);
      expect(listed.provider, 'Sample Source A');

      await s.removeFromLibrary(film.url);

      expect(s.isInLibrary(film.url), isFalse);
      expect(s.getLibraryItems(), isEmpty);
      await s.removeFromLibrary(film.url); // already gone
    });

    test(
      'optional fields come back null and an empty poster stays empty',
      () async {
        final s = storage();
        await s.addToLibrary(sampleItem(filmUrl('201'), posterUrl: ''));
        final listed = s.getLibraryItems().single;
        expect(listed.posterUrl, '');
        expect(listed.bannerUrl, isNull);
        expect(listed.description, isNull);
        expect(listed.provider, isNull);
      },
    );

    test('every content type comes back as it went in', () async {
      final s = storage();
      for (final type in MultimediaContentType.values) {
        await s.addToLibrary(
          sampleItem(
            'https://films.example.test/library/${type.name}',
            type: type,
          ),
        );
      }
      final byUrl = {for (final item in s.getLibraryItems()) item.url: item};
      expect(byUrl, hasLength(MultimediaContentType.values.length));
      for (final type in MultimediaContentType.values) {
        expect(
          byUrl['https://films.example.test/library/${type.name}']?.contentType,
          type,
        );
      }
    });

    test('adding a URL again replaces its row', () async {
      final s = storage();
      await s.addToLibrary(sampleItem(filmUrl('202'), title: 'First title'));
      await s.addToLibrary(
        sampleItem(
          filmUrl('202'),
          title: 'Second title',
          description: 'Now described',
        ),
      );
      final listed = s.getLibraryItems().single;
      expect(listed.title, 'Second title');
      expect(listed.description, 'Now described');
    });

    test('removing one bookmark leaves the others', () async {
      final s = storage();
      for (final id in ['203', '204', '205']) {
        await s.addToLibrary(sampleItem(filmUrl(id)));
      }
      await s.removeFromLibrary(filmUrl('204'));
      expect(s.isInLibrary(filmUrl('203')), isTrue);
      expect(s.isInLibrary(filmUrl('204')), isFalse);
      expect(s.isInLibrary(filmUrl('205')), isTrue);
      expect(s.getLibraryItems().map((item) => item.url), [
        filmUrl('203'),
        filmUrl('205'),
      ]);
    });

    test(
      'getLibraryItems lists in v2 key order, not in the order added',
      () async {
        final s = storage();
        final shortUrls = [
          'https://films.example.test/library/b',
          'https://films.example.test/library/a',
          'https://films.example.test/library/C',
          'https://films.example.test/library/c',
        ];
        final longUrls = [
          for (final (i, length) in [251, 260, 300, 400].indexed)
            stretchUrl('https://films.example.test/library/long-$i', length),
        ];
        // A long URL's key is its md5, so its place has nothing to do with the
        // URL's own letters: the check below is only worth making if the two
        // orders differ for these URLs.
        final longByKey = [...longUrls]
          ..sort((a, b) => _v2Key(a).compareTo(_v2Key(b)));
        final longByUrl = [...longUrls]..sort();
        expect(longByKey, isNot(longByUrl));

        final added = [
          shortUrls[0],
          longUrls[2],
          shortUrls[1],
          longUrls[0],
          shortUrls[2],
          longUrls[3],
          shortUrls[3],
          longUrls[1],
        ];
        for (final url in added) {
          await s.addToLibrary(sampleItem(url));
        }

        final expected = [...added]
          ..sort((a, b) => _v2Key(a).compareTo(_v2Key(b)));
        expect(s.getLibraryItems().map((item) => item.url).toList(), expected);
        expect(
          expected.sublist(0, 4),
          unorderedEquals(longUrls),
          reason: 'md5 keys are hex digits, which sort before "https"',
        );
      },
    );

    for (final length in [250, 251, 300]) {
      test(
        'a $length-character URL can be bookmarked and unbookmarked',
        () async {
          final s = storage();
          final url = stretchUrl(
            'https://films.example.test/library/long',
            length,
          );
          expect(url.length, length);

          await s.addToLibrary(sampleItem(url, title: 'Long'));

          expect(s.isInLibrary(url), isTrue);
          expect(s.getLibraryItems().single.url, url, reason: 'listed in full');
          await s.removeFromLibrary(url);
          expect(s.isInLibrary(url), isFalse);
          expect(s.getLibraryItems(), isEmpty);
        },
      );
    }
  });
}
