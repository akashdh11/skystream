// Subtitle files beside a film, and the subtitles that the engine draws itself:
// lines in a file's own style, and pictures.
//
// Serve the media from the repository's root, with `tool/qoe/mkaccept.sh`'s set
// among them:
//   python3 tool/qoe/server.py tool/qoe/media $QOE_PORT --bind 127.0.0.1
// and here, in example/:
//   flutter test integration_test/subtitles_test.dart -d macos --dart-define=QOE_PORT=$QOE_PORT
//
// Where a test prints "HOST picture NAME", a script may take a picture of the
// screen for somebody to look at. The film stands for two seconds then.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_darwin/sky_player_darwin.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'support/films.dart';
import 'support/harness.dart';
import 'support/shelf.dart';

const _diagnostics = SkyPlayerDarwinDiagnostics();
const _second = Duration(seconds: 1);
const _noText = TrackRef.off(TrackType.text);

typedef _Picture = ({
  double left,
  double top,
  double right,
  double bottom,
  double ink,
});

RemoteSource _film(
  Uri uri, {
  List<ExternalSubtitle> beside = const [],
  MediaType type = MediaType.progressive,
}) => RemoteSource(uri: uri, mediaType: type, subtitles: beside);

extension on Rig {
  CuesChanged? get _cues => heard.whereType<CuesChanged>().lastOrNull;

  String get line => [...?_cues?.cues.map((it) => it.text)].join('|');
  String get second =>
      [...?_cues?.secondaryCues.map((it) => it.text)].join('|');

  List<TrackInfo> get texts => [
    for (final track in engine.tracks)
      if (track.ref.type == TrackType.text) track,
  ];

  String? get chosen =>
      texts.where((it) => it.selected).map((it) => it.ref.id).firstOrNull;

  Future<void> choose(String id) =>
      engine.selectTrack(texts.firstWhere((it) => it.ref.id == id).ref);

  Future<void> reads(String text) =>
      until('"$text" shows', () => line.startsWith(text));

  /// The film stands at [at], and what is drawn there has come.
  Future<List<_Picture>> drawnAt(Duration at, {bool isEmpty = false}) async {
    await engine.pause();
    await seekAndLand(at);
    await waitUntil(
      'something ${isEmpty ? 'has gone' : 'is drawn'} at $at',
      () async => (await _diagnostics.drawnSubtitles()).isEmpty == isEmpty,
      seen: () => 'chosen $chosen, line "$line", ${engine.tracks}',
    );
    return _diagnostics.drawnSubtitles();
  }

  Future<void> picture(String name) async {
    // For a script beside this test.
    // ignore: avoid_print
    print('HOST picture $name');
    await Future<void>.delayed(_second * 2);
  }
}

/// One cue from 0:00 on, for a minute.
String _srt(String text) => '1\n00:00:00,000 --> 00:01:00,000\n$text\n\n';

void main() {
  startDeviceTests();

  final films = [
    ('a file', 'prog.mp4', MediaType.progressive),
    ('HLS', 'hls/master.m3u8', MediaType.hls),
  ];

  for (final (name, path, type) in films) {
    testWidgets('$name: files beside it are fetched when they are chosen', (
      tester,
    ) async {
      final origin = await Origin.start('beside');
      final shelf = await Shelf.open();
      final rig = Rig();
      await rig.show(tester);
      await rig.open(
        _film(
          origin.media(path),
          type: type,
          beside: [
            ExternalSubtitle(
              uri: shelf.put('one.srt', text: _srt('One <i>slanted</i>')),
              label: 'First',
              language: 'en',
            ),
            ExternalSubtitle(
              uri: shelf.put('two.srt', text: _srt('Two')),
              language: 'es',
            ),
            ExternalSubtitle(uri: shelf.put('gone.srt'), label: 'Nowhere'),
          ],
        ),
      );
      await rig.playsOn();
      final beside = rig.texts.where((it) => it.ref.id.startsWith('x:'));
      expect(beside.map((it) => it.ref.id), ['x:0', 'x:1', 'x:2']);
      expect(beside.map((it) => it.label), ['First', 'Spanish', 'Nowhere']);
      if (rig.chosen case final chosen? when !chosen.startsWith('x:')) {
        expect(shelf.asked, isEmpty);
      }
      await rig.choose('x:1');
      await rig.reads('Two');
      expect(rig.chosen, 'x:1');
      await rig.choose('x:0');
      await rig.reads('One');
      final spans = rig._cues!.cues.single.spans;
      expect(spans.map((it) => (it.text, it.italic)), [
        ('One ', false),
        ('slanted', true),
      ]);
      // One that can't be had: the film plays on, and no text shows that nobody
      // chose.
      await rig.choose('x:2');
      await rig.until('it is given up', () => rig.chosen != 'x:2');
      await rig.playsOn();
      await rig.choose('x:1');
      await rig.reads('Two');
      // To the film's own text and back: the engine lets go of the one before,
      // and never of the one that comes.
      final own = rig.texts.where((it) => !it.ref.id.startsWith('x:'));
      if (own.isNotEmpty) {
        await rig.choose(own.first.ref.id);
        await rig.until('its own text shows', () => rig.line.contains('cue'));
        await rig.choose('x:1');
        await rig.reads('Two');
      }
      await rig.engine.selectTrack(_noText);
      await rig.until('it goes', () => rig.line.isEmpty);
      expect(shelf.asked, {'one.srt': 1, 'two.srt': 1, 'gone.srt': 1});
      expect(rig.failures, isEmpty);
    }, timeout: const Timeout(Duration(minutes: 2)));
  }

  testWidgets('a line of a file comes and goes on time', (tester) async {
    final origin = await Origin.start('time');
    final rig = Rig();
    await rig.show(tester);
    await rig.open(_film(origin.media('prog.mp4')));
    await rig.playsOn();
    expect(
      await rig.engine.addSubtitle(
        ExternalSubtitle(uri: origin.media('subs_eng.srt')),
      ),
      isTrue,
    );
    // Three seconds in each four have a line.
    await rig.engine.pause();
    for (final (place, line) in [
      (_second * 9, 'ENG cue 3'),
      (_second * 11.5, ''),
      (_second * 21, 'ENG cue 6'),
    ]) {
      await rig.seekAndLand(place);
      await rig.until('it is "$line"', () => rig.line.startsWith(line));
      if (line.isEmpty) expect(rig.line, isEmpty);
    }
    // Later by three seconds: at 0:21 it is the line of 0:16 to 0:19.
    await rig.engine.setDelays(audio: Duration.zero, subtitles: _second * 3);
    await rig.reads('ENG cue 5');
    expect(rig.failures, isEmpty);
  });

  testWidgets('Russian in an old encoding, with its name and without', (
    tester,
  ) async {
    final origin = await Origin.start('charset');
    final rig = Rig();
    await rig.show(tester);
    await rig.open(_film(origin.media('prog.mp4')));
    await rig.playsOn();
    final uri = origin.media('accept/subs_cp1251.srt');
    final cyrillic = RegExp('[а-яА-Я]{3}');
    for (final charset in ['windows-1251', null]) {
      final file = ExternalSubtitle(uri: uri, charset: charset);
      expect(await rig.engine.addSubtitle(file), isTrue);
      await rig.seekAndLand(_second * 9);
      await rig.until('it is Russian', () => rig.line.contains(cyrillic));
    }
    final right = rig.line;
    await rig.engine.pause();
    // The viewer knows better, and is wrong.
    await rig.engine.setSubtitleEncoding('iso-8859-1');
    await rig.until(
      'it is unreadable',
      () => rig.line.isNotEmpty && !rig.line.contains(cyrillic),
    );
    await rig.engine.setSubtitleEncoding(null);
    await rig.until('it is right again', () => rig.line == right);
    final asked = (await origin.requests()).where(
      (it) => it.path.endsWith('subs_cp1251.srt'),
    );
    expect(asked, hasLength(lessThanOrEqualTo(2)));
    expect(rig.failures, isEmpty);
  });

  testWidgets('what is no subtitle file is refused, and the film plays on', (
    tester,
  ) async {
    final origin = await Origin.start('refused');
    final shelf = await Shelf.open();
    final rig = Rig();
    await rig.show(tester);
    await rig.open(_film(origin.media('prog.mp4')));
    await rig.playsOn();
    expect(
      await rig.engine.addSubtitle(
        ExternalSubtitle(uri: shelf.put('good.srt', text: _srt('Good'))),
      ),
      isTrue,
    );
    await rig.reads('Good');
    final before = rig.engine.tracks;
    final bad = {
      'gone.srt': shelf.put('gone.srt'),
      'page.srt': shelf.put('page.srt', text: '<html><p>Not found</p></html>'),
      'list.vtt': shelf.put('list.vtt', text: '#EXTM3U\n#EXTINF:4,\na.vtt\n'),
      'empty.srt': shelf.put('empty.srt', text: ''),
      'large.srt': shelf.put(
        'large.srt',
        text: _srt('Long') * ((20 << 20) ~/ 40),
      ),
      'head.ass': shelf.put('head.ass', text: '[Script Info]\n'),
    };
    for (final MapEntry(key: name, value: uri) in bad.entries) {
      final file = ExternalSubtitle(uri: uri);
      expect(await rig.engine.addSubtitle(file), isFalse, reason: name);
    }
    expect(rig.engine.tracks, before);
    expect(rig.line, 'Good');
    await rig.playsOn(seconds: 2);
    expect(rig.failures, isEmpty);
  });

  testWidgets('of two at once the last one shows, and both are there', (
    tester,
  ) async {
    final origin = await Origin.start('two');
    final shelf = await Shelf.open();
    final rig = Rig();
    await rig.show(tester);
    await rig.open(_film(origin.media('prog.mp4')));
    await rig.playsOn();
    final answers = await Future.wait([
      for (final name in ['One', 'Two'])
        rig.engine.addSubtitle(
          ExternalSubtitle(uri: shelf.put('$name.srt', text: _srt(name))),
        ),
    ]);
    expect(answers, [true, true]);
    await rig.reads('Two');
    expect(rig.chosen, 'x:1');
    // And the other one beside it.
    await rig.engine.selectSecondarySubtitle(rig.texts.first.ref);
    await rig.until('both show', () => rig.second == 'One');
    expect(rig.line, 'Two');
    await rig.engine.selectSecondarySubtitle(null);
    await rig.until('one shows', () => rig.second.isEmpty);
    expect(rig.failures, isEmpty);
  });

  testWidgets('a sound delay, which opens the film anew, keeps the file', (
    tester,
  ) async {
    final origin = await Origin.start('kept');
    final shelf = await Shelf.open();
    final rig = Rig();
    await rig.show(tester);
    await rig.open(_film(origin.media('prog.mkv')));
    await rig.playsOn();
    await rig.engine.addSubtitle(
      ExternalSubtitle(uri: shelf.put('kept.srt', text: _srt('Kept'))),
    );
    await rig.reads('Kept');
    final before = rig.heard.length;
    await rig.engine.setDelays(
      audio: const Duration(milliseconds: 400),
      subtitles: Duration.zero,
    );
    await rig.until(
      'it was opened anew',
      () => rig.since(before).contains(PlaybackState.ready),
    );
    await rig.playsOn();
    await rig.reads('Kept');
    expect(rig.chosen, startsWith('x:'));
    expect(shelf.asked, {'kept.srt': 1});
    expect(rig.failures, isEmpty);
  });

  testWidgets('kinds that few sources have', (tester) async {
    final origin = await Origin.start('kinds');
    final shelf = await Shelf.open();
    final rig = Rig();
    await rig.show(tester);
    await rig.open(_film(origin.media('prog.mp4')));
    await rig.playsOn();
    const text = 'Hello there';
    final kinds = {
      'web.vtt': (
        true,
        'WEBVTT\n\n00:00.000 --> 01:00.000\n<v Ann>$text</v>\n',
      ),
      // The engine's FFmpeg is built without these two.
      'micro.sub': (false, '{0}{1500}$text\n{1600}{1700}Later\n'),
      'sami.smi': (
        false,
        '<SAMI><BODY><SYNC Start=0><P Class=ENCC>$text</P></SYNC>'
            '<SYNC Start=60000><P Class=ENCC>&nbsp;</P></SYNC></BODY></SAMI>',
      ),
      'timed.ttml': (
        false,
        '<?xml version="1.0"?><tt xmlns="http://www.w3.org/ns/ttml"><body>'
            '<div><p begin="0s" end="60s">$text</p></div></body></tt>',
      ),
      'vob.idx': (false, '# VobSub index file, v7\nid: en, index: 0\n'),
    };
    for (final MapEntry(key: name, value: (works, file)) in kinds.entries) {
      final uri = shelf.put(name, text: file);
      final answer = await rig.engine.addSubtitle(ExternalSubtitle(uri: uri));
      expect(answer, works, reason: name);
      if (works) await rig.reads(text);
      await rig.engine.selectTrack(_noText);
      await rig.until('nothing shows', () => rig.line.isEmpty);
    }
    expect(rig.failures, isEmpty);
  });

  final styled = [
    ('in a file', 'accept/ass.mkv', MediaType.progressive, null),
    ('beside a file', 'prog.mp4', MediaType.progressive, 'accept/styled.ass'),
    ('beside HLS', 'hls/master.m3u8', MediaType.hls, 'accept/styled.ass'),
  ];

  for (final (name, path, type, beside) in styled) {
    testWidgets('styled lines $name are drawn in their own style', (
      tester,
    ) async {
      final origin = await Origin.start('styled');
      final rig = Rig();
      await rig.show(tester);
      await rig.open(_film(origin.media(path), type: type));
      await rig.playsOn();
      if (beside == null) {
        await rig.choose(rig.texts.first.ref.id);
      } else {
        final file = ExternalSubtitle(uri: origin.media(beside));
        expect(await rig.engine.addSubtitle(file), isTrue);
      }
      // The first line stands in the middle, 200 of 1080 from the top; the other
      // one at the top left.
      final first = await rig.drawnAt(_second * 4);
      expect((first.single.left + first.single.right) / 2, closeTo(0.5, 0.02));
      expect(first.single.bottom, lessThan(0.5));
      expect(first.single.ink, greaterThan(0.05));
      expect(rig.line, isEmpty);
      await rig.picture('styled-1-${name.replaceAll(' ', '-')}');
      await rig.drawnAt(_second * 9, isEmpty: true);
      final other = await rig.drawnAt(_second * 12);
      expect(other.single.left, lessThan(0.1));
      // It goes when it is due, also while the film plays.
      await rig.engine.play();
      await rig.until('its end is there', () => rig.place > _second * 16.3);
      expect(await _diagnostics.drawnSubtitles(), isEmpty);
      await rig.drawnAt(_second * 12);
      await rig.engine.selectTrack(_noText);
      await waitUntil(
        'nothing is drawn',
        () async => (await _diagnostics.drawnSubtitles()).isEmpty,
      );
      expect(rig.failures, isEmpty);
    }, timeout: const Timeout(Duration(minutes: 2)));
  }

  testWidgets('a sign of 10 KB, and a line that is longer than the film', (
    tester,
  ) async {
    final origin = await Origin.start('sign');
    final shelf = await Shelf.open();
    final rig = Rig();
    await rig.show(tester);
    // A typesetter draws a sign as one line of points.
    final points = [
      for (var i = 0; i < 1000; i++) 'l ${100 + i} ${i.isEven ? 100 : 400}',
    ].join(' ');
    final text =
        '''
[Script Info]
ScriptType: v4.00+
PlayResX: 1920
PlayResY: 1080

[V4+ Styles]
Format: Name, Fontname, Fontsize, PrimaryColour, SecondaryColour, OutlineColour, BackColour, Bold, Italic, Underline, StrikeOut, ScaleX, ScaleY, Spacing, Angle, BorderStyle, Outline, Shadow, Alignment, MarginL, MarginR, MarginV, Encoding
Style: Default,Arial,60,&H00FFFFFF,&H00FFFFFF,&H00000000,&H00000000,0,0,0,0,100,100,0,0,1,2,0,2,10,10,40,1

[Events]
Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text
Dialogue: 0,0:00:01.00,0:00:05.00,Default,,0,0,0,,{\\p1}m 100 100 $points
Dialogue: 0,0:09:30.00,0:11:00.00,Default,,0,0,0,,{\\fad(300,300)}Beyond the end
''';
    await rig.open(
      _film(
        origin.media('prog.mp4'),
        beside: [ExternalSubtitle(uri: shelf.put('sign.ass', text: text))],
      ),
    );
    await rig.playsOn();
    await rig.choose('x:0');
    expect((await rig.drawnAt(_second * 3)).first.ink, greaterThan(0));
    await rig.drawnAt(_second * 597);
    await rig.engine.play();
    await rig.until('it has ended', () => rig.now.state == PlaybackState.ended);
    expect(await _diagnostics.drawnSubtitles(), isEmpty);
    expect(rig.failures, isEmpty);
  });

  testWidgets('the app may write styled lines itself, and give them back', (
    tester,
  ) async {
    final origin = await Origin.start('look');
    final rig = Rig();
    await rig.show(tester);
    await rig.open(_film(origin.media('accept/ass.mkv')));
    await rig.playsOn();
    await rig.choose(rig.texts.first.ref.id);
    await rig.drawnAt(_second * 4);
    await rig.engine.setSubtitleStyle(
      const SubtitleStyle(assRendering: AssRendering.appStyle),
    );
    await rig.reads('Styled line one');
    expect(await _diagnostics.drawnSubtitles(), isEmpty);
    await rig.engine.setSubtitleStyle(const SubtitleStyle());
    await rig.until('the app writes none', () => rig.line.isEmpty);
    await rig.drawnAt(_second * 4);
    expect(rig.failures, isEmpty);
  });

  testWidgets('a styled line rises above the controls, and one that moves moves', (
    tester,
  ) async {
    final origin = await Origin.start('moves');
    final shelf = await Shelf.open();
    final rig = Rig();
    await rig.show(tester);
    await rig.open(_film(origin.media('prog.mp4')));
    await rig.playsOn();
    const head =
        '[Script Info]\nScriptType: v4.00+\nPlayResX: 1920\nPlayResY: 1080\n\n'
        '[V4+ Styles]\nFormat: Name, Fontname, Fontsize, Alignment, MarginV\n'
        'Style: Default,Nobody Has This,64,2,40\n\n[Events]\nFormat: Layer, '
        'Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text\n';
    final uri = shelf.put(
      'moves.ass',
      text:
          '${head}Dialogue: 0,0:00:10.00,0:00:20.00,Default,,0,0,0,,नमस्ते 日本語\n'
          'Dialogue: 0,0:00:30.00,0:00:50.00,Default,,0,0,0,,'
          r'{\an5\move(300,300,1600,300)}Away'
          '\n'
          'Dialogue: 0,0:00:55.00,0:01:00.00,Default,,0,0,0,,With 😀\n',
    );
    expect(await rig.engine.addSubtitle(ExternalSubtitle(uri: uri)), isTrue);
    final low = (await rig.drawnAt(_second * 12)).single;
    await rig.picture('scripts');
    await rig.engine.setSubtitleInsets(bottomFraction: 0.45);
    await waitUntil('it has risen', () async {
      final now = await _diagnostics.drawnSubtitles();
      return now.isNotEmpty && now.single.bottom <= 0.56;
    });
    expect(low.bottom, greaterThan(0.56));
    await rig.engine.setSubtitleInsets();

    final before = (await rig.drawnAt(_second * 32)).single;
    await rig.engine.play();
    await rig.until('it is further', () => rig.place > _second * 38);
    final after = (await _diagnostics.drawnSubtitles()).single;
    expect(after.left - before.left, greaterThan(0.15));

    // What libass has no letters for the app writes.
    await rig.engine.pause();
    await rig.seekAndLand(_second * 57);
    await rig.reads('With 😀');
    expect(await _diagnostics.drawnSubtitles(), isEmpty);
    expect(rig.failures, isEmpty);
  }, timeout: const Timeout(Duration(minutes: 2)));

  final pictures = [
    ('in a file', 'accept/pgs.mkv', MediaType.progressive, null),
    ('beside HLS', 'hls/master.m3u8', MediaType.hls, 'accept/pgs.sup'),
  ];

  for (final (name, path, type, beside) in pictures) {
    testWidgets('picture subtitles $name show on time', (tester) async {
      final origin = await Origin.start('pgs');
      final rig = Rig();
      await rig.show(tester);
      await rig.open(_film(origin.media(path), type: type));
      await rig.playsOn();
      if (beside == null) {
        await rig.choose(rig.texts.first.ref.id);
      } else {
        final file = ExternalSubtitle(uri: origin.media(beside));
        expect(await rig.engine.addSubtitle(file), isTrue);
      }
      final first = await rig.drawnAt(_second * 3.5);
      expect(first.single.ink, greaterThan(0.02));
      await rig.picture('pgs-${name.replaceAll(' ', '-')}');
      // Controls don't lift a picture.
      await rig.engine.setSubtitleInsets(bottomFraction: 0.4);
      await Future<void>.delayed(_second);
      final now = (await _diagnostics.drawnSubtitles()).single;
      expect(now.bottom, closeTo(first.single.bottom, 0.005));
      expect(now.top, closeTo(first.single.top, 0.005));
      await rig.engine.setSubtitleInsets();
      await rig.drawnAt(_second * 6, isEmpty: true);
      await rig.drawnAt(_second * 8.5);
      expect(rig.line, isEmpty);
      expect(rig.failures, isEmpty);
    }, timeout: const Timeout(Duration(minutes: 2)));
  }

  testWidgets('after a stop nothing of a film is left on the disk', (
    tester,
  ) async {
    final origin = await Origin.start('left');
    final shelf = await Shelf.open();
    final rig = Rig();
    await rig.show(tester);
    await rig.open(_film(origin.media('prog.mp4')));
    await rig.playsOn();
    await rig.engine.addSubtitle(
      ExternalSubtitle(uri: shelf.put('left.srt', text: _srt('Left'))),
    );
    await rig.reads('Left');
    // An iPhone's app sees no `HOME`; its temporary folder lies in it.
    final home = Platform.isIOS
        ? Directory.systemTemp.parent.path
        : Platform.environment['HOME'];
    List<FileSystemEntity> files() {
      final caches = Directory(
        '$home/Library/Caches/dev.akash.skyplayer/subtitles/aether',
      );
      return caches.existsSync() ? caches.listSync() : [];
    }

    expect(files(), isNotEmpty);
    await rig.engine.stop();
    await rig.until('the folder is empty', () => files().isEmpty);
  });
}
