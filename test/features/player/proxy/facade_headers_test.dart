// What a plugin address's request says to its source.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_net/sky_net.dart';
import 'package:skystream/features/player/data/proxy/cookie_jar.dart';
import 'package:skystream/features/player/data/proxy/facade_headers.dart';
import 'package:skystream/features/player/data/proxy/proxy_options.dart';

/// What the app's `SiteKeys` says of the names here.
String siteOf(String host) {
  final labels = host.split('.');
  return labels.skip(labels.length - 2).join('.');
}

void main() {
  /// The headers by name, for a file at cdn.test. Each name comes once,
  /// whatever its case: twice would be two lines in the request.
  Map<String, String> headers({
    Map<String, List<String>> player = const {},
    Map<String, String> sticky = const {},
    ProxyOptions? options,
    List<String> clearance = const [],
    SessionCookieJar? jar,
    String requested = 'https://cdn.test:8443/a.ts',
    String hop = 'https://cdn.test:8443/a.ts',
    bool stripRange = false,
  }) {
    final pairs = facadeHeaders(
      player: player,
      sticky: sticky,
      options: options,
      clearance: clearance,
      jar: jar ?? SessionCookieJar(siteOf),
      siteOf: siteOf,
      requested: Uri.parse(requested),
      hop: Uri.parse(hop),
      stripRange: stripRange,
    );
    final names = [for (final (name, _) in pairs) name.toLowerCase()];
    expect(names.toSet(), hasLength(names.length), reason: '$names');
    return {for (final (name, value) in pairs) name: value};
  }

  const defaults = {
    'User-Agent': kDefaultBrowserUserAgent,
    'Referer': 'https://cdn.test/',
    'Accept-Encoding': 'identity',
  };

  test('with nothing given it is an agent, a Referer and no packing', () {
    expect(headers(), defaults);
  });

  test("the player's identity stays behind, and the rest of its headers "
      'go on', () {
    expect(
      headers(
        player: const {
          'user-agent': ['Player/1'],
          'referer': ['https://player.test/'],
          'host': ['127.0.0.1:4000'],
          'icy-metadata': ['1'],
          'range': ['bytes=0-'],
          'x-player': ['a', 'b'],
        },
      ),
      {...defaults, 'range': 'bytes=0-', 'x-player': 'a, b'},
    );
  });

  test("a plugin's header takes the place of the player's and of a default, "
      'whatever its case', () {
    expect(
      headers(
        player: const {
          'x-token': ['player'],
        },
        sticky: const {
          'X-Token': 'plugin',
          'user-agent': 'Plugin/1',
          'REFERER': 'https://site.test/',
          'Host': 'film.test',
        },
      ),
      {
        'X-Token': 'plugin',
        'user-agent': 'Plugin/1',
        'REFERER': 'https://site.test/',
        'Host': 'film.test',
        'Accept-Encoding': 'identity',
      },
    );
  });

  test('how the request is sent is not for them to say', () {
    const framing = {
      'Accept-Encoding': 'br',
      'Connection': 'close',
      'Content-Length': '5',
      'Expect': '100-continue',
      'Transfer-Encoding': 'gzip',
      '': 'x',
    };
    expect(
      headers(
        player: {
          for (final MapEntry(:key, :value) in framing.entries)
            key.toLowerCase(): [value],
        },
        sticky: framing,
      ),
      defaults,
    );
  });

  test('what no header can hold counts as not given', () {
    const unheard = {
      'User-Agent': 'Füm/1',
      'Referer': 'https://site.test/füm',
      'X-Token': 'a\r\nX-Evil: 1',
    };
    expect(
      headers(
        player: const {
          'x-token': ['player'],
        },
        sticky: unheard,
      ),
      {...defaults, 'x-token': 'player'},
    );
    expect(
      headers(
        sticky: unheard,
        options: ProxyOptions(referer: 'https://r.test/'),
      )['Referer'],
      'https://r.test/',
    );
  });

  test("a playlist's address drops the player's Range", () {
    const player = {
      'range': ['bytes=0-'],
      'if-none-match': ['"1"'],
    };
    expect(headers(player: player, stripRange: true), {
      ...defaults,
      'if-none-match': '"1"',
    });
  });

  test("the player's Range counts more than the plugin's", () {
    expect(
      headers(
        player: const {
          'range': ['bytes=500-'],
        },
        sticky: const {'Range': 'bytes=0-'},
      ),
      {...defaults, 'range': 'bytes=500-'},
    );
  });

  test("the plugin's Range goes out where the player's does not", () {
    const sticky = {'Range': 'bytes=0-'};
    expect(headers(sticky: sticky), {...defaults, ...sticky});
    expect(
      headers(
        player: const {
          'range': ['bytes=500-'],
        },
        sticky: sticky,
        stripRange: true,
      ),
      {...defaults, ...sticky},
    );
  });

  test("the Referer is the plugin's, then the option's, then the asked "
      'address, and never the proxy', () {
    final options = ProxyOptions(referer: 'https://r.test/');
    String? referer({String? given, ProxyOptions? options}) => headers(
      sticky: {'Referer': ?given},
      options: options,
      // Where a redirect led has no say in it.
      hop: 'https://elsewhere.test/b.ts',
    )['Referer'];
    const proxys = 'http://127.0.0.1:4000/proxy';
    expect(
      referer(given: 'https://site.test/', options: options),
      'https://site.test/',
    );
    expect(referer(options: options), 'https://r.test/');
    expect(referer(given: proxys, options: options), 'https://r.test/');
    expect(referer(given: proxys), 'https://cdn.test/');
    expect(referer(), 'https://cdn.test/');
    // An empty one is an answer too.
    expect(referer(given: ''), '');
  });

  group('cookies', () {
    const player = {
      'cookie': ['p=1', 'shared=player'],
    };
    const sticky = {'cOOKIE': 'session=2; shared=plugin'};

    test('kept names go everywhere, all of them to a mirror host', () {
      final options = ProxyOptions(
        keepCookies: const ['session', 'shared'],
        mirrorHosts: const ['mirror.test'],
      );
      String? cookie(String hop) => headers(
        player: player,
        sticky: sticky,
        options: options,
        hop: hop,
      )['Cookie'];
      // The plugin's value of a name stands where the player's did.
      expect(cookie('https://cdn.test/a.ts'), 'shared=plugin; session=2');
      expect(
        cookie('https://s1.mirror.test/a.ts'),
        'p=1; shared=plugin; session=2',
      );
    });

    test('with no names kept there is no Cookie header', () {
      expect(headers(player: player, sticky: sticky), defaults);
      expect(
        headers(
          player: player,
          sticky: sticky,
          options: ProxyOptions(keepCookies: const ['other']),
        ),
        defaults,
      );
    });

    test("the clearance's names are kept beside the plugin's", () {
      const sticky = {'Cookie': 'session=1; cf_clearance=2; other=3'};
      expect(
        headers(sticky: sticky, clearance: const ['cf_clearance'])['Cookie'],
        'cf_clearance=2',
      );
      expect(
        headers(
          sticky: sticky,
          options: ProxyOptions(keepCookies: const ['session']),
          clearance: const ['cf_clearance'],
        )['Cookie'],
        'session=1; cf_clearance=2',
      );
    });

    test("the clearance's stay on the site they were given for, and never go "
        'from https to http', () {
      for (final (requested, hop, sent) in [
        ('https://cdn.test/a.ts', 'https://b.cdn.test:8443/b.ts', true),
        ('https://b.cdn.test/a.ts', 'https://cdn.test/b.ts', true),
        ('http://cdn.test/a.ts', 'http://cdn.test/b.ts', true),
        ('http://cdn.test/a.ts', 'https://cdn.test/b.ts', true),
        ('https://cdn.test/a.ts', 'http://cdn.test/b.ts', false),
        ('https://cdn.test/a.ts', 'https://far.test/b.ts', false),
      ]) {
        expect(
          headers(
            sticky: const {'Cookie': 'session=1; cf_clearance=2'},
            options: ProxyOptions(keepCookies: const ['session']),
            clearance: const ['cf_clearance'],
            requested: requested,
            hop: hop,
          )['Cookie'],
          sent ? 'session=1; cf_clearance=2' : 'session=1',
          reason: '$requested, then $hop',
        );
      }
    });

    test("the clearance's that came for https stay off plain http on a mirror "
        'host too, and under a kept name, however far down the playlist is '
        'that names it', () {
      final options = ProxyOptions(
        mirrorHosts: const ['mirror.test'],
        keepCookies: const ['kept'],
      );
      const given = ['cf_clearance', 'kept'];
      List<String> below(String to, String asked, List<String> names) =>
          clearanceBelow(
            Uri.parse(to),
            asked: Uri.parse(asked),
            names: names,
            siteOf: siteOf,
          );
      String? cookie(String hop, List<String> names, {String? requested}) =>
          headers(
            sticky: const {'Cookie': 's=1; cf_clearance=2; kept=3'},
            options: options,
            clearance: names,
            requested: requested ?? hop,
            hop: hop,
          )['Cookie'];
      const source = 'https://cdn.test/i.m3u8';
      const mirror = 'https://mirror.test/i.m3u8';
      const inTheClear = 'http://mirror.test/a.ts';
      const all = 's=1; cf_clearance=2; kept=3';
      // A redirect, a playlist's address, and one of a playlist further down.
      expect(cookie(inTheClear, given, requested: source), 's=1');
      expect(cookie(inTheClear, below(inTheClear, source, given)), 's=1');
      final onMirror = below(mirror, source, given);
      expect(cookie(mirror, onMirror), all);
      expect(cookie(inTheClear, below(inTheClear, mirror, onMirror)), 's=1');
      expect(cookie('http://far.test/a.ts', onMirror), isNull);
      expect(cookie('https://far.test/a.ts', onMirror), 'kept=3');
      // What came for plain http goes on there.
      const open = 'http://cdn.test/i.m3u8';
      expect(cookie(inTheClear, below(inTheClear, open, given)), all);
    });

    test('what the servers set for the hop joins them, kept or not', () {
      final jar = SessionCookieJar(siteOf)
        ..store(Uri.parse('https://cdn.test/index.m3u8'), ['tok=1', 'hd=on']);
      String? cookie(String hop) => headers(
        sticky: const {'Cookie': 'session=1; other=2'},
        options: ProxyOptions(keepCookies: const ['session', 'hd']),
        jar: jar,
        hop: hop,
      )['Cookie'];
      expect(cookie('https://cdn.test/a.ts'), 'session=1; tok=1; hd=on');
      expect(cookie('https://far.test/a.ts'), 'session=1; hd=on');
    });

    test('one that no header can hold does not cost the others', () {
      expect(
        headers(
          sticky: const {'Cookie': 'title=Füm; session=1'},
          options: ProxyOptions(keepCookies: const ['title', 'session']),
        )['Cookie'],
        'session=1',
      );
    });

    test('hd among the kept names adds hd=on, once', () {
      String? cookie(String given, List<String> kept) => headers(
        sticky: {'Cookie': given},
        options: ProxyOptions(keepCookies: kept),
      )['Cookie'];
      expect(cookie('session=1', const ['hd']), 'hd=on');
      expect(cookie('session=1', const ['hd', 'session']), 'session=1; hd=on');
      expect(
        cookie('hd=on; session=1', const ['hd', 'session']),
        'hd=on; session=1',
      );
    });
  });
}
