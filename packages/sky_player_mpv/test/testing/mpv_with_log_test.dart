import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/sky_player_mpv.dart';
import 'package:sky_player_mpv/testing.dart';

MpvLogMessage _line(String prefix, String level, String text) =>
    MpvLogMessage(prefix: prefix, level: level, text: text);

void main() {
  test('a round keeps what mpv says, and the engine hears no more', () async {
    final fake = FakeMpvClient();
    final said = <String>[];
    final mpv = MpvWithLog(fake, heard: 'warn', say: said.add);
    final heard = <String>[];
    mpv.events.listen((event) {
      if (event is MpvLogMessage) heard.add(event.text);
    });

    fake
      ..emit(_line('lavf', 'v', 'refresh seek to 9.4'))
      ..emit(
        _line('ffmpeg/demuxer', 'warn', 'no https://a.example/x?key=1 here'),
      )
      // With each picture.
      ..emit(_line('cplayer', 'v', 'waiting'))
      ..emit(_line('cplayer', 'v', 'waiting'))
      // What is asked of a server stands in curl's lines.
      ..emit(_line('curl', 'v', 'GET /x?key=1'));
    await pumpEventQueue();

    expect(mpv.lines.map((it) => it.replaceFirst(RegExp(r'^\d+ '), '')), [
      'v lavf: refresh seek to 9.4',
      'warn ffmpeg/demuxer: no (address) here',
      'v cplayer: waiting',
    ]);
    expect(said, [for (final line in mpv.lines) 'MPV $line']);
    expect(heard, ['no https://a.example/x?key=1 here']);
  });

  test('all else goes through', () async {
    final fake = FakeMpvClient()..properties['pause'] = true;
    final mpv = MpvWithLog(fake, heard: 'warn', say: (_) {});
    expect(await mpv.getProperty('pause'), true);
    await mpv.setProperty('pause', false);
    await mpv.command(['stop']);
    await mpv.commandNamed('loadfile', {'url': 'a'});
    expect(fake.sets, [('pause', false)]);
    expect(fake.commandNames, ['stop', 'loadfile']);
    await mpv.destroy();
    expect(mpv.isAlive, isFalse);
  });
}
