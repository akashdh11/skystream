/// Which `.torrent` the torrent service may open.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/player/domain/stream_resolver.dart';

void main() {
  for (final windows in [true, false]) {
    group(windows ? 'on Windows' : 'elsewhere', () {
      String? linkOf(String link) => torrentLinkOf(link, windowsPaths: windows);

      test('a magnet and a web address stay as they are', () {
        for (final link in [
          'magnet:?xt=urn:btih:abc&dn=A film',
          'https://a.test/my film.torrent',
          'http://a.test/x.torrent',
        ]) {
          expect(linkOf(link), link);
        }
      });

      test('a file of this device is opened by its path', () {
        final path = windows
            ? r'C:\Films #1\50%.torrent'
            : '/films #1/50% ?.torrent';
        expect(linkOf(path), path);
      });

      test('a link that lost its scheme is no path', () {
        expect(linkOf('//a.test/x.torrent'), 'https://a.test/x.torrent');
      });

      test('a file on another machine is never opened', () {
        for (final link in [
          r'\\nas\films\x.torrent',
          'file://nas/films/x.torrent',
          'file:////nas/films/x.torrent',
          if (windows) 'smb://nas/films/x.torrent',
        ]) {
          expect(linkOf(link), isNull, reason: link);
        }
      });
    });
  }
}
