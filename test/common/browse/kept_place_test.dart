// Plan 3E (Task 3E-1b; Ruling 3E-4; the owner's decision of 2026-11-25): the
// place a card keeps when the list it is in is replaced in place, as a grid's
// stale list is by its background refresh.
//
// - keptPlaceOf: the card's title in the new list, at its first place there;
//   else the card now at its place, when the new list is that long; else
//   none, and the caller takes the first card. An index outside the old list
//   has none.
// - sameTitleOf: two targets' queries compared without their names, so a
//   title is the same whatever a listing calls it, and two at two addresses,
//   or of two kinds, are not.
//
// Every address is synthetic.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:skystream/common/browse/browse_item.dart';
import 'package:skystream/common/browse/kept_place.dart';

/// The plugin the provider titles here are from.
const _plugin = ExtensionId(ExtensionSystem.skystream, 'com.example.place');

/// A provider title at [path] on the synthetic site, named [name].
ProviderTitle _title(String path, {String? name}) =>
    ProviderTitle(_plugin, 'https://site.test/title/$path', name: name);

/// An item of the title at [path], as a listing that calls it [name] shows
/// it.
BrowseItem _item(String path, {String? name}) => BrowseItem(
  title: name ?? path,
  target: _title(path, name: name ?? path),
);

void main() {
  final a = _item('a');
  final b = _item('b');
  final c = _item('c');
  final x = _item('x');
  final y = _item('y');
  final z = _item('z');

  test("the card's new place when it moved", () {
    expect(keptPlaceOf([a, b, c], [c, a, b], 0), 1);
    expect(keptPlaceOf([a, b, c], [c, a, b], 1), 2);
    expect(keptPlaceOf([a, b, c], [c, a, b], 2), 0);
    // Into a longer list, and out of reach of its old place.
    expect(keptPlaceOf([a, b, c], [x, y, z, x, y, b], 1), 5);
    // Its first place, when the new list has it twice.
    expect(keptPlaceOf([a, b, c], [x, b, b], 1), 1);
    // The new listing calls it something else: the same title.
    expect(keptPlaceOf([a, b, c], [x, _item('a', name: 'A (2024)')], 0), 1);
    // Where it was, when it is still there.
    expect(keptPlaceOf([a, b, c], [a, b, c], 2), 2);
  });

  test('the card now at its place when it went', () {
    expect(keptPlaceOf([a, b, c], [x, y, z], 1), 1);
    expect(keptPlaceOf([a, b, c], [x, y, z], 0), 0);
    expect(keptPlaceOf([a, b, c], [x, y, z], 2), 2);
    // A title of the same name at another address is another title.
    expect(keptPlaceOf([a, b, c], [x, y, _item('elsewhere', name: 'b')], 1), 1);
  });

  test(
    "none past the new list's end, and none for an index outside the old list",
    () {
      // The card went, and the new list is shorter than its place.
      expect(keptPlaceOf([a, b, c], [x], 2), isNull);
      expect(keptPlaceOf([a, b, c], [x, y], 2), isNull);
      expect(keptPlaceOf([a, b, c], const [], 0), isNull);
      // No card at the index in the old list, whatever the new one holds.
      expect(keptPlaceOf([a, b, c], [a, b, c, x], 3), isNull);
      expect(keptPlaceOf([a, b, c], [a, b, c], -1), isNull);
      expect(keptPlaceOf(const [], [a], 0), isNull);
    },
  );

  test(
    'a title is the same whatever its name says, and not across addresses or '
    'kinds',
    () {
      // Whatever the name says, or none.
      final pairs = <(TitleTarget, TitleTarget, bool)>[
        (_title('a', name: 'A'), _title('a', name: 'A (2024)'), true),
        (_title('a', name: 'A'), _title('a'), true),
        (_title('a', name: 'A'), _title('a', name: '  '), true),
        (
          const StremioTitle('movie', 'tt1', name: 'One'),
          const StremioTitle('movie', 'tt1'),
          true,
        ),
        (
          const TmdbTitle(TmdbKind.tv, 7, name: 'Seven'),
          const TmdbTitle(TmdbKind.tv, 7, name: 'Sept'),
          true,
        ),
        (const AniListTitle(5, name: 'Five'), const AniListTitle(5), true),
        // Not across addresses, nor what else names the title.
        (_title('a', name: 'Same'), _title('b', name: 'Same'), false),
        (
          const ProviderTitle(_plugin, 'https://site.test/title/a'),
          const ProviderTitle(
            _plugin,
            'https://site.test/title/a',
            provider: 'mirror',
          ),
          false,
        ),
        (
          const ProviderTitle(_plugin, 'https://site.test/title/a'),
          const ProviderTitle(
            ExtensionId(ExtensionSystem.cloudstream, 'com.example.place'),
            'https://site.test/title/a',
          ),
          false,
        ),
        (
          const StremioTitle('movie', 'tt1'),
          const StremioTitle('movie', 'tt2'),
          false,
        ),
        (
          const StremioTitle('movie', 'tt1', addonRef: '0123456789abcdef'),
          const StremioTitle('movie', 'tt1', addonRef: 'fedcba9876543210'),
          false,
        ),
        // Nor across kinds: of one id, a film and a series of TMDB's, a
        // title of TMDB's and AniList's, or a Stremio meta and TMDB's.
        (
          const TmdbTitle(TmdbKind.movie, 7, name: 'Seven'),
          const TmdbTitle(TmdbKind.tv, 7, name: 'Seven'),
          false,
        ),
        (const TmdbTitle(TmdbKind.movie, 5), const AniListTitle(5), false),
        (
          const StremioTitle('movie', '5', name: 'Five'),
          const TmdbTitle(TmdbKind.movie, 5, name: 'Five'),
          false,
        ),
        (_title('5', name: 'Five'), const AniListTitle(5, name: 'Five'), false),
      ];
      for (final (first, second, same) in pairs) {
        expect(sameTitleOf(first, second), same, reason: '$first, $second');
        expect(sameTitleOf(second, first), same, reason: '$second, $first');
      }
    },
  );
}
