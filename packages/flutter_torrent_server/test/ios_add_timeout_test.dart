import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The adds are a URLRequest (iOS) and an HttpURLConnection (Android), pinned
/// as source: no test here builds the Swift or the Kotlin. TorrServer answers
/// an add only once the torrent's metadata has come (`web/api/torrents.go`),
/// which takes minutes on a cold magnet, or with a 504 when its own 5 minutes
/// run out; 310 s lets that answer come first. URLRequest's own 60 s would
/// give up inside the player's 3-minute rule.
void main() {
  test("iOS waits for a torrent's metadata as long as TorrServer does", () {
    final source = File(
      'ios/Classes/FlutterTorrentServerPlugin.swift',
    ).readAsStringSync();
    final start = source.indexOf('private func addTorrent(');
    final end = source.indexOf('private func getTorrentStatus(');
    expect(start, isNonNegative);
    expect(end, greaterThan(start));
    expect(
      source.substring(start, end),
      contains('request.timeoutInterval = 310'),
    );
  });

  test("Android waits for a torrent's metadata as long as TorrServer does, "
      'and for a dead server 5 s', () {
    // HttpURLConnection's own limits are none at all: an add to a server that
    // never answers would hold its thread for good.
    String source(String name) => File(
      'android/src/main/kotlin/com/example/flutter_torrent_server/$name',
    ).readAsStringSync();
    // Every request is sent there, an external player's looks too.
    expect(source('SharedTorrServer.kt'), contains('connectTimeout = 5_000'));
    expect(
      source('FlutterTorrentServerPlugin.kt'),
      allOf(
        contains('readTimeout = 310_000'),
        isNot(contains('openConnection')),
      ),
    );
  });
}
