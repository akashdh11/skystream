import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/src/osd_host/mpv_keys.dart';

void main() {
  test('a key matches its own name and no other', () {
    expect(MpvKeys.matches('LEFT', MpvKeys.seekBack), isTrue);
    expect(MpvKeys.matches('RIGHT', MpvKeys.seekBack), isFalse);
    expect(MpvKeys.matches('[', MpvKeys.slower), isTrue);
    expect(MpvKeys.matches(']', MpvKeys.slower), isFalse);
    expect(MpvKeys.matches('KP_ENTER', MpvKeys.enter), isFalse);
    expect(MpvKeys.matches('', 'a'), isFalse);
  });

  test('a modifier makes it another key', () {
    expect(MpvKeys.matches('Shift+LEFT', MpvKeys.shortSeekBack), isTrue);
    expect(MpvKeys.matches('Shift+LEFT', MpvKeys.seekBack), isFalse);
    expect(MpvKeys.matches('LEFT', MpvKeys.shortSeekBack), isFalse);
    expect(MpvKeys.matches('Ctrl+f', MpvKeys.fullscreen), isFalse);
  });

  test('a single letter matches in both cases, a longer name in its own', () {
    expect(MpvKeys.matches('f', MpvKeys.fullscreen), isTrue);
    expect(MpvKeys.matches('F', MpvKeys.fullscreen), isTrue);
    expect(MpvKeys.matches('G', MpvKeys.fullscreen), isFalse);
    expect(MpvKeys.matches('space', MpvKeys.playPause), isFalse);
  });
}
