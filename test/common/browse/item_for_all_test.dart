// Which played titles are for everybody (batch 2, part B): whatever nobody can tell is a
// no, since TMDB is told of the others.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show ExtensionId, ExtensionSystem, MultimediaContentType, MultimediaItem;
import 'package:sky_data/sky_data.dart' show ExtensionIds;
import 'package:sky_extensions/sky_extensions.dart'
    show StremioAddon, StremioManifest, kStremioItemSource;
import 'package:skystream/common/browse/item_for_all.dart';
import 'package:skystream/common/extensions/searchable_providers.dart'
    show SearchableProviders;

const _url = 'https://addon.example/manifest.json';

MultimediaItem _film({
  String url = 'https://films.example/1',
  String? source,
  String? provider,
  String? addonUrl,
  bool isAdult = false,
}) => MultimediaItem(
  title: 'A film',
  url: url,
  posterUrl: '',
  contentType: MultimediaContentType.movie,
  source: source,
  provider: provider,
  addonUrl: addonUrl,
  addonType: addonUrl == null ? null : 'movie',
  isAdult: isAdult,
);

StremioAddon _addon({
  bool adult = false,
  String type = 'movie',
  String url = _url,
}) => StremioAddon(
  id: ExtensionIds.stremio(url),
  manifestUrl: url,
  manifest: StremioManifest.parse({
    'id': 'org.example',
    'name': 'Example',
    'version': '1.0.0',
    'resources': ['stream'],
    'types': [type],
    'catalogs': const <Object>[],
    if (adult) 'behaviorHints': {'adult': true},
  }),
);

void main() {
  Future<bool> isTold(
    MultimediaItem item, {
    bool? saysAdult,
    List<StremioAddon> addons = const [],
    List<ExtensionId>? asked,
  }) => isItemForAll(
    item,
    view: const SearchableProviders([]),
    check: (plugin) async {
      asked?.add(plugin);
      return saysAdult;
    },
    addons: () => addons,
  );

  test("a title of TMDB's or AniList's is, unless it says otherwise", () async {
    expect(await isTold(_film(url: 'tmdb:movie:1', source: 'tmdb')), isTrue);
    expect(await isTold(_film(url: 'anilist:1', source: 'anilist')), isTrue);
    expect(
      await isTold(_film(url: 'tmdb:movie:1', source: 'tmdb', isAdult: true)),
      isFalse,
    );
  });

  test("a provider's is only after a clear no to titles for adults", () async {
    final film = _film(provider: 'dev.example.alpha');
    final asked = <ExtensionId>[];
    expect(await isTold(film, saysAdult: false, asked: asked), isTrue);
    expect(asked, [
      const ExtensionId(ExtensionSystem.skystream, 'dev.example.alpha'),
    ]);
    expect(await isTold(film, saysAdult: true), isFalse);
    expect(await isTold(film), isFalse, reason: 'it has said neither');
  });

  test("an add-on's is while the add-on is there and says nothing of such "
      'titles', () async {
    final film = _film(url: 'tt1', source: kStremioItemSource, addonUrl: _url);
    expect(await isTold(film, addons: [_addon()]), isTrue);
    expect(await isTold(film, addons: [_addon(adult: true)]), isFalse);
    expect(await isTold(film, addons: [_addon(type: 'porn')]), isFalse);
    expect(await isTold(film), isFalse, reason: 'the add-on has gone');
    expect(
      await isTold(
        film,
        addons: [
          _addon(),
          _addon(adult: true, url: 'https://other.example/manifest.json'),
        ],
      ),
      isFalse,
      reason: 'the other one may have listed it',
    );
    expect(
      await isTold(
        _film(url: 'tt1', source: kStremioItemSource),
        addons: [_addon()],
      ),
      isFalse,
      reason: 'any add-on may have had it',
    );
  });

  test('what nothing opens is not', () async {
    expect(await isTold(_film(), saysAdult: false), isFalse);
  });
}
