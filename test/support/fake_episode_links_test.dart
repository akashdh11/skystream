// Plan 4A (Task 4A-1b; contract 3): the stand-in for another episode's links
// keeps the contract's order and its end when nobody waits any more, so the
// player tested over it finds the same with the real one.
//
// Every address is synthetic, and no timer runs.
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show Episode, MultimediaContentType, MultimediaItem, StreamResult;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:skystream/common/sources/episode_links.dart';

import 'fake_episode_links.dart';

final _series = MultimediaItem(
  title: 'Series 1',
  url: 'tmdb:tv:1',
  posterUrl: '',
  contentType: MultimediaContentType.series,
  tmdbId: 1,
);

final _next = Episode(name: 'Second', url: '', season: 1, episode: 2);

const _uhd = StreamResult(
  url: 'https://cdn.test/2160.mkv',
  source: '4K',
  providerName: 'Mine',
  quality: 2160,
);
const _fhd = StreamResult(
  url: 'https://cdn.test/1080.mkv',
  source: '1080p',
  providerName: 'Mine',
  quality: 1080,
);
const _playing = StreamResult(
  url: 'https://cdn.test/now.mkv',
  source: '1080p',
  providerName: 'Mine',
  quality: 1080,
);

void main() {
  test('answers with its links: the best first, or the closest to the one that '
      'was playing', () async {
    final links = FakeEpisodeLinks(const [_uhd, _fhd]);
    final scope = CallScope();
    expect(await links.find(_series, episode: _next, scope: scope), [
      _uhd,
      _fhd,
    ]);
    expect(
      await links.find(
        _series,
        episode: _next,
        playing: _playing,
        scope: scope,
      ),
      [_fhd, _uhd],
    );
    expect(links.calls.last, (
      item: _series,
      episode: _next,
      playing: _playing,
      ahead: false,
      again: false,
      scope: scope,
    ));
    expect(await FakeEpisodeLinks().find(_series, scope: scope), isEmpty);
  });

  test('knows what was asked for ahead of time', () async {
    final links = FakeEpisodeLinks(const [_fhd]);
    await links.find(_series, ahead: true, scope: CallScope());
    await links.find(_series, scope: CallScope());
    expect(links.calls.map((call) => call.ahead), [true, false]);
  });

  test('has nothing for an item that lost its ids', () async {
    final links = FakeEpisodeLinks(const [_fhd]);
    final scope = CallScope();
    MultimediaItem item({int? tmdbId, String? imdbId}) => MultimediaItem(
      title: 'Series 1',
      url: 'tmdb:tv:1',
      posterUrl: '',
      tmdbId: tmdbId,
      imdbId: imdbId,
    );
    expect(await links.find(item(), scope: scope), isEmpty);
    expect(await links.find(item(imdbId: ' '), scope: scope), isEmpty);
    expect(await links.find(item(imdbId: 'tt1'), scope: scope), [_fhd]);
    expect(links.calls, hasLength(3));
  });

  test('answers each episode as the test says, once it says so', () async {
    final answer = Completer<List<StreamResult>>();
    final links = FakeEpisodeLinks()
      ..onFind = (item, episode) =>
          episode?.episode == 2 ? answer.future : const [];
    List<StreamResult>? got;
    unawaited(
      links
          .find(_series, episode: _next, scope: CallScope())
          .then((found) => got = found),
    );
    await pumpEventQueue();
    expect(got, isNull, reason: 'the sources have not answered');
    answer.complete(const [_fhd]);
    await pumpEventQueue();
    expect(got, const [_fhd]);
  });

  test(
    'ends at once, empty, when its scope is cancelled, as Back does',
    () async {
      final links = FakeEpisodeLinks()
        ..onFind = (_, _) => Completer<List<StreamResult>>().future;
      final scope = CallScope();
      final waiting = links.find(_series, episode: _next, scope: scope);
      scope.cancel();
      expect(await waiting, isEmpty);

      links.onFind = (_, _) => const [_fhd];
      expect(await links.find(_series, scope: scope), isEmpty);
    },
  );

  test("it takes the place of the app's, which has none to give until one is "
      'bound', () {
    final bare = ProviderContainer();
    addTearDown(bare.dispose);
    expect(bare.read(episodeLinksProvider), isNull);

    final links = FakeEpisodeLinks();
    final container = ProviderContainer(
      overrides: [episodeLinksProvider.overrideWithValue(links)],
    );
    addTearDown(container.dispose);
    expect(container.read(episodeLinksProvider), same(links));
  });
}
