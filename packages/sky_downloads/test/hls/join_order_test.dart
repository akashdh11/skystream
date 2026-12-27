// Plan 5D, 5D-3: in which order a stream's parts are fetched and joined.
import 'package:sky_downloads/src/hls/hls_list.dart';
import 'package:sky_downloads/src/hls/joiner.dart';
import 'package:test/test.dart';

HlsMedia _list(List<int> seconds) => HlsMedia(
  parts: [
    for (final it in seconds)
      HlsPart(Uri.parse('http://a.test/1'), time: Duration(seconds: it)),
  ],
  isWhole: true,
);

/// `p0` is the picture's first part, `a1` the second one of the first sound.
List<String> _order(
  List<int> picture,
  List<List<int>> sounds, {
  int from = 0,
  List<int>? soundsFrom,
}) => [
  for (final (:sound, :part) in joinOrder(
    _list(picture),
    [for (final it in sounds) _list(it)],
    from: from,
    soundsFrom: soundsFrom,
  ))
    '${sound == null ? 'p' : 'ab'[sound]}$part',
];

void main() {
  test('sound comes right before the picture it is heard with', () {
    expect(_order([6, 6, 6], const []), ['p0', 'p1', 'p2']);
    expect(
      _order(
        [6, 6, 6],
        [
          [10, 8],
          [6, 6, 6],
        ],
      ),
      ['a0', 'b0', 'p0', 'a1', 'b1', 'p1', 'b2', 'p2'],
    );
  });

  test('all that is left of the sound comes before the last picture', () {
    expect(
      _order(
        [6, 6],
        [
          [5, 5, 5, 5],
        ],
      ),
      ['a0', 'a1', 'p0', 'a2', 'a3', 'p1'],
    );
  });

  test('after a kill it begins where the file ends', () {
    expect(
      _order(
        [6, 6, 6],
        [
          [10, 8],
        ],
        from: 1,
        soundsFrom: [0],
      ),
      ['a0', 'a1', 'p1', 'p2'],
    );
  });

  test('when the whole picture is there, the last sound may still be '
      'needed', () {
    expect(
      _order(
        [6, 6],
        [
          [5, 5, 5],
        ],
        from: 2,
        soundsFrom: [1],
      ),
      ['a1', 'a2'],
    );
  });

  test('what a list says is missing takes its time as well', () {
    HlsMedia list(List<(int, int)> parts) => HlsMedia(
      parts: [
        for (final (missing, seconds) in parts)
          HlsPart(
            Uri.parse('http://a.test/1'),
            time: Duration(seconds: seconds),
            gap: Duration(seconds: missing),
          ),
      ],
      isWhole: true,
    );
    final sound = list([(0, 6), (12, 6)]);
    expect([for (final it in startsOf(sound)) it.inSeconds], [0, 18]);
    expect(
      [
        for (final (:sound, :part) in joinOrder(
          list([(0, 6), (0, 6), (0, 6), (0, 6)]),
          [sound],
        ))
          '${sound == null ? 'p' : 'a'}$part',
      ],
      ['a0', 'p0', 'p1', 'p2', 'a1', 'p3'],
    );
  });

  group('breaks', () {
    HlsMedia broken(List<int> seconds, Set<int> at) => HlsMedia(
      parts: [
        for (final (k, it) in seconds.indexed)
          HlsPart(
            Uri.parse('http://a.test/1'),
            time: Duration(seconds: it),
            isAfterBreak: at.contains(k),
          ),
      ],
      isWhole: true,
    );

    test('are counted up to each part, and none before the first', () {
      expect(stretchesOf(broken([6, 6, 6, 6], {0, 1, 3})), [0, 1, 1, 2]);
    });

    test('a sound with as many counts by itself', () {
      final picture = broken([6, 6, 6], {1});
      final sound = broken([5, 1, 6, 6], {2});
      expect(stretchesOf(sound, picture: picture), [0, 0, 1, 1]);
    });

    test('a sound that names fewer or more belongs to the picture that plays '
        'in its middle', () {
      final picture = broken([6, 6, 6], {1, 2});
      expect(stretchesOf(_list([9, 5, 4]), picture: picture), [0, 1, 2]);
      expect(stretchesOf(broken([6, 6, 6], {1, 2}), picture: _list([18])), [
        0,
        0,
        0,
      ]);
      // A sound that goes on longer than the picture stays with its end.
      expect(stretchesOf(_list([6, 6, 6, 6]), picture: picture), [0, 1, 2, 2]);
    });
  });
}
