// Plan 5B's R7, line by line and column by column. Each line of the table is
// asked with nothing there, with a part, and for a link that the person has
// just chosen; and with the size known on both sides, on one, and on none.

import 'dart:convert';

import 'package:sky_downloads/sky_downloads.dart';
import 'package:sky_downloads/testing.dart';
import 'package:test/test.dart';

import '../support/words.dart';

/// The size of the film that is there in part, and where it is asked to go on.
const _ours = 100000;
const _asked = 90000;

final _film = SeedFilm(1, _ours);
final _another = SeedFilm(2, 5000000);

/// What the site says of a size: one that a line is about, or nothing.
typedef _Said = Heard Function({required int from, required bool saysSize});

/// What is expected, by who knows a size. With nothing there nobody asks for
/// ours.
typedef _BySize = ({String both, String ours, String theirs, String none});

SiteAnswer _answer(
  int status, {
  Map<String, String> headers = const {},
  List<int>? first,
  int from = 0,
  bool isAllHttps = true,
}) => SiteAnswer(
  status: status,
  headers: headers,
  first: first ?? _film.bytes(from, from + 1024),
  isAllHttps: isAllHttps,
);

SiteAnswer _text(
  int status,
  String text, {
  String type = 'text/html',
  Map<String, String> headers = const {},
  bool isAllHttps = true,
}) => _answer(
  status,
  first: utf8.encode(text),
  headers: {
    'content-type': type,
    'content-length': '${utf8.encode(text).length}',
    ...headers,
  },
  isAllHttps: isAllHttps,
);

String _place(int from, int size, {required bool saysSize}) =>
    'bytes $from-${size - 1}/${saysSize ? size : '*'}';

/// One line of the table. [all] is for a line that asks for nothing else.
void _line(
  String line,
  _Said said, {
  String? all,
  ({String says, String silent})? nothing,
  _BySize? part,
  _BySize? chosen,
}) {
  group(line, () {
    void expects(
      String column,
      String? expected, {
      required bool isPart,
      required bool justChosen,
      required int? ours,
      required bool saysSize,
    }) => test(column, () {
      final from = isPart ? _asked : 0;
      final verdict = verdictOn(
        said(from: from, saysSize: saysSize),
        isPart
            ? Standing.part(size: ours, justChosen: justChosen)
            : const Standing.nothing(),
        askedFrom: from,
      );
      expect(inWords(verdict), expected ?? all);
    });

    for (final saysSize in [true, false]) {
      expects(
        'nothing there, the site ${saysSize ? 'says' : "doesn't say"} a size',
        saysSize ? nothing?.says : nothing?.silent,
        isPart: false,
        justChosen: false,
        ours: null,
        saysSize: saysSize,
      );
    }
    for (final (column, justChosen, expected) in [
      ('a part', false, part),
      ('a part, and a link just chosen', true, chosen),
    ]) {
      for (final (sizes, ours, saysSize, it) in [
        ('both sizes known', _ours, true, expected?.both),
        ('only ours known', _ours, false, expected?.ours),
        ('only theirs known', null, true, expected?.theirs),
        ('no size known', null, false, expected?.none),
      ]) {
        expects(
          '$column, $sizes',
          it,
          isPart: true,
          justChosen: justChosen,
          ours: ours,
          saysSize: saysSize,
        );
      }
    }
  });
}

_BySize _unlessBoth(String both, String else_) =>
    (both: both, ours: else_, theirs: else_, none: else_);

_BySize _whateverIsKnown(String it) =>
    (both: it, ours: it, theirs: it, none: it);

void main() {
  const page = '<!doctype html><html><body>Gone</body></html>';

  group('a bot check', () {
    _line(
      'in the headers',
      ({required from, required saysSize}) => _text(
        403,
        page,
        headers: {'server': 'cloudflare', 'cf-mitigated': 'challenge'},
      ),
      all: 'bot check',
    );
    _line(
      'in the page alone, with a status that says busy',
      ({required from, required saysSize}) => _text(
        503,
        '<title>Just a moment...</title>',
        headers: {'server': 'cloudflare'},
      ),
      all: 'bot check',
    );
    _line(
      'with a status that says all is well',
      ({required from, required saysSize}) => _text(
        200,
        '<html><script src="/.within.website/x/main.js"></script></html>',
      ),
      all: 'bot check',
    );
    _line(
      'none: a block page of the same firm is a refusal',
      ({required from, required saysSize}) => _text(
        403,
        '<title>Attention Required! | Cloudflare</title>',
        headers: {'server': 'cloudflare'},
      ),
      all: 'refused',
    );
  });

  group('no answer, or none that says anything', () {
    _line(
      'the site is not reached',
      ({required from, required saysSize}) =>
          const NoAnswer(NoAnswerReason.unreachable),
      all: 'again: unreachable',
    );
    _line(
      'a cut line',
      ({required from, required saysSize}) =>
          const NoAnswer(NoAnswerReason.cut),
      all: 'again: cut',
    );
    for (final status in [408, 429, 500, 502, 503, 504, 520]) {
      _line(
        '$status',
        ({required from, required saysSize}) => _text(status, page),
        all: 'again: busy',
      );
    }
    for (final status in [100, 201, 202, 204, 205, 302, 304, 600]) {
      _line(
        '$status, which the table does not name',
        ({required from, required saysSize}) => _answer(status, first: []),
        all: 'again: notUnderstood',
      );
    }
    _line(
      'a 200 without a byte',
      ({required from, required saysSize}) => _answer(
        200,
        first: [],
        headers: {if (saysSize) 'content-length': '0'},
      ),
      all: 'again: notUnderstood',
    );
    _line(
      'a compressed 200, although nobody asked for one',
      ({required from, required saysSize}) => _answer(
        200,
        first: [0x1f, 0x8b, 8, 0, 0, 0, 0, 0],
        headers: {
          'content-encoding': 'gzip',
          if (saysSize) 'content-length': '8',
        },
      ),
      all: 'again: notUnderstood',
    );
  });

  for (final status in [400, 401, 403, 404, 410, 451]) {
    _line(
      '$status',
      ({required from, required saysSize}) => _text(status, page),
      all: 'refused',
    );
  }

  group('a playlist', () {
    for (final (name, text) in [
      ('HLS', '\ufeff#EXTM3U\n#EXTINF:4,\na.ts\n'),
      ('DASH', '<?xml version="1.0"?>\n<MPD type="static"></MPD>'),
    ]) {
      for (final type in ['application/vnd.apple.mpegurl', 'video/mp4', '']) {
        _line(
          '$name as "$type"',
          ({required from, required saysSize}) => _text(200, text, type: type),
          all: 'playlist',
        );
      }
    }
  });

  group('a text in the place of a film', () {
    for (final (name, text, type) in [
      ('a page', page, 'text/html'),
      ('a page that calls itself a video', page, 'video/mp4'),
      ('JSON', '{"error":"expired"}', 'application/json'),
      ('JSON that calls itself bytes', '[]', 'application/octet-stream'),
      ('a word', 'Gone\r\n', 'text/plain'),
      ('a page in another alphabet', 'Файл удалён', 'text/html'),
    ]) {
      _line(
        '$name, https all the way',
        ({required from, required saysSize}) => _text(200, text, type: type),
        all: 'refused',
      );
      _line(
        '$name, one step of it over http',
        ({required from, required saysSize}) =>
            _text(200, text, type: type, isAllHttps: false),
        all: 'again: signIn',
      );
    }
  });

  for (final (name, bytes) in [
    ('small end first', [0xff, 0xfe, 0x3c, 0x00, 0x21, 0x00]),
    ('big end first', [0xfe, 0xff, 0x00, 0x3c, 0x00, 0x21]),
  ]) {
    _line(
      'a page in UTF-16, $name',
      ({required from, required saysSize}) =>
          _answer(200, first: bytes, headers: const {}),
      all: 'refused',
    );
  }

  for (final (name, mark) in [
    ('small end first', [0xff, 0xfe]),
    ('big end first', [0xfe, 0xff]),
  ]) {
    test('a locked part that begins as UTF-16 does by chance, $name, is a '
        'film', () {
      final part = [...mark, ...SeedFilm(5, 14).bytes(0, 14)];
      expect(
        verdictOn(
          _answer(200, first: part, headers: const {}),
          const Standing.nothing(),
          askedFrom: null,
        ),
        isA<TheFilm>(),
      );
    });
  }

  // From here on the answer is a film's.
  for (final (name, size, ofAPart) in [
    ('a larger film', 5000000, 'another'),
    ('a smaller film', 60000, 'another'),
    ('one of just half the size', 50000, 'another'),
    ('one of under half the size', 49999, 'clip'),
  ]) {
    final film = SeedFilm(2, size);
    final isClip = ofAPart == 'clip';
    _line(
      '200 with $name',
      ({required from, required saysSize}) => _answer(
        200,
        first: film.bytes(0, 1024),
        headers: {if (saysSize) 'content-length': '$size'},
      ),
      nothing: (says: 'the film, $size', silent: 'the film, ?'),
      part: _unlessBoth(
        isClip ? 'refused' : 'another film, $size',
        'compare from 0',
      ),
      chosen: _unlessBoth('another film, $size', 'compare from 0'),
    );
    _line(
      '206 from the asked place, of $name',
      ({required from, required saysSize}) => _answer(
        206,
        first: _another.bytes(from, from + 1024),
        headers: {
          'content-range': saysSize
              ? 'bytes $from-${from + 9}/${from + 10 > size ? '*' : size}'
              : 'bytes $from-${from + 9}/*',
        },
      ),
      nothing: (says: 'the film, $size, ranges', silent: 'the film, ?, ranges'),
      // A film that ends before the asked place can't say so in a 206: it is
      // the 416 below.
      part: _unlessBoth(
        size > _asked ? 'ask from 0' : 'compare from $_asked, ranges',
        'compare from $_asked, ranges',
      ),
      chosen: _unlessBoth(
        size > _asked ? 'ask from 0' : 'compare from $_asked, ranges',
        'compare from $_asked, ranges',
      ),
    );
    _line(
      '416 that names $name',
      ({required from, required saysSize}) => _answer(
        416,
        first: [],
        headers: {'content-range': 'bytes */${saysSize ? size : '*'}'},
      ),
      nothing: (says: 'ask without a range', silent: 'ask without a range'),
      part: _unlessBoth(
        isClip ? 'refused' : 'ask from 0',
        'ask without a range',
      ),
      chosen: _unlessBoth('ask from 0', 'ask without a range'),
    );
  }

  _line(
    '206 from the asked place, of our size',
    ({required from, required saysSize}) => _answer(
      206,
      from: from,
      headers: {'content-range': _place(from, _ours, saysSize: saysSize)},
    ),
    nothing: (says: 'the film, $_ours, ranges', silent: 'the film, ?, ranges'),
    part: _whateverIsKnown('compare from $_asked, ranges'),
    chosen: _whateverIsKnown('compare from $_asked, ranges'),
  );
  _line(
    '200 with our size',
    ({required from, required saysSize}) => _answer(
      200,
      headers: {
        // It gives none, whatever it says: it was asked for one.
        'accept-ranges': 'bytes',
        if (saysSize) 'content-length': '$_ours',
      },
    ),
    nothing: (says: 'the film, $_ours', silent: 'the film, ?'),
    part: _whateverIsKnown('compare from 0'),
    chosen: _whateverIsKnown('compare from 0'),
  );
  _line(
    '206 that begins before the asked place',
    ({required from, required saysSize}) => _answer(
      206,
      from: from ~/ 2,
      headers: {'content-range': _place(from ~/ 2, _ours, saysSize: saysSize)},
    ),
    nothing: (says: 'the film, $_ours, ranges', silent: 'the film, ?, ranges'),
    part: _whateverIsKnown('compare from ${_asked ~/ 2}'),
    chosen: _whateverIsKnown('compare from ${_asked ~/ 2}'),
  );
  for (final (name, place) in <(String, String? Function(int, bool))>[
    (
      'begins behind the asked place',
      (from, saysSize) => _place(from + 1, _ours, saysSize: saysSize),
    ),
    ("doesn't say its place", (_, _) => null),
    ('says a place that can not be', (from, _) => 'bytes $from-3/2'),
    ('says something else', (_, _) => 'sesame'),
  ]) {
    _line(
      '206 that $name',
      ({required from, required saysSize}) => _answer(
        206,
        from: from,
        headers: {
          'content-range': ?place(from, saysSize),
          // Of the stretch, and never of the film.
          'content-length': '10000',
        },
      ),
      nothing: (says: 'ask without a range', silent: 'ask without a range'),
      part: _whateverIsKnown('ask without a range'),
      chosen: _whateverIsKnown('ask without a range'),
    );
  }
  _line(
    '416 with our size',
    ({required from, required saysSize}) => _answer(
      416,
      first: [],
      headers: {if (saysSize) 'content-range': 'bytes */$_ours'},
    ),
    nothing: (says: 'ask without a range', silent: 'ask without a range'),
    part: _whateverIsKnown('ask without a range'),
    chosen: _whateverIsKnown('ask without a range'),
  );

  test('a refusal beside another connection to the site is no verdict', () {
    const alone = Standing.part(size: _ours);
    const inCompany = Standing.part(size: _ours, inCompany: true);
    for (final answer in [
      _text(403, page),
      _text(200, page),
      _answer(200, headers: {'content-length': '100'}),
    ]) {
      expect(inWords(verdictOn(answer, alone, askedFrom: _asked)), 'refused');
      expect(
        inWords(verdictOn(answer, inCompany, askedFrom: _asked)),
        'refused in company',
      );
    }
    expect(
      inWords(
        verdictOn(
          _text(404, page),
          const Standing.nothing(inCompany: true),
          askedFrom: 0,
        ),
      ),
      'refused in company',
    );
  });

  test('a short clip is found out without a journal too, by what the app knows '
      'of the size, or by what is there', () {
    String of(int? size, Standing standing) => inWords(
      verdictOn(
        _answer(
          200,
          first: SeedFilm(2, 60000).bytes(0, 1024),
          headers: {if (size != null) 'content-length': '$size'},
        ),
        standing,
        askedFrom: 0,
      ),
    );
    const nothing = Standing.nothing(least: 100000);
    expect(of(49999, nothing), 'refused');
    // The number can be rough, and says nothing more.
    expect(of(50000, nothing), 'the film, 50000');
    expect(of(null, nothing), 'the film, ?');
    expect(of(49999, const Standing.nothing()), 'the film, 49999');

    const part = Standing.part(least: 100000);
    expect(of(49999, part), 'refused');
    expect(of(50000, part), 'compare from 0');
    expect(
      of(49999, const Standing.part(least: 100000, justChosen: true)),
      'compare from 0',
    );
    // Once the site has said the size, that one counts.
    expect(
      of(60000, const Standing.part(size: 60000, least: 900000)),
      'compare from 0',
    );
  });

  test('asked from the first byte with a part there, the answer is the '
      'whole proof', () {
    String of(Heard answer, {bool justChosen = false, int? askedFrom = 0}) =>
        inWords(
          verdictOn(
            answer,
            Standing.part(size: _ours, justChosen: justChosen),
            askedFrom: askedFrom,
          ),
        );
    SiteAnswer stretch(int size, {List<int>? first}) => _answer(
      206,
      first: first ?? _another.bytes(0, 1024),
      headers: {'content-range': 'bytes 0-${size - 1}/$size'},
    );
    expect(of(stretch(150000)), 'another film, 150000, ranges');
    expect(of(stretch(_ours)), 'compare from 0, ranges');
    expect(of(stretch(400)), 'refused');
    expect(of(stretch(400), justChosen: true), 'another film, 400, ranges');
    // A site that serves its error page as a file, stretches and all: what was
    // loaded isn't given up for that, not even for a link just chosen.
    for (final justChosen in [true, false]) {
      expect(
        of(stretch(400, first: utf8.encode(page)), justChosen: justChosen),
        'refused',
      );
      expect(
        of(
          stretch(400, first: utf8.encode('#EXTM3U\n')),
          justChosen: justChosen,
        ),
        'playlist',
      );
    }
  });

  test('asked without a range, there is nothing left to ask', () {
    String of(Heard answer, [Standing standing = const Standing.nothing()]) =>
        inWords(verdictOn(answer, standing, askedFrom: null));
    SiteAnswer stretch(String? place, {String type = 'video/mp4'}) =>
        _answer(206, headers: {'content-range': ?place, 'content-type': type});
    const part = Standing.part(size: _ours);
    expect(of(_answer(416, first: [])), 'again: notUnderstood');
    expect(of(_answer(416, first: []), part), 'again: notUnderstood');
    // Some send a 206 for everything.
    expect(of(stretch(null)), 'the film, ?');
    expect(of(stretch(null), part), 'compare from 0');
    expect(of(stretch('bytes 0-99999/$_ours'), part), 'compare from 0');
    expect(of(stretch('bytes 0-9/10'), part), 'refused');
    expect(of(stretch('bytes 5-9/10'), part), 'again: notUnderstood');
    expect(
      of(stretch(null, type: 'multipart/byteranges; boundary=a')),
      'again: notUnderstood',
    );
  });

  test('a 200 that says a place is a 206 by another name', () {
    final answer = _answer(
      200,
      from: _asked,
      headers: {
        'content-range': 'bytes $_asked-99999/$_ours',
        'content-length': '10000',
      },
    );
    expect(
      inWords(
        verdictOn(answer, const Standing.part(size: _ours), askedFrom: _asked),
      ),
      'compare from $_asked, ranges',
    );
    // Else this would be a film that begins in the middle.
    expect(
      inWords(verdictOn(answer, const Standing.nothing(), askedFrom: 0)),
      'ask without a range',
    );
  });

  test('a film is one whatever the site calls it, and whatever it says of its '
      'form', () {
    for (final headers in [
      {'content-type': 'application/octet-stream'},
      {'content-type': 'text/plain'},
      {'content-type': 'text/html; charset=utf-8'},
      {'content-type': 'application/vnd.apple.mpegurl'},
      {'content-type': ''},
      // Many a store has one of these beside a film that isn't compressed.
      {'content-encoding': 'gzip'},
      {'content-encoding': 'utf-8'},
    ]) {
      expect(
        inWords(
          verdictOn(
            _answer(200, headers: headers),
            const Standing.nothing(),
            askedFrom: 0,
          ),
        ),
        'the film, ?',
        reason: '$headers',
      );
    }
  });

  test('what follows is said to the byte', () {
    final verdict = verdictOn(
      _answer(
        206,
        from: _asked,
        headers: {'content-range': 'bytes $_asked-90999/$_ours'},
      ),
      const Standing.part(),
      askedFrom: _asked,
    );
    expect(
      verdict,
      isA<ToCompare>()
          .having((it) => it.from, 'from', _asked)
          // A site that gives only so much at a time: that is no cut.
          .having((it) => it.until, 'until', 91000)
          .having((it) => it.size, 'size', _ours),
    );
    final whole = verdictOn(
      _answer(200, headers: {'content-length': '$_ours'}),
      const Standing.nothing(),
      askedFrom: 0,
    );
    expect((whole as TheFilm).until, _ours);
    final endless = verdictOn(
      _answer(200),
      const Standing.nothing(),
      askedFrom: 0,
    );
    expect((endless as TheFilm).until, isNull);
  });

  test('a busy site says how long, and whether that is for all its films', () {
    TryAgain of(int status, [String? after]) => verdictOn(
      _text(status, page, headers: {'retry-after': ?after}),
      const Standing.nothing(),
      askedFrom: 0,
    ) as TryAgain;
    expect(of(429, '120').after, const Duration(minutes: 2));
    expect(of(503, 'Sun, 06 Nov 1994 08:49:37 GMT').after, Duration.zero);
    expect(of(503, 'soon').after, isNull);
    expect(of(429).after, isNull);
    expect(
      [
        for (final it in [429, 503]) of(it).isTheSites,
      ],
      [true, true],
    );
    expect(
      [
        for (final it in [408, 500]) of(it).isTheSites,
      ],
      [false, false],
    );
    expect(of(502).status, 502);
  });

  test(
    'for every answer there could be, a part is only given up for proof',
    () {
      final heads = [
        _film.bytes(0, 1024),
        _another.bytes(0, 1024),
        _film.bytes(_asked, _asked + 1024),
        utf8.encode(page),
        utf8.encode('#EXTM3U'),
        const <int>[],
      ];
      final places = [
        null,
        'sesame',
        for (final from in [0, 1, 50000, _asked, 95000])
          for (final size in ['*', '100000', '200000', '99999', '400'])
            'bytes $from-${from + 9}/$size',
        for (final size in ['*', '0', '400', '$_ours', '200000'])
          'bytes */$size',
      ];
      var given = 0;
      for (final status in [200, 206, 302, 403, 404, 416, 429, 500]) {
        for (final (index, first) in heads.indexed) {
          for (final place in places) {
            for (final length in [null, '0', '400', '$_ours', '200000']) {
              for (final standing in const [
                Standing.nothing(),
                Standing.part(),
                Standing.part(size: _ours),
                Standing.part(size: _ours, justChosen: true),
                Standing.part(justChosen: true),
              ]) {
                for (final askedFrom in [
                  null,
                  0,
                  if (standing.isPart) _asked,
                ]) {
                  final verdict = verdictOn(
                    _answer(
                      status,
                      first: first,
                      headers: {
                        'content-range': ?place,
                        'content-length': ?length,
                      },
                    ),
                    standing,
                    askedFrom: askedFrom,
                  );
                  final reason =
                      '$status, head $index, $place, $length, '
                      '${standing.isPart} ${standing.size} '
                      '${standing.justChosen}, asked $askedFrom: '
                      '${inWords(verdict)}';
                  switch (verdict) {
                    case AnotherFilm(:final from, :final size):
                      given++;
                      // Two sizes that differ, and a film from its first byte
                      // on in the hand.
                      expect(standing.size, isNotNull, reason: reason);
                      expect(size, isNot(standing.size), reason: reason);
                      expect(size, isNotNull, reason: reason);
                      expect(from, 0, reason: reason);
                      expect(index, lessThan(3), reason: reason);
                    case ToCompare(:final from):
                      expect(standing.isPart, isTrue, reason: reason);
                      expect(from <= (askedFrom ?? 0), isTrue, reason: reason);
                    case TheFilm(:final from):
                      expect(standing.isPart, isFalse, reason: reason);
                      expect(from, 0, reason: reason);
                    case AskAgain(:final from):
                      // So it ends after three requests at most.
                      expect(askedFrom, isNotNull, reason: reason);
                      expect(
                        from == null || askedFrom! > 0,
                        isTrue,
                        reason: reason,
                      );
                    case Refused() ||
                        BotCheck() ||
                        PlaylistInstead() ||
                        TryAgain():
                      break;
                  }
                  if (verdict is FilmFollows) {
                    expect(status, anyOf(200, 206), reason: reason);
                  }
                }
              }
            }
          }
        }
      }
      expect(given, isPositive);
    },
  );
}
