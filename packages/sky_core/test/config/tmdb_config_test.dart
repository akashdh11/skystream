import 'package:sky_core/sky_core.dart';
import 'package:test/test.dart';

const _root = 'https://image.tmdb.org/t/p';
void main() {
  tearDown(() {
    TmdbConfig.configure(highRes: false);
    TmdbConfig.setUserApiKey(null);
    TmdbConfig.setNuvioApiKey(null);
  });
  List<String> sizes() => [
    TmdbConfig.backdropSizeUrl,
    TmdbConfig.posterSizeUrl,
    TmdbConfig.profileSizeUrl,
    TmdbConfig.imageBaseUrl,
  ];
  test(
    'standard sizes until configured otherwise; the API base is unchanged',
    () {
      expect(sizes(), [
        '$_root/w1280',
        '$_root/w500',
        '$_root/w185',
        '$_root/w500',
      ]);
      expect(TmdbConfig.baseUrl, 'https://api.themoviedb.org/3');
    },
  );
  test('highRes picks original backdrops, w780 posters and h632 profiles', () {
    TmdbConfig.configure(highRes: true);
    expect(sizes(), [
      '$_root/original',
      '$_root/w780',
      '$_root/h632',
      '$_root/w780',
    ]);
  });
  test("imageRoot is TMDB's image root, and the sizes are built on it", () {
    expect(TmdbConfig.imageRoot, _root);
    for (final highRes in [false, true]) {
      TmdbConfig.configure(highRes: highRes);
      for (final size in sizes()) {
        expect(size, startsWith('${TmdbConfig.imageRoot}/'), reason: size);
        expect(
          size.substring(TmdbConfig.imageRoot.length + 1),
          matches(RegExp(r'^(w\d+|h\d+|original)$')),
          reason: size,
        );
      }
    }
  });
  test("apiHosts holds TMDB's two API hosts, the API base's among them", () {
    expect(TmdbConfig.apiHosts, {'api.themoviedb.org', 'api.tmdb.org'});
    expect(TmdbConfig.apiHosts, contains(Uri.parse(TmdbConfig.baseUrl).host));
  });
  test('isApiHost takes either host whatever its case, its trailing dots '
      'dropped however many, and no other host', () {
    for (final host in [
      'api.themoviedb.org',
      'api.tmdb.org',
      'API.TheMovieDB.ORG',
      'api.themoviedb.org.',
      'api.themoviedb.org..',
      'Api.Tmdb.Org...',
    ]) {
      expect(TmdbConfig.isApiHost(host), isTrue, reason: host);
    }
    for (final host in [
      '',
      '.',
      'themoviedb.org',
      'www.themoviedb.org',
      'image.tmdb.org',
      'api.themoviedb.orgx',
      'api.themoviedb.org.evil.test',
      'api.themoviedb.org.evil.test.',
      'evil.test.api.themoviedb.org',
      '.api.themoviedb.org',
    ]) {
      expect(TmdbConfig.isApiHost(host), isFalse, reason: host);
    }
  });
  test('the last configure call wins', () {
    TmdbConfig.configure(highRes: true);
    TmdbConfig.configure(highRes: false);
    expect(TmdbConfig.backdropSizeUrl, '$_root/w1280');
  });
  test('a Settings key beats a Nuvio key, which beats the build key', () {
    TmdbConfig.setNuvioApiKey(' nuvio ');
    expect(TmdbConfig.apiKey, 'nuvio');
    expect(TmdbConfig.usingUserApiKey, isTrue);
    TmdbConfig.setUserApiKey('user');
    expect(TmdbConfig.apiKey, 'user');
    TmdbConfig.setUserApiKey(null);
    TmdbConfig.setNuvioApiKey(null);
    expect(TmdbConfig.apiKey, TmdbConfig.buildTimeApiKey);
    expect(TmdbConfig.usingUserApiKey, isFalse);
  });
}
