import 'dart:typed_data';

import '../hls/hls_list.dart';
import '../hls/joiner.dart';
import '../hls/mp4_joiner.dart';
import '../hls/ts_joiner.dart';
import 'film_server.dart';
import 'seed_film.dart';
import 'small_media.dart';

/// What a [SmallStream]'s parts are locked with: the key, 16 bytes, and what
/// closes a part with it and with a start value.
typedef SmallLock = ({
  Uint8List key,
  Uint8List Function(Uint8List part, Uint8List start) close,
});

/// A stream as a site has it: its lists and its parts, small and all different.
///
/// It lies at a folder of the test's server: `main.m3u8` names the picture's
/// list and that of a sound that comes apart, `picture.m3u8` the parts.
final class SmallStream {
  SmallStream({
    this.count = 6,
    this.isMp4 = false,
    this.hasSoundApart = false,
    this.lock,
    this.inOneFile = false,
    this.breaksAt = const {},
    this.film = 0,
    this.clock = 0,
    this.texts = const [],
  });

  /// How many parts it has. Each is ten pictures long, 0.4 s.
  final int count;
  final bool isMp4;
  final bool hasSoundApart;

  final SmallLock? lock;

  /// Whether all parts are stretches of one file.
  final bool inOneFile;

  /// The parts before which the clock begins anew.
  final Set<int> breaksAt;

  /// Which film it is. Another one has other bytes.
  final int film;

  /// How many seconds its clock begins with. After each break it begins with so
  /// many more.
  final int clock;

  /// The languages of its subtitles. Each part has one line in each of them,
  /// from 0.1 s to 0.3 s after its beginning: `en 0`, `en 1`.
  final List<String> texts;

  static const int _frames = 10;

  int _clockOf(int part) {
    final before = breaksAt.where((it) => it <= part);
    final from = before.fold(0, (a, b) => b);
    return clock * 25 * (before.length + 1) + (part - from) * _frames;
  }

  /// The subtitles beside the part [k].
  String text(String language, int k) =>
      'WEBVTT\n'
      'X-TIMESTAMP-MAP=MPEGTS:${_clockOf(k) * 3600},LOCAL:00:00:00.000\n\n'
      '00:00:00.100 --> 00:00:00.300\n$language $k\n';

  /// The list of the subtitles in [language].
  String textList(String language) => [
    '#EXTM3U',
    '#EXT-X-TARGETDURATION:1',
    for (var k = 0; k < count; k++) ...[
      if (breaksAt.contains(k)) '#EXT-X-DISCONTINUITY',
      '#EXTINF:0.4,',
      't$k-$language.vtt',
    ],
    '#EXT-X-ENDLIST',
  ].join('\n');

  List<Moment> _moments(int part, int first, int step) => [
    for (var k = 0; k < _frames; k++)
      moment(
        film * 1000 + first + part * _frames + k,
        (_clockOf(part) + k) * step,
        isKey: k == 0,
      ),
  ];

  static const _picture = SmallMp4Track(1, 'vide');
  static const _tone = SmallMp4Track(2, 'soun', format: 'mp4a');
  static const _toneApart = SmallMp4Track(1, 'soun', format: 'mp4a');

  /// The header of the picture's parts, in an mp4.
  late final Uint8List head = smallMp4Head([
    _picture,
    if (!hasSoundApart) _tone,
  ]);
  late final Uint8List soundHead = smallMp4Head(const [_toneApart]);

  /// The part [k] of the picture, open.
  Uint8List picture(int k) => isMp4
      ? smallFragment({
          1: _moments(k, 0, 40),
          if (!hasSoundApart) 2: _moments(k, 100000, 40),
        })
      : smallTs([
          SmallTrack(0x100, _moments(k, 0, 3600)),
          if (!hasSoundApart)
            SmallTrack(0x101, _moments(k, 100000, 3600), type: 0x0F),
        ]);

  /// The part [k] of the sound that comes apart, open.
  Uint8List sound(int k) => isMp4
      ? smallFragment({1: _moments(k, 100000, 40)})
      : smallTs([SmallTrack(0x200, _moments(k, 100000, 3600), type: 0x0F)]);

  /// The part [k] as the site sends it.
  Uint8List sent(int k) => _locked(picture(k), k);

  Uint8List _locked(Uint8List bytes, int k) {
    final lock = this.lock;
    return lock == null ? bytes : lock.close(bytes, Uint8List(16)..[15] = k);
  }

  String get ending => isMp4 ? 'mp4' : 'ts';

  /// The list of the picture, and with [isSound] that of the sound.
  String list({bool isSound = false, int? parts, String before = ''}) {
    var at = 0;
    final name = isSound ? 'a' : 'p';
    return [
      '#EXTM3U',
      '#EXT-X-TARGETDURATION:1',
      if (lock != null) '#EXT-X-KEY:METHOD=AES-128,URI="${before}key"',
      if (isMp4) '#EXT-X-MAP:URI="$before${name}head.mp4"',
      for (var k = 0; k < (parts ?? count); k++) ...[
        if (breaksAt.contains(k)) '#EXT-X-DISCONTINUITY',
        '#EXTINF:0.4,',
        if (inOneFile && !isSound) ...[
          '#EXT-X-BYTERANGE:${sent(k).length}@'
              '${(at += sent(k).length) - sent(k).length}',
          '${before}all.$ending',
        ] else
          '$before$name$k.$ending',
      ],
      '#EXT-X-ENDLIST',
    ].join('\n');
  }

  /// The list of lists.
  String get main => [
    '#EXTM3U',
    if (hasSoundApart)
      '#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="a",NAME="One",LANGUAGE="en",'
          'DEFAULT=YES,URI="sound.m3u8"',
    for (final language in texts)
      '#EXT-X-MEDIA:TYPE=SUBTITLES,GROUP-ID="t",NAME="In $language",'
          'LANGUAGE="$language",URI="text-$language.m3u8"',
    '#EXT-X-STREAM-INF:BANDWIDTH=400000,RESOLUTION=1280x720'
        '${hasSoundApart ? ',AUDIO="a"' : ''}'
        '${texts.isEmpty ? '' : ',SUBTITLES="t"'}',
    'picture.m3u8',
  ].join('\n');

  /// Puts it on the [server], below [at].
  void serve(FilmServer server, {String at = '/s', bool ranges = true}) {
    SendText text(String list) =>
        SendText(list, type: 'application/vnd.apple.mpegurl');
    ServerStep bytes(Uint8List bytes) => sendBytes(bytes, ranges: ranges);
    server
      ..at('$at/main.m3u8', [text(main)])
      ..at('$at/picture.m3u8', [text(list())])
      ..at('$at/sound.m3u8', [text(list(isSound: true))])
      ..at('$at/phead.mp4', [bytes(_locked(head, 0))])
      ..at('$at/ahead.mp4', [bytes(_locked(soundHead, 0))])
      ..at('$at/all.$ending', [
        bytes(Uint8List.fromList([for (var k = 0; k < count; k++) ...sent(k)])),
      ]);
    if (lock case (:final key, close: _)) server.at('$at/key', [bytes(key)]);
    for (final language in texts) {
      server.at('$at/text-$language.m3u8', [text(textList(language))]);
      for (var k = 0; k < count; k++) {
        server.at('$at/t$k-$language.vtt', [
          SendText(this.text(language, k), type: 'text/vtt'),
        ]);
      }
    }
    for (var k = 0; k < count; k++) {
      server
        ..at('$at/p$k.$ending', [bytes(sent(k))])
        ..at('$at/a$k.$ending', [bytes(_locked(sound(k), k))]);
    }
  }

  /// The one file that it becomes: what the joiner makes of the parts when they
  /// come one after the other.
  late final Uint8List joined = _joinUntil(count).finish();

  /// How long that file is when only the picture's parts before [part] are in it.
  int lengthUntil(int part) => _joinUntil(part).length;

  WrittenFile _joinUntil(int until) {
    final picture = readHls(list(), Uri.parse('http://a/')) as HlsMedia;
    final sounds = [
      if (hasSoundApart)
        readHls(list(isSound: true), Uri.parse('http://a/')) as HlsMedia,
    ];
    final languages = [for (final _ in sounds) 'eng'];
    final file = WrittenFile(
      isMp4
          ? Mp4Joiner(
              head: head,
              soundHeads: [for (final _ in sounds) soundHead],
              languages: languages,
              parts: count,
            )
          : TsJoiner(languages: languages, length: picture.reach),
    );
    final stretches = stretchesOf(picture);
    for (final (:sound, :part) in joinOrder(picture, sounds)) {
      if (sound == null && part >= until) break;
      if (sound != null) {
        file.sound(
          sound,
          part,
          this.sound(part),
          stretch: stretches[part],
          head: isMp4 ? soundHead : null,
        );
      } else {
        file.picture(
          this.picture(part),
          stretch: stretches[part],
          head: isMp4 ? head : null,
        );
      }
    }
    return file;
  }
}

/// Sends these very bytes, with and without a range.
SendFilm sendBytes(
  Uint8List bytes, {
  When? when,
  bool ranges = true,
  int? cutAfter,
  bool saysSize = true,
  bool inChunks = false,
  Future<void> Function()? valve,
}) => SendFilm(
  SeedFilm(0, bytes.length, head: bytes),
  when: when,
  type: 'application/octet-stream',
  ranges: ranges,
  cutAfter: cutAfter,
  saysSize: saysSize,
  inChunks: inChunks,
  valve: valve,
);
