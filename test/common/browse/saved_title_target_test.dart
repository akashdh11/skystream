// Plan 5A (Task 5A-6; 5A-R17): what a saved title opens, for a row of the
// history, a bookmark and a download. What a history row opened before is in
// test/common/home/continue_watching_test.dart, unchanged.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show
        AniListTitle,
        DownloadPhase,
        ExtensionId,
        ExtensionSystem,
        MultimediaContentType,
        MultimediaItem,
        ProviderTitle,
        StremioTitle,
        TitleTarget,
        TmdbKind,
        TmdbTitle;
import 'package:sky_data/sky_data.dart'
    show Bookmark, DownloadRecord, DownloadRow, ExtensionIds, HistoryEntry;
import 'package:skystream/common/browse/saved_title_target.dart';
import 'package:skystream/common/extensions/searchable_providers.dart'
    show SearchableProvider, SearchableProviders, SearchableState;
import 'package:skystream/common/extensions/stremio_addon_ref.dart';

const _addonUrl = 'https://addon.test/made-up-key/manifest.json';
final _ref = stremioAddonRef(ExtensionIds.stremio(_addonUrl));

SearchableProvider _entry(
  ExtensionSystem system,
  String plugin,
  String name, {
  String? provider,
}) => SearchableProvider(
  id: '${system.name}:$plugin${provider == null ? '' : '::$provider'}',
  system: system,
  plugin: ExtensionId(system, plugin),
  provider: provider,
  name: name,
  state: SearchableState.ready,
);

/// What is installed: an extension, one with a provider in it, two that share a
/// name, and two add-ons, the second with a name like a package.
final _view = SearchableProviders([
  _entry(ExtensionSystem.skystream, 'dev.example.alpha', 'Alpha'),
  _entry(
    ExtensionSystem.skystream,
    'dev.example.beta',
    'Beta One',
    provider: 'one',
  ),
  _entry(ExtensionSystem.skystream, 'dev.example.twin', 'Twin'),
  _entry(ExtensionSystem.skystream, 'dev.example.other', 'Twin'),
  _entry(ExtensionSystem.stremio, _addonUrl, 'Example Add-on'),
  _entry(ExtensionSystem.stremio, 'https://b.test/manifest.json', 'Example.v2'),
]);

ProviderTitle _alphaOf(String key) => ProviderTitle(
  const ExtensionId(ExtensionSystem.skystream, 'dev.example.alpha'),
  key,
  name: 'A Title',
);

/// A stamp read as a package's name.
ProviderTitle _readAs(String stamp, String key) => ProviderTitle(
  ExtensionId(ExtensionSystem.skystream, stamp),
  key,
  name: 'A Title',
);

/// The same title from each of the three places, by the place's name.
Map<String, SavedTitle> _saved({
  required String key,
  String? stamp,
  String? source,
  String? addonUrl,
  String? addonType,
  MultimediaContentType type = MultimediaContentType.movie,
}) => {
  'history': SavedTitle.ofHistory(
    HistoryEntry(
      titleUrl: key,
      title: 'A Title',
      posterUrl: '',
      contentType: type.name,
      provider: stamp,
      source: source,
      addonUrl: addonUrl,
      addonType: addonType,
      positionMs: 1,
      durationMs: 2,
      updatedAtMs: 1,
    ),
  ),
  'bookmark': SavedTitle.ofBookmark(
    Bookmark(
      url: key,
      title: 'A Title',
      posterUrl: '',
      contentType: type.name,
      provider: stamp,
      addedAtMs: 1,
      source: source,
      addonType: addonType,
      addonRef: addonUrl == null
          ? null
          : stremioAddonRef(ExtensionIds.stremio(addonUrl)),
    ),
  ),
  'download': SavedTitle.ofDownload(
    DownloadRow(
      taskId: 't',
      titleUrl: key,
      title: 'A Title',
      posterUrl: '',
      contentType: type,
      provider: stamp,
      source: source,
      addonUrl: addonUrl,
      addonType: addonType,
      createdAtMs: 1,
    ),
  ),
  // The whole record of a download, whose link is looked for by it.
  'record': SavedTitle.ofRecord(
    DownloadRecord.of(
      taskId: 't',
      item: MultimediaItem(
        title: 'A Title',
        url: key,
        posterUrl: '',
        contentType: type,
        provider: stamp,
        source: source,
        addonUrl: addonUrl,
        addonType: addonType,
      ),
      createdAtMs: 1,
      phase: DownloadPhase.queued,
    ),
  ),
};

/// Expects [target] of a title in each of the three places, with the view and,
/// unless [withoutView] says otherwise, without it.
void _expectOpens(
  Map<String, SavedTitle> saved,
  TitleTarget? target, {
  Object? withoutView = _same,
  String? reason,
}) {
  for (final MapEntry(key: place, value: title) in saved.entries) {
    final because = '$place${reason == null ? '' : ', $reason'}';
    expect(savedTitleTarget(title, view: _view), target, reason: because);
    expect(
      savedTitleTarget(title),
      identical(withoutView, _same) ? target : withoutView,
      reason: '$because, without the view',
    );
  }
}

const _same = Object();

void main() {
  test('what it says itself comes first, whatever its stamp', () {
    _expectOpens(
      _saved(key: 'tmdb:movie:12', source: 'tmdb', stamp: 'dev.example.alpha'),
      const TmdbTitle(TmdbKind.movie, 12, name: 'A Title'),
    );
    _expectOpens(
      _saved(key: 'anilist:21', source: 'anilist', stamp: 'Unknown'),
      const AniListTitle(21, name: 'A Title'),
    );
    _expectOpens(
      _saved(
        key: 'tmdb:12345',
        source: 'addon',
        addonUrl: _addonUrl,
        addonType: 'anime.movie',
        stamp: 'Example Add-on',
      ),
      StremioTitle(
        'anime.movie',
        'tmdb:12345',
        addonRef: _ref,
        name: 'A Title',
      ),
    );
    // One that v3 itself had saved before it kept the type and the add-on.
    _expectOpens(
      _saved(
        key: 'tt0000001',
        source: 'addon',
        type: MultimediaContentType.series,
      ),
      const StremioTitle('series', 'tt0000001', name: 'A Title'),
    );
  });

  test("v2's: a provider by its id, or by a name that one has", () {
    const address = 'https://alpha.test/1';
    _expectOpens(
      _saved(key: address, stamp: 'dev.example.alpha'),
      _alphaOf(address),
    );
    _expectOpens(
      _saved(key: address, stamp: 'Alpha'),
      _alphaOf(address),
      withoutView: _readAs('Alpha', address),
    );
    _expectOpens(
      _saved(key: address, stamp: 'dev.example.beta::one'),
      const ProviderTitle(
        ExtensionId(ExtensionSystem.skystream, 'dev.example.beta'),
        address,
        provider: 'one',
        name: 'A Title',
      ),
    );
    // Its address can be anything: a path, a JSON text, an IMDb id.
    for (final key in ['/title/1', '{"id": 7}', 'tt0000001', 'a name']) {
      _expectOpens(
        _saved(key: key, stamp: 'dev.example.alpha'),
        _alphaOf(key),
        reason: key,
      );
      _expectOpens(
        _saved(key: key, stamp: 'cs3:plugin/Example/A Provider'),
        ProviderTitle(
          const ExtensionId(ExtensionSystem.cloudstream, 'plugin/Example'),
          key,
          provider: 'A Provider',
          name: 'A Title',
        ),
        reason: key,
      );
    }
    _expectOpens(
      _saved(key: '/title/1', stamp: 'Alpha'),
      _alphaOf('/title/1'),
      withoutView: null,
    );
  });

  test('a web address opens its page, which says that the extension is not '
      'installed', () {
    for (final stamp in ['Long Gone', 'Twin', 'dev.gone', 'Example Add-on']) {
      for (final key in ['https://gone.test/1', 'HTTP://gone.test/1']) {
        _expectOpens(
          _saved(key: key, stamp: stamp),
          _readAs(stamp, key),
          reason: '$stamp $key',
        );
      }
    }
  });

  test("v2.8's Stremio plays, which have no source, are asked of every "
      'add-on', () {
    StremioTitle film(String key) =>
        StremioTitle('movie', key, name: 'A Title');
    // An add-on without a name.
    for (final key in ['tt0000001', 'kitsu:7', 'tmdb:12345', 'channel/a']) {
      _expectOpens(
        _saved(key: key, stamp: 'Add-on'),
        film(key),
        reason: key,
      );
    }
    // One with a name is known by it, and an IMDb id by itself, so that a
    // title outlives the add-on it was found with.
    _expectOpens(
      _saved(key: 'kitsu:7', stamp: 'Example Add-on'),
      film('kitsu:7'),
      withoutView: null,
    );
    for (final stamp in ['Example Add-on', 'Long Gone', 'Twin']) {
      _expectOpens(
        _saved(key: 'tt0000001', stamp: stamp, source: ''),
        film('tt0000001'),
        reason: stamp,
      );
    }
    _expectOpens(
      _saved(
        key: 'tt0000001',
        stamp: 'Example.v2',
        type: MultimediaContentType.series,
      ),
      const StremioTitle('series', 'tt0000001', name: 'A Title'),
      withoutView: _readAs('Example.v2', 'tt0000001'),
    );
    // A provider of the name is nearer than an add-on.
    _expectOpens(
      _saved(key: 'tt0000001', stamp: 'Alpha'),
      _alphaOf('tt0000001'),
      withoutView: film('tt0000001'),
    );
  });

  test('nothing opens a file, a torrent, a name, or a title without a '
      'provider', () {
    const files = [
      '/storage/emulated/0/Film.mp4',
      r'C:\Films\Film.mp4',
      r'\\nas\Films\Film.mp4',
      'file:///sdcard/Film.mp4',
      'content://media/1',
      'magnet:?xt=urn:btih:0',
      'A Film',
      'v2:123',
    ];
    for (final key in files) {
      for (final stamp in ['Lokal', 'Local', 'Add-on', 'Example Add-on']) {
        _expectOpens(
          _saved(key: key, stamp: stamp),
          null,
          reason: '$stamp $key',
        );
      }
    }
    for (final stamp in [null, '', '  ', 'Unknown', 'Local', 'Remote']) {
      for (final key in ['https://alpha.test/1', 'tt0000001', '', '  ']) {
        _expectOpens(
          _saved(key: key, stamp: stamp),
          null,
          reason: '$stamp $key',
        );
      }
    }
    // Keys that are not of the kind the source says, and an id with a name
    // that nobody has now.
    for (final (source, key, stamp) in [
      ('tmdb', 'tmdb:tv:1:2:3', 'Unknown'),
      ('tmdb', 'tt0000001', 'Example Add-on'),
      ('anilist', 'anilist:021', 'Unknown'),
      (null, 'kitsu:7', 'Long Gone'),
    ]) {
      _expectOpens(
        _saved(key: key, source: source, stamp: stamp),
        null,
        reason: '$source $key',
      );
    }
  });

  test('a download without an address opens by its TMDB key, and not by its '
      'name', () {
    TitleTarget? targetOf(String? key, {String? source = 'tmdb'}) =>
        savedTitleTarget(
          SavedTitle.ofDownload(
            DownloadRow(
              taskId: 't',
              key: key == null ? null : (title: key, episode: null),
              titleUrl: '',
              title: 'A Title',
              posterUrl: '',
              contentType: MultimediaContentType.movie,
              provider: 'Example Add-on',
              source: source,
              createdAtMs: 1,
            ),
          ),
          view: _view,
        );
    expect(
      targetOf('tmdb:movie:12'),
      const TmdbTitle(TmdbKind.movie, 12, name: 'A Title'),
    );
    expect(targetOf('Title', source: null), isNull);
    expect(targetOf('v2:1', source: null), isNull);
    expect(targetOf(null), isNull);
  });

  group('waits for the providers', () {
    SearchableProvider plugin(
      SearchableState state, {
      String name = 'Bundle',
      String? provider,
    }) => SearchableProvider(
      id: 'cs3:bundle/$provider',
      system: ExtensionSystem.cloudstream,
      plugin: const ExtensionId(ExtensionSystem.cloudstream, 'bundle'),
      provider: provider,
      name: name,
      state: state,
    );
    final loading = SearchableProviders([plugin(SearchableState.pending)]);

    void expectWaits(
      Map<String, SavedTitle> saved,
      SearchableProviders? view, {
      required bool waits,
      String? reason,
    }) {
      for (final MapEntry(key: place, value: title) in saved.entries) {
        expect(
          waitsForProviders(title, view),
          waits,
          reason: '$place, $reason',
        );
      }
    }

    test("that a name may be one of, until each has loaded", () {
      final byName = _saved(key: 'https://site.test/title/7', stamp: 'Vista');
      for (final (what, view, waits) in [
        ('no view yet', null, true),
        ('an extension loads', loading, true),
        ('a safe start', const SearchableProviders([], safeStart: true), true),
        ('all are there', _view, false),
        (
          'the one of that name is there, and another loads',
          SearchableProviders([
            plugin(SearchableState.ready, name: 'Vista', provider: 'Vista'),
            plugin(SearchableState.pending, name: 'Other'),
          ]),
          false,
        ),
        (
          'the plugin of that name loads',
          SearchableProviders([plugin(SearchableState.pending, name: 'Vista')]),
          false,
        ),
        (
          'the one of that name failed, and none loads',
          SearchableProviders([plugin(SearchableState.failed)]),
          false,
        ),
      ]) {
        expectWaits(byName, view, waits: waits, reason: what);
      }
    });

    test('that are add-ons, for what an add-on may have', () {
      const view = SearchableProviders([], stremioPending: true);
      expectWaits(
        _saved(key: 'made:up:7', stamp: 'Some Add-on'),
        view,
        waits: true,
      );
      expectWaits(
        _saved(key: 'https://site.test/title/7', stamp: 'Vista'),
        view,
        waits: false,
      );
    });

    test(
      'for nothing that says itself what opens it, or that nothing opens',
      () {
        for (final (what, saved) in [
          (
            'TMDB',
            _saved(key: 'tmdb:movie:12', source: 'tmdb', stamp: 'Vista'),
          ),
          (
            'AniList',
            _saved(key: 'anilist:21', source: 'anilist', stamp: 'Vista'),
          ),
          ('IMDb', _saved(key: 'tt0000001', stamp: 'Vista')),
          (
            'a package',
            _saved(key: 'https://site.test/7', stamp: 'dev.example.alpha'),
          ),
          ('no stamp', _saved(key: 'https://site.test/7')),
          ('a file', _saved(key: 'file:///film.mkv', stamp: 'Local')),
          ('a path', _saved(key: '/sdcard/film.mkv', stamp: 'Local')),
          ('a path of Windows', _saved(key: r'C:\film.mkv', stamp: 'Local')),
          ('a torrent', _saved(key: 'magnet:?xt=made-up', stamp: 'Torrent')),
          ('a lost title', _saved(key: 'v2:1', stamp: 'Vista')),
          ('no key', _saved(key: ' ', stamp: 'Vista')),
        ]) {
          for (final view in [null, loading]) {
            expectWaits(saved, view, waits: false, reason: what);
          }
        }
      },
    );

    test('and opens a plugin that still loads by the name of its provider', () {
      for (final title in _saved(key: '{"id": 7}', stamp: 'Vista').values) {
        expect(
          savedTitleTarget(
            title,
            view: SearchableProviders([
              plugin(SearchableState.pending, name: 'Vista'),
            ]),
          ),
          const ProviderTitle(
            ExtensionId(ExtensionSystem.cloudstream, 'bundle'),
            '{"id": 7}',
            provider: 'Vista',
            name: 'A Title',
          ),
        );
      }
    });
  });

  test('no address of an add-on comes out of it', () {
    for (final saved in _saved(
      key: 'tt0000001',
      source: 'addon',
      addonUrl: _addonUrl,
    ).values) {
      expect(saved.addonRef, _ref);
      expect('$saved ${savedTitleTarget(saved)}', isNot(contains('made-up')));
    }
  });
}
