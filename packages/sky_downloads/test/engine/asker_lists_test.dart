// What goes to which address when a list names it (plan 5D, R1 and R6), and how
// a list or a key is fetched whole.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:sky_downloads/sky_downloads.dart';
import 'package:sky_downloads/src/engine/own_device.dart';
import 'package:sky_downloads/testing.dart';
import 'package:test/test.dart';

const _headers = {
  'Authorization': 'Bearer made-up',
  'Cookie': 'cf_clearance=1; sid=2; own=3',
  'Referer': 'http://127.0.0.1/',
  'X-Token': 'made-up',
};
const _home = {'cf_clearance', 'sid'};

void main() {
  late FilmServer server;
  late Asker asker;

  setUp(() async {
    server = await FilmServer.start();
    asker = Asker(HttpClient()..autoUncompress = false);
    server.at('/a.ts', [SendFilm(SeedFilm(1, 5000))]);
  });
  tearDown(() async {
    asker.close();
    await server.close();
  });

  SiteLink link({SiteRules? rules, Map<String, String> headers = _headers}) =>
      SiteLink(
        '${server.address('/list')}',
        site: '127.0.0.1',
        headers: headers,
        homeCookies: _home,
        rules: rules,
      );

  /// Asks for [address] as one that the link's list names, and gives what the
  /// server was sent.
  Future<({Answered answered, Map<String, String> sent})> ask(
    Uri address, {
    SiteRules? rules,
    SiteCookies? cookies,
    Map<String, String> headers = _headers,
  }) async {
    final answered = await asker.ask(
      link(rules: rules, headers: headers).at(address),
      const Standing.nothing(),
      from: null,
      cookies: cookies,
    );
    await answered.body?.close();
    return (answered: answered, sent: server.requests.last.headers);
  }

  const there = '/a.ts';

  group('what a list names', () {
    test('at home gets all that the link has, without a range', () async {
      final (:answered, :sent) = await ask(server.address(there));
      expect(answered.verdict, isA<TheFilm>());
      expect(sent['authorization'], 'Bearer made-up');
      expect(sent['cookie'], 'cf_clearance=1; sid=2; own=3');
      expect(sent['x-token'], 'made-up');
      expect(sent, isNot(contains('range')));
      expect(answered.isHeldBack, isFalse);
    });

    test('at another host gets no sign-in, and a refusal says so', () async {
      server.at('/no', [const SendStatus(401)]);
      final (:answered, :sent) = await ask(
        server.address('/no', onAnotherHost: true),
      );
      expect(answered.verdict, isA<Refused>());
      expect(answered.isHeldBack, isTrue);
      expect(sent, isNot(contains('authorization')));
      expect(sent['cookie'], 'own=3');
      expect(sent['x-token'], 'made-up');
      expect(sent['referer'], 'http://127.0.0.1/');
    });

    test('keeps its home when it names a third address itself', () async {
      final elsewhere = server.address('/list2', onAnotherHost: true);
      final answered = await asker.ask(
        link().at(elsewhere).at(server.address(there)),
        const Standing.nothing(),
      );
      await answered.body?.close();
      expect(server.requests.last.headers['authorization'], 'Bearer made-up');
    });

    test('by the rules of an extension: a mirror gets all of the link\'s own '
        'cookies, any other host only the named ones', () async {
      final address = server.address(there, onAnotherHost: true);
      final mirror = await ask(
        address,
        rules: const SiteRules(mirrors: ['localhost'], cookies: {'hd'}),
        headers: const {'Cookie': 'sid=2; own=3; hd=on'},
      );
      expect(mirror.sent['cookie'], 'own=3; hd=on');
      final other = await ask(
        address,
        rules: const SiteRules(mirrors: ['cdn.example'], cookies: {'hd'}),
        headers: const {'Cookie': 'sid=2; own=3; hd=on'},
      );
      expect(other.sent['cookie'], 'hd=on');
    });

    test('gets a Referer of its own where the link had none', () async {
      final (answered: _, :sent) = await ask(
        server.address(there, onAnotherHost: true),
        rules: const SiteRules(hasOwnReferer: true),
      );
      expect(sent['referer'], 'http://localhost/');
    });

    test("by the rules, that count for a stream's lists alone", () {
      const rules = SiteRules(mirrors: ['cdn.example']);
      final recipe = Recipe(
        id: 'v3-a',
        added: DateTime.utc(2026, 12, 23),
        address: 'https://films.example/list',
        site: 'films.example',
        headers: _headers,
        homeCookies: _home,
        target: '/films/A film/A film',
        part: partPath((folder: '/films', installation: 'app-1', id: 'v3-a')),
        rules: rules,
      );
      final film = SiteLink.of(recipe);
      expect((film.address, film.rules), (recipe.address, null));
      expect(film.headers, _headers);
      expect(film.homeCookies, _home);
      expect(SiteLink.ofLists(recipe).rules, same(rules));
    });

    test('gets the cookies that its host has set before', () async {
      final cookies = SiteCookies();
      server.at('/set', [
        SendFilm(
          SeedFilm(1, 5000),
          headers: const {'set-cookie': 'seen=1; Path=/; Domain=127.0.0.1'},
        ),
      ]);
      await ask(server.address('/set'), cookies: cookies);
      final again = await ask(server.address(there), cookies: cookies);
      expect(again.sent['cookie'], contains('seen=1'));
      final other = await ask(
        server.address(there, onAnotherHost: true),
        cookies: cookies,
      );
      expect(other.sent['cookie'], isNot(contains('seen')));
    });
  });

  group('this device', () {
    /// A link of the web, which nobody asks here.
    SiteLink web(Uri address) => const SiteLink(
      'https://films.example/list',
      site: 'films.example',
    ).at(address);

    test('is asked by no list of the web', () async {
      for (final host in ['127.0.0.1', 'localhost', '2130706433', '0x7f.1']) {
        final address = Uri.parse(
          '${server.address(there)}'.replaceFirst('127.0.0.1', host),
        );
        final answered = await asker.ask(
          web(address),
          const Standing.nothing(),
        );
        expect(answered.verdict, isA<TryAgain>(), reason: host);
      }
      expect(server.requests, isEmpty);
    });

    test('has many names', () {
      for (final host in [
        ...['localhost', 'a.localhost', '127.0.0.1', '127.9.9.9', '0.0.0.0'],
        ...['::1', '::', '::ffff:127.0.0.1', '2130706433', '0x7f000001'],
        ...['0177.0.0.1', '127.1', '0', '127.0.0.1.', '0x7F.1'],
        ...['000000000000000177.0.0.1', '0x0000000000000000007f000001'],
        // Nobody can say what these are.
        ...['1.2.3.4.5', '999.1.1.1', '099.1', 'films.0x', '99999999999999'],
      ]) {
        expect(isOwnDevice(host), isTrue, reason: host);
      }
      for (final host in [
        ...['films.example', '128.0.0.1', '10.0.0.1', '192.168.1.2'],
        ...['2001:db8::1', 'localhost.example', '1270.0.0.1.example', ''],
        ...['0x7f000001.example', '127.example', '8.8', '0300.0250.1.2'],
      ]) {
        expect(isOwnDevice(host), isFalse, reason: host);
      }
    });
  });

  group('the network at home', () {
    const numbers = [
      ...['10.0.0.1', '10.255.1.2', '172.16.0.1', '172.31.9.9', '192.168.1.1'],
      ...['169.254.169.254', '3232235777', '0xc0a80101', '192.168.257'],
      ...['0300.0250.1.2', '::ffff:192.168.1.1', '::ffff:c0a8:101'],
      ...['fe80::1', 'fe80::1%eth0', 'febf::1', 'fc00::1', 'fd12:3456::1'],
    ];
    const names = [
      // Numbers too: those of Tailscale, and of a provider's own network.
      ...['100.64.0.1', '100.127.255.254', '::ffff:100.100.0.1'],
      ...['nas', 'nas.local', 'router.lan', 'films.home.arpa', 'tv.internal'],
      ...['NAS.local.', 'box.home'],
    ];
    const web = [
      ...['100.63.255.255', '100.128.0.1', 'a%25b.films.example'],
      ...['films.example', '172.15.0.1', '172.32.0.1', '11.0.0.1', '8.8.8.8'],
      ...['192.169.1.1', '169.253.1.1', '2001:db8::1', 'fec0::1', 'fe00::1'],
      ...['local.example', '10.0.0.1.example', 'homes.example', ''],
      ...['::ffff:8.8.8.8', 'mylocal.example'],
    ];

    test('has its own numbers and names', () {
      for (final host in [...numbers, ...names]) {
        expect(isAtHome(host), isTrue, reason: host);
        expect(isOwnDevice(host), isFalse, reason: host);
      }
      for (final host in web) {
        expect(isAtHome(host), isFalse, reason: host);
      }
    });

    test('is reached only by a link that leads there itself', () {
      const own = [
        ...['localhost', '127.0.0.1', '::1', '::1%lo0', 'ip6-localhost'],
        ...['ip6-loopback', 'localhost.localdomain', '::ffff:127.0.0.1'],
        // Only a number has a zone behind it.
        'a.b%25c.localhost',
      ];
      for (final to in [...numbers, ...names, ...own]) {
        expect(mayLeadTo(to, from: 'films.example'), isFalse, reason: to);
        expect(mayLeadTo(to, from: '8.8.8.8'), isFalse, reason: to);
        expect(mayLeadTo(to, from: '127.0.0.1'), isTrue, reason: to);
        // A server at home names others there, and never this device.
        for (final from in ['192.168.1.20', 'nas.local', 'fd00::20']) {
          expect(
            mayLeadTo(to, from: from),
            !own.contains(to),
            reason: '$to from $from',
          );
        }
      }
      for (final to in web) {
        expect(mayLeadTo(to, from: 'films.example'), isTrue, reason: to);
        expect(mayLeadTo(to, from: '192.168.1.20'), isTrue, reason: to);
      }
    });

    test('is asked by no list of the web', () async {
      for (final to in ['192.168.1.1', '[fe80::1]', 'router.lan']) {
        final answered = await asker.ask(
          const SiteLink(
            'https://films.example/list',
            site: 'films.example',
          ).at(Uri.parse('http://$to/')),
          const Standing.nothing(),
        );
        // Nobody was asked, or that would have been "unreachable".
        expect(
          (answered.verdict as TryAgain).why,
          TryAgainReason.notUnderstood,
          reason: to,
        );
      }
    });
  });

  group('a whole', () {
    Future<SiteWhole> whole(
      List<ServerStep> steps, {
      int most = 100,
      bool Function(Uint8List first)? isIt,
    }) {
      server.at('/list', steps);
      return asker.whole(link(), most: most, isIt: isIt);
    }

    List<int> gzipped(List<int> bytes) => gzip.encode(bytes);

    test('comes with the address that has answered', () async {
      server.at('/there', [const SendText('#EXTM3U')]);
      final came = await whole([
        SendElsewhere('${server.address('/there')}'),
      ]) as WholeCame;
      expect(utf8.decode(came.bytes), '#EXTM3U');
      expect(came.from, server.address('/there'));
    });

    test('is too long when it is, however it comes', () async {
      final long = 'a' * 101;
      expect(await whole([SendText(long)]), isA<WholeTooLong>());
      expect(await whole([SendText('a' * 100)]), isA<WholeCame>());
      final packed = Uint8List.fromList(gzipped(utf8.encode(long)));
      expect(packed.length, lessThan(60));
      expect(await whole([_bytes(packed)]), isA<WholeTooLong>());
    });

    test('that somebody has packed is unpacked, and a bomb is not', () async {
      final came = await whole([
        _bytes(Uint8List.fromList(gzipped(utf8.encode('#EXTM3U')))),
      ], isIt: (first) => first.first == 0x23) as WholeCame;
      expect(utf8.decode(came.bytes), '#EXTM3U');
      final bomb = Uint8List.fromList(gzipped(Uint8List(50 << 20)));
      expect(await whole([_bytes(bomb)], most: 1 << 20), isA<WholeTooLong>());
      // Cut in the middle of what is packed.
      final broken = Uint8List.fromList(
        gzipped(utf8.encode('#EXTM3U${'a1b2' * 9}')),
      ).sublist(0, 20);
      expect(await whole([_bytes(broken)]), isA<WholeNot>());
    });

    test('that is wanted as it comes is left as it is', () async {
      final key = Uint8List.fromList([0x1f, 0x8b, 8, 0, ...List.filled(12, 7)]);
      expect(await whole([_bytes(key)]), isA<WholeNot>());
      final came = await asker.whole(link(), most: 100, isAsItComes: true);
      expect((came as WholeCame).bytes, key);
    });

    test('that is something else gets the verdict of a film', () async {
      bool isList(Uint8List first) => first.first == 0x23;
      Verdict verdict(SiteWhole whole) => (whole as WholeNot).verdict;
      expect(
        verdict(await whole([const SendStatus(410)], isIt: isList)),
        isA<Refused>(),
      );
      expect(
        verdict(await whole([SendText.botCheck()], isIt: isList)),
        isA<BotCheck>(),
      );
      expect(
        verdict(await whole([SendFilm(SeedFilm(1, 90000))], isIt: isList)),
        isA<TheFilm>(),
      );
      expect(server.requests.last.sent, lessThan(90000 + 1));
      final cut = verdict(
        await whole([SendFilm(SeedFilm(1, 5000), cutAfter: 3000)], most: 10000),
      );
      expect((cut as TryAgain).why, TryAgainReason.cut);
    });
  });
}

ServerStep _bytes(Uint8List bytes) =>
    SendFilm(SeedFilm(0, bytes.length, head: bytes));
