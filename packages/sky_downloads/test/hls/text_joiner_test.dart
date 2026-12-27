// A stream's subtitles as one file, with the film's times (plan 5D, R5).
import 'package:sky_downloads/src/hls/text_joiner.dart';
import 'package:test/test.dart';

/// Ten seconds a part, in stretches that begin with [starts].
List<TextPart> _parts(
  List<String> texts, {
  List<int> starts = const [0],
  List<int?> clocks = const [0],
}) => [
  for (final (k, text) in texts.indexed)
    TextPart(
      text,
      at: Duration(seconds: 10 * k),
      time: const Duration(seconds: 10),
      stretch: _last(starts, k),
      stretchAt: Duration(seconds: 10 * starts[_last(starts, k)]),
      clock: clocks[_last(starts, k)],
    ),
];

int _last(List<int> starts, int k) => starts.lastIndexWhere((it) => it <= k);

String _part(String times, String text, {String map = ''}) =>
    'WEBVTT\n${map.isEmpty ? '' : 'X-TIMESTAMP-MAP=$map\n'}\n$times\n$text\n';

/// The lines of the file: when they are seen, and what they say.
List<String> _lines(String? file) => [
  for (final block in (file ?? '').split('\n\n').skip(1))
    block.trim().replaceAll('\n', ' | '),
];

void main() {
  test('each part says where its own times begin on the clock of the picture, '
      'which can begin anywhere', () {
    final file = joinTexts(
      _parts(
        [
          _part(
            '00:00:01.000 --> 00:00:02.500',
            'one',
            map: 'MPEGTS:900000,LOCAL:00:00:00.000',
          ),
          _part(
            '00:00:01.000 --> 00:00:02.000',
            'two',
            map: 'LOCAL:00:00:00.000,MPEGTS:1800000',
          ),
          _part(
            '01:00:01.000 --> 01:00:02.000',
            'three',
            map: 'MPEGTS:2700000,LOCAL:01:00:00.000',
          ),
        ],
        clocks: [900000],
      ),
    );
    expect(file, startsWith('WEBVTT\n\n'));
    expect(_lines(file), [
      '00:00:01.000 --> 00:00:02.500 | one',
      '00:00:11.000 --> 00:00:12.000 | two',
      '00:00:21.000 --> 00:00:22.000 | three',
    ]);
  });

  test('after a break the clock begins anew', () {
    final file = joinTexts(
      _parts(
        [
          _part('00:01.000 --> 00:02.000', 'one', map: 'MPEGTS:900000'),
          _part('00:01.000 --> 00:02.000', 'two', map: 'MPEGTS:90000000'),
          _part('00:01.000 --> 00:02.000', 'three', map: 'MPEGTS:90900000'),
        ],
        starts: [0, 1],
        clocks: [900000, 90000000],
      ),
    );
    expect(_lines(file), [
      '00:00:01.000 --> 00:00:02.000 | one',
      '00:00:11.000 --> 00:00:12.000 | two',
      '00:00:21.000 --> 00:00:22.000 | three',
    ]);
  });

  test('the clock goes round after 26.5 hours', () {
    const end = 1 << 33;
    final file = joinTexts(
      _parts(
        [
          _part(
            '00:01.000 --> 00:02.000',
            'one',
            map: 'MPEGTS:${end - 450000}',
          ),
          _part('00:01.000 --> 00:02.000', 'two', map: 'MPEGTS:450000'),
        ],
        clocks: [end - 450000],
      ),
    );
    expect(_lines(file), [
      '00:00:01.000 --> 00:00:02.000 | one',
      '00:00:11.000 --> 00:00:12.000 | two',
    ]);
  });

  test('without a word on the clock the times are its own', () {
    final file = joinTexts(
      _parts(
        [
          _part('00:02.400 --> 00:03.000', 'one'),
          _part('00:12.400 --> 00:13.000', 'two'),
        ],
        clocks: [126000],
      ),
    );
    expect(_lines(file), [
      '00:00:01.000 --> 00:00:01.600 | one',
      '00:00:11.000 --> 00:00:11.600 | two',
    ]);
  });

  test('times that count from the beginning of the film, or of their part, are '
      'known by where they lead', () {
    List<String> of(List<String> times) => _lines(
      joinTexts(
        _parts(
          [for (final (k, it) in times.indexed) _part(it, '$k')],
          // Three hours: a clock that was never set.
          clocks: [3 * 3600 * 90000],
        ),
      ),
    );
    expect(
      of([
        '00:01.000 --> 00:02.000',
        '00:11.000 --> 00:12.000',
        '00:51.000 --> 00:52.000',
      ]),
      [
        '00:00:01.000 --> 00:00:02.000 | 0',
        '00:00:11.000 --> 00:00:12.000 | 1',
        '00:00:51.000 --> 00:00:52.000 | 2',
      ],
    );
    expect(
      of([for (var k = 0; k < 9; k++) '00:01.000 --> 00:02.000']).last,
      '00:01:21.000 --> 00:01:22.000 | 8',
    );
  });

  test('where nobody could read the clock, the first part begins with it', () {
    final file = joinTexts(
      _parts(
        [
          _part('00:01.000 --> 00:02.000', 'one', map: 'MPEGTS:900000'),
          _part('00:01.000 --> 00:02.000', 'two', map: 'MPEGTS:1800000'),
        ],
        clocks: [null],
      ),
    );
    expect(_lines(file).last, '00:00:11.000 --> 00:00:12.000 | two');
  });

  test('where nobody could read the clock and nobody speaks at first, the '
      'first part that says something of a clock lies in its place', () {
    final file = joinTexts(
      _parts(
        [
          '',
          _part('00:01.000 --> 00:02.000', 'two', map: 'MPEGTS:1800000'),
          _part('00:01.000 --> 00:02.000', 'three', map: 'MPEGTS:2700000'),
        ],
        clocks: [null],
      ),
    );
    expect(_lines(file), [
      '00:00:11.000 --> 00:00:12.000 | two',
      '00:00:21.000 --> 00:00:22.000 | three',
    ]);
  });

  test('and where all parts name the same moment of it, their times count from '
      'the beginning of the film', () {
    final file = joinTexts(
      _parts(
        [
          '',
          _part('00:11.000 --> 00:12.000', 'two', map: 'MPEGTS:900000'),
          _part('00:21.000 --> 00:22.000', 'three', map: 'MPEGTS:900000'),
        ],
        clocks: [null],
      ),
    );
    expect(_lines(file), [
      '00:00:11.000 --> 00:00:12.000 | two',
      '00:00:21.000 --> 00:00:22.000 | three',
    ]);
  });

  test('a line inside a remark is none', () {
    final file = joinTexts(
      _parts([
        'WEBVTT\n\nNOTE an old one\n00:01.000 --> 00:02.000\ngone\n\n'
            '00:03.000 --> 00:04.000\nseen\n\n'
            'NOTES\n00:05.000 --> 00:06.000\nseen too\n',
      ]),
    );
    expect(_lines(file), [
      '00:00:03.000 --> 00:00:04.000 | seen',
      '00:00:05.000 --> 00:00:06.000 | seen too',
    ]);
  });

  test('a line that goes over the end of a part is there once', () {
    final file = joinTexts(
      _parts([
        _part('00:08.000 --> 00:12.000 line:80%', 'whole again'),
        '${_part('00:08.000 --> 00:12.000 line:80%', 'whole again')}\n'
            '00:19.000 --> 00:20.000\ncut\n',
        '${_part('00:20.000 --> 00:21.500', 'cut')}\n'
            '00:25.000 --> 00:26.000\ncut\n',
      ]),
    );
    expect(_lines(file), [
      '00:00:08.000 --> 00:00:12.000 line:80% | whole again',
      '00:00:19.000 --> 00:00:21.500 | cut',
      '00:00:25.000 --> 00:00:26.000 | cut',
    ]);
  });

  test('all lines of a text, its styles and its marks stay; names, remarks and '
      'the times of single words go', () {
    final file = joinTexts(
      _parts([
        '\ufeffWEBVTT - a title\r\n\r\nSTYLE\r\n::cue { color: red }\r\n\r\n'
            'NOTE\r\nnobody reads this\r\n\r\n12\r\n'
            '00:01.000 --> 00:02.000 align:start position:10%\r\n'
            '<i>one</i> &amp;\r\n- <00:00:01.500>two\r\n',
        'WEBVTT\n\nSTYLE\n::cue { color: red }\n\n'
            '00:00:11,000 --> 00:00:12,000\nthree\n',
      ]),
    );
    expect(file, '''
WEBVTT

STYLE
::cue { color: red }

00:00:01.000 --> 00:00:02.000 align:start position:10%
<i>one</i> &amp;
- two

00:00:11.000 --> 00:00:12.000
three
''');
  });

  test('a part in which nobody speaks, and one that is empty, are no fault; '
      'a film in which nobody speaks has no file', () {
    final file = joinTexts(
      _parts(['WEBVTT\n', '', _part('00:21.000 --> 00:22.000', 'at last')]),
    );
    expect(_lines(file), ['00:00:21.000 --> 00:00:22.000 | at last']);
    expect(joinTexts(_parts(['WEBVTT\n', '', '\n\n'])), isNull);
  });

  test('what is no WebVTT is a fault', () {
    expect(
      () => joinTexts(_parts(['<html>--></html>'])),
      throwsFormatException,
    );
  });

  test('a line before the film begins is cut, and one that ends there is left '
      'out', () {
    final file = joinTexts(
      _parts(
        [
          '${_part('00:07.000 --> 00:09.000', 'gone', map: 'MPEGTS:0')}\n'
              '00:09.000 --> 00:11.000\nthe rest\n',
        ],
        clocks: [900000],
      ),
    );
    expect(_lines(file), ['00:00:00.000 --> 00:00:01.000 | the rest']);
  });

  test('30,000 parts take no time worth naming', () {
    final watch = Stopwatch()..start();
    joinTexts(
      _parts([
        for (var k = 0; k < 30000; k++)
          _part('00:01.000 --> 00:02.000', '$k', map: 'MPEGTS:${k * 900000}'),
      ]),
    );
    expect(watch.elapsed, lessThan(const Duration(seconds: 10)));
  });
}
