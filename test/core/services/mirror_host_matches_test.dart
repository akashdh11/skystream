import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/core/services/local_proxy_service.dart';

void main() {
  // Mirror hosts get every cookie of the source, clearances included: a host
  // whose name merely contained an entry got them all (a security review,
  // 2026-10-23; decision D3 of the P2 Part 2 plan).
  test('a mirror host matches itself and its subdomains only', () {
    for (final (host, entry, matches) in const [
      ('cdn2.test', 'cdn2.test', true),
      ('a.cdn2.test', 'cdn2.test', true),
      ('CDN2.Test', 'cdn2.test', true),
      ('cdn2.test.', 'cdn2.test', true),
      ('video.example', 'Video.Example.', true),
      ('edge.video.example', ' video.example ', true),
      ('s1.nm-cdn.top', 'nm-cdn', true),
      ('nm-cdn', 'nm-cdn', true),
      ('cdn2.test.evil.example', 'cdn2.test', false),
      ('xcdn2.test', 'cdn2.test', false),
      ('evilcdn2.test', 'cdn2.test', false),
      ('cdn2.testx', 'cdn2.test', false),
      ('nm-cdnx.top', 'nm-cdn', false),
      ('s1.nm-cdn5.top', 'nm-cdn', false),
      ('example', 'video.example', false),
      ('cdn2.test', '', false),
    ]) {
      expect(
        mirrorHostMatches(host, entry),
        matches,
        reason: '$host against $entry',
      );
    }
  });
}
