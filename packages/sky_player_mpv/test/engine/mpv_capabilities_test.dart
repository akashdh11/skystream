import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/src/engine/mpv_capabilities.dart';

void main() {
  // The engine's own tests on a real mpv show the first: "a server that wants its
  // cookie back". The app has its proxy for both.
  test('what a server gave or a login is for, mpv does not keep apart', () {
    final it = mpvCapabilities(
      multiKey: true,
      opensAhead: true,
      hasScreen: true,
    );
    expect(it.serverCookies, isFalse);
    expect(it.authorizationStays, isFalse);
  });

  test('the last picture stays while a film opens again', () {
    final it = mpvCapabilities(
      multiKey: true,
      opensAhead: true,
      hasScreen: true,
    );
    expect(it.keepsPicture, isTrue);
  });

  test('an FFmpeg older than 8.1 has one key for all tracks', () {
    for (final (version, expected) in [
      ('6.1', false),
      ('n7.1.1', false),
      ('8.0', false),
      ('n8.0.3-full_build', false),
      ('8.1', true),
      ('n8.1.2', true),
      ('n9.1-dashfix', true),
      ('10.0', true),
      // Built from the sources.
      ('N-128420-g1a2b3c', true),
      ('git-2026-12-01-1a2b3c', true),
    ]) {
      expect(hasMultiKey(version), expected, reason: version);
    }
  });
}
