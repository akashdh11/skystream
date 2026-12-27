// An anime's AniList id by its IMDb id, for skipping intros (plan 4D, 4D-R13), and
// MyAnimeList's, for the filler episodes (batch 2, part D): the app's own Simkl client
// over a scripted network, with nobody signed in.
import 'package:dio/dio.dart' show Dio;
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_test/sky_test.dart' show ScriptedAdapter, ScriptedAnswer;
import 'package:skystream/common/app_info/app_version.dart'
    show keptAppVersionProvider;
import 'package:skystream/common/net/net_providers.dart' show skyDioProvider;
import 'package:skystream/common/tracking/anime_id_lookup.dart';
import 'package:skystream/common/tracking/tracker_clients.dart';

const _imdbId = 'tt0000005';

void main() {
  late ScriptedAdapter network;
  late AnimeIdLookup lookUpAny;
  late MalIdLookup lookUpMal;

  Future<int?> lookUp(String imdbId) => lookUpAny(imdbId, isFilm: false);

  setUp(() {
    network = ScriptedAdapter();
    final container = ProviderContainer.test(
      overrides: [
        skyDioProvider.overrideWith((ref) {
          final dio = Dio()..httpClientAdapter = network;
          ref.onDispose(dio.close);
          return dio;
        }),
        keptAppVersionProvider.overrideWith((ref) async => '3.0.0 +50'),
        simklClientIdProvider.overrideWithValue('simkl app'),
        simklOldClientIdProvider.overrideWithValue('simkl pin app'),
      ],
    );
    lookUpAny = container.read(animeIdLookupProvider);
    lookUpMal = container.read(malIdLookupProvider);
  });

  void answer(Object body, {int status = 200}) =>
      network.enqueue(ScriptedAnswer.json(body, status: status));

  void found(String type, {String? animeType}) => answer([
    {
      'type': type,
      'anime_type': ?animeType,
      'ids': {'simkl': 7},
    },
  ]);

  test('is asked for by the IMDb id alone', () async {
    found('anime');
    answer({
      'ids': {'simkl': 7, 'imdb': _imdbId, 'anilist': '77'},
    });
    expect(await lookUp(_imdbId), 77);
    final asked = network.calls.first.uri.queryParameters;
    expect(asked['imdb'], _imdbId);
    expect(asked, isNot(contains('tmdb')));
  });

  test("MyAnimeList's comes from the same answer", () async {
    found('anime');
    answer({
      'ids': {'simkl': 7, 'imdb': _imdbId, 'anilist': '77', 'mal': '88'},
    });
    expect(await lookUpMal(_imdbId), 88);
    answer({'error': 'client_id_failed'}, status: 412);
    expect(await lookUpMal('tt0000006'), isNull);
  });

  test(
    "an anime's film is found as a film alone, and a series as one",
    () async {
      found('anime', animeType: 'movie');
      answer({
        'ids': {'simkl': 7, 'imdb': _imdbId, 'anilist': '79'},
      });
      expect(await lookUpAny(_imdbId, isFilm: true), 79);
      expect(network.calls.last.uri.path, '/anime/7');
      found('anime', animeType: 'movie');
      expect(await lookUp(_imdbId), isNull);
      found('anime', animeType: 'tv');
      expect(await lookUpAny(_imdbId, isFilm: true), isNull);
      expect(network.calls, hasLength(4));
    },
  );

  test('a film with actors has none', () async {
    found('movie');
    answer({
      'ids': {'simkl': 7, 'imdb': _imdbId},
    });
    expect(await lookUpAny(_imdbId, isFilm: true), isNull);
  });

  test('a series that is no anime has none', () async {
    found('tv');
    answer({
      'ids': {'simkl': 7, 'imdb': _imdbId},
    });
    expect(await lookUp(_imdbId), isNull);
  });

  test('one that Simkl does not know has none', () async {
    answer(const <Object>[]);
    expect(await lookUp(_imdbId), isNull);
  });

  test('none when Simkl refuses to be asked', () async {
    answer({'error': 'client_id_failed'}, status: 412);
    expect(await lookUp(_imdbId), isNull);
  });
}
