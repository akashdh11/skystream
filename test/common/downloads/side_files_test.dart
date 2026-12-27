import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_core/sky_core.dart' show SubtitleFile;
import 'package:sky_data/sky_data.dart'
    show DownloadFile, DownloadRoot, DownloadSideFile;
import 'package:sky_extensions/sky_extensions.dart' show ProxyRules;
import 'package:skystream/common/downloads/side_files.dart';
import 'package:skystream/common/extensions/app_stream_addresses.dart';
import 'package:skystream/core/services/local_proxy_service.dart';
import 'package:skystream/features/player/domain/track_language.dart'
    show languageNameOf;

const String _srt = '1\n00:00:01,000 --> 00:00:02,500\nA line\n';
const String _vtt = 'WEBVTT\n\n00:01.000 --> 00:02.500\nA line\n';
const String _ass =
    '[Script Info]\nScriptType: v4.00+\n\n[Events]\n'
    'Dialogue: 0,0:00:01.00,0:00:02.50,Default,,0,0,0,,A line\n';
const String _page = '<!DOCTYPE html><title>Not here</title>';

List<int> _utf16(String text, {required bool isLittle}) => [
  if (isLittle) ...[0xFF, 0xFE] else ...[0xFE, 0xFF],
  for (final unit in text.codeUnits)
    if (isLittle) ...[unit & 0xFF, unit >> 8] else ...[unit >> 8, unit & 0xFF],
];

/// Headers that sign in at the film's site, by the names that extensions use.
const Map<String, String> _signsIn = {
  'authorization': 'made up',
  'cookie': 'made up',
  'x-emby-token': 'made up',
  'x-api-key': 'made up',
};

void main() {
  group('the form of a subtitle', () {
    void shows(String what, List<int> bytes, SubtitleForm? form) =>
        test(what, () => expect(subtitleFormOf(bytes), form));

    shows('SubRip', utf8.encode(_srt), SubtitleForm.srt);
    shows(
      'SubRip with Windows lines and full stops',
      utf8.encode('1\r\n0:00:01.0 --> 0:00:02.5\r\nA line\r\n'),
      SubtitleForm.srt,
    );
    shows('WebVTT', utf8.encode(_vtt), SubtitleForm.vtt);
    shows('SubStation Alpha', utf8.encode(_ass), SubtitleForm.ass);
    shows(
      'SubStation Alpha under a comment',
      utf8.encode('; made by hand\n\n$_ass'),
      SubtitleForm.ass,
    );
    shows('a mark in front', utf8.encode('\u{FEFF}$_vtt'), SubtitleForm.vtt);
    shows('two bytes a letter', _utf16(_srt, isLittle: true), SubtitleForm.srt);
    shows('and turned', _utf16(_ass, isLittle: false), SubtitleForm.ass);
    shows('an old code page', [
      ...latin1.encode(_srt),
      0xE9,
      0xFF,
      0x98,
    ], SubtitleForm.srt);
    shows('a web page', utf8.encode(_page), null);
    shows('a web page that shows one', utf8.encode('$_page\n$_srt'), null);
    shows('a playlist', utf8.encode('#EXTM3U\n#EXTINF:4,\na.vtt\n'), null);
    shows('an archive', [0x50, 0x4B, 3, 4, ...List.filled(200, 7)], null);
    shows('nothing', const [], null);
  });

  group('which are saved', () {
    List<String> labels(List<SubtitleFile>? offered, {String app = 'en'}) => [
      for (final subtitle in subtitlesToSave(
        offered,
        appLanguage: app,
        languageName: languageNameOf,
      ))
        subtitle.label,
    ];

    SubtitleFile of(String label, {String? lang, String? url}) => SubtitleFile(
      url: url ?? 'https://subs.example/$label.srt',
      label: label,
      lang: lang,
    );

    test('none of none', () {
      expect(labels(null), isEmpty);
      expect(labels([]), isEmpty);
    });

    test("the app's language comes first, then English, by code or name", () {
      final offered = [
        of('Deutsch', lang: 'ger'),
        of('English'),
        of('A', lang: 'hin'),
        of('Hindi (forced)'),
        of('B', lang: 'en-GB'),
      ];
      expect(labels(offered, app: 'hi'), [
        'A',
        'Hindi (forced)',
        'English',
        'B',
        'Deutsch',
      ]);
      expect(labels(offered).take(2), ['English', 'B']);
    });

    test('20 of 30, and not the ones the person can read are left out', () {
      final offered = [
        for (var i = 0; i < 29; i++) of('German $i', lang: 'de'),
        of('Last', lang: 'kn'),
      ];
      final saved = labels(offered, app: 'kn');
      expect(saved, hasLength(20));
      expect(saved.first, 'Last');
    });

    test('an address once, and only one that leads into the web', () {
      expect(
        labels([
          of('A', url: 'https://subs.example/1.srt'),
          of('Again', url: ' https://subs.example/1.srt '),
          of('File', url: 'file:///etc/hosts'),
          of('Data', url: 'data:text/vtt,WEBVTT'),
          of('Nothing', url: ''),
          of('Broken', url: 'http://['),
        ]),
        ['A'],
      );
    });
  });

  test('one that leads through our own proxy is kept by the address behind '
      'it, which outlives this start of the app', () async {
    final proxy = LocalProxyService.instance;
    addTearDown(proxy.shutdown);
    final address = await AppStreamAddresses().proxy(
      'https://subs.example/1.srt?sig=1',
      headers: const {'Referer': 'https://site.example/'},
      rules: const ProxyRules(),
    );
    final saved = subtitlesToSave(
      [SubtitleFile(url: address, label: 'English')],
      appLanguage: 'en',
      languageName: languageNameOf,
    );
    expect(saved.single.url, 'https://subs.example/1.srt?sig=1');
    expect(saved.single.headers, {'Referer': 'https://site.example/'});
  });

  group('what the row keeps of one', () {
    const full = WantedSubtitle(
      url: 'https://subs.example/1.srt?key=hidden',
      label: 'English',
      lang: 'en',
      headers: {'Cookie': 'hidden'},
      file: DownloadFile('Skystream/A/A.en.srt', root: DownloadRoot.documents),
      hasFailed: true,
    );

    test('comes back as it was', () {
      for (final subtitle in [
        full,
        const WantedSubtitle(url: 'https://a.example/', label: ''),
        const WantedSubtitle(
          url: 'https://a.example/',
          label: 'A',
          file: DownloadFile('/films/A.srt'),
        ),
        const WantedSubtitle(
          url: 'https://a.example/',
          label: 'A',
          isList: true,
        ),
      ]) {
        final json = jsonDecode(jsonEncode(subtitle.toJson()));
        expect(WantedSubtitle.fromJson(json), subtitle);
      }
    });

    test('damaged, is none, or loses only the damaged part', () {
      expect(WantedSubtitle.fromJson(null), isNull);
      expect(WantedSubtitle.fromJson({'url': 3, 'label': 'A'}), isNull);
      expect(
        WantedSubtitle.fromJson({
          'url': 'https://a.example/',
          'label': 'A',
          'lang': 7,
          'path': 'A.srt',
          'root': 'of a newer build',
        }),
        const WantedSubtitle(url: 'https://a.example/', label: 'A'),
      );
    });

    test('shows neither its address nor its headers', () {
      expect('$full', isNot(contains('hidden')));
      expect('$full', isNot(contains('subs.example')));
    });
  });

  group('saved beside a film', () {
    late Directory folder;
    late HttpServer server;
    late String film;
    late List<HttpRequest> asked;
    late Map<String, FutureOr<void> Function(HttpRequest)> answers;
    late List<(WantedSubtitle, DownloadSideFile)> noted;

    Uri address(String path) =>
        Uri.parse('http://127.0.0.1:${server.port}$path');

    WantedSubtitle wanted(
      String path, {
      String label = 'English',
      String? lang = 'en',
    }) => WantedSubtitle(url: '${address(path)}', label: label, lang: lang);

    void gives(String path, Object body, {int status = 200}) =>
        answers[path] = (request) {
          request.response
            ..statusCode = status
            ..add(body is String ? utf8.encode(body) : body as List<int>);
        };

    setUp(() async {
      folder = Directory.systemTemp.createTempSync('side_files');
      film = p.join(folder.path, 'A film');
      asked = [];
      answers = {};
      noted = [];
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((request) async {
        asked.add(request);
        final answer = answers[request.uri.path];
        if (answer == null) {
          request.response.statusCode = 404;
        } else {
          await answer(request);
        }
        await request.response.close();
      });
    });
    tearDown(() async {
      await server.close(force: true);
      folder.deleteSync(recursive: true);
    });

    SideFiles sideFiles({
      Duration limit = const Duration(seconds: 5),
      String? documents,
    }) {
      final dio = Dio();
      addTearDown(() => dio.close(force: true));
      return SideFiles(
        dio: dio,
        languageName: languageNameOf,
        documents: documents,
        limit: limit,
      );
    }

    Future<bool> note(WantedSubtitle wanted, DownloadSideFile file) async {
      noted.add((wanted, file));
      return true;
    }

    /// The names in the folder, in order.
    List<String> there() =>
        [for (final file in folder.listSync()) p.basename(file.path)]..sort();

    test(
      'each form gets its own ending, and the bytes stay as they came',
      () async {
        final wide = _utf16(_srt, isLittle: true);
        gives('/1', wide);
        gives('/2', _vtt);
        gives('/3', _ass);
        final missing = await sideFiles().fetch(
          [
            wanted('/1'),
            wanted('/2', label: 'Hindi', lang: null),
            wanted('/3', label: '日本語 / signs', lang: null),
          ],
          beside: film,
          note: note,
        );
        expect(missing, isEmpty);
        expect(there(), [
          'A film.Hindi.vtt',
          'A film.Japanese.ass',
          'A film.en.srt',
        ]);
        expect(File('$film.en.srt').readAsBytesSync(), wide);
        expect(
          {for (final (_, side) in noted) side.label: side.file.path},
          {
            'English': '$film.en.srt',
            'Hindi': '$film.Hindi.vtt',
            '日本語 / signs': '$film.Japanese.ass',
          },
        );
      },
    );

    test(
      'two of one language, and what lies there already, stay apart',
      () async {
        gives('/1', _srt);
        gives('/2', _srt);
        File('$film.en.srt').writeAsStringSync('mine');
        final missing = await sideFiles().fetch(
          [wanted('/1'), wanted('/2')],
          beside: film,
          note: note,
          others: [
            DownloadSideFile(
              file: DownloadFile('$film.EN.2.srt'),
              label: 'Old',
            ),
          ],
        );
        expect(missing, isEmpty);
        expect(there(), [
          'A film.en.3.srt',
          'A film.en.4.srt',
          'A film.en.srt',
        ]);
        expect(File('$film.en.srt').readAsStringSync(), 'mine');
      },
    );

    test(
      'a language that says nothing, or too much, still makes a name',
      () async {
        gives('/1', _srt);
        gives('/2', _srt);
        gives('/3', _srt);
        await sideFiles().fetch(
          [
            wanted('/1', label: ' ', lang: null),
            wanted('/2', label: 'क' * 300, lang: null),
            wanted('/3', label: 'x', lang: '../../etc'),
          ],
          beside: film,
          note: note,
        );
        expect(there(), hasLength(3));
        expect(there(), contains('A film.subtitle.srt'));
        expect(
          there().map((name) => utf8.encode(name).length),
          everyElement(lessThan(60)),
        );
      },
    );

    test('a web page and one of 6 MB are left out at once', () async {
      gives('/page', _page);
      answers['/large'] = (request) async {
        final piece = Uint8List(256 * 1024)..fillRange(0, 256 * 1024, 65);
        request.response.write(_srt);
        try {
          for (var i = 0; i < 24; i++) {
            request.response.add(piece);
            await request.response.flush();
          }
        } on Object {
          // Whoever asked has gone.
        }
      };
      final missing = await sideFiles().fetch(
        [wanted('/page'), wanted('/large')],
        beside: film,
        note: note,
      );
      expect(missing, isEmpty);
      expect(noted, isEmpty);
      expect(there(), isEmpty);
    });

    test('one that fails is missing once, and then left out', () async {
      gives('/2', _srt);
      final first = await sideFiles().fetch(
        [wanted('/gone'), wanted('/2')],
        beside: film,
        note: note,
      );
      expect(first, [
        WantedSubtitle(
          url: '${address('/gone')}',
          label: 'English',
          lang: 'en',
          hasFailed: true,
        ),
      ]);
      expect(there(), ['A film.en.srt']);

      expect(await sideFiles().fetch(first, beside: film, note: note), isEmpty);
      expect(there(), ['A film.en.srt']);
    });

    test("a stream's own is what its reader gives; where that has none it is "
        'left out, and where it cannot say it is missing once more', () async {
      final tracks = [
        for (final label in ['There', 'None', 'Later'])
          WantedSubtitle(
            url: '${address('/$label.m3u8')}',
            label: label,
            isList: true,
          ),
      ];
      Future<Uint8List?> read(WantedSubtitle wanted) async =>
          switch (wanted.label) {
            'There' => utf8.encode(_vtt),
            'None' => null,
            _ => throw StateError('not now'),
          };
      final missing = await sideFiles().fetch(
        tracks,
        beside: film,
        note: note,
        readTrack: read,
      );
      expect(there(), ['A film.There.vtt']);
      expect([for (final it in missing) it.label], ['Later']);
      expect((missing.single.hasFailed, missing.single.isList), (true, true));
      expect(asked, isEmpty, reason: 'its address is a list');
      expect(
        await sideFiles().fetch(missing, beside: film, note: note),
        isEmpty,
        reason: 'nobody can read it: the second time it is left out',
      );
    });

    test('one that never answers holds nobody up', () async {
      answers['/slow'] = (_) =>
          Future<void>.delayed(const Duration(minutes: 1));
      gives('/2', _srt);
      final missing = await sideFiles(limit: const Duration(milliseconds: 200))
          .fetch([wanted('/slow'), wanted('/2')], beside: film, note: note);
      expect(missing.single.url, '${address('/slow')}');
      expect(missing.single.hasFailed, isTrue);
      expect(there(), ['A film.en.srt']);
    });

    /// The one at [path] whose row says already that it is `A film.en.7.srt`.
    WantedSubtitle begun(String path, {bool hasFailed = false}) =>
        WantedSubtitle(
          url: '${address(path)}',
          label: 'English',
          lang: 'en',
          file: DownloadFile('$film.en.7.srt'),
          hasFailed: hasFailed,
        );

    test('after a kill it goes where the row says already', () async {
      gives('/1', _srt);
      // The kill came in the middle, or before the row was told of the end.
      for (final left in ['A film.en.7.srt.part', 'A film.en.7.srt']) {
        File(p.join(folder.path, left))
            .writeAsStringSync(left.endsWith('.part') ? '1\n00:0' : _srt);
        expect(
          await sideFiles().fetch([begun('/1')], beside: film, note: note),
          isEmpty,
        );
        expect(there(), ['A film.en.7.srt'], reason: left);
        expect(File('$film.en.7.srt').readAsStringSync(), _srt);
        File('$film.en.7.srt').deleteSync();
      }
    });

    test('given up, it leaves no half behind', () async {
      gives('/page', _page);
      for (final left in [
        begun('/gone', hasFailed: true),
        // What comes the next time is no subtitle at all.
        begun('/page'),
      ]) {
        File('$film.en.7.srt.part').writeAsStringSync('1\n00:0');
        expect(
          await sideFiles().fetch([left], beside: film, note: note),
          isEmpty,
        );
        expect(there(), isEmpty, reason: left.url);
      }
    });

    test('what a person has put at its name is theirs', () async {
      gives('/1', _srt);
      File('$film.en.7.srt').writeAsStringSync('mine');
      for (final left in [begun('/gone', hasFailed: true), begun('/1')]) {
        expect(
          await sideFiles().fetch([left], beside: film, note: note),
          isEmpty,
        );
        expect(File('$film.en.7.srt').readAsStringSync(), 'mine');
      }
      expect(there(), ['A film.en.7.srt', 'A film.en.srt']);
      expect(File('$film.en.srt').readAsStringSync(), _srt);
    });

    test("its film's folder is made, but no Skystream", () async {
      gives('/1', _srt);
      final top = Directory(p.join(folder.path, 'Skystream'));
      final beside = p.join(top.path, 'A show', 'Season 1', 'S1-E1');
      Future<List<WantedSubtitle>> fetched() =>
          sideFiles().fetch([wanted('/1')], beside: beside, note: note);

      // Its card is out.
      expect((await fetched()).single.hasFailed, isTrue);
      expect(top.existsSync(), isFalse);

      top.createSync();
      expect(await fetched(), isEmpty);
      expect(File('$beside.en.srt').readAsStringSync(), _srt);
    });

    test('the row names a file before it is written', () async {
      gives('/1', _srt);
      await sideFiles().fetch(
        [wanted('/1')],
        beside: film,
        note: (wanted, side) async {
          expect(wanted.file, side.file);
          expect(there(), isEmpty);
          return true;
        },
      );
      expect(there(), ['A film.en.srt']);
    });

    test('nothing is written for a download that has gone', () async {
      for (var i = 0; i < 6; i++) {
        gives('/$i', _srt);
      }
      final all = [for (var i = 0; i < 6; i++) wanted('/$i')];
      final missing = await sideFiles().fetch(
        all,
        beside: film,
        note: (_, _) async => false,
      );
      expect(there(), isEmpty);
      expect(missing.map((it) => it.url), all.map((it) => it.url));
      expect(missing.map((it) => it.hasFailed), everyElement(isFalse));
    });

    test('a stop ends it, and what is missing has not failed', () async {
      final cancel = CancelToken();
      final arrived = Completer<void>();
      answers['/slow'] = (_) {
        arrived.complete();
        return Future<void>.delayed(const Duration(minutes: 1));
      };
      final fetched = sideFiles().fetch(
        [wanted('/slow')],
        beside: film,
        note: note,
        cancel: cancel,
      );
      await arrived.future;
      cancel.cancel();
      expect(await fetched, [wanted('/slow')]);
    });

    test('30 of them are never asked for all at once', () async {
      var open = 0;
      var most = 0;
      for (var i = 0; i < 30; i++) {
        answers['/$i'] = (request) async {
          most = ++open > most ? open : most;
          await Future<void>.delayed(const Duration(milliseconds: 5));
          open--;
          request.response.write(_srt);
        };
      }
      await sideFiles().fetch(
        [for (var i = 0; i < 30; i++) wanted('/$i')],
        beside: film,
        note: note,
      );
      expect(there(), hasLength(30));
      expect(most, lessThanOrEqualTo(3));
    });

    test('a folder that cannot be written fails as a site does', () async {
      gives('/1', _srt);
      final missing = await sideFiles().fetch(
        [wanted('/1')],
        beside: p.join(folder.path, 'no such folder', 'A film'),
        note: note,
      );
      expect(missing.single.hasFailed, isTrue);
    });

    test(
      "they are asked for with the link's headers, but for the film's own",
      () async {
        gives('/home', _srt);
        gives('/away', _srt);
        gives('/own', _srt);
        await sideFiles().fetch(
          [
            wanted('/home'),
            wanted('/away'),
            WantedSubtitle(
              url: '${address('/own')}',
              label: 'English',
              headers: const {'Referer': 'https://own.example/'},
            ),
          ],
          beside: film,
          note: note,
          headers: const {
            'Referer': 'https://film.example/',
            ..._signsIn,
            'Range': 'bytes=0-',
            'Host': 'film.example',
          },
          isHome: (address) => address.path == '/home',
        );
        final by = {
          for (final request in asked) request.uri.path: request.headers,
        };
        expect(by['/home']!.value('referer'), 'https://film.example/');
        expect(by['/home']!.value('range'), isNull);
        expect(by['/home']!.value('host'), startsWith('127.0.0.1'));
        expect(by['/away']!.value('referer'), 'https://film.example/');
        expect(by['/own']!.value('referer'), 'https://own.example/');
        for (final name in _signsIn.keys) {
          expect(by['/home']!.value(name), 'made up', reason: name);
          expect(by['/away']!.value(name), isNull, reason: name);
          expect(by['/own']!.value(name), isNull, reason: name);
        }
      },
    );

    test('nothing that signs in goes anywhere while nobody knows the film\'s '
        'site', () async {
      gives('/1', _srt);
      await sideFiles().fetch(
        [wanted('/1')],
        beside: film,
        note: note,
        headers: const {'Referer': 'https://film.example/', ..._signsIn},
      );
      final headers = asked.single.headers;
      expect(headers.value('referer'), 'https://film.example/');
      for (final name in _signsIn.keys) {
        expect(headers.value(name), isNull, reason: name);
      }
    });

    /// Answers [path] with a redirect to [to].
    void leads(String path, String to) => answers[path] = (request) {
      request.response
        ..statusCode = 302
        ..headers.set('location', to);
    };

    test('a redirect to another site leaves behind what signs in, for good, '
        'and the rest goes along', () async {
      // Another port is another site.
      final other = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => other.close(force: true));
      final askedThere = <HttpRequest>[];
      other.listen((request) async {
        askedThere.add(request);
        request.response
          ..statusCode = 302
          ..headers.set('location', '${address('/back')}');
        await request.response.close();
      });
      leads('/1', '/2');
      leads('/2', 'http://127.0.0.1:${other.port}/x');
      gives('/back', _srt);

      final left = await sideFiles().fetch(
        [
          WantedSubtitle(
            url: '${address('/1')}',
            label: 'English',
            lang: 'en',
            headers: const {'Referer': 'https://film.example/', ..._signsIn},
          ),
        ],
        beside: film,
        note: note,
      );
      expect(left, isEmpty);
      expect(there(), ['A film.en.srt']);
      expect(
        [for (final request in asked) request.uri.path],
        ['/1', '/2', '/back'],
      );
      for (final name in _signsIn.keys) {
        expect(asked[0].headers.value(name), 'made up', reason: name);
        expect(asked[1].headers.value(name), 'made up', reason: name);
        expect(askedThere.single.headers.value(name), isNull, reason: name);
        expect(asked[2].headers.value(name), isNull, reason: name);
      }
      for (final request in [...asked, ...askedThere]) {
        expect(request.headers.value('referer'), 'https://film.example/');
      }
    });

    test(
      'a redirect in a circle, to a file or to nothing is no subtitle',
      () async {
        leads('/round', '/round');
        leads('/file', 'file:///etc/hosts');
        answers['/nothing'] = (request) => request.response.statusCode = 302;
        final left = await sideFiles().fetch(
          [wanted('/round'), wanted('/file'), wanted('/nothing')],
          beside: film,
          note: note,
        );
        expect(left, hasLength(3));
        expect(left.map((one) => one.hasFailed), everyElement(isTrue));
        expect(there(), isEmpty);
        expect(asked, hasLength(6 + 1 + 1));
      },
    );

    test('on iOS the row gets the path below Documents', () async {
      gives('/1', _srt);
      await sideFiles(documents: folder.path)
          .fetch([wanted('/1')], beside: film, note: note);
      expect(
        noted.single.$2.file,
        const DownloadFile('A film.en.srt', root: DownloadRoot.documents),
      );
      expect(there(), ['A film.en.srt']);
    });
  });
}
