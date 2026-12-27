// Plan 5D, 5D-2: which picture and which sound of a list are saved.
import 'package:sky_downloads/src/hls/hls_choice.dart';
import 'package:sky_downloads/src/hls/hls_list.dart';
import 'package:sky_downloads/src/hls/language_code.dart';
import 'package:test/test.dart';

final _at = Uri.parse('https://cdn.example/a.m3u8');

HlsPicture _size(int? width, int? height, {int bits = 1, String? codecs}) =>
    HlsPicture(
      _at,
      width: width,
      height: height,
      bandwidth: bits,
      codecs: codecs,
      sound: 'snd',
    );

HlsTrack _sound(
  String? language, {
  bool isFirst = false,
  bool isIn = false,
  bool isDescribed = false,
  String? name,
}) => HlsTrack(
  HlsTrackKind.sound,
  group: 'snd',
  name: name ?? '$language',
  isDescribed: isDescribed,
  language: language,
  isDefault: isFirst,
  address: isIn ? null : _at,
);

void main() {
  group('the picture', () {
    final uhd = _size(3840, 2160, bits: 9);
    final wide = _size(1920, 800, bits: 6);
    final hd = _size(1280, 720, bits: 3);
    final hdLess = _size(1280, 720, bits: 2);
    final sd = _size(640, 360);

    test('is the one the link names, else the best that is allowed, else the '
        'smallest', () {
      final film = HlsMaster(
        pictures: [sd, hdLess, wide, uhd, hd],
        tracks: const [],
      );
      for (final (named, atMost, wanted) in [
        (null, null, uhd),
        (null, 2160, uhd),
        // As wide as in a cinema, and 1080 all the same.
        (null, 1080, wide),
        (null, 1000, hd),
        (null, 720, hd),
        (null, 240, sd),
        (1080, 480, wide),
        (720, null, hd),
        (480, 720, hd),
        (4320, 1080, wide),
        // Nobody has said how high, and the link promises no more than that.
        (480, null, sd),
        (4320, null, uhd),
        (240, null, sd),
      ]) {
        expect(
          choosePicture(film, named: named, atMost: atMost),
          same(wanted),
          reason: '$named, at most $atMost',
        );
      }
    });

    test('is one that there is room for, if there is one; a named height is '
        'taken all the same', () {
      final film = HlsMaster(
        pictures: [sd, hdLess, wide, uhd, hd],
        tracks: const [],
      );
      HlsPicture within(int bits, {int? named, int? atMost}) => choosePicture(
        film,
        named: named,
        atMost: atMost,
        hasRoom: (it) => it.bandwidth! <= bits,
      );
      expect(within(9), same(uhd));
      expect(within(8), same(wide));
      expect(within(8, atMost: 720), same(hd));
      expect(within(2), same(hdLess));
      expect(within(0), same(sd), reason: 'the smallest there is');
      expect(within(0, named: 2160), same(uhd));
      expect(within(2, named: 1440), same(hdLess), reason: 'there is no 1440');
    });

    test('may be a few lines more than its name says', () {
      final film = HlsMaster(
        pictures: [_size(1920, 1088), _size(1280, 720)],
        tracks: const [],
      );
      expect(choosePicture(film, atMost: 1080).height, 1088);
      expect(choosePicture(film, named: 1080).height, 1088);
      // As wide as a cinema's 4K and 2K, which are more than 16:9.
      final cinema = HlsMaster(
        pictures: [_size(4096, 1716), _size(2048, 858), _size(1280, 720)],
        tracks: const [],
      );
      for (final (lines, width) in [(2160, 4096), (1080, 2048)]) {
        expect(choosePicture(cinema, atMost: lines).width, width);
        expect(choosePicture(cinema, named: lines).width, width);
      }
    });

    test('of a film for a phone goes by its short side', () {
      final film = HlsMaster(
        pictures: [_size(720, 1280), _size(1080, 1920)],
        tracks: const [],
      );
      expect(choosePicture(film, atMost: 720).height, 1280);
    });

    test('that does not say its format is shown as high as the best '
        'one', () {
      final film = HlsMaster(pictures: [uhd, wide, hd], tracks: const []);
      const upTo1080 = {'avc1': 1080, 'hvc1': 1080, 'hvc1.2': 0, 'av01': 0};
      expect(choosePicture(film, showsAtMost: upTo1080), same(wide));
      expect(
        choosePicture(film, showsAtMost: upTo1080, named: 2160),
        same(wide),
        reason: 'it would not play',
      );
      expect(
        choosePicture(film, showsAtMost: {...upTo1080, 'hvc1': 2160}),
        same(uhd),
      );
      // Where H.264 isn't named nothing is known of the device's best.
      expect(choosePicture(film, showsAtMost: const {'av01': 0}), same(uhd));
    });

    test('without a size is chosen by its bits a second', () {
      final film = HlsMaster(
        pictures: [_size(null, null, bits: 5), _size(null, null, bits: 7)],
        tracks: const [],
      );
      expect(choosePicture(film, atMost: 480).bandwidth, 7);
      // One that says its size is better known.
      final mixed = HlsMaster(
        pictures: [...film.pictures, sd],
        tracks: const [],
      );
      expect(choosePicture(mixed), same(sd));
    });

    test('is one that can be seen, and that this device can show, if there is '
        'one', () {
      final sound = _size(null, null, bits: 99, codecs: 'mp4a.40.2');
      final new4k = _size(3840, 2160, codecs: 'av01.0.12M.10,mp4a.40.2');
      final film = HlsMaster(pictures: [sound, new4k, hd], tracks: const []);
      const device = {'av01': 0};
      expect(choosePicture(film), same(new4k));
      expect(choosePicture(film, showsAtMost: device), same(hd));
      expect(choosePicture(film, showsAtMost: device, named: 2160), same(hd));
      expect(
        choosePicture(
          HlsMaster(pictures: [sound, new4k], tracks: const []),
          showsAtMost: device,
        ),
        same(new4k),
      );
      // Where it shows none in time, the smallest has the best chance.
      final newSmall = _size(640, 360, codecs: 'av01.0.01M.08,mp4a.40.2');
      final onlyNew = HlsMaster(
        pictures: [sound, new4k, newSmall],
        tracks: const [],
      );
      for (final named in [null, 2160]) {
        expect(
          choosePicture(onlyNew, showsAtMost: device, named: named),
          same(newSmall),
        );
      }
      expect(
        choosePicture(HlsMaster(pictures: [sound], tracks: const [])),
        same(sound),
      );
    });

    test('of a format that this device shows up to a height is no higher', () {
      HlsPicture hevc(int width, int height, [String profile = '1.6']) => _size(
        width,
        height,
        bits: 9,
        codecs: 'mp4a.40.2, HVC1.$profile.L120',
      );
      final old = _size(1280, 720, codecs: 'avc1.64001f');
      HlsPicture of(List<HlsPicture> pictures, Map<String, int> device) =>
          choosePicture(
            HlsMaster(pictures: pictures, tracks: const []),
            showsAtMost: device,
          );
      final (uhd, full) = (hevc(3840, 2160), hevc(1920, 1088));
      expect(of([old, uhd, full], const {'hvc1': 1080}), same(full));
      expect(of([old, uhd, full], const {'hvc1': 720}), same(old));
      expect(of([old, uhd, full], const {}), same(uhd));
      // The longer beginning says it more exactly.
      final tenBits = hevc(1920, 1080, '2.4');
      const device = {'hvc1': 1080, 'hvc1.2': 0};
      expect(of([old, tenBits], device), same(old));
      expect(of([old, full], device), same(full));
      // One of an unknown height is only left out when no height is shown.
      final unsaid = _size(null, null, bits: 9, codecs: 'hvc1.1.6.L120');
      expect(of([unsaid], device), same(unsaid));
    });
  });

  group('the sound', () {
    List<String?> of(
      List<HlsTrack> tracks, [
      List<String> languages = const [],
    ]) => [
      for (final track in chooseSounds(
        HlsMaster(pictures: [_size(1, 1)], tracks: tracks),
        _size(1, 1),
        languages: languages,
      ))
        track.language,
    ];

    test("is the person's, and the film's own first one", () {
      final tracks = [
        _sound('en'),
        _sound('ja', isFirst: true),
        _sound('hin'),
        _sound('pt-BR'),
      ];
      expect(of(tracks), ['ja']);
      expect(of(tracks, ['hi', 'en']), ['hin', 'ja']);
      expect(of(tracks, ['kn', 'en-GB']), ['en', 'ja']);
      expect(of(tracks, ['por']), ['pt-BR', 'ja']);
      expect(of(tracks, ['ja']), ['ja']);
      expect(of(tracks, ['kn']), ['ja']);
      expect(of([_sound(null), _sound('en')]), [null]);
    });

    test('is known by its name where the list has no code for it', () {
      final named = [
        _sound(null, name: 'Hindi', isFirst: true),
        _sound('English', name: 'Track 2'),
        _sound('und', name: '[Tamil] AAC 5.1'),
        _sound(null, name: 'తెలుగు'),
      ];
      List<String> of(List<String> languages) => [
        for (final it in chooseSounds(
          HlsMaster(pictures: [_size(1, 1)], tracks: named),
          _size(1, 1),
          languages: languages,
        ))
          it.name,
      ];
      expect(of(['en']), ['Track 2', 'Hindi']);
      expect(of(['ta']), ['[Tamil] AAC 5.1', 'Hindi']);
      expect(of(['te']), ['తెలుగు', 'Hindi']);
      expect(of(['hi']), ['Hindi']);
      expect(of(['kn']), ['Hindi']);
    });

    test('in which somebody tells what is seen is only taken when there is no '
        'other', () {
      List<String> of(List<HlsTrack> tracks, List<String> languages) => [
        for (final it in chooseSounds(
          HlsMaster(pictures: [_size(1, 1)], tracks: tracks),
          _size(1, 1),
          languages: languages,
        ))
          it.name,
      ];
      final told = _sound('en', name: 'Told', isDescribed: true, isFirst: true);
      final english = _sound('en', name: 'English');
      final hindi = _sound('hi', name: 'Hindi');
      expect(of([told, english, hindi], ['en']), ['English']);
      expect(of([told, english, hindi], ['hi']), ['Hindi', 'English']);
      expect(of([told, hindi], ['en']), ['Told', 'Hindi']);
      expect(of([told], const []), ['Told']);
    });

    test('inside the picture is not fetched beside it', () {
      final tracks = [_sound('en', isFirst: true, isIn: true), _sound('hi')];
      expect(of(tracks), isEmpty);
      expect(of(tracks, ['en']), isEmpty);
      expect(of(tracks, ['hi']), ['hi']);
      expect(of(const []), isEmpty);
    });

    test('of another group belongs to another picture', () {
      const other = HlsTrack(HlsTrackKind.sound, group: 'low', name: 'x');
      const words = HlsTrack(HlsTrackKind.subtitles, group: 'snd', name: 'x');
      expect(of([other, words]), isEmpty);
    });
  });

  test('sound that belongs to no picture is taken all the same', () {
    HlsMaster read(String media, String picture) => readHls(
      '#EXTM3U\n$media\n'
      '#EXT-X-STREAM-INF:BANDWIDTH=1$picture\npicture.m3u8',
      _at,
    ) as HlsMaster;
    List<String?> names(HlsMaster film) => [
      for (final it in chooseSounds(
        film,
        film.pictures.single,
        languages: const ['hi'],
      ))
        it.name,
    ];
    String track(String name, String language, String more) =>
        '#EXT-X-MEDIA:TYPE=AUDIO,NAME="$name",LANGUAGE="$language"$more';
    final apart = [
      track('One', 'en', ',GROUP-ID="low",DEFAULT=YES,URI="1.m3u8"'),
      track('Two', 'hi', ',GROUP-ID="high",URI="2.m3u8"'),
    ].join('\n');
    // The person's language first, and what the film begins with.
    expect(names(read(apart, '')), ['Two', 'One']);
    expect(names(read(apart, ',AUDIO="other"')), ['Two', 'One']);
    expect(names(read(apart, ',AUDIO="low"')), ['One']);
    final free = track('Three', 'ta', ',URI="3.m3u8"');
    expect(names(read(free, '')), ['Three']);
    expect(names(read(free, ',AUDIO="low"')), ['Three']);
    expect(names(read('$apart\n$free', ',AUDIO="low"')), ['One']);
    // Inside the picture, wherever it is named.
    expect(names(read(track('In', 'en', ',GROUP-ID="a"'), '')), isEmpty);
  });

  test('sound at an address that nobody can ask is lost, unless there is some '
      'inside the picture', () {
    bool isLost(List<String> media, String picture) {
      final film = readHls(
        [
          '#EXTM3U',
          for (final it in media) '#EXT-X-MEDIA:TYPE=AUDIO,NAME="x"$it',
          '#EXT-X-STREAM-INF:BANDWIDTH=1$picture',
          'picture.m3u8',
        ].join('\n'),
        _at,
      ) as HlsMaster;
      final picked = film.pictures.single;
      expect(chooseSounds(film, picked), isEmpty);
      return isSoundLost(film, picked);
    }

    const bad = ',GROUP-ID="a",URI="ftp://a/1.m3u8"';
    expect(isLost([bad], ',AUDIO="a"'), isTrue);
    expect(isLost([bad], ''), isTrue);
    expect(isLost([bad, ',GROUP-ID="a"'], ',AUDIO="a"'), isFalse);
    expect(isLost([bad, ',GROUP-ID="b"'], ',AUDIO="a"'), isTrue);
    expect(isLost([',GROUP-ID="a"'], ',AUDIO="a"'), isFalse);
    expect(isLost(const [], ',AUDIO="a"'), isFalse);
  });

  test("a track's language is what the list says, else what its name says", () {
    for (final (language, name, wanted) in [
      ('hi', 'English', 'hin'),
      ('Hindi', 'English', 'hin'),
      (null, 'Hindi 5.1', 'hin'),
      ('und', 'हिन्दी', 'hin'),
      ('', 'ಕನ್ನಡ (AAC)', 'kan'),
      (null, 'en', 'eng'),
      (null, 'Audio 1', null),
      (null, 'Director', null),
      (null, '', null),
    ]) {
      expect(languageOfTrack(language, name), wanted, reason: name);
    }
  });

  test('a file names a language by three letters', () {
    for (final (written, wanted) in [
      ('en', 'eng'),
      ('EN-us', 'eng'),
      ('hi', 'hin'),
      ('kan', 'kan'),
      ('ger', 'deu'),
      ('zh_Hant', 'zho'),
      ('iw', 'heb'),
      ('qaa', 'qaa'),
      ('und', null),
      ('xx', null),
      ('English', null),
      ('', null),
      (null, null),
    ]) {
      expect(languageForFile(written), wanted, reason: written);
    }
  });
}
