import 'package:sky_core/sky_core.dart';
import 'package:test/test.dart';

void main() {
  test('paths and branch indexes follow the shell order', () {
    expect(
      [for (final d in AppDestination.values) (d.path, d.branchIndex)],
      [
        ('/home', 0),
        ('/search', 1),
        ('/explore', 2),
        ('/library', 3),
        ('/settings', 4),
      ],
    );
  });
  test('fromPath matches a tab and the pages under it', () {
    expect(AppDestination.fromPath('/library'), AppDestination.library);
    expect(
      AppDestination.fromPath('/settings/app/developer'),
      AppDestination.settings,
    );
    expect(AppDestination.fromPath('/search?q=dune'), AppDestination.search);
  });
  // Where a feature can send the person (contract 3). Plan 6A gives each
  // extension system its own page.
  test('SettingsPage lists root, extensions, the pages that others open and '
      'the four systems', () {
    expect(
      [for (final page in SettingsPage.values) page.name],
      [
        'root',
        'extensions',
        'profiles',
        'accounts',
        'accountsDebrid',
        'backup',
        'remote',
        'integrations',
        'network',
        'skystream',
        'addRepository',
        'cloudstream',
        'nuvio',
        'stremio',
        'stremioDiscover',
      ],
    );
  });
  // Plan 5A (R20): the first opening takes the first tab that has something,
  // in this order, and a link names a tab by its name.
  test('LibraryTab lists downloads, bookmarks and history', () {
    expect(
      [for (final tab in LibraryTab.values) tab.name],
      ['downloads', 'bookmarks', 'history'],
    );
  });
  test('anything unknown is home', () {
    for (final path in ['', '/', '/player', '/searching', 'library', ':']) {
      expect(AppDestination.fromPath(path), AppDestination.home, reason: path);
    }
    expect(AppDestination.fromBranchIndex(-1), AppDestination.home);
    expect(AppDestination.fromBranchIndex(5), AppDestination.home);
    expect(AppDestination.fromBranchIndex(2), AppDestination.explore);
  });
  test('a launch holds what it was given; the episode and streams default to absent', () {
    final item = MultimediaItem(
      title: 'Show',
      url: 'https://example.test/show',
      posterUrl: 'p',
    );
    final bare = PlayerLaunch(
      item: item,
      videoUrl: 'https://example.test/e1.m3u8',
    );
    expect(
      [bare.item, bare.videoUrl, bare.episode, bare.preloadedStreams],
      [same(item), 'https://example.test/e1.m3u8', isNull, isNull],
    );
    expect(bare.moreEpisodes, isFalse, reason: 'the list is the whole series');
    expect(bare.isSavedCopy, isFalse, reason: 'its links may be anybody\'s');
    final episode = Episode(
      name: 'One',
      url: 'https://example.test/e1',
      season: 1,
      episode: 1,
    );
    const streams = [
      StreamResult(url: 'https://example.test/e1.m3u8', source: 'Main'),
    ];
    final full = PlayerLaunch(
      item: item,
      videoUrl: 'v',
      episode: episode,
      preloadedStreams: streams,
      moreEpisodes: true,
    );
    expect(
      [full.episode, full.preloadedStreams, full.moreEpisodes],
      [same(episode), same(streams), isTrue],
    );
  });
  test('a launch from a page with a picture or a logo is the same launch with '
      'them, and itself without', () {
    final launch = PlayerLaunch(
      item: MultimediaItem(title: 'Show', url: 'u', posterUrl: 'p'),
      videoUrl: 'v',
      episode: Episode(name: 'One', url: 'e', season: 1, episode: 1),
      preloadedStreams: const [StreamResult(url: 's', source: 'Main')],
      isPicked: true,
      isSavedCopy: true,
      moreEpisodes: true,
    );
    expect([launch.picture, launch.logo], [isNull, isNull]);
    expect(launch.from(null), same(launch));
    const picture = LaunchPicture(
      url: 'https://img.test/a.jpg',
      headers: {'Referer': 'https://site.test/'},
      left: 1,
      top: -2,
      width: 3,
      height: 4,
    );
    const logo = LaunchLogo(
      url: 'https://img.test/logo.png',
      width: 300,
      shape: 2.5,
    );
    final from = launch.from(picture, logo: logo);
    expect(from.isPicked, isTrue);
    expect(from.isSavedCopy, isTrue);
    expect(
      [
        from.item,
        from.videoUrl,
        from.episode,
        from.preloadedStreams,
        from.moreEpisodes,
        from.picture,
        from.logo,
      ],
      [
        same(launch.item),
        'v',
        same(launch.episode),
        same(launch.preloadedStreams),
        isTrue,
        same(picture),
        same(logo),
      ],
    );
    final again = launch.from(null, logo: logo).from(picture);
    expect([again.picture, again.logo], [same(picture), same(logo)]);
    expect(
      '$picture $logo',
      isNot(contains('img.test')),
      reason: 'their addresses go into no log',
    );
  });
}
