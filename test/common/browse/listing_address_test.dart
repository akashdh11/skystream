// Plan 3E (Ruling 3E-41(a); Task 3E-5's concern 9): the one rule for the
// address a card or a slide lists its title by, which its bookmark is made
// from and its state read by (R3-15). The grid page's cards, Home's hero and
// Home's rails share it.
//
// Plan 3F (Task 3F-5; Ruling 3F-6): an AniList title is listed by
// anilist:<id>, an address, never a history key.
//
// Every package, address and id is made up.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show
        AniListTitle,
        ExtensionId,
        ExtensionSystem,
        ProviderTitle,
        StremioTitle,
        TmdbKind,
        TmdbTitle,
        parseTmdbKey,
        titleKeyOf;
import 'package:skystream/common/browse/listing_address.dart';

/// A SkyStream plugin that lists titles.
const _plugin = ExtensionId(
  ExtensionSystem.skystream,
  'dev.skystream.listing.alpha',
);

void main() {
  test("a provider title is listed by its own address, whatever its name or "
      'its sub-provider', () {
    expect(
      listingAddressOf(
        const ProviderTitle(
          _plugin,
          'https://listing.test/title/1',
          name: 'Name One',
        ),
      ),
      'https://listing.test/title/1',
    );
    expect(
      listingAddressOf(
        const ProviderTitle(
          _plugin,
          'https://listing.test/title/1',
          provider: 'sub',
          name: 'Another Name',
        ),
      ),
      'https://listing.test/title/1',
      reason: 'the name and the sub-provider give no address',
    );
    expect(
      listingAddressOf(
        const ProviderTitle(_plugin, 'https://listing.test/title/2'),
      ),
      'https://listing.test/title/2',
      reason: 'a title with no name',
    );
  });

  test(
    "a Stremio title is listed by its key, its meta's id, never its name",
    () {
      expect(
        listingAddressOf(
          const StremioTitle('movie', 'tt0000001', name: 'A Stremio Film'),
        ),
        'tt0000001',
      );
      expect(
        listingAddressOf(const StremioTitle('series', 'tt0000002')),
        'tt0000002',
      );
    },
  );

  test('a TMDB title is listed by its key, of its kind and id, never its '
      'name', () {
    expect(
      listingAddressOf(
        const TmdbTitle(TmdbKind.movie, 101, name: 'A TMDB Film'),
      ),
      'tmdb:movie:101',
    );
    expect(
      listingAddressOf(const TmdbTitle(TmdbKind.tv, 202, name: 'A Series')),
      'tmdb:tv:202',
    );
    // An id no key holds: no address, so no bookmark.
    expect(
      listingAddressOf(const TmdbTitle(TmdbKind.movie, 0, name: 'Zero')),
      isNull,
    );
  });

  test("an AniList title's address is anilist:<id>, never a history key", () {
    // The form aniListItemOf gives and Continue watching reads: a bookmark
    // made from an Anime card keeps it, and the card reads its state by it.
    expect(listingAddressOf(const AniListTitle(303)), 'anilist:303');
    expect(
      listingAddressOf(const AniListTitle(303, name: 'An Anime')),
      'anilist:303',
      reason: 'its name is no address',
    );
    expect(listingAddressOf(const AniListTitle(1)), 'anilist:1');
    expect(
      listingAddressOf(const AniListTitle(999999999)),
      'anilist:999999999',
    );
    // No TMDB key either, which is what its checked load keys it by.
    expect(parseTmdbKey(listingAddressOf(const AniListTitle(303))!), isNull);
  });

  test("an AniList title's titleKeyOf stays null", () {
    // Its key is only its checked load's (3K's M8): the address a card lists
    // it by is never its key.
    expect(titleKeyOf(const AniListTitle(303)), isNull);
    expect(titleKeyOf(const AniListTitle(303, name: 'An Anime')), isNull);
  });

  test('a blank address gives none, so no bookmark is offered', () {
    expect(listingAddressOf(const ProviderTitle(_plugin, '')), isNull);
    expect(
      listingAddressOf(const ProviderTitle(_plugin, '   ', name: 'Blank')),
      isNull,
    );
    expect(listingAddressOf(const StremioTitle('movie', '')), isNull);
    expect(
      listingAddressOf(const StremioTitle('movie', ' \t', name: 'Blank')),
      isNull,
    );
  });

  test('an address with spaces round it is kept as it is: only a blank one '
      'gives none', () {
    expect(
      listingAddressOf(
        const ProviderTitle(_plugin, ' https://listing.test/title/3 '),
      ),
      ' https://listing.test/title/3 ',
    );
  });
}
