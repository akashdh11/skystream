// Which titles friends on Discord may see: those with a page of their own that are
// certainly for everybody.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show ExtensionId, ExtensionSystem, MultimediaItem;
import 'package:sky_data/sky_data.dart' show ExtensionIds;
import 'package:sky_extensions/sky_extensions.dart'
    show
        StremioAddon,
        StremioBehaviorHints,
        StremioBuiltIns,
        StremioCatalog,
        StremioManifest,
        kStremioItemSource;
import 'package:skystream/app/discord/discord_titles.dart';

const _own = 'https://addon.test/manifest.json';

StremioAddon _addon(String url, StremioManifest? manifest) => StremioAddon(
  id: ExtensionIds.stremio(url),
  manifestUrl: url,
  manifest: manifest,
);

final _clean = _addon(_own, const StremioManifest(types: ['movie']));

MultimediaItem _item({
  String title = 'Harbour Lights',
  String url = 'https://made.up/1',
  String? provider,
  String? source,
  String? addonUrl,
  String? addonType,
  bool isAdult = false,
}) => MultimediaItem(
  title: title,
  url: url,
  posterUrl: '',
  provider: provider,
  source: source,
  addonUrl: addonUrl,
  addonType: addonType,
  isAdult: isAdult,
);

MultimediaItem _addonsItem({
  String title = 'Harbour Lights',
  String id = 'tt0000001',
  String? of = _own,
  String? type,
  bool isAdult = false,
}) => _item(
  title: title,
  url: id,
  source: kStremioItemSource,
  addonUrl: of,
  addonType: type,
  isAdult: isAdult,
);

Future<bool> _may(
  MultimediaItem item, {
  bool? saysAdult = false,
  String? name = 'FooStream',
  List<StremioAddon>? addons,
}) => isForDiscord(
  item,
  check: (_) async => saysAdult,
  addons: () async => addons,
  nameOf: (_) async => name,
);

void main() {
  test("TMDB's titles", () async {
    MultimediaItem film({bool isAdult = false}) =>
        _item(url: 'tmdb:movie:42', source: 'tmdb', isAdult: isAdult);
    expect(await _may(film()), isTrue);
    expect(await _may(film(isAdult: true)), isFalse);
    // One that an extension calls TMDB's.
    final said = _item(
      url: 'tmdb:movie:42',
      source: 'tmdb',
      provider: 'up.made.provider',
    );
    expect(await _may(said), isTrue);
    expect(await _may(said, saysAdult: true), isFalse);
    expect(await _may(said, saysAdult: null), isFalse);
    // Also by a name that isn't an id, but not by one of the player's own words.
    MultimediaItem stamped(String? provider) =>
        _item(url: 'tmdb:movie:42', source: 'tmdb', provider: provider);
    expect(await _may(stamped('FooStream'), saysAdult: null), isFalse);
    for (final own in [null, '', 'Unknown']) {
      expect(await _may(stamped(own), saysAdult: null), isTrue, reason: own);
    }
  });

  test('a title of an extension that says it has none for adults', () async {
    final item = _item(provider: 'up.made.provider');
    final asked = <ExtensionId>[];
    expect(
      await isForDiscord(
        item,
        check: (plugin) async {
          asked.add(plugin);
          return false;
        },
        addons: () async => fail('it is not an add-on'),
        nameOf: (plugin) async => plugin.id,
      ),
      isTrue,
    );
    expect(asked.single.system, ExtensionSystem.skystream);
    expect(await _may(item, saysAdult: true), isFalse);
    // It hasn't said it.
    expect(await _may(item, saysAdult: null), isFalse);
    expect(
      await _may(_item(provider: 'up.made.provider', isAdult: true)),
      isFalse,
    );
  });

  test(
    'a title of an add-on, with none for adults among the add-ons',
    () async {
      expect(await _may(_addonsItem(), addons: [_clean]), isTrue);
      expect(
        await _may(_addonsItem(of: StremioBuiltIns.cinemetaUrl), addons: []),
        isTrue,
      );
      expect(await _may(_addonsItem(isAdult: true), addons: [_clean]), isFalse);
      for (final (addons, why) in [
        (null, 'nobody can say it'),
        (<StremioAddon>[], 'it is gone'),
        ([_addon(_own, null)], 'it says nothing of itself'),
        (
          [
            _addon(
              _own,
              const StremioManifest(
                behaviorHints: StremioBehaviorHints(adult: true),
              ),
            ),
          ],
          'it says that it is for adults',
        ),
        (
          [
            _clean,
            _addon(
              'https://other-addon.test/manifest.json',
              const StremioManifest(
                catalogs: [StremioCatalog(type: 'NSFW', id: 'a', name: 'A')],
              ),
            ),
          ],
          'another one for adults can have listed it',
        ),
      ]) {
        expect(await _may(_addonsItem(), addons: addons), isFalse, reason: why);
      }
      expect(
        await _may(_addonsItem(of: null), addons: [_clean]),
        isFalse,
        reason: 'nobody knows which one described it',
      );
      expect(
        await _may(
          _addonsItem(),
          addons: [
            _clean,
            _addon('https://other-addon.test/manifest.json', null),
          ],
        ),
        isFalse,
        reason: 'another one says nothing of itself',
      );
      expect(
        await _may(_addonsItem(type: 'porn'), addons: [_clean]),
        isFalse,
        reason: 'its own type is for adults',
      );
    },
  );

  test("an add-on's title only by an id that others know", () async {
    for (final (id, isShown) in [
      ('tt0000001', true),
      ('tmdb:42', true),
      ('kitsu:7', true),
      ('realdebrid:ABC123', false),
      ('made-up:1', false),
    ]) {
      expect(
        await _may(_addonsItem(id: id), addons: [_clean]),
        isShown,
        reason: id,
      );
    }
  });

  test("no title that has its extension's name in it", () async {
    const title = 'Harbour Lights - foostream';
    expect(
      await _may(_item(title: title, provider: 'up.made.provider')),
      isFalse,
    );
    // Its provider's own name, and an extension whose name isn't known.
    expect(
      await _may(
        _item(title: title, provider: 'up.made::FooStream'),
        name: 'Up',
      ),
      isFalse,
    );
    expect(
      await _may(_item(provider: 'up.made.provider'), name: null),
      isFalse,
    );
    final named = _addon(_own, const StremioManifest(name: 'FooStream'));
    expect(await _may(_addonsItem(title: title), addons: [named]), isFalse);
    expect(await _may(_addonsItem(), addons: [named]), isTrue);
  });

  test(
    "none of AniList's own, which don't say whether they are for adults",
    () async {
      expect(await _may(_item(url: 'anilist:42', source: 'anilist')), isFalse);
    },
  );

  test('nothing that only a file or a pasted link has', () async {
    for (final (url, provider) in [
      ('/Users/me/Films/a.mkv', null),
      ('file:///Users/me/a.mkv', 'Local'),
      (r'C:\Films\a.mkv', 'Local'),
      ('magnet:?xt=urn:btih:1', 'Torrent'),
      ('https://made.up/a.mp4', null),
      ('https://made.up/a.mp4', 'Remote'),
      ('https://made.up/a.mp4', ''),
      ('', 'up.made.provider'),
      ('/Users/me/Films/a', 'up.made.provider'),
      ('file:///Users/me/a', 'up.made.provider'),
      (r'C:\Films\a', 'up.made.provider'),
      ('magnet:?xt=urn:btih:1', 'up.made.provider'),
      ('https://made.up/a.mkv?b=1', 'up.made.provider'),
      ('https://made.up/a.torrent', 'up.made.provider'),
    ]) {
      expect(
        await _may(
          _item(url: url, provider: provider),
          addons: [_clean],
        ),
        isFalse,
        reason: '$url of $provider',
      );
    }
  });
}
